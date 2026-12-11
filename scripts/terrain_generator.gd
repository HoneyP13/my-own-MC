class_name TerrainGenerator
extends RefCounted
## Deterministic, noise-based terrain in the style of modern Minecraft. Same seed -> same world.
##
## WHAT IT MAKES
##   * continents, oceans, rivers, beaches, mountains and plateaus from five climate noises
##   * ~55 overworld biomes picked from them (GenBiomes), with biome-specific surfaces, trees, plants and water life
##   * 3D terrain (cliffs and overhangs), cheese / spaghetti caves, ravines, aquifer-style flooded and lava caves
##   * ores with vanilla-like height ranges, copper and iron veins, granite / diorite / andesite / tuff blobs
##   * dripstone, lush and deep-dark cave decoration, amethyst geodes, icebergs, ice spikes
## Structures (villages, mineshafts, temples...) are NOT here; they can be a separate pass that runs after this one.
##
## HOW IT IS USED (same as before)
##   fill_chunk(chunk_data, ids)  writes one whole chunk, buried blocks included. It is a pure function of
##                                (seed, chunk) and touches no shared state, so it is safe on a worker thread.
##   ids                          block name -> runtime id (VoxelWorld.gen_ids). See GenBlocks for how names are linked.
##
## WORLD HEIGHT: this is written for ChunkData.MIN_Y = -64 and HEIGHT = 384 (Java Minecraft's). It still runs with
## less, but mountains and the deepslate layer are cut off.
##
## All the tuning numbers are the CONSTANTS and tables near the top of each section, so you can change the feel
## (more caves, taller mountains, wetter world) without reading the code below them.

const B := GenBlocks.B
const Bm := GenBiomes.Bm
const Cave := GenBiomes.Cave

const CHUNK_SIZE := 16
const MIN_Y := ChunkData.MIN_Y
const HEIGHT := ChunkData.HEIGHT
const TOP_Y := ChunkData.MIN_Y + ChunkData.HEIGHT - 1
const MAX_HEIGHT := ChunkData.MIN_Y + ChunkData.HEIGHT   # old name, kept for other scripts
const TREE_RADIUS := 2                                    # old name, kept
const BIOME_FREQ := 0.02                                  # old name, kept

const GRID := 5                      # coarse terrain grid: 5x5 corners, 4 blocks apart, over one chunk
const GY := (ChunkData.HEIGHT >> 2) + 1
const LAT := 9                       # climate lattice: the chunk plus 8 blocks all round, 4 blocks apart
const MARGIN := 8                    # how far outside a chunk things (trees...) are allowed to reach in from
const ID_MASK := 0xFFFF
const FLUID_SHIFT := 24

# --- tuning: terrain ---------------------------------------------------------------------------------------------
## Climate noise scales. The raw noise is narrower than Minecraft's, so these stretch it to a similar spread.
const K_CONT := 1.9
const C_BIAS := 0.08                 # shifts continents up a little so ocean covers about a third of the world
const K_EROS := 1.8
const K_WEIRD := 2.2
const K_TEMP := 1.9
const K_HUMID := 1.9
const MOUNTAIN_SCALE := 1.0          # 1.0 = vanilla-sized mountains; 0.5 = half as tall

# --- tuning: caves -----------------------------------------------------------------------------------------------
const CHEESE_T := -0.50              # big caverns where the noise is below this (lower = fewer)
const SPAG_T0 := 0.070               # tunnel half-width, in noise units, at its thinnest
const SPAG_T1 := 0.050               # ... plus up to this much more where the thickness noise is high
const CAVE_MIN_DEPTH := 7            # caves stay this far below the surface (except at "entrance" columns)
const CAVE_RAMP := 12.0              # ... and fade in over this many more blocks
const ENTRANCE_T := 0.55             # an entrance noise above this lets caves open onto the surface
const LAVA_Y := -55                  # cave air at or below this is lava
const RAVINE_GATE := 0.42            # larger = fewer ravines
const RAVINE_W := 0.034              # ravine half-width, in noise units at the surface

# --- state --------------------------------------------------------------------------------------------------------
var world_seed: int
var sea_level: int                   ## top water block (62 = Minecraft's "sea level 63")
var missing_blocks := PackedStringArray()      ## names the generator wanted but your world doesn't have
var substituted_blocks := PackedStringArray()  ## "wanted -> used instead"

var _seed32 := 0
var _bio := GenBiomes.new()
var _tree_stamps: Array = []          # GenTrees.T -> Array[Stamp]
var _blobs := {}                      # vein size -> Array[PackedInt32Array] of packed offsets
var _bands := PackedInt32Array()      # badlands terracotta bands, B per y
var _veg: Array = []                  # biome -> PackedInt32Array of (permille, B or marker) pairs
var _tree_spec: Array = []            # biome -> PackedInt32Array (permille per 3x3 cell, kind, weight, kind, weight...)
var _orient_x := 0
var _orient_z := 0
var _orient_flip := 0
var _mutex := Mutex.new()
var _climate_cache := {}              # Vector2i chunk -> PackedFloat32Array (temperature, rainfall per column)
var _height_cache := {}               # Vector2i -> int   (public height_at only)
var _item_ids := {}
var _biome_cache := {}                # Vector2i -> StringName   (public biome_at only)

# palette (filled by bind())
var _pal := PackedInt32Array()        # B -> finished cell
var _rid := PackedInt32Array()        # B -> block runtime id
var _flags := PackedByteArray()       # block runtime id -> F_* bits
var _bound_size := -1
var _base_column := PackedInt32Array()   # a whole column of stone / deepslate, copied for every chunk

const F_LEAF := 1
const F_ORE_REPL := 2     # stone-like: ore and blobs may replace it
const F_SOIL := 4         # dirt-like: grass, flowers, trees grow on it
const F_SAND := 8         # sand-like: dead bushes, cactus
const F_WOOD := 16        # logs and roots
const F_PLANT := 32       # a plant that other things may grow over
const F_SOLID_GROUND := 64

# noise
var _n_cont: FastNoiseLite
var _n_eros: FastNoiseLite
var _n_weird: FastNoiseLite
var _n_temp: FastNoiseLite
var _n_humid: FastNoiseLite
var _n_hills: FastNoiseLite
var _n_jag: FastNoiseLite
var _n_rough: FastNoiseLite      # 3D
var _n_depth: FastNoiseLite
var _n_patch: FastNoiseLite
var _n_patch2: FastNoiseLite
var _n_veg: FastNoiseLite
var _n_cheese: FastNoiseLite     # 3D
var _n_sp1: FastNoiseLite        # 3D
var _n_sp2: FastNoiseLite        # 3D
var _n_thick: FastNoiseLite
var _n_ent: FastNoiseLite
var _n_flood: FastNoiseLite      # 3D
var _n_vt: FastNoiseLite         # 3D
var _n_vr1: FastNoiseLite        # 3D
var _n_vr2: FastNoiseLite        # 3D
var _n_rv: FastNoiseLite
var _n_rvw: FastNoiseLite
var _n_rvg: FastNoiseLite

# the old generator's noise objects: kept (and pointing at the new climate) so scripts that still read them work
var _continent: FastNoiseLite
var _detail: FastNoiseLite
var _temperature: FastNoiseLite
var _moisture: FastNoiseLite

# height shaping (continentalness -> blocks above sea, erosion -> roughness and uplift)
var _cont_pts := PackedFloat32Array([
	-1.40, 9.0, -1.12, 6.0, -1.04, -4.0, -0.95, -36.0, -0.455, -26.0, -0.30, -15.0, -0.19, -8.0,
	-0.11, -0.5, -0.02, 3.5, 0.03, 5.0, 0.30, 11.0, 0.60, 16.0, 1.00, 22.0])
var _rough_pts := PackedFloat32Array([
	-1.0, 1.0, -0.78, 0.9, -0.375, 0.75, -0.2225, 0.55, 0.05, 0.3, 0.45, 0.12, 0.55, 0.06, 1.0, 0.0])
var _uplift_pts := PackedFloat32Array([
	-1.0, 190.0, -0.78, 160.0, -0.375, 105.0, -0.2225, 62.0, 0.05, 28.0, 0.45, 10.0, 0.55, 4.0, 1.0, 0.0])


func _init(p_seed: int = 0, p_sea_level: int = 62) -> void:
	world_seed = p_seed
	# The terrain shapes are built around Minecraft's sea level. An old caller that still passes the tiny
	# test-world value (10) gets the real one instead.
	sea_level = p_sea_level if p_sea_level >= 40 else 62
	_seed32 = _mix(p_seed & 0xFFFFFFFF)
	_setup_noise()
	_bands = _make_bands()
	_tree_stamps = GenTrees.new().build_all(_seed32)
	_build_blobs()
	_build_tables()
	# Orientations of the three log axes and an upside-down block. Orient reads them from a GridMap, so this has to
	# run on the main thread (the constructor does).
	_orient_x = Orient.from_basis(_snap(Basis(Vector3.BACK, PI / 2.0)))
	_orient_z = Orient.from_basis(_snap(Basis(Vector3.RIGHT, PI / 2.0)))
	_orient_flip = Orient.from_basis(_snap(Basis(Vector3.RIGHT, PI)))


static func _snap(b: Basis) -> Basis:
	return Basis(b.x.round(), b.y.round(), b.z.round())


# --- hashing --------------------------------------------------------------------------------------------------------

static func _mix(x: int) -> int:
	x = ((x >> 16) ^ x) * 0x45d9f3b & 0xFFFFFFFF
	x = ((x >> 16) ^ x) * 0x45d9f3b & 0xFFFFFFFF
	return (x >> 16) ^ x


func _h2(x: int, z: int, salt: int) -> int:
	return _mix(x * 374761393 + z * 668265263 + salt * 1274126177 + _seed32)


func _h3(x: int, y: int, z: int, salt: int) -> int:
	return _mix(x * 374761393 + y * 668265263 + z * 1013904223 + salt * 1274126177 + _seed32)


## Cheap integer hash -> 0..2^31. (The old name and signature, kept for other scripts.)
func _hash(x: int, y: int, z: int, salt: int) -> int:
	return _h3(x, y, z, salt) & 0x7fffffff


# --- noise setup ------------------------------------------------------------------------------------------------------

func _noise(salt: int, freq: float, octaves := 1, gain := 0.5) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = _mix(_seed32 ^ (salt * 0x9E3779B1 & 0xFFFFFFFF)) & 0x7fffffff
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = freq
	if octaves > 1:
		n.fractal_type = FastNoiseLite.FRACTAL_FBM
		n.fractal_octaves = octaves
		n.fractal_gain = gain
	else:
		n.fractal_type = FastNoiseLite.FRACTAL_NONE
	return n


func _setup_noise() -> void:
	_n_cont = _noise(1, 0.0016, 5)
	_n_eros = _noise(2, 0.0020, 4)
	_n_weird = _noise(3, 0.0062, 3)
	_n_temp = _noise(4, 0.0011, 3)
	_n_humid = _noise(5, 0.0013, 3)
	_n_hills = _noise(6, 0.012, 3)
	_n_jag = _noise(7, 0.011, 3)
	_n_rough = _noise(8, 0.013, 4)
	_n_depth = _noise(9, 0.07, 2)
	_n_patch = _noise(10, 0.035, 2)
	_n_patch2 = _noise(11, 0.05, 2)
	_n_veg = _noise(12, 0.04, 2)
	_n_cheese = _noise(13, 0.0135, 3)
	_n_sp1 = _noise(14, 0.021, 2)
	_n_sp2 = _noise(15, 0.021, 2)
	_n_thick = _noise(16, 0.012, 1)
	_n_ent = _noise(17, 0.018, 2)
	_n_flood = _noise(18, 0.011, 2)
	_n_vt = _noise(19, 0.007, 1)
	_n_vr1 = _noise(20, 0.016, 1)
	_n_vr2 = _noise(21, 0.016, 1)
	_n_rv = _noise(22, 0.0042, 2)
	_n_rvw = _noise(23, 0.009, 2)
	_n_rvg = _noise(24, 0.0028, 1)
	_continent = _n_cont
	_detail = _n_hills
	_temperature = _n_temp
	_moisture = _n_humid


# --- climate and terrain parameters ---------------------------------------------------------------------------------

func _cont(x: int, z: int) -> float:
	return clampf(_n_cont.get_noise_2d(x, z) * K_CONT + C_BIAS, -1.5, 1.4)


