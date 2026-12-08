class_name BlockLookup
extends RefCounted
## Going between the three ways a block gets named:
##   - a MeshLibrary item name ("furnace_lit", "red_bed_head")  <- what old saves and GridMap cells use
##   - a BlockDef                                                <- what gameplay code wants
##   - a packed Cell                                             <- what chunks store
## No scene or Registry access: pass in Registry.blocks_by_mesh and Registry.runtime_of / runtime_blocks.


## The cell that a GridMap item called `mesh_name`, turned to `orientation`, corresponds to. 0 (air) if the
## name matches no block.
##   "oak_log"        -> that block, orientation as given
##   "furnace_lit"    -> furnace with the lit bit
##   "red_bed_head"   -> red_bed, part = index of "head" in BlockRules.parts()
static func cell_for_mesh(mesh_name: String, orientation: int, blocks_by_mesh: Dictionary, runtime_of: Dictionary) -> int:
	var owner_id := BlockRules.block_for_mesh(mesh_name)
	if owner_id != &"":
		var rid: int = runtime_of.get(owner_id, 0)
		if rid == 0:
			return 0
		if mesh_name.ends_with("_lit"):
			return Cell.with_lit(Cell.make(rid, orientation), true)
		var owner_def: BlockDef = blocks_by_mesh.get(String(owner_id))
		if owner_def == null:
			owner_def = Registry.get_block(owner_id)
		if owner_def != null:
			var idx := BlockRules.model_names(owner_def).find(mesh_name)     # bed/door part, slab/stairs variant
			if idx >= 0:
				return Cell.make(rid, orientation, idx)
		return Cell.make(rid, orientation)
	var def: BlockDef = blocks_by_mesh.get(mesh_name)
	if def == null:
		return 0
	return Cell.make(runtime_of.get(def.id, 0), orientation)


## The BlockDef a cell holds, or null for air.
static func block_of(cell: int, runtime_blocks: Array) -> BlockDef:
	var rid := cell & Cell.ID_MASK
	if rid == 0 or rid >= runtime_blocks.size():
		return null
	return runtime_blocks[rid]


## The MeshLibrary item name this cell would have had under GridMap (variant meshes included).
## Handy while the rest of the game still thinks in mesh names.
static func mesh_name_of(cell: int, runtime_blocks: Array) -> String:
	var def := block_of(cell, runtime_blocks)
	if def == null:
		return ""
	var names := BlockRules.model_names(def)
	if not names.is_empty():
		return names[mini(Cell.part(cell), names.size() - 1)]
	if Cell.is_lit(cell):
		return def.mesh_name + "_lit"
	return def.mesh_name
