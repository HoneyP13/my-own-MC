class_name GenTrees
extends RefCounted
## Tree shapes. Built ONCE when the generator is created: VARIANTS random versions of every kind, stored as flat
## arrays of (dx, dy, dz, code) relative to the block the tree grows from (the root = the ground block, so the
## trunk starts at dy = 1). Placing a tree is then just copying numbers, which keeps chunk generation quick.
##
## code = a GenBlocks.B value, plus (axis << 12) for logs: 0 upright, 1 along X, 2 along Z.

enum T {
	OAK, FANCY_OAK, SWAMP_OAK, BIRCH, TALL_BIRCH, SPRUCE, PINE, MEGA_SPRUCE, MEGA_PINE, JUNGLE, MEGA_JUNGLE,
	JUNGLE_BUSH, ACACIA, DARK_OAK, PALE_OAK, MANGROVE, CHERRY, AZALEA, RED_MUSHROOM, BROWN_MUSHROOM,
}

const VARIANTS := 8
const AXIS_SHIFT := 12
const B := GenBlocks.B


class Stamp extends RefCounted:
	var cells := PackedInt32Array()   ## dx, dy, dz, code ... leaves first, logs last
	var trunk := PackedInt32Array()   ## dx, dz pairs: the trunk's columns (the trunk is extended down to the ground there)
	var trunk_code := 0
	var height := 0                   ## highest dy
	var reach := 0                    ## furthest dx / dz from the root
	var big := false                  ## 2x2 trunk


var rng := RandomNumberGenerator.new()
var _logs := {}
var _leaves := {}
var _trunk: Array[Vector2i] = []


## Array indexed by T, each entry an Array of VARIANTS Stamps.
func build_all(p_seed: int) -> Array:
	rng.seed = p_seed
	var out := []
	for kind in T.size():
		var list: Array = []
		for v in VARIANTS:
			list.append(_build(kind))
		out.append(list)
	return out


func _build(kind: int) -> Stamp:
	_logs.clear()
	_leaves.clear()
	_trunk.clear()
	_trunk.append(Vector2i(0, 0))
	var big := false
	var log_b: int = B.OAK_LOG
	match kind:
		T.OAK: _oak(B.OAK_LOG, B.OAK_LEAVES, 4, 6, 2)
		T.FANCY_OAK: _fancy(B.OAK_LOG, B.OAK_LEAVES)
		T.SWAMP_OAK: _oak(B.OAK_LOG, B.OAK_LEAVES, 5, 7, 3)
		T.BIRCH:
			log_b = B.BIRCH_LOG
			_oak(B.BIRCH_LOG, B.BIRCH_LEAVES, 5, 7, 2)
		T.TALL_BIRCH:
			log_b = B.BIRCH_LOG
			_oak(B.BIRCH_LOG, B.BIRCH_LEAVES, 9, 13, 2)
		T.SPRUCE:
			log_b = B.SPRUCE_LOG
			_spruce(6, 11, 3)
		T.PINE:
			log_b = B.SPRUCE_LOG
			_spruce(8, 13, 2)
		T.MEGA_SPRUCE:
			log_b = B.SPRUCE_LOG
			big = true
			_mega_spruce(14, 24, 5, 0.0)
		T.MEGA_PINE:
			log_b = B.SPRUCE_LOG
			big = true
			_mega_spruce(13, 21, 3, 0.45)
		T.JUNGLE:
			log_b = B.JUNGLE_LOG
			_jungle(5, 10)
		T.MEGA_JUNGLE:
			log_b = B.JUNGLE_LOG
			big = true
			_mega_jungle()
		T.JUNGLE_BUSH:
			log_b = B.JUNGLE_LOG
			_bush()
		T.ACACIA:
			log_b = B.ACACIA_LOG
			_acacia()
		T.DARK_OAK:
			log_b = B.DARK_OAK_LOG
			big = true
			_dark_oak(B.DARK_OAK_LOG, B.DARK_OAK_LEAVES, 0.06)
		T.PALE_OAK:
			log_b = B.PALE_OAK_LOG
			big = true
			_dark_oak(B.PALE_OAK_LOG, B.PALE_OAK_LEAVES, 0.18)
		T.MANGROVE:
			log_b = B.MANGROVE_LOG
			_mangrove()
		T.CHERRY:
			log_b = B.CHERRY_LOG
			_cherry()
		T.AZALEA:
			_azalea()
		T.RED_MUSHROOM:
			log_b = B.MUSHROOM_STEM
			_red_mushroom()
		T.BROWN_MUSHROOM:
			log_b = B.MUSHROOM_STEM
			_brown_mushroom()
	return _finish(log_b, big)


