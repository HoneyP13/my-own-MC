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
##     data[Vector3i cell] = { "facing": 0, "half": &"bottom" }           # stairs (the cell's shape/orientation is derived)
##     data[Vector3i cell] = { "turns": 1 }                               # trapdoor / fence gate (open is the cell's open bit)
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

func block_at(cell: Vector3i) -> BlockDef:
	return BlockLookup.block_of(world.chunks.get_cell(cell), Registry.runtime_blocks)


## A property's value: what's stored, else the schema's default, else null (the block has no such property).
func get_prop(cell: Vector3i, prop: StringName) -> Variant:
	var s: Dictionary = data.get(cell, {})
	if s.has(prop):
		return s[prop]
	var def := block_at(cell)
	var p: BlockProperty = def.get_property(prop) if def != null else null
	return p.default_value() if p != null else null


## Like set_state, but checked against the block's schema, and a value equal to the default isn't stored at all
## (saves stay small, and "no entry" always means "defaults").
func set_prop(cell: Vector3i, prop: StringName, value: Variant) -> void:
	var def := block_at(cell)
	var p: BlockProperty = def.get_property(prop) if def != null else null
	if p == null:
		push_warning("BlockStates: %s has no property '%s'" % [def.id if def != null else &"air", prop])
		return
	if not p.allows(value):
		push_warning("BlockStates: '%s' isn't a value of %s.%s (allowed: %s)" % [value, def.id, prop, p.values])
		return
	var s: Dictionary = data.get(cell, {})
	if value == p.default_value():
		s.erase(prop)
	else:
		s[prop] = value
	if s.is_empty():
		data.erase(cell)
	else:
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
	var kind := BlockRules.kind_for(block)
	match kind:
		&"door":
			if s.has("turns"):
				var hinge_left: bool = s.get("hinge", &"left") == &"left"
				var t: int = s["turns"] + BlockRules.mesh_turns(block.id) + (0 if not s.get("open", false) else (1 if hinge_left else -1))
				want = Cell.with_orientation(want, Orient.from_yaw_turns(posmod(t, 4)))
				# part number: 0 bottom / 1 top, +2 for the right-hinged meshes
				var half := 0 if s.get("part", &"bottom") == &"bottom" else 1
				want = Cell.with_part(want, half + (0 if hinge_left else 2))
		&"trapdoor", &"fence_gate":
			if s.has("turns"):
				want = Cell.with_orientation(want, Orient.from_yaw_turns(posmod(int(s["turns"]), 4)))
		&"stairs":
			if s.has("facing"):
				var pose := _stairs_pose(cell, int(s["facing"]), s["half"])
				want = Cell.with_orientation(Cell.with_part(want, pose["part"]), pose["orientation"])
	if want != value:
		world.chunks.set_cell(cell, want)

	if kind == &"fence":
		_update_fence(cell)
	else:
		_remove_overlay(cell)


func refresh_neighbors(cell: Vector3i) -> void:
	for n: Vector3i in world.NEIGHBORS:
		refresh(cell + n)


## Called when a chunk finishes loading. Rebuilds everything in it that isn't part of the mesh: states that were
## saved (lit furnaces, door poses, stair corners) and fence arms. Fences carry no saved state, so a chunk that came out
## of a save has to be searched for them; a freshly generated chunk can't contain any, so pass `scan_for_fences = false`.
## The cells along the border of the four neighbouring chunks are refreshed too, because a fence or stair sitting there
## was drawn while this chunk was still missing and has to see what is next to it now.
func refresh_chunk(chunk: Vector2i, scan_for_fences: bool) -> void:
	for cell: Vector3i in data.keys():
		var c := VoxelWorld.chunk_of_cell(cell)
		if c == chunk or (absi(c.x - chunk.x) + absi(c.y - chunk.y) == 1 and world.chunks.loaded.has(c)):
			refresh(cell)
	var fence_ids := {}
	for rid in range(1, Registry.runtime_blocks.size()):
		var def: BlockDef = Registry.runtime_blocks[rid]
		if def != null and BlockRules.kind_for(def) == &"fence":
			fence_ids[rid] = true
	if fence_ids.is_empty():
		return
	if scan_for_fences:
		_scan_fences(chunk, fence_ids, Vector2i.ZERO)
	for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		_scan_fences(chunk + d, fence_ids, d)


