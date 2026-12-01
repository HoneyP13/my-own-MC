class_name BlockModels
extends RefCounted
## Your MeshLibrary, baked once at startup into plain arrays the chunk mesher can copy into a chunk mesh.
##
## A "model" is everything needed to draw and collide ONE block cell: its triangles (grouped by material,
## in block-local space, origin at the cell centre, so -0.5..0.5 like GridMap), and its collision boxes.
## Models are read-only after setup, so the mesher can use them from worker threads.
##
## Usage (once, after Registry has built its runtime ids):
##     models = BlockModels.from_library(terrain_library)
##     models.attach(Registry.runtime_blocks)
##     models.set_fluid_materials(fluid_library)
##
## Which model a cell uses: base mesh, or "<mesh>_lit" when the cell's lit bit is set, or the part mesh
## ("white_bed_head", "oak_door_top") for multi-part blocks (part index = order of BlockRules.parts()).

const NEVER := 6   ## "cull direction" of a triangle that is never hidden by a neighbour

## Direction order used everywhere: +X, -X, +Y, -Y, +Z, -Z
const DIRS: Array[Vector3i] = [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 1, 0), Vector3i(0, -1, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1)]


class Surface:
	var material: Material
	var pos := PackedVector3Array()
	var nrm := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()      # triangle list
	var cull := PackedByteArray()      # per triangle: 0..5 = lies on that cell boundary, NEVER = always drawn


class Model:
	var name := ""
	var is_unit := false    # the mesh is exactly one full cell
	var cube := false      # a unit cell AND the block is a full cube, so boundary faces may be culled
	var surfaces: Array = []         # of Surface
	var boxes: Array[AABB] = []      # collision boxes, block-local


var by_name := {}   # mesh name -> Model

# Per runtime block id (index 0 = air):
var base: Array = [null]
var lit: Array = [null]
var parts: Array = [[]]                    # Array of Model per id; empty = not a multi-part block
var occludes := PackedByteArray([0])       # 1 = hides the faces of neighbours (opaque full cube)
var full_solid := PackedByteArray([0])     # 1 = full cube you collide with (hides collision faces of neighbours)
var cull_same := PackedByteArray([0])      # 1 = see-through full cube: hide faces against the same block (glass, leaves)

var fluid_materials := {}   # &"water" / &"lava" -> Material

static var _fallback_material: Material


static func from_library(lib: MeshLibrary) -> BlockModels:
	var bm := BlockModels.new()
	for id in lib.get_item_list():
		var model := Model.new()
		model.name = lib.get_item_name(id)
		var mesh := lib.get_item_mesh(id)
		if mesh != null:
			_bake_mesh(model, mesh, lib.get_item_mesh_transform(id))
		_bake_shapes(model, lib.get_item_shapes(id))
		bm.by_name[model.name] = model
	return bm


## Connect models to blocks. `runtime_blocks` is Registry.runtime_blocks (index = runtime id, [0] = null).
func attach(runtime_blocks: Array) -> void:
	var n := runtime_blocks.size()
	base = []; lit = []; parts = []
	base.resize(n); lit.resize(n); parts.resize(n)
	occludes.resize(n); full_solid.resize(n); cull_same.resize(n)
	var warned := {}
	for rid in range(1, n):
		var def: BlockDef = runtime_blocks[rid]
		parts[rid] = []
		if def == null:
			continue
		var occ := occludes_of(def)
		occludes[rid] = 1 if occ else 0
		full_solid[rid] = 1 if (def.full_cube and def.collides) else 0
		cull_same[rid] = 1 if (def.full_cube and not occ) else 0
		if BlockRules.is_multi(def.id):
			var list := []
			for part: StringName in BlockRules.parts(def.id):
				var m: Model = by_name.get(BlockRules.part_mesh(def.id, part))
				if m == null and not warned.has(def.id):
					warned[def.id] = true
					push_warning("BlockModels: no mesh '%s' for %s" % [BlockRules.part_mesh(def.id, part), def.id])
				m = m if m != null else Model.new()
				m.cube = false
				list.append(m)
			parts[rid] = list
			continue
		var model: Model = by_name.get(def.mesh_name)
		if model == null:
			if not warned.has(def.id):
				warned[def.id] = true
				push_warning("BlockModels: block '%s' uses mesh '%s' which isn't in the library" % [def.id, def.mesh_name])
			continue
		model.cube = def.full_cube and model.is_unit
		base[rid] = model
		var lit_model: Model = by_name.get(def.mesh_name + "_lit")
		if lit_model != null:
			lit_model.cube = def.full_cube and lit_model.is_unit
			lit[rid] = lit_model


