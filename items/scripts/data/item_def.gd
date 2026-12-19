# scripts/data/item_def.gd
class_name ItemDef
extends Resource
## One kind of item. Identity and a few basics live here; everything else (tools, food, armor values, durability,
## banner patterns...) is a COMPONENT in the `components` list, the way Java's data components work:
##
##   Iron sword:  components = [ AttributeModifiersComponent, WeaponComponent, MaxDamageComponent ]
##   Golden apple: components = [ FoodComponent, ConsumableComponent ]
##
## An item with no tool component simply isn't a tool; there is no "type" to keep in sync with its data.
## A single stack can carry its own copy of any component (a damaged sword, a banner's patterns): see ItemStacks.
##
## Tags are names ("#planks"), not numbers, so a saved item still means the same thing if the list changes.
## ItemDef.Tag.PLANKS is just &"#planks", handy for autocomplete. Recipes can use either.

## "dirt", "coal_ore", "pickaxe"; never changes
@export var id: StringName
## The in-game name. Blank = made from the id ("iron_sword" shows as "Iron Sword"), see name_text().
@export var display_name: String
@export var icon: Texture2D = preload("uid://ds35ahaikm67p")
@export var overlay: Texture2D
@export_enum("1:1", "16:16", "64:64") var max_stack: int = 64
@export_enum("common", "uncommon", "rare", "epic") var rarity: String = "common"
## Item tags. Any name starting with # is accepted; the list below is only suggestions.
@export_enum(
"#acacia_logs", "#anvil", "#armadillo_food", "#arrows", "#axes", "#axolotl_food", "#bamboo_blocks", "#banners",
"#bars", "#beacon_payment_items", "#beds", "#bee_food", "#birch_logs", "#boats", "#book_cloning_target", "#bookshelf_books",
"#breaks_decorated_pots", "#brewing_potion_inputs", "#bundles", "#buttons", "#camel_food", "#camel_husk_food", "#candles", "#cat_collar_dyes",
"#cat_food", "#cauldron_can_remove_dye", "#chains", "#cherry_logs", "#chest_armor", "#chest_boats", "#chicken_food", "#clonable_maps",
"#cluster_max_harvestables", "#coal_ores", "#coals", "#compasses", "#completes_find_tree_tutorial", "#concrete", "#concrete_powders", "#concrete_slabs",
"#concrete_stairs", "#copper", "#copper_chests", "#copper_golem_statues", "#copper_ores", "#copper_tool_materials", "#cow_food", "#creeper_drop_music_discs",
"#creeper_igniters", "#crimson_stems", "#cushions", "#dampens_vibrations", "#dark_oak_logs", "#decorated_pot_ingredients", "#decorated_pot_sherds", "#diamond_ores",
"#diamond_tool_materials", "#dirt", "#doors", "#douses_campfires", "#drowned_preferred_weapons", "#duplicates_allays", "#dyes", "#eggs",
"#emerald_ores", "#extendable_maps", "#fence_gates", "#fences", "#fishes", "#flowers", "#foot_armor", "#fox_food",
"#freeze_immune_wearables", "#frog_food", "#frostbite_preffered_weapons", "#furnace_fuel_bottom_takeable", "#furnace_minecart_fuel", "#gaze_disguise_equipment", "#glazed_terracotta", "#goat_food",
"#gold_ores", "#gold_tool_materials", "#grass_blocks", "#hanging_signs", "#happy_ghast_food", "#happy_ghast_tempt_items", "#harnesses", "#head_armor",
"#hoes", "#hoglin_food", "#horse_food", "#horse_tempt_items", "#ignored_by_piglin_babies", "#iron_ores", "#iron_tool_materials", "#jukebox_containers",
"#jungle_logs", "#knocks_back_players_even_with_zero_damage", "#lanterns", "#lapis_ores", "#leaves", "#lectern_books", "#leg_armor", "#lightning_rods",
"#llama_food", "#llama_tempt_items", "#logs", "#logs_that_burn", "#loom_dyes", "#loom_patterns", "#mangrove_logs", "#map_invisibility_equipment",
"#meat", "#metal_nuggets", "#moss_blocks", "#mud", "#mushrooms", "#nautilus_bucket_food", "#nautilus_food", "#nautilus_taming_items",
"#netherite_tool_materials", "#non_flammable_wood", "#noteblock_top_instruments", "#oak_logs", "#ocelot_food", "#ores", "#pale_oak_logs", "#panda_eats_from_ground",
"#panda_food", "#parrot_food", "#parrot_poisonous_food", "#pickaxes", "#pig_food", "#piglin_food", "#piglin_loved", "#piglin_preferred_weapons",
"#piglin_repellents", "#piglin_safe_armor", "#pillager_preferred_weapons", "#planks", "#poplar_logs", "#rabbit_food", "#rails", "#redstone_ores",
"#repairs_chain_armor", "#repairs_copper_armor", "#repairs_diamond_armor", "#repairs_gold_armor", "#repairs_iron_armor", "#repairs_leather_armor", "#repairs_netherite_armor", "#repairs_turtle_armor",
"#repairs_wolf_armor", "#sand", "#saplings", "#shearable_from_copper_golem", "#sheep_food", "#sheep_wool_dyes", "#shovels", "#shulker_boxes",
"#signs", "#skeleton_preferred_weapons", "#skulls", "#slabs", "#small_flowers", "#smelts_to_glass", "#sniffer_food", "#soul_fire_base_blocks",
"#spears", "#spruce_logs", "#stairs", "#stone_bricks", "#stone_buttons", "#stone_crafting_materials", "#stone_tool_materials", "#strider_food",
"#strider_tempt_items", "#sulfur_cube_food", "#sulfur_cube_swallowable", "#swords", "#terracotta", "#trapdoors", "#trim_materials", "#trimmable_armor",
"#turtle_food", "#villager_picks_up", "#villager_plantable_seeds", "#walls", "#warped_stems", "#wart_blocks", "#wither_skeleton_disliked_weapons", "#wolf_collar_dyes",
"#wolf_food", "#wooden_buttons", "#wooden_doors", "#wooden_fences", "#wooden_pressure_plates", "#wooden_shelves", "#wooden_slabs", "#wooden_stairs",
"#wooden_tool_materials", "#wooden_trapdoors", "#wool", "#wool_carpets", "#wool_slabs", "#wool_stairs", "#zombie_horse_food"
) var tags: Array[String]
@export var spawns_mob: StringName = ""   # e.g. "cow", "zombie"; empty = not a spawn egg
## The default components of this item. Each entry is a different kind; use "Add Element" and pick one.
@export var components: Array[ItemComponent]


