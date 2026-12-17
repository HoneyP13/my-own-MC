class_name ItemDisplay
extends RefCounted
## Decides, per item, whether it is drawn as a flat 2D sprite or as a 3D model, in the inventory icon, as a
## dropped item and in the hand. One rule in one place, so BlockIcons, dropped_item.gd and the held item
## can't disagree.
##
##   SPRITE  the item's flat texture (def.icon). In the world it is the extruded sprite from ItemMesh.for_icon.
##   MODEL   a 3D mesh from a MeshLibrary: the block's own mesh, an item-specific mesh ("white_bed_item"),
##           or, for multi-part blocks like beds, all the parts glued back together.
##   AUTO    the old rule: a block item whose block isn't in NEEDS_SUPPORT is a model, everything else a sprite.
##
## Three ways to choose, strongest first:
##   1. a per-item setting: add   @export var display := ItemDisplay.Mode.AUTO   to ItemDef / BlockItemDef
##      and pick it in the inspector (this file reads it with def.get(&"display"), so nothing breaks until you add it)
##   2. the id lists below (by id or suffix, same style as BlockRules)
##   3. AUTO

enum Mode { AUTO, SPRITE, MODEL }

## Always flat, even though they are blocks.
const SPRITE_IDS: Array[StringName] = [&"torch", &"lever", &"ladder", &"vine", &"allium", &"armor_stand",
	&"bamboo", &"azure_bluet", &"mangrove_propagule", &"blue_orchid", &"ice_crystal", &"short_grass",
	&"tall_grass", &"icicle", &"pitcher_plant", &"poppy", &"potato", &"redstone", &"campfire", &"string", &"wither_rose",
	&"fern", &"large_fern", &"sugar_cane", &"bush", &"cactus_flower", &"cake", &"cobweb", &"cornflower",
	&"hopper", &"glass_pane", &"amethyst_cluster", &"pointed_dripstone", &"wildflowers", &"fire", &"nether_wart",
	&"leaf_litter", &"egg", &"ice_cube", &"snowball", &"oxeye_daisy", &"lily_pad", &"lily_of_the_valley",
	&"candle", &"torchflower", &"carrot", &"dandelion", &"golden_dandelion", &"tripwire_hook", &"spyglass",
	&"sunflower", &"lilac", &"peony", &"cauldron", &"chorus_fruit", &"cocoa_beans", &"flower_pot", &"kelp",
	&"powder_snow_bucket", &"red_shrub", &"resin_clump", &"seagrass", &"short_dry_grass", &"tall_dry_grass",
	&"sulfur_spike", &"sweet_berries", &"tall_seagrass", &"nether_sprouts", &"nether_warts", &"glow_lichen"]
const SPRITE_SUFFIXES: Array[String] = ["_torch", "_sapling", "_rail", "_door", "_candle", "_cushion",
"_stained_glass_pane", "_eyeblossom", "_coral", "_coral_fan", "_campfire", "_lantern", "_seeds", "_mushroom",
"_fungus", "_egg", "_spawn_egg", "_boat", "_chest_boat", "_tulip", "_roots", "_vines", "_chain", "_bars",
"_amethyst_bud", "_bush"]

## Always 3D, even though they are normally split into parts or aren't a plain block item.
const MODEL_IDS: Array[StringName] = [&"shield"]
const MODEL_SUFFIXES: Array[String] = ["_bed", "_fence", "_wall"]

## id -> library item name, when the item mesh isn't called "<id>_item" or the block's mesh_name.
const MESH_OVERRIDES := {}

## Libraries to search AFTER the one you pass in (your item-mesh library, say). Set once at startup.
static var extra_libraries: Array[MeshLibrary] = []


## Flat or 3D for this item. `def` is the ItemDef / BlockItemDef, `block` its BlockDef (or null).
static func resolve(def: Object, block: Object = null, needs_support := false) -> Mode:
	if def == null:
		return Mode.SPRITE
	var own: Variant = def.get(&"display")
	if own is int and own != Mode.AUTO:
		return own as Mode
	var id := StringName(def.get(&"id"))
	if id in MODEL_IDS or _suffix(id, MODEL_SUFFIXES):
		return Mode.MODEL
	if id in SPRITE_IDS or _suffix(id, SPRITE_SUFFIXES):
		return Mode.SPRITE
	if block == null or needs_support:
		return Mode.SPRITE
	var block_id: Variant = def.get(&"block_id")
	if block_id != null and StringName(block_id) != id:
		return Mode.SPRITE          # an item that merely PLACES a block (a bucket, a seed)
	return Mode.MODEL


## Library item names to try, best first.
static func mesh_candidates(def: Object, block: Object = null) -> Array[String]:
	var id := String(def.get(&"id"))
	var out: Array[String] = []
	if MESH_OVERRIDES.has(StringName(id)):
		out.append(MESH_OVERRIDES[StringName(id)])
	out.append(id + "_item")
	if block != null:
		var mn := String(block.get(&"mesh_name"))
		if mn != "":
			out.append(mn)
	out.append(id)
	return out


## The mesh to draw for a MODEL item, or null (then fall back to the sprite).
static func find_mesh(def: Object, block: Object, libs: Array) -> Mesh:
	var all: Array = libs.duplicate()
	all.append_array(extra_libraries)
	for name in mesh_candidates(def, block):
		for lib: MeshLibrary in all:
			var i := lib.find_item_by_name(name)
			if i != -1 and lib.get_item_mesh(i) != null:
				return lib.get_item_mesh(i)
	# No single mesh: a multi-part block (bed) is glued back together from its parts.
	var block_id := StringName(block.get(&"id")) if block != null else StringName(def.get(&"id"))
	if BlockRules.is_multi(block_id):
		for lib: MeshLibrary in all:
			var m := _assemble_parts(block_id, lib)
			if m != null:
				return m
	return null


## Foot + head side by side, each turned the way BlockStates.place_multi turns them (mesh_turns), at the offset
## BlockRules gives each part. The result sits in the same space as a normal cell mesh.
static func _assemble_parts(block_id: StringName, lib: MeshLibrary) -> Mesh:
	var turn := Basis(Vector3.UP, BlockRules.mesh_turns(block_id) * PI / 2.0)
	var tools := {}      # material -> SurfaceTool
	var any := false
	for part: StringName in BlockRules.parts(block_id):
		var i := lib.find_item_by_name(BlockRules.part_mesh(block_id, part))
		if i == -1 or lib.get_item_mesh(i) == null:
			return null
		var mesh := lib.get_item_mesh(i)
		var xf := Transform3D(turn, Vector3(BlockRules.part_offset(block_id, part, 0))) * lib.get_item_mesh_transform(i)
		for s in mesh.get_surface_count():
			var mat := mesh.surface_get_material(s)
			if not tools.has(mat):
				var st := SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				st.set_material(mat)
				tools[mat] = st
			(tools[mat] as SurfaceTool).append_from(mesh, s, xf)
			any = true
	if not any:
		return null
	var out := ArrayMesh.new()
	for mat in tools:
		(tools[mat] as SurfaceTool).commit(out)
	return out


static func _suffix(id: StringName, suffixes: Array[String]) -> bool:
	var s := String(id)
	for suffix in suffixes:
		if s.ends_with(suffix):
			return true
	return false
