class_name LightEngine
extends RefCounted
## Block light (torches, lava...) AND sky light for VoxelWorld. Both are 0..15 and live in ChunkData.light:
## low nibble = block light, high nibble = sky light.
##
## Rules (same as Minecraft):
##   - every step to a neighbour costs 1 level, or the block's opacity if that is higher (opaque = 15 = nothing gets in)
##   - SKY light: open sky is 15, and a level-15 ray going straight DOWN through clear blocks stays 15
##
## Used by VoxelWorld:
##     light_engine.setup(self, runtime_blocks)      once, in VoxelWorld.setup()
##     light_engine.light_chunk(chunk)               after a chunk is loaded
##     light_engine.on_cell_changed(pos, old, new)   after VoxelWorld.set_cell() changed something

const BLOCK := 0
const SKY := 1

const DIRS: Array[Vector3i] = [
	Vector3i(1, 0, 0), Vector3i(-1, 0, 0),
	Vector3i(0, 1, 0), Vector3i(0, -1, 0),
	Vector3i(0, 0, 1), Vector3i(0, 0, -1),
]
const SIDES: Array[Vector2i] = [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]
const MIN_Y := ChunkData.MIN_Y
const MAX_Y := ChunkData.MIN_Y + ChunkData.HEIGHT - 1

## One whole section of "sky 15, block 0" bytes, copied in for all the air above the terrain.
static var _full_section := _make_full_section()

var world: VoxelWorld
var emission := PackedByteArray()   # runtime block id -> how much light it gives off (0..15)
var opacity := PackedByteArray()    # runtime block id -> 0 = clear (glass, air), 15 = blocks all light


static func _make_full_section() -> PackedByteArray:
	var a := PackedByteArray()
	a.resize(ChunkData.SECTION_VOLUME)
	a.fill(0xF0)
	return a


func setup(p_world: VoxelWorld, runtime_blocks: Array) -> void:
	world = p_world
	emission.resize(runtime_blocks.size())
	opacity.resize(runtime_blocks.size())
	for rid in range(1, runtime_blocks.size()):
		var def: BlockDef = runtime_blocks[rid]
		if def == null:
			continue
		# >>> RENAME these two to the fields your BlockDef really has (same as before) <<<
		emission[rid] = clampi(int(def.luminous), 0, 15)
		opacity[rid] = clampi(int(def.transparent), 0, 15)


# --- small helpers ---------------------------------------------------------------------------------------

func _get_light(p: Vector3i, ch: int) -> int:
	var v := world.get_light(p)
	return (v >> 4) if ch == SKY else (v & 0x0F)


func _set_light(p: Vector3i, value: int, ch: int) -> void:
	var v := world.get_light(p)
	if ch == SKY:
		v = (v & 0x0F) | (value << 4)
	else:
		v = (v & 0xF0) | value
	world.set_light(p, v)


## 0 = clear ... 15 = opaque. Water and other fluids count as at least 1.
func _opacity_at(p: Vector3i) -> int:
	var cell := world.get_cell(p)
	if cell == 0:
		return 0
	var id := cell & Cell.ID_MASK
	var o := opacity[id] if id < opacity.size() else 15
	if o < 15 and Cell.has_fluid(cell):
		o = maxi(o, 1)
	return o


## The light level a neighbour `n` would get from a cell of `level` when the step goes in direction `d`.
func _next_level(level: int, d: Vector3i, n: Vector3i, ch: int) -> int:
	var o := _opacity_at(n)
	if ch == SKY and d.y < 0 and level == 15 and o == 0:
		return 15   # full sky light falls straight down without getting weaker
	return level - maxi(1, o)


func _can_light(p: Vector3i) -> bool:
	return p.y >= MIN_Y and p.y <= MAX_Y and world.is_loaded_at(p.x, p.z)


# --- spreading and removing ------------------------------------------------------------------------------

func add_light(pos: Vector3i) -> void:
	var id := world.get_cell(pos) & Cell.ID_MASK
	var level := emission[id] if id < emission.size() else 0
	if level <= _get_light(pos, BLOCK):
		return
	_set_light(pos, level, BLOCK)
	_spread([pos], BLOCK)


## Flood fill: every cell in `queue` pushes its light into its 6 neighbours.
func _spread(queue: Array, ch: int) -> void:
	var head := 0
	while head < queue.size():
		var p: Vector3i = queue[head]
		head += 1
		var level := _get_light(p, ch)
		if level <= 1:
			continue
		for d in DIRS:
			var n := p + d
			if not _can_light(n):
				continue
			var cur := _get_light(n, ch)
			if cur >= level:
				continue
			var new_level := _next_level(level, d, n, ch)
			if new_level > cur:
				_set_light(n, new_level, ch)
				queue.append(n)


