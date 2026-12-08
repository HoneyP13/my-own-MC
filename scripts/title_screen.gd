extends Control

@onready var world: Button = $Saves/PanelContainer/Button
@onready var view_saves: Button = $TitleScreen/VBoxContainer2/Button
@onready var to_desktop: Button = $TitleScreen/VBoxContainer2/Button2
@onready var title_screen: CenterContainer = $TitleScreen
@onready var saves: MarginContainer = $Saves
@onready var world_options: HBoxContainer = $Saves/WorldOptions
@onready var texture_rect: TextureRect = $Saves/PanelContainer/Button/HBoxContainer/TextureRect
@onready var play: Button = $Saves/WorldOptions/Button
@onready var edit: Button = $Saves/WorldOptions/Button2
@onready var create: Button = $Saves/WorldOptions/Button3
@onready var bg: Panel = $BG

enum UI { MAIN, SAVES, SETTINGS, EDIT }
var ui_state := UI.MAIN
var save_names: Array
var selected_world = null

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	set_ui_state(UI.MAIN)
	# Same path Global.save_icon() writes to. Global.save_path is only set once a world is picked,
	# so fall back to the one world this menu lists.
	var save := Global.save_path if not Global.save_path.is_empty() else "user://world_save.dat"
	var icon_path := Global.icon_path_for(save)
	if FileAccess.file_exists(icon_path):
		var img := Image.load_from_file(icon_path)
		if img != null:
			texture_rect.texture = ImageTexture.create_from_image(img)
	texture_rect.custom_minimum_size = Vector2(128, 128)   # .size gets overwritten by the container
	view_saves.grab_focus()
	

func set_ui_state(s: UI):
	var old_state := ui_state
	match s:
		UI.MAIN, UI.SAVES, UI.EDIT:
			title_screen.visible = false if s != UI.MAIN else true
			saves.visible = true if s != UI.MAIN else false
			create.visible = true if s == UI.SAVES else false
			play.visible = true if s == UI.EDIT else false
			edit.visible = true if s == UI.EDIT else false
			if s == UI.SAVES: world.grab_focus()
			if s == UI.EDIT: play.grab_focus()
			if old_state != UI.MAIN and s == UI.MAIN: view_saves.grab_focus()
	ui_state = s

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("accept"):
		var focused := get_viewport().gui_get_focus_owner()
		if focused in [view_saves, to_desktop, world, play]:
			if event.device != InputEvent.DEVICE_ID_MOUSE:
				Global.main_input_keyboard = false
			_press_button(focused)
	if event.is_action_pressed("go back"):
		if ui_state != UI.MAIN: set_ui_state(UI.MAIN)
		else: to_desktop.grab_focus()
	if event.is_action_pressed("fullscreen toggle"):
		var f : bool = Global.settings["fullscreen"]
		get_window().mode = Window.MODE_WINDOWED if f else Window.MODE_FULLSCREEN
		Global.settings["fullscreen"] = false if f else true


func _on_play_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/world.tscn")

func _on_singleplayer_pressed() -> void:
	set_ui_state(UI.SAVES)


func _on_quit_pressed() -> void:
	get_tree().quit()


func _on_world_button_toggled(toggled_on: bool) -> void:
	selected_world = "World 1"
	Global.save_path = "user://world_save.dat"
	set_ui_state(UI.EDIT if toggled_on else UI.SAVES)



func _press_button(btn: BaseButton) -> void:
	if btn == null: return
	if btn.toggle_mode:
		btn.button_pressed = true
	btn.button_down.emit()
	btn.pressed.emit()
