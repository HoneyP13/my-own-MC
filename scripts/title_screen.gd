extends Control

@onready var world_select: Button = $WorldMenu/VBoxContainer/TextureRect3/MarginContainer/Button2
@onready var singleplayer_button: Button = $TitleScreen/CenterContainer/VBoxContainer2/Button
@onready var quit_game_button: Button = $TitleScreen/CenterContainer/VBoxContainer2/HBoxContainer/Button2
@onready var title_screen: Control = $TitleScreen
@onready var save_select: Control = $WorldMenu
@onready var edit_world: Button = $WorldMenu/VBoxContainer/MarginContainer/VBoxContainer/HBoxContainer2/Button
@onready var world_icon: TextureRect = $WorldMenu/VBoxContainer/TextureRect3/MarginContainer/World/HBoxContainer/TextureRect
@onready var play_world: Button = $WorldMenu/VBoxContainer/MarginContainer/VBoxContainer/HBoxContainer/Button
@onready var delete_world: Button = $WorldMenu/VBoxContainer/MarginContainer/VBoxContainer/HBoxContainer2/Button2
@onready var create_world: Button = $WorldMenu/VBoxContainer/MarginContainer/VBoxContainer/HBoxContainer/Button2
@onready var panorama: SubViewportContainer = $Panorama
@onready var cam: Camera3D = $Panorama/SubViewport/Camera3D
@onready var splash: Label = $TitleScreen/Label

enum UI { MAIN, SAVES, SETTINGS, EDIT, LANGUAGES, FRIENDS, REALMS, ACCESSIBILTY, ONLINE}
var ui_state := UI.MAIN
var save_names: Array
var selected_world = null
var uses_gamepad := false


func _ready() -> void:
	# Same path Global.save_icon() writes to. Global.save_path is only set once a world is picked,
	# so fall back to the one world this menu lists.
	var save := Global.save_path if not Global.save_path.is_empty() else "user://world_save.dat"
	var icon_path := Global.icon_path_for(save)
	if FileAccess.file_exists(icon_path):
		var img := Image.load_from_file(icon_path)
		if img != null:
			world_icon.texture = ImageTexture.create_from_image(img)
	world_icon.custom_minimum_size = Vector2(128, 128)   # .size gets overwritten by the container
	uses_gamepad = false if Input.get_connected_joypads().is_empty() else true
	set_ui_state(UI.MAIN)
	setup_splash_text()
	if uses_gamepad: singleplayer_button.grab_focus()
	


func setup_splash_text():
	var s := splash
	s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	s.add_theme_color_override("font_color", Color.YELLOW)
	s.text = pick_random_splash()
	var length_factor: float = 76.0 / (s.text.length() + 32.0)
	s.base_scale = length_factor
	s.position = Vector2(Window.get_focused_window().size.x / 2.0 + 123 * length_factor, 69 * length_factor * 1.67)
	s.pivot_offset = Vector2(s.size.x / 2.0, s.size.y / 2.0)
	s.rotation_degrees = -20.0
	
func pick_random_splash() -> String:
	if not FileAccess.file_exists("res://assets/splashes.txt"):
		push_warning("Splash file not found: " + "res://assets/splashes.txt")
		return ""
	
	var file := FileAccess.open("res://assets/splashes.txt", FileAccess.READ)
	var content: String = file.get_as_text()
	
	# Split by newline and skip empty lines
	var lines: PackedStringArray = content.split("\n", false)
	if lines.size() > 0:
		# strip_edges() removes hidden carriage returns (\r) on Windows
		return lines[randi() % lines.size()].strip_edges()
	return ""


func set_ui_state(s: UI):
	var old_state := ui_state
	match s:
		UI.MAIN, UI.SAVES, UI.EDIT:
			title_screen.visible = false if s != UI.MAIN else true
			cam.attributes.set("dof_blur_far_enabled", true if s != UI.MAIN else false)
			save_select.visible = true if s != UI.MAIN else false
			delete_world.disabled = false if s == UI.EDIT else true
			play_world.disabled = false if s == UI.EDIT else true
			edit_world.disabled = false if s == UI.EDIT else true
			if uses_gamepad:
				if s == UI.SAVES: world_select.grab_focus()
				if s == UI.EDIT: play_world.grab_focus()
				if old_state != UI.MAIN and s == UI.MAIN: singleplayer_button.grab_focus()
	ui_state = s


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("accept"):
		var focused := get_viewport().gui_get_focus_owner()
		if focused in [singleplayer_button, quit_game_button, world_select, play_world]:
			if event.device != InputEvent.DEVICE_ID_MOUSE or InputEvent.DEVICE_ID_KEYBOARD:
				Global.main_input_keyboard = false; uses_gamepad = true
			_press_button(focused)
	if event.is_action_pressed("go back"):
		if ui_state != UI.MAIN: set_ui_state(UI.MAIN)
		if uses_gamepad: quit_game_button.grab_focus()


func _on_singleplayer_pressed() -> void:
	set_ui_state(UI.SAVES)


func _on_quit_pressed() -> void:
	get_tree().quit()


func _press_button(btn: BaseButton) -> void:
	if btn == null: return
	if btn.toggle_mode:
		btn.button_pressed = true
	btn.button_down.emit()
	btn.pressed.emit()


func _on_world_pressed() -> void:
	selected_world = "World 1"
	Global.save_path = "user://world_save.dat"
	set_ui_state(UI.EDIT)


func _on_world_icon_pressed() -> void:
	selected_world = "World 1"
	Global.save_path = "user://world_save.dat"
	_start_world()


func _on_play_selected_world_pressed() -> void:
	_start_world()


var _starting := false

## Shows the loading screen and loads the world scene in the background (see loading_screen.gd).
func _start_world() -> void:
	if _starting: return   # a double click / second "accept" press mustn't start it twice
	_starting = true
	var loading := LoadingScreen.new()
	add_child(loading)
	loading.load_scene("res://scenes/world.tscn")


func _on_back_pressed() -> void:
	if ui_state != UI.MAIN: set_ui_state(UI.MAIN)
	if uses_gamepad: quit_game_button.grab_focus()