## Refresh every fence in `chunk`. `toward` != ZERO limits it to the column of cells along the edge that faces
## the neighbouring chunk in that direction (the one that just loaded).
func _scan_fences(chunk: Vector2i, fence_ids: Dictionary, toward: Vector2i) -> void:
	var cd: ChunkData = world.chunks.loaded.get(chunk)
	if cd == null:
		return
	var xs: Array = range(16)
	var zs: Array = range(16)
	if toward.x != 0: xs = [0 if toward.x > 0 else 15]
	if toward.y != 0: zs = [0 if toward.y > 0 else 15]
	var x0 := chunk.x * ChunkData.SIZE
	var z0 := chunk.y * ChunkData.SIZE
	var section_h := ChunkData.SECTION_VOLUME >> 8
	for si in ChunkData.SECTION_COUNT:
		if cd.is_section_empty(si):
			continue
		var sec := cd.sections[si]
		var y0 := ChunkData.MIN_Y + si * ChunkData.SECTION_HEIGHT
		for y in section_h:
			for lz: int in zs:
				for lx: int in xs:
					var i: int = lx | (lz << 4) | (y << 8)
					if fence_ids.has(sec[i] & Cell.ID_MASK):
						refresh(Vector3i(x0 + lx, y0 + y, z0 + lz))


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


func place_multi(block_id: StringName, origin: Vector3i, turns: int, extra: Dictionary = {}) -> void:
	# Where the parts go follows `turns`; how the meshes face also includes the block's own mesh_turns.
	var mesh_turns := turns + BlockRules.mesh_turns(block_id)
	var orientation := Orient.from_yaw_turns(posmod(mesh_turns, 4))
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
		var st := {"block": block_id, "part": part, "origin": origin, "turns": turns}
		st.merge(extra)                  # e.g. a door's "hinge"
		data[c] = st
		placed.append(c)
	for c in placed:
		refresh(c)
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
	return BlockRules.fence_connects(b, world.NEEDS_SUPPORT)


## Which sides of a fence connect (bit i = SIDES[i]). Also what InteractionBoxes builds its arms from.
func fence_mask(cell: Vector3i) -> int:
	var mask := 0
	for i in SIDES.size():
		if _connects(cell + SIDES[i]):
			mask |= 1 << i
	return mask


func _update_fence(cell: Vector3i) -> void:
	var mask := fence_mask(cell)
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
	var arm := _fence_arm(cell)       # the fence's own "<id>_side" model, or null (then plain boxes)
	for i in SIDES.size():
		if mask & (1 << i) == 0: continue
		var dir := Vector3(SIDES[i])
		var shape := BoxShape3D.new()
		shape.size = Vector3(0.25 if dir.x == 0.0 else 0.5, 1.5, 0.25 if dir.z == 0.0 else 0.5)
		var cs := CollisionShape3D.new()
		cs.shape = shape
		cs.position = dir * 0.25 + Vector3(0, 0.25, 0)   # cell centre is y=0, so 1.5 tall from the floor
		body.add_child(cs)
		if arm != null:
			var mi := MeshInstance3D.new()
			mi.mesh = arm
			mi.basis = Basis(Vector3.UP, atan2(-dir.x, -dir.z))    # the model faces north (-Z)
			root.add_child(mi)
			continue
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


## One arm, as an ArrayMesh built from the fence's "<mesh>_side" library item (same atlas and UVs as every
## other block, so it looks right). Cached per mesh name. null if the library has no such item.
var _arm_cache := {}

