class_name GameRule
extends RefCounted
## The Java game rules. There is one instance per world: it lives on the world as `world.rules`, is saved
## with the world, and is changed with /gamerule or the Gameplay page of the settings menu.
##
## To make a rule do something, read it where the thing happens: `if not world.rules.block_drops: return`.
## To add a rule, add a `var` below (snake_case, same name as Java), put its name in CATEGORIES so the
## menu shows it, and add it to IMPLEMENTED once something in the game actually reads it.

## Emitted whenever a rule really changes (not when it is set to the value it already has).
signal changed(rule: StringName, value)

## Rules that something in the game reads today. The settings menu greys out the others, because
## the feature they control (command blocks, portals, vines, TNT...) doesn't exist yet.
const IMPLEMENTED: Array[StringName] = [
	&"send_command_feedback", &"log_admin_commands", &"show_death_messages",
	&"block_drops", &"mob_drops", &"mob_explosion_drop_decay",
	&"mob_griefing", &"max_entity_cramming", &"spawn_mobs",
	&"spawn_monsters", &"advance_time", &"random_tick_speed",
	&"fall_damage", &"drowning_damage", &"fire_damage",
	&"keep_inventory", &"immediate_respawn", &"natural_health_regeneration",
	&"respawn_radius", &"players_sleeping_percentage", &"reduced_debug_info"
]

## How the settings menu groups the rules.
const CATEGORIES := [
	["Chat", [&"command_block_output", &"log_admin_commands", &"send_command_feedback", &"show_advancement_messages", &"show_death_messages"]],
	["Drops", [&"block_drops", &"block_explosion_drop_decay", &"entity_drops", &"mob_drops", &"mob_explosion_drop_decay", &"projectiles_can_break_blocks", &"tnt_explosion_drop_decay"]],
	["Miscellaneous", [&"command_blocks_work", &"global_sound_events", &"max_block_modifications", &"max_command_forks", &"max_command_sequence_length", &"max_minecart_speed", &"reduced_debug_info", &"tnt_explodes"]],
	["Mobs", [&"forgive_dead_players", &"max_entity_cramming", &"mob_griefing", &"raids", &"universal_anger"]],
	["Player", [&"allow_entering_nether_using_portals", &"drowning_damage", &"elytra_movement_check", &"ender_pearls_vanish_on_death", &"fall_damage", &"fire_damage", &"fire_spread_radius_around_player", &"freeze_damage", &"immediate_respawn", &"keep_inventory", &"limited_crafting", &"locator_bar", &"natural_health_regeneration", &"player_movement_check", &"players_nether_portal_creative_delay", &"players_nether_portal_default_delay", &"players_sleeping_percentage", &"pvp", &"respawn_radius", &"spectators_generate_chunks"]],
	["Spawning", [&"spawn_mobs", &"spawn_monsters", &"spawn_patrols", &"spawn_phantoms", &"spawn_wandering_traders", &"spawn_wardens", &"spawner_blocks_work"]],
	["World Updates", [&"advance_time", &"advance_weather", &"lava_source_conversion", &"max_snow_accumulation_height", &"random_tick_speed", &"spread_vines", &"water_source_conversion"]],
]

## Allowed range for the int rules. Anything not listed here is 0 or more.
const RANGES := {
	&"max_block_modifications": Vector2i(1, 1 << 30),
	&"max_minecart_speed": Vector2i(1, 1000),
	&"max_snow_accumulation_height": Vector2i(0, 8),
	&"fire_spread_radius_around_player": Vector2i(-1, 1 << 30),
}
const DEFAULT_RANGE := Vector2i(0, 1 << 30)

static var _names: Array[StringName] = []


## - CHAT -
var command_block_output: bool = true
var log_admin_commands: bool = true
var send_command_feedback: bool = true
var show_advancement_messages: bool = true
var show_death_messages: bool = true


## - DROPS -
var block_drops: bool = true
var block_explosion_drop_decay: bool = true
var entity_drops: bool = true
var mob_drops: bool = true
var mob_explosion_drop_decay: bool = true
var projectiles_can_break_blocks: bool = true
var tnt_explosion_drop_decay: bool = false


