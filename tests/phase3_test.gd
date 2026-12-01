extends Node
## Run:  godot --headless --path <project> res://tests/phase3_test.tscn
## (as a scene, not with -s, so your Registry autoload exists when BlockRules is compiled)

var failures := 0


func check(ok: bool, what: String) -> void:
	if ok:
		print("  ok    ", what)
	else:
		failures += 1
		print("  FAIL  ", what)


const NAMES: Array[StringName] = [&"bedrock", &"stone", &"dirt", &"grass_block", &"sand", &"clay", &"gravel",
	&"snow_block", &"diamond_ore", &"emerald_ore", &"gold_ore", &"lapis_lazuli_ore", &"redstone_ore",
	&"iron_ore", &"coal_ore", &"oak_leaves", &"oak_log", &"ice", &"cornflower", &"short_grass", &"poppy",
	&"pumpkin", &"cactus", &"furnace", &"white_bed"]
const NOT_FULL: Array[StringName] = [&"cornflower", &"short_grass", &"poppy", &"cactus", &"white_bed"]
const NO_COLLISION: Array[StringName] = [&"cornflower", &"short_grass", &"poppy"]


func _make_world(shift := 0) -> Dictionary:
	var lib := MeshLibrary.new()
	var defs: Array = [null]
	for i in shift:
		var extra := BlockDef.new()
		extra.id = StringName("extra%d" % i)
		extra.mesh_name = "stone"
		defs.append(extra)
	var of := {}
	for n in NAMES:
		var id := lib.get_last_unused_item_id()
		lib.create_item(id)
		lib.set_item_name(id, String(n))
		var m := BoxMesh.new()
		m.material = StandardMaterial3D.new()
		lib.set_item_mesh(id, m)
		var bs := BoxShape3D.new()
		lib.set_item_shapes(id, [bs, Transform3D.IDENTITY])
		var d := BlockDef.new()
		d.id = n
		d.mesh_name = String(n)
		d.full_cube = not (n in NOT_FULL)
		d.collides = not (n in NO_COLLISION)
		d.transparent = n == &"oak_leaves"
		of[n] = defs.size()
		defs.append(d)
	var flib := MeshLibrary.new()
	var wid := flib.get_last_unused_item_id()
	flib.create_item(wid)
	flib.set_item_name(wid, "water_surface")
	var wm := PlaneMesh.new()
	wm.material = StandardMaterial3D.new()
	flib.set_item_mesh(wid, wm)
	var lid := flib.get_last_unused_item_id()
	flib.create_item(lid)
	flib.set_item_name(lid, "lava")
	var lm := BoxMesh.new()
	lm.material = StandardMaterial3D.new()
	flib.set_item_mesh(lid, lm)
	var models := BlockModels.from_library(lib)
	models.attach(defs)
	models.set_fluid_materials(flib)
	return {"lib": lib, "flib": flib, "defs": defs, "ids": of, "models": models}


func _vw(w: Dictionary, gen: TerrainGenerator) -> VoxelWorld:
	var vw := VoxelWorld.new()
	add_child(vw)
	vw.setup(gen, w["models"], w["defs"], w["ids"])
	return vw


func _ready() -> void:
	await get_tree().process_frame
	_run()


