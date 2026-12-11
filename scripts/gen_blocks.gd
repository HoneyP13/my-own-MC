class_name GenBlocks
extends RefCounted
## EVERY block the terrain generator can place, in one place.
##
## The generator never writes block names itself. It writes entries of the enum B below, and bind() turns each
## entry into a finished Cell (block runtime id + orientation + fluid bits) using the `ids` dictionary your world
## already has (VoxelWorld.gen_ids: mesh name AND block id -> runtime id).
##
## HOW TO LINK A BLOCK TO YOUR OWN NAMES
##   1. By default an entry is looked up by its enum name in lower case: B.OAK_LOG -> &"oak_log".
##   2. If your block is called something else, add it to NAME_OVERRIDES (it is tried FIRST), e.g.
##          B.LAPIS_ORE: &"lapis_lazuli_ore"
##   3. ALIASES are extra names tried when the first ones aren't found.
##   4. If nothing is found, FALLBACK says which other entry to use instead (deepslate coal ore -> coal ore -> stone).
##      An entry that still resolves to nothing is simply skipped, so the world never breaks over a missing block.
##   5. After the first chunk is generated, gen.missing_blocks lists every name that could not be found, and the
##      Output panel prints it once. That list is your to-do list for linking meshes.
##
## B.WATER and B.LAVA are not blocks: they are air with the fluid bits set (that is how your Cell works).

enum B {
	AIR, WATER, LAVA,
	# --- ground and stone ---------------------------------------------------------------------------------------
	STONE, DEEPSLATE, BEDROCK, DIRT, GRASS_BLOCK, PODZOL, MYCELIUM, COARSE_DIRT, ROOTED_DIRT, MUD,
	CLAY, GRAVEL, SAND, RED_SAND, SANDSTONE, RED_SANDSTONE,
	GRANITE, DIORITE, ANDESITE, TUFF, CALCITE, DRIPSTONE_BLOCK, MOSS_BLOCK, SMOOTH_BASALT,
	SNOW_BLOCK, SNOW, POWDER_SNOW, ICE, PACKED_ICE, BLUE_ICE,
	TERRACOTTA, WHITE_TERRACOTTA, ORANGE_TERRACOTTA, YELLOW_TERRACOTTA, BROWN_TERRACOTTA, RED_TERRACOTTA,
	LIGHT_GRAY_TERRACOTTA,
	# --- ores ---------------------------------------------------------------------------------------------------
	COAL_ORE, IRON_ORE, COPPER_ORE, GOLD_ORE, REDSTONE_ORE, LAPIS_ORE, DIAMOND_ORE, EMERALD_ORE,
	DEEPSLATE_COAL_ORE, DEEPSLATE_IRON_ORE, DEEPSLATE_COPPER_ORE, DEEPSLATE_GOLD_ORE, DEEPSLATE_REDSTONE_ORE,
	DEEPSLATE_LAPIS_ORE, DEEPSLATE_DIAMOND_ORE, DEEPSLATE_EMERALD_ORE,
	RAW_IRON_BLOCK, RAW_COPPER_BLOCK, INFESTED_STONE, INFESTED_DEEPSLATE, AMETHYST_BLOCK, BUDDING_AMETHYST,
	# --- trees --------------------------------------------------------------------------------------------------
	OAK_LOG, BIRCH_LOG, SPRUCE_LOG, JUNGLE_LOG, ACACIA_LOG, DARK_OAK_LOG, MANGROVE_LOG, CHERRY_LOG, PALE_OAK_LOG,
	OAK_LEAVES, BIRCH_LEAVES, SPRUCE_LEAVES, JUNGLE_LEAVES, ACACIA_LEAVES, DARK_OAK_LEAVES, MANGROVE_LEAVES,
	CHERRY_LEAVES, PALE_OAK_LEAVES, AZALEA_LEAVES, FLOWERING_AZALEA_LEAVES,
	MANGROVE_ROOTS, MUDDY_MANGROVE_ROOTS, MUSHROOM_STEM, RED_MUSHROOM_BLOCK, BROWN_MUSHROOM_BLOCK,
	# --- plants -------------------------------------------------------------------------------------------------
	SHORT_GRASS, TALL_GRASS, FERN, LARGE_FERN, DEAD_BUSH,
	DANDELION, POPPY, BLUE_ORCHID, ALLIUM, AZURE_BLUET, RED_TULIP, ORANGE_TULIP, WHITE_TULIP, PINK_TULIP,
	OXEYE_DAISY, CORNFLOWER, LILY_OF_THE_VALLEY, SUNFLOWER, LILAC, ROSE_BUSH, PEONY, PINK_PETALS,
	BROWN_MUSHROOM, RED_MUSHROOM, SWEET_BERRY_BUSH, SUGAR_CANE, CACTUS, BAMBOO, PUMPKIN, MELON, LILY_PAD,
	# --- water life ---------------------------------------------------------------------------------------------
	SEAGRASS, TALL_SEAGRASS, KELP, KELP_PLANT,
	TUBE_CORAL_BLOCK, BRAIN_CORAL_BLOCK, BUBBLE_CORAL_BLOCK, FIRE_CORAL_BLOCK, HORN_CORAL_BLOCK,
	TUBE_CORAL, BRAIN_CORAL, BUBBLE_CORAL, FIRE_CORAL, HORN_CORAL,
	# --- caves --------------------------------------------------------------------------------------------------
	AZALEA, FLOWERING_AZALEA, MOSS_CARPET, SPORE_BLOSSOM, HANGING_ROOTS, CAVE_VINES, CAVE_VINES_PLANT,
	POINTED_DRIPSTONE, SCULK, SCULK_SENSOR, SCULK_CATALYST, SCULK_SHRIEKER,
}