# --- building blocks ------------------------------------------------------------------------------------------------

func _log(x: int, y: int, z: int, b: int, axis := 0) -> void:
	_logs[Vector3i(x, y, z)] = b | (axis << AXIS_SHIFT)


func _leaf(x: int, y: int, z: int, b: int) -> void:
	_leaves[Vector3i(x, y, z)] = b


func _trunk_column(x: int, z: int) -> void:
	_trunk.append(Vector2i(x, z))


## A solid ellipsoid of leaves. cx, cy, cz may be fractional (2x2 trunks are centred on x = z = 0.5).
func _ell(cx: float, cy: float, cz: float, rx: float, ry: float, rz: float, leaf: int, hole := 0.0) -> void:
	for x in range(floori(cx - rx), ceili(cx + rx) + 1):
		for y in range(floori(cy - ry), ceili(cy + ry) + 1):
			for z in range(floori(cz - rz), ceili(cz + rz) + 1):
				var dx := (x - cx) / rx
				var dy := (y - cy) / ry
				var dz := (z - cz) / rz
				if dx * dx + dy * dy + dz * dz > 1.0:
					continue
				if hole > 0.0 and rng.randf() < hole:
					continue
				_leaf(x, y, z, leaf)


func _disc(cx: int, y: int, cz: int, r2: float, leaf: int, hole := 0.0) -> void:
	var r := ceili(sqrt(r2))
	for dx in range(-r, r + 1):
		for dz in range(-r, r + 1):
			if dx * dx + dz * dz > r2:
				continue
			if hole > 0.0 and rng.randf() < hole:
				continue
			_leaf(cx + dx, y, cz + dz, leaf)


func _ring(y: int, r: int, leaf: int) -> void:
	if r == 0:
		_leaf(0, y, 0, leaf)
		return
	for dx in range(-r, r + 1):
		for dz in range(-r, r + 1):
			var ax := absi(dx)
			var az := absi(dz)
			if r == 1 and ax + az > 1:
				continue
			if r >= 2 and ax == r and az == r:
				continue
			_leaf(dx, y, dz, leaf)


## Ring around a 2x2 trunk.
func _ring2(y: int, r: int, leaf: int) -> void:
	for dx in range(-r, r + 2):
		for dz in range(-r, r + 2):
			if r >= 1 and (dx == -r or dx == r + 1) and (dz == -r or dz == r + 1):
				continue
			_leaf(dx, y, dz, leaf)


func _column(x: int, z: int, y0: int, y1: int, b: int) -> void:
	for y in range(y0, y1 + 1):
		_log(x, y, z, b)


func _finish(log_b: int, big: bool) -> Stamp:
	var s := Stamp.new()
	var cells := PackedInt32Array()
	var hi := 0
	var reach := 0
	for k in _leaves:
		var v: Vector3i = k
		if _logs.has(v):
			continue
		cells.append(v.x)
		cells.append(v.y)
		cells.append(v.z)
		cells.append(_leaves[k])
		hi = maxi(hi, v.y)
		reach = maxi(reach, maxi(absi(v.x), absi(v.z)))
	for k in _logs:
		var v: Vector3i = k
		cells.append(v.x)
		cells.append(v.y)
		cells.append(v.z)
		cells.append(_logs[k])
		hi = maxi(hi, v.y)
		reach = maxi(reach, maxi(absi(v.x), absi(v.z)))
	s.cells = cells
	for t in _trunk:
		s.trunk.append(t.x)
		s.trunk.append(t.y)
	s.trunk_code = log_b
	s.height = hi
	s.reach = reach
	s.big = big
	return s