## The name to show a player.
func name_text() -> String:
	return display_name if display_name != "" else String(id).capitalize()


func has_tag(tag: StringName) -> bool:   # tags are stored as Strings; String and StringName compare equal
	return tag in tags


# --- Components -----------------------------------------------------------------------------------------------

## The first component of this type (ToolComponent, FoodComponent...), or null. `type` is the class itself:
##     var tool := def.get_component(ToolComponent) as ToolComponent
func get_component(type: Script) -> ItemComponent:
	for c in components:
		if c != null and is_instance_of(c, type):
			return c
	return null


func has_component(type: Script) -> bool:
	return get_component(type) != null


# Shortcuts for the things the rest of the game asks most often.

func is_food() -> bool:
	return has_component(FoodComponent)


func food() -> FoodComponent:
	return get_component(FoodComponent) as FoodComponent


func tool() -> ToolComponent:
	return get_component(ToolComponent) as ToolComponent


func max_durability() -> int:
	var c := get_component(MaxDamageComponent) as MaxDamageComponent
	return c.max_damage if c != null else 0


## Attack damage when held in the main hand: the player's base damage of 1 plus the item's modifiers.
func attack_damage() -> float:
	var c := get_component(AttributeModifiersComponent) as AttributeModifiersComponent
	return c.total(&"attack_damage", "mainhand", 1.0) if c != null else 1.0