func _eros(x: int, z: int) -> float:
	return clampf(_n_eros.get_noise_2d(x, z) * K_EROS, -1.2, 1.2)


func _weird(x: int, z: int) -> float:
	return clampf(_n_weird.get_noise_2d(x, z) * K_WEIRD, -1.2, 1.2)


func _temp(x: int, z: int) -> float:
	return clampf(_n_temp.get_noise_2d(x, z) * K_TEMP, -1.2, 1.2)


func _humid(x: int, z: int) -> float:
	return clampf(_n_humid.get_noise_2d(x, z) * K_HUMID, -1.2, 1.2)


static func _spline(pts: PackedFloat32Array, x: float) -> float:
	var n := pts.size() >> 1
	if x <= pts[0]:
		return pts[1]
	if x >= pts[(n - 1) * 2]:
		return pts[(n - 1) * 2 + 1]
	var i := 0
	while i < n - 2 and x > pts[(i + 1) * 2]:
		i += 1
	var x0 := pts[i * 2]
	var x1 := pts[i * 2 + 2]
	return pts[i * 2 + 1] + (pts[i * 2 + 3] - pts[i * 2 + 1]) * (x - x0) / (x1 - x0)


## The shape of the ground at one column: Vector3(target height, density slope, 3D-noise strength).
## The solid/air decision at (x, y, z) is  (target - y) * slope + noise3d * strength > 0.
## A small slope lets the 3D noise push the surface around a lot (cliffs, overhangs); a big one keeps it flat.
func _params(x: int, z: int, c: float, e: float, w: float) -> Vector3:
	var pv := -3.0 * (absf(absf(w) - 0.6666667) - 0.3333333)    # -1 valley ... +1 peak
	var pvn := (pv + 1.0) * 0.5
	var base := _spline(_cont_pts, c)
	var gate_land := smoothstep(-0.2, 0.1, c)
	var rough := _spline(_rough_pts, e) * lerpf(0.25, 1.0, gate_land)
	var inland := smoothstep(-0.11, 0.45, c)
	var up := _spline(_uplift_pts, e) * MOUNTAIN_SCALE * inland * lerpf(0.04, 1.0, pow(pvn, 1.8))
	var hills := _n_hills.get_noise_2d(x, z) * (2.0 + 12.0 * rough) * lerpf(0.35, 1.0, gate_land)
	var target := base + up + hills
	var jag_gate := smoothstep(0.5, 0.9, pvn) * smoothstep(-0.55, -0.9, e) * inland
	if jag_gate > 0.0:
		var r := 1.0 - absf(_n_jag.get_noise_2d(x, z))
		target += jag_gate * r * r * 32.0 * MOUNTAIN_SCALE
	var vgate := smoothstep(-0.55, -0.92, pv) * (1.0 - smoothstep(0.45, 0.58, e)) * smoothstep(-0.19, -0.05, c)
	if vgate > 0.0:
		vgate *= lerpf(1.0, 0.3, clampf(rough * 1.2, 0.0, 1.0))
		target = lerpf(target, -3.5 + hills * 0.12, vgate)
	target = clampf(float(sea_level) + 0.5 + target, float(MIN_Y + 10), float(TOP_Y - 22))
	var r2 := clampf(rough + jag_gate * 0.35, 0.0, 1.0)
	return Vector3(target, lerpf(0.30, 0.05, r2), lerpf(0.55, 0.65, r2))


## Density at one corner of the coarse grid. Far from the surface the noise can't change the sign, so it isn't asked for.
func _corner_d(px: int, y: int, pz: int, t: float, s: float, a: float) -> float:
	var v := (t - y) * s
	if v > a or v < -a:
		return v
	return v + _n_rough.get_noise_3d(px, y, pz) * a


## Parameters of the lattice point (gx, gz) computed from scratch (used outside chunk generation).
func _lat_params(gx: int, gz: int) -> Vector3:
	var x := gx * 4
	var z := gz * 4
	return _params(x, z, _cont(x, z), _eros(x, z), _weird(x, z))


static func _bilerp(a: float, b: float, c: float, d: float, fx: float, fz: float) -> float:
	var q0 := a + (c - a) * fz
	var q1 := b + (d - b) * fz
	return q0 + (q1 - q0) * fx


## The highest solid block in column (x, z), before caves, from the four lattice parameters around it.
## Uses exactly the same density the chunk fill uses, so a chunk and its neighbour agree about where the ground is.
func _top_from(x: int, z: int, p00: Vector3, p10: Vector3, p01: Vector3, p11: Vector3) -> int:
	var gx := x >> 2
	var gz := z >> 2
	var fx := (x - (gx << 2)) * 0.25
	var fz := (z - (gz << 2)) * 0.25
	var hi := -100000.0
	var lo := 100000.0
	for p: Vector3 in [p00, p10, p01, p11]:
		var half := p.z / p.y
		hi = maxf(hi, p.x + half)
		lo = minf(lo, p.x - half)
	var y_hi := mini(TOP_Y, ceili(hi) + 4)
	var y_lo := maxi(MIN_Y, floori(lo) - 4)
	var px0 := gx << 2
	var pz0 := gz << 2
	var k_top := (y_hi - MIN_Y) >> 2
	var k_bot := (y_lo - MIN_Y) >> 2
	var yb := MIN_Y + (k_top + 1) * 4
	var u00 := _corner_d(px0, yb, pz0, p00.x, p00.y, p00.z)
	var u10 := _corner_d(px0 + 4, yb, pz0, p10.x, p10.y, p10.z)
	var u01 := _corner_d(px0, yb, pz0 + 4, p01.x, p01.y, p01.z)
	var u11 := _corner_d(px0 + 4, yb, pz0 + 4, p11.x, p11.y, p11.z)
	for k in range(k_top, k_bot - 1, -1):
		yb = MIN_Y + k * 4
		var l00 := _corner_d(px0, yb, pz0, p00.x, p00.y, p00.z)
		var l10 := _corner_d(px0 + 4, yb, pz0, p10.x, p10.y, p10.z)
		var l01 := _corner_d(px0, yb, pz0 + 4, p01.x, p01.y, p01.z)
		var l11 := _corner_d(px0 + 4, yb, pz0 + 4, p11.x, p11.y, p11.z)
		for dy in range(3, -1, -1):
			var fy := dy * 0.25
			var d := _bilerp(l00 + (u00 - l00) * fy, l10 + (u10 - l10) * fy, l01 + (u01 - l01) * fy, l11 + (u11 - l11) * fy, fx, fz)
			if d > 0.0:
				return yb + dy
		u00 = l00
		u10 = l10
		u01 = l01
		u11 = l11
	return y_lo


## Prelim top of any column computed from scratch (no chunk context).
func _top_pointwise(x: int, z: int) -> int:
	var gx := x >> 2
	var gz := z >> 2
	return _top_from(x, z, _lat_params(gx, gz), _lat_params(gx + 1, gz), _lat_params(gx, gz + 1), _lat_params(gx + 1, gz + 1))


# --- palette ------------------------------------------------------------------------------------------------------------

## Turn the block names in `ids` into the cells the generator writes. Called automatically on the first chunk; call
## it yourself (once, on the main thread) before generating on worker threads.
func bind(ids: Dictionary) -> void:
	var r := GenBlocks.resolve(ids)
	_pal = r.cells
	_rid = r.rids
	missing_blocks = PackedStringArray(r.missing)
	substituted_blocks = PackedStringArray(r.substituted)
	var max_rid := 0
	for v in ids.values():
		max_rid = maxi(max_rid, int(v))
	for v in _rid:
		max_rid = maxi(max_rid, v)
	_flags.resize(max_rid + 1)
	_flags.fill(0)
	for b in [B.OAK_LEAVES, B.BIRCH_LEAVES, B.SPRUCE_LEAVES, B.JUNGLE_LEAVES, B.ACACIA_LEAVES, B.DARK_OAK_LEAVES,
			B.MANGROVE_LEAVES, B.CHERRY_LEAVES, B.PALE_OAK_LEAVES, B.AZALEA_LEAVES, B.FLOWERING_AZALEA_LEAVES]:
		_flag(b, F_LEAF)
	for b in [B.STONE, B.DEEPSLATE, B.GRANITE, B.DIORITE, B.ANDESITE, B.TUFF]:
		_flag(b, F_ORE_REPL)
	for b in [B.GRASS_BLOCK, B.DIRT, B.PODZOL, B.COARSE_DIRT, B.MYCELIUM, B.ROOTED_DIRT, B.MOSS_BLOCK, B.MUD, B.SNOW_BLOCK]:
		_flag(b, F_SOIL)
	for b in [B.SAND, B.RED_SAND, B.TERRACOTTA, B.WHITE_TERRACOTTA, B.ORANGE_TERRACOTTA, B.YELLOW_TERRACOTTA,
			B.BROWN_TERRACOTTA, B.RED_TERRACOTTA, B.LIGHT_GRAY_TERRACOTTA]:
		_flag(b, F_SAND)
	for b in [B.OAK_LOG, B.BIRCH_LOG, B.SPRUCE_LOG, B.JUNGLE_LOG, B.ACACIA_LOG, B.DARK_OAK_LOG, B.MANGROVE_LOG,
			B.CHERRY_LOG, B.PALE_OAK_LOG, B.MANGROVE_ROOTS, B.MUDDY_MANGROVE_ROOTS, B.MUSHROOM_STEM]:
		_flag(b, F_WOOD)
	for b in range(B.SHORT_GRASS, B.LILY_PAD + 1):
		_flag(b, F_PLANT)
	_flag(B.SNOW, F_PLANT)
	_base_column = PackedInt32Array()
	var row_stone := PackedInt32Array()
	row_stone.resize(256)
	row_stone.fill(_pal[B.STONE])
	var row_deep := PackedInt32Array()
	row_deep.resize(256)
	row_deep.fill(_pal[B.DEEPSLATE])
	for yy in HEIGHT:
		_base_column.append_array(row_deep if MIN_Y + yy < 0 else row_stone)
	_bound_size = ids.size()
	if not missing_blocks.is_empty():
		push_warning("TerrainGenerator: %d block names were not found and are skipped. See gen.missing_blocks: %s" % [missing_blocks.size(), ", ".join(missing_blocks)])


func _flag(b: int, f: int) -> void:
	var rid := _rid[b]
	if rid > 0 and rid < _flags.size():
		_flags[rid] |= f


## Print what could not be linked, in a form that is easy to paste into GenBlocks.NAME_OVERRIDES.
func print_block_report() -> void:
	print("TerrainGenerator: %d blocks missing, %d substituted" % [missing_blocks.size(), substituted_blocks.size()])
	for m in missing_blocks:
		print("  missing: ", m)
	for s in substituted_blocks:
		print("  substituted: ", s)


# --- one-time tables ------------------------------------------------------------------------------------------------

## Badlands terracotta stripes, by height (y mod 192).
func _make_bands() -> PackedInt32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed32 + 77
	var out := PackedInt32Array()
	out.resize(192)
	out.fill(B.TERRACOTTA)
	var i := 0
	while i < 192:
		i += rng.randi_range(1, 5)
		if i < 192:
			out[i] = B.ORANGE_TERRACOTTA
	for spec in [[B.YELLOW_TERRACOTTA, 6, 1, 3], [B.BROWN_TERRACOTTA, 5, 2, 4], [B.RED_TERRACOTTA, 5, 1, 3], [B.LIGHT_GRAY_TERRACOTTA, 5, 1, 2]]:
		for n in spec[1]:
			var start := rng.randi_range(0, 191)
			for t in rng.randi_range(spec[2], spec[3]):
				out[(start + t) % 192] = spec[0]
	for n in 4:   # white stripes sit between two other colours
		var start := rng.randi_range(0, 191)
		out[start] = B.WHITE_TERRACOTTA
		out[(start + 1) % 192] = B.WHITE_TERRACOTTA
	return out


const DIRS6: Array[Vector3i] = [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 1, 0), Vector3i(0, -1, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1)]


## Blob shapes for ore veins and stone patches. Grown at random from one cell, so no two are alike; chunk
## generation then only has to copy one. Cells are packed as (dx + 16) | (dy + 16) << 6 | (dz + 16) << 12.
func _build_blobs() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed32 + 4242
	for size in [3, 4, 7, 8, 9, 10, 12, 17, 20, 33, 64]:
		var list: Array = []
		var compact: bool = size >= 33
		for v in 12:
			list.append(_make_blob(size, rng, compact))
		_blobs[size] = list


