extends SceneTree
## One-time converter: old item .tres files (item_type / attributes / give_effect / integer tags) -> the component format.
##
## Run it from your project folder, AFTER the new scripts are in place and the old item_def.gd is deleted:
##     godot --headless --path . -s res://tools/convert_items.gd
## Add `-- --no-backup` after the script to skip the backups. Backups go to res://data/_old_items_backup/ (the Registry
## only reads the folders directly under res://data/items, block_items and entity_items, so backups are never loaded).
##
## What each old thing becomes:
##   attributes: DURABILITY        -> MaxDamageComponent
##               ATTACK_DAMAGE n   -> AttributeModifier attack_damage +(n - 1), main hand (so attack_damage() is still n)
##               ARMOR n/TOUGHNESS -> AttributeModifier armor / armor_toughness, in the slot the armor tags say
##               HUNGER / SATURATION -> FoodComponent
##   give_effect (effect -> seconds)  -> a ConsumableComponent that applies those effects (assumes the float is seconds)
##   item_type:  FOOD -> Food + Consumable, ARMOR -> Equippable, TOOL -> ToolComponent (one rule from the tool tag, so
##               fill in the speeds), COMPOSTABLE -> CompostableComponent, WEAPON -> WeaponComponent
##   tags (ints) -> names: 179 -> "#swords"
##   anything with no component yet (CROP, POTION, SATURATION_BOOST...) -> kept in a CustomDataComponent so no data is lost
## Status effects become files in res://data/effects/ (all 42 are created if missing).

const DIRS := ["res://data/items", "res://data/block_items", "res://data/entity_items"]
const EFFECT_DIR := "res://data/effects"
const BACKUP_DIR := "res://data/_old_items_backup"

