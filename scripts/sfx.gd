extends Node

var _cache := {}   # "blocks/stone/break" -> Array of AudioStream

## Loads res://audio/<name>1.ogg, <name>2.ogg, ... so you can add variants just by dropping files in.
func _variants(sound_name: String) -> Array:
	if _cache.has(sound_name): return _cache[sound_name]
	var list := []
	var i := 1
	while ResourceLoader.exists("res://sounds/%s%d.ogg" % [sound_name, i]):
		list.append(load("res://sounds/%s%d.ogg" % [sound_name, i]))
		i += 1
	_cache[sound_name] = list
	return list

func play_at(sound_name: String, pos: Vector3, parent: Node, volume_db := 0.0, pitch_var := 0.1) -> void:
	var v := _variants(sound_name)
	if v.is_empty(): return
	var p := AudioStreamPlayer3D.new()
	p.bus = "SFX"
	p.stream = v.pick_random()
	p.volume_db = volume_db
	p.pitch_scale = randf_range(1.0 - pitch_var, 1.0 + pitch_var)   # slight pitch change stops it sounding robotic
	p.max_distance = 24.0
	p.finished.connect(p.queue_free)
	parent.add_child(p)
	p.global_position = pos
	p.play()
