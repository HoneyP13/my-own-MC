class_name LegacyImport
extends RefCounted
## Turns the old save format into the new one.
##
## What an old save contains, per changed chunk: a list of GridMap cells (x, y, z, item, orientation) for the
## terrain and for the fluids. Buried natural blocks were never stored, and cells the player dug out are in a
## separate "broken" list. So the real chunk is rebuilt like this:
##
##   1. generate the natural chunk from the seed          (gives back everything that was never stored)
##   2. remove all fluid                                   (the fluid list is complete, so it replaces it)
##   3. empty every cell in the broken list                (the dug-out holes)
##   4. put every stored terrain cell on top               (placed blocks, plus the exposed natural ones)
##   5. put every stored fluid cell on top
##
## Version 3 and 4 saves kept two whole-world lists instead of per-chunk snapshots; split_by_chunk() cuts those
## into the same shape first.

const TOP := 72   ## the old save never went above this (ChunkManager.TOP)


## One flat list of 5-int cells -> { chunk: that chunk's cells }.
static func split_by_chunk(packed: PackedInt32Array) -> Dictionary:
	var by_chunk := {}
	for i in range(0, packed.size(), 5):
		var c := VoxelWorld.chunk_of_xz(packed[i], packed[i + 2])
		var arr: PackedInt32Array = by_chunk.get(c, PackedInt32Array())
		for j in 5:
			arr.append(packed[i + j])
		by_chunk[c] = arr
	return by_chunk


## Version 3/4 -> the snapshot shape version 5 used: { chunk: {"t": cells, "f": cells} }.
static func snapshots_from_lists(terrain_cells: PackedInt32Array, fluid_cells: PackedInt32Array) -> Dictionary:
	var t := split_by_chunk(terrain_cells)
	var f := split_by_chunk(fluid_cells)
	var all := {}
	for c in t: all[c] = true
	for c in f: all[c] = true
	var out := {}
	for c: Vector2i in all:
		out[c] = {"t": t.get(c, PackedInt32Array()), "f": f.get(c, PackedInt32Array())}
	return out


## Returns { chunk: ChunkData.to_save() } for every chunk that had a snapshot or a dug-out cell.
## `cell_for_mesh(mesh_name: String, orientation: int) -> int` is how a library item becomes a packed cell
## (BlockLookup.cell_for_mesh with your Registry data bound in).
static func convert(snapshots: Dictionary, broken: PackedInt32Array, gen: TerrainGenerator, ids: Dictionary,
		cell_for_mesh: Callable, terrain_lib: MeshLibrary, fluid_lib: MeshLibrary) -> Dictionary:
	var broken_by_chunk := {}
	for i in range(0, broken.size(), 3):
		var cell := Vector3i(broken[i], broken[i + 1], broken[i + 2])
		var ck := VoxelWorld.chunk_of_cell(cell)
		if not broken_by_chunk.has(ck):
			broken_by_chunk[ck] = []
		broken_by_chunk[ck].append(cell)
	var all := {}
	for c in snapshots: all[c] = true
	for c in broken_by_chunk: all[c] = true

	var out := {}
	for ck: Vector2i in all:
		var cd := ChunkData.new(ck)
		gen.fill_chunk(cd, ids)
		var x0 := ck.x * ChunkData.SIZE
		var z0 := ck.y * ChunkData.SIZE
		var snap: Dictionary = snapshots.get(ck, {})
		if snap.has("f"):
			for lx in ChunkData.SIZE:
				for lz in ChunkData.SIZE:
					for y in range(ChunkData.MIN_Y, TOP + 1):
						var v := cd.get_cell(lx, y, lz)
						if Cell.has_fluid(v):
							cd.set_cell(lx, y, lz, Cell.with_fluid(v, 0), false)
		for cell: Vector3i in broken_by_chunk.get(ck, []):
			cd.set_cell(cell.x - x0, cell.y, cell.z - z0, 0, false)
		var t: PackedInt32Array = snap.get("t", PackedInt32Array())
		for i in range(0, t.size(), 5):
			var value: int = cell_for_mesh.call(terrain_lib.get_item_name(t[i + 3]), t[i + 4])
			if value == 0:
				continue
			cd.set_cell(t[i] - x0, t[i + 1], t[i + 2] - z0, value, false)
		var f: PackedInt32Array = snap.get("f", PackedInt32Array())
		for i in range(0, f.size(), 5):
			var fluid_name := fluid_lib.get_item_name(f[i + 3])
			var lx := f[i] - x0
			var lz := f[i + 2] - z0
			var existing := cd.get_cell(lx, f[i + 1], lz)
			cd.set_cell(lx, f[i + 1], lz, Cell.with_fluid(existing, Cell.FLUID_FULL, fluid_name.begins_with("lava")), false)
		cd.modified = true
		out[ck] = cd.to_save()
	return out
