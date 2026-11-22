class_name BlockRules
extends RefCounted
## Everything that describes HOW stateful and multi-cell blocks behave lives here, as plain data
## plus a few pure functions. BlockStates does the work; this file just answers questions.
##
## Behaviour is keyed by a block's KIND, and the kind comes from its id: every "*_bed" is a bed and
## every "*_fence" is a fence. So adding red_bed or birch_fence needs NO change in this file, as long
## as the names follow the pattern:
##     block id            white_bed            oak_fence           furnace
##     part / variant mesh white_bed_foot       (arms are drawn)    furnace_lit
##                         white_bed_head
## The part meshes must exist in the terrain MeshLibrary; world.gd warns at startup if one doesn't.


## id suffix -> kind. A plain "bed" or "fence" id counts too.
const KIND_SUFFIXES := {"_bed": &"bed", "_fence": &"fence", "_door": &"door", "_trapdoor": &"trapdoor"}

## How a block is turned when the player places it, decided by id so that every wood and every
## furnace-like block is covered without listing them one by one:
##   AXIS   lines up with the face you clicked (logs, hay bales): oak_log, stripped_birch_log, oak_wood...
##   FACING turns to face the player (chests, furnaces, carved pumpkins)
## To add one: put the id (or a suffix) in the lists below.
enum Placement { NONE, AXIS, FACING }
const AXIS_SUFFIXES: Array[String] = ["_log", "_wood", "_stem", "_hyphae", "_pillar"]
const AXIS_IDS: Array[StringName] = [&"log", &"hay_bale", &"bone_block", &"basalt"]
const FACING_SUFFIXES: Array[String] = ["_door"]
const FACING_IDS: Array[StringName] = [&"chest", &"trapped_chest", &"ender_chest", &"furnace", &"blast_furnace",
		&"smoker", &"carved_pumpkin", &"jack_o_lantern"]


## Blocks made of several cells, by kind.
## "parts":  part name -> where that part sits relative to the origin cell, for a block facing -Z
##           (the way the player faces at yaw 0). BlockStates rotates it by the placement yaw.
##           Each part's mesh is named "<block id>_<part>", e.g. white_bed_foot.
## A bed's head is one cell IN FRONT of the foot, so the foot is where you clicked and the head is
## the next cell away from you. Door: parts {bottom: (0,0,0), top: (0,1,0)}. Double chest: left/right.
## "mesh_turns": extra quarter-turns applied to the MESHES only (where the parts sit is unchanged).
## Your bed models are drawn with the head at +Z of the foot (the legs sit at the outer ends), but the
## head cell goes toward -Z, so the meshes are turned 180 degrees (2 quarter-turns) to line up.
const MULTI := {
	&"bed": {
		"parts": {&"foot": Vector3i(0, 0, 0), &"head": Vector3i(0, 0, -1)},
		"mesh_turns": 2,
	},
	&"door": {
		"parts": {&"bottom": Vector3i(0, 0, 0), &"top": Vector3i(0, 1, 0)},
		"mesh_turns": 0,
	},
}

## Fences connect to any solid block EXCEPT these (and anything that needs support, like torches).
## Beds and other fences are handled by kind, so they aren't listed.
const NOT_FULL: Array[StringName] = [&"lever", &"leaves", &"glass", &"chest", &"ice_block"]


## What kind of block this is (&"bed", &"fence"), or &"" for an ordinary block.
static func kind_of(block_id: StringName) -> StringName:
	var s := String(block_id)
	for suffix: String in KIND_SUFFIXES:
		if s.ends_with(suffix) or s == suffix.substr(1):
			return KIND_SUFFIXES[suffix]
	return &""


static func placement_of(block_id: StringName) -> Placement:
	if block_id in AXIS_IDS:
		return Placement.AXIS
	for suffix: String in AXIS_SUFFIXES:
		if String(block_id).ends_with(suffix):
			return Placement.AXIS
	if block_id in FACING_IDS:
		return Placement.FACING
	for suffix: String in FACING_SUFFIXES:
		if String(block_id).ends_with(suffix):
			return Placement.FACING
	return Placement.NONE


static func is_multi(block_id: StringName) -> bool:
	return MULTI.has(kind_of(block_id))


static func parts(block_id: StringName) -> Array:
	return MULTI[kind_of(block_id)]["parts"].keys()


## Mesh name of one part, e.g. part_mesh(&"white_bed", &"head") = "white_bed_head".
static func part_mesh(block_id: StringName, part: StringName) -> String:
	return "%s_%s" % [block_id, part]


