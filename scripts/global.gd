extends Node

## Emitted by set_setting() whenever a setting actually changes.
signal settings_changed(key: String, value)

enum Preset { LOW, MEDIUM, HIGH }
enum Ori { X, Y }

var save_path: String
var main_input_keyboard: bool = true
var player_settings := {}
var settings := {
	"fullscreen": false,
	"quality": Preset.MEDIUM,
	"ui_scale": 4,
	"splitscreen_orientation": Ori.Y,
}

## Change settings through this, not Global.settings["x"] = ..., so listeners get told.
func set_setting(key: String, value) -> void:
	if settings.get(key) == value: return
	settings[key] = value
	settings_changed.emit(key, value)

func ajdust_ui_scale(scale: int) -> void:
	match scale:
		1: pass
		2: pass
		3: pass
		4: pass


## The icon sits next to its save file, so every world gets its own:
## user://world.dat -> user://world_icon.png
func icon_path_for(world_save_path: String) -> String:
	return world_save_path.get_basename() + "_icon.png"

func save_icon(img: Image) -> void:
	if save_path.is_empty(): return
	img.save_png(icon_path_for(save_path))
