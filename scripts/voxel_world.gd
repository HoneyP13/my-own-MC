class_name VoxelWorld
extends Node3D
## Replaces ChunkManager. The world is now REAL data: every chunk is a ChunkData holding every block,
## and what you see and collide with is built from it by ChunkMesher, one 16x16x16 section at a time.
##
## It keeps ChunkManager's streaming API (setup / load_around / is_loaded / chunk_loaded / chunk_unloading
## / pack / unpack) so world.gd changes little, and adds what GridMap used to do for you:
##
##     get_cell(Vector3i) -> int          the packed cell (see Cell); 0 = air
##     set_cell(Vector3i, int)            changes it, schedules the re-mesh, also for the neighbouring chunk
##                                        when the cell is on a chunk edge
##
## Add it as a child of the world node, which must sit at the origin with no rotation or scale.
##
## What is saved: only chunks the player changed (ChunkData.modified), exactly like before, but as the
## real cells, zstd-compressed, next to a block-name table so adding blocks never scrambles old worlds.

signal chunk_loaded(chunk: Vector2i, fresh: bool)   ## fresh = generated from the seed (not restored from a save)
signal chunk_unloading(chunk: Vector2i)             ## emitted while the chunk's cells are still readable
signal chunk_ready(chunk: Vector2i)                 ## once per load: every section is drawn and has collision, so things can stand on it

const SAVE_FORMAT := 1
const SIZE := ChunkData.SIZE
const LOAD_RADIUS := 7        ## chunks loaded around each player. A chunk is only DRAWN once its four
							  ## neighbours are loaded too (so border faces are right), so 7 draws like 6 used to.
const UNLOAD_RADIUS := 9
const LOADS_PER_FRAME := 1
const UNLOADS_PER_FRAME := 1
const MESH_BUDGET_USEC := 4000   ## most time per frame spent building meshes (it always builds at least one section)
const NONE := Vector2i(2147483647, 2147483647)
const MAX_JOBS := 4                ## sections being built on worker threads at the same time
const APPLY_BUDGET_USEC := 3000    ## most time per frame spent turning finished sections into meshes
const _SIDES: Array[Vector2i] = [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]

var gen: TerrainGenerator
var models: BlockModels
var runtime_blocks: Array = [null]
var runtime_of := {}          # block id -> runtime id (Registry.runtime_of)
var gen_ids := {}             # name the TerrainGenerator uses -> runtime id. That is the block's MESH name (it used to look
							  # blocks up in the MeshLibrary), with block ids as a fallback.

var loaded := {}    # Vector2i -> ChunkData
var saved := {}     # Vector2i -> Dictionary   changed chunks that are unloaded right now (ChunkData.to_save())

var _views := {}    # Vector3i(chunk.x, section, chunk.y) -> SectionView
var _pending := {}  # Vector2i -> true   loaded chunks that have sections waiting to be re-meshed
var _ready_chunks := {}   # Vector2i -> true   chunks that have emitted chunk_ready
var stats := {"sections_meshed": 0, "triangles": 0}

var _jobs := {}   # Vector3i(chunk.x, section, chunk.y) -> Job   sections being built on worker threads right now
var _busy := {}   # Vector2i -> int   how many sections of that chunk are being built right now


## One section being built on a worker thread. The worker only touches this object, never the scene tree.
class Job extends RefCounted:
	var key: Vector3i
	var ck: Vector2i
	var cd: ChunkData
	var origin: Vector3i
	var snap: PackedInt32Array
	var lsnap: PackedByteArray
	var models: BlockModels
	var task_id := -1
	var result: ChunkMesher.Result