## Armor points when worn in the slot this item is made for (its EquippableComponent's slot).
func armor_points() -> float:
	var c := get_component(AttributeModifiersComponent) as AttributeModifiersComponent
	if c == null:
		return 0.0
	var eq := get_component(EquippableComponent) as EquippableComponent
	return c.total(&"armor", eq.slot if eq != null else "head", 0.0)


## Right-click with this item selected. Return true if it did something.
func use_on_block(world: Node, hit: VoxelRaycast.Hit, player: Player) -> bool:
	var f := food()
	if f != null:
		player.feast(f.nutrition, true)
		var c := get_component(ConsumableComponent) as ConsumableComponent
		if c != null:
			c.finish(player)
		return true
	if hit != null and hit.block != null:
		if not spawns_mob.is_empty():
			# hit.position = block cell, hit.normal = face normal (adapt to your raycast result)
			var spawn_pos: Vector3 = Vector3(hit.place_cell) + Vector3(hit.normal) + Vector3(0.5, 0.0, 0.5)
			world.spawn_mob(spawns_mob, spawn_pos)

			if not player.current_gamemode == player.Gamemode.CREATIVE:
				world._consume_held_item(player)
			return true
		if has_tag(Tag.SHOVELS):
			match hit.block.id:
				&"dirt", &"grass_block", &"mycelium", &"coarse_dirt", &"podzol", &"dirt_path":
					Sfx.play_at("item/shovel/flatten", world.cell_center(hit.place_cell), world)
					return world.set_block(hit.cell, &"dirt_path")
				&"rooted_dirt":
					Sfx.play_at("item/shovel/flatten", world.cell_center(hit.place_cell), world)
					return world.set_block(hit.cell, &"dirt_path")
		if has_tag(Tag.AXES):
			match hit.block.tags:
				&"dirt", &"grass_block", &"mycelium", &"coarse_dirt", &"podzol", &"dirt_path":
					Sfx.play_at("item/axe/strip", world.cell_center(hit.place_cell), world)
					return world.set_block(hit.cell, &"farmland")
				&"rooted_dirt":
					Sfx.play_at("block/rooted_dirt/break", world.cell_center(hit.place_cell), world)
					world.spawn_drop(&"hanging_roots", 1, world.cell_center(hit.place_cell), Vector3(randf_range(-1, 1), 3, randf_range(-1, 1)))
					return world.set_block(hit.cell, &"dirt")
		if has_tag(Tag.HOES):
			match hit.block.id:
				&"dirt", &"grass_block", &"mycelium", &"coarse_dirt", &"podzol", &"dirt_path":
					Sfx.play_at("item/shovel/flatten", world.cell_center(hit.place_cell), world)
					return world.set_block(hit.cell, &"dirt_path")
				&"rooted_dirt":
					Sfx.play_at("item/shovel/flatten", world.cell_center(hit.place_cell), world)
					return world.set_block(hit.cell, &"dirt_path")
	return false