func _make_blob(size: int, rng: RandomNumberGenerator, compact: bool) -> PackedInt32Array:
	var seen := {Vector3i.ZERO: true}
	var order: Array[Vector3i] = [Vector3i.ZERO]
	var bias := DIRS6[rng.randi_range(0, 5)]
	var window := 9999 if compact else 5
	var limit := 11 if compact else 7
	var guard := 0
	while order.size() < size and guard < size * 40:
		guard += 1
		var from := order[rng.randi_range(maxi(0, order.size() - window), order.size() - 1)]
		var d := bias if (not compact and rng.randf() < 0.45) else DIRS6[rng.randi_range(0, 5)]
		var nb := from + d
		if seen.has(nb) or absi(nb.x) > limit or absi(nb.y) > limit or absi(nb.z) > limit:
			continue
		seen[nb] = true
		order.append(nb)
	var out := PackedInt32Array()
	for v in order:
		out.append((v.x + 16) | ((v.y + 16) << 6) | ((v.z + 16) << 12))
	return out


# --- per-chunk working data ---------------------------------------------------------------------------------------------

class Ctx extends RefCounted:
	var x0 := 0
	var z0 := 0
	var V := PackedInt32Array()           # the whole column: cells, y-major (index = (y - MIN_Y) << 8 | z << 4 | x)
	# climate lattice (9 x 9), index (i * 9 + j), i along x, j along z
	var lc := PackedFloat32Array()
	var le := PackedFloat32Array()
	var lw := PackedFloat32Array()
	var lt := PackedFloat32Array()
	var lh := PackedFloat32Array()
	var lbio := PackedInt32Array()
	var lcave := PackedInt32Array()
	var lp_t := PackedFloat64Array()      # terrain target
	var lp_s := PackedFloat64Array()      # density slope
	var lp_a := PackedFloat64Array()      # 3D noise strength
	var D := PackedFloat64Array()         # coarse density grid
	var top := PackedInt32Array()         # per column: highest solid y
	var prelim := PackedInt32Array()      # ... before caves
	var biome := PackedInt32Array()       # per column biome
	var cave_biome := PackedInt32Array()
	var ent := PackedByteArray()          # 1 where caves may open onto the surface
	var carved := PackedInt32Array()      # indices of cave air cells (for cave decoration)
	var y_hi := 0                         # highest y written
	var n_slice := 0
	var max_top := 0
	var min_top := 0
	var any_mountain := false


## Biome of a column inside the chunk or its 8-block margin: the nearest lattice point, jittered so borders aren't ruler-straight.
func _col_biome(c: Ctx, x: int, z: int) -> int:
	var h := _h2(x, z, 977)
	var jx := ((h >> 3) & 1) - ((h >> 4) & 1)
	var jz := ((h >> 5) & 1) - ((h >> 6) & 1)
	var gx := ((x + 2 + jx) >> 2) - (c.x0 >> 2) + 2
	var gz := ((z + 2 + jz) >> 2) - (c.z0 >> 2) + 2
	return c.lbio[gx * LAT + gz]


func _lattice(c: Ctx) -> void:
	var n := LAT * LAT
	c.lc.resize(n)
	c.le.resize(n)
	c.lw.resize(n)
	c.lt.resize(n)
	c.lh.resize(n)
	c.lbio.resize(n)
	c.lcave.resize(n)
	c.lp_t.resize(n)
	c.lp_s.resize(n)
	c.lp_a.resize(n)
	for i in LAT:
		var wx := c.x0 + (i - 2) * 4
		for j in LAT:
			var wz := c.z0 + (j - 2) * 4
			var k := i * LAT + j
			var cc := _cont(wx, wz)
			var ee := _eros(wx, wz)
			var ww := _weird(wx, wz)
			var tt := _temp(wx, wz)
			var hh := _humid(wx, wz)
			c.lc[k] = cc
			c.le[k] = ee
			c.lw[k] = ww
			c.lt[k] = tt
			c.lh[k] = hh
			c.lbio[k] = GenBiomes.pick(cc, ee, ww, tt, hh)
			c.lcave[k] = GenBiomes.pick_cave(cc, ee, tt, hh)
			var p := _params(wx, wz, cc, ee, ww)
			c.lp_t[k] = p.x
			c.lp_s[k] = p.y
			c.lp_a[k] = p.z
	c.biome.resize(256)
	c.cave_biome.resize(256)
	c.ent.resize(256)
	for col in 256:
		var x := c.x0 + (col & 15)
		var z := c.z0 + (col >> 4)
		var b := _col_biome(c, x, z)
		c.biome[col] = b
		if GenBiomes.is_mountain(b):
			c.any_mountain = true
		var gx := (((x + 2) >> 2) - (c.x0 >> 2) + 2)
		var gz := (((z + 2) >> 2) - (c.z0 >> 2) + 2)
		c.cave_biome[col] = c.lcave[gx * LAT + gz]
		c.ent[col] = 1 if _n_ent.get_noise_2d(x, z) > ENTRANCE_T else 0
	# temperature / rainfall per column for the grass tint, blended between lattice points
	var cl := PackedFloat32Array()
	cl.resize(512)
	for col in 256:
		var lx := col & 15
		var lz := col >> 4
		var i0 := (lx >> 2) + 2
		var j0 := (lz >> 2) + 2
		var fx := (lx & 3) * 0.25
		var fz := (lz & 3) * 0.25
		var b00 := c.lbio[i0 * LAT + j0]
		var b10 := c.lbio[(i0 + 1) * LAT + j0]
		var b01 := c.lbio[i0 * LAT + j0 + 1]
		var b11 := c.lbio[(i0 + 1) * LAT + j0 + 1]
		cl[col * 2] = _bilerp(_bio.temperature[b00], _bio.temperature[b10], _bio.temperature[b01], _bio.temperature[b11], fx, fz)
		cl[col * 2 + 1] = _bilerp(_bio.downfall[b00], _bio.downfall[b10], _bio.downfall[b01], _bio.downfall[b11], fx, fz)
	_mutex.lock()
	_climate_cache[Vector2i(c.x0 >> 4, c.z0 >> 4)] = cl
	_mutex.unlock()


# --- terrain ---------------------------------------------------------------------------------------------------------

func _terrain(c: Ctx) -> void:
	var D := PackedFloat64Array()
	D.resize(GRID * GRID * GY)
	for i in GRID:
		for j in GRID:
			var lk := (i + 2) * LAT + (j + 2)
			var t := c.lp_t[lk]
			var s := c.lp_s[lk]
			var a := c.lp_a[lk]
			var px := c.x0 + i * 4
			var pz := c.z0 + j * 4
			var o := (i * GRID + j) * GY
			for k in GY:
				var y := MIN_Y + k * 4
				var v := (t - y) * s
				if v > a or v < -a:
					D[o + k] = v
				else:
					D[o + k] = v + _n_rough.get_noise_3d(px, y, pz) * a
	c.D = D
	# per 4x4 column of cells: how many cells from the bottom are solid, and from which cell up everything is air
	var solid_cells := PackedInt32Array()
	solid_cells.resize(16)
	var air_start := PackedInt32Array()
	air_start.resize(16)
	var max_air := 0
	for a in 4:
		for b in 4:
			var o00 := (a * GRID + b) * GY
			var o10 := ((a + 1) * GRID + b) * GY
			var o01 := (a * GRID + b + 1) * GY
			var o11 := ((a + 1) * GRID + b + 1) * GY
			var k := 0
			while k < GY - 1:
				if D[o00 + k] > 0.0 and D[o00 + k + 1] > 0.0 and D[o10 + k] > 0.0 and D[o10 + k + 1] > 0.0 \
						and D[o01 + k] > 0.0 and D[o01 + k + 1] > 0.0 and D[o11 + k] > 0.0 and D[o11 + k + 1] > 0.0:
					k += 1
				else:
					break
			var ka := GY - 1
			while ka > k:
				var kk := ka - 1
				if D[o00 + kk] <= 0.0 and D[o00 + kk + 1] <= 0.0 and D[o10 + kk] <= 0.0 and D[o10 + kk + 1] <= 0.0 \
						and D[o01 + kk] <= 0.0 and D[o01 + kk + 1] <= 0.0 and D[o11 + kk] <= 0.0 and D[o11 + kk + 1] <= 0.0:
					ka -= 1
				else:
					break
			solid_cells[a * 4 + b] = k
			air_start[a * 4 + b] = ka
			max_air = maxi(max_air, ka)
	var si_terrain := maxi(0, (max_air * 4 - 1) >> 4)
	var n_slice := (si_terrain + 1) * 4096
	var V := _base_column.slice(0, n_slice)
	var k_end := (si_terrain + 1) * 4
	for a in 4:
		for b in 4:
			var ci := a * 4 + b
			var o00 := (a * GRID + b) * GY
			var o10 := ((a + 1) * GRID + b) * GY
			var o01 := (a * GRID + b + 1) * GY
			var o11 := ((a + 1) * GRID + b + 1) * GY
			for k in range(solid_cells[ci], air_start[ci]):
				var a0 := D[o00 + k]
				var a1 := D[o00 + k + 1]
				var b0 := D[o10 + k]
				var b1 := D[o10 + k + 1]
				var c0 := D[o01 + k]
				var c1 := D[o01 + k + 1]
				var d0 := D[o11 + k]
				var d1 := D[o11 + k + 1]
				var mn := minf(minf(minf(a0, a1), minf(b0, b1)), minf(minf(c0, c1), minf(d0, d1)))
				if mn > 0.0:
					continue
				var mx := maxf(maxf(maxf(a0, a1), maxf(b0, b1)), maxf(maxf(c0, c1), maxf(d0, d1)))
				if mx <= 0.0:
					_clear_cell(V, a, b, k)
				else:
					_mixed_cell(V, a, b, k, a0, a1, b0, b1, c0, c1, d0, d1)
			for k in range(air_start[ci], k_end):
				_clear_cell(V, a, b, k)
	V.resize(HEIGHT * 256)
	c.V = V
	c.n_slice = n_slice
	# highest solid voxel per column
	c.top.resize(256)
	c.prelim.resize(256)
	var hi := MIN_Y
	var lo := TOP_Y
	for ci in 16:
		var a := ci >> 2
		var b := ci & 3
		var ka := air_start[ci]
		for dz in 4:
			for dx in 4:
				var col := ((b * 4 + dz) << 4) | (a * 4 + dx)
				var yy := ka * 4 - 1
				var idx := (yy << 8) | col
				while yy > 0 and V[idx] == 0:
					yy -= 1
					idx -= 256
				var y := MIN_Y + maxi(yy, 0)
				c.top[col] = y
				c.prelim[col] = y
				hi = maxi(hi, y)
				lo = mini(lo, y)
	c.max_top = hi
	c.min_top = lo
	c.y_hi = hi


func _clear_cell(V: PackedInt32Array, a: int, b: int, k: int) -> void:
	var lx0 := a * 4
	var lz0 := b * 4
	var yy0 := k * 4
	for dy in 4:
		for dz in 4:
			var row := ((yy0 + dy) << 8) | ((lz0 + dz) << 4) | lx0
			V[row] = 0
			V[row + 1] = 0
			V[row + 2] = 0
			V[row + 3] = 0


func _mixed_cell(V: PackedInt32Array, a: int, b: int, k: int, a0: float, a1: float, b0: float, b1: float, c0: float, c1: float, d0: float, d1: float) -> void:
	var lx0 := a * 4
	var lz0 := b * 4
	var yy0 := k * 4
	for dy in 4:
		var fy := dy * 0.25
		var pa := a0 + (a1 - a0) * fy
		var pb := b0 + (b1 - b0) * fy
		var pc := c0 + (c1 - c0) * fy
		var pd := d0 + (d1 - d0) * fy
		for dz in 4:
			var fz := dz * 0.25
			var q0 := pa + (pc - pa) * fz
			var q1 := pb + (pd - pb) * fz
			var step := (q1 - q0) * 0.25
			var row := ((yy0 + dy) << 8) | ((lz0 + dz) << 4) | lx0
			if q0 <= 0.0:
				V[row] = 0
			if q0 + step <= 0.0:
				V[row + 1] = 0
			if q0 + step * 2.0 <= 0.0:
				V[row + 2] = 0
			if q0 + step * 3.0 <= 0.0:
				V[row + 3] = 0


# --- caves ---------------------------------------------------------------------------------------------------------------