# --- shapes ---------------------------------------------------------------------------------------------------------

## Round-topped tree: two wide layers, two narrow ones.
func _oak(log_b: int, leaf_b: int, h_min: int, h_max: int, wide: int) -> void:
	var h := rng.randi_range(h_min, h_max)
	_column(0, 0, 1, h, log_b)
	for dy in range(-2, 2):
		var y := h + dy
		var r := wide if dy < 0 else wide - 1
		for dx in range(-r, r + 1):
			for dz in range(-r, r + 1):
				if absi(dx) == r and absi(dz) == r and (dy == 1 or rng.randf() < 0.5):
					continue
				_leaf(dx, y, dz, leaf_b)
	if wide >= 3:   # swamp trees get a third wide layer below
		for dx in range(-3, 4):
			for dz in range(-3, 4):
				if dx * dx + dz * dz <= 8 and rng.randf() < 0.85:
					_leaf(dx, h - 3, dz, leaf_b)


## Big branching oak: a tall trunk, branches ending in leaf balls.
func _fancy(log_b: int, leaf_b: int) -> void:
	var h := rng.randi_range(9, 13)
	_column(0, 0, 1, h, log_b)
	_ell(0.0, h, 0.0, 3.4, 2.7, 3.4, leaf_b, 0.08)
	var n := rng.randi_range(4, 6)
	for i in n:
		var ang := TAU * i / n + rng.randf() * 0.7
		var by := int(h * rng.randf_range(0.5, 0.82))
		var length := rng.randi_range(3, 5)
		var cx := cos(ang)
		var cz := sin(ang)
		var ex := 0
		var ey := by
		var ez := 0
		for s in range(1, length + 1):
			ex = roundi(cx * s)
			ez = roundi(cz * s)
			ey = by + int(s * 0.6)
			_log(ex, ey, ez, log_b, 1 if absf(cx) > absf(cz) else 2)
		_ell(ex, ey, ez, 2.4, 1.9, 2.4, leaf_b, 0.1)


## Cone with tiers: the radius grows every layer going down, then starts again narrower.
func _spruce(h_min: int, h_max: int, max_r_cap: int) -> void:
	var h := rng.randi_range(h_min, h_max)
	_column(0, 0, 1, h, B.SPRUCE_LOG)
	var max_r := rng.randi_range(2, max_r_cap)
	var r := 0
	var y := h + 1
	while y >= 3:
		_ring(y, r, B.SPRUCE_LEAVES)
		if r >= max_r:
			r = 1
		else:
			r += 1
		y -= 1


func _mega_spruce(h_min: int, h_max: int, max_r_cap: int, start_frac: float) -> void:
	var h := rng.randi_range(h_min, h_max)
	for x in 2:
		for z in 2:
			_column(x, z, 1, h, B.SPRUCE_LOG)
	_trunk_column(1, 0)
	_trunk_column(0, 1)
	_trunk_column(1, 1)
	var max_r := rng.randi_range(max_r_cap - 1, max_r_cap)
	var bottom := maxi(3, int(h * start_frac))
	var r := 0
	var y := h + 2
	_ring2(y, 0, B.SPRUCE_LEAVES)
	y -= 1
	while y >= bottom:
		_ring2(y, r, B.SPRUCE_LEAVES)
		r = 1 if r >= max_r else r + 1
		y -= 1


func _jungle(h_min: int, h_max: int) -> void:
	var h := rng.randi_range(h_min, h_max)
	_column(0, 0, 1, h, B.JUNGLE_LOG)
	_disc(0, h - 1, 0, 9.5, B.JUNGLE_LEAVES, 0.08)
	_disc(0, h, 0, 9.5, B.JUNGLE_LEAVES, 0.08)
	_disc(0, h + 1, 0, 5.0, B.JUNGLE_LEAVES)
	_disc(0, h + 2, 0, 2.0, B.JUNGLE_LEAVES)


