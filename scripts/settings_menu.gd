extends PanelContainer
## Attach this to the SettingsMenu node in HUD.tscn (the PanelContainer that hud.gd calls %SettingsMenu).
##
## It hides the six placeholder buttons that are in the scene and builds real pages instead:
## Graphics (Global.settings) and Gameplay (the game rules of the world). Controls are made from code,
## so adding a setting is one line in _build_graphics() or one rule in GameRule.CATEGORIES.
## Every control writes straight to the setting, there is no Apply button.

const FONT_SIZE := 28
const DIM := Color(1, 1, 1, 0.45)

var _tabs: VBoxContainer
var _page: VBoxContainer
var _current := "Graphics"


func _ready() -> void:
	var placeholder := get_node_or_null("MarginContainer")
	if placeholder: placeholder.hide()
	custom_minimum_size = Vector2(980, 640)

	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 24)
	add_child(margin)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	margin.add_child(row)

	_tabs = VBoxContainer.new()
	_tabs.add_theme_constant_override("separation", 16)
	row.add_child(_tabs)
	for tab_name in ["Graphics", "Gameplay"]:
		var b := Button.new()
		b.text = tab_name
		b.custom_minimum_size = Vector2(220, 0)
		b.add_theme_font_size_override("font_size", FONT_SIZE)
		b.pressed.connect(_show_page.bind(tab_name))
		_tabs.add_child(b)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	row.add_child(scroll)
	_page = VBoxContainer.new()
	_page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_page.add_theme_constant_override("separation", 10)
	scroll.add_child(_page)

	# Rebuild every time the menu opens, so it shows rules changed by /gamerule in the meantime.
	visibility_changed.connect(func() -> void:
		if visible: _show_page(_current))


func _show_page(page_name: String) -> void:
	_current = page_name
	for c in _page.get_children():
		c.queue_free()
	match page_name:
		#  "Player Options": _build_player_customization()
		"Graphics": _build_graphics()
		"Gameplay": _build_gameplay()
	# Wait a frame for the new controls to exist, then give the first one focus for gamepads.
	await get_tree().process_frame
	if not visible: return
	for c in _page.get_children():
		var focusable := _first_focusable(c)
		if focusable != null:
			focusable.grab_focus()
			return


func _first_focusable(node: Node) -> Control:
	if node is Control and node.focus_mode == Control.FOCUS_ALL and not (node is Button and node.disabled):
		return node
	for c in node.get_children():
		var f := _first_focusable(c)
		if f != null: return f
	return null


# --- Customization ----------------------------------------------------------------------------------------

func _build_player_customization() -> void:
	var username := LineEdit.new()
	username.theme = load("res://assets/themes/mojangles.tres")
	#username.text_submitted.connect()
	#fullscreen.button_pressed = Global.settings["fullscreen"]
	#fullscreen.toggled.connect(func(on: bool) -> void: Global.set_setting("fullscreen", on))
	#_add_row("Fullscreen", fullscreen)
#
	#var quality := OptionButton.new()
	#for q in ["Low", "Medium", "High"]:
	#	quality.add_item(q)
	#quality.selected = Global.settings["quality"]
	#quality.item_selected.connect(func(i: int) -> void: Global.set_setting("quality", i))
	#_add_row("Graphics quality", quality)
#
	#var scale_box := HBoxContainer.new()
	#var scale_label := Label.new()
	#var scale_slider := HSlider.new()
	#scale_slider.min_value = 1
	#scale_slider.max_value = 6
	#scale_slider.step = 1
	#scale_slider.custom_minimum_size = Vector2(200, 0)
	#scale_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	#scale_slider.value = Global.settings["ui_scale"]
	#scale_label.text = str(int(scale_slider.value))
	#scale_slider.value_changed.connect(func(v: float) -> void:
	#	scale_label.text = str(int(v))
	#	Global.set_setting("ui_scale", int(v)))
	#scale_box.add_child(scale_slider)
	#scale_box.add_child(scale_label)
	#_add_row("UI scale", scale_box)