func _caves(c: Ctx) -> void:
	var kmax := mini(GY - 2, ((c.max_top - MIN_Y) >> 2) + 1)
	if kmax < 2:
		return
	var n := GRID * GRID * GY
	var ch := PackedFloat32Array()
	var s1 := PackedFloat32Array()
	var s2 := PackedFloat32Array()
	var fl := PackedFloat32Array()
	var thk := PackedFloat32Array()
	ch.resize(n)
	s1.resize(n)
	s2.resize(n)
	fl.resize(n)
	thk.resize(GRID * GRID)
	var kfl := mini(kmax, (70 - MIN_Y) >> 2)
	for i in GRID:
		for j in GRID:
			var px := c.x0 + i * 4
			var pz := c.z0 + j * 4
			var o := (i * GRID + j) * GY
			thk[i * GRID + j] = _n_thick.get_noise_2d(px, pz) * 0.5 + 0.5
			for k in range(1, kmax + 1):
				var y := MIN_Y + k * 4
				ch[o + k] = _n_cheese.get_noise_3d(px, y, pz)
				s1[o + k] = _n_sp1.get_noise_3d(px, y, pz)
				s2[o + k] = _n_sp2.get_noise_3d(px, y, pz)
				if k <= kfl:
					fl[o + k] = _n_flood.get_noise_3d(px, y, pz)
	var thr_max := CHEESE_T + 0.10
	var t_max := SPAG_T0 + SPAG_T1
	for a in 4:
		for b in 4:
			var ctop := MIN_Y
			for dz in 4:
				for dx in 4:
					ctop = maxi(ctop, c.top[((b * 4 + dz) << 4) | (a * 4 + dx)])
			var kc := mini(kmax, ((ctop - MIN_Y) >> 2))
			var o00 := (a * GRID + b) * GY
			var o10 := ((a + 1) * GRID + b) * GY
			var o01 := (a * GRID + b + 1) * GY
			var o11 := ((a + 1) * GRID + b + 1) * GY
			var tsp := SPAG_T0 + SPAG_T1 * (thk[a * GRID + b] + thk[(a + 1) * GRID + b] + thk[a * GRID + b + 1] + thk[(a + 1) * GRID + b + 1]) * 0.25
			for k in range(1, kc + 1):
				var c0 := ch[o00 + k]; var c1 := ch[o00 + k + 1]; var c2 := ch[o10 + k]; var c3 := ch[o10 + k + 1]
				var c4 := ch[o01 + k]; var c5 := ch[o01 + k + 1]; var c6 := ch[o11 + k]; var c7 := ch[o11 + k + 1]
				var flagged := minf(minf(minf(c0, c1), minf(c2, c3)), minf(minf(c4, c5), minf(c6, c7))) < thr_max
				if not flagged:
					var a0 := s1[o00 + k]; var a1 := s1[o00 + k + 1]; var a2 := s1[o10 + k]; var a3 := s1[o10 + k + 1]
					var a4 := s1[o01 + k]; var a5 := s1[o01 + k + 1]; var a6 := s1[o11 + k]; var a7 := s1[o11 + k + 1]
					if minf(minf(minf(a0, a1), minf(a2, a3)), minf(minf(a4, a5), minf(a6, a7))) < t_max \
							and maxf(maxf(maxf(a0, a1), maxf(a2, a3)), maxf(maxf(a4, a5), maxf(a6, a7))) > -t_max:
						var b0 := s2[o00 + k]; var b1 := s2[o00 + k + 1]; var b2 := s2[o10 + k]; var b3 := s2[o10 + k + 1]
						var b4 := s2[o01 + k]; var b5 := s2[o01 + k + 1]; var b6 := s2[o11 + k]; var b7 := s2[o11 + k + 1]
						flagged = minf(minf(minf(b0, b1), minf(b2, b3)), minf(minf(b4, b5), minf(b6, b7))) < t_max \
								and maxf(maxf(maxf(b0, b1), maxf(b2, b3)), maxf(maxf(b4, b5), maxf(b6, b7))) > -t_max
				if flagged:
					_carve_cell(c, ch, s1, s2, fl, a, b, k, o00, o10, o01, o11, tsp, kfl)


func _carve_cell(c: Ctx, ch: PackedFloat32Array, s1: PackedFloat32Array, s2: PackedFloat32Array, fl: PackedFloat32Array,
		a: int, b: int, k: int, o00: int, o10: int, o01: int, o11: int, tsp: float, kfl: int) -> void:
	var V := c.V
	var ca0 := ch[o00 + k]; var ca1 := ch[o00 + k + 1]; var cb0 := ch[o10 + k]; var cb1 := ch[o10 + k + 1]
	var cc0 := ch[o01 + k]; var cc1 := ch[o01 + k + 1]; var cd0 := ch[o11 + k]; var cd1 := ch[o11 + k + 1]
	var sa0 := s1[o00 + k]; var sa1 := s1[o00 + k + 1]; var sb0 := s1[o10 + k]; var sb1 := s1[o10 + k + 1]
	var sc0 := s1[o01 + k]; var sc1 := s1[o01 + k + 1]; var sd0 := s1[o11 + k]; var sd1 := s1[o11 + k + 1]
	var ta0 := s2[o00 + k]; var ta1 := s2[o00 + k + 1]; var tb0 := s2[o10 + k]; var tb1 := s2[o10 + k + 1]
	var tc0 := s2[o01 + k]; var tc1 := s2[o01 + k + 1]; var td0 := s2[o11 + k]; var td1 := s2[o11 + k + 1]
	var flc := fl[o00 + k] if k <= kfl else 0.0
	var lvl := -50 + (_h2((c.x0 + a * 4) >> 5, (c.z0 + b * 4) >> 5, 51) % 20) * 5
	var inv_ramp := 1.0 / CAVE_RAMP
	for dy in 4:
		var yy := k * 4 + dy
		if yy < 5:
			continue
		var y := MIN_Y + yy
		var fy := dy * 0.25
		var thr := CHEESE_T + 0.10 * clampf(-y / 64.0, 0.0, 1.0)
		var pa := ca0 + (ca1 - ca0) * fy; var pb := cb0 + (cb1 - cb0) * fy
		var pc := cc0 + (cc1 - cc0) * fy; var pd := cd0 + (cd1 - cd0) * fy
		var qa := sa0 + (sa1 - sa0) * fy; var qb := sb0 + (sb1 - sb0) * fy
		var qc := sc0 + (sc1 - sc0) * fy; var qd := sd0 + (sd1 - sd0) * fy
		var ra := ta0 + (ta1 - ta0) * fy; var rb := tb0 + (tb1 - tb0) * fy
		var rc := tc0 + (tc1 - tc0) * fy; var rd := td0 + (td1 - td0) * fy
		var fluid := 0
		if y <= LAVA_Y:
			fluid = _pal[B.LAVA] if flc > -0.45 else 0
		elif flc > 0.3 and y <= lvl:
			fluid = _pal[B.WATER]
		for dz in 4:
			var fz := dz * 0.25
			var lz := b * 4 + dz
			var h0 := pa + (pc - pa) * fz; var h1 := pb + (pd - pb) * fz
			var u0 := qa + (qc - qa) * fz; var u1 := qb + (qd - qb) * fz
			var w0 := ra + (rc - ra) * fz; var w1 := rb + (rd - rb) * fz
			for dx in 4:
				var fx := dx * 0.25
				var col := (lz << 4) | (a * 4 + dx)
				var td := c.top[col] - y
				var mind := 0 if c.ent[col] == 1 else CAVE_MIN_DEPTH
				if td <= mind:
					continue
				var taper := minf(1.0, (td - mind) * inv_ramp)
				var carve := (h0 + (h1 - h0) * fx) < thr - 0.30 * (1.0 - taper)
				if not carve:
					var te := tsp * taper
					carve = absf(u0 + (u1 - u0) * fx) < te and absf(w0 + (w1 - w0) * fx) < te
				if carve:
					var idx := (yy << 8) | col
					if (V[idx] & ID_MASK) != 0:
						V[idx] = fluid
						if fluid == 0:
							c.carved.append(idx)


# --- ravines ---------------------------------------------------------------------------------------------------------------

func _ravine_noise(x: int, z: int) -> float:
	return absf(_n_rv.get_noise_2d(x + _n_rvw.get_noise_2d(x, z) * 28.0, z + _n_rvw.get_noise_2d(z, x) * 28.0))


func _ravines(c: Ctx) -> void:
	var gate_max := -1.0
	for p in [Vector2i(0, 0), Vector2i(15, 0), Vector2i(0, 15), Vector2i(15, 15), Vector2i(8, 8)]:
		gate_max = maxf(gate_max, _n_rvg.get_noise_2d(c.x0 + p.x, c.z0 + p.y) * 1.8)
	if gate_max < RAVINE_GATE - 0.15:
		return
	var V := c.V
	for col in 256:
		var x := c.x0 + (col & 15)
		var z := c.z0 + (col >> 4)
		if _n_rvg.get_noise_2d(x, z) * 1.8 < RAVINE_GATE:
			continue
		var rv := _ravine_noise(x, z)
		if rv >= RAVINE_W:
			continue
		var ptop := c.top[col]
		if ptop > 125 or ptop < 20:
			continue
		var floor_y := 12 + int((rv / RAVINE_W) * (ptop - 12))
		for y in range(maxi(floor_y, MIN_Y + 6), ptop + 1):
			V[((y - MIN_Y) << 8) | col] = 0


func _ravine_at(x: int, z: int) -> bool:
	return _n_rvg.get_noise_2d(x, z) * 1.8 >= RAVINE_GATE - 0.1 and _ravine_noise(x, z) < RAVINE_W * 1.6


# --- water ---------------------------------------------------------------------------------------------------------------

func _water(c: Ctx) -> void:
	var V := c.V
	var water: int = _pal[B.WATER]
	var any := false
	for col in 256:
		var yy := sea_level - MIN_Y
		var idx := (yy << 8) | col
		while yy >= 0 and V[idx] == 0:
			V[idx] = water
			yy -= 1
			idx -= 256
			any = true
	if any:
		c.y_hi = maxi(c.y_hi, sea_level)


# --- surface -------------------------------------------------------------------------------------------------------------

