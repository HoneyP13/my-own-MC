extends Node


var save_icons: Array[Image]
var save_path: String
signal settings_changed(value)
var main_input_keyboard: bool = true
var settings := {
	"fullscreen": false,
	"quality": Preset.MEDIUM,
	"ui_scale": 4,
	"splitscreen_orientation": Ori.Y,
}:
	set(value):
		settings = value
		settings_changed.emit()
enum Preset { LOW, MEDIUM, HIGH }
enum Ori { X, Y }

func ajdust_ui_scale(scale: int) -> void:
	match scale:
		1: pass
		2: pass
		3: pass
		4: pass


func save_capture() -> void:
	for i in save_icons:
		i.save_png("user://save_icon.png")