func _fence_arm(cell: Vector3i) -> ArrayMesh:
	var block: BlockDef = BlockLookup.block_of(world.chunks.get_cell(cell), Registry.runtime_blocks)
	if block == null:
		return null
	var key: StringName = StringName(String(block.mesh_name) + "_side")
	if _arm_cache.has(key):
		return _arm_cache[key]
	var model: BlockModels.Model = world.chunks.models.by_name.get(String(key))
	var mesh: ArrayMesh = null
	if model != null and not model.surfaces.is_empty():
		mesh = ArrayMesh.new()
		for s: BlockModels.Surface in model.surfaces:
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = s.pos
			arrays[Mesh.ARRAY_NORMAL] = s.nrm
			arrays[Mesh.ARRAY_TEX_UV] = s.uv
			arrays[Mesh.ARRAY_INDEX] = s.idx
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			mesh.surface_set_material(mesh.get_surface_count() - 1, s.material)
	_arm_cache[key] = mesh
	return mesh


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



## Give a freshly placed single-cell block its state (stairs facing, trapdoor turns...). Call refresh(cell) afterwards.
func init_state(cell: Vector3i, state: Dictionary) -> void:
	data[cell] = state.duplicate()


func interact(cell: Vector3i, player: Player) -> bool:
	var block: BlockDef = BlockLookup.block_of(world.chunks.get_cell(cell), Registry.runtime_blocks)
	if block == null: return false
	match BlockRules.kind_for(block):
		&"door":
			if block.id == &"iron_door": return false    # redstone only
			var now := _toggle_open(cell)
			_play_open_sound(cell, block, now)
			return true
		&"trapdoor", &"fence_gate":
			if String(block.id).begins_with("iron_"): return false
			var now := _toggle_cell_open(cell, block, player)
			_play_open_sound(cell, block, now)
			return true
	return false


func _play_open_sound(cell: Vector3i, block: BlockDef, opened: bool) -> void:
	var group := "wooden_door"
	match BlockRules.kind_for(block):
		&"trapdoor": group = "wooden_trapdoor"
		&"fence_gate": group = "fence_gate"
	Sfx.play_at("block/%s/%s" % [group, "open" if opened else "close"],
			world.cell_center(cell), world, 0.0, 0.05)


func _toggle_open(cell: Vector3i) -> bool:
	var now: bool = not get_state(cell).get("open", false)
	for c in cells_of(cell):
		set_state(c, &"open", now)
	return now


## Trapdoors and gates keep "open" in the cell's own bit (BlockModels swaps to the "<mesh>_open" model).
## A gate swings AWAY from whoever opens it, so if you stand on the side it would swing toward, it turns round first.
func _toggle_cell_open(cell: Vector3i, block: BlockDef, player: Player) -> bool:
	var value: int = world.chunks.get_cell(cell)
	var now := not Cell.is_open(value)
	if now and BlockRules.kind_for(block) == &"fence_gate" and data.has(cell) and data[cell].has("turns"):
		var t: int = data[cell]["turns"]
		var swing := Vector3i((Basis(Vector3.UP, t * PI / 2.0) * Vector3(0, 0, 1)).round())
		if (player.global_position - world.cell_center(cell)).dot(Vector3(swing)) > 0.0:
			data[cell]["turns"] = posmod(t + 2, 4)
	world.chunks.set_cell(cell, Cell.with_open(value, now))
	refresh(cell)
	return now


# --- Doors: which side the hinge goes on ------------------------------------------------------------------------------

func _is_door_bottom(cell: Vector3i) -> bool:
	var b: BlockDef = BlockLookup.block_of(world.chunks.get_cell(cell), Registry.runtime_blocks)
	return b != null and BlockRules.kind_for(b) == &"door" and get_state(cell).get("part", &"") == &"bottom"


func _full_solid(cell: Vector3i) -> bool:
	var b: BlockDef = BlockLookup.block_of(world.chunks.get_cell(cell), Registry.runtime_blocks)
	return b != null and b.full_cube and b.collides


