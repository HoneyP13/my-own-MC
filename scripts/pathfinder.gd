class_name Pathfinder
extends RefCounted
## A* over the block grid. A "node" is the cell a mob's FEET are in.
##
## Moves: walk (4 directions + optional diagonals), hop up, drop down, swim.
## What a mob may do comes from its PathProfile; this file never mentions a mob type.

## --- Hooks: set these ONCE from world.gd (see the bottom of the chat message) ---------------
static var is_solid: Callable    # (cell: Vector3i) -> bool          true = blocks movement
static var fluid_at: Callable    # (cell: Vector3i) -> StringName    &"", &"water" or &"lava"

const DIRS4 := [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1)]
const DIAGS := [Vector3i(1, 0, 1), Vector3i(1, 0, -1), Vector3i(-1, 0, 1), Vector3i(-1, 0, -1)]


class Result:
	var path: Array[Vector3i] = []    # start first, goal (or the closest cell reached) last
	var reached := false              # false = partial path toward the closest cell found
	var nodes_searched := 0


var _p: PathProfile
var _solid_cache := {}
var _fluid_cache := {}


## stop_within: finish when within this many blocks (flat) of the goal. 0 = the exact cell.
static func find(start: Vector3i, goal: Vector3i, profile: PathProfile, stop_within := 0.0) -> Result:
	return Pathfinder.new()._search(start, goal, profile, stop_within)


## A goal in mid-air (a player who is jumping) is moved down to the floor under it.
static func snap_to_ground(cell: Vector3i, profile: PathProfile) -> Vector3i:
	var pf := Pathfinder.new()
	pf._p = profile
	for k in range(-1, 9):
		var c := cell + Vector3i(0, -k, 0)
		if pf._can_stand(c):
			return c
	return cell


func _search(start: Vector3i, goal: Vector3i, profile: PathProfile, stop_within: float) -> Result:
	_p = profile
	var res := Result.new()
	var g := {start: 0.0}
	var came := {}
	var closed := {}
	var open := _Heap.new()
	open.push(start, _h(start, goal))
	var best := start
	var best_h := _h(start, goal)

	while open.size() > 0:
		var cur: Vector3i = open.pop()
		if closed.has(cur):
			continue    # stale heap entry
		closed[cur] = true
		res.nodes_searched += 1
		if _is_goal(cur, goal, stop_within):
			res.reached = true
			best = cur
			break
		var hc := _h(cur, goal)
		if hc < best_h:
			best_h = hc
			best = cur
		if closed.size() >= _p.max_nodes:
			break
		for step: Array in _neighbors(cur):
			var n: Vector3i = step[0]
			if closed.has(n):
				continue
			var ng: float = g[cur] + step[1]
			if ng < g.get(n, INF):
				g[n] = ng
				came[n] = cur
				open.push(n, ng + _h(n, goal))

	var node := best
	var out: Array[Vector3i] = [node]
	while came.has(node):
		node = came[node]
		out.append(node)
	out.reverse()
	res.path = out
	return res


func _is_goal(c: Vector3i, goal: Vector3i, r: float) -> bool:
	if r <= 0.0:
		return c == goal
	var dx := c.x - goal.x
	var dz := c.z - goal.z
	return dx * dx + dz * dz <= r * r and absi(c.y - goal.y) <= 1


## Octile distance (8-way grid) plus height difference.
func _h(a: Vector3i, b: Vector3i) -> float:
	var dx := absi(a.x - b.x)
	var dz := absi(a.z - b.z)
	var diag := mini(dx, dz)
	var straight := maxi(dx, dz) - diag
	return (straight + diag * 1.414 + absi(a.y - b.y)) * _p.step_cost


## Every cell reachable from c in one move, as [cell, cost] pairs.
func _neighbors(c: Vector3i) -> Array:
	var out: Array = []
	for d: Vector3i in DIRS4:
		var t := c + d
		if _can_stand(t):
			# flat walk
			out.append([t, _p.step_cost + _extra(t)])
		elif _body_free(t):
			# open air, no floor: walk off the edge and fall (up to max_drop)
			for k in range(1, _p.max_drop + 1):
				var s := t + Vector3i(0, -k, 0)
				if not _free(s):
					break
				if _can_stand(s):
					out.append([s, _p.step_cost + _p.fall_cost * k + _extra(s)])
					break
		elif _p.max_step_up >= 1:
			# something in the way: hop on top of it if there is room to jump
			var up := t + Vector3i.UP
			if _body_free(c + Vector3i(0, _p.height, 0)) and _can_stand(up):
				out.append([up, _p.step_cost + _p.jump_cost + _extra(up)])
	if _p.allow_diagonals:
		for d: Vector3i in DIAGS:
			var t := c + d
			# both side cells must be clear too, or the mob would clip the corner
			if _can_stand(t) \
					and _body_free(c + Vector3i(d.x, 0, 0)) \
					and _body_free(c + Vector3i(0, 0, d.z)):
				out.append([t, _p.step_cost * 1.414 + _extra(t)])
	return out


func _extra(c: Vector3i) -> float:
	var e := _p.extra_cost(c)
	if _fluid(c) == &"water":
		e += _p.water_cost
	return e


# --- Cell queries (cached for the length of one search) ---------------------------------

func _solid(c: Vector3i) -> bool:
	if not _solid_cache.has(c):
		_solid_cache[c] = is_solid.call(c)
	return _solid_cache[c]


func _fluid(c: Vector3i) -> StringName:
	if not _fluid_cache.has(c):
		_fluid_cache[c] = fluid_at.call(c) if fluid_at.is_valid() else &""
	return _fluid_cache[c]


## Can the mob's body occupy this one cell?
func _free(c: Vector3i) -> bool:
	if _solid(c) or _p.is_blocked(c):
		return false
	match _fluid(c):
		&"lava":
			return false
		&"water":
			return _p.can_swim
	return true


func _body_free(c: Vector3i) -> bool:
	for i in _p.height:
		if not _free(c + Vector3i(0, i, 0)):
			return false
	return true


func _can_stand(c: Vector3i) -> bool:
	if not _body_free(c):
		return false
	var below := c + Vector3i.DOWN
	if _solid(below):
		return not _p.is_blocked(below)    # blocked floor = cactus, magma, ...
	return _p.can_swim and _fluid(c) == &"water"


## Minimal binary min-heap keyed by f-score.
class _Heap:
	var _cells: Array[Vector3i] = []
	var _keys := PackedFloat32Array()

	func size() -> int:
		return _cells.size()

	func push(c: Vector3i, k: float) -> void:
		_cells.append(c)
		_keys.append(k)
		var i := _cells.size() - 1
		while i > 0:
			var parent := (i - 1) >> 1
			if _keys[parent] <= _keys[i]:
				break
			_swap(i, parent)
			i = parent

	func pop() -> Vector3i:
		var top := _cells[0]
		var last := _cells.size() - 1
		_cells[0] = _cells[last]
		_keys[0] = _keys[last]
		_cells.pop_back()
		_keys.resize(last)
		var i := 0
		while true:
			var l := i * 2 + 1
			var r := l + 1
			var m := i
			if l < last and _keys[l] < _keys[m]:
				m = l
			if r < last and _keys[r] < _keys[m]:
				m = r
			if m == i:
				break
			_swap(i, m)
			i = m
		return top

	func _swap(a: int, b: int) -> void:
		var tc := _cells[a]
		_cells[a] = _cells[b]
		_cells[b] = tc
		var tk := _keys[a]
		_keys[a] = _keys[b]
		_keys[b] = tk
