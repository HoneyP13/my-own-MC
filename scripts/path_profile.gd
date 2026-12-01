class_name PathProfile
extends Resource
## "What can THIS kind of mob do?" The pathfinder reads only this, so a new mob type is just
## a new set of numbers (or two small callables), never a change to the algorithm.

## Body height in blocks. Zombie / villager / player = 2.
@export var height := 2
## How many blocks it can hop up in one move (1 = like the player).
@export var max_step_up := 1
## How far it is willing to drop to follow a path. 3 = vanilla "safe fall".
@export var max_drop := 3
@export var can_swim := false
@export var allow_diagonals := true

@export_group("Costs")
## Cost of one flat step. Everything else is relative to this.
@export var step_cost := 1.0
@export var jump_cost := 1.5
## Extra cost per block fallen.
@export var fall_cost := 1.0
## Extra cost for entering water (only matters if can_swim). High = "avoid unless necessary".
@export var water_cost := 4.0

@export_group("Limits")
## Search budget. If the goal isn't found within this many cells, the mob walks toward the
## closest cell it did reach and searches again a moment later.
@export var max_nodes := 500

## Optional hooks for mob-specific rules. Set these from code, e.g.
##   profile.blocked_fn = func(c: Vector3i) -> bool: return world.is_cactus(c)
##   profile.extra_cost_fn = func(c: Vector3i) -> float: return 5.0 if world.is_farmland(c + Vector3i.DOWN) else 0.0
var blocked_fn := Callable()       # (cell) -> bool   true = never enter / stand on this cell
var extra_cost_fn := Callable()    # (cell) -> float  added to the cost of entering this cell


func is_blocked(c: Vector3i) -> bool:
	return blocked_fn.is_valid() and blocked_fn.call(c)


func extra_cost(c: Vector3i) -> float:
	return extra_cost_fn.call(c) if extra_cost_fn.is_valid() else 0.0


static func from_dict(d: Dictionary) -> PathProfile:
	var p := PathProfile.new()
	for key: String in d:
		p.set(key, d[key])
	return p