const TYPES := ["NONE", "TOOL", "WEAPON", "ARMOR", "FOOD", "FARMABLE_CONSUMABLE", "CROP", "PROJECTILE", "CONTAINER", "WORKBENCH", "COMPOSTABLE", "SPAWN_EGG", "POTION"]
const ATTRS := ["DURABILITY", "ATTACK_DAMAGE", "ARMOR", "HUNGER", "SATURATION", "SATURATION_BOOST", "TOUGHNESS"]
const EFFECTS := ["NONE", "ABSORPTION", "UNLUCK", "BAD_OMEN", "BLINDNESS", "BREATH_OF_THE_NAUTILUS", "CONDUIT_POWER", "DARKNESS", "DOLPHINS_GRACE", "FATAL_POISON", "FIRE_RESISTANCE", "FREEZING", "GLOWING", "HASTE", "HEALTH_BOOST", "HERO_OF_THE_VILLAGE", "HUNGER", "INFESTED", "INSTANT_DAMAGE", "INSTANT_HEALTH", "INVISIBILITY", "JUMP_BOOST", "LEVITATION", "LUCK", "MINING_FATIGUE", "NAUSEA", "NIGHT_VISION", "OOZING", "POISON", "RAID_OMEN", "REGENERATION", "RESISTANCE", "SATURATION", "SLOWNESS", "SLOW_FALLING", "SPEED", "STRENGTH", "TRIAL_OMEN", "WATER_BREATHING", "WEAKNESS", "WEAVING", "WIND_CHARGED", "WITHER"]
## beneficial / harmful / neutral, and whether it acts instantly
const EFFECT_INFO := {
	"ABSORPTION": ["beneficial", false], "UNLUCK": ["harmful", false], "BAD_OMEN": ["neutral", false], "BLINDNESS": ["harmful", false],
	"BREATH_OF_THE_NAUTILUS": ["beneficial", false], "CONDUIT_POWER": ["beneficial", false], "DARKNESS": ["harmful", false],
	"DOLPHINS_GRACE": ["beneficial", false], "FATAL_POISON": ["harmful", false], "FIRE_RESISTANCE": ["beneficial", false],
	"FREEZING": ["harmful", false], "GLOWING": ["neutral", false], "HASTE": ["beneficial", false], "HEALTH_BOOST": ["beneficial", false],
	"HERO_OF_THE_VILLAGE": ["beneficial", false], "HUNGER": ["harmful", false], "INFESTED": ["harmful", false],
	"INSTANT_DAMAGE": ["harmful", true], "INSTANT_HEALTH": ["beneficial", true], "INVISIBILITY": ["beneficial", false],
	"JUMP_BOOST": ["beneficial", false], "LEVITATION": ["harmful", false], "LUCK": ["beneficial", false], "MINING_FATIGUE": ["harmful", false],
	"NAUSEA": ["harmful", false], "NIGHT_VISION": ["beneficial", false], "OOZING": ["harmful", false], "POISON": ["harmful", false],
	"RAID_OMEN": ["neutral", false], "REGENERATION": ["beneficial", false], "RESISTANCE": ["beneficial", false],
	"SATURATION": ["beneficial", true], "SLOWNESS": ["harmful", false], "SLOW_FALLING": ["beneficial", false], "SPEED": ["beneficial", false],
	"STRENGTH": ["beneficial", false], "TRIAL_OMEN": ["neutral", false], "WATER_BREATHING": ["beneficial", false], "WEAKNESS": ["harmful", false],
	"WEAVING": ["harmful", false], "WIND_CHARGED": ["harmful", false], "WITHER": ["harmful", false],
}
## Old tag order (the Tag enum), so the integers in old files can be turned back into names. Index = enum value.
const TAGS: Array[String] = [
	"ACACIA_LOGS", "ANVIL", "ARMADILLO_FOOD", "ARROWS", "AXES", "AXOLOTL_FOOD",
	"BAMBOO_BLOCKS", "BANNERS", "BARS", "BEACON_PAYMENT_ITEMS", "BEDS", "BEE_FOOD",
	"BIRCH_LOGS", "BOATS", "BOOK_CLONING_TARGET", "BOOKSHELF_BOOKS", "BREAKS_DECORATED_POTS", "BREWING_POTION_INPUTS",
	"BUNDLES", "BUTTONS", "CAMEL_FOOD", "CAMEL_HUSK_FOOD", "CANDLES", "CAT_COLLAR_DYES",
	"CAT_FOOD", "CAULDRON_CAN_REMOVE_DYE", "CHAINS", "CHERRY_LOGS", "CHEST_ARMOR", "CHEST_BOATS",
	"CHICKEN_FOOD", "CLONABLE_MAPS", "CLUSTER_MAX_HARVESTABLES", "COAL_ORES", "COALS", "COMPASSES",
	"COMPLETES_FIND_TREE_TUTORIAL", "CONCRETE", "CONCRETE_POWDERS", "CONCRETE_SLABS", "CONCRETE_STAIRS", "COPPER",
	"COPPER_CHESTS", "COPPER_GOLEM_STATUES", "COPPER_ORES", "COPPER_TOOL_MATERIALS", "COW_FOOD", "CREEPER_DROP_MUSIC_DISCS",
	"CREEPER_IGNITERS", "CRIMSON_STEMS", "CUSHIONS", "DAMPENS_VIBRATIONS", "DARK_OAK_LOGS", "DECORATED_POT_INGREDIENTS",
	"DECORATED_POT_SHERDS", "DIAMOND_ORES", "DIAMOND_TOOL_MATERIALS", "DIRT", "DOORS", "DOUSES_CAMPFIRES",
	"DROWNED_PREFERRED_WEAPONS", "DUPLICATES_ALLAYS", "DYES", "EGGS", "EMERALD_ORES", "EXTENDABLE_MAPS",
	"FENCE_GATES", "FENCES", "FISHES", "FLOWERS", "FOOT_ARMOR", "FOX_FOOD",
	"FREEZE_IMMUNE_WEARABLES", "FROG_FOOD", "FROSTBITE_PREFFERED_WEAPONS", "FURNACE_FUEL_BOTTOM_TAKEABLE", "FURNACE_MINECART_FUEL", "GAZE_DISGUISE_EQUIPMENT",
	"GLAZED_TERRACOTTA", "GOAT_FOOD", "GOLD_ORES", "GOLD_TOOL_MATERIALS", "GRASS_BLOCKS", "HANGING_SIGNS",
	"HAPPY_GHAST_FOOD", "HAPPY_GHAST_TEMPT_ITEMS", "HARNESSES", "HEAD_ARMOR", "HOES", "HOGLIN_FOOD",
	"HORSE_FOOD", "HORSE_TEMPT_ITEMS", "IGNORED_BY_PIGLIN_BABIES", "IRON_ORES", "IRON_TOOL_MATERIALS", "JUKEBOX_CONTAINERS",
	"JUNGLE_LOGS", "KNOCKS_BACK_PLAYERS_EVEN_WITH_ZERO_DAMAGE", "LANTERNS", "LAPIS_ORES", "LEAVES", "LECTERN_BOOKS",
	"LEG_ARMOR", "LIGHTNING_RODS", "LLAMA_FOOD", "LLAMA_TEMPT_ITEMS", "LOGS", "LOGS_THAT_BURN",
	"LOOM_DYES", "LOOM_PATTERNS", "MANGROVE_LOGS", "MAP_INVISIBILITY_EQUIPMENT", "MEAT", "METAL_NUGGETS",
	"MOSS_BLOCKS", "MUD", "MUSHROOMS", "NAUTILUS_BUCKET_FOOD", "NAUTILUS_FOOD", "NAUTILUS_TAMING_ITEMS",
	"NETHERITE_TOOL_MATERIALS", "NON_FLAMMABLE_WOOD", "NOTEBLOCK_TOP_INSTRUMENTS", "OAK_LOGS", "OCELOT_FOOD", "ORES",
	"PALE_OAK_LOGS", "PANDA_EATS_FROM_GROUND", "PANDA_FOOD", "PARROT_FOOD", "PARROT_POISONOUS_FOOD", "PICKAXES",
	"PIG_FOOD", "PIGLIN_FOOD", "PIGLIN_LOVED", "PIGLIN_PREFERRED_WEAPONS", "PIGLIN_REPELLENTS", "PIGLIN_SAFE_ARMOR",
	"PILLAGER_PREFERRED_WEAPONS", "PLANKS", "POPLAR_LOGS", "RABBIT_FOOD", "RAILS", "REDSTONE_ORES",
	"REPAIRS_CHAIN_ARMOR", "REPAIRS_COPPER_ARMOR", "REPAIRS_DIAMOND_ARMOR", "REPAIRS_GOLD_ARMOR", "REPAIRS_IRON_ARMOR", "REPAIRS_LEATHER_ARMOR",
	"REPAIRS_NETHERITE_ARMOR", "REPAIRS_TURTLE_ARMOR", "REPAIRS_WOLF_ARMOR", "SAND", "SAPLINGS", "SHEARABLE_FROM_COPPER_GOLEM",
	"SHEEP_FOOD", "SHEEP_WOOL_DYES", "SHOVELS", "SHULKER_BOXES", "SIGNS", "SKELETON_PREFERRED_WEAPONS",
	"SKULLS", "SLABS", "SMALL_FLOWERS", "SMELTS_TO_GLASS", "SNIFFER_FOOD", "SOUL_FIRE_BASE_BLOCKS",
	"SPEARS", "SPRUCE_LOGS", "STAIRS", "STONE_BRICKS", "STONE_BUTTONS", "STONE_CRAFTING_MATERIALS",
	"STONE_TOOL_MATERIALS", "STRIDER_FOOD", "STRIDER_TEMPT_ITEMS", "SULFUR_CUBE_FOOD", "SULFUR_CUBE_SWALLOWABLE", "SWORDS",
	"TERRACOTTA", "TRAPDOORS", "TRIM_MATERIALS", "TRIMMABLE_ARMOR", "TURTLE_FOOD", "VILLAGER_PICKS_UP",
	"VILLAGER_PLANTABLE_SEEDS", "WALLS", "WARPED_STEMS", "WART_BLOCKS", "WITHER_SKELETON_DISLIKED_WEAPONS", "WOLF_COLLAR_DYES",
	"WOLF_FOOD", "WOODEN_BUTTONS", "WOODEN_DOORS", "WOODEN_FENCES", "WOODEN_PRESSURE_PLATES", "WOODEN_SHELVES",
	"WOODEN_SLABS", "WOODEN_STAIRS", "WOODEN_TOOL_MATERIALS", "WOODEN_TRAPDOORS", "WOOL", "WOOL_CARPETS",
	"WOOL_SLABS", "WOOL_STAIRS", "ZOMBIE_HORSE_FOOD",
]
const ARMOR_SLOT_TAGS := {"HEAD_ARMOR": "head", "CHEST_ARMOR": "chest", "LEG_ARMOR": "legs", "FOOT_ARMOR": "feet"}
const TOOL_RULE_TAGS := {"PICKAXES": "#mineable/pickaxe", "AXES": "#mineable/axe", "SHOVELS": "#mineable/shovel", "HOES": "#mineable/hoe"}