## Call whenever a new world starts or a save is loaded. Drops everything that was loaded.
func setup(p_gen: TerrainGenerator, p_models: BlockModels, p_runtime_blocks: Array, p_runtime_of: Dictionary) -> void:
	_cancel_jobs()
	ChunkMesher._tables()   # fill its lookup tables once, here, before any worker thread reads them
	gen = p_gen
	models = p_models
	runtime_blocks = p_runtime_blocks
	runtime_of = p_runtime_of
	light_engine = LightEngine.new()
	light_engine.setup(self, runtime_blocks)
	gen_ids = {}
	for rid in range(1, runtime_blocks.size()):
		var def: BlockDef = runtime_blocks[rid]
		if def != null:
			gen_ids[StringName(def.mesh_name)] = rid
	for id: StringName in runtime_of:
		if not gen_ids.has(id):
			gen_ids[id] = runtime_of[id]
	_ready_chunks.clear()
	for v: SectionView in _views.values():
		v.queue_free()
	_views.clear()
	_pending.clear()
	loaded.clear()
	saved.clear()


# --- Coordinates ------------------------------------------------------------------------------------------

static func chunk_of_xz(x: int, z: int) -> Vector2i:
	return Vector2i(floori(float(x) / SIZE), floori(float(z) / SIZE))

static func chunk_of_cell(cell: Vector3i) -> Vector2i:
	return chunk_of_xz(cell.x, cell.z)

## The cell a world position is in (the world node sits at the origin, so this is just floor()).
static func cell_of_pos(p: Vector3) -> Vector3i:
	return Vector3i(floori(p.x), floori(p.y), floori(p.z))

static func chunk_of_pos(world_pos: Vector3) -> Vector2i:
	return chunk_of_cell(cell_of_pos(world_pos))

func is_loaded(chunk: Vector2i) -> bool:
	return loaded.has(chunk)

func is_loaded_at(x: int, z: int) -> bool:
	return loaded.has(chunk_of_xz(x, z))

## Loaded AND drawn with collision. Use this for "can something stand here", is_loaded() for "can I read its cells".
func is_ready(chunk: Vector2i) -> bool:
	return _ready_chunks.has(chunk)

func is_ready_at(x: int, z: int) -> bool:
	return _ready_chunks.has(chunk_of_xz(x, z))


# --- Cells ------------------------------------------------------------------------------------------------

## The packed cell at `cell` (see Cell). Air for anything not loaded or outside the height range.
func get_cell(cell: Vector3i) -> int:
	var cd: ChunkData = loaded.get(chunk_of_xz(cell.x, cell.z))
	if cd == null:
		return 0
	return cd.get_cell(posmod(cell.x, SIZE), cell.y, posmod(cell.z, SIZE))


## Returns true if something changed. Cells in chunks that aren't loaded are ignored.
## Pass player_edit = false for changes the seed would also have made (so the chunk isn't saved needlessly).
func set_cell(cell: Vector3i, value: int, player_edit := true) -> bool:
	var ck := chunk_of_xz(cell.x, cell.z)
	var cd: ChunkData = loaded.get(ck)
	if cd == null:
		return false
	var lx := posmod(cell.x, SIZE)
	var lz := posmod(cell.z, SIZE)
	var old := cd.get_cell(lx, cell.y, lz)
	if not cd.set_cell(lx, cell.y, lz, value, player_edit):
		return false
	if light_engine != null:
		light_engine.on_cell_changed(cell, old, value)
	_pending[ck] = true
	# On a chunk edge the neighbouring chunk's faces next to this cell change too.
	if lx == 0: _touch(ck + Vector2i(-1, 0), cell.y)
	elif lx == SIZE - 1: _touch(ck + Vector2i(1, 0), cell.y)
	if lz == 0: _touch(ck + Vector2i(0, -1), cell.y)
	elif lz == SIZE - 1: _touch(ck + Vector2i(0, 1), cell.y)
	return true


func _touch(ck: Vector2i, y: int) -> void:
	var cd: ChunkData = loaded.get(ck)
	var yy := y - ChunkData.MIN_Y
	if cd == null or yy < 0 or yy >= ChunkData.HEIGHT:
		return
	cd.dirty_mask |= 1 << (yy >> 4)
	_pending[ck] = true


