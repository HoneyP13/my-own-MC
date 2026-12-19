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
const KIND_SUFFIXES := {
	"_bed": &"bed", "_fence": &"fence", "_fence_gate": &"fence_gate", "_door": &"door",
	"_trapdoor": &"trapdoor", "_slab": &"slab", "_stairs": &"stairs", "_chest": &"chest",
	"_rose_bush": &"flower", "_tall_grass": &"flower", "_peony": &"flower", "_large_fern": &"flower",
	"_pitcher_plant": &"flower", "_tall_seagrass": &"flower", "_lilac": &"flower",
}

## How a block is turned when the player places it. Decided by id so that every wood and every furnace-like
## block is covered without listing them one by one, and overridable PER BLOCK: set `placement` on the BlockDef
## (a dropdown in the inspector) to force one of these, or leave it on "auto".
##
##   NONE      no rotation
##   AXIS      lines up with the face you clicked: logs, hay bales, chains                          3 orientations
##   FACING    turns to face the player, sideways only: chests, furnaces, carved pumpkins           4
##   FACING_6  faces the player, and straight up/down when you look steeply: dispenser, observer    6
##   FACE      points straight OUT of the face you clicked: end rod, lightning rod                  6
##   FREE      points out of the clicked face AND rolls toward the edge of it you clicked           24 (every orientation)
##   SLAB      bottom / top by where you click, and two slabs stack into a double slab
##   STAIRS    faces the way you look, upside down on ceilings and upper halves; corners are automatic
##   TRAPDOOR  hinges on the wall you click (or away from you), top half if you click high
##   GATE      spans across your view; opens away from whoever opens it
## To add a new one: add a value here, a name in PLACEMENT_NAMES, and a case in place_info().
enum Placement { NONE, AXIS, FACING, FACING_6, FACE, FREE, SLAB, STAIRS, TRAPDOOR, GATE }

## The dropdown names on BlockDef.placement.
const PLACEMENT_NAMES := {
	"none": Placement.NONE, "axis": Placement.AXIS, "facing": Placement.FACING, "facing_6": Placement.FACING_6,
	"face": Placement.FACE, "free": Placement.FREE, "slab": Placement.SLAB, "stairs": Placement.STAIRS,
	"trapdoor": Placement.TRAPDOOR, "gate": Placement.GATE,
}

const AXIS_SUFFIXES: Array[String] = ["_log", "_wood", "_stem", "_hyphae", "_pillar", "_chain"]
const AXIS_IDS: Array[StringName] = [&"hay_block", &"bone_block", &"basalt", &"polished_basalt"]
const FACING_SUFFIXES: Array[String] = ["_furnace", "_chest"]
const FACING_IDS: Array[StringName] = [&"smoker", &"carved_pumpkin", &"jack_o_lantern", &"chest", &"furnace"]
const FACING_6_IDS: Array[StringName] = [&"dispenser", &"dropper", &"observer", &"piston", &"sticky_piston"]
const FACE_SUFFIXES: Array[String] = ["_button", "_coral_fan", "_amethyst_bud", "_fire"]
const FACE_IDS: Array[StringName] = [&"end_rod", &"lightning_rod", &"painting", &"item_frame", &"lever", &"sculk_vein", &"glow_lichen", &"fire"]
const FREE_SUFFIXES: Array[String] = ["_sign", "_hanging_sign", "_banner", "_skull", "_head"]
const FREE_IDS: Array[StringName] = []

## Which way an UNROTATED model's front faces. Your furnaces and chests are drawn with the front on +Z, so a block
## placed while you look north (-Z) shows its front to you. If every FACING / FACING_6 block comes out
## backwards, change this to Vector3i(0, 0, -1) and they all flip at once.
const FRONT := Vector3i(0, 0, 1)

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
		"parts": {&"bottom_right": Vector3i(0, 0, 0), &"top_right": Vector3i(0, 1, 0)},
		# The door models sit on their -X edge, which is the way a door faces EAST. A door faces the way you look,
		# so facing north (turns 0) needs one extra quarter-turn. (This was 0, which laid doors along your view.)
		"mesh_turns": 1,
		# Right-hinged meshes: extra models for the same two cells, picked by the cell's part number (2, 3).
		"extra_meshes": [&"bottom", &"top"],
	},
	&"flower": {
		"parts": {&"bottom": Vector3i(0, 0, 0), &"top": Vector3i(0, 1, 0)},
		"mesh_turns": 0,
	},
}

