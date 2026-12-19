class_name Weather
extends Node
## Rain and thunder, vanilla-style: two independent timers (rain, thunder) that flip on and off.
## Thunder only shows while it is raining. The *_level values fade 0..1 over ~5 seconds so the
## sky darkens gradually instead of snapping.
##
## Everything else (sky colour, clouds, rain particles, sky-light dimming) just READS this node.

signal weather_changed(raining: bool, thundering: bool)
signal lightning_struck(position: Vector3)

# Vanilla durations are in ticks (20/s); converted to seconds here.
const CLEAR_TIME := Vector2(12000.0, 180000.0) / 20.0
const RAIN_TIME := Vector2(12000.0, 24000.0) / 20.0
const THUNDER_CLEAR_TIME := Vector2(12000.0, 180000.0) / 20.0
const THUNDER_TIME := Vector2(3600.0, 15600.0) / 20.0
const FADE_SPEED := 0.2             # 0.01 per tick = 5 seconds for a full fade
const LIGHTNING_EVERY := Vector2(6.0, 30.0)    # seconds between strikes while thundering
const LIGHTNING_RADIUS := 64.0

## Turn off for the "doWeatherCycle" gamerule. /weather and set_weather() still work.
var cycle_enabled := true
## Who lightning aims near (set this to the first player).
var focus: Node3D

var raining := false
var thundering := false
var rain_level := 0.0       # 0..1, smoothed
var thunder_level := 0.0    # 0..1, smoothed
var flash := 0.0            # 0..1, spikes on lightning and decays

var _rain_timer := randf_range(CLEAR_TIME.x, CLEAR_TIME.y)
var _thunder_timer := randf_range(THUNDER_CLEAR_TIME.x, THUNDER_CLEAR_TIME.y)
var _lightning_timer := 10.0


func _process(delta: float) -> void:
	if cycle_enabled:
		_tick_timers(delta)
	rain_level = move_toward(rain_level, 1.0 if raining else 0.0, FADE_SPEED * delta)
	thunder_level = move_toward(thunder_level, 1.0 if thundering else 0.0, FADE_SPEED * delta)
	flash = move_toward(flash, 0.0, delta * 4.0)
	if thundering and rain_level > 0.9:
		_lightning_timer -= delta
		if _lightning_timer <= 0.0:
			_lightning_timer = randf_range(LIGHTNING_EVERY.x, LIGHTNING_EVERY.y)
			_strike()


# --- Public API -------------------------------------------------------------------

## How stormy the sky looks, 0..1. Rain and thunder both contribute.
func overcast() -> float:
	return clampf(rain_level * 0.8 + thunder_level * rain_level * 0.2, 0.0, 1.0)


## Thunder you can actually see/hear: it needs rain too.
func thunder_amount() -> float:
	return thunder_level * rain_level


## How many sky-light levels (0..15 scale) the storm removes. Tune the two numbers to taste.
func sky_darken_levels() -> float:
	return rain_level * 3.0 + thunder_amount() * 2.0


func set_clear(duration := -1.0) -> void:
	_set_weather(false, false, duration if duration > 0.0 else randf_range(CLEAR_TIME.x, CLEAR_TIME.y), 0.0)


func set_rain(duration := -1.0) -> void:
	_set_weather(true, false, duration if duration > 0.0 else randf_range(RAIN_TIME.x, RAIN_TIME.y), 0.0)


func set_thunder(duration := -1.0) -> void:
	var d := duration if duration > 0.0 else randf_range(THUNDER_TIME.x, THUNDER_TIME.y)
	_set_weather(true, true, d, d)


## Sleeping through the night clears the weather.
func on_slept() -> void:
	if raining or thundering:
		set_clear()


func to_dict() -> Dictionary:
	return {"raining": raining, "thundering": thundering, "rain_timer": _rain_timer,
			"thunder_timer": _thunder_timer, "rain_level": rain_level, "thunder_level": thunder_level}


func from_dict(d: Dictionary) -> void:
	raining = d.get("raining", false)
	thundering = d.get("thundering", false)
	_rain_timer = d.get("rain_timer", _rain_timer)
	_thunder_timer = d.get("thunder_timer", _thunder_timer)
	rain_level = d.get("rain_level", 0.0)
	thunder_level = d.get("thunder_level", 0.0)


# --- Internals ---------------------------------------------------------------------

func _set_weather(p_rain: bool, p_thunder: bool, rain_time: float, thunder_time: float) -> void:
	raining = p_rain
	thundering = p_thunder
	_rain_timer = rain_time
	_thunder_timer = thunder_time if p_thunder else randf_range(THUNDER_CLEAR_TIME.x, THUNDER_CLEAR_TIME.y)
	weather_changed.emit(raining, thundering)


func _tick_timers(delta: float) -> void:
	var changed := false
	_rain_timer -= delta
	if _rain_timer <= 0.0:
		raining = not raining
		_rain_timer = randf_range(RAIN_TIME.x, RAIN_TIME.y) if raining else randf_range(CLEAR_TIME.x, CLEAR_TIME.y)
		changed = true
	_thunder_timer -= delta
	if _thunder_timer <= 0.0:
		thundering = not thundering
		_thunder_timer = randf_range(THUNDER_TIME.x, THUNDER_TIME.y) if thundering else randf_range(THUNDER_CLEAR_TIME.x, THUNDER_CLEAR_TIME.y)
		changed = true
	if changed:
		weather_changed.emit(raining, thundering)


func _strike() -> void:
	var origin := focus.global_position if focus != null else Vector3.ZERO
	var a := randf() * TAU
	var r := sqrt(randf()) * LIGHTNING_RADIUS
	flash = 1.0
	lightning_struck.emit(origin + Vector3(cos(a) * r, 0.0, sin(a) * r))
