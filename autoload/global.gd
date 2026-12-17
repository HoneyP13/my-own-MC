extends Node

## Emitted by set_setting() whenever a setting actually changes. Listeners: world.gd (splitscreen
## layout), hud.gd (ui_scale). fullscreen and quality are applied right here.
signal settings_changed(key: String, value)

enum Preset { LOW, MEDIUM, HIGH }
enum Ori { X, Y }

## The HUD scene is drawn for this ui_scale, so 4 means "exactly as authored".
const BASE_UI_SCALE := 4
const SETTINGS_FILE := "user://settings.cfg"

## What each quality preset changes. `render_scale` is the 3D resolution (the HUD stays sharp),
## `ssao` needs the Forward+ or Mobile renderer and is ignored by Compatibility.
const QUALITY := {
	Preset.LOW:    {"msaa": Viewport.MSAA_DISABLED, "render_scale": 0.75, "shadow_atlas": 1024, "sun_shadow": 1024, "ssao": false},
	Preset.MEDIUM: {"msaa": Viewport.MSAA_2X, "render_scale": 1.0, "shadow_atlas": 2048, "sun_shadow": 2048, "ssao": false},
	Preset.HIGH:   {"msaa": Viewport.MSAA_4X, "render_scale": 1.0, "shadow_atlas": 4096, "sun_shadow": 4096, "ssao": true},
}

var save_path: String
var main_input_keyboard: bool = true
var player_settings := {}
var settings := {
	"fullscreen": false,
	"quality": Preset.MEDIUM,
	"ui_scale": 4,
	"splitscreen_orientation": Ori.Y,
}


func _ready() -> void:
	_load_settings()
	settings_changed.connect(_apply_setting)
	for key in settings:
		_apply_setting(key, settings[key])


## F11 works on every screen, so no scene needs its own fullscreen code.
func _input(event: InputEvent) -> void:
	if event.is_action_pressed("fullscreen toggle"):
		toggle_fullscreen()


## Change settings through this, not Global.settings["x"] = ..., so listeners get told and the choice is saved.
func set_setting(key: String, value) -> void:
	if settings.get(key) == value: return
	settings[key] = value
	settings_changed.emit(key, value)
	_save_settings()


## F11 and the fullscreen button. Looks at the real window first, because the player can leave
## fullscreen in other ways (Alt+Enter, the window manager) and the stored value would be wrong.
func toggle_fullscreen() -> void:
	var is_full := get_window().mode == Window.MODE_FULLSCREEN
	settings["fullscreen"] = is_full
	set_setting("fullscreen", not is_full)


## 1.0 when ui_scale is the 4 the HUD was drawn for.
func ui_factor() -> float:
	return float(settings["ui_scale"]) / BASE_UI_SCALE


## Puts the current quality preset on a viewport (each splitscreen player has their own) and, if given, the
## environment its camera uses. World calls this for every new player; changing the setting calls it for everyone.
func apply_quality(vp: Viewport, env: Environment = null) -> void:
	var q: Dictionary = QUALITY[settings["quality"]]
	vp.msaa_3d = q["msaa"]
	vp.scaling_3d_scale = q["render_scale"]
	vp.positional_shadow_atlas_size = q["shadow_atlas"]
	if env != null:
		env.ssao_enabled = q["ssao"]


func _apply_setting(key: String, value) -> void:
	match key:
		"fullscreen":
			get_window().mode = Window.MODE_FULLSCREEN if value else Window.MODE_WINDOWED
		"quality":
			RenderingServer.directional_shadow_atlas_set_size(QUALITY[value]["sun_shadow"], true)
			apply_quality(get_viewport())
			for p in get_tree().get_nodes_in_group(&"players"):
				var vp: Viewport = p.get_viewport()
				var cam := vp.get_camera_3d()
				apply_quality(vp, cam.environment if cam != null else null)


func _save_settings() -> void:
	var cfg := ConfigFile.new()
	for key in settings:
		cfg.set_value("settings", key, settings[key])
	cfg.save(SETTINGS_FILE)


func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_FILE) != OK: return
	for key in settings:
		var saved = cfg.get_value("settings", key, null)
		if typeof(saved) == typeof(settings[key]):
			settings[key] = saved


## The icon sits next to its save file, so every world gets its own:
## user://world.dat -> user://world_icon.png
func icon_path_for(world_save_path: String) -> String:
	return world_save_path.get_basename() + "_icon.png"

func save_icon(img: Image) -> void:
	if save_path.is_empty(): return
	img.save_png(icon_path_for(save_path))
