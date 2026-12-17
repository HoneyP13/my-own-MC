class_name TickManager
extends Node
## Java's /tick: how fast the game runs, and whether it is frozen.
##
## RATE speeds the whole game up or slows it down (Engine.time_scale), player included, just like
## a lagging Java server. 20 ticks per second is normal.
##
## FREEZE is different: the player can still walk, look and build, but everything that "ticks"
## stops. Mobs stand still in mid-stride, furnaces stop cooking, the clock stops, nothing spawns.
## Those systems ask `running` once per frame (or multiply their delta by sim_delta()).
##
## Add it as a child of the world in _ready(), before anything that might ask it a question.

signal frozen_changed(is_frozen: bool)
signal rate_changed(new_rate: float)

const NORMAL_RATE := 20.0
const TICK_SECONDS := 1.0 / NORMAL_RATE
const MIN_RATE := 1.0
## Godot runs at most 8 physics steps per frame (Project Settings > Physics > Common > Max Physics
## Steps Per Frame), so about 60 * 8 / 3 = 160 ticks a second is as fast as it can go.
const MAX_RATE := 160.0

var rate := NORMAL_RATE
var frozen := false
## True on every frame the world should advance. Always true unless frozen (or in the middle of a /tick step).
var running := true
var _step_left := 0.0


func _init() -> void:
	# Run before everything else, so `running` is already up to date when mobs and the world read it.
	process_priority = -1000
	process_physics_priority = -1000


func _exit_tree() -> void:
	Engine.time_scale = 1.0   # leaving the world (Save & Quit) must not leave the main menu in slow motion


func _physics_process(delta: float) -> void:
	if not frozen:
		running = true
	elif _step_left > 0.0001:
		_step_left -= delta
		running = true
	else:
		running = false


## `delta` if the world is running this frame, 0 if it's frozen.
func sim_delta(delta: float) -> float:
	return delta if running else 0.0


## Returns the rate it ended up using, which differs from `new_rate` if that was out of range.
func set_rate(new_rate: float) -> float:
	rate = clampf(new_rate, MIN_RATE, MAX_RATE)
	Engine.time_scale = rate / NORMAL_RATE
	rate_changed.emit(rate)
	return rate


func set_frozen(value: bool) -> void:
	if frozen == value:
		return
	frozen = value
	_step_left = 0.0
	running = not value
	frozen_changed.emit(value)


## Runs the frozen world for `ticks` ticks, then freezes it again. Does nothing unless frozen.
func step(ticks: int) -> bool:
	if not frozen:
		return false
	_step_left += maxi(ticks, 1) * TICK_SECONDS
	return true


func describe() -> String:
	return "%.1f ticks per second%s" % [rate, " (frozen)" if frozen else ""]