## Darkens everything that was lit THROUGH `pos`, then lets the brighter cells around it refill the gap.
func _remove(pos: Vector3i, ch: int) -> void:
	var remove_q: Array = [[pos, _get_light(pos, ch)]]
	var respread: Array = []
	_set_light(pos, 0, ch)
	var head := 0
	while head < remove_q.size():
		var item: Array = remove_q[head]
		head += 1
		var p: Vector3i = item[0]
		var old: int = item[1]
		for d in DIRS:
			var n := p + d
			if not _can_light(n):
				continue
			var nl := _get_light(n, ch)
			if nl == 0:
				continue
			var dependent := nl < old
			# full sky light falling down a shaft doesn't get weaker, so the cell below is just as dependent
			if ch == SKY and d.y < 0 and old == 15 and nl == 15:
				dependent = true
			if dependent:
				_set_light(n, 0, ch)
				remove_q.append([n, nl])
			else:
				respread.append(n)
	_spread(respread, ch)


# --- hooks used by VoxelWorld ----------------------------------------------------------------------------

## Call right AFTER the cell was changed.
func on_cell_changed(pos: Vector3i, _old_cell: int, new_cell: int) -> void:
	for ch in 2:
		if _get_light(pos, ch) > 0:
			_remove(pos, ch)
	var id := new_cell & Cell.ID_MASK
	if id < emission.size() and emission[id] > 0:
		add_light(pos)
	# a block was removed (light can flow in now) or placed (the gap was refilled above): pull from the neighbours
	var q_block: Array = []
	var q_sky: Array = []
	for d in DIRS:
		q_block.append(pos + d)
		q_sky.append(pos + d)
	_spread(q_block, BLOCK)
	_spread(q_sky, SKY)


## Call right after a chunk was loaded: light the new column from scratch and let it exchange light with its neighbours.
func light_chunk(ck: Vector2i) -> void:
	var cd: ChunkData = world.loaded.get(ck)
	if cd == null:
		return
	var seeds_sky: Array = []
	var seeds_block: Array = []
	_init_sky(cd, ck, seeds_sky)
	_scan_emitters(cd, ck, seeds_block)
	_spread(seeds_sky, SKY)
	_spread(seeds_block, BLOCK)
	# light that already exists next door may flow into us, and ours into them
	var q_sky: Array = []
	var q_block: Array = []
	_border_exchange(ck, cd, q_block, q_sky)
	_spread(q_sky, SKY)
	_spread(q_block, BLOCK)


## Writes the sky light of the whole column in one go (open sky = 15, weaker below leaves and water, 0 under ground).
## `seeds` gets the few cells that actually have to push light sideways afterwards.
func _init_sky(cd: ChunkData, ck: Vector2i, seeds: Array) -> void:
	var vol := ChunkData.SECTION_VOLUME
	var top_si := -1
	for si in range(ChunkData.SECTION_COUNT - 1, -1, -1):
		if not cd.is_section_empty(si):
			top_si = si
			break
	var out := PackedByteArray()
	out.resize((top_si + 1) * vol)   # zero-filled
	var lvl := PackedByteArray()     # the light each of the 256 columns carries downwards right now
	lvl.resize(256)
	lvl.fill(15)
	var surf := PackedInt32Array()   # world y of the highest cell in each column that is darker than 15
	surf.resize(256)
	surf.fill(MIN_Y - 1)
	var cand := PackedInt32Array()   # light-array indices of cells with a level between 1 and 14
	var alive := 256
	var osize := opacity.size()
	for si in range(top_si, -1, -1):
		if alive == 0:
			break   # everything below is dark ground
		var base := si * vol
		var s := cd.sections[si]
		var empty := s.is_empty()
		for ly in range(15, -1, -1):
			var lb := ly << 8
			var y := MIN_Y + si * ChunkData.SECTION_HEIGHT + ly
			for i in 256:
				var l := lvl[i]
				if l == 0:
					continue
				var o := 0
				if not empty:
					var cell := s[lb + i]
					if cell != 0:
						var id := cell & Cell.ID_MASK
						o = opacity[id] if id < osize else 15
						if o < 15 and Cell.has_fluid(cell):
							o = maxi(o, 1)
				if l < 15 or o > 0:
					l = maxi(0, l - maxi(1, o))
					lvl[i] = l
					if l == 0:
						alive -= 1
				if l < 15 and surf[i] < MIN_Y:
					surf[i] = y
				if l > 0:
					out[base + lb + i] = l << 4
					if l < 15:
						cand.append(base + lb + i)
	# cells between 1 and 14 only need to push light if a neighbour inside the chunk is darker than they could make it
	var ox := ck.x * ChunkData.SIZE
	var oz := ck.y * ChunkData.SIZE
	for idx in cand:
		var l := out[idx] >> 4
		var x := idx & 15
		var z := (idx >> 4) & 15
		var darker := false
		if x > 0 and (out[idx - 1] >> 4) < l - 1: darker = true
		elif x < 15 and (out[idx + 1] >> 4) < l - 1: darker = true
		elif z > 0 and (out[idx - 16] >> 4) < l - 1: darker = true
		elif z < 15 and (out[idx + 16] >> 4) < l - 1: darker = true
		if darker:
			seeds.append(Vector3i(ox + x, MIN_Y + (idx >> 8), oz + z))
	# full-sky cells only matter next to a column whose ground is higher (cave mouths, overhangs, shafts)
	for i in 256:
		var sx := i & 15
		var sz := i >> 4
		for n in 4:
			var nx := sx + (-1 if n == 0 else (1 if n == 1 else 0))
			var nz := sz + (-1 if n == 2 else (1 if n == 3 else 0))
			if nx < 0 or nx > 15 or nz < 0 or nz > 15:
				continue
			var other := surf[(nz << 4) | nx]
			for y in range(maxi(surf[i] + 1, MIN_Y), other + 1):
				seeds.append(Vector3i(ox + sx, y, oz + sz))
	# all the air above the highest block: pure sky
	for _k in ChunkData.SECTION_COUNT - 1 - top_si:
		out.append_array(_full_section)
	cd.light = out


