@tool
extends EditorScript
## Bulk-generates BlockDef, BlockItemDef and ItemDef resources.
##
## HOW TO RUN: open this file in the Script editor, then File > Run (Ctrl+Shift+X).
##
## WHAT IT DOES
##   BlockDef      one per mesh in the terrain MeshLibrary (variants like furnace_lit / bed parts are
##                 folded into their base block).
##   BlockItemDef  one per BlockDef, same id, block_id = that block.
##   ItemDef       one per icon .png in ITEM_TEXTURE_DIR that is NOT a block (sticks, ingots, tools...).
##
## It NEVER overwrites a .tres that already exists (unless OVERWRITE = true), so anything you've
## tweaked by hand is safe and you can re-run it whenever you add new meshes or sprites.
## Properties are set by reflection: if your defs don't have a field named below, it's skipped
## with one warning instead of an error. Rename the keys in _block_props() etc. to match yours.

const MESH_LIBRARY := "uid://dgqqtmwpwy6eu"                 # TERRAIN_MESH_LIBRARY from hud.gd
const ITEM_TEXTURE_DIR := "res://assets/textures/item"      # <- CHANGE: folder with your item sprites
const EXTRA_ICON_DIRS: Array[String] = ["res://assets/textures/block"]   # <- CHANGE: block sprites, if any

const BLOCK_OUT := "res://data/blocks"
const BLOCK_ITEM_OUT := "res://data/block_items"
const ITEM_OUT := "res://data/items"

const OVERWRITE := true
const DRY_RUN := false    # true = only print what would be created

## First keyword found in the id wins, so put specific names before general ones.
const HARDNESS_RULES := [
	["bedrock", -1.0], ["obsidian", 50.0], ["deepslate", 3.0], ["ore", 3.0],
	["leaves", 0.2], ["glass", 0.3], ["wool", 0.8], ["bed", 0.2], ["door", 3.0],
	["log", 2.0], ["wood", 2.0], ["planks", 2.0], ["fence", 2.0], ["brick", 2.0],
	["dirt", 0.5], ["sand", 0.5], ["gravel", 0.6], ["grass", 0.6], ["stone", 1.5],
]
const DEFAULT_HARDNESS := 1.0

## Items that don't stack to 64. Matched against the end of the id.
const STACK_1_SUFFIXES: Array[String] = ["_sword", "_pickaxe", "_axe", "_shovel", "_hoe", "_helmet",
		"_chestplate", "_leggings", "_boots", "_bucket", "_bed"]
const STACK_16_IDS: Array[String] = ["ender_pearl", "egg", "snowball", "oak_sign", "bucket"]

var _warned := {}


func _run() -> void:
	var lib: MeshLibrary = load(MESH_LIBRARY)
	var icons := _scan_icons([ITEM_TEXTURE_DIR] + EXTRA_ICON_DIRS)

	# --- 1. work out the block ids and their mesh names ------------------------------------
	var blocks := {}    # block id -> mesh_name
	for i in lib.get_item_list():
		var mesh_name := lib.get_item_name(i)
		var base := String(BlockRules.block_for_mesh(mesh_name))
		if base == "":
			blocks[mesh_name] = mesh_name
		elif not blocks.has(base):
			# multi-part / variant block: use the base mesh if the library has one, else this part's
			var has_base := lib.find_item_by_name(base) != GridMap.INVALID_CELL_ITEM
			blocks[base] = base if has_base else mesh_name

	# --- 2. create the resources --------------------------------------------------------------
	var count := {"BlockDef": 0, "BlockItemDef": 0, "ItemDef": 0, "skipped": 0}
	var no_icon: Array[String] = []

	for id: String in blocks:
		var icon: Texture2D = icons.get(id)
		if icon == null:
			no_icon.append(id)
		_save(BlockDef.new(), BLOCK_OUT, id, _block_props(id, blocks[id]), count, "BlockDef")
		_save(BlockItemDef.new(), BLOCK_ITEM_OUT, id, _block_item_props(id, icon), count, "BlockItemDef")

	for id: String in icons:
		if blocks.has(id):
			continue
		_save(ItemDef.new(), ITEM_OUT, id, _item_props(id, icons[id]), count, "ItemDef")

	# --- 3. report ------------------------------------------------------------------------------
	print("generate_defs: %d BlockDef, %d BlockItemDef, %d ItemDef %s, %d already existed (left alone)" % [
			count["BlockDef"], count["BlockItemDef"], count["ItemDef"],
			"WOULD BE created" if DRY_RUN else "created", count["skipped"]])
	if not no_icon.is_empty():
		no_icon.sort()
		print("generate_defs: %d blocks have no flat icon (will need a 3D render): %s" % [no_icon.size(), ", ".join(no_icon)])
	if not DRY_RUN:
		EditorInterface.get_resource_filesystem().scan()


# --- What goes in each def. Rename keys here to match your real property names. ------------

func _block_props(id: String, mesh_name: String) -> Dictionary:
	return {
		"id": StringName(id),
		"mesh_name": mesh_name,
		"display_name": _pretty(id),
		"hardness": _hardness(id),
	}


func _block_item_props(id: String, icon: Texture2D) -> Dictionary:
	return {
		"id": StringName(id),
		"block_id": StringName(id),
		"display_name": _pretty(id),
		"icon": icon,
		"max_stack": _max_stack(id),
	}


func _item_props(id: String, icon: Texture2D) -> Dictionary:
	return {
		"id": StringName(id),
		"display_name": _pretty(id),
		"icon": icon,
		"max_stack": _max_stack(id),
	}


# --- Helpers -------------------------------------------------------------------------------------

func _pretty(id: String) -> String:
	return id.replace("_", " ").capitalize()


func _hardness(id: String) -> float:
	for rule: Array in HARDNESS_RULES:
		if id.contains(rule[0]):
			return rule[1]
	return DEFAULT_HARDNESS


func _max_stack(id: String) -> int:
	if id in STACK_16_IDS:
		return 16
	for suffix in STACK_1_SUFFIXES:
		if id.ends_with(suffix):
			return 1
	return 64


## name (file name without .png) -> Texture2D. Earlier folders win on a name clash.
func _scan_icons(dirs: Array) -> Dictionary:
	var out := {}
	for dir: String in dirs:
		for file in DirAccess.get_files_at(dir):
			if not file.ends_with(".png"):
				continue
			var key := file.get_basename()
			if not out.has(key):
				out[key] = load(dir.path_join(file))
	return out


func _save(res: Resource, folder: String, id: String, props: Dictionary, count: Dictionary, label: String) -> void:
	var path := folder.path_join(id + ".tres")
	if FileAccess.file_exists(path) and not OVERWRITE:
		count["skipped"] += 1
		return
	_put(res, props)
	count[label] += 1
	if DRY_RUN:
		print("  would create ", path)
		return
	DirAccess.make_dir_recursive_absolute(folder)
	var err := ResourceSaver.save(res, path)
	if err != OK:
		push_error("generate_defs: could not save %s (error %d)" % [path, err])


## Sets only the properties this resource actually has; warns once per missing property name.
func _put(res: Resource, props: Dictionary) -> void:
	var have := {}
	for p in res.get_property_list():
		have[p["name"]] = true
	for key: String in props:
		if have.has(key):
			res.set(key, props[key])
		elif not _warned.has(key):
			_warned[key] = true
			push_warning("generate_defs: %s has no property '%s', skipped" % [res.get_class(), key])