func block_at(cell: Vector3i) -> BlockDef:
	return BlockLookup.block_of(get_cell(cell), runtime_blocks)


## Kept so code written for ChunkManager still runs. set_cell() already tracks changes.
func mark_dirty(cell: Vector3i) -> void:
	var cd: ChunkData = loaded.get(chunk_of_cell(cell))
	if cd != null:
		cd.modified = true


# --- Streaming --------------------------------------------------------------------------------------------

func _process(_delta: float) -> void:
	if gen == null:
		return
	_collect_jobs(APPLY_BUDGET_USEC)
	var centers: Array[Vector2i] = []
	for p: Node3D in get_tree().get_nodes_in_group(&"players"):
		centers.append(chunk_of_pos(p.global_position))
	if centers.is_empty():
		return
	# A player standing in an unloaded chunk would fall through the world: load it right now, and draw it.
	var emergency := false
	for c in centers:
		if not loaded.has(c):
			load_around_chunk(c, 1)
			emergency = true
	for _i in LOADS_PER_FRAME:
		var next := _next_to_load(centers)
		if next == NONE:
			break
		load_chunk(next)
	var unloaded := 0
	for chunk: Vector2i in loaded.keys():
		if unloaded >= UNLOADS_PER_FRAME:
			break
		if _far_from_everyone(chunk, centers):
			unload_chunk(chunk)
			unloaded += 1
	if emergency:
		flush_meshes()
	else:
		_mesh_pending(centers, MESH_BUDGET_USEC)


func _next_to_load(centers: Array[Vector2i]) -> Vector2i:
	var best := NONE
	var best_d := LOAD_RADIUS * LOAD_RADIUS + 1
	for c in centers:
		for dx in range(-LOAD_RADIUS, LOAD_RADIUS + 1):
			for dz in range(-LOAD_RADIUS, LOAD_RADIUS + 1):
				var d := dx * dx + dz * dz
				if d >= best_d:
					continue
				var chunk := c + Vector2i(dx, dz)
				if not loaded.has(chunk):
					best = chunk
					best_d = d
	return best


func _far_from_everyone(chunk: Vector2i, centers: Array[Vector2i]) -> bool:
	for c in centers:
		if (chunk - c).length_squared() <= UNLOAD_RADIUS * UNLOAD_RADIUS:
			return false
	return true


## Load everything within `radius` chunks of a world position right now, and draw what can be drawn.
func load_around(world_pos: Vector3, radius := 2) -> void:
	if gen == null:
		return
	load_around_chunk(chunk_of_pos(world_pos), radius)
	flush_meshes()


func load_around_chunk(center: Vector2i, radius: int) -> void:
	for dx in range(-radius, radius + 1):
		for dz in range(-radius, radius + 1):
			load_chunk(center + Vector2i(dx, dz))


func load_chunk(chunk: Vector2i) -> void:
	if loaded.has(chunk):
		return
	var fresh := true
	var cd: ChunkData
	if saved.has(chunk):
		cd = ChunkData.from_save(chunk, saved[chunk])
		saved.erase(chunk)
		fresh = false
	else:
		cd = ChunkData.new(chunk)
		gen.fill_chunk(cd, gen_ids)
	loaded[chunk] = cd   # before the signal, so anything reacting to it sees the chunk as loaded
	_pending[chunk] = true
	light_engine.light_chunk(chunk)
	# The four neighbours drew their border faces assuming nothing was here; now something may be.
	for off in _SIDES:
		var n: ChunkData = loaded.get(chunk + off)
		if n == null:
			continue
		for si in ChunkData.SECTION_COUNT:
			if not n.is_section_empty(si):
				n.dirty_mask |= 1 << si
		_pending[chunk + off] = true
	chunk_loaded.emit(chunk, fresh)