## - MISCELLANEOUS -
var command_blocks_work: bool = true
var global_sound_events: bool = true
var max_block_modifications: int = 32768
var max_command_forks: int = 65536
var max_command_sequence_length: int = 65536
var max_minecart_speed: int = 8 # 1-1000
var reduced_debug_info: bool = false
var tnt_explodes: bool = true


## - MOBS -
var forgive_dead_players: bool = true
var max_entity_cramming: int = 24
var mob_griefing: bool = true
var raids: bool = true
var universal_anger: bool = false


## - PLAYER -
var allow_entering_nether_using_portals: bool = true
var drowning_damage: bool = true
var elytra_movement_check: bool = true
var ender_pearls_vanish_on_death: bool = true
var fall_damage: bool = true
var fire_damage: bool = true
var fire_spread_radius_around_player: int = 128
var freeze_damage: bool = true
var immediate_respawn: bool = false
var keep_inventory: bool = false
var limited_crafting: bool = false
var locator_bar: bool = true
var natural_health_regeneration: bool = true
var player_movement_check: bool = true
var players_nether_portal_creative_delay: int = 0
var players_nether_portal_default_delay: int = 80
var players_sleeping_percentage: int = 100
var pvp: bool = true
var respawn_radius: int = 10
var spectators_generate_chunks: bool = true


## - SPAWNING -
var spawn_mobs: bool = true
var spawn_monsters: bool = true
var spawn_patrols: bool = true
var spawn_phantoms: bool = true
var spawn_wandering_traders: bool = true
var spawn_wardens: bool = true
var spawner_blocks_work: bool = true


## - WORLD UPDATES -
var advance_time: bool = true
var advance_weather: bool = true
var lava_source_conversion: bool = false
var max_snow_accumulation_height: int = 1
var random_tick_speed: int = 3
var spread_vines: bool = true
var water_source_conversion: bool = true


# --- Looking rules up and changing them ----------------------------------------------------------

## Every rule, in the order they are declared above.
func rule_names() -> Array[StringName]:
	if _names.is_empty():
		for p: Dictionary in get_script().get_script_property_list():
			if p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and not String(p.name).begins_with("_"):
				_names.append(StringName(p.name))
	return _names


func is_implemented(rule: StringName) -> bool:
	return rule in IMPLEMENTED


## Finds a rule from whatever was typed: "random_tick_speed", "randomTickSpeed" and "RANDOMTICKSPEED"
## all work. Returns &"" if there is no such rule.
func find_rule(typed: String) -> StringName:
	var key := typed.replace("_", "").to_lower()
	for rule in rule_names():
		if String(rule).replace("_", "") == key:
			return rule
	return &""


func range_of(rule: StringName) -> Vector2i:
	return RANGES.get(rule, DEFAULT_RANGE)


## Turns text into a value of the right type for `rule`. Returns null if it isn't one
## ("maybe" for a bool rule, "12x" or 5000 for a rule that only goes to 1000).
func parse_value(rule: StringName, text: String) -> Variant:
	match typeof(get(rule)):
		TYPE_BOOL:
			if text == "true": return true
			if text == "false": return false
		TYPE_INT:
			if text.is_valid_int():
				var n := text.to_int()
				var r := range_of(rule)
				if n >= r.x and n <= r.y:
					return n
	return null


## The only way rules should change. Returns false if there is no such rule or the value is the wrong type.
func set_rule(rule: StringName, value: Variant) -> bool:
	if not rule in rule_names():
		return false
	var old: Variant = get(rule)
	if typeof(value) != typeof(old):
		return false
	if value == old:
		return true
	set(rule, value)
	changed.emit(rule, value)
	return true


# --- Saving ----------------------------------------------------------------------------------------

func to_dict() -> Dictionary:
	var d := {}
	for rule in rule_names():
		d[String(rule)] = get(rule)
	return d


## Unknown names (a rule you removed) and wrong types (a rule you changed from bool to int) are skipped.
func from_dict(d: Dictionary) -> void:
	for key in d:
		var rule := find_rule(String(key))
		if rule != &"":
			set_rule(rule, d[key])