## Does this block hide the faces of the blocks next to it? Opaque full cubes do. Glass, ice and leaves are
## full cubes you can see through, so they don't. If your `transparent` flag already means that, the extra
## checks below are harmless; add anything else see-through here.
static func occludes_of(def: BlockDef) -> bool:
	if not def.full_cube or def.transparent:
		return false
	var id := String(def.id)
	if id.ends_with("_leaves") or id.ends_with("glass") or id == "ice" or id == "ice_block":
		return false
	return true


func model_for(cell: int) -> Model:
	var rid := cell & Cell.ID_MASK
	if rid >= base.size():
		return null
	var p: Array = parts[rid]
	if not p.is_empty():
		var i := Cell.part(cell)
		return p[i] if i < p.size() else p[0]
	if cell & Cell.LIT_BIT != 0:
		var l: Model = lit[rid]
		if l != null:
			return l
	return base[rid]


## Pass the fluid MeshLibrary. Water's material is taken from its "water_surface" (or "water") item, lava's
## from "lava". Call this BEFORE anything replaces those meshes with null.
func set_fluid_materials(fluid_lib: MeshLibrary) -> void:
	for pair in [[&"water", ["water_surface", "water"]], [&"lava", ["lava"]]]:
		for item_name: String in pair[1]:
			var id := fluid_lib.find_item_by_name(item_name)
			if id == -1:
				continue
			var mesh := fluid_lib.get_item_mesh(id)
			if mesh != null and mesh.get_surface_count() > 0 and mesh.surface_get_material(0) != null:
				fluid_materials[pair[0]] = mesh.surface_get_material(0)
				break


# --- Baking ---------------------------------------------------------------------------------------------------

static func _arrays_of(mesh: Mesh, surface: int) -> Array:
	if mesh is PrimitiveMesh:
		return (mesh as PrimitiveMesh).get_mesh_arrays()
	return mesh.surface_get_arrays(surface)


static func _bake_mesh(model: Model, mesh: Mesh, xform: Transform3D) -> void:
	var lo := Vector3(INF, INF, INF)
	var hi := Vector3(-INF, -INF, -INF)
	for s in mesh.get_surface_count():
		var arrays := _arrays_of(mesh, s)
		if arrays.is_empty() or arrays[Mesh.ARRAY_VERTEX] == null:
			continue
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var norms: Variant = arrays[Mesh.ARRAY_NORMAL]
		var uvs: Variant = arrays[Mesh.ARRAY_TEX_UV]
		var index: Variant = arrays[Mesh.ARRAY_INDEX]
		var surf := Surface.new()
		var mat := mesh.surface_get_material(s)
		if mat == null:
			if _fallback_material == null:
				_fallback_material = StandardMaterial3D.new()
			mat = _fallback_material
		surf.material = mat
		for i in verts.size():
			var v := xform * verts[i]
			surf.pos.append(v)
			surf.nrm.append((xform.basis * norms[i]).normalized() if norms != null else Vector3.UP)
			surf.uv.append(uvs[i] if uvs != null else Vector2.ZERO)
			lo = lo.min(v)
			hi = hi.max(v)
		if index != null:
			surf.idx = index
		else:
			for i in verts.size():
				surf.idx.append(i)
		for t in surf.idx.size() / 3:
			surf.cull.append(_tri_dir(surf.pos[surf.idx[t * 3]], surf.pos[surf.idx[t * 3 + 1]], surf.pos[surf.idx[t * 3 + 2]]))
		model.surfaces.append(surf)
	if not model.surfaces.is_empty():
		model.is_unit = lo.distance_to(Vector3(-0.5, -0.5, -0.5)) < 0.002 and hi.distance_to(Vector3(0.5, 0.5, 0.5)) < 0.002


## If all three corners lie on one face of the unit cell, which face (0..5); otherwise NEVER.
static func _tri_dir(a: Vector3, b: Vector3, c: Vector3) -> int:
	for axis in 3:
		for side in 2:
			var p := 0.5 if side == 0 else -0.5
			if absf(a[axis] - p) < 0.001 and absf(b[axis] - p) < 0.001 and absf(c[axis] - p) < 0.001:
				return axis * 2 + side
	return NEVER


static func _bake_shapes(model: Model, shapes: Array) -> void:
	var i := 0
	while i + 1 < shapes.size():
		var shape: Shape3D = shapes[i]
		var xf: Transform3D = shapes[i + 1]
		if shape is BoxShape3D:
			var size: Vector3 = (shape as BoxShape3D).size
			model.boxes.append(xf * AABB(-size * 0.5, size))
		elif shape != null:
			push_warning("BlockModels: '%s' has a %s collision shape; only BoxShape3D is supported, so it won't collide." % [model.name, shape.get_class()])
		i += 2
