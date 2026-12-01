extends SceneTree
## Run:  godot --headless --path <project> -s res://tests/phase1_test.gd
## Checks the new storage layer without needing your Registry, scenes or assets.

var failures := 0


func check(ok: bool, what: String) -> void:
	if ok:
		print("  ok    ", what)
	else:
		failures += 1
		print("  FAIL  ", what)


func _init() -> void:
	# Fake runtime ids, the way Registry.runtime_of would hand them out (0 is air).
	var names: Array[StringName] = [&"bedrock", &"stone", &"dirt", &"grass_block", &"sand", &"clay", &"gravel",
		&"snow_block", &"diamond_ore", &"emerald_ore", &"gold_ore", &"lapis_lazuli_ore", &"redstone_ore",
		&"iron_ore", &"coal_ore", &"oak_leaves", &"oak_log", &"ice", &"cornflower", &"short_grass", &"poppy",
		&"pumpkin", &"cactus"]
	var ids := {}
	for i in names.size():
		ids[names[i]] = i + 1

	print("Cell packing")
	var c := Cell.make(5, 7, 2)
	c = Cell.with_fluid(c, 8, true)
	c = Cell.with_lit(c, true)
	check(Cell.block_rid(c) == 5 and Cell.orientation(c) == 7 and Cell.part(c) == 2, "block / orientation / part survive")
	check(Cell.fluid_level(c) == 8 and Cell.fluid_is_lava(c) and Cell.is_lit(c) and not Cell.is_open(c), "fluid and flags survive")
	check(c > 0, "value stays positive")
	c = Cell.with_fluid(c, 0)
	check(not Cell.has_fluid(c) and not Cell.fluid_is_lava(c) and Cell.block_rid(c) == 5, "removing fluid leaves the block")

	print("Orient")
	for o in 24:
		if Orient.from_basis(Orient.basis_of(o)) != o:
			check(false, "orientation %d round-trips" % o)
	check(Orient.turned_y(0, 4) == 0, "four quarter turns is a full turn")
	check(Orient.turned_y(0, 1) != 0, "one quarter turn changes it")

	print("ChunkData basics")
	var d := ChunkData.new(Vector2i(3, -2))
	check(d.get_cell(0, 10, 0) == 0, "empty chunk is air")
	check(d.set_cell(4, 20, 9, Cell.make(1)), "set returns changed")
	check(not d.set_cell(4, 20, 9, Cell.make(1)), "setting the same value changes nothing")
	check(d.get_cell(4, 20, 9) == Cell.make(1), "read back")
	check(d.modified, "player edits mark the chunk modified")
	check(d.top_y(4, 9) == 20, "top_y finds it")
	check(d.get_cell(0, ChunkData.MIN_Y - 1, 0) == 0 and not d.set_cell(0, ChunkData.MIN_Y + ChunkData.HEIGHT, 0, 1), "out of range is ignored")
	d.dirty_mask = 0
	d.set_cell(1, 16, 1, Cell.make(2))   # y = 16 is the bottom layer of section 1
	check(d.dirty_mask & 0b11 == 0b11, "bottom layer of a section also dirties the one below")
	d.set_cell(1, 16, 1, 0)
	d.set_cell(4, 20, 9, 0)
	check(d.is_section_empty(1), "a section that goes back to all air is freed")

	print("fill_chunk vs block_at")
	var gen := TerrainGenerator.new(12345, 10)
	var data := ChunkData.new(Vector2i(2, -3))
	gen.fill_chunk(data, ids)
	check(not data.modified, "generation doesn't mark the chunk as modified")
	var mismatches := 0
	var checked := 0
	for lx in 16:
		for lz in 16:
			var x := 2 * 16 + lx
			var z := -3 * 16 + lz
			var h := gen.height_at(x, z)
			for y in range(0, h + 1):
				var want: int = ids.get(gen.block_at(x, y, z), 0)
				var got := Cell.block_rid(data.get_cell(lx, y, lz))
				checked += 1
				if want != got:
					mismatches += 1
			check(Cell.block_rid(data.get_cell(lx, h + 12, lz)) in [0], "column %d,%d has no terrain above its height" % [lx, lz]) if lx == 0 and lz == 0 else null
	check(mismatches == 0, "all %d terrain cells match block_at (%d mismatches)" % [checked, mismatches])

	var any_water := false
	var any_tree := false
	for cx in range(-3, 4):
		for cz in range(-3, 4):
			var dd := ChunkData.new(Vector2i(cx, cz))
			gen.fill_chunk(dd, ids)
			for lx in 16:
				for lz in 16:
					for y in range(0, 40):
						var cc := dd.get_cell(lx, y, lz)
						if Cell.has_fluid(cc) and Cell.is_air(cc):
							any_water = true
						if Cell.block_rid(cc) == ids[&"oak_log"]:
							any_tree = true
	check(any_water, "some chunk near the origin has water as fluid level 8 in air")
	check(any_tree, "some chunk near the origin has a tree")

	# A tree that straddles a border must be identical from both sides.
	var left := ChunkData.new(Vector2i(0, 0))
	var right := ChunkData.new(Vector2i(1, 0))
	gen.fill_chunk(left, ids)
	gen.fill_chunk(right, ids)
	var seam_ok := true
	for y in range(0, 60):
		for lz in 16:
			var a := Cell.block_rid(left.get_cell(15, y, lz))
			var b := Cell.block_rid(right.get_cell(0, y, lz))
			# leaves next to leaves is the only thing that should ever cross; nothing is mirrored, so this
			# just proves both sides produced *something consistent* with block_at for terrain
			if y <= gen.height_at(15, lz) and a != ids.get(gen.block_at(15, y, lz), 0):
				seam_ok = false
			if y <= gen.height_at(16, lz) and b != ids.get(gen.block_at(16, y, lz), 0):
				seam_ok = false
	check(seam_ok, "terrain on both sides of a chunk border agrees with block_at")

	print("Save round trip")
	var src := ChunkData.new(Vector2i(0, 0))
	gen.fill_chunk(src, ids)
	src.set_cell(3, 30, 3, Cell.with_fluid(Cell.make(ids[&"stone"], 5, 1), 8, false))
	var saved := src.to_save()
	var table: Array = [&""]
	table.append_array(names)
	var back := ChunkData.from_save(Vector2i(0, 0), saved, ChunkData.make_remap(table, ids))
	var same := true
	for lx in 16:
		for lz in 16:
			for y in range(0, 64):
				if src.get_cell(lx, y, lz) != back.get_cell(lx, y, lz):
					same = false
	check(same, "saved and reloaded chunk is identical")
	check(ChunkData.make_remap(table, ids).is_empty(), "no remap needed when ids haven't moved")

	# Pretend a block was added at the front of the registry: every old id is now one higher.
	var shifted := {}
	for n in names:
		shifted[n] = ids[n] + 1
	var remap := ChunkData.make_remap(table, shifted)
	var moved := ChunkData.from_save(Vector2i(0, 0), saved, remap)
	var rid_before := Cell.block_rid(src.get_cell(5, 1, 5))
	var rid_after := Cell.block_rid(moved.get_cell(5, 1, 5))
	check(rid_after == rid_before + 1, "a shifted registry is remapped by name")
	check(Cell.orientation(moved.get_cell(3, 30, 3)) == 5 and Cell.fluid_level(moved.get_cell(3, 30, 3)) == 8, "orientation and fluid bits survive a remap")

	print("")
	print("FAILED: %d" % failures if failures > 0 else "ALL PASSED")
	quit(1 if failures > 0 else 0)