#
	#var split := OptionButton.new()
	#split.add_item("Side by side", Global.Ori.X)
	#split.add_item("Stacked", Global.Ori.Y)
	#split.selected = split.get_item_index(Global.settings["splitscreen_orientation"])
	#split.item_selected.connect(func(i: int) -> void:
	#	Global.set_setting("splitscreen_orientation", split.get_item_id(i)))
	#_add_row("Splitscreen (2 players)", split)





# --- Graphics ----------------------------------------------------------------------------------------

func _build_graphics() -> void:
	var fullscreen := CheckButton.new()
	fullscreen.button_pressed = Global.settings["fullscreen"]
	fullscreen.toggled.connect(func(on: bool) -> void: Global.set_setting("fullscreen", on))
	_add_row("Fullscreen", fullscreen)

	var quality := OptionButton.new()
	for q in ["Low", "Medium", "High"]:
		quality.add_item(q)
	quality.selected = Global.settings["quality"]
	quality.item_selected.connect(func(i: int) -> void: Global.set_setting("quality", i))
	_add_row("Graphics quality", quality)

	var scale_box := HBoxContainer.new()
	var scale_label := Label.new()
	var scale_slider := HSlider.new()
	scale_slider.min_value = 1
	scale_slider.max_value = 6
	scale_slider.step = 1
	scale_slider.custom_minimum_size = Vector2(200, 0)
	scale_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	scale_slider.value = Global.settings["ui_scale"]
	scale_label.text = str(int(scale_slider.value))
	scale_slider.value_changed.connect(func(v: float) -> void:
		scale_label.text = str(int(v))
		Global.set_setting("ui_scale", int(v)))
	scale_box.add_child(scale_slider)
	scale_box.add_child(scale_label)
	_add_row("UI scale", scale_box)

	var split := OptionButton.new()
	split.add_item("Side by side", Global.Ori.X)
	split.add_item("Stacked", Global.Ori.Y)
	split.selected = split.get_item_index(Global.settings["splitscreen_orientation"])
	split.item_selected.connect(func(i: int) -> void:
		Global.set_setting("splitscreen_orientation", split.get_item_id(i)))
	_add_row("Splitscreen (2 players)", split)


# --- Gameplay: the game rules --------------------------------------------------------------------------

func _build_gameplay() -> void:
	var rules := _rules()
	if rules == null:
		_page.add_child(_label("No world is loaded."))
		return
	for category: Array in GameRule.CATEGORIES:
		var header := _label(category[0])
		header.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2))
		_page.add_child(header)
		for rule: StringName in category[1]:
			_add_rule_row(rules, rule)


func _add_rule_row(rules: GameRule, rule: StringName) -> void:
	var control: Control
	if typeof(rules.get(rule)) == TYPE_BOOL:
		var check := CheckButton.new()
		check.button_pressed = rules.get(rule)
		check.toggled.connect(func(on: bool) -> void: rules.set_rule(rule, on))
		control = check
	else:
		var spin := SpinBox.new()
		var r := rules.range_of(rule)
		spin.min_value = r.x
		spin.max_value = r.y
		spin.rounded = true
		spin.value = rules.get(rule)
		spin.value_changed.connect(func(v: float) -> void: rules.set_rule(rule, int(v)))
		control = spin
	var text := String(rule).capitalize()
	var row := _add_row(text, control)
	if not rules.is_implemented(rule):
		# Still stored, saved and settable with /gamerule, but nothing in the game reads it yet.
		row.get_child(0).add_theme_color_override("font_color", DIM)
		row.tooltip_text = "Nothing in the game uses this rule yet."


## The world's GameRule. The HUD already knows its world (hud.gd: `world`), but that node is not
## ready yet when this script is, so it is looked up when a page is built.
func _rules() -> GameRule:
	var hud := get_parent()
	var w = hud.get("world")
	return w.rules if w != null else null


# --- Little helpers ------------------------------------------------------------------------------------

func _add_row(text: String, control: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	var label := _label(text)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	row.add_child(control)
	_page.add_child(row)
	return row


func _label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", FONT_SIZE)
	return l
