# overlay_manager.gd (on a CanvasLayer, or an Autoload that creates one)
extends CanvasLayer

var _active: Dictionary[StringName, TextureRect] = {}

func show_overlay(o: ScreenOverlay) -> void:
	var rect := _active.get(o.id) as TextureRect
	if rect == null:
		rect = TextureRect.new()
		rect.texture = o.texture
		rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		rect.stretch_mode = TextureRect.STRETCH_SCALE
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rect.material = o.material
		rect.z_index = o.layer_order
		rect.modulate = Color(o.tint, 0.0)
		add_child(rect)
		_active[o.id] = rect
	create_tween().tween_property(rect, "modulate:a", o.tint.a, o.fade_in)

func hide_overlay(o: ScreenOverlay) -> void:
	var rect := _active.get(o.id) as TextureRect
	if rect == null:
		return
	var tw := create_tween()
	tw.tween_property(rect, "modulate:a", 0.0, o.fade_out)
	tw.tween_callback(rect.queue_free)
	_active.erase(o.id)