func _surface(c: Ctx) -> void:
	var V := c.V
	var pal := _pal
	var stone: int = pal[B.STONE]
	var deep: int = pal[B.DEEPSLATE]
	for col in 256:
		var lx := col & 15
		var lz := col >> 4
		var x := c.x0 + lx
		var z := c.z0 + lz
		var y := c.top[col]
		var idx := ((y - MIN_Y) << 8) | col
		while y > MIN_Y + 8 and (V[idx] & ID_MASK) == 0:
			y -= 1
			idx -= 256
		c.top[col] = y
		if y < c.prelim[col] - 9 or y >= TOP_Y - 1:
			continue
		var under := ((V[idx + 256] >> FLUID_SHIFT) & 0xF) != 0
		var biome := c.biome[col]
		var depth_t := 3 + int((_n_depth.get_noise_2d(x, z) + 1.0) * 1.5)
		var p := _n_patch.get_noise_2d(x, z)
		var p2 := _n_patch2.get_noise_2d(x, z)
		var gx := (lx >> 2) + 2
		var gz := (lz >> 2) + 2
		var steep := absf(c.lp_t[(gx + 1) * LAT + gz] - c.lp_t[(gx - 1) * LAT + gz]) + absf(c.lp_t[gx * LAT + gz + 1] - c.lp_t[gx * LAT + gz - 1]) > 14.0
		var top_b := B.GRASS_BLOCK
		var fill_b := B.DIRT
		var fill_n := depth_t
		var under_b := B.AIR
		var under_n := 0
		var keep := false   # leave the stone as it is
		if under:
			match biome:
				Bm.WARM_OCEAN, Bm.LUKEWARM_OCEAN, Bm.DEEP_LUKEWARM_OCEAN:
					top_b = B.SAND if p > -0.5 else B.GRAVEL
				Bm.MANGROVE_SWAMP:
					top_b = B.MUD
				Bm.SWAMP:
					top_b = B.CLAY if p > 0.4 else B.DIRT
				Bm.MUSHROOM_FIELDS:
					top_b = B.MYCELIUM
				Bm.RIVER, Bm.FROZEN_RIVER, Bm.BEACH, Bm.SNOWY_BEACH:
					top_b = B.GRAVEL if p < -0.15 else (B.CLAY if p > 0.45 else B.SAND)
				_:
					if GenBiomes.is_ocean(biome):
						if y < sea_level - 24:
							top_b = B.GRAVEL if p < 0.0 else B.DIRT
						else:
							top_b = B.GRAVEL if p < -0.2 else (B.CLAY if p > 0.45 else B.SAND)
					else:
						top_b = B.GRAVEL if p < -0.3 else (B.CLAY if p > 0.4 else B.DIRT)
			fill_b = top_b
			if top_b == B.CLAY:
				fill_b = B.DIRT
		else:
			match biome:
				Bm.DESERT:
					top_b = B.SAND
					fill_b = B.SAND
					under_b = B.SANDSTONE
					under_n = 4
				Bm.BEACH, Bm.SNOWY_BEACH:
					top_b = B.SAND
					fill_b = B.SAND
					under_b = B.SANDSTONE
					under_n = 3
				Bm.BADLANDS, Bm.ERODED_BADLANDS, Bm.WOODED_BADLANDS:
					if biome == Bm.WOODED_BADLANDS and y > 74 and p > 0.1:
						top_b = B.GRASS_BLOCK
						fill_b = B.COARSE_DIRT if p > 0.4 else B.DIRT
					elif y < sea_level + 8:
						top_b = B.RED_SAND
						fill_b = B.RED_SANDSTONE
						fill_n = 3
					else:
						top_b = -1   # banded terracotta
						fill_n = 9
				Bm.SAVANNA, Bm.SAVANNA_PLATEAU, Bm.WINDSWEPT_SAVANNA:
					if p2 > 0.3:
						top_b = B.COARSE_DIRT
				Bm.OLD_GROWTH_PINE_TAIGA, Bm.OLD_GROWTH_SPRUCE_TAIGA:
					if p > -0.25:
						top_b = B.PODZOL
					elif p < -0.55:
						top_b = B.COARSE_DIRT
				Bm.BAMBOO_JUNGLE:
					if p > 0.2:
						top_b = B.PODZOL
				Bm.MUSHROOM_FIELDS:
					top_b = B.MYCELIUM
				Bm.MANGROVE_SWAMP:
					top_b = B.MUD
					fill_b = B.MUD
				Bm.ICE_SPIKES:
					top_b = B.SNOW_BLOCK
				Bm.GROVE:
					top_b = B.POWDER_SNOW if p > 0.55 else B.SNOW_BLOCK
				Bm.SNOWY_SLOPES:
					top_b = B.SNOW_BLOCK
					keep = true
					fill_n = 0
				Bm.FROZEN_PEAKS:
					if steep:
						keep = true
					else:
						top_b = B.PACKED_ICE if p > 0.45 else B.SNOW_BLOCK
						fill_b = B.PACKED_ICE if p > 0.3 else B.STONE
						fill_n = 2
				Bm.JAGGED_PEAKS:
					if steep:
						keep = true
					else:
						top_b = B.SNOW_BLOCK
						fill_b = B.STONE
						fill_n = 1
				Bm.STONY_PEAKS:
					top_b = B.CALCITE if p > 0.5 else B.STONE
					keep = true
				Bm.STONY_SHORE:
					top_b = B.GRAVEL if p < -0.3 else B.STONE
					keep = top_b == B.STONE
				Bm.WINDSWEPT_HILLS, Bm.WINDSWEPT_FOREST, Bm.WINDSWEPT_GRAVELLY_HILLS:
					if y > 112 or p > 0.25 or steep:
						top_b = B.GRAVEL if (biome == Bm.WINDSWEPT_GRAVELLY_HILLS and p < 0.1) else B.STONE
						keep = top_b == B.STONE
		if keep and top_b != B.SNOW_BLOCK and top_b != B.CALCITE:
			continue
		var top_cell: int = stone
		if top_b == -1:
			top_cell = pal[_bands[(y + 192 * 4) % 192]]
		elif top_b != B.STONE:
			top_cell = pal[top_b]
		if top_cell == 0:
			top_cell = stone
		var cur := V[idx]
		if cur == stone or cur == deep:
			V[idx] = top_cell
		var n := 1
		while n <= fill_n + under_n:
			var i2 := idx - n * 256
			if i2 < 0:
				break
			var c2 := V[i2]
			if c2 != stone and c2 != deep:
				break
			var fc: int
			if n <= fill_n:
				fc = pal[_bands[(y - n + 192 * 4) % 192]] if top_b == -1 else pal[fill_b]
			else:
				fc = pal[under_b]
			if fc != 0:
				V[i2] = fc
			n += 1


# --- bedrock and the stone/deepslate blend ---------------------------------------------------------------------------

func _bottom(c: Ctx) -> void:
	var V := c.V
	var bed: int = _pal[B.BEDROCK]
	var stone: int = _pal[B.STONE]
	var deep: int = _pal[B.DEEPSLATE]
	for col in 256:
		var x := c.x0 + (col & 15)
		var z := c.z0 + (col >> 4)
		V[col] = bed
		for yy in range(1, 5):
			if (_h3(x, yy, z, 61) % 5) >= yy:
				V[(yy << 8) | col] = bed
		if stone != deep:
			for yy in range(-8 - MIN_Y, 0 - MIN_Y):
				var idx := (yy << 8) | col
				if V[idx] == deep and (_h3(x, yy, z, 62) % 8) < (yy + MIN_Y + 8):
					V[idx] = stone


# --- ores and stone blobs -----------------------------------------------------------------------------------------------
# [stone block, deepslate block, tries per chunk, y min, y max, 0 = uniform / 1 = triangle, vein size, % discarded when
#  touching air, 0 = anywhere / 1 = mountain biomes only / 2 = badlands only, % chance a try happens at all]
const ORES := [
	[B.COAL_ORE, B.DEEPSLATE_COAL_ORE, 30, 136, 320, 0, 17, 50, 0, 100],
	[B.COAL_ORE, B.DEEPSLATE_COAL_ORE, 20, 0, 192, 0, 17, 50, 0, 100],
	[B.IRON_ORE, B.DEEPSLATE_IRON_ORE, 90, 80, 384, 1, 9, 0, 0, 100],
	[B.IRON_ORE, B.DEEPSLATE_IRON_ORE, 10, -24, 56, 1, 9, 0, 0, 100],
	[B.IRON_ORE, B.DEEPSLATE_IRON_ORE, 10, -64, 72, 0, 4, 0, 0, 100],
	[B.GOLD_ORE, B.DEEPSLATE_GOLD_ORE, 4, -64, 32, 1, 9, 50, 0, 100],
	[B.GOLD_ORE, B.DEEPSLATE_GOLD_ORE, 1, -64, -48, 0, 9, 50, 0, 50],
	[B.GOLD_ORE, B.DEEPSLATE_GOLD_ORE, 50, 32, 256, 0, 9, 50, 2, 100],
	[B.REDSTONE_ORE, B.DEEPSLATE_REDSTONE_ORE, 4, -64, 15, 0, 8, 0, 0, 100],
	[B.REDSTONE_ORE, B.DEEPSLATE_REDSTONE_ORE, 8, -96, 32, 1, 8, 0, 0, 100],
	[B.DIAMOND_ORE, B.DEEPSLATE_DIAMOND_ORE, 7, -144, 16, 1, 4, 50, 0, 100],
	[B.DIAMOND_ORE, B.DEEPSLATE_DIAMOND_ORE, 1, -144, 16, 1, 12, 70, 0, 11],
	[B.DIAMOND_ORE, B.DEEPSLATE_DIAMOND_ORE, 4, -144, 16, 1, 8, 100, 0, 100],
	[B.LAPIS_ORE, B.DEEPSLATE_LAPIS_ORE, 2, -32, 32, 1, 7, 100, 0, 100],
	[B.LAPIS_ORE, B.DEEPSLATE_LAPIS_ORE, 4, -64, 64, 0, 7, 100, 0, 100],
	[B.COPPER_ORE, B.DEEPSLATE_COPPER_ORE, 16, -16, 112, 1, 10, 0, 0, 100],
	[B.EMERALD_ORE, B.DEEPSLATE_EMERALD_ORE, 100, -16, 480, 1, 3, 0, 1, 100],
	[B.INFESTED_STONE, B.INFESTED_DEEPSLATE, 14, -64, 63, 0, 9, 0, 1, 100],
	[B.DIRT, B.DIRT, 7, 0, 160, 0, 33, 0, 0, 100],
	[B.GRAVEL, B.GRAVEL, 14, -64, 320, 0, 33, 0, 0, 100],
	[B.GRANITE, B.GRANITE, 1, 64, 128, 0, 64, 0, 0, 17],
	[B.GRANITE, B.GRANITE, 2, 0, 60, 0, 64, 0, 0, 100],
	[B.DIORITE, B.DIORITE, 1, 64, 128, 0, 64, 0, 0, 17],
	[B.DIORITE, B.DIORITE, 2, 0, 60, 0, 64, 0, 0, 100],
	[B.ANDESITE, B.ANDESITE, 1, 64, 128, 0, 64, 0, 0, 17],
	[B.ANDESITE, B.ANDESITE, 2, 0, 60, 0, 64, 0, 0, 100],
	[B.TUFF, B.TUFF, 2, -64, 0, 0, 64, 0, 0, 100],
]


func _ores(c: Ctx) -> void:
	var V := c.V
	var cx := c.x0 >> 4
	var cz := c.z0 >> 4
	var y_cap := c.max_top + 2
	var deep_rid: int = _rid[B.DEEPSLATE]
	var rep_n := _flags.size()
	for e in ORES.size():
		var o: Array = ORES[e]
		var y0: int = o[3]
		if y0 > y_cap or (o[8] == 1 and not c.any_mountain):
			continue
		var y1: int = mini(o[4], y_cap)
		var span := y1 - y0 + 1
		var sc: int = _pal[o[0]]
		var dc: int = _pal[o[1]]
		if sc == 0:
			continue
		if dc == 0:
			dc = sc
		var tries: int = o[2]
		var tri: int = o[5]
		var size: int = o[6]
		var disc: int = o[7]
		var mask: int = o[8]
		var chance: int = o[9]
		var list: Array = _blobs[size]
		var rad := 4 if size <= 10 else (5 if size <= 20 else (8 if size <= 33 else 11))
		var full_span: int = o[4] - y0 + 1
		for dcx in range(-1, 2):
			for dcz in range(-1, 2):
				var ncx := cx + dcx
				var ncz := cz + dcz
				for t in tries:
					var h := _h3(ncx, ncz, e * 977 + t, 31)
					if chance < 100 and h % 100 >= chance:
						continue
					var y: int
					if tri == 1:
						y = y0 + (((h >> 8) & 0xFFF) % full_span + ((h >> 20) & 0xFFF) % full_span) / 2
					else:
						y = y0 + ((h >> 8) & 0xFFFFF) % full_span
					if y > y1 or y <= MIN_Y:
						continue
					var h2 := _h3(ncx, ncz, e * 977 + t, 32)
					var ox := ncx * 16 + (h2 & 15)
					var oz := ncz * 16 + ((h2 >> 4) & 15)
					if ox + rad < c.x0 or ox - rad > c.x0 + 15 or oz + rad < c.z0 or oz - rad > c.z0 + 15:
						continue
					var tmpl: PackedInt32Array = list[(h2 >> 8) % list.size()]
					for q in tmpl:
						var wx := ox + (q & 63) - 16
						var wz := oz + ((q >> 12) & 63) - 16
						var lx := wx - c.x0
						var lz := wz - c.z0
						if (lx | lz) & ~15 != 0:
							continue
						var wy := y + ((q >> 6) & 63) - 16
						var yy := wy - MIN_Y
						if yy < 1 or yy >= HEIGHT - 1:
							continue
						var idx := (yy << 8) | (lz << 4) | lx
						var rid := V[idx] & ID_MASK
						if rid == 0 or rid >= rep_n or (_flags[rid] & F_ORE_REPL) == 0:
							continue
						if mask == 1 and not GenBiomes.is_mountain(c.biome[(lz << 4) | lx]):
							continue
						if mask == 2 and not (c.biome[(lz << 4) | lx] in [Bm.BADLANDS, Bm.ERODED_BADLANDS, Bm.WOODED_BADLANDS]):
							continue
						if disc > 0:
							var exposed := (V[idx + 256] & ID_MASK) == 0 or (V[idx - 256] & ID_MASK) == 0
							if not exposed and lx > 0 and lx < 15 and lz > 0 and lz < 15:
								exposed = (V[idx + 1] & ID_MASK) == 0 or (V[idx - 1] & ID_MASK) == 0 or (V[idx + 16] & ID_MASK) == 0 or (V[idx - 16] & ID_MASK) == 0
							if exposed and (_h3(wx, wy, wz, 35) % 100) < disc:
								continue
						V[idx] = dc if rid == deep_rid else sc