func unload_chunk(chunk: Vector2i) -> void:
	var cd: ChunkData = loaded.get(chunk)
	if cd == null:
		return
	chunk_unloading.emit(chunk)
	if cd.modified:
		saved[chunk] = cd.to_save()
	for si in ChunkData.SECTION_COUNT:
		_free_view(Vector3i(chunk.x, si, chunk.y))
	loaded.erase(chunk)
	_pending.erase(chunk)
	_ready_chunks.erase(chunk)
	gen.forget_chunk(chunk)


# --- Meshing ----------------------------------------------------------------------------------------------

## A chunk is only drawn once the four chunks around it are loaded, so border faces are decided correctly.
func _meshable(chunk: Vector2i) -> bool:
	for off in _SIDES:
		if not loaded.has(chunk + off):
			return false
	return true


func _mesh_pending_sync(centers: Array[Vector2i], budget_usec: int) -> void:
	if _pending.is_empty():
		return
	var t0 := Time.get_ticks_usec()
	var todo: Array = []   # [distance, chunk, section]
	for ck: Vector2i in _pending.keys():
		var cd: ChunkData = loaded.get(ck)
		if cd == null or cd.dirty_mask == 0:
			_pending.erase(ck)
			continue
		if not _meshable(ck):
			continue
		var d := 1 << 30
		for c in centers:
			d = mini(d, (ck - c).length_squared())
		for si in ChunkData.SECTION_COUNT:
			if (cd.dirty_mask >> si) & 1 == 1:
				todo.append([d, ck, si])
	todo.sort_custom(func(a, b): return a[0] < b[0])
	for t in todo:
		_mesh_section(t[1], t[2])
		_check_ready(t[1])
		if Time.get_ticks_usec() - t0 > budget_usec:
			break


## Build every section that is waiting and can be built, no matter how long it takes.
func flush_meshes() -> void:
	_drain_jobs()
	_mesh_pending_sync([], 1 << 60)


## Hands dirty sections to worker threads, nearest first, up to MAX_JOBS at a time.
func _mesh_pending(centers: Array[Vector2i], _budget_usec: int) -> void:
	if _pending.is_empty():
		return
	var free_slots := MAX_JOBS - _jobs.size()
	var todo: Array = []   # [distance, chunk, section]
	for ck: Vector2i in _pending.keys():
		var cd: ChunkData = loaded.get(ck)
		if cd == null or cd.dirty_mask == 0:
			_pending.erase(ck)
			continue
		if not _meshable(ck):
			continue
		var d := 1 << 30
		for c in centers:
			d = mini(d, (ck - c).length_squared())
		for si in ChunkData.SECTION_COUNT:
			if (cd.dirty_mask >> si) & 1 == 1 and not _jobs.has(Vector3i(ck.x, si, ck.y)):
				todo.append([d, ck, si])
	todo.sort_custom(func(a, b): return a[0] < b[0])
	for t in todo:
		if free_slots <= 0:
			break
		if _start_job(t[1], t[2]):
			free_slots -= 1
		_check_ready(t[1])


## Copies the section's cells (cheap) and sends the slow part, ChunkMesher.build_section, to a worker thread.
## Returns false if there was nothing to build (an empty section).
func _start_job(ck: Vector2i, si: int) -> bool:
	var cd: ChunkData = loaded.get(ck)
	if cd == null:
		return false
	var key := Vector3i(ck.x, si, ck.y)
	cd.dirty_mask &= ~(1 << si)
	if cd.is_section_empty(si):
		_free_view(key)
		return false
	var job := Job.new()
	job.key = key
	job.ck = ck
	job.cd = cd
	job.origin = Vector3i(ck.x * SIZE, ChunkData.MIN_Y + si * ChunkData.SECTION_HEIGHT, ck.y * SIZE)
	job.models = models
	job.snap = ChunkMesher.snapshot(cd, si, loaded.get(ck + Vector2i(-1, 0)), loaded.get(ck + Vector2i(1, 0)),
		loaded.get(ck + Vector2i(0, -1)), loaded.get(ck + Vector2i(0, 1)))
	job.lsnap = ChunkMesher.snapshot_light(cd, si, loaded.get(ck + Vector2i(-1, 0)), loaded.get(ck + Vector2i(1, 0)),
		loaded.get(ck + Vector2i(0, -1)), loaded.get(ck + Vector2i(0, 1)))
	job.task_id = WorkerThreadPool.add_task(_build_job.bind(job), false, "Mesh section")
	_jobs[key] = job
	_busy[ck] = int(_busy.get(ck, 0)) + 1
	return true


