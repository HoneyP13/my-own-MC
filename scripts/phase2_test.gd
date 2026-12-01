extends SceneTree
## Run:  godot --headless --path <project> -s res://tests/phase2_test.gd
## Needs BlockDef, BlockRules and a Registry autoload (a stub is fine).

var failures := 0


func check(ok: bool, what: String) -> void:
	if ok:
		print("  ok    ", what)
	else:
		failures += 1
		print("  FAIL  ", what)


func _block(id: StringName, mesh: String, full := true, collides := true, transparent := false) -> BlockDef:
	var d := BlockDef.new()
	d.id = id
	d.mesh_name = mesh
	d.full_cube = full
	d.collides = collides
	d.transparent = transparent
	return d


func _box_item(lib: MeshLibrary, item_name: String, size: Vector3, mat: Material, shape := true) -> int:
	var id := lib.get_last_unused_item_id()
	lib.create_item(id)
	lib.set_item_name(id, item_name)
	var m := BoxMesh.new()
	m.size = size
	m.material = mat
	lib.set_item_mesh(id, m)
	if shape:
		var bs := BoxShape3D.new()
		bs.size = size
		lib.set_item_shapes(id, [bs, Transform3D.IDENTITY])
	return id


func _count_tris(res: ChunkMesher.Result) -> int:
	return res.triangles


func _snap_of(cells: Dictionary) -> PackedInt32Array:
	## cells: Vector3i (0..15) -> cell value, written into an otherwise empty chunk's section 0
	var c := ChunkData.new(Vector2i.ZERO)
	for pos: Vector3i in cells:
		c.set_cell(pos.x, pos.y, pos.z, cells[pos], false)
	return ChunkMesher.snapshot(c, 0, null, null, null, null)