var backup := true
var converted := 0
var skipped := 0
var warnings := 0


func _initialize() -> void:
	backup = not OS.get_cmdline_user_args().has("--no-backup")
	_make_effect_files()
	for dir in DIRS:
		for f in DirAccess.get_files_at(dir):
			f = f.trim_suffix(".remap")
			if f.ends_with(".tres"):
				_convert_file(dir + "/" + f)
	print("Converted %d item files, skipped %d, %d warnings." % [converted, skipped, warnings])
	quit(1 if warnings > 0 else 0)


func _warn(path: String, msg: String) -> void:
	warnings += 1
	print("  WARNING %s: %s" % [path, msg])


# --- Effects -----------------------------------------------------------------------------------------------------

func _effect_path(name: String) -> String:
	return "%s/%s.tres" % [EFFECT_DIR, name.to_lower()]


func _make_effect_files() -> void:
	DirAccess.make_dir_recursive_absolute(EFFECT_DIR)
	for name in EFFECT_INFO:
		var path := _effect_path(name)
		if FileAccess.file_exists(path):
			continue
		var e := MobEffectDef.new()
		e.id = StringName(name.to_lower())
		e.display_name = name.capitalize()
		e.category = EFFECT_INFO[name][0]
		e.instant = EFFECT_INFO[name][1]
		ResourceSaver.save(e, path)


