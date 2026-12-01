class_name ChunkManager
extends Node
## Keeps the world loaded around the players, and nothing else.
##
## The idea: the TerrainGenerator can rebuild any chunk from the seed, so we never store untouched
## terrain. We only store chunks the player has CHANGED ("dirty" chunks), as a snapshot of every cell
## in them. A chunk is in one of three states:
##
##   loaded   its cells are in the GridMaps right now
##   saved    it was changed, then unloaded: its snapshot waits in `saved` (and goes into the save file)
##   (none)   untouched and far away: it doesn't exist anywhere, the generator makes it again when needed
##
## Anything that changes a cell must call mark_dirty(cell) so the chunk gets snapshotted. world.gd and
## block_states.gd do that; if you add a new place that calls set_cell_item(), add the call there too.

signal chunk_loaded(chunk: Vector2i, fresh: bool)   ## fresh = generated from the seed (not restored from a snapshot)
signal chunk_unloading(chunk: Vector2i)             ## emitted while the chunk's cells are still in the GridMap

const SIZE := TerrainGenerator.CHUNK_SIZE
const LOAD_RADIUS := 6        ## chunks loaded around each player (6 = about 13x13 chunks = 208x208 blocks)
const UNLOAD_RADIUS := 8      ## chunks further than this are removed. Bigger than LOAD_RADIUS on purpose,
							  ## so walking back and forth over the edge doesn't load and unload the same chunk.
const LOADS_PER_FRAME := 1    ## each load costs a few ms, so we spread them out
const UNLOADS_PER_FRAME := 1
const TOP := 72               ## highest y that is saved/cleared for a changed chunk (build limit is 64)
const NONE := Vector2i(2147483647, 2147483647)

var world: Node3D             # world.gd (needs world_to_cell())
var gen: TerrainGenerator
var terrain: GridMap
var fluids: GridMap

var loaded := {}   # Vector2i -> true
var dirty := {}    # Vector2i -> true   loaded chunks that differ from what the seed would make
var saved := {}    # Vector2i -> {"t": PackedInt32Array, "f": PackedInt32Array}   unloaded changed chunks


## Call whenever a new world starts or a save is loaded. Empties the GridMaps.
func setup(p_world: Node3D, p_gen: TerrainGenerator, p_terrain: GridMap, p_fluids: GridMap) -> void:
	world = p_world
	gen = p_gen
	terrain = p_terrain
	fluids = p_fluids
	loaded.clear()
	dirty.clear()
	saved.clear()
	terrain.clear()
	fluids.clear()


# --- Coordinates ------------------------------------------------------------------------------------------

static func chunk_of_xz(x: int, z: int) -> Vector2i:
	return Vector2i(floori(float(x) / SIZE), floori(float(z) / SIZE))

static func chunk_of_cell(cell: Vector3i) -> Vector2i:
	return chunk_of_xz(cell.x, cell.z)

func chunk_of_pos(world_pos: Vector3) -> Vector2i:
	return chunk_of_cell(world.world_to_cell(world_pos))

func is_loaded(chunk: Vector2i) -> bool:
	return loaded.has(chunk)

func is_loaded_at(x: int, z: int) -> bool:
	return loaded.has(chunk_of_xz(x, z))


# --- Streaming --------------------------------------------------------------------------------------------

func _process(_delta: float) -> void:
	if gen == null:
		return
	var centers: Array[Vector2i] = []
	for p: Node3D in get_tree().get_nodes_in_group(&"players"):
		centers.append(chunk_of_pos(p.global_position))
	if centers.is_empty():
		return
	# A player standing in an unloaded chunk (teleport, bed far away, fast flight) would fall through the
	# world, so that case loads right now instead of waiting its turn.
	for c in centers:
		if not loaded.has(c):
			load_around_chunk(c, 1)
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


## The nearest chunk that should be loaded but isn't, or NONE.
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


## Load everything within `radius` chunks of a world position, right now (used at spawn and on teleports).
func load_around(world_pos: Vector3, radius := 2) -> void:
	if gen == null:
		return
	load_around_chunk(chunk_of_pos(world_pos), radius)

func load_around_chunk(center: Vector2i, radius: int) -> void:
	for dx in range(-radius, radius + 1):
		for dz in range(-radius, radius + 1):
			load_chunk(center + Vector2i(dx, dz))