func _init() -> void:
	var mat_stone := StandardMaterial3D.new()
	var mat_glass := StandardMaterial3D.new()
	var mat_log := StandardMaterial3D.new()
	var mat_torch := StandardMaterial3D.new()
	var mat_water := StandardMaterial3D.new()
	var lib := MeshLibrary.new()
	_box_item(lib, "stone", Vector3.ONE, mat_stone)
	_box_item(lib, "glass", Vector3.ONE, mat_glass)
	_box_item(lib, "oak_log", Vector3.ONE, mat_log)
	_box_item(lib, "torch", Vector3(0.2, 0.6, 0.2), mat_torch, false)
	_box_item(lib, "fence", Vector3.ONE, mat_stone)
	var fence_id := lib.find_item_by_name("fence")
	lib.set_item_shapes(fence_id, [_shape(Vector3(1, 1, 1)), Transform3D(Basis.from_scale(Vector3(0.25, 1.5, 0.25)), Vector3(0, 0.5, 0))])

	var fluid_lib := MeshLibrary.new()
	_box_item(fluid_lib, "water_surface", Vector3.ONE, mat_water, false)

	# Block table, runtime ids 1..: stone, glass, oak_log, torch, fence
	var defs: Array = [null,
		_block(&"stone", "stone"),
		_block(&"glass", "glass", true, true, true),
		_block(&"oak_log", "oak_log"),
		_block(&"torch", "torch", false, false),
		_block(&"oak_fence", "fence", false, true)]
	var models := BlockModels.from_library(lib)
	models.attach(defs)
	models.set_fluid_materials(fluid_lib)
	var STONE := Cell.make(1)
	var GLASS := Cell.make(2)
	var LOG := Cell.make(3)
	var TORCH := Cell.make(4)
	var FENCE := Cell.make(5)

	print("Baking")
	check(models.by_name.has("stone") and models.by_name["stone"].is_unit, "stone is a unit cube")
	check(not models.by_name["torch"].is_unit, "torch is not a unit cube")
	check(models.by_name["stone"].surfaces[0].pos.size() == 24 and models.by_name["stone"].surfaces[0].idx.size() == 36, "box has 24 verts, 12 triangles")
	var dirs := {}
	for c in models.by_name["stone"].surfaces[0].cull:
		dirs[c] = int(dirs.get(c, 0)) + 1
	check(dirs.size() == 6 and dirs.values().all(func(n): return n == 2), "each of the 6 faces has 2 boundary triangles")
	check(models.occludes[1] == 1 and models.occludes[2] == 0 and models.occludes[4] == 0, "stone occludes; glass and torch don't")
	check(models.fluid_materials.get(&"water") == mat_water, "water material found")
	check(models.by_name["fence"].boxes.size() == 1 and absf(models.by_name["fence"].boxes[0].size.y - 1.5) < 0.001, "fence collision box is the scaled one")

	print("Culling")
	var r := ChunkMesher.build_section(_snap_of({Vector3i(5, 5, 5): STONE}), Vector3i.ZERO, models)
	check(r.triangles == 12, "lone stone: 12 triangles (got %d)" % r.triangles)
	check(r.collision.size() == 36, "lone stone: 12 collision triangles (got %d verts)" % r.collision.size())
	r = ChunkMesher.build_section(_snap_of({Vector3i(5, 5, 5): STONE, Vector3i(6, 5, 5): STONE}), Vector3i.ZERO, models)
	check(r.triangles == 20, "two touching stones: 20 triangles (got %d)" % r.triangles)
	check(r.collision.size() == 60, "two touching stones: 20 collision triangles (got %d verts)" % r.collision.size())
	var cube := {}
	for x in range(4, 7):
		for y in range(4, 7):
			for z in range(4, 7):
				cube[Vector3i(x, y, z)] = STONE
	r = ChunkMesher.build_section(_snap_of(cube), Vector3i.ZERO, models)
	check(r.triangles == 108, "3x3x3 stone cube: only the 54 outer faces = 108 triangles (got %d)" % r.triangles)
	r = ChunkMesher.build_section(_snap_of({Vector3i(5, 5, 5): STONE, Vector3i(6, 5, 5): GLASS}), Vector3i.ZERO, models)
	check(r.triangles == 12 + 10, "stone beside glass: stone keeps its face, glass hides its own (got %d)" % r.triangles)
	r = ChunkMesher.build_section(_snap_of({Vector3i(5, 5, 5): GLASS, Vector3i(6, 5, 5): GLASS}), Vector3i.ZERO, models)
	check(r.triangles == 20, "glass beside glass culls the shared faces (got %d)" % r.triangles)
	r = ChunkMesher.build_section(_snap_of({Vector3i(5, 5, 5): STONE, Vector3i(6, 5, 5): TORCH}), Vector3i.ZERO, models)
	check(r.triangles == 12 + 12, "a torch hides nothing and is never culled: 12 + 12 triangles (got %d)" % r.triangles)
	check(r.collision.size() == 12 * 3, "only the stone collides, and its face toward the torch stays (got %d verts)" % r.collision.size())
	r = ChunkMesher.build_section(_snap_of({Vector3i(5, 5, 5): TORCH}), Vector3i.ZERO, models)
	check(r.collision.is_empty(), "a torch alone has no collision")
	r = ChunkMesher.build_section(_snap_of({Vector3i(5, 5, 5): FENCE, Vector3i(5, 6, 5): STONE}), Vector3i.ZERO, models)
	check(r.collision.size() > 0, "fence post collides")
	var surfaces_by_mat := {}
	r = ChunkMesher.build_section(_snap_of({Vector3i(1, 1, 1): STONE, Vector3i(3, 1, 1): GLASS, Vector3i(5, 1, 1): LOG}), Vector3i.ZERO, models)
	check(r.surfaces.size() == 3, "one surface per material (got %d)" % r.surfaces.size())

	print("Orientation and per-vertex data")
	var o := Orient.from_yaw_turns(1)
	r = ChunkMesher.build_section(_snap_of({Vector3i(5, 5, 5): Cell.make(3, o)}), Vector3i(32, 0, -16), models)
	var arr: Array = r.surfaces[0]["arrays"]
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var c0: PackedFloat32Array = arr[Mesh.ARRAY_CUSTOM0]
	var uv2: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV2]
	var inside := true
	for v in verts:
		if v.x < 5 - 0.001 or v.x > 6.001 or v.y < 5 - 0.001 or v.y > 6.001 or v.z < 5 - 0.001 or v.z > 6.001:
			inside = false
	check(inside, "turned vertices stay inside their cell")
	var w_ok := true
	var local_ok := true
	for i in verts.size():
		if c0[i * 4 + 3] != 1.0:
			w_ok = false
		if absf(absf(c0[i * 4]) - 0.5) > 0.001 or absf(absf(c0[i * 4 + 1]) - 0.5) > 0.001 or absf(absf(c0[i * 4 + 2]) - 0.5) > 0.001:
			local_ok = false
	check(w_ok, "CUSTOM0.w marks a chunk mesh")
	check(local_ok, "CUSTOM0 keeps the unturned local vertex")
	check(uv2[0].is_equal_approx(Vector2(32 + 5.5, -16 + 5.5)), "UV2 is the cell centre in world x/z (got %s)" % uv2[0])
	# The turned and unturned positions must actually differ for some vertex.
	var differs := false
	for i in verts.size():
		var local := Vector3(c0[i * 4], c0[i * 4 + 1], c0[i * 4 + 2])
		if not (verts[i] - Vector3(5.5, 5.5, 5.5)).is_equal_approx(local):
			differs = true
	check(differs, "a quarter-turned log has vertices that moved")

	print("Fluids")
	var WATER := Cell.with_fluid(Cell.AIR, 8)
	r = ChunkMesher.build_section(_snap_of({Vector3i(5, 5, 5): WATER}), Vector3i.ZERO, models)
	check(r.triangles == 12, "lone water cell: 6 faces (got %d)" % r.triangles)
	r = ChunkMesher.build_section(_snap_of({Vector3i(5, 5, 5): WATER, Vector3i(5, 6, 5): WATER}), Vector3i.ZERO, models)
	check(r.triangles == 20, "two stacked water cells share a hidden face (got %d)" % r.triangles)
	r = ChunkMesher.build_section(_snap_of({Vector3i(5, 5, 5): WATER, Vector3i(6, 5, 5): STONE}), Vector3i.ZERO, models)
	check(r.triangles == 10 + 12, "water beside stone: water loses the face against the stone (10), stone keeps all 12 (got %d)" % r.triangles)
	var waterlogged := Cell.with_fluid(FENCE, 8)
	r = ChunkMesher.build_section(_snap_of({Vector3i(5, 5, 5): waterlogged}), Vector3i.ZERO, models)
	check(r.surfaces.size() == 2, "a waterlogged fence draws both the fence and the water")

	print("Chunk borders")
	var a := ChunkData.new(Vector2i(0, 0))
	var b := ChunkData.new(Vector2i(1, 0))
	a.set_cell(15, 5, 5, STONE, false)
	b.set_cell(0, 5, 5, STONE, false)
	var snap := ChunkMesher.snapshot(a, 0, null, b, null, null)
	r = ChunkMesher.build_section(snap, Vector3i.ZERO, models)
	check(r.triangles == 10, "a stone against a neighbouring chunk hides that face (got %d)" % r.triangles)
	snap = ChunkMesher.snapshot(a, 0, null, null, null, null)
	r = ChunkMesher.build_section(snap, Vector3i.ZERO, models)
	check(r.triangles == 12, "with no neighbour loaded the face is drawn (got %d)" % r.triangles)
	var up := ChunkData.new(Vector2i(0, 0))
	up.set_cell(5, 15, 5, STONE, false)
	up.set_cell(5, 16, 5, STONE, false)   # section 1
	r = ChunkMesher.build_section(ChunkMesher.snapshot(up, 0, null, null, null, null), Vector3i.ZERO, models)
	check(r.triangles == 10, "section 0 sees the stone on top of it in section 1 (got %d)" % r.triangles)

	print("SectionView")
	var view := SectionView.new()
	r = ChunkMesher.build_section(_snap_of({Vector3i(5, 5, 5): STONE, Vector3i(1, 1, 1): LOG}), Vector3i.ZERO, models)
	view.apply(r)
	check(view.mesh_instance.mesh != null and view.mesh_instance.mesh.get_surface_count() == 2, "ArrayMesh gets one surface per material")
	check(view.shape_node.shape is ConcavePolygonShape3D, "collision shape built")
	view.free()

	print("")
	print("FAILED: %d" % failures if failures > 0 else "ALL PASSED")
	quit(1 if failures > 0 else 0)


func _shape(size: Vector3) -> BoxShape3D:
	var s := BoxShape3D.new()
	s.size = size
	return s