## ItemDef.Tag.PLANKS is &"#planks". One constant per tag, so a typo is a compile error instead of a recipe that
## silently never matches.
class Tag extends RefCounted:
	const ACACIA_LOGS := &"#acacia_logs"
	const ANVIL := &"#anvil"
	const ARMADILLO_FOOD := &"#armadillo_food"
	const ARROWS := &"#arrows"
	const AXES := &"#axes"
	const AXOLOTL_FOOD := &"#axolotl_food"
	const BAMBOO_BLOCKS := &"#bamboo_blocks"
	const BANNERS := &"#banners"
	const BARS := &"#bars"
	const BEACON_PAYMENT_ITEMS := &"#beacon_payment_items"
	const BEDS := &"#beds"
	const BEE_FOOD := &"#bee_food"
	const BIRCH_LOGS := &"#birch_logs"
	const BOATS := &"#boats"
	const BOOK_CLONING_TARGET := &"#book_cloning_target"
	const BOOKSHELF_BOOKS := &"#bookshelf_books"
	const BREAKS_DECORATED_POTS := &"#breaks_decorated_pots"
	const BREWING_POTION_INPUTS := &"#brewing_potion_inputs"
	const BUNDLES := &"#bundles"
	const BUTTONS := &"#buttons"
	const CAMEL_FOOD := &"#camel_food"
	const CAMEL_HUSK_FOOD := &"#camel_husk_food"
	const CANDLES := &"#candles"
	const CAT_COLLAR_DYES := &"#cat_collar_dyes"
	const CAT_FOOD := &"#cat_food"
	const CAULDRON_CAN_REMOVE_DYE := &"#cauldron_can_remove_dye"
	const CHAINS := &"#chains"
	const CHERRY_LOGS := &"#cherry_logs"
	const CHEST_ARMOR := &"#chest_armor"
	const CHEST_BOATS := &"#chest_boats"
	const CHICKEN_FOOD := &"#chicken_food"
	const CLONABLE_MAPS := &"#clonable_maps"
	const CLUSTER_MAX_HARVESTABLES := &"#cluster_max_harvestables"
	const COAL_ORES := &"#coal_ores"
	const COALS := &"#coals"
	const COMPASSES := &"#compasses"
	const COMPLETES_FIND_TREE_TUTORIAL := &"#completes_find_tree_tutorial"
	const CONCRETE := &"#concrete"
	const CONCRETE_POWDERS := &"#concrete_powders"
	const CONCRETE_SLABS := &"#concrete_slabs"
	const CONCRETE_STAIRS := &"#concrete_stairs"
	const COPPER := &"#copper"
	const COPPER_CHESTS := &"#copper_chests"
	const COPPER_GOLEM_STATUES := &"#copper_golem_statues"
	const COPPER_ORES := &"#copper_ores"
	const COPPER_TOOL_MATERIALS := &"#copper_tool_materials"
	const COW_FOOD := &"#cow_food"
	const CREEPER_DROP_MUSIC_DISCS := &"#creeper_drop_music_discs"
	const CREEPER_IGNITERS := &"#creeper_igniters"
	const CRIMSON_STEMS := &"#crimson_stems"
	const CUSHIONS := &"#cushions"
	const DAMPENS_VIBRATIONS := &"#dampens_vibrations"
	const DARK_OAK_LOGS := &"#dark_oak_logs"
	const DECORATED_POT_INGREDIENTS := &"#decorated_pot_ingredients"
	const DECORATED_POT_SHERDS := &"#decorated_pot_sherds"
	const DIAMOND_ORES := &"#diamond_ores"
	const DIAMOND_TOOL_MATERIALS := &"#diamond_tool_materials"
	const DIRT := &"#dirt"
	const DOORS := &"#doors"
	const DOUSES_CAMPFIRES := &"#douses_campfires"
	const DROWNED_PREFERRED_WEAPONS := &"#drowned_preferred_weapons"
	const DUPLICATES_ALLAYS := &"#duplicates_allays"
	const DYES := &"#dyes"
	const EGGS := &"#eggs"
	const EMERALD_ORES := &"#emerald_ores"
	const EXTENDABLE_MAPS := &"#extendable_maps"
	const FENCE_GATES := &"#fence_gates"
	const FENCES := &"#fences"
	const FISHES := &"#fishes"
	const FLOWERS := &"#flowers"
	const FOOT_ARMOR := &"#foot_armor"
	const FOX_FOOD := &"#fox_food"
	const FREEZE_IMMUNE_WEARABLES := &"#freeze_immune_wearables"
	const FROG_FOOD := &"#frog_food"
	const FROSTBITE_PREFFERED_WEAPONS := &"#frostbite_preffered_weapons"
	const FURNACE_FUEL_BOTTOM_TAKEABLE := &"#furnace_fuel_bottom_takeable"
	const FURNACE_MINECART_FUEL := &"#furnace_minecart_fuel"
	const GAZE_DISGUISE_EQUIPMENT := &"#gaze_disguise_equipment"
	const GLAZED_TERRACOTTA := &"#glazed_terracotta"
	const GOAT_FOOD := &"#goat_food"
	const GOLD_ORES := &"#gold_ores"
	const GOLD_TOOL_MATERIALS := &"#gold_tool_materials"
	const GRASS_BLOCKS := &"#grass_blocks"
	const HANGING_SIGNS := &"#hanging_signs"
	const HAPPY_GHAST_FOOD := &"#happy_ghast_food"
	const HAPPY_GHAST_TEMPT_ITEMS := &"#happy_ghast_tempt_items"
	const HARNESSES := &"#harnesses"
	const HEAD_ARMOR := &"#head_armor"
	const HOES := &"#hoes"
	const HOGLIN_FOOD := &"#hoglin_food"
	const HORSE_FOOD := &"#horse_food"
	const HORSE_TEMPT_ITEMS := &"#horse_tempt_items"
	const IGNORED_BY_PIGLIN_BABIES := &"#ignored_by_piglin_babies"
	const IRON_ORES := &"#iron_ores"
	const IRON_TOOL_MATERIALS := &"#iron_tool_materials"
	const JUKEBOX_CONTAINERS := &"#jukebox_containers"
	const JUNGLE_LOGS := &"#jungle_logs"
	const KNOCKS_BACK_PLAYERS_EVEN_WITH_ZERO_DAMAGE := &"#knocks_back_players_even_with_zero_damage"
	const LANTERNS := &"#lanterns"
	const LAPIS_ORES := &"#lapis_ores"
	const LEAVES := &"#leaves"
	const LECTERN_BOOKS := &"#lectern_books"
	const LEG_ARMOR := &"#leg_armor"
	const LIGHTNING_RODS := &"#lightning_rods"
	const LLAMA_FOOD := &"#llama_food"
	const LLAMA_TEMPT_ITEMS := &"#llama_tempt_items"
	const LOGS := &"#logs"
	const LOGS_THAT_BURN := &"#logs_that_burn"
	const LOOM_DYES := &"#loom_dyes"
	const LOOM_PATTERNS := &"#loom_patterns"
	const MANGROVE_LOGS := &"#mangrove_logs"
	const MAP_INVISIBILITY_EQUIPMENT := &"#map_invisibility_equipment"
	const MEAT := &"#meat"
	const METAL_NUGGETS := &"#metal_nuggets"
	const MOSS_BLOCKS := &"#moss_blocks"
	const MUD := &"#mud"
	const MUSHROOMS := &"#mushrooms"
	const NAUTILUS_BUCKET_FOOD := &"#nautilus_bucket_food"
	const NAUTILUS_FOOD := &"#nautilus_food"
	const NAUTILUS_TAMING_ITEMS := &"#nautilus_taming_items"
	const NETHERITE_TOOL_MATERIALS := &"#netherite_tool_materials"
	const NON_FLAMMABLE_WOOD := &"#non_flammable_wood"
	const NOTEBLOCK_TOP_INSTRUMENTS := &"#noteblock_top_instruments"
	const OAK_LOGS := &"#oak_logs"
	const OCELOT_FOOD := &"#ocelot_food"
	const ORES := &"#ores"
	const PALE_OAK_LOGS := &"#pale_oak_logs"
	const PANDA_EATS_FROM_GROUND := &"#panda_eats_from_ground"
	const PANDA_FOOD := &"#panda_food"
	const PARROT_FOOD := &"#parrot_food"
	const PARROT_POISONOUS_FOOD := &"#parrot_poisonous_food"
	const PICKAXES := &"#pickaxes"
	const PIG_FOOD := &"#pig_food"
	const PIGLIN_FOOD := &"#piglin_food"
	const PIGLIN_LOVED := &"#piglin_loved"
	const PIGLIN_PREFERRED_WEAPONS := &"#piglin_preferred_weapons"
	const PIGLIN_REPELLENTS := &"#piglin_repellents"
	const PIGLIN_SAFE_ARMOR := &"#piglin_safe_armor"
	const PILLAGER_PREFERRED_WEAPONS := &"#pillager_preferred_weapons"
	const PLANKS := &"#planks"
	const POPLAR_LOGS := &"#poplar_logs"
	const RABBIT_FOOD := &"#rabbit_food"
	const RAILS := &"#rails"
	const REDSTONE_ORES := &"#redstone_ores"
	const REPAIRS_CHAIN_ARMOR := &"#repairs_chain_armor"
	const REPAIRS_COPPER_ARMOR := &"#repairs_copper_armor"
	const REPAIRS_DIAMOND_ARMOR := &"#repairs_diamond_armor"
	const REPAIRS_GOLD_ARMOR := &"#repairs_gold_armor"
	const REPAIRS_IRON_ARMOR := &"#repairs_iron_armor"
	const REPAIRS_LEATHER_ARMOR := &"#repairs_leather_armor"
	const REPAIRS_NETHERITE_ARMOR := &"#repairs_netherite_armor"
	const REPAIRS_TURTLE_ARMOR := &"#repairs_turtle_armor"
	const REPAIRS_WOLF_ARMOR := &"#repairs_wolf_armor"
	const SAND := &"#sand"
	const SAPLINGS := &"#saplings"
	const SHEARABLE_FROM_COPPER_GOLEM := &"#shearable_from_copper_golem"
	const SHEEP_FOOD := &"#sheep_food"
	const SHEEP_WOOL_DYES := &"#sheep_wool_dyes"
	const SHOVELS := &"#shovels"
	const SHULKER_BOXES := &"#shulker_boxes"
	const SIGNS := &"#signs"
	const SKELETON_PREFERRED_WEAPONS := &"#skeleton_preferred_weapons"
	const SKULLS := &"#skulls"
	const SLABS := &"#slabs"
	const SMALL_FLOWERS := &"#small_flowers"
	const SMELTS_TO_GLASS := &"#smelts_to_glass"
	const SNIFFER_FOOD := &"#sniffer_food"
	const SOUL_FIRE_BASE_BLOCKS := &"#soul_fire_base_blocks"
	const SPEARS := &"#spears"
	const SPRUCE_LOGS := &"#spruce_logs"
	const STAIRS := &"#stairs"
	const STONE_BRICKS := &"#stone_bricks"
	const STONE_BUTTONS := &"#stone_buttons"
	const STONE_CRAFTING_MATERIALS := &"#stone_crafting_materials"
	const STONE_TOOL_MATERIALS := &"#stone_tool_materials"
	const STRIDER_FOOD := &"#strider_food"
	const STRIDER_TEMPT_ITEMS := &"#strider_tempt_items"
	const SULFUR_CUBE_FOOD := &"#sulfur_cube_food"
	const SULFUR_CUBE_SWALLOWABLE := &"#sulfur_cube_swallowable"
	const SWORDS := &"#swords"
	const TERRACOTTA := &"#terracotta"
	const TRAPDOORS := &"#trapdoors"
	const TRIM_MATERIALS := &"#trim_materials"
	const TRIMMABLE_ARMOR := &"#trimmable_armor"
	const TURTLE_FOOD := &"#turtle_food"
	const VILLAGER_PICKS_UP := &"#villager_picks_up"
	const VILLAGER_PLANTABLE_SEEDS := &"#villager_plantable_seeds"
	const WALLS := &"#walls"
	const WARPED_STEMS := &"#warped_stems"
	const WART_BLOCKS := &"#wart_blocks"
	const WITHER_SKELETON_DISLIKED_WEAPONS := &"#wither_skeleton_disliked_weapons"
	const WOLF_COLLAR_DYES := &"#wolf_collar_dyes"
	const WOLF_FOOD := &"#wolf_food"
	const WOODEN_BUTTONS := &"#wooden_buttons"
	const WOODEN_DOORS := &"#wooden_doors"
	const WOODEN_FENCES := &"#wooden_fences"
	const WOODEN_PRESSURE_PLATES := &"#wooden_pressure_plates"
	const WOODEN_SHELVES := &"#wooden_shelves"
	const WOODEN_SLABS := &"#wooden_slabs"
	const WOODEN_STAIRS := &"#wooden_stairs"
	const WOODEN_TOOL_MATERIALS := &"#wooden_tool_materials"
	const WOODEN_TRAPDOORS := &"#wooden_trapdoors"
	const WOOL := &"#wool"
	const WOOL_CARPETS := &"#wool_carpets"
	const WOOL_SLABS := &"#wool_slabs"
	const WOOL_STAIRS := &"#wool_stairs"
	const ZOMBIE_HORSE_FOOD := &"#zombie_horse_food"