## Quarter-turns to add to the cell orientation of this block's meshes (see MULTI above).
static func mesh_turns(block_id: StringName) -> int:
	return MULTI[kind_of(block_id)].get("mesh_turns", 0)


## Offset of `part` from the origin cell after turning the block `turns` quarter-turns (about Y).
static func part_offset(block_id: StringName, part: StringName, turns: int) -> Vector3i:
	var o: Vector3i = MULTI[kind_of(block_id)]["parts"][part]
	var v := Basis(Vector3.UP, turns * PI / 2.0) * Vector3(o)
	return Vector3i(v.round())


## The block id a variant mesh belongs to, or &"" if `mesh_name` isn't a variant.
## This is what lets world._block_for_item() turn a "furnace_lit" or "red_bed_head" cell back into
## its BlockDef, so breaking it, right-clicking it and pick-block all keep working.
static func block_for_mesh(mesh_name: String) -> StringName:
	for kind: StringName in MULTI:
		for part: StringName in MULTI[kind]["parts"]:
			var suffix := "_" + String(part)
			if mesh_name.ends_with(suffix):
				var base := mesh_name.trim_suffix(suffix)
				if kind_of(StringName(base)) == kind:
					return StringName(base)
	if mesh_name.ends_with("_lit"):
		return StringName(mesh_name.trim_suffix("_lit"))
	return &""


## Which mesh a cell should show, given its block and its state. Return `base_mesh` for "no variant".
static func mesh_for(block_id: StringName, base_mesh: String, state: Dictionary) -> String:
	if is_multi(block_id):
		return part_mesh(block_id, state.get("part", &"foot"))
	if state.get("lit", false):
		return base_mesh + "_lit"
	return base_mesh


## Can this block share its cell with water? (The Fluids GridMap is separate from the terrain one,
## so "waterlogging" just means allowing both to be filled at once.) Fences always can; for anything
## else, tick `waterloggable` on its BlockDef.
static func is_waterloggable(block: BlockDef) -> bool:
	return block.waterloggable or kind_of(block.id) == &"fence"


static func fence_connects(neighbor_id: StringName, needs_support: Array) -> bool:
	match kind_of(neighbor_id):
		&"fence": return true
		&"bed", &"door", &"trapdoor": return false
	return not neighbor_id in NOT_FULL and not neighbor_id in needs_support


## Startup check. Names three things have to agree on: a block's id, its BlockDef.mesh_name, and the item's
## name in the terrain MeshLibrary. When they don't, a block is drawn but can't be broken, picked or placed.
## Everything it finds is printed as a warning in the Output panel.
static func validate(lib: MeshLibrary) -> void:
	# multi-part blocks need all their part meshes
	for b: BlockDef in Registry.blocks.values():
		if is_multi(b.id):
			for part: StringName in parts(b.id):
				if lib.find_item_by_name(part_mesh(b.id, part)) == GridMap.INVALID_CELL_ITEM:
					push_warning("BlockRules: '%s' needs the mesh '%s' in the terrain library" % [b.id, part_mesh(b.id, part)])
	if Registry.blocks.has(&"furnace") and lib.find_item_by_name("furnace_lit") == GridMap.INVALID_CELL_ITEM:
		push_warning("BlockRules: mesh 'furnace_lit' is not in the terrain library, so furnaces won't light up")

	# 1. library item with no BlockDef: when you look at it the game finds no block, so it can't be broken
	for item in lib.get_item_list():
		var mesh_name := lib.get_item_name(item)
		if Registry.blocks_by_mesh.has(mesh_name) or block_for_mesh(mesh_name) != &"":
			continue
		push_warning("BlockRules: the terrain library has an item '%s' but no BlockDef has mesh_name '%s', so blocks made from it CAN'T BE BROKEN" % [mesh_name, mesh_name])

	# 2. two BlockDefs on one mesh name: only one of them is found when a cell is hit
	var owner_of := {}
	for b: BlockDef in Registry.blocks.values():
		if owner_of.has(b.mesh_name):
			push_warning("BlockRules: '%s' and '%s' both use mesh_name '%s'; only '%s' is found when that block is hit" % [owner_of[b.mesh_name], b.id, b.mesh_name, Registry.blocks_by_mesh[b.mesh_name].id])
		owner_of[b.mesh_name] = b.id

	# 3. blocks whose data says "unbreakable"
	var unbreakable: Array[String] = []
	for b: BlockDef in Registry.blocks.values():
		if b.hardness < 0.0:
			unbreakable.append(String(b.id))
	if not unbreakable.is_empty():
		unbreakable.sort()
		print("BlockRules: unbreakable on purpose? (hardness < 0): ", ", ".join(unbreakable))