func _mega_jungle() -> void:
	var h := rng.randi_range(15, 26)
	for x in 2:
		for z in 2:
			_column(x, z, 1, h, B.JUNGLE_LOG)
	_trunk_column(1, 0)
	_trunk_column(0, 1)
	_trunk_column(1, 1)
	_ell(0.5, h, 0.5, 6.0, 2.6, 6.0, B.JUNGLE_LEAVES, 0.1)
	var n := rng.randi_range(2, 4)
	for i in n:
		var ang := TAU * i / n + rng.randf()
		var by := int(h * rng.randf_range(0.55, 0.8))
		var length := rng.randi_range(3, 4)   # was (3, 5)
		var ex := 0
		var ez := 0
		for s in range(1, length + 1):
			ex = roundi(cos(ang) * s)
			ez = roundi(sin(ang) * s)
			_log(ex, by + s / 2, ez, B.JUNGLE_LOG, 1 if absf(cos(ang)) > absf(sin(ang)) else 2)
		_ell(ex + 0.5, by + length / 2, ez + 0.5, 3.2, 2.0, 3.2, B.JUNGLE_LEAVES, 0.1)


func _bush() -> void:
	_log(0, 1, 0, B.JUNGLE_LOG)
	_ell(0.0, 2.0, 0.0, 2.3, 1.6, 2.3, B.JUNGLE_LEAVES, 0.1)


## Trunk that leans over, with flat umbrella canopies.
func _acacia() -> void:
	var h := rng.randi_range(5, 7)
	var d := rng.randi_range(0, 3)
	var dx: int = [1, -1, 0, 0][d]
	var dz: int = [0, 0, 1, -1][d]
	var straight := h - rng.randi_range(2, 3)
	_column(0, 0, 1, straight, B.ACACIA_LOG)
	var x := 0
	var z := 0
	for y in range(straight + 1, h + 1):
		x += dx
		z += dz
		_log(x, y, z, B.ACACIA_LOG)
	_disc(x, h, z, 8.5, B.ACACIA_LEAVES)
	_disc(x, h + 1, z, 4.5, B.ACACIA_LEAVES)
	if rng.randf() < 0.6:   # a second, shorter arm the other way
		var x2 := 0
		var z2 := 0
		var y2 := straight - 1
		var d2 := d ^ 1
		var ex: int = [1, -1, 0, 0][d2]
		var ez: int = [0, 0, 1, -1][d2]
		for i in 2:
			x2 += ex
			z2 += ez
			y2 += 1
			_log(x2, y2, z2, B.ACACIA_LOG)
		_disc(x2, y2 + 1, z2, 5.5, B.ACACIA_LEAVES)
		_disc(x2, y2 + 2, z2, 2.5, B.ACACIA_LEAVES)


func _dark_oak(log_b: int, leaf_b: int, hole: float) -> void:
	var h := rng.randi_range(6, 9)
	for x in 2:
		for z in 2:
			_column(x, z, 1, h, log_b)
	_trunk_column(1, 0)
	_trunk_column(0, 1)
	_trunk_column(1, 1)
	_ell(0.5, h, 0.5, 4.6, 2.5, 4.6, leaf_b, hole)
	_ell(0.5, h + 1.5, 0.5, 2.8, 1.5, 2.8, leaf_b)
	# a couple of side branches with their own small crowns
	for i in rng.randi_range(1, 3):
		var ang := rng.randf() * TAU
		var ex := roundi(cos(ang) * 3.0)
		var ez := roundi(sin(ang) * 3.0)
		var along_x := absf(ex) > absf(ez)
		var bx := (2 if ex > 0 else -1) if along_x else clampi(ex, 0, 1)
		var bz := clampi(ez, 0, 1) if along_x else (2 if ez > 0 else -1)
		_log(bx, h - 2, bz, log_b, 1 if along_x else 2)
		_ell(ex + 0.5, h - 1, ez + 0.5, 2.4, 1.7, 2.4, leaf_b, hole)