func load_chunk(chunk: Vector2i) -> void:
	if loaded.has(chunk):
		return
	loaded[chunk] = true   # first, so anything reacting to the signal sees the chunk as loaded
	var fresh := true
	if saved.has(chunk):
		var snap: Dictionary = saved[chunk]
		_apply(terrain, snap["t"])
		_apply(fluids, snap["f"])
		saved.erase(chunk)
		dirty[chunk] = true   # it differs from the seed, so it stays a changed chunk
		fresh = false
	else:
		gen.generate_chunk(chunk, terrain, fluids)
	chunk_loaded.emit(chunk, fresh)


func unload_chunk(chunk: Vector2i) -> void:
	if not loaded.has(chunk):
		return
	chunk_unloading.emit(chunk)
	var keep := dirty.has(chunk)
	var t := PackedInt32Array()
	var f := PackedInt32Array()
	# An untouched chunk only has cells up to its tallest tree. A changed one might have a tower in it.
	var top := TOP if keep else mini(gen.chunk_top(chunk) + 12, TOP)
	_scan(chunk, terrain, t, keep, true, top)
	_scan(chunk, fluids, f, keep, true, top)
	if keep:
		saved[chunk] = {"t": t, "f": f}
	loaded.erase(chunk)
	dirty.erase(chunk)
	gen.forget_chunk(chunk)


## Tell the manager a cell changed. Cells in chunks that aren't loaded are ignored.
func mark_dirty(cell: Vector3i) -> void:
	var c := chunk_of_cell(cell)
	if loaded.has(c):
		dirty[c] = true


# --- Cells <-> int arrays -----------------------------------------------------------------------------------
# Each cell is 5 ints: x, y, z, item, orientation (the same layout the old whole-world save used).

## Walk every cell of a chunk. Appends the used ones to `out` if `keep`, and removes them if `clear`.
func _scan(chunk: Vector2i, grid: GridMap, out: PackedInt32Array, keep: bool, clear: bool, top: int) -> void:
	var x0 := chunk.x * SIZE
	var z0 := chunk.y * SIZE
	for x in range(x0, x0 + SIZE):
		for z in range(z0, z0 + SIZE):
			for y in range(0, top + 1):
				var cell := Vector3i(x, y, z)
				var item := grid.get_cell_item(cell)
				if item == GridMap.INVALID_CELL_ITEM:
					continue
				if keep:
					out.append(x)
					out.append(y)
					out.append(z)
					out.append(item)
					out.append(grid.get_cell_item_orientation(cell))
				if clear:
					grid.set_cell_item(cell, GridMap.INVALID_CELL_ITEM)

func _apply(grid: GridMap, packed: PackedInt32Array) -> void:
	for i in range(0, packed.size(), 5):
		grid.set_cell_item(Vector3i(packed[i], packed[i + 1], packed[i + 2]), packed[i + 3], packed[i + 4])


# --- Saving -------------------------------------------------------------------------------------------------

## Everything that has to go in the save file: unloaded changed chunks, plus a fresh snapshot of loaded ones.
func pack() -> Dictionary:
	var out := {}
	for c: Vector2i in saved:
		out[c] = saved[c]
	for c: Vector2i in dirty:
		if not loaded.has(c):
			continue
		var t := PackedInt32Array()
		var f := PackedInt32Array()
		_scan(c, terrain, t, true, false, TOP)
		_scan(c, fluids, f, true, false, TOP)
		out[c] = {"t": t, "f": f}
	return out

## Call right after setup(). The chunks load when a player gets near them.
func unpack(data: Dictionary) -> void:
	saved = data.duplicate()

## Old saves (version 3 and 4) stored the whole 96x96 world as one list. Cut it into per-chunk snapshots,
## so those worlds keep working and just grow beyond their old edge.
func import_legacy(terrain_cells: PackedInt32Array, fluid_cells: PackedInt32Array) -> void:
	var t_by_chunk := _split_by_chunk(terrain_cells)
	var f_by_chunk := _split_by_chunk(fluid_cells)
	var all := {}
	for c in t_by_chunk: all[c] = true
	for c in f_by_chunk: all[c] = true
	for c: Vector2i in all:
		saved[c] = {
			"t": t_by_chunk.get(c, PackedInt32Array()),
			"f": f_by_chunk.get(c, PackedInt32Array()),
		}

func _split_by_chunk(packed: PackedInt32Array) -> Dictionary:
	var by_chunk := {}
	for i in range(0, packed.size(), 5):
		var c := chunk_of_xz(packed[i], packed[i + 2])
		var arr: PackedInt32Array = by_chunk.get(c, PackedInt32Array())
		for j in 5:
			arr.append(packed[i + j])
		by_chunk[c] = arr   # assigned back, so this works whether arrays are copied or shared
	return by_chunk
