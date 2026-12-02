extends Node
## Run:  godot --headless --path <project> res://tests/port_test.tscn
## Exercises the ported world.gd helpers, BlockStates and VoxelRaycast against a real VoxelWorld, without needing
## the game scene. world.gd is created but NOT added to the tree, so its _ready() (players, UI) never runs.

## Where world.gd lives in your project (change this if it isn't here).
const WORLD_SCRIPT := "res://scripts/world.gd"

var failures := 0

func check(ok: bool, what: String) -> void:
	if ok:
		print("  ok    ", what)
	else:
		failures += 1
		print("  FAIL  ", what)

func _def(id: StringName, mesh := "", hardness := 1.0) -> BlockDef:
	var d := BlockDef.new()
	d.id = id
	d.mesh_name = mesh if mesh != "" else String(id)
	d.hardness = hardness
	return d

func _ready() -> void:
	await get_tree().process_frame
	_run()
	get_tree().quit(1 if failures > 0 else 0)

func _run() -> void:
	# --- fake registry and library ---
	var ids: Array[StringName] = [&"bedrock", &"stone", &"dirt", &"grass_block", &"farmland", &"glass", &"short_grass",
		&"oak_fence", &"white_bed", &"furnace", &"oak_door", &"sand", &"clay", &"gravel", &"snow_block", &"oak_leaves", &"oak_log",
		&"diamond_ore", &"coal_ore", &"iron_ore", &"gold_ore", &"redstone_ore", &"cornflower", &"poppy", &"pumpkin", &"cactus"]
	Registry.blocks.clear()
	for id in ids:
		Registry.blocks[id] = _def(id, String(id), -1.0 if id == &"bedrock" else 1.0)
	Registry.blocks[&"glass"].transparent = true
	for id in [&"short_grass", &"oak_fence", &"white_bed", &"oak_door", &"cornflower", &"poppy", &"cactus"]:
		Registry.blocks[id].full_cube = false
	Registry._build_indexes()
	var lib := MeshLibrary.new()
	var mesh_names: Array[String] = []
	for id in ids:
		mesh_names.append(String(id))
	mesh_names.append_array(["furnace_lit", "white_bed_foot", "white_bed_head", "oak_door_bottom", "oak_door_top"])
	for n in mesh_names:
		var item := lib.get_last_unused_item_id()
		lib.create_item(item)
		lib.set_item_name(item, n)
		var m := BoxMesh.new()
		m.material = StandardMaterial3D.new()
		lib.set_item_mesh(item, m)
		var bs := BoxShape3D.new()
		lib.set_item_shapes(item, [bs, Transform3D.IDENTITY])
	var flib := MeshLibrary.new()
	var wid := flib.get_last_unused_item_id()
	flib.create_item(wid); flib.set_item_name(wid, "water_surface")
	var wm := BoxMesh.new(); wm.material = StandardMaterial3D.new(); flib.set_item_mesh(wid, wm)
	var lid := flib.get_last_unused_item_id()
	flib.create_item(lid); flib.set_item_name(lid, "lava")
	var lm := BoxMesh.new(); lm.material = StandardMaterial3D.new(); flib.set_item_mesh(lid, lm)
	var models := BlockModels.from_library(lib)
	models.attach(Registry.runtime_blocks)
	models.set_fluid_materials(flib)

	var gen := TerrainGenerator.new(777, 10)
	var vw := VoxelWorld.new()
	add_child(vw)
	vw.setup(gen, models, Registry.runtime_blocks, Registry.runtime_of)
	vw.load_around_chunk(Vector2i(0, 0), 2)
	vw.flush_meshes()

	var w: Node3D = load(WORLD_SCRIPT).new()
	w.chunks = vw
	w.models = models
	var states := BlockStates.new()
	add_child(states)
	states.setup(w)
	w.states = states

	print("Chunk readiness")
	check(vw.is_ready(Vector2i(0, 0)) and vw.is_ready_at(5, 5), "a chunk with all four neighbours is ready")
	check(not vw.is_ready(Vector2i(2, 2)) and not w.in_world_bounds(40, 40), "the outer ring isn't ready, so mobs treat it as out of bounds")
	check(w.in_world_bounds(8, 8), "and the middle is in bounds")

	print("Cells and blocks")
	var C := Vector3i(8, 50, 8)
	check(w.block_at_cell(C) == null and w.cell_at(C) == 0, "empty air")
	check(w.set_block(C, &"stone"), "set_block places a block")
	check(w.block_at_cell(C).id == &"stone", "and block_at_cell reads it back")
	check(w.set_block(C, &"dirt", 5) and Cell.orientation(w.cell_at(C)) == 5, "set_block can set an orientation")
	check(w.set_block(C, &"stone") and Cell.orientation(w.cell_at(C)) == 5, "and keeps the old one otherwise")
	check(not w.set_block(C, &"not_a_block"), "an unknown block is refused")
	check(w.world_to_cell(Vector3(-0.2, 3.9, 16.0)) == Vector3i(-1, 3, 16), "world_to_cell floors")
	check(w.cell_center(Vector3i(1, 2, 3)) == Vector3(1.5, 2.5, 3.5), "cell_center")

	print("Solid / opaque")
	check(w.is_solid_at(C), "stone is solid")
	check(not w.is_solid_at(C + Vector3i.UP), "air is not")
	w.set_block(C + Vector3i.UP, &"short_grass")
	check(not w.is_solid_at(C + Vector3i.UP), "short grass doesn't stop you")
	w.set_block(C + Vector3i(1, 0, 0), &"glass")
	check(w.is_solid_at(C + Vector3i(1, 0, 0)) and not w.is_opaque_at(C + Vector3i(1, 0, 0)), "glass is solid but not opaque")
	check(w.is_opaque_at(C), "stone is opaque")
	check(w.is_solid_at(Vector3i(8, -1, 8)) and not w.is_solid_at(Vector3i(5000, 5, 5000)), "below the world is solid, unloaded is open")
	check(w.cover_depth(Vector3i(8, 49, 8)) >= 1, "cover_depth counts the stone above")

	print("Fluids")
	var W := Vector3i(10, 50, 8)
	w.set_fluid(W, &"water")
	check(w.fluid_kind_at_cell(W) == &"water", "water placed")
	check(w.fluid_at(Vector3(10.5, 50.5, 8.5)) == &"water", "you're in it")
	check(w.fluid_at(Vector3(10.5, 50.95, 8.5)) == &"", "above its surface you're out of it")
	w.set_fluid(W + Vector3i.UP, &"water")
	check(w.fluid_at(Vector3(10.5, 50.95, 8.5)) == &"water", "with water above, the lower cell is full")
	w.set_fluid(W, &"lava")
	check(w.fluid_at(Vector3(10.5, 50.2, 8.5)) == &"lava" and w.fluid_kind_at_cell(W) == &"lava", "lava replaces water")
	w.set_fluid_if(W, &"")
	check(w.fluid_kind_at_cell(W) == &"", "set_fluid_if empties a fluid cell")

	print("Breaking")
	var fence := Vector3i(12, 50, 8)
	w.set_block(fence, &"oak_fence")
	w.set_fluid(fence, &"water")
	w._break_block(fence, Registry.get_block(&"oak_fence"), null)
	check(w.block_at_cell(fence) == null and w.fluid_kind_at_cell(fence) == &"water", "breaking a waterlogged fence leaves the water")
	w._break_block(C, Registry.get_block(&"stone"), null)
	check(w.block_at_cell(C) == null, "stone is gone")
	check(w.block_at_cell(C + Vector3i.UP) == null, "and the short grass that stood on it too")
	check(w.chunks.loaded[Vector2i(0, 0)].modified, "the chunk is marked changed for saving")

	print("Multi-cell blocks and states")
	var bed := Vector3i(3, 50, 3)
	states.place_multi(&"white_bed", bed, 0)
	var foot: int = w.cell_at(bed)
	var head: int = w.cell_at(bed + Vector3i(0, 0, -1))
	check(Cell.block_rid(foot) == Registry.runtime_of[&"white_bed"] and Cell.block_rid(head) == Cell.block_rid(foot) and Cell.part(foot) != Cell.part(head), "both halves are the bed, as different parts")
	check(BlockLookup.mesh_name_of(foot, Registry.runtime_blocks) == "white_bed_foot" and BlockLookup.mesh_name_of(head, Registry.runtime_blocks) == "white_bed_head", "and they pick the foot and head meshes")
	check(states.cells_of(bed).size() == 2, "cells_of finds the other half")
	w._break_block(bed, Registry.get_block(&"white_bed"), null)
	check(w.block_at_cell(bed) == null and w.block_at_cell(bed + Vector3i(0, 0, -1)) == null, "a bed breaks as a whole")

	var furn := Vector3i(5, 50, 5)
	w.set_block(furn, &"furnace")
	states.set_state(furn, &"lit", true)
	check(Cell.is_lit(w.cell_at(furn)) and BlockLookup.mesh_name_of(w.cell_at(furn), Registry.runtime_blocks) == "furnace_lit", "a lit furnace uses the lit mesh")
	states.set_state(furn, &"lit", false)
	check(not Cell.is_lit(w.cell_at(furn)), "and goes dark again")

	var door := Vector3i(6, 50, 3)
	states.place_multi(&"oak_door", door, 1)
	var closed := Cell.orientation(w.cell_at(door))
	check(Cell.part(w.cell_at(door)) != Cell.part(w.cell_at(door + Vector3i.UP)), "door halves are different parts")
	var top := door + Vector3i.UP
	states.interact(door, null)
	var opened := Cell.orientation(w.cell_at(door))
	check(opened != closed and Cell.orientation(w.cell_at(top)) == opened, "opening a door turns both halves")
	states.interact(door, null)
	check(Cell.orientation(w.cell_at(door)) == closed, "and closing it turns them back")

	print("Fences")
	var f1 := Vector3i(2, 50, 10)
	var f2 := Vector3i(3, 50, 10)
	w.set_block(f1, &"oak_fence")
	w.set_block(f2, &"oak_fence")
	check(states._overlays.has(f1) and states._overlays.has(f2), "two neighbouring fences grow arms")
	var arms := states._overlays.size()
	states.remove_overlays_in_chunk(Vector2i(0, 0))
	check(states._overlays.is_empty(), "overlays are removed when a chunk unloads")
	states.refresh_chunk(Vector2i(0, 0), true)
	check(states._overlays.size() == arms, "and rebuilt by scanning the chunk when it loads again (%d)" % states._overlays.size())

	print("Raycast")
	var S := Vector3i(8, 52, 8)
	w.set_block(S, &"stone")
	var hit := VoxelRaycast.cast_ray(vw, Vector3(8.5, 52.5, 4.5), Vector3(0, 0, 1), 10.0)
	check(hit != null and hit.cell == S and hit.normal == Vector3i(0, 0, -1), "a ray along +Z hits the stone from the -Z side")
	check(hit != null and absf(hit.distance - 3.5) < 0.001 and hit.place_cell == Vector3i(8, 52, 7), "distance and place_cell are right")
	check(hit != null and Cell.block_rid(hit.value) == Registry.runtime_of[&"stone"], "the hit carries the packed cell")
	check(VoxelRaycast.cast_ray(vw, Vector3(8.5, 52.5, 4.5), Vector3(0, 0, 1), 2.0) == null, "out of reach finds nothing")
	var down := VoxelRaycast.cast_ray(vw, Vector3(8.5, 58.5, 8.5), Vector3(0, -1, 0), 10.0)
	check(down != null and down.cell == S and down.normal == Vector3i(0, 1, 0), "from above it hits the top face")
	var inside := VoxelRaycast.cast_ray(vw, Vector3(8.5, 52.5, 8.5), Vector3(1, 0, 0), 5.0)
	check(inside != null and inside.cell == S and inside.normal == Vector3i.ZERO, "starting inside a block hits it with a zero normal")
	w.set_fluid(Vector3i(8, 54, 8), &"water")
	check(VoxelRaycast.cast_ray(vw, Vector3(8.5, 58.5, 8.5), Vector3(0, -1, 0), 10.0, true).cell == Vector3i(8, 54, 8), "the fluid ray finds water")
	check(VoxelRaycast.cast_ray(vw, Vector3(8.5, 58.5, 8.5), Vector3(0, -1, 0), 10.0).cell == S, "the block ray goes straight through it")
	check(VoxelRaycast.cast_ray(vw, Vector3(9000, 5, 9000), Vector3(1, 0, 0), 10.0) == null, "unloaded space is empty")

	print("Hoe and farmland")
	var dirt := Vector3i(14, 50, 14)
	w.set_block(dirt, &"dirt")
	check(w.set_block(dirt, &"farmland") and w.block_at_cell(dirt).id == &"farmland", "set_block does what the hoe needs")

	print("")
	print("FAILED: %d" % failures if failures > 0 else "ALL PASSED")