## Runs on a worker thread. Touches nothing but the job.
func _build_job(job: Job) -> void:
	job.result = ChunkMesher.build_section(job.snap, job.lsnap, job.origin, job.models)


## Picks up sections the workers have finished and turns them into meshes. Only a few ms per frame.
func _collect_jobs(budget_usec: int) -> void:
	if _jobs.is_empty():
		return
	var t0 := Time.get_ticks_usec()
	for key in _jobs.keys():
		var job: Job = _jobs[key]
		if not WorkerThreadPool.is_task_completed(job.task_id):
			continue
		_finish_job(job)
		if Time.get_ticks_usec() - t0 > budget_usec:
			break


func _finish_job(job: Job) -> void:
	WorkerThreadPool.wait_for_task_completion(job.task_id)
	_jobs.erase(job.key)
	var left := int(_busy.get(job.ck, 0)) - 1
	if left <= 0:
		_busy.erase(job.ck)
	else:
		_busy[job.ck] = left
	var res: ChunkMesher.Result = job.result
	if res == null or loaded.get(job.ck) != job.cd:
		return   # failed, or the chunk was unloaded while this was building: throw the result away
	stats["sections_meshed"] += 1
	stats["triangles"] += res.triangles
	var view: SectionView = _views.get(job.key)
	if res.is_empty():
		if view != null:
			_free_view(job.key)
	else:
		if view == null:
			view = SectionView.new()
			view.name = "Section_%d_%d_%d" % [job.key.x, job.key.y, job.key.z]
			add_child(view)
			_views[job.key] = view
		view.position = Vector3(job.origin)
		view.apply(res)
	_check_ready(job.ck)


## Wait for every section being built and apply it. Used before a synchronous flush.
func _drain_jobs() -> void:
	for key in _jobs.keys():
		_finish_job(_jobs[key])


## Wait for the workers and drop their results (a new world is starting, or the game is closing).
func _cancel_jobs() -> void:
	for key in _jobs.keys():
		WorkerThreadPool.wait_for_task_completion(_jobs[key].task_id)
	_jobs.clear()
	_busy.clear()


func _exit_tree() -> void:
	_cancel_jobs()


func _mesh_section(ck: Vector2i, si: int) -> void:
	var cd: ChunkData = loaded.get(ck)
	if cd == null:
		return
	cd.dirty_mask &= ~(1 << si)
	var key := Vector3i(ck.x, si, ck.y)
	if cd.is_section_empty(si):
		_free_view(key)
		return
	var origin := Vector3i(ck.x * SIZE, ChunkData.MIN_Y + si * ChunkData.SECTION_HEIGHT, ck.y * SIZE)
	var snap := ChunkMesher.snapshot(cd, si, loaded.get(ck + Vector2i(-1, 0)), loaded.get(ck + Vector2i(1, 0)),
			loaded.get(ck + Vector2i(0, -1)), loaded.get(ck + Vector2i(0, 1)))
	var lsnap = ChunkMesher.snapshot_light(cd, si, loaded.get(ck + Vector2i(-1, 0)), loaded.get(ck + Vector2i(1, 0)),
		loaded.get(ck + Vector2i(0, -1)), loaded.get(ck + Vector2i(0, 1)))
	var res := ChunkMesher.build_section(snap, lsnap, origin, models)
	stats["sections_meshed"] += 1
	stats["triangles"] += res.triangles
	var view: SectionView = _views.get(key)
	if res.is_empty():
		if view != null:
			_free_view(key)
		return
	if view == null:
		view = SectionView.new()
		view.name = "Section_%d_%d_%d" % [key.x, key.y, key.z]
		add_child(view)
		_views[key] = view
	view.position = Vector3(origin)
	view.apply(res)


