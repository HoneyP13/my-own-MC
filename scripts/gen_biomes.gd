class_name GenBiomes
extends RefCounted
## The overworld biomes and how the five climate numbers pick between them.
##
## It follows the shape of Minecraft's own logic (continentalness decides ocean / coast / inland, erosion and
## "peaks & valleys" decide how mountainous it is, temperature and humidity pick the vegetation) but it is a
## simplified, hand-written version, not a copy of the Java tables.

enum Bm {
	OCEAN, DEEP_OCEAN, COLD_OCEAN, DEEP_COLD_OCEAN, LUKEWARM_OCEAN, DEEP_LUKEWARM_OCEAN, WARM_OCEAN,
	FROZEN_OCEAN, DEEP_FROZEN_OCEAN,
	RIVER, FROZEN_RIVER, BEACH, SNOWY_BEACH, STONY_SHORE,
	PLAINS, SUNFLOWER_PLAINS, SNOWY_PLAINS, ICE_SPIKES,
	DESERT, SAVANNA, SAVANNA_PLATEAU, WINDSWEPT_SAVANNA, BADLANDS, ERODED_BADLANDS, WOODED_BADLANDS,
	FOREST, FLOWER_FOREST, BIRCH_FOREST, OLD_GROWTH_BIRCH_FOREST, DARK_FOREST, PALE_GARDEN,
	TAIGA, SNOWY_TAIGA, OLD_GROWTH_PINE_TAIGA, OLD_GROWTH_SPRUCE_TAIGA,
	JUNGLE, SPARSE_JUNGLE, BAMBOO_JUNGLE, SWAMP, MANGROVE_SWAMP,
	MEADOW, CHERRY_GROVE, GROVE, SNOWY_SLOPES, JAGGED_PEAKS, FROZEN_PEAKS, STONY_PEAKS,
	WINDSWEPT_HILLS, WINDSWEPT_GRAVELLY_HILLS, WINDSWEPT_FOREST, MUSHROOM_FIELDS,
}

## Underground biomes: decided per column, applied to cave floors and ceilings.
enum Cave { NONE, DRIPSTONE, LUSH, DEEP_DARK }