func _scan_emitters(cd: ChunkData, ck: Vector2i, seeds: Array) -> void:
	var ox := ck.x * ChunkData.SIZE
	var oz := ck.y * ChunkData.SIZE
	for si in ChunkData.SECTION_COUNT:
		if cd.is_section_empty(si):
			continue
		var s := cd.sections[si]
		var base := si * ChunkData.SECTION_VOLUME
		var base_y := MIN_Y + si * ChunkData.SECTION_HEIGHT
		for i in ChunkData.SECTION_VOLUME:
			var id := s[i] & Cell.ID_MASK
			if id == 0 or id >= emission.size():
				continue
			var e := emission[id]
			if e <= 0:
				continue
			cd.light[base + i] = (cd.light[base + i] & 0xF0) | e
			seeds.append(Vector3i(ox + (i & 15), base_y + (i >> 8), oz + ((i >> 4) & 15)))


## Highest y worth looking at in a column: the top of the highest non-empty section plus 16 (light reaches that far).
func _scan_top(cd: ChunkData) -> int:
	for si in range(ChunkData.SECTION_COUNT - 1, -1, -1):
		if not cd.is_section_empty(si):
			return mini(MAX_Y, MIN_Y + (si + 1) * ChunkData.SECTION_HEIGHT + 15)
	return MIN_Y + 15


## Walks along the borders with each loaded neighbour and queues the cells that could light the cell across the border.
func _border_exchange(ck: Vector2i, cd: ChunkData, q_block: Array, q_sky: Array) -> void:
	var ox := ck.x * ChunkData.SIZE
	var oz := ck.y * ChunkData.SIZE
	for off in SIDES:
		var ncd: ChunkData = world.loaded.get(ck + off)
		if ncd == null:
			continue
		var nox := (ck.x + off.x) * ChunkData.SIZE
		var noz := (ck.y + off.y) * ChunkData.SIZE
		var rows := maxi(_scan_top(cd), _scan_top(ncd)) - MIN_Y + 1
		for yy in rows:
			for t in ChunkData.SIZE:
				var mx := t
				var mz := t
				var tx := t
				var tz := t
				if off.x != 0:
					mx = 0 if off.x < 0 else 15
					tx = 15 if off.x < 0 else 0
				else:
					mz = 0 if off.y < 0 else 15
					tz = 15 if off.y < 0 else 0
				var bm := cd.light[(yy << 8) | (mz << 4) | mx]
				var bt := ncd.light[(yy << 8) | (tz << 4) | tx]
				if bm == bt:
					continue
				var mine := Vector3i(ox + mx, MIN_Y + yy, oz + mz)
				var theirs := Vector3i(nox + tx, MIN_Y + yy, noz + tz)
				if (bm >> 4) >= (bt >> 4) + 2:
					q_sky.append(mine)
				elif (bt >> 4) >= (bm >> 4) + 2:
					q_sky.append(theirs)
				if (bm & 15) >= (bt & 15) + 2:
					q_block.append(mine)
				elif (bt & 15) >= (bm & 15) + 2:
					q_block.append(theirs)


# --- debugging -------------------------------------------------------------------------------------------

## Prints the horizontal layer through `center`: block light on the left, sky light on the right.
func debug_dump(center: Vector3i, radius := 6) -> void:
	var id := world.get_cell(center) & Cell.ID_MASK
	print("--- layer y=%d, centre %s (block id %d: emission %d, opacity %d)   LEFT = block light, RIGHT = sky light ---" % [
			center.y, center, id,
			emission[id] if id < emission.size() else -1,
			opacity[id] if id < opacity.size() else -1])
	for dz in range(-radius, radius + 1):
		var left := ""
		var right := ""
		for dx in range(-radius, radius + 1):
			left += "%2d " % _get_light(center + Vector3i(dx, 0, dz), BLOCK)
			right += "%2d " % _get_light(center + Vector3i(dx, 0, dz), SKY)
		print(left, "   |   ", right)