# --- cave decoration ---------------------------------------------------------------------------------------------------------

func _flags_of(cell: int) -> int:
	var r := cell & ID_MASK
	return _flags[r] if r < _flags.size() else 0


func _put(V: PackedInt32Array, idx: int, b: int) -> void:
	var cell: int = _pal[b]
	if cell != 0:
		V[idx] = cell


func _cave_decor(c: Ctx) -> void:
	if c.carved.is_empty():
		return
	var V := c.V
	for idx in c.carved:
		var col := idx & 255
		var cb := c.cave_biome[col]
		if cb == Cave.NONE or V[idx] != 0:
			continue
		var yy := idx >> 8
		if yy < 6 or yy >= HEIGHT - 8:
			continue
		var y := MIN_Y + yy
		var td := c.top[col] - y
		var floor_ok := (_flags_of(V[idx - 256]) & F_ORE_REPL) != 0
		var ceil_ok := (_flags_of(V[idx + 256]) & F_ORE_REPL) != 0
		if not floor_ok and not ceil_ok:
			continue
		var h := _h3(c.x0 + (col & 15), y, c.z0 + (col >> 4), 71)
		var r := h % 100
		var r2 := (h >> 8) % 100
		var r3 := (h >> 16) % 4
		if cb == Cave.LUSH and y >= -10 and y <= 56 and td >= 8:
			if floor_ok:
				if r < 55:
					_put(V, idx - 256, B.MOSS_BLOCK)
					if r2 < 40:
						_put(V, idx, B.MOSS_CARPET)
					elif r2 < 43:
						_put(V, idx, B.AZALEA)
					elif r2 < 45:
						_put(V, idx, B.FLOWERING_AZALEA)
					elif r2 < 52:
						_put(V, idx, B.SHORT_GRASS)
			if ceil_ok and V[idx] == 0:
				if r < 30:
					_put(V, idx + 256, B.MOSS_BLOCK)
				if r2 < 6:
					var n := 2 + r3
					for i in n:
						var j := idx - i * 256
						if V[j] != 0:
							break
						_put(V, j, B.CAVE_VINES if i == n - 1 else B.CAVE_VINES_PLANT)
				elif r2 < 9:
					_put(V, idx, B.SPORE_BLOSSOM)
				elif r2 < 12:
					_put(V, idx, B.HANGING_ROOTS)
		elif cb == Cave.DRIPSTONE and y <= 56 and td >= 8:
			if floor_ok:
				if r < 35:
					_put(V, idx - 256, B.DRIPSTONE_BLOCK)
				if r2 < 9:
					for i in 1 + r3:
						var j := idx + i * 256
						if V[j] != 0:
							break
						_put(V, j, B.POINTED_DRIPSTONE)
			if ceil_ok and V[idx] == 0:
				if r < 25:
					_put(V, idx + 256, B.DRIPSTONE_BLOCK)
				if r2 < 9:
					for i in 1 + r3:
						var j := idx - i * 256
						if V[j] != 0:
							break
						_put(V, j, B.POINTED_DRIPSTONE)
						V[j] = Cell.with_orientation(V[j], _orient_flip)
		elif cb == Cave.DEEP_DARK and y < -22:
			if floor_ok:
				if r < 55:
					_put(V, idx - 256, B.SCULK)
					if r2 < 2:
						_put(V, idx, B.SCULK_SENSOR)
					elif r2 < 3:
						_put(V, idx, B.SCULK_CATALYST)
					elif r2 < 4 and r3 == 0:
						_put(V, idx, B.SCULK_SHRIEKER)
			if ceil_ok and r < 30:
				_put(V, idx + 256, B.SCULK)


# --- vegetation tables -------------------------------------------------------------------------------------------------------
const FLOWER := -2        # marker: a small flower chosen by patch
const TALL_FLOWER := -3   # marker: a two-block flower chosen by patch

func _build_tables() -> void:
	var T := GenTrees.T
	_veg.resize(Bm.size())
	_tree_spec.resize(Bm.size())
	for b in Bm.size():
		_veg[b] = PackedInt32Array()
		_tree_spec[b] = PackedInt32Array()
	var v := func(biome: int, pairs: Array) -> void:
		_veg[biome] = PackedInt32Array(pairs)
	var t := func(biome: int, spec: Array) -> void:
		_tree_spec[biome] = PackedInt32Array(spec)
	v.call(Bm.PLAINS, [200, B.SHORT_GRASS, 60, B.TALL_GRASS, 30, FLOWER, 2, B.PUMPKIN])
	v.call(Bm.SUNFLOWER_PLAINS, [180, B.SHORT_GRASS, 50, B.TALL_GRASS, 25, FLOWER, 40, B.SUNFLOWER])
	v.call(Bm.FOREST, [130, B.SHORT_GRASS, 18, FLOWER, 8, TALL_FLOWER, 3, B.BROWN_MUSHROOM, 3, B.RED_MUSHROOM])
	v.call(Bm.FLOWER_FOREST, [60, B.SHORT_GRASS, 250, FLOWER, 40, TALL_FLOWER])
	v.call(Bm.BIRCH_FOREST, [110, B.SHORT_GRASS, 10, FLOWER])
	v.call(Bm.OLD_GROWTH_BIRCH_FOREST, [110, B.SHORT_GRASS, 10, FLOWER])
	v.call(Bm.DARK_FOREST, [90, B.SHORT_GRASS, 8, B.BROWN_MUSHROOM, 8, B.RED_MUSHROOM, 5, TALL_FLOWER])
	v.call(Bm.PALE_GARDEN, [30, B.SHORT_GRASS])
	v.call(Bm.TAIGA, [100, B.SHORT_GRASS, 120, B.FERN, 25, B.LARGE_FERN, 10, B.SWEET_BERRY_BUSH, 3, B.BROWN_MUSHROOM, 3, B.RED_MUSHROOM])
	v.call(Bm.SNOWY_TAIGA, [50, B.SHORT_GRASS, 80, B.FERN, 6, B.SWEET_BERRY_BUSH])
	v.call(Bm.OLD_GROWTH_PINE_TAIGA, [60, B.SHORT_GRASS, 160, B.FERN, 40, B.LARGE_FERN, 8, B.BROWN_MUSHROOM, 8, B.RED_MUSHROOM, 6, B.SWEET_BERRY_BUSH])
	v.call(Bm.OLD_GROWTH_SPRUCE_TAIGA, [60, B.SHORT_GRASS, 160, B.FERN, 40, B.LARGE_FERN, 8, B.BROWN_MUSHROOM, 8, B.RED_MUSHROOM, 6, B.SWEET_BERRY_BUSH])
	v.call(Bm.JUNGLE, [160, B.SHORT_GRASS, 50, B.TALL_GRASS, 90, B.FERN, 40, B.LARGE_FERN, 12, B.MELON, 6, FLOWER])
	v.call(Bm.SPARSE_JUNGLE, [140, B.SHORT_GRASS, 40, B.TALL_GRASS, 60, B.FERN, 10, B.MELON])
	v.call(Bm.BAMBOO_JUNGLE, [100, B.SHORT_GRASS, 50, B.FERN, 12, B.MELON])
	for sb in [Bm.SAVANNA, Bm.SAVANNA_PLATEAU, Bm.WINDSWEPT_SAVANNA]:
		v.call(sb, [180, B.SHORT_GRASS, 90, B.TALL_GRASS, 4, FLOWER])
	v.call(Bm.DESERT, [14, B.DEAD_BUSH, 12, B.CACTUS])
	v.call(Bm.BADLANDS, [22, B.DEAD_BUSH, 5, B.CACTUS])
	v.call(Bm.ERODED_BADLANDS, [22, B.DEAD_BUSH, 5, B.CACTUS])
	v.call(Bm.WOODED_BADLANDS, [80, B.SHORT_GRASS, 10, B.DEAD_BUSH])
	v.call(Bm.SWAMP, [150, B.SHORT_GRASS, 40, B.TALL_GRASS, 14, B.BLUE_ORCHID, 6, B.BROWN_MUSHROOM, 6, B.RED_MUSHROOM])
	v.call(Bm.MEADOW, [140, B.SHORT_GRASS, 40, B.TALL_GRASS, 120, FLOWER])
	v.call(Bm.CHERRY_GROVE, [120, B.SHORT_GRASS, 25, B.TALL_GRASS, 50, B.PINK_PETALS, 60, FLOWER])
	v.call(Bm.GROVE, [60, B.SHORT_GRASS, 30, B.FERN])
	for wb in [Bm.WINDSWEPT_HILLS, Bm.WINDSWEPT_FOREST, Bm.WINDSWEPT_GRAVELLY_HILLS]:
		v.call(wb, [80, B.SHORT_GRASS])
	v.call(Bm.MUSHROOM_FIELDS, [20, B.BROWN_MUSHROOM, 20, B.RED_MUSHROOM])
	# trees: [permille per 3x3 cell, kind, weight, ...]
	t.call(Bm.PLAINS, [12, T.OAK, 100])
	t.call(Bm.SUNFLOWER_PLAINS, [12, T.OAK, 100])
	t.call(Bm.FOREST, [330, T.OAK, 60, T.BIRCH, 25, T.FANCY_OAK, 15])
	t.call(Bm.FLOWER_FOREST, [130, T.OAK, 45, T.BIRCH, 40, T.FANCY_OAK, 15])
	t.call(Bm.BIRCH_FOREST, [330, T.BIRCH, 85, T.TALL_BIRCH, 15])
	t.call(Bm.OLD_GROWTH_BIRCH_FOREST, [300, T.TALL_BIRCH, 80, T.BIRCH, 20])
	t.call(Bm.DARK_FOREST, [450, T.DARK_OAK, 78, T.OAK, 10, T.BIRCH, 5, T.FANCY_OAK, 2, T.RED_MUSHROOM, 2, T.BROWN_MUSHROOM, 3])
	t.call(Bm.PALE_GARDEN, [300, T.PALE_OAK, 100])
	t.call(Bm.TAIGA, [330, T.SPRUCE, 70, T.PINE, 30])
	t.call(Bm.SNOWY_TAIGA, [330, T.SPRUCE, 70, T.PINE, 30])
	t.call(Bm.OLD_GROWTH_PINE_TAIGA, [260, T.MEGA_PINE, 40, T.PINE, 30, T.SPRUCE, 30])
	t.call(Bm.OLD_GROWTH_SPRUCE_TAIGA, [260, T.MEGA_SPRUCE, 40, T.SPRUCE, 40, T.PINE, 20])
	t.call(Bm.JUNGLE, [600, T.JUNGLE, 50, T.MEGA_JUNGLE, 14, T.JUNGLE_BUSH, 26, T.FANCY_OAK, 10])
	t.call(Bm.SPARSE_JUNGLE, [110, T.JUNGLE, 50, T.MEGA_JUNGLE, 14, T.JUNGLE_BUSH, 26, T.FANCY_OAK, 10])
	t.call(Bm.BAMBOO_JUNGLE, [300, T.JUNGLE, 40, T.MEGA_JUNGLE, 10, T.JUNGLE_BUSH, 30, T.FANCY_OAK, 20])
	t.call(Bm.SAVANNA, [50, T.ACACIA, 85, T.OAK, 15])
	t.call(Bm.SAVANNA_PLATEAU, [60, T.ACACIA, 85, T.OAK, 15])
	t.call(Bm.WINDSWEPT_SAVANNA, [40, T.ACACIA, 85, T.OAK, 15])
	t.call(Bm.SWAMP, [130, T.SWAMP_OAK, 100])
	t.call(Bm.MANGROVE_SWAMP, [420, T.MANGROVE, 100])
	t.call(Bm.MEADOW, [6, T.OAK, 100])
	t.call(Bm.CHERRY_GROVE, [140, T.CHERRY, 100])
	t.call(Bm.GROVE, [300, T.SPRUCE, 70, T.PINE, 30])
	t.call(Bm.WINDSWEPT_HILLS, [40, T.SPRUCE, 70, T.OAK, 30])
	t.call(Bm.WINDSWEPT_FOREST, [240, T.SPRUCE, 85, T.OAK, 15])
	t.call(Bm.WOODED_BADLANDS, [110, T.OAK, 100])
	t.call(Bm.SNOWY_PLAINS, [5, T.SPRUCE, 100])
	t.call(Bm.MUSHROOM_FIELDS, [60, T.RED_MUSHROOM, 50, T.BROWN_MUSHROOM, 50])