# --- Reading the old text format ----------------------------------------------------------------------------------

## { property name: raw value text }, plus the script_class and the ext_resources.
func _parse(text: String) -> Dictionary:
	var out := {"props": {}, "class": "", "ext": {}}
	var head := RegEx.create_from_string('script_class="(\\w+)"').search(text)
	if head != null:
		out["class"] = head.get_string(1)
	for m in RegEx.create_from_string('\\[ext_resource type="(\\w+)"[^\\]]*?path="([^"]+)" id="([^"]+)"\\]').search_all(text):
		out["ext"][m.get_string(3)] = m.get_string(2)
	var body := text.substr(text.find("[resource]") + 10)
	var current := ""
	for line in body.split("\n"):
		var m := RegEx.create_from_string("^([A-Za-z_][A-Za-z0-9_]*) = (.*)$").search(line)
		if m != null:
			current = m.get_string(1)
			out["props"][current] = m.get_string(2)
		elif current != "":
			out["props"][current] += "\n" + line
	return out


func _int_float_dict(raw: String) -> Dictionary:
	var out := {}
	for m in RegEx.create_from_string("(-?\\d+):\\s*(-?[0-9.]+)").search_all(raw):
		out[int(m.get_string(1))] = float(m.get_string(2))
	return out


func _int_list(raw: String) -> Array[int]:
	var out: Array[int] = []
	var inner := raw.substr(raw.find("([") + 2) if raw.contains("([") else raw
	for m in RegEx.create_from_string("-?\\d+").search_all(inner):
		out.append(int(m.get_string()))
	return out


func _name_of(list: Array, index: int) -> String:
	return list[index] if index >= 0 and index < list.size() else ""


# --- Converting -------------------------------------------------------------------------------------------------