## Names that differ from the enum's lower-case name. Tried FIRST. Edit this to link your own blocks.
const NAME_OVERRIDES := {
	# B.LAPIS_ORE: &"lapis_lazuli_ore",
}

## Extra names to try when the ones above aren't in the world. These are guesses at common alternative spellings.
const ALIASES := {
	B.LAPIS_ORE: [&"lapis_lazuli_ore"],
	B.DEEPSLATE_LAPIS_ORE: [&"deepslate_lapis_lazuli_ore"],
	B.GRASS_BLOCK: [&"grass"],
	B.SHORT_GRASS: [&"grass_plant", &"tall_grass_short"],
	B.SNOW: [&"snow_layer"],
	B.MUSHROOM_STEM: [&"mushroom_stem_block"],
	B.COAL_ORE: [&"coal_ore_block"],
}

## When an entry can't be found: use this one instead (followed recursively). Entries not listed here are skipped.
const FALLBACK := {
	B.DEEPSLATE: B.STONE, B.BEDROCK: B.STONE, B.GRASS_BLOCK: B.DIRT, B.PODZOL: B.DIRT, B.MYCELIUM: B.DIRT,
	B.COARSE_DIRT: B.DIRT, B.ROOTED_DIRT: B.DIRT, B.MUD: B.DIRT, B.CLAY: B.DIRT, B.RED_SAND: B.SAND,
	B.SANDSTONE: B.SAND, B.RED_SANDSTONE: B.RED_SAND,
	B.GRANITE: B.STONE, B.DIORITE: B.STONE, B.ANDESITE: B.STONE, B.TUFF: B.STONE, B.CALCITE: B.STONE,
	B.DRIPSTONE_BLOCK: B.STONE, B.MOSS_BLOCK: B.DIRT, B.SMOOTH_BASALT: B.STONE,
	B.SNOW: B.AIR, B.POWDER_SNOW: B.SNOW_BLOCK, B.PACKED_ICE: B.ICE, B.BLUE_ICE: B.PACKED_ICE,
	B.TERRACOTTA: B.RED_SAND, B.WHITE_TERRACOTTA: B.TERRACOTTA, B.ORANGE_TERRACOTTA: B.TERRACOTTA,
	B.YELLOW_TERRACOTTA: B.TERRACOTTA, B.BROWN_TERRACOTTA: B.TERRACOTTA, B.RED_TERRACOTTA: B.TERRACOTTA,
	B.LIGHT_GRAY_TERRACOTTA: B.TERRACOTTA,
	B.DEEPSLATE_COAL_ORE: B.COAL_ORE, B.DEEPSLATE_IRON_ORE: B.IRON_ORE, B.DEEPSLATE_COPPER_ORE: B.COPPER_ORE,
	B.DEEPSLATE_GOLD_ORE: B.GOLD_ORE, B.DEEPSLATE_REDSTONE_ORE: B.REDSTONE_ORE, B.DEEPSLATE_LAPIS_ORE: B.LAPIS_ORE,
	B.DEEPSLATE_DIAMOND_ORE: B.DIAMOND_ORE, B.DEEPSLATE_EMERALD_ORE: B.EMERALD_ORE,
	B.COAL_ORE: B.STONE, B.IRON_ORE: B.STONE, B.COPPER_ORE: B.STONE, B.GOLD_ORE: B.STONE, B.REDSTONE_ORE: B.STONE,
	B.LAPIS_ORE: B.STONE, B.DIAMOND_ORE: B.STONE, B.EMERALD_ORE: B.STONE,
	B.RAW_IRON_BLOCK: B.IRON_ORE, B.RAW_COPPER_BLOCK: B.COPPER_ORE, B.INFESTED_STONE: B.STONE,
	B.INFESTED_DEEPSLATE: B.DEEPSLATE, B.AMETHYST_BLOCK: B.CALCITE, B.BUDDING_AMETHYST: B.AMETHYST_BLOCK,
	B.BIRCH_LOG: B.OAK_LOG, B.SPRUCE_LOG: B.OAK_LOG, B.JUNGLE_LOG: B.OAK_LOG, B.ACACIA_LOG: B.OAK_LOG,
	B.DARK_OAK_LOG: B.OAK_LOG, B.MANGROVE_LOG: B.OAK_LOG, B.CHERRY_LOG: B.OAK_LOG, B.PALE_OAK_LOG: B.DARK_OAK_LOG,
	B.BIRCH_LEAVES: B.OAK_LEAVES, B.SPRUCE_LEAVES: B.OAK_LEAVES, B.JUNGLE_LEAVES: B.OAK_LEAVES,
	B.ACACIA_LEAVES: B.OAK_LEAVES, B.DARK_OAK_LEAVES: B.OAK_LEAVES, B.MANGROVE_LEAVES: B.OAK_LEAVES,
	B.CHERRY_LEAVES: B.OAK_LEAVES, B.PALE_OAK_LEAVES: B.DARK_OAK_LEAVES, B.AZALEA_LEAVES: B.OAK_LEAVES,
	B.FLOWERING_AZALEA_LEAVES: B.AZALEA_LEAVES,
	B.MANGROVE_ROOTS: B.MANGROVE_LOG, B.MUDDY_MANGROVE_ROOTS: B.MANGROVE_ROOTS,
	B.MUSHROOM_STEM: B.AIR, B.RED_MUSHROOM_BLOCK: B.AIR, B.BROWN_MUSHROOM_BLOCK: B.AIR,
	B.TALL_GRASS: B.SHORT_GRASS, B.LARGE_FERN: B.FERN, B.FERN: B.SHORT_GRASS,
	B.BLUE_ORCHID: B.POPPY, B.ALLIUM: B.POPPY, B.AZURE_BLUET: B.DANDELION, B.RED_TULIP: B.POPPY,
	B.ORANGE_TULIP: B.POPPY, B.WHITE_TULIP: B.DANDELION, B.PINK_TULIP: B.POPPY, B.OXEYE_DAISY: B.DANDELION,
	B.CORNFLOWER: B.POPPY, B.LILY_OF_THE_VALLEY: B.DANDELION, B.SUNFLOWER: B.DANDELION, B.LILAC: B.POPPY,
	B.ROSE_BUSH: B.POPPY, B.PEONY: B.POPPY, B.TALL_SEAGRASS: B.SEAGRASS, B.KELP_PLANT: B.KELP,
	B.TUBE_CORAL: B.TUBE_CORAL_BLOCK, B.BRAIN_CORAL: B.BRAIN_CORAL_BLOCK, B.BUBBLE_CORAL: B.BUBBLE_CORAL_BLOCK,
	B.FIRE_CORAL: B.FIRE_CORAL_BLOCK, B.HORN_CORAL: B.HORN_CORAL_BLOCK,
	B.AZALEA: B.OAK_LEAVES, B.FLOWERING_AZALEA: B.AZALEA, B.CAVE_VINES_PLANT: B.CAVE_VINES,
	B.SCULK_SENSOR: B.SCULK, B.SCULK_CATALYST: B.SCULK, B.SCULK_SHRIEKER: B.SCULK,
}