## Vanilla's temperature and downfall for each biome. BiomeTint reads these (through gen.climate_at) to colour
## grass and leaves, so a swamp or a jungle comes out the colour it would in the real game.
const CLIMATE := {
	Bm.OCEAN: Vector2(0.5, 0.5), Bm.DEEP_OCEAN: Vector2(0.5, 0.5), Bm.COLD_OCEAN: Vector2(0.5, 0.5),
	Bm.DEEP_COLD_OCEAN: Vector2(0.5, 0.5), Bm.LUKEWARM_OCEAN: Vector2(0.5, 0.5),
	Bm.DEEP_LUKEWARM_OCEAN: Vector2(0.5, 0.5), Bm.WARM_OCEAN: Vector2(0.5, 0.5),
	Bm.FROZEN_OCEAN: Vector2(0.0, 0.5), Bm.DEEP_FROZEN_OCEAN: Vector2(0.5, 0.5),
	Bm.RIVER: Vector2(0.5, 0.5), Bm.FROZEN_RIVER: Vector2(0.0, 0.5), Bm.BEACH: Vector2(0.8, 0.4),
	Bm.SNOWY_BEACH: Vector2(0.05, 0.3), Bm.STONY_SHORE: Vector2(0.2, 0.3),
	Bm.PLAINS: Vector2(0.8, 0.4), Bm.SUNFLOWER_PLAINS: Vector2(0.8, 0.4), Bm.SNOWY_PLAINS: Vector2(0.0, 0.5),
	Bm.ICE_SPIKES: Vector2(0.0, 0.5), Bm.DESERT: Vector2(2.0, 0.0), Bm.SAVANNA: Vector2(2.0, 0.0),
	Bm.SAVANNA_PLATEAU: Vector2(1.0, 0.0), Bm.WINDSWEPT_SAVANNA: Vector2(1.1, 0.0),
	Bm.BADLANDS: Vector2(2.0, 0.0), Bm.ERODED_BADLANDS: Vector2(2.0, 0.0), Bm.WOODED_BADLANDS: Vector2(2.0, 0.0),
	Bm.FOREST: Vector2(0.7, 0.8), Bm.FLOWER_FOREST: Vector2(0.7, 0.8), Bm.BIRCH_FOREST: Vector2(0.6, 0.6),
	Bm.OLD_GROWTH_BIRCH_FOREST: Vector2(0.6, 0.6), Bm.DARK_FOREST: Vector2(0.7, 0.8),
	Bm.PALE_GARDEN: Vector2(0.7, 0.8), Bm.TAIGA: Vector2(0.25, 0.8), Bm.SNOWY_TAIGA: Vector2(-0.5, 0.4),
	Bm.OLD_GROWTH_PINE_TAIGA: Vector2(0.3, 0.8), Bm.OLD_GROWTH_SPRUCE_TAIGA: Vector2(0.25, 0.8),
	Bm.JUNGLE: Vector2(0.95, 0.9), Bm.SPARSE_JUNGLE: Vector2(0.95, 0.8), Bm.BAMBOO_JUNGLE: Vector2(0.95, 0.9),
	Bm.SWAMP: Vector2(0.8, 0.9), Bm.MANGROVE_SWAMP: Vector2(0.8, 0.9), Bm.MEADOW: Vector2(0.5, 0.8),
	Bm.CHERRY_GROVE: Vector2(0.5, 0.8), Bm.GROVE: Vector2(-0.2, 0.8), Bm.SNOWY_SLOPES: Vector2(-0.3, 0.9),
	Bm.JAGGED_PEAKS: Vector2(-0.7, 0.9), Bm.FROZEN_PEAKS: Vector2(-0.7, 0.9), Bm.STONY_PEAKS: Vector2(1.0, 0.3),
	Bm.WINDSWEPT_HILLS: Vector2(0.2, 0.3), Bm.WINDSWEPT_GRAVELLY_HILLS: Vector2(0.2, 0.3),
	Bm.WINDSWEPT_FOREST: Vector2(0.2, 0.3), Bm.MUSHROOM_FIELDS: Vector2(0.9, 1.0),
}

const T_CUTS := [-0.45, -0.15, 0.2, 0.55]
const H_CUTS := [-0.35, -0.1, 0.1, 0.3]
const E_CUTS := [-0.78, -0.375, -0.2225, 0.05, 0.45, 0.55]

const OCEANS := [Bm.FROZEN_OCEAN, Bm.COLD_OCEAN, Bm.OCEAN, Bm.LUKEWARM_OCEAN, Bm.WARM_OCEAN]
const DEEP_OCEANS := [Bm.DEEP_FROZEN_OCEAN, Bm.DEEP_COLD_OCEAN, Bm.DEEP_OCEAN, Bm.DEEP_LUKEWARM_OCEAN, Bm.DEEP_LUKEWARM_OCEAN]