func _convert_file(path: String) -> void:
	var text := FileAccess.get_file_as_string(path)
	var parsed := _parse(text)
	var props: Dictionary = parsed["props"]
	if not props.has("item_type") and not props.has("attributes") and not props.has("give_effect"):
		if props.has("components") or not props.has("tags") or not props["tags"].begins_with("Array[int]"):
			skipped += 1                       # already in the new format
			return
	var script_class: String = parsed["class"] if parsed["class"] != "" else "ItemDef"
	var script_path: Variant = ComponentData._paths().get(script_class)
	if script_path == null:
		_warn(path, "script class '%s' isn't known; skipped" % script_class)
		return
	var def: ItemDef = load(script_path).new()
	var handled := ["script", "item_type", "attributes", "give_effect", "tags", "icon"]

	def.id = StringName(str_to_var(props.get("id", '&""')))
	def.display_name = str_to_var(props.get("display_name", '""'))
	def.max_stack = int(str_to_var(props.get("max_stack", "64")))
	handled.append_array(["id", "display_name", "max_stack"])
	if props.has("icon"):
		var m := RegEx.create_from_string('ExtResource\\("([^"]+)"\\)').search(props["icon"])
		if m != null and parsed["ext"].has(m.get_string(1)):
			def.icon = load(parsed["ext"][m.get_string(1)])
	for key in props:                           # anything else (block_id on a BlockItemDef...) that the new class still has
		if key in handled:
			continue
		if key in def:
			def.set(key, str_to_var(props[key]))
		else:
			_warn(path, "property '%s' has no home in the new format; dropped" % key)

	var type_name := _name_of(TYPES, int(props.get("item_type", "0")))
	var attrs := {}
	for k in _int_float_dict(props.get("attributes", "")):
		attrs[_name_of(ATTRS, k)] = _int_float_dict(props["attributes"])[k]
	var tag_names: Array[String] = []
	var tag_keys: Array[String] = []
	for t in _int_list(props.get("tags", "")):
		var n := _name_of(TAGS, t)
		if n == "":
			_warn(path, "tag number %d isn't in the old list; dropped" % t)
			continue
		tag_keys.append(n)
		tag_names.append("#" + n.to_lower())
	def.tags = tag_names

	var comps: Array[ItemComponent] = []
	var legacy := {}
	var mods := AttributeModifiersComponent.new()
	var armor_slot := "armor"
	for k in ARMOR_SLOT_TAGS:
		if k in tag_keys:
			armor_slot = ARMOR_SLOT_TAGS[k]

	if attrs.has("DURABILITY"):
		var d := MaxDamageComponent.new()
		d.max_damage = int(attrs["DURABILITY"])
		comps.append(d)
	if attrs.has("ATTACK_DAMAGE"):
		mods.modifiers.append(_modifier(&"attack_damage", &"base_attack_damage", attrs["ATTACK_DAMAGE"] - 1.0, "mainhand"))
	if attrs.has("ARMOR"):
		mods.modifiers.append(_modifier(&"armor", &"armor", attrs["ARMOR"], armor_slot))
	if attrs.has("TOUGHNESS"):
		mods.modifiers.append(_modifier(&"armor_toughness", &"armor_toughness", attrs["TOUGHNESS"], armor_slot))
	if not mods.modifiers.is_empty():
		comps.append(mods)
	if attrs.has("SATURATION_BOOST"):
		legacy["saturation_boost"] = attrs["SATURATION_BOOST"]

	var effects := _int_float_dict(props.get("give_effect", ""))
	var effect_instances: Array[EffectInstance] = []
	for k in effects:
		var en := _name_of(EFFECTS, k)
		if en == "" or en == "NONE":
			continue
		var inst := EffectInstance.new()
		inst.effect = load(_effect_path(en))
		inst.duration_ticks = roundi(effects[k] * 20.0)
		effect_instances.append(inst)

	match type_name:
		"FOOD":
			var f := FoodComponent.new()
			f.nutrition = int(attrs.get("HUNGER", 0.0))
			f.saturation = attrs.get("SATURATION", 0.0)
			comps.append(f)
		"WEAPON":
			comps.append(WeaponComponent.new())
		"ARMOR":
			var eq := EquippableComponent.new()
			eq.slot = armor_slot if armor_slot != "armor" else "head"
			comps.append(eq)
		"TOOL":
			var tool := ToolComponent.new()
			for k in TOOL_RULE_TAGS:
				if k in tag_keys:
					var rule := ToolRule.new()
					rule.blocks = [StringName(TOOL_RULE_TAGS[k])]
					rule.correct_for_drops = "yes"
					tool.rules.append(rule)
			comps.append(tool)
		"COMPOSTABLE":
			comps.append(CompostableComponent.new())
		"NONE":
			pass
		_:
			legacy["item_type"] = type_name      # nothing in the game reads these types yet; kept so it can be rebuilt as components

	if type_name == "FOOD" or not effect_instances.is_empty():
		var cons := ConsumableComponent.new()
		cons.animation = "eat" if type_name == "FOOD" else "drink"
		if not effect_instances.is_empty():
			var ap := ApplyEffectsConsume.new()
			ap.effects = effect_instances
			cons.on_consume_effects.append(ap)
		comps.append(cons)
	if not legacy.is_empty():
		var cd := CustomDataComponent.new()
		cd.data = legacy
		comps.append(cd)
	def.components = comps

	if backup:
		var bdir := BACKUP_DIR + "/" + path.get_base_dir().get_file()
		DirAccess.make_dir_recursive_absolute(bdir)
		DirAccess.copy_absolute(path, bdir + "/" + path.get_file())
	if ResourceSaver.save(def, path) == OK:
		converted += 1
	else:
		_warn(path, "could not be saved")


func _modifier(type: StringName, id: StringName, amount: float, slot: String) -> AttributeModifier:
	var m := AttributeModifier.new()
	m.type = type
	m.modifier_id = id
	m.amount = amount
	m.slot = slot
	return m
