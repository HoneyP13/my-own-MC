class_name BlockStates
extends Node
## Per-cell block state for the voxel world.
##
## A cell stores a block, an orientation, a part number and a few flag bits (see Cell). Anything more, like
## "this furnace is lit", "which way this door is hinged" or "this fence connects north", lives here, in `data`:
##
##     data[Vector3i cell] = { "lit": true }                              # furnace
##     data[Vector3i cell] = { "block": &"bed", "part": &"head",          # one half of a bed
##                             "origin": Vector3i(...), "turns": 1 }
##
## States change what a cell LOOKS like in two ways:
##   1. Variant meshes: the cell's lit bit / part number / orientation are set ("furnace" <-> "furnace_lit",
##      a door swinging open). The cell is stored in the chunk, so that saves for free.
##   2. Overlays: extra nodes drawn on top (fence arms), rebuilt when their chunk loads.

var world: Node3D      # world.gd
var data := {}         # Vector3i -> Dictionary
var _overlays := {}    # Vector3i -> Node3D

const SIDES: Array[Vector3i] = [Vector3i.RIGHT, Vector3i.LEFT, Vector3i.BACK, Vector3i.FORWARD]


func setup(p_world: Node3D) -> void:
	world = p_world


# --- Reading and writing state -----------------------------------------------

func get_state(cell: Vector3i) -> Dictionary:
	return data.get(cell, {})


func set_state(cell: Vector3i, key: StringName, value: Variant) -> void:
	var s: Dictionary = data.get(cell, {})
	if s.has(key) and s[key] == value:
		return
	s[key] = value
	data[cell] = s
	refresh(cell)


func erase(cell: Vector3i) -> void:
	data.erase(cell)
	_remove_overlay(cell)


func clear() -> void:
	data.clear()
	for n: Node in _overlays.values():
		n.queue_free()
	_overlays.clear()


## For saving. Vector3i / StringName / bool all survive FileAccess.store_var().
func pack() -> Dictionary:
	return data.duplicate(true)


func unpack(saved: Dictionary) -> void:
	clear()
	data = saved.duplicate(true)    # overlays come back as their chunks load (see refresh_chunk)


# --- Turning state into visuals -----------------------------------------------

## Re-pick the mesh and overlays for one cell. Call it after anything that could change how the
## cell looks: its own state, or a neighbour being placed or broken (fences care about that).
func refresh(cell: Vector3i) -> void:
	var value: int = world.chunks.get_cell(cell)
	var block: BlockDef = BlockLookup.block_of(value, Registry.runtime_blocks)
	if block == null:
		_remove_overlay(cell)
		return

	var s := get_state(cell)
	var want := value
	if not BlockRules.is_multi(block.id):          # a multi-part block carries its part number in the cell already
		want = Cell.with_lit(want, s.get("lit", false))
	if BlockRules.kind_of(block.id) == &"door" and s.has("turns"):
		var t: int = s["turns"] + BlockRules.mesh_turns(block.id) + (0 if not s.get("open", false) else (1 if s.get("hinge", &"left") == &"left" else -1))
		want = Cell.with_orientation(want, Orient.from_yaw_turns(t))
	if want != value:
		world.chunks.set_cell(cell, want)

	if BlockRules.kind_of(block.id) == &"fence":
		_update_fence(cell)
	else:
		_remove_overlay(cell)


func refresh_neighbors(cell: Vector3i) -> void:
	for n: Vector3i in world.NEIGHBORS:
		refresh(cell + n)


## Called when a chunk finishes loading. Rebuilds everything in it that isn't part of the mesh: states that were
## saved (lit furnaces, door poses) and fence arms. Fences carry no saved state, so a chunk that came out of a save
## has to be searched for them; a freshly generated chunk can't contain any, so pass `scan_for_fences = false` for those.
func refresh_chunk(chunk: Vector2i, scan_for_fences: bool) -> void:
	for cell: Vector3i in data.keys():
		if VoxelWorld.chunk_of_cell(cell) == chunk:
			refresh(cell)
	if not scan_for_fences:
		return
	var cd: ChunkData = world.chunks.loaded.get(chunk)
	if cd == null:
		return
	var fence_ids := {}
	for rid in range(1, Registry.runtime_blocks.size()):
		var def: BlockDef = Registry.runtime_blocks[rid]
		if def != null and BlockRules.kind_of(def.id) == &"fence":
			fence_ids[rid] = true
	if fence_ids.is_empty():
		return
	var x0 := chunk.x * ChunkData.SIZE
	var z0 := chunk.y * ChunkData.SIZE
	for si in ChunkData.SECTION_COUNT:
		if cd.is_section_empty(si):
			continue
		var sec := cd.sections[si]
		var y0 := ChunkData.MIN_Y + si * ChunkData.SECTION_HEIGHT
		for i in ChunkData.SECTION_VOLUME:
			if fence_ids.has(sec[i] & Cell.ID_MASK):
				refresh(Vector3i(x0 + (i & 15), y0 + (i >> 8), z0 + ((i >> 4) & 15)))


## The chunk is going away: overlays are nodes, not cells, so they have to be removed by hand.
func remove_overlays_in_chunk(chunk: Vector2i) -> void:
	for cell: Vector3i in _overlays.keys():
		if VoxelWorld.chunk_of_cell(cell) == chunk:
			_remove_overlay(cell)


# --- Multi-cell blocks -----------------------------------------------------------