func _check_ready(ck: Vector2i) -> void:
	var cd: ChunkData = loaded.get(ck)
	if cd != null and cd.dirty_mask == 0 and not _busy.has(ck) and not _ready_chunks.has(ck):
		_ready_chunks[ck] = true
		chunk_ready.emit(ck)


func _free_view(key: Vector3i) -> void:
	var view: SectionView = _views.get(key)
	if view != null:
		_views.erase(key)
		view.queue_free()


func view_count() -> int:
	return _views.size()

# --- Lighting -----------------------------------------------------------------------------------------------


var light_engine: LightEngine

func get_light(cell: Vector3i) -> int:
	var cd: ChunkData = loaded.get(chunk_of_xz(cell.x, cell.z))
	if cd == null:
		return 0
	return cd.get_light(posmod(cell.x, SIZE), cell.y, posmod(cell.z, SIZE))

func set_light(cell: Vector3i, value: int) -> void:
	var ck := chunk_of_xz(cell.x, cell.z)
	var cd: ChunkData = loaded.get(ck)
	if cd == null:
		return
	var lx := posmod(cell.x, SIZE)
	var lz := posmod(cell.z, SIZE)
	if not cd.set_light(lx, cell.y, lz, value):
		return
	# faces next to this cell will sample its light, so its section and the touching ones must re-mesh
	var yy := cell.y - ChunkData.MIN_Y
	var si := yy >> 4
	cd.dirty_mask |= 1 << si
	if yy & 15 == 0 and si > 0:
		cd.dirty_mask |= 1 << (si - 1)
	elif yy & 15 == 15 and si < ChunkData.SECTION_COUNT - 1:
		cd.dirty_mask |= 1 << (si + 1)
	_pending[ck] = true
	if lx == 0: _touch(ck + Vector2i(-1, 0), cell.y)
	elif lx == SIZE - 1: _touch(ck + Vector2i(1, 0), cell.y)
	if lz == 0: _touch(ck + Vector2i(0, -1), cell.y)
	elif lz == SIZE - 1: _touch(ck + Vector2i(0, 1), cell.y)


# --- Saving -----------------------------------------------------------------------------------------------

## Everything that has to go in the save file: unloaded changed chunks plus a snapshot of loaded changed ones.
func pack() -> Dictionary:
	var out := {}
	for c: Vector2i in saved:
		out[c] = saved[c]
	for c: Vector2i in loaded:
		var cd: ChunkData = loaded[c]
		if cd.modified:
			out[c] = cd.to_save()
	return {"format": SAVE_FORMAT, "names": ChunkData.name_table(runtime_blocks), "chunks": out}


## Call right after setup(). Chunks load when a player gets near them.
func unpack(data: Dictionary) -> void:
	var remap := ChunkData.make_remap(data.get("names", []), runtime_of)
	var chunks: Dictionary = data.get("chunks", {})
	saved = {}
	for c: Vector2i in chunks:
		if remap.is_empty():
			saved[c] = chunks[c]
		else:
			# Block ids moved since this was saved: rewrite them now so everything in `saved` uses today's ids.
			saved[c] = ChunkData.from_save(c, chunks[c], remap).to_save()


## Old saves (versions 3 to 5) kept GridMap cells and a list of dug-out cells. See LegacyImport.
func import_legacy(snapshots: Dictionary, broken: PackedInt32Array, terrain_lib: MeshLibrary, fluid_lib: MeshLibrary,
		cell_for_mesh: Callable) -> void:
	var converted := LegacyImport.convert(snapshots, broken, gen, gen_ids, cell_for_mesh, terrain_lib, fluid_lib)
	for c: Vector2i in converted:
		saved[c] = converted[c]
