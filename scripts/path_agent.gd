class_name PathAgent
extends RefCounted
## The mob-side helper. Each frame the mob asks `steer(...)` "which way do I walk to reach
## this point?" and gets back a flat direction. It owns the current path, repaths when the
## target moves or the mob gets stuck, and falls back to a straight line when there is no path.

## At most this many A* searches start per physics frame across ALL mobs, so a crowd
## repathing at once can't cause a hitch. A mob that misses out simply tries next frame.
const MAX_SEARCHES_PER_FRAME := 2
static var _frame := -1
static var _used := 0

var profile: PathProfile
var repath_interval := 0.6
var waypoint_radius := 0.4

## True when the next waypoint is a block higher and the mob is close enough to hop now.
## Mob reads this to decide when to jump.
var needs_jump := false

var path: Array[Vector3i] = []
var _i := 1                      # index of the waypoint we're walking to (0 is where we started)
var _goal := Vector3i(0, -99999, 0)
var _timer := 0.0
var _stuck := false
var _stuck_timer := 0.0
var _last_pos := Vector3.ZERO
var _wants_move := false
var _last_used_ms := 0


func _init(p_profile: PathProfile) -> void:
	profile = p_profile
	_timer = randf() * repath_interval    # spread mobs out so they don't all search together


static func cell_of(p: Vector3) -> Vector3i:
	return Vector3i(floori(p.x), floori(p.y + 0.1), floori(p.z))


func clear() -> void:
	path.clear()
	_i = 1
	_goal = Vector3i(0, -99999, 0)


## Returns the flat (y = 0) direction to walk this frame, or Vector3.ZERO to stand still.
## stop_within: how close (in blocks) counts as "arrived".
func steer(body: Node3D, target: Vector3, delta: float, stop_within := 1.0) -> Vector3:
	needs_jump = false
	var now := Time.get_ticks_msec()
	if now - _last_used_ms > 1000:
		clear()    # we haven't been steering for a while; the old path is stale
	_last_used_ms = now

	var pos := body.global_position
	var here := cell_of(pos)
	var goal := cell_of(target)
	_timer -= delta
	_track_stuck(pos, delta)

	if _timer <= 0.0:
		var goal_moved := Vector3(goal - _goal).length() > 1.5
		var finished := _i >= path.size()
		if (goal_moved or finished or _stuck) and _search_slot():
			var res := Pathfinder.find(here, Pathfinder.snap_to_ground(goal, profile), profile, stop_within)
			path = res.path
			_i = 1
			_goal = goal
			_stuck = false
			_timer = repath_interval

	# Advance past waypoints we've reached.
	var flat := Vector3.ZERO
	while _i < path.size():
		var wp := path[_i]
		flat = Vector3(wp.x + 0.5 - pos.x, 0.0, wp.z + 0.5 - pos.z)
		if flat.length() < waypoint_radius and absi(wp.y - here.y) <= 1:
			_i += 1
		else:
			break

	if _i >= path.size():
		_wants_move = false
		return _direct(pos, target, stop_within)    # no path (or finished it): straight at it, but stop in range

	needs_jump = path[_i].y > here.y and flat.length() < 1.3
	_wants_move = true
	return flat.normalized()


func _direct(pos: Vector3, target: Vector3, stop_within: float) -> Vector3:
	var v := target - pos
	v.y = 0.0
	if v.length() < stop_within:
		return Vector3.ZERO
	_wants_move = true
	return v.normalized()


## "I meant to move for half a second and barely did" -> flag it so the next check repaths.
func _track_stuck(pos: Vector3, delta: float) -> void:
	_stuck_timer += delta
	if _stuck_timer >= 0.5:
		_stuck_timer = 0.0
		_stuck = _wants_move and pos.distance_to(_last_pos) < 0.1
		_last_pos = pos


static func _search_slot() -> bool:
	var f := Engine.get_physics_frames()
	if f != _frame:
		_frame = f
		_used = 0
	if _used >= MAX_SEARCHES_PER_FRAME:
		return false
	_used += 1
	return true