## Vanilla's rule: a new door next to an existing one pairs with it (a double door); otherwise the hinge goes toward
## the side with more wall; otherwise toward the half of the block you clicked. `frac` is where in the cell the click was.
func door_hinge(block_id: StringName, origin: Vector3i, turns: int, frac: Vector3) -> StringName:
	var t := turns + BlockRules.mesh_turns(block_id)
	var left := Vector3i((Basis(Vector3.UP, t * PI / 2.0) * Vector3(0, 0, 1)).round())   # where the left hinge corner is
	var door_left := _is_door_bottom(origin + left)
	var door_right := _is_door_bottom(origin - left)
	var wall := 0
	for y in [0, 1]:
		var up := Vector3i(0, y, 0)
		wall -= 1 if _full_solid(origin + left + up) else 0
		wall += 1 if _full_solid(origin - left + up) else 0
	if (not door_left or door_right) and wall <= 0:
		if (not door_right or door_left) and wall >= 0:
			return &"left" if (frac - Vector3(0.5, 0.5, 0.5)).dot(Vector3(left)) >= 0.0 else &"right"
		return &"left"
	return &"right"


# --- Stairs --------------------------------------------------------------------------------------------------------------
# A stair's state is just its facing (an index into BlockRules.STAIR_DIRS: the side its tall back is on) and its half.
# The straight / inner / outer shape comes from the stairs around it, the way vanilla does it, and is stored in the cell's
# part number, so refresh() re-derives it whenever a neighbour is placed or broken.
#
# The library's "_outer" mesh has its tall corner on the +Z side of a stair facing +X (to its RIGHT), and "_inner" has its
# extra block on the same side, so a LEFT corner is the same mesh turned one quarter-turn further. Upside-down stairs are
# the same meshes turned over.

func _stair_at(cell: Vector3i) -> Dictionary:
	var b: BlockDef = BlockLookup.block_of(world.chunks.get_cell(cell), Registry.runtime_blocks)
	if b == null or BlockRules.kind_for(b) != &"stairs":
		return {}
	var s := get_state(cell)
	return s if s.has("facing") else {}


## False if the stair next to us (on the side `face`) already faces our way, which would make a corner pointless.
func _can_take_shape(q: int, half: StringName, neighbor: Vector3i) -> bool:
	var n := _stair_at(neighbor)
	return n.is_empty() or int(n["facing"]) != q or n["half"] != half


func _stairs_pose(cell: Vector3i, q: int, half: StringName) -> Dictionary:
	var dirs := BlockRules.STAIR_DIRS
	var shape := 0          # 0 straight, 1 inner corner, 2 outer corner
	var left := false
	var ahead := _stair_at(cell + dirs[q])                 # a stair in front of us, running sideways: we turn into an outer corner
	if not ahead.is_empty() and ahead["half"] == half and int(ahead["facing"]) % 2 != q % 2 \
			and _can_take_shape(q, half, cell + dirs[(int(ahead["facing"]) + 2) % 4]):
		shape = 2
		left = int(ahead["facing"]) == (q + 1) % 4
	else:
		var behind := _stair_at(cell - dirs[q])            # one behind us, running sideways: an inner corner
		if not behind.is_empty() and behind["half"] == half and int(behind["facing"]) % 2 != q % 2 \
				and _can_take_shape(q, half, cell + dirs[int(behind["facing"])]):
			shape = 1
			left = int(behind["facing"]) == (q + 1) % 4
	var r := q + (1 if (left and shape != 0) else 0)       # left corners: one more quarter-turn
	var b: Basis
	if half == &"top":
		var turns := q if shape == 0 else r - 1
		b = Basis(Vector3.UP, turns * PI / 2.0) * Basis(Vector3.RIGHT, PI)
	else:
		b = Basis(Vector3.UP, (q if shape == 0 else r) * PI / 2.0)
	return {"part": shape, "orientation": Orient.from_basis(BlockRules.snap_basis(b))}


func on_neighbor_changed(cell, from): pass
func on_tick(cell): pass
func on_placed(cell): pass
func on_broken(cell): pass