# rows: temperature level cold -> hot, columns: humidity level dry -> wet. -1 = "none, use the other table".
const MIDDLE := [
	[Bm.SNOWY_PLAINS, Bm.SNOWY_PLAINS, Bm.SNOWY_PLAINS, Bm.SNOWY_TAIGA, Bm.TAIGA],
	[Bm.PLAINS, Bm.PLAINS, Bm.FOREST, Bm.TAIGA, Bm.OLD_GROWTH_SPRUCE_TAIGA],
	[Bm.FLOWER_FOREST, Bm.PLAINS, Bm.FOREST, Bm.BIRCH_FOREST, Bm.DARK_FOREST],
	[Bm.SAVANNA, Bm.SAVANNA, Bm.FOREST, Bm.JUNGLE, Bm.JUNGLE],
	[Bm.DESERT, Bm.DESERT, Bm.DESERT, Bm.DESERT, Bm.DESERT],
]
const MIDDLE_VARIANT := [
	[Bm.ICE_SPIKES, -1, Bm.SNOWY_TAIGA, -1, -1],
	[-1, -1, -1, -1, Bm.OLD_GROWTH_PINE_TAIGA],
	[Bm.SUNFLOWER_PLAINS, -1, -1, Bm.OLD_GROWTH_BIRCH_FOREST, -1],
	[-1, -1, Bm.PLAINS, Bm.SPARSE_JUNGLE, Bm.BAMBOO_JUNGLE],
	[-1, -1, -1, -1, -1],
]
const PLATEAU := [
	[Bm.SNOWY_PLAINS, Bm.SNOWY_PLAINS, Bm.SNOWY_PLAINS, Bm.SNOWY_TAIGA, Bm.SNOWY_TAIGA],
	[Bm.MEADOW, Bm.MEADOW, Bm.FOREST, Bm.TAIGA, Bm.OLD_GROWTH_SPRUCE_TAIGA],
	[Bm.MEADOW, Bm.MEADOW, Bm.MEADOW, Bm.MEADOW, Bm.PALE_GARDEN],
	[Bm.SAVANNA_PLATEAU, Bm.SAVANNA_PLATEAU, Bm.FOREST, Bm.FOREST, Bm.JUNGLE],
	[Bm.BADLANDS, Bm.BADLANDS, Bm.BADLANDS, Bm.WOODED_BADLANDS, Bm.WOODED_BADLANDS],
]
const PLATEAU_VARIANT := [
	[Bm.ICE_SPIKES, -1, -1, -1, -1],
	[Bm.CHERRY_GROVE, -1, Bm.MEADOW, Bm.MEADOW, Bm.OLD_GROWTH_PINE_TAIGA],
	[Bm.CHERRY_GROVE, Bm.CHERRY_GROVE, Bm.FOREST, Bm.BIRCH_FOREST, -1],
	[-1, -1, -1, -1, -1],
	[Bm.ERODED_BADLANDS, Bm.ERODED_BADLANDS, -1, -1, -1],
]

var temperature := PackedFloat32Array()   ## biome -> vanilla temperature
var downfall := PackedFloat32Array()      ## biome -> vanilla downfall
var names: Array[StringName] = []         ## biome -> name, e.g. &"plains"


func _init() -> void:
	var n: int = Bm.size()
	temperature.resize(n)
	downfall.resize(n)
	for b in n:
		var v: Vector2 = CLIMATE.get(b, Vector2(0.5, 0.5))
		temperature[b] = v.x
		downfall[b] = v.y
		names.append(StringName(String(Bm.keys()[b]).to_lower()))


static func _level(v: float, cuts: Array) -> int:
	var i := 0
	for c: float in cuts:
		if v < c:
			return i
		i += 1
	return i


static func is_ocean(b: int) -> bool:
	return b <= Bm.DEEP_FROZEN_OCEAN


static func is_deep_ocean(b: int) -> bool:
	return b == Bm.DEEP_OCEAN or b == Bm.DEEP_COLD_OCEAN or b == Bm.DEEP_LUKEWARM_OCEAN or b == Bm.DEEP_FROZEN_OCEAN


static func is_frozen(b: int) -> bool:
	return b == Bm.FROZEN_OCEAN or b == Bm.DEEP_FROZEN_OCEAN or b == Bm.FROZEN_RIVER


## Biomes that count as mountains (emerald ore, silverfish blocks).
static func is_mountain(b: int) -> bool:
	return b >= Bm.MEADOW and b <= Bm.WINDSWEPT_FOREST and b != Bm.CHERRY_GROVE


