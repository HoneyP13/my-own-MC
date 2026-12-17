class_name LoadingScreen
extends CanvasLayer
## A full-screen loading overlay built entirely in code (no .tscn needed).
##
## Two uses:
##   1. Menu -> game:   LoadingScreen.new() -> add_child() -> load_scene("res://scenes/world.tscn")
##      Loads the scene on a background thread, shows real progress, then switches to it.
##   2. Inside world.gd: add_child(LoadingScreen.new()), call set_status(text, 0..1) as you work,
##      then finish() to fade it out.

var _root: ColorRect
var _bar: ProgressBar
var _label: Label
var _target := 0.0      # where the bar is heading (0..1)
var _shown := 0.0       # where it is now; it only ever moves forward, so it never jumps back
var _scene_path := ""

const MOJANG := preload("uid://bwjec6bnp2b4i")

func _init() -> void:
	layer = 100                                   # above every HUD / split-screen viewport
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_root = ColorRect.new()
	_root.color = Color(0.859, 0.122, 0.161)
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP   # nothing underneath can be clicked while loading
	add_child(_root)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(center)

	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(420, 0)
	box.add_theme_constant_override("separation", 12)
	center.add_child(box)

	var title := HBoxContainer.new()
	title.add_theme_constant_override("separation", 0)
	title.set_anchors_preset(Control.PRESET_CENTER)
	var moj := NinePatchRect.new()
	moj.texture = MOJANG
	moj.region_rect = Rect2(0.0, 0.0, 512.0, 256.0)
	moj.custom_minimum_size = Vector2(512.0, 256.0)
	title.add_child(moj)
	var ang := NinePatchRect.new()
	ang.texture = MOJANG
	ang.region_rect = Rect2(0.0, 256.0, 512.0, 256.0)
	ang.custom_minimum_size = Vector2(512.0, 256.0)
	title.add_child(ang)
	box.add_child(title)

	_bar = ProgressBar.new()
	_bar.min_value = 0.0
	_bar.max_value = 1.0
	_bar.step = 0.0
	_bar.show_percentage = false
	_bar.custom_minimum_size = Vector2(0, 14)
	var pg := StyleBoxFlat.new()
	pg.bg_color = Color("ffffff")
	_bar.add_theme_stylebox_override("fill", pg)
	var bg := StyleBoxFlat.new()
	bg.draw_center = false
	bg.set_border_width_all(2)
	bg.corner_detail = 1
	bg.border_color = Color("ffffff")
	bg.set_expand_margin_all(4)
	_bar.add_theme_stylebox_override("background", bg)
	box.add_child(_bar)

	_label = Label.new()
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.modulate = Color(0.918, 0.929, 0.929, 1.0)
	_label.theme = load("res://assets/themes/mojangles.tres")
	_label.add_theme_font_size_override("font_size", 20)
	box.add_child(_label)


func set_status(text: String, progress: float) -> void:
	if _label: _label.text = text
	_target = maxf(_target, clampf(progress, 0.0, 1.0))


func _process(delta: float) -> void:
	_shown = minf(_target, _shown + delta * 1.2)   # ease toward the target instead of snapping
	if _bar: _bar.value = _shown
	if _scene_path != "":
		_poll_scene()


## Starts loading `path` on background threads; switches to it when it's ready.
func load_scene(path: String) -> void:
	_scene_path = path
	set_status("Loading game...", 0.0)
	ResourceLoader.load_threaded_request(path, "", true)   # true = use sub-threads


func _poll_scene() -> void:
	var progress := []
	match ResourceLoader.load_threaded_get_status(_scene_path, progress):
		ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			set_status("Loading game...", progress[0] if not progress.is_empty() else 0.0)
		ResourceLoader.THREAD_LOAD_LOADED:
			var packed := ResourceLoader.load_threaded_get(_scene_path) as PackedScene
			_scene_path = ""
			set_status("Starting...", 1.0)
			get_tree().change_scene_to_packed(packed)
		_:   # FAILED / INVALID_RESOURCE
			_label.text = "Couldn't load the game (see the Output panel)."
			_scene_path = ""


## Fills the bar and fades the overlay away, then removes it.
func finish() -> void:
	set_process(false)
	_bar.value = 1.0
	var t := create_tween()
	t.tween_property(_root, "modulate:a", 0.0, 0.35)
	t.tween_callback(queue_free)