# --- features: trees --------------------------------------------------------------------------------------------------------

func _top_at(c: Ctx, x: int, z: int) -> int:
	var gx := clampi((x >> 2) - (c.x0 >> 2) + 2, 0, LAT - 2)
	var gz := clampi((z >> 2) - (c.z0 >> 2) + 2, 0, LAT - 2)
	var k := gx * LAT + gz
	var k10 := k + LAT
	var k01 := k + 1
	var k11 := k + LAT + 1
	return _top_from(x, z, Vector3(c.lp_t[k], c.lp_s[k], c.lp_a[k]), Vector3(c.lp_t[k10], c.lp_s[k10], c.lp_a[k10]),
			Vector3(c.lp_t[k01], c.lp_s[k01], c.lp_a[k01]), Vector3(c.lp_t[k11], c.lp_s[k11], c.lp_a[k11]))


func _trees(c: Ctx) -> void:
	var T := GenTrees.T
	var cx_lo := floori((c.x0 - MARGIN) / 3.0)
	var cx_hi := floori((c.x0 + 16 + MARGIN - 1) / 3.0)
	var cz_lo := floori((c.z0 - MARGIN) / 3.0)
	var cz_hi := floori((c.z0 + 16 + MARGIN - 1) / 3.0)
	for ci in range(cx_lo, cx_hi + 1):
		for cj in range(cz_lo, cz_hi + 1):
			var h := _h2(ci, cj, 7001)
			var rx := ci * 3 + (h >> 4) % 3
			var rz := cj * 3 + (h >> 10) % 3
			if rx < c.x0 - MARGIN + 1 or rx >= c.x0 + 16 + MARGIN - 1 or rz < c.z0 - MARGIN + 1 or rz >= c.z0 + 16 + MARGIN - 1:
				continue
			var biome := _col_biome(c, rx, rz)
			var spec: PackedInt32Array = _tree_spec[biome]
			if spec.is_empty():
				continue
			var h2 := _h2(ci, cj, 7002)
			if h2 % 1000 >= spec[0]:
				continue
			var dn := (_n_veg.get_noise_2d(rx, rz) + 1.0) * 0.5
			if (h2 >> 12) % 100 >= int(100.0 * lerpf(0.35, 1.3, dn)):
				continue
			var rk := (h2 >> 20) % 100
			var kind := spec[1]
			var acc := 0
			for i in range(1, spec.size(), 2):
				acc += spec[i + 1]
				if rk < acc:
					kind = spec[i]
					break
			if _n_ent.get_noise_2d(rx, rz) > ENTRANCE_T - 0.12 or _ravine_at(rx, rz):
				continue
			var ry := _top_at(c, rx, rz)
			if kind == T.MANGROVE:
				if ry < sea_level - 3:
					continue
			elif ry <= sea_level:
				continue
			if biome in [Bm.WINDSWEPT_HILLS, Bm.WINDSWEPT_FOREST] and ry > 105:
				continue
			var stamps: Array = _tree_stamps[kind]
			var s: GenTrees.Stamp = stamps[(h2 >> 4) % stamps.size()]
			if s.big:
				var y2 := _top_at(c, rx + 1, rz)
				var y3 := _top_at(c, rx, rz + 1)
				var y4 := _top_at(c, rx + 1, rz + 1)
				if maxi(maxi(ry, y2), maxi(y3, y4)) - mini(mini(ry, y2), mini(y3, y4)) > 2:
					continue
			_stamp(c, s, rx, ry, rz)


func _stamp(c: Ctx, s: GenTrees.Stamp, rx: int, ry: int, rz: int) -> void:
	var V := c.V
	var cells := s.cells
	var nf := _flags.size()
	for p in range(0, cells.size(), 4):
		var lx := rx + cells[p] - c.x0
		var lz := rz + cells[p + 2] - c.z0
		if (lx | lz) & ~15 != 0:
			continue
		var y := ry + cells[p + 1]
		if y < MIN_Y or y > TOP_Y:
			continue
		var code := cells[p + 3]
		var b := code & 0xFFF
		var cell: int = _pal[b]
		if cell == 0:
			continue
		var idx := ((y - MIN_Y) << 8) | (lz << 4) | lx
		var cur := V[idx]
		var crid := cur & ID_MASK
		var cf := _flags[crid] if crid < nf else 0
		var brid: int = _rid[b]
		if brid < nf and (_flags[brid] & F_WOOD) != 0:
			if crid != 0 and (cf & (F_LEAF | F_PLANT)) == 0:
				continue
			var ax := code >> GenTrees.AXIS_SHIFT
			if ax == 1:
				cell = Cell.with_orientation(cell, _orient_x)
			elif ax == 2:
				cell = Cell.with_orientation(cell, _orient_z)
			if (b == B.MANGROVE_ROOTS or b == B.MUDDY_MANGROVE_ROOTS) and Cell.has_fluid(cur):
				cell = Cell.with_fluid(cell, Cell.fluid_level(cur))
		elif cur != 0:
			continue
		V[idx] = cell
		if y > c.y_hi:
			c.y_hi = y
	var log_cell: int = _pal[s.trunk_code]
	if log_cell == 0:
		return
	for t in range(0, s.trunk.size(), 2):
		var lx := rx + s.trunk[t] - c.x0
		var lz := rz + s.trunk[t + 1] - c.z0
		if (lx | lz) & ~15 != 0:
			continue
		for d in 8:
			var y := ry - d
			if y <= MIN_Y:
				break
			var idx := ((y - MIN_Y) << 8) | (lz << 4) | lx
			var cur := V[idx]
			var crid := cur & ID_MASK
			if crid != 0 and ((_flags[crid] if crid < nf else 0) & (F_LEAF | F_PLANT)) == 0:
				break
			V[idx] = log_cell


# --- features: plants, water life, snow --------------------------------------------------------------------------------------

func _flower_for(x: int, z: int, biome: int, tall: bool) -> int:
	var list: Array
	if tall:
		list = [B.LILAC, B.ROSE_BUSH, B.PEONY]
	else:
		match biome:
			Bm.FLOWER_FOREST: list = [B.DANDELION, B.POPPY, B.ALLIUM, B.AZURE_BLUET, B.LILY_OF_THE_VALLEY, B.OXEYE_DAISY, B.CORNFLOWER, B.RED_TULIP, B.ORANGE_TULIP, B.WHITE_TULIP, B.PINK_TULIP]
			Bm.FOREST: list = [B.DANDELION, B.POPPY, B.ALLIUM, B.AZURE_BLUET, B.LILY_OF_THE_VALLEY]
			Bm.MEADOW: list = [B.CORNFLOWER, B.AZURE_BLUET, B.DANDELION, B.ALLIUM, B.OXEYE_DAISY]
			Bm.BIRCH_FOREST, Bm.OLD_GROWTH_BIRCH_FOREST: list = [B.CORNFLOWER, B.DANDELION]
			Bm.JUNGLE: list = [B.POPPY, B.DANDELION]
			_: list = [B.DANDELION, B.POPPY, B.AZURE_BLUET, B.OXEYE_DAISY, B.CORNFLOWER, B.RED_TULIP, B.ORANGE_TULIP, B.WHITE_TULIP, B.PINK_TULIP]
	var pid := _h2(x >> 3, z >> 3, 905) % list.size()
	if _h2(x, z, 906) % 4 == 0:
		pid = _h2(x, z, 907) % list.size()
	return list[pid]


func _is_tall(b: int) -> bool:
	return b == B.TALL_GRASS or b == B.LARGE_FERN or b == B.SUNFLOWER or b == B.LILAC or b == B.ROSE_BUSH or b == B.PEONY or b == B.TALL_SEAGRASS


## Two-block-tall plant: lower half part 0, upper half UPPER_PART. If your tall plants are two different blocks
## instead, this is the one place to change.
func _tall(V: PackedInt32Array, idx: int, b: int, wet: bool) -> void:
	var cell: int = _pal[b]
	if cell == 0:
		return
	var up := Cell.with_part(cell, GenBlocks.UPPER_PART)
	if wet:
		cell = Cell.with_fluid(cell, Cell.FLUID_FULL)
		up = Cell.with_fluid(up, Cell.FLUID_FULL)
	V[idx] = cell
	V[idx + 256] = up


func _plants(c: Ctx) -> void:
	var V := c.V
	var nf := _flags.size()
	var sand_rid: int = _rid[B.SAND]
	var red_sand_rid: int = _rid[B.RED_SAND]
	var snow_block_rid: int = _rid[B.SNOW_BLOCK]
	for col in 256:
		var lx := col & 15
		var lz := col >> 4
		var x := c.x0 + lx
		var z := c.z0 + lz
		var top := c.top[col]
		if top + 4 >= TOP_Y or top <= MIN_Y + 6:
			continue
		var idx := ((top - MIN_Y) << 8) | col
		var cell := V[idx]
		var rid := cell & ID_MASK
		if rid == 0 or rid >= nf:
			continue
		var fl := _flags[rid]
		var above := V[idx + 256]
		var biome := c.biome[col]
		var hh := _h2(x, z, 31)
		var wet := ((above >> FLUID_SHIFT) & 0xF) != 0
		if wet:
			_water_life(c, col, idx, top, biome, x, z, hh, fl)
			continue
		if above != 0:
			continue
		var vd := lerpf(0.4, 1.7, (_n_veg.get_noise_2d(x + 500, z) + 1.0) * 0.5)
		var r := int(float(hh % 1000) / vd)
		var list: PackedInt32Array = _veg[biome]
		var pick := 0
		var acc := 0
		var found := false
		for i in range(0, list.size(), 2):
			acc += list[i]
			if r < acc:
				pick = list[i + 1]
				found = true
				break
		if found:
			if pick == FLOWER:
				pick = _flower_for(x, z, biome, false)
			elif pick == TALL_FLOWER:
				pick = _flower_for(x, z, biome, true)
			var soil_ok := (fl & F_SOIL) != 0 and rid != snow_block_rid
			var ok := soil_ok
			if pick == B.CACTUS:
				ok = rid == sand_rid or rid == red_sand_rid
			elif pick == B.DEAD_BUSH:
				ok = (fl & (F_SAND | F_SOIL)) != 0 and rid != snow_block_rid
			if ok:
				if _is_tall(pick):
					if V[idx + 512] == 0:
						_tall(V, idx + 256, pick, false)
						c.y_hi = maxi(c.y_hi, top + 2)
				elif pick == B.CACTUS:
					var hgt := 1 + (hh >> 12) % 3
					for i in hgt:
						_put(V, idx + 256 * (i + 1), B.CACTUS)
					c.y_hi = maxi(c.y_hi, top + hgt)
				else:
					_put(V, idx + 256, pick)
					c.y_hi = maxi(c.y_hi, top + 1)
				continue
		# bamboo patches
		if biome == Bm.BAMBOO_JUNGLE and (fl & F_SOIL) != 0 and _n_patch2.get_noise_2d(x, z) > 0.15 and hh % 1000 < 180:
			var bh := 4 + (hh >> 12) % 9
			for i in bh:
				_put(V, idx + 256 * (i + 1), B.BAMBOO)
			c.y_hi = maxi(c.y_hi, top + bh)
			continue
		# sugar cane beside water
		if top == sea_level and (fl & (F_SOIL | F_SAND)) != 0 and hh % 1000 < 90 and lx > 0 and lx < 15 and lz > 0 and lz < 15:
			if Cell.has_fluid(V[idx - 1]) or Cell.has_fluid(V[idx + 1]) or Cell.has_fluid(V[idx - 16]) or Cell.has_fluid(V[idx + 16]):
				var sh := 1 + (hh >> 12) % 3
				for i in sh:
					_put(V, idx + 256 * (i + 1), B.SUGAR_CANE)
				c.y_hi = maxi(c.y_hi, top + sh)
				continue
		# snow
		if _bio.temperature[biome] < 0.15 and not GenBiomes.is_ocean(biome) and (fl & F_PLANT) == 0:
			_put(V, idx + 256, B.SNOW)
			c.y_hi = maxi(c.y_hi, top + 1)