## The biome for one point. c continentalness, e erosion, w weirdness, t temperature, h humidity.
## All five are roughly -1..1; c reaches below -1.05 only for the rare mushroom islands.
static func pick(c: float, e: float, w: float, t: float, h: float) -> int:
	var tl := _level(t, T_CUTS)
	var hl := _level(h, H_CUTS)
	if c < -1.05:
		return Bm.MUSHROOM_FIELDS
	if c < -0.455:
		return DEEP_OCEANS[tl]
	if c < -0.19:
		return OCEANS[tl]
	var ei := _level(e, E_CUTS)
	var pv := -3.0 * (absf(absf(w) - 0.6666667) - 0.3333333)   # -1 valley ... +1 peak
	if pv < -0.85 and ei < 6:
		return Bm.FROZEN_RIVER if tl == 0 else Bm.RIVER
	if c < -0.11:   # coast
		if ei == 6 and tl >= 1:
			return Bm.MANGROVE_SWAMP if tl >= 3 else Bm.SWAMP
		if tl == 0:
			return Bm.SNOWY_BEACH
		if ei <= 2:
			return Bm.STONY_SHORE
		return Bm.BEACH
	var s := 2   # slice of peaks & valleys: 0 valley, 1 low, 2 mid, 3 high, 4 peaks
	if pv < -0.85:
		s = 0
	elif pv < -0.6:
		s = 1
	elif pv < 0.2:
		s = 2
	elif pv < 0.7:
		s = 3
	else:
		s = 4
	match ei:
		0, 1:
			match s:
				4: return _peak(tl, w) if c > 0.03 else _slope(tl, hl, w)
				3: return _slope(tl, hl, w)
				2: return _windswept(tl, hl, w)
				_: return _middle(tl, hl, w)
		2:
			if s >= 3:
				return _plateau(tl, hl, w)
			if s == 2 and tl <= 2 and hl >= 2 and w < 0.0:
				return _windswept(tl, hl, w)
			return _middle(tl, hl, w)
		3:
			if s == 4:
				return _plateau(tl, hl, w)
			if s == 3 and tl == 4:
				return _badlands(hl, w)
			return _middle(tl, hl, w)
		4:
			if s >= 3 and tl == 4:
				return _badlands(hl, w)
			return _middle(tl, hl, w)
		6:
			if s <= 2 and tl >= 1:
				return Bm.MANGROVE_SWAMP if tl >= 3 else Bm.SWAMP
			return _middle(tl, hl, w)
	return _middle(tl, hl, w)


static func _middle(tl: int, hl: int, w: float) -> int:
	if w >= 0.0:
		var v: int = MIDDLE_VARIANT[tl][hl]
		if v >= 0:
			return v
	return MIDDLE[tl][hl]


static func _plateau(tl: int, hl: int, w: float) -> int:
	if w >= 0.0:
		var v: int = PLATEAU_VARIANT[tl][hl]
		if v >= 0:
			return v
	return PLATEAU[tl][hl]


static func _peak(tl: int, w: float) -> int:
	if tl <= 2:
		return Bm.JAGGED_PEAKS if w < 0.0 else Bm.FROZEN_PEAKS
	return Bm.STONY_PEAKS


static func _slope(tl: int, hl: int, w: float) -> int:
	if tl >= 3:
		return _plateau(tl, hl, w)
	return Bm.SNOWY_SLOPES if hl <= 1 else Bm.GROVE


static func _windswept(tl: int, hl: int, w: float) -> int:
	if tl >= 3:
		return Bm.WINDSWEPT_SAVANNA
	if hl <= 1:
		return Bm.WINDSWEPT_GRAVELLY_HILLS if w < 0.0 else Bm.WINDSWEPT_HILLS
	if hl == 2:
		return Bm.WINDSWEPT_HILLS
	return Bm.WINDSWEPT_FOREST


static func _badlands(hl: int, w: float) -> int:
	if hl < 2:
		return Bm.BADLANDS if w < 0.0 else Bm.ERODED_BADLANDS
	return Bm.WOODED_BADLANDS


## Which underground biome a column gets (it only shows where a cave exists, and only at the right depth).
static func pick_cave(c: float, e: float, t: float, h: float) -> int:
	if h > 0.55 and t > -0.3:
		return Cave.LUSH
	if c > 0.72 and h < 0.4:
		return Cave.DRIPSTONE
	if e < -0.4 and c > -0.1:
		return Cave.DEEP_DARK
	return Cave.NONE