func _mangrove() -> void:
	var h := rng.randi_range(7, 12)
	var x := 0
	var z := 0
	for y in range(1, h + 1):
		_log(x, y, z, B.MANGROVE_LOG)
		if y > 3 and y % 3 == 0 and rng.randf() < 0.6:
			if rng.randf() < 0.5:
				x += rng.randi_range(0, 1) * 2 - 1
			else:
				z += rng.randi_range(0, 1) * 2 - 1
			_log(x, y, z, B.MANGROVE_LOG)
	_ell(x, h, z, 3.6, 2.4, 3.6, B.MANGROVE_LEAVES, 0.12)
	_ell(x, h + 2, z, 2.2, 1.4, 2.2, B.MANGROVE_LEAVES)
	# arching roots
	for i in rng.randi_range(4, 6):
		var ang := TAU * i / 5.0 + rng.randf()
		var rx := cos(ang)
		var rz := sin(ang)
		var ys := [2, 2, 1, 0, -1, -2]
		var out := [1, 2, 2, 3, 3, 3]
		for s in ys.size():
			var ox := roundi(rx * out[s])
			var oz := roundi(rz * out[s])
			if ox == 0 and oz == 0:
				continue
			_log(ox, ys[s], oz, B.MANGROVE_ROOTS)
	_log(0, 1, 0, B.MANGROVE_ROOTS)


func _cherry() -> void:
	var h := rng.randi_range(5, 7)
	_column(0, 0, 1, h, B.CHERRY_LOG)
	_ell(0.0, h + 1, 0.0, 4.6, 2.3, 4.6, B.CHERRY_LEAVES, 0.1)
	for i in rng.randi_range(1, 2):
		var ang := rng.randf() * TAU
		var ex := 0
		var ez := 0
		var ey := h - 2
		for s in range(1, 4):
			ex = roundi(cos(ang) * s)
			ez = roundi(sin(ang) * s)
			ey = h - 2 + s / 2
			_log(ex, ey, ez, B.CHERRY_LOG, 1 if absf(cos(ang)) > absf(sin(ang)) else 2)
		_ell(ex, ey + 1, ez, 3.0, 1.9, 3.0, B.CHERRY_LEAVES, 0.1)


func _azalea() -> void:
	var h := rng.randi_range(3, 5)
	_column(0, 0, 1, h, B.OAK_LOG)
	for k in 2:
		_ell(0.0, h + k, 0.0, 2.7 - k * 0.7, 1.6, 2.7 - k * 0.7, B.AZALEA_LEAVES, 0.1)
	for key in _leaves.keys():
		if rng.randf() < 0.2:
			_leaves[key] = B.FLOWERING_AZALEA_LEAVES


func _red_mushroom() -> void:
	var h := rng.randi_range(5, 8)
	_column(0, 0, 1, h, B.MUSHROOM_STEM)
	_disc(0, h + 1, 0, 5.5, B.RED_MUSHROOM_BLOCK)
	for dx in range(-3, 4):
		for dz in range(-3, 4):
			var d2 := dx * dx + dz * dz
			if d2 >= 5 and d2 <= 11:
				_leaf(dx, h, dz, B.RED_MUSHROOM_BLOCK)
			if d2 >= 8 and d2 <= 11:
				_leaf(dx, h - 1, dz, B.RED_MUSHROOM_BLOCK)


func _brown_mushroom() -> void:
	var h := rng.randi_range(4, 7)
	_column(0, 0, 1, h, B.MUSHROOM_STEM)
	_disc(0, h + 1, 0, 20.0, B.BROWN_MUSHROOM_BLOCK)
	for dx in range(-5, 6):
		for dz in range(-5, 6):
			var d2 := dx * dx + dz * dz
			if d2 >= 17 and d2 <= 22:
				_leaf(dx, h, dz, B.BROWN_MUSHROOM_BLOCK)