## Single-cell blocks whose model changes with the cell's part number. The index IS the part number:
## slab 0 bottom / 1 top / 2 double; stairs 0 straight / 1 inner corner / 2 outer corner; trapdoor 0 bottom / 1 top.
## The mesh is the block's mesh_name plus the suffix ("oak_slab_top").
const VARIANT_MESHES := {
	&"slab": ["", "_top", "_double"],
	&"stairs": ["", "_inner", "_outer"],
	&"trapdoor": ["", "_top"],
	&"chest": ["", "_left", "_right"],
	&"piston": ["", "_base", "_head", "_head_short"],
	&"sticky_piston": ["", "piston_base", "piston_head_sticky", "piston_head_short_sticky"], # the suffixes won't work here
	&"redstone_torch": ["_lit", ""],
	&"campfire": ["_lit", ""],
	&"redstone_lamp": ["", "_lit"],
	&"furnace": ["", "_lit"],
	&"smoker": ["", "_lit"],
	&"blast_furnace": ["", "_lit"],
	#&"coral": ["", "dead"],
	&"potatoes": ["", "_stage1", "_stage2", "_stage3"],
	&"lightning_rod": ["", "_on"],
	
}

## Mesh-name endings that mark "a variant of another block's mesh" (door hinges, open gates, fence arms...).
## validate() uses them so these don't get reported as blocks that can't be broken.
const VARIANT_SUFFIXES: Array[String] = ["_left_open", "_right_open", "_open", "_right", "_wall", "_side",
		"_top", "_double", "_inner", "_outer", "_powered", "_lit"]

## What kind of block this is (&"bed", &"fence"), or &"" for an ordinary block.
static func kind_of(block_id: StringName) -> StringName:
	var s := String(block_id)
	for suffix: String in KIND_SUFFIXES:
		if s.ends_with(suffix) or s == suffix.substr(1):
			return KIND_SUFFIXES[suffix]
	return &""


## The kind of a BlockDef: from its id first (so new slabs / doors / chests need no data), else the data's own `kind`.
const KIND_TAGS := {&"#doors": &"door", &"#trapdoors": &"trapdoor", &"#fence_gates": &"fence_gate", &"#fences": &"fence",
		&"#slabs": &"slab", &"#stairs": &"stairs", &"#beds": &"bed", &"#buttons": &"button"}
static func kind_for(block: BlockDef) -> StringName:
	var k := kind_of(block.id)                      # the old suffix rule stays as the fallback
	if k != &"":
		return k
	for tag: StringName in KIND_TAGS:
		if Tags.has(block.id, tag):
			return KIND_TAGS[tag]
	return block.kind


## How this block is placed: the BlockDef's `placement` if it names one, otherwise worked out from the id.
static func placement_for(block: BlockDef) -> Placement:
	var chosen := String(block.placement)
	if chosen != "" and chosen != "auto":
		return PLACEMENT_NAMES.get(chosen, Placement.NONE)
	return placement_of(block.id)


static func placement_of(block_id: StringName) -> Placement:
	match kind_of(block_id):
		&"stairs": return Placement.STAIRS
		&"slab": return Placement.SLAB
		&"trapdoor": return Placement.TRAPDOOR
		&"fence_gate": return Placement.GATE
	if block_id in AXIS_IDS:
		return Placement.AXIS
	for suffix: String in AXIS_SUFFIXES:
		if String(block_id).ends_with(suffix):
			return Placement.AXIS
	if block_id in FACING_6_IDS:
		return Placement.FACING_6
	for suffix: String in FACE_SUFFIXES:
		if String(block_id).ends_with(suffix):
			return Placement.FACE
	if block_id in FACE_IDS:
		return Placement.FACE
	for suffix: String in FREE_SUFFIXES:
		if String(block_id).ends_with(suffix):
			return Placement.FREE
	if block_id in FREE_IDS:
		return Placement.FREE
	if block_id in FACING_IDS:
		return Placement.FACING
	for suffix: String in FACING_SUFFIXES:
		if String(block_id).ends_with(suffix):
			return Placement.FACING
	return Placement.NONE


