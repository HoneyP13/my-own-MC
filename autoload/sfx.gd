extends Node

var _cache := {}

func _variants(sound_name: String) -> Array:
	if _cache.has(sound_name): return _cache[sound_name]
	var list := []
	var base := "res://sounds/%s" % sound_name
	if ResourceLoader.exists(base + ".ogg"):
		list.append(load(base + ".ogg"))          # unnumbered file
	for i in range(0, 20):                         # tolerate gaps / start at 0
		var path := "%s%d.ogg" % [base, i]
		if ResourceLoader.exists(path):
			list.append(load(path))
	if list.is_empty():
		push_warning("Sfx: no sound found for '%s' (looked in %s*.ogg)" % [sound_name, base])
	_cache[sound_name] = list
	return list

func play_at(sound_name: String, pos: Vector3, parent: Node, volume_db := 0.0, pitch_var := 0.1) -> void:
	var v := _variants(sound_name)
	if v.is_empty(): return
	var p := AudioStreamPlayer3D.new()
	p.bus = "SFX" if AudioServer.get_bus_index("SFX") != -1 else "Master"
	p.stream = v.pick_random()
	p.volume_db = volume_db
	p.pitch_scale = randf_range(1.0 - pitch_var, 1.0 + pitch_var)
	p.max_distance = 24.0
	p.finished.connect(p.queue_free)
	parent.add_child(p)
	p.global_position = pos
	p.play()
