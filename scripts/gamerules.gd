class_name GameRule
extends RefCounted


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
