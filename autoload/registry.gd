# scripts/registry.gd
extends Node


var items := {}            # StringName -> ItemDef
var blocks := {}           # StringName -> BlockDef
var blocks_by_mesh := {}   # mesh name -> BlockDef (to go from a hit cell back to its def)

var dyes: Dictionary[StringName, DyeType] = {}
var effects: Dictionary[StringName, StatusEffect] = {}
var potions: Dictionary[StringName, PotionType] = {}
var hud_icons: Dictionary[StringName, HUDIcon] = {}
#var particles: Dictionary[StringName, SpriteFrames] = {}

## What a chunk stores for a block: a small integer, 0 = air. Index = runtime id.
## These numbers are NOT stable between versions of the game (adding a block shifts them), so saves
## store a table of names next to the chunks and remap on load; never save a runtime id anywhere else.
var runtime_blocks: Array = [null]   # runtime id -> BlockDef
var runtime_of := {}                 # block id -> runtime id

var items_by_tag := {}     # tag name (&"#planks") -> Array[StringName]: every item that carries that tag

func _ready() -> void:
	_load_dir("res://data/items", items)
	_load_dir("res://data/block_items", items)
	_load_dir("res://data/entity_items", items)
	_load_dir("res://data/blocks", blocks)
	# Tags need the blocks to exist first: they are read from each BlockDef's own `tags` list.
	Tags.clear()
	for b: BlockDef in blocks.values():
		for t in b.tags:
			Tags.add_entry(StringName(t), b.id)
	Tags.load_java_folder("res://data/minecraft/tags/block")      # the folder of vanilla tag JSON you already extracted
	_build_indexes()
	_validate_keys()
	_load_dir("res://data/dyes", dyes)
	_load_dir("res://data/effects", effects)
	_load_dir("res://data/potions", potions)
	_load_dir("res://data/icons", hud_icons)

func _build_indexes() -> void:
	blocks_by_mesh.clear()
	for b in blocks.values():
		blocks_by_mesh[b.mesh_name] = b
	runtime_blocks = [null]
	runtime_of.clear()
	var ids := blocks.keys()
	ids.sort()
	for id in ids:
		runtime_of[id] = runtime_blocks.size()
		runtime_blocks.append(blocks[id])
	items_by_tag.clear()
	for def: ItemDef in items.values():
		for t in def.tags:
			var key := StringName(t)
			if not items_by_tag.has(key):
				items_by_tag[key] = []
			items_by_tag[key].append(def.id)

func _load_dir(path: String, into: Dictionary) -> void:
	for f in DirAccess.get_files_at(path):
		f = f.trim_suffix(".remap")          # exported builds rename resources
		if not f.ends_with(".tres"): continue
		var res = load(path + "/" + f)
		if res is ItemDef and res.display_name == "":
			res.display_name = String(res.id).capitalize()    # a blank name means "make it from the id"
		into[res.id] = res


func get_item(id: StringName) -> ItemDef:
	return items.get(id)


func get_block(id: StringName) -> BlockDef:
	return blocks.get(id)


func get_block_by_mesh_name(mesh_name: String) -> BlockDef:
	return blocks_by_mesh.get(mesh_name)




# --- Tags ------------------------------------------------------------------------------------------------
# A recipe slot, a SMELTING entry or a FUEL entry is keyed EITHER by an item id (&"stick": exactly that item)
# OR by a tag (ItemDef.Tag.PLANKS, which is &"#planks": any item that carries that tag). Tags always start with
# "#" and item ids never do, so both kinds of key can sit in one dictionary and is_tag() tells them apart.

func is_tag(key: Variant) -> bool:
	return (key is StringName or key is String) and String(key).begins_with("#")


func has_tag(item_id: StringName, tag: StringName) -> bool:
	var def: ItemDef = items.get(item_id)
	return def != null and def.has_tag(tag)


## Does this item satisfy a recipe/table key (an item id or a tag)?
func matches(key: Variant, item_id: StringName) -> bool:
	return has_tag(item_id, key) if is_tag(key) else key == item_id


## Look an item up in a table keyed by ids and/or tags (SMELTING, FUEL). An entry for the exact id wins
## over a tag entry. Returns null when nothing matches.
func lookup(table: Dictionary, item_id: StringName) -> Variant:
	if table.has(item_id):
		return table[item_id]
	var def: ItemDef = items.get(item_id)
	if def != null:
		for t in def.tags:
			if table.has(t):
				return table[t]
	return null


## What this item smelts into (an item id), or null if it can't be smelted.
func smelts_to(item_id: StringName) -> Variant:
	return lookup(RecipeData.SMELTING, item_id)


## How many seconds this item burns, or 0.0 if it isn't fuel.
func fuel_time(item_id: StringName) -> float:
	var t: Variant = lookup(RecipeData.FUEL, item_id)    # was SMELTING_INFO (the cook-time table), so nothing ever counted as fuel
	return float(t) if t != null else 0.0


## Seconds this item takes to smelt (10 if the table has no entry).
func cook_time(item_id: StringName) -> float:
	var info: Variant = lookup(RecipeData.SMELTING_INFO, item_id)
	return float(info.get("time", 10.0)) if info is Dictionary else 10.0


## Armor slots in the order of ARMOR_SLOTS: 0 head, 1 torso, 2 legs, 3 feet. Replaces the ARMOR table.
const ARMOR_TAGS := [ItemDef.Tag.HEAD_ARMOR, ItemDef.Tag.CHEST_ARMOR, ItemDef.Tag.LEG_ARMOR, ItemDef.Tag.FOOT_ARMOR]

func can_wear(item_id: StringName, slot: int) -> bool:
	return has_tag(item_id, ARMOR_TAGS[slot])


## Startup check: warns (once per key) about a tag nothing carries, or an id that isn't an item. Both would
## make a recipe, fuel or smelting entry silently never work.
func _validate_keys() -> void:
	for problem in find_key_problems():
		push_warning("Registry: " + problem)


func find_key_problems() -> Array[String]:
	var problems: Array[String] = []
	var warned := {}
	for r in RecipeData.RECIPES:
		var keys: Array = []
		if r.ingredients is Dictionary:
			keys = r.ingredients.keys()
		else:
			for e in r.ingredients:
				if e != null:
					keys.append(e.keys()[0])
		for key in keys:
			_check_key(key, "recipe for '%s'" % r.result, warned, problems)
	for key in RecipeData.SMELTING:
		_check_key(key, "SMELTING", warned, problems)
	for key in RecipeData.FUEL:
		_check_key(key, "FUEL", warned, problems)
	return problems


func _check_key(key: Variant, where: String, warned: Dictionary, problems: Array[String]) -> void:
	if warned.has(key):
		return
	if is_tag(key):
		if not items_by_tag.has(key):
			warned[key] = true
			problems.append("%s uses the tag %s, but no item carries that tag" % [where, key])
	elif not items.has(key):
		warned[key] = true
		problems.append("%s uses '%s', which is not an item" % [where, key])