# --- Orientation helpers (pure maths, so they are easy to test and to reuse) ------------------------------------

## The nearest of the six axis directions to `v`.
static func dominant_axis(v: Vector3) -> Vector3i:
	var a := v.abs()
	if a.x >= a.y and a.x >= a.z:
		return Vector3i(1 if v.x >= 0.0 else -1, 0, 0)
	if a.y >= a.z:
		return Vector3i(0, 1 if v.y >= 0.0 else -1, 0)
	return Vector3i(0, 0, 1 if v.z >= 0.0 else -1)


## The nearest of the four sideways directions to `v` (height ignored).
static func horizontal_axis(v: Vector3) -> Vector3i:
	return dominant_axis(Vector3(v.x, 0.0, v.z))


## Round a rotation made of quarter-turns so floating point noise can't pick the wrong orientation index.
static func snap_basis(b: Basis) -> Basis:
	return Basis(b.x.round(), b.y.round(), b.z.round())


## A rotation that points the model's front along `dir`, with the model's top toward `up`.
static func basis_facing(dir: Vector3i, up := Vector3i.UP) -> Basis:
	var z := Vector3(dir) * (1.0 if FRONT.z > 0 else -1.0)
	var y := Vector3(up)
	return snap_basis(Basis(y.cross(z), y, z))


## Orientation index that lays a log's end caps along the clicked face. Both caps share a texture, so only the axis matters.
static func axis_orientation(normal: Vector3i) -> int:
	var b := Basis.IDENTITY                      # clicked top/bottom: upright
	if normal.x != 0:
		b = Basis(Vector3.BACK, PI / 2.0)        # clicked an X face: lay it along X
	elif normal.z != 0:
		b = Basis(Vector3.RIGHT, PI / 2.0)       # clicked a Z face: lay it along Z
	return Orient.from_basis(snap_basis(b))


## Everything a placement needs to know about the new cell. Returns
##   { "orientation": int, "part": int, "state": Dictionary }
## `normal`  the face that was clicked (points from the block you hit toward the new cell)
## `look`    the way the player is looking (a direction, any length)
## `frac`    where in the NEW cell the click landed, 0..1 on each axis (y above 0.5 = the upper half)
## `state` is stored in BlockStates (stairs facing, trapdoor turns...); BlockStates.refresh turns it into the cell.
static func place_info(p: Placement, normal: Vector3i, look: Vector3, frac: Vector3) -> Dictionary:
	var out := {"orientation": 0, "part": 0, "state": {}}
	var hdir := horizontal_axis(look)                    # the way the player faces, sideways
	var high := normal.y == -1 or (normal.y == 0 and frac.y > 0.5)    # ceiling, or the upper half of a wall
	match p:
		Placement.AXIS:
			out["orientation"] = axis_orientation(normal)
		Placement.FACING:
			out["orientation"] = Orient.from_basis(basis_facing(-hdir))
		Placement.FACING_6:
			var dir := -dominant_axis(look)                 # the front looks back at the player
			out["orientation"] = Orient.from_basis(basis_facing(dir, Vector3i.UP if dir.y == 0 else hdir))
		Placement.FACE:
			out["orientation"] = Orient.from_basis(basis_facing(normal, Vector3i.UP if normal.y == 0 else hdir))
		Placement.FREE:
			var off := frac - Vector3(0.5, 0.5, 0.5)
			off -= Vector3(normal) * off.dot(Vector3(normal))
			var up := dominant_axis(off)
			if off.length() < 0.05 or Vector3(up).dot(Vector3(normal)) != 0.0:     # clicked the middle: roll upright
				up = Vector3i.UP if normal.y == 0 else hdir
			out["orientation"] = Orient.from_basis(basis_facing(normal, up))
		Placement.SLAB:
			out["part"] = 1 if high else 0
		Placement.STAIRS:
			out["state"] = {"facing": STAIR_DIRS.find(hdir), "half": &"top" if high else &"bottom"}
		Placement.TRAPDOOR:
			var wall := -normal if normal.y == 0 else hdir          # the side it hinges on
			out["part"] = 1 if high else 0
			out["state"] = {"turns": posmod(roundi(atan2(wall.x, wall.z) / (PI / 2.0)), 4)}
		Placement.GATE:
			out["state"] = {"turns": posmod(roundi(atan2(-hdir.x, -hdir.z) / (PI / 2.0)), 4)}
	return out