## Part number of the UPPER half of a two-block-tall plant (tall grass, sunflower, tall seagrass...). The lower half
## is part 0. If your tall plants are two separate blocks instead, change TerrainGenerator._tall() in one place.
const UPPER_PART := 1


class Resolved extends RefCounted:
	var cells := PackedInt32Array()      ## B -> finished Cell (0 = skip / air)
	var rids := PackedInt32Array()       ## B -> block runtime id alone (0 = none)
	var missing: Array[String] = []      ## names that were wanted but not found (nothing else was substituted)
	var substituted: Array[String] = []  ## "name -> other name" for entries that used a FALLBACK


## The default name of an entry.
static func default_name(b: int) -> StringName:
	return StringName(String(B.keys()[b]).to_lower())


## Names to try for one entry, in order.
static func names_for(b: int) -> Array[StringName]:
	var out: Array[StringName] = []
	if NAME_OVERRIDES.has(b):
		out.append(NAME_OVERRIDES[b])
	out.append(default_name(b))
	for n in ALIASES.get(b, []):
		out.append(n)
	return out


static func _rid_for(b: int, ids: Dictionary) -> int:
	for n in names_for(b):
		var rid: int = ids.get(n, 0)
		if rid != 0:
			return rid
	return 0


## Turn the enum into cells for one `ids` dictionary (name -> runtime id).
static func resolve(ids: Dictionary) -> Resolved:
	var r := Resolved.new()
	var count: int = B.size()
	r.cells.resize(count)
	r.rids.resize(count)
	for b in count:
		if b == B.AIR:
			continue
		if b == B.WATER:
			r.cells[b] = Cell.with_fluid(Cell.AIR, Cell.FLUID_FULL, false)
			continue
		if b == B.LAVA:
			r.cells[b] = Cell.with_fluid(Cell.AIR, Cell.FLUID_FULL, true)
			continue
		var cur: int = b
		var rid := 0
		var guard := 0
		while cur != B.AIR and guard < 8:
			rid = _rid_for(cur, ids)
			if rid != 0:
				break
			cur = FALLBACK.get(cur, B.AIR)
			guard += 1
		if rid == 0:
			r.missing.append(String(default_name(b)))
			continue
		if cur != b:
			r.substituted.append("%s -> %s" % [default_name(b), default_name(cur)])
		r.rids[b] = rid
		r.cells[b] = Cell.make(rid)
	return r
