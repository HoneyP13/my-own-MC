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

enum UI { MAIN, SAVES, SETTINGS, EDIT }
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
	if uses_gamepad: singleplayer_button.grab_focus()
	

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
	if event.is_action_pressed("fullscreen toggle"):
		var f : bool = Global.settings["fullscreen"]
		get_window().mode = Window.MODE_WINDOWED if f else Window.MODE_FULLSCREEN
		Global.settings["fullscreen"] = false if f else true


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
	get_tree().change_scene_to_file("res://scenes/world.tscn")


func _on_play_selected_world_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/world.tscn")


func _on_back_pressed() -> void:
	if ui_state != UI.MAIN: set_ui_state(UI.MAIN)
	if uses_gamepad: quit_game_button.grab_focus()