func _water_life(c: Ctx, col: int, idx: int, top: int, biome: int, x: int, z: int, hh: int, fl: int) -> void:
	var V := c.V
	var wet_ocean := GenBiomes.is_ocean(biome) or biome == Bm.RIVER or biome == Bm.SWAMP or biome == Bm.MANGROVE_SWAMP
	if not wet_ocean or GenBiomes.is_frozen(biome):
		return
	var depth := sea_level - top
	var r := hh % 1000
	var warm := biome == Bm.WARM_OCEAN or biome == Bm.LUKEWARM_OCEAN or biome == Bm.DEEP_LUKEWARM_OCEAN
	if biome == Bm.SWAMP or biome == Bm.MANGROVE_SWAMP:
		if depth <= 3 and (hh >> 12) % 100 < (12 if biome == Bm.SWAMP else 4):
			var lp := ((sea_level + 1 - MIN_Y) << 8) | col
			if V[lp] == 0:
				_put(V, lp, B.LILY_PAD)
				c.y_hi = maxi(c.y_hi, sea_level + 1)
		return
	if warm and _n_patch2.get_noise_2d(x, z) > 0.45 and r < 300:
		var kinds := [B.TUBE_CORAL_BLOCK, B.BRAIN_CORAL_BLOCK, B.BUBBLE_CORAL_BLOCK, B.FIRE_CORAL_BLOCK, B.HORN_CORAL_BLOCK]
		var plants := [B.TUBE_CORAL, B.BRAIN_CORAL, B.BUBBLE_CORAL, B.FIRE_CORAL, B.HORN_CORAL]
		var ki := int((_n_patch.get_noise_2d(x * 2, z * 2) + 1.0) * 2.4) % 5
		_put(V, idx, kinds[ki])
		if r < 120:
			_put(V, idx + 256, kinds[ki])
		elif r < 220 and (V[idx + 256] >> FLUID_SHIFT & 0xF) != 0:
			var pc: int = _pal[plants[ki]]
			if pc != 0:
				V[idx + 256] = Cell.with_fluid(pc, Cell.FLUID_FULL)
		return
	if not warm and r < 55 and depth >= 4:
		var kh := 2 + (hh >> 12) % mini(depth - 1, 22)
		for i in kh:
			var j := idx + 256 * (i + 1)
			if (V[j] >> FLUID_SHIFT & 0xF) == 0 or (V[j] & ID_MASK) != 0:
				break
			var kb: int = B.KELP if i == kh - 1 else B.KELP_PLANT
			var kc: int = _pal[kb]
			if kc != 0:
				V[j] = Cell.with_fluid(kc, Cell.FLUID_FULL)
		return
	if r < 175:
		var sc: int = _pal[B.SEAGRASS]
		if sc != 0:
			V[idx + 256] = Cell.with_fluid(sc, Cell.FLUID_FULL)
	elif r < 205 and depth >= 2 and (V[idx + 512] >> FLUID_SHIFT & 0xF) != 0:
		_tall(V, idx + 256, B.TALL_SEAGRASS, true)


func _ice_spikes(c: Ctx) -> void:
	var cx_lo := floori((c.x0 - MARGIN) / 6.0)
	var cx_hi := floori((c.x0 + 16 + MARGIN - 1) / 6.0)
	var cz_lo := floori((c.z0 - MARGIN) / 6.0)
	var cz_hi := floori((c.z0 + 16 + MARGIN - 1) / 6.0)
	var V := c.V
	var ice: int = _pal[B.PACKED_ICE]
	if ice == 0:
		return
	for ci in range(cx_lo, cx_hi + 1):
		for cj in range(cz_lo, cz_hi + 1):
			var h := _h2(ci, cj, 8101)
			var rx := ci * 6 + (h >> 4) % 6
			var rz := cj * 6 + (h >> 10) % 6
			if rx < c.x0 - MARGIN + 1 or rx >= c.x0 + 16 + MARGIN - 1 or rz < c.z0 - MARGIN + 1 or rz >= c.z0 + 16 + MARGIN - 1:
				continue
			if _col_biome(c, rx, rz) != Bm.ICE_SPIKES or (h >> 16) % 1000 >= 160:
				continue
			var ry := _top_at(c, rx, rz)
			if ry <= sea_level:
				continue
			var big := (h >> 6) % 40 == 0
			var hgt := (25 + (h >> 20) % 15) if big else (7 + (h >> 20) % 16)
			var r0 := 3.0 if big else 2.0
			for dy in range(1, hgt + 1):
				var rad := r0 * (1.0 - float(dy) / hgt)
				var ri := ceili(rad)
				for dx in range(-ri, ri + 1):
					for dz in range(-ri, ri + 1):
						if dx * dx + dz * dz > rad * rad + 0.3:
							continue
						var lx := rx + dx - c.x0
						var lz := rz + dz - c.z0
						if (lx | lz) & ~15 != 0:
							continue
						var y := ry + dy
						if y > TOP_Y:
							continue
						var idx := ((y - MIN_Y) << 8) | (lz << 4) | lx
						var cur := V[idx] & ID_MASK
						if cur == 0 or (_flags_of(V[idx]) & F_PLANT) != 0:
							V[idx] = ice
							c.y_hi = maxi(c.y_hi, y)


# --- finishing --------------------------------------------------------------------------------------------------------------

func _finish(c: Ctx, data: ChunkData) -> void:
	var V := c.V
	var ice: int = _pal[B.ICE]
	if ice != 0:
		var wl := (sea_level - MIN_Y) << 8
		for col in 256:
			if GenBiomes.is_frozen(c.biome[col]) and Cell.has_fluid(V[wl | col]) and (V[wl | col] & ID_MASK) == 0:
				V[wl | col] = ice
	c.y_hi = maxi(c.y_hi, c.max_top + 2)
	data.adopt_flat(V, clampi((c.y_hi - MIN_Y) >> 4, 0, ChunkData.SECTION_COUNT - 1))


# --- the chunk -------------------------------------------------------------------------------------------------------------

## Fill a whole chunk (all the way down to bedrock). Pure function of (seed, chunk): safe on a worker thread once
## bind() has been called.
func fill_chunk(data: ChunkData, ids: Dictionary) -> void:
	if _pal.is_empty() or _bound_size != ids.size():
		bind(ids)
	var c := Ctx.new()
	c.x0 = data.pos.x * 16
	c.z0 = data.pos.y * 16
	_lattice(c)
	_terrain(c)
	_caves(c)
	_ravines(c)
	_bottom(c)
	_water(c)
	_surface(c)
	_ores(c)
	_cave_decor(c)
	_trees(c)
	_ice_spikes(c)
	_plants(c)
	_finish(c, data)


# --- public queries (all work without generating a chunk) -----------------------------------------------------------------

func _biome_pointwise(x: int, z: int) -> int:
	var h := _h2(x, z, 977)
	var jx := ((h >> 3) & 1) - ((h >> 4) & 1)
	var jz := ((h >> 5) & 1) - ((h >> 6) & 1)
	var wx := ((x + 2 + jx) >> 2) * 4
	var wz := ((z + 2 + jz) >> 2) * 4
	return GenBiomes.pick(_cont(wx, wz), _eros(wx, wz), _weird(wx, wz), _temp(wx, wz), _humid(wx, wz))


## Biome name at a column, e.g. &"plains".
func biome_at(x: int, z: int) -> StringName:
	return _bio.names[_biome_pointwise(x, z)]


func _compute_biome(x: int, z: int) -> StringName:
	return biome_at(x, z)


## Highest solid block of the natural ground at a column (before caves and ravines).
func height_at(x: int, z: int) -> int:
	var key := Vector2i(x, z)
	_mutex.lock()
	var hit = _height_cache.get(key)
	_mutex.unlock()
	if hit != null:
		return hit
	var h := _top_pointwise(x, z)
	_mutex.lock()
	if _height_cache.size() > 20000:
		_height_cache.clear()
	_height_cache[key] = h
	_mutex.unlock()
	return h


func _compute_height(x: int, z: int) -> int:
	return height_at(x, z)


## The natural block at a position, ignoring caves, trees and plants (kept for the old legacy-import path).
func block_at(x: int, y: int, z: int) -> StringName:
	var h := height_at(x, z)
	if y > h:
		return &""
	if y <= MIN_Y:
		return &"bedrock"
	if y < 0:
		return &"deepslate"
	if y >= h - 3:
		var b := _biome_pointwise(x, z)
		if b == Bm.DESERT or b == Bm.BEACH or b == Bm.SNOWY_BEACH:
			return &"sand"
		return &"grass_block" if y == h else &"dirt"
	return &"stone"


## Is there a tree whose trunk base is exactly at this column? (Approximate: ignores the density clumping.)
func has_tree(x: int, z: int) -> bool:
	var ci := floori(x / 3.0)
	var cj := floori(z / 3.0)
	var h := _h2(ci, cj, 7001)
	if ci * 3 + (h >> 4) % 3 != x or cj * 3 + (h >> 10) % 3 != z:
		return false
	var spec: PackedInt32Array = _tree_spec[_biome_pointwise(x, z)]
	if spec.is_empty() or _h2(ci, cj, 7002) % 1000 >= spec[0]:
		return false
	return height_at(x, z) > sea_level


func tree_trunk_height(_x: int, _z: int) -> int:
	return 5


# The old tree / decoration helpers: kept so old scripts still compile. Trees are stamped by _trees() now.
func _tree_logs(_x: int, _z: int, _h: int) -> Array[Vector3i]:
	return []


func _tree_leaves(_x: int, _z: int, _h: int) -> Array[Vector3i]:
	return []


func _decor_list(_x: int, _z: int, _h: int, _biome: StringName) -> Array:
	return []


## Old GridMap path. The game uses VoxelWorld / fill_chunk now.
func generate_chunk(_chunk: Vector2i, _terrain_map: Object = null, _fluid_map: Object = null) -> void:
	push_warning("TerrainGenerator.generate_chunk() is gone: use fill_chunk(chunk_data, ids).")


## Highest ground in a chunk (rough: samples a grid), for anything that wants an upper bound.
func chunk_top(chunk: Vector2i) -> int:
	var hi := sea_level
	for i in 5:
		for j in 5:
			hi = maxi(hi, height_at(chunk.x * 16 + i * 4, chunk.y * 16 + j * 4))
	return mini(TOP_Y, hi + 40)


## Drop the cached data for a chunk that was unloaded.
func forget_chunk(chunk: Vector2i) -> void:
	_mutex.lock()
	_climate_cache.erase(chunk)
	if _height_cache.size() > 4000:
		_height_cache.clear()
	_mutex.unlock()


## (temperature, rainfall) at a column for the grass / leaf tint, blended smoothly between biomes. BiomeTint calls this.
func climate_at(x: int, z: int) -> Vector2:
	var key := Vector2i(x >> 4, z >> 4)
	_mutex.lock()
	var arr = _climate_cache.get(key)
	_mutex.unlock()
	if arr != null:
		var col := ((z & 15) << 4) | (x & 15)
		return Vector2(arr[col * 2], arr[col * 2 + 1])
	var b := _biome_pointwise(x, z)
	return Vector2(_bio.temperature[b], _bio.downfall[b])


## A dry, flat-ish place near the origin with no tree on it.
func find_spawn() -> Vector3:
	for r in range(0, 96):
		for i in range(-r, r + 1):
			for j in range(-r, r + 1):
				if maxi(absi(i), absi(j)) != r:
					continue
				var x := i * 8
				var z := j * 8
				var b := _biome_pointwise(x, z)
				if GenBiomes.is_ocean(b) or b == Bm.RIVER or b == Bm.FROZEN_RIVER or b == Bm.SWAMP or b == Bm.MANGROVE_SWAMP or GenBiomes.is_mountain(b) or b == Bm.MUSHROOM_FIELDS:
					continue
				var h := height_at(x, z)
				if h < sea_level + 2 or h > sea_level + 30:
					continue
				var near_tree := false
				for dx in range(-3, 4):
					for dz in range(-3, 4):
						if has_tree(x + dx, z + dz):
							near_tree = true
				if near_tree or _n_ent.get_noise_2d(x, z) > ENTRANCE_T - 0.15 or _ravine_at(x, z):
					continue
				return Vector3(x + 0.5, h + 2.5, z + 0.5)
	return Vector3(0.5, sea_level + 40.0, 0.5)