func can_place_multi(block_id: StringName, origin: Vector3i, turns: int, player: Player) -> bool:
	for part: StringName in BlockRules.parts(block_id):
		var c := origin + BlockRules.part_offset(block_id, part, turns)
		if c.y < world.MIN_BUILD_HEIGHT or c.y > world.MAX_BUILD_HEIGHT:
			return false
		if world.chunks.get_cell(c) & Cell.ID_MASK != 0 or world.is_solid_at(c):
			return false
		if world._cell_overlaps_player(c, player):
			return false
	return true


func place_multi(block_id: StringName, origin: Vector3i, turns: int) -> void:
	# Where the parts go follows `turns`; how the meshes face also includes the block's own mesh_turns.
	var mesh_turns := turns + BlockRules.mesh_turns(block_id)
	var orientation := Orient.from_yaw_turns(mesh_turns)
	var rid: int = Registry.runtime_of.get(block_id, 0)
	if rid == 0:
		push_warning("BlockStates: %s isn't a registered block" % block_id)
		return
	var placed: Array[Vector3i] = []
	var parts := BlockRules.parts(block_id)
	for i in parts.size():
		var part: StringName = parts[i]
		var c := origin + BlockRules.part_offset(block_id, part, turns)
		world.chunks.set_cell(c, Cell.make(rid, orientation, i))   # the part number picks the mesh (see BlockModels.model_for)
		data[c] = {"block": block_id, "part": part, "origin": origin, "turns": turns}
		placed.append(c)
	for c in placed:
		refresh_neighbors(c)


## Every cell that belongs to the same block as `cell` (just [cell] for ordinary blocks).
func cells_of(cell: Vector3i) -> Array[Vector3i]:
	var s := get_state(cell)
	var out: Array[Vector3i] = [cell]
	if not s.has("origin"):
		return out
	var block_id: StringName = s["block"]
	for part: StringName in BlockRules.parts(block_id):
		var c: Vector3i = s["origin"] + BlockRules.part_offset(block_id, part, s["turns"])
		if c != cell:
			out.append(c)
	return out


# --- Fences ------------------------------------------------------------------------

func _connects(cell: Vector3i) -> bool:
	var b: BlockDef = BlockLookup.block_of(world.chunks.get_cell(cell), Registry.runtime_blocks)
	return b != null and BlockRules.fence_connects(b.id, world.NEEDS_SUPPORT)


func _update_fence(cell: Vector3i) -> void:
	var mask := 0
	for i in SIDES.size():
		if _connects(cell + SIDES[i]):
			mask |= 1 << i
	var existing: Node3D = _overlays.get(cell)
	if existing != null and existing.get_meta("mask", -1) == mask:
		return
	_remove_overlay(cell)
	if mask == 0:
		return

	var root := Node3D.new()
	root.set_meta("mask", mask)
	var body := StaticBody3D.new()
	body.collision_layer = 1    # the terrain layer
	body.collision_mask = 0
	root.add_child(body)
	add_child(root)
	root.global_position = Vector3(cell) + Vector3(0.5, 0.5, 0.5)
	var mat := _fence_material(cell)
	for i in SIDES.size():
		if mask & (1 << i) == 0: continue
		var dir := Vector3(SIDES[i])
		var shape := BoxShape3D.new()
		shape.size = Vector3(0.25 if dir.x == 0.0 else 0.5, 1.5, 0.25 if dir.z == 0.0 else 0.5)
		var cs := CollisionShape3D.new()
		cs.shape = shape
		cs.position = dir * 0.25 + Vector3(0, 0.25, 0)   # cell centre is y=0, so 1.5 tall from the floor
		body.add_child(cs)
		for y in [-0.03, 0.34]:    # the two rails
			var bar := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(
				0.375 if dir.x != 0.0 else 0.1,
				0.19,
				0.375 if dir.z != 0.0 else 0.1)
			box.material = mat
			bar.mesh = box
			bar.position = dir * 0.3125 + Vector3(0, y, 0)
			root.add_child(bar)
	_overlays[cell] = root


## The arms borrow the fence post's own material, so they match whatever texture you gave it.
func _fence_material(cell: Vector3i) -> Material:
	var block: BlockDef = BlockLookup.block_of(world.chunks.get_cell(cell), Registry.runtime_blocks)
	if block != null:
		var model: BlockModels.Model = world.chunks.models.by_name.get(block.mesh_name)
		if model != null and not model.surfaces.is_empty():
			var m: Material = model.surfaces[0].material
			if m != null:
				return m
	var fallback := StandardMaterial3D.new()
	fallback.albedo_color = Color(0.55, 0.4, 0.22)
	return fallback


func _remove_overlay(cell: Vector3i) -> void:
	var n: Node = _overlays.get(cell)
	if n != null:
		n.queue_free()
		_overlays.erase(cell)



func interact(cell: Vector3i, player: Player) -> bool:
	var block: BlockDef = BlockLookup.block_of(world.chunks.get_cell(cell), Registry.runtime_blocks)
	if block == null: return false
	match BlockRules.kind_of(block.id):
		&"door":
			if block.id == &"iron_door": return false    # redstone only
			_toggle_open(cell)
			return true
	return false


func _toggle_open(cell: Vector3i) -> void:
	var now: bool = not get_state(cell).get("open", false)
	for c in cells_of(cell):          # bottom and top halves together
		set_state(c, &"open", now)


func on_neighbor_changed(cell, from): pass
func on_tick(cell): pass
func on_placed(cell): pass
func on_broken(cell): pass