func _run() -> void:
	var w := _make_world()
	var ids: Dictionary = w["ids"]
	var gen := TerrainGenerator.new(777, 10)

	print("Loading and drawing")
	var vw := _vw(w, gen)
	vw.load_around_chunk(Vector2i(0, 0), 2)
	check(vw.loaded.size() == 25, "5x5 chunks loaded")
	vw.flush_meshes()
	check(vw.view_count() > 0, "sections got meshes (%d)" % vw.view_count())
	check(vw.loaded[Vector2i(2, 2)].dirty_mask != 0, "the outer ring isn't drawn yet (its neighbours aren't loaded)")
	check(vw.loaded[Vector2i(0, 0)].dirty_mask == 0, "the middle is fully drawn")
	var h := gen.height_at(8, 8)
	check(Cell.block_rid(vw.get_cell(Vector3i(8, h, 8))) == ids[gen.block_at(8, h, 8)], "get_cell reads the generated terrain")
	check(vw.get_cell(Vector3i(8, h + 20, 8)) == 0 and vw.get_cell(Vector3i(900, 5, 900)) == 0, "air above, and for chunks that aren't loaded")
	check(vw.block_at(Vector3i(8, 0, 8)).id == &"bedrock", "block_at gives the BlockDef")

	print("Editing")
	var before: int = vw.stats["sections_meshed"]
	var stone := Cell.make(ids[&"stone"])
	check(vw.set_cell(Vector3i(8, h, 8), 0), "dig a block")
	check(vw.get_cell(Vector3i(8, h, 8)) == 0, "it's gone")
	check(vw.loaded[Vector2i(0, 0)].modified, "the chunk is now marked changed")
	vw.flush_meshes()
	check(vw.stats["sections_meshed"] > before, "the section was rebuilt")
	vw.loaded[Vector2i(0, 0)].dirty_mask = 0
	vw.loaded[Vector2i(1, 0)].dirty_mask = 0
	vw.set_cell(Vector3i(16, 1, 5), 0)   # a stone cell on the first column of chunk (1,0), so chunk (0,0) draws a face toward it
	check(vw.loaded[Vector2i(0, 0)].dirty_mask != 0, "an edit on a chunk border also dirties the neighbouring chunk")
	check(not vw.set_cell(Vector3i(900, 5, 900), stone), "editing an unloaded chunk is refused")

	print("Saving")
	vw.set_cell(Vector3i(3, 40, 3), Cell.make(ids[&"oak_log"], 5))
	var untouched := Vector2i(-2, -2)
	var packed := vw.pack()
	check(packed["chunks"].has(Vector2i(0, 0)) and not packed["chunks"].has(untouched), "only changed chunks are saved")
	vw.unload_chunk(Vector2i(0, 0))
	check(not vw.loaded.has(Vector2i(0, 0)) and vw.saved.has(Vector2i(0, 0)), "unloading a changed chunk keeps its snapshot")
	check(vw.view_count() < 25 * 4, "its section views are freed")
	vw.load_chunk(Vector2i(0, 0))
	check(vw.get_cell(Vector3i(3, 40, 3)) == Cell.make(ids[&"oak_log"], 5), "reloaded from the snapshot, orientation included")
	check(vw.get_cell(Vector3i(8, h, 8)) == 0, "the dug hole is still a hole")

	var vw2 := _vw(w, TerrainGenerator.new(777, 10))
	vw2.unpack(packed)
	vw2.load_chunk(Vector2i(0, 0))
	check(vw2.get_cell(Vector3i(3, 40, 3)) == Cell.make(ids[&"oak_log"], 5) and vw2.get_cell(Vector3i(8, h, 8)) == 0, "a fresh world restores it from the packed save")
	var f_events := []
	vw2.chunk_loaded.connect(func(c, fresh): f_events.append([c, fresh]))
	vw2.load_chunk(Vector2i(5, 5))
	vw2.load_chunk(Vector2i(0, 1))
	check(f_events.size() == 2 and f_events[0][1] == true, "an untouched chunk reports fresh = true")

	print("Block ids that moved between saves")
	var w3 := _make_world(3)    # three new blocks at the front: every id is 3 higher
	var vw3 := _vw(w3, TerrainGenerator.new(777, 10))
	vw3.unpack(packed)
	vw3.load_chunk(Vector2i(0, 0))
	var moved: int = vw3.get_cell(Vector3i(3, 40, 3))
	check(Cell.block_rid(moved) == w3["ids"][&"oak_log"] and Cell.orientation(moved) == 5, "the log is still a log after the registry changed")
	check(vw3.block_at(Vector3i(8, 0, 8)).id == &"bedrock", "and terrain in the restored chunk is right too")

	print("Streaming")
	var player := Node3D.new()
	add_child(player)
	player.add_to_group(&"players")
	player.global_position = Vector3(200, 30, 200)
	var vw4 := _vw(w, TerrainGenerator.new(5, 10))
	vw4._process(0.0)
	var pc := VoxelWorld.chunk_of_pos(player.global_position)
	check(vw4.is_loaded(pc) and vw4.is_loaded(pc + Vector2i(1, 1)), "standing in an unloaded chunk loads it and its neighbours at once")
	check(vw4.loaded[pc].dirty_mask == 0, "and draws it at once, so nobody falls through")
	for i in 600:
		vw4._process(0.0)
	check(vw4.loaded.size() >= 149, "chunks keep streaming in around the player (%d loaded)" % vw4.loaded.size())
	player.global_position = Vector3(-2000, 30, -2000)
	for i in 400:
		vw4._process(0.0)
	check(not vw4.is_loaded(pc), "far-away chunks unload")

	print("Legacy import")
	var found := Vector2i(999, 999)
	for cx in range(-4, 5):
		for cz in range(-4, 5):
			var probe := ChunkData.new(Vector2i(cx, cz))
			gen.fill_chunk(probe, ids)
			for y in range(0, 12):
				if Cell.has_fluid(probe.get_cell(0, y, 0)) or Cell.has_fluid(probe.get_cell(5, y, 5)):
					found = Vector2i(cx, cz)
	check(found != Vector2i(999, 999), "(found a chunk with natural water to test against)")
	var x0 := found.x * 16
	var z0 := found.y * 16
	var tlib: MeshLibrary = w["lib"]
	var flib: MeshLibrary = w["flib"]
	var stone_item := tlib.find_item_by_name("stone")
	var log_item := tlib.find_item_by_name("oak_log")
	var lava_item := flib.find_item_by_name("lava")
	var dug := Vector3i(x0 + 8, gen.height_at(x0 + 8, z0 + 8), z0 + 8)
	var t_cells := PackedInt32Array([x0 + 3, 50, z0 + 3, stone_item, 0, x0 + 4, 50, z0 + 3, log_item, 5])
	var f_cells := PackedInt32Array([x0 + 2, 55, z0 + 2, lava_item, 0])
	var snaps := {found: {"t": t_cells, "f": f_cells}}
	var broken := PackedInt32Array([dug.x, dug.y, dug.z])
	var cfm := func(name: String, o: int) -> int:
		return Cell.make(ids[StringName(name)], o) if ids.has(StringName(name)) else 0
	var vw5 := _vw(w, gen)
	vw5.import_legacy(snaps, broken, tlib, flib, cfm)
	vw5.load_chunk(found)
	check(vw5.get_cell(Vector3i(x0 + 3, 50, z0 + 3)) == Cell.make(ids[&"stone"]), "a stored block is placed")
	check(vw5.get_cell(Vector3i(x0 + 4, 50, z0 + 3)) == Cell.make(ids[&"oak_log"], 5), "...with its orientation")
	check(vw5.get_cell(dug) == 0, "a dug-out cell is empty again")
	check(Cell.has_fluid(vw5.get_cell(Vector3i(x0 + 2, 55, z0 + 2))) and Cell.fluid_is_lava(vw5.get_cell(Vector3i(x0 + 2, 55, z0 + 2))), "a stored lava cell is lava")
	var water_left := 0
	for lx in 16:
		for lz in 16:
			for y in range(0, 12):
				var v := vw5.get_cell(Vector3i(x0 + lx, y, z0 + lz))
				if Cell.has_fluid(v) and not Cell.fluid_is_lava(v):
					water_left += 1
	check(water_left == 0, "natural water is gone, because the old save's fluid list replaces it (%d left)" % water_left)
	check(vw5.get_cell(Vector3i(x0 + 8, 0, z0 + 8)) == Cell.make(ids[&"bedrock"]), "untouched natural terrain is regenerated")
	var legacy34 := LegacyImport.snapshots_from_lists(t_cells, f_cells)
	check(legacy34.has(found) and legacy34[found]["t"].size() == 10, "version 3/4 whole-world lists split into chunk snapshots")

	print("BlockLookup")
	var rof := {&"furnace": 7, &"white_bed": 9, &"oak_log": 3}
	var by_mesh := {"oak_log": _def(&"oak_log", "oak_log")}
	check(BlockLookup.cell_for_mesh("oak_log", 4, by_mesh, rof) == Cell.make(3, 4), "plain mesh name")
	var lit := BlockLookup.cell_for_mesh("furnace_lit", 2, {}, rof)
	check(Cell.block_rid(lit) == 7 and Cell.is_lit(lit) and Cell.orientation(lit) == 2, "furnace_lit is the furnace with the lit bit")
	var head := BlockLookup.cell_for_mesh("white_bed_head", 1, {}, rof)
	var foot := BlockLookup.cell_for_mesh("white_bed_foot", 1, {}, rof)
	check(Cell.block_rid(head) == 9 and Cell.part(head) != Cell.part(foot), "bed halves are different parts of one block")
	check(BlockLookup.cell_for_mesh("nonsense", 0, by_mesh, rof) == 0, "unknown names become air")
	var rb: Array = [null, null, null, _def(&"oak_log", "oak_log"), null, null, null, _def(&"furnace", "furnace"), null, _def(&"white_bed", "white_bed")]
	check(BlockLookup.mesh_name_of(lit, rb) == "furnace_lit" and BlockLookup.mesh_name_of(head, rb) == "white_bed_head" and BlockLookup.mesh_name_of(Cell.make(3), rb) == "oak_log", "and back to the mesh name")

	print("")
	print("FAILED: %d" % failures if failures > 0 else "ALL PASSED")
	get_tree().quit(1 if failures > 0 else 0)


func _def(id: StringName, mesh: String) -> BlockDef:
	var d := BlockDef.new()
	d.id = id
	d.mesh_name = mesh
	return d