## The four sideways directions, counter-clockwise from above, starting at +X. A stair's "facing" is an index into
## this: the direction its tall back is on (the way you walk UP it). Index + 1 is a counter-clockwise quarter-turn.
const STAIR_DIRS: Array[Vector3i] = [Vector3i(1, 0, 0), Vector3i(0, 0, -1), Vector3i(-1, 0, 0), Vector3i(0, 0, 1)]


static func is_multi(block_id: StringName) -> bool:
	return MULTI.has(kind_of(block_id))


static func parts(block_id: StringName) -> Array:
	return MULTI[kind_of(block_id)]["parts"].keys()


## Mesh names of every model a block can show, indexed by the cell's part number. Empty for an ordinary block.
##   bed / door: "<id>_<part>" (a door also has its right-hinged extras)    slab / stairs / trapdoor: "<mesh_name><suffix>"
static func model_names(block: BlockDef) -> Array[String]:
	var out: Array[String] = []
	var k := kind_for(block)
	if MULTI.has(k) and is_multi(block.id):
		for part: StringName in MULTI[k]["parts"]:
			out.append(part_mesh(block.id, part))
		for part: StringName in MULTI[k].get("extra_meshes", []):
			out.append(part_mesh(block.id, part))
	elif VARIANT_MESHES.has(k):
		for suffix: String in VARIANT_MESHES[k]:
			out.append(block.mesh_name + suffix)
	return out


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
		var all_parts: Array = MULTI[kind]["parts"].keys() + MULTI[kind].get("extra_meshes", [])
		for part: StringName in all_parts:
			var suffix := "_" + String(part)
			if mesh_name.ends_with(suffix):
				var base := mesh_name.trim_suffix(suffix)
				if kind_of(StringName(base)) == kind:
					return StringName(base)
	for kind: StringName in VARIANT_MESHES:
		for suffix: String in VARIANT_MESHES[kind]:
			if suffix != "" and mesh_name.ends_with(suffix):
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
	return block.waterloggable or kind_for(block) in [&"fence", &"slab", &"stairs", &"trapdoor"]


## Fences join other fences, and any opaque full cube (stone, planks, ...). Leaves, glass, ice, chests,
## levers, torches and the like don't: that's decided by the block's own flags (BlockModels.occludes_of),
## so new blocks are right automatically and no id list needs maintaining.
static func fence_connects(neighbor: BlockDef, needs_support: Array) -> bool:
	if neighbor == null:
		return false
	match kind_of(neighbor.id):
		&"fence": return true
		&"bed", &"door", &"trapdoor": return false
	if neighbor.id in needs_support:
		return false
	return BlockModels.occludes_of(neighbor) and neighbor.collides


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
		if Registry.blocks_by_mesh.has(mesh_name) or block_for_mesh(mesh_name) != &"" or is_variant_mesh(mesh_name):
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


## Is this library item just a variant of another block's mesh (a door's right-hinged or open model, a fence arm,
## an open gate...)? Those have no BlockDef of their own and shouldn't be reported as unbreakable.
static func is_variant_mesh(mesh_name: String, depth := 0) -> bool:
	if depth > 3:
		return false
	for suffix: String in VARIANT_SUFFIXES:
		if mesh_name.ends_with(suffix):
			var base := mesh_name.trim_suffix(suffix)
			if Registry.blocks_by_mesh.has(base) or block_for_mesh(base) != &"" or is_variant_mesh(base, depth + 1):
				return true
	return false
