extends CanvasLayer

## Which screen is up. This is the ONE place that answers "what's on screen right now?".
## Every panel's visibility, the mouse capture and the pause flag are all worked out from it,
## so they can never disagree with each other. See set_ui_state() / _refresh_ui().
enum UIState { PLAYING, INVENTORY, CHAT, PAUSED, SETTINGS, DEAD, CONTAINER, FURNACE, CREATIVE, CHEST }
enum SlotArea { ARMOR, CRAFTING, RESULT, INVENTORY, HOTBAR, CHEST, FUEL, INPUT, OUTPUT, CRAFTING_TABLE, CREATIVE }
enum InputGlyphs { KEYBOARD_AND_MOUSE, XBOX_360, XBOX_ONE, XBOX_SERIES, DUALSHOCK3, DUALSHOCK4, DUALSENSE,
JOYCON_LEFT, JOYCON_RIGHT, JOYCON_PAIR, JOYCON_2_LEFT, JOYCON_2_RIGHT, JOYCON_2_PAIR, SWITCH_PRO, SWITCH_2_PRO, STEAM_CONTROLLER, GENERIC }

@onready var object_info: Label = $DebugInfo/object_info
@onready var save_quit_button: Button = $MenuBG/PauseMenu/Save
@onready var respawn_button: Button = $DeathScreen/CenterContainer/VBoxContainer/resume
@onready var death_quit_button: Button = $DeathScreen/CenterContainer/VBoxContainer/quit
@onready var world: Node3D = $"../../.."
@onready var player: Player = $"../player"
@onready var health_bar: HBoxContainer = %HealthBar
@onready var hunger_bar: HBoxContainer = %HungerBar
@onready var hud_hot_bar: Control = %GameplayHUD
@onready var hot_bar: HBoxContainer = %HotBar
@onready var hot_bar_highlight: TextureRect = %HotBarHighlight
@onready var inventory_menu: Panel = %InventoryMenu
@onready var player_window: PanelContainer = %PlayerWindow
@onready var armor_slots: VBoxContainer = %ArmorSlots
@onready var inventory_crafting: GridContainer = %InventoryCrafting
@onready var craft_result: TextureRect = %CraftResult
@onready var inv: GridContainer = %Inventory
@onready var inv_hot_bar: HBoxContainer = %InvHotBar
@onready var menu_bg: PanelContainer = %MenuBG
@onready var pause_menu: VBoxContainer = %PauseMenu
@onready var settings_menu: PanelContainer = %SettingsMenu
@onready var debug_info: VBoxContainer = $DebugInfo
@onready var chat: VBoxContainer = %Chat
@onready var chat_history: RichTextLabel = %ChatHistory
@onready var type_interface: LineEdit = %TypeInterface
@onready var death_screen: PanelContainer = %DeathScreen
@onready var creative_inventory: Panel = %CreativeInventory
@onready var creative_grid: GridContainer = $CreativeInventory/VBoxContainer/ScrollContainer/GridContainer
@onready var creative_hot_bar: HBoxContainer = $CreativeInventory/VBoxContainer/HotBar

var ui_state : UIState = UIState.PLAYING
var cursor_item = null          # item name the mouse is holding, or null
var cursor_icon: TextureRect
var block_icons: BlockIcons
signal is_typing_changed(typing: bool)
var is_typing := false:
	set(value):
		is_typing = value
		is_typing_changed.emit(is_typing)

# near is_typing
@onready var vkbs := {"ABC": %UpperVKB, "abc": %LowerVKB, "1&?": %MiscVKB}  # key label -> layout it opens
var vkb_layout := "ABC"


const ABSORBING_FULL = preload("uid://b5qrrappbb6f2")
const ABSORBING_FULL_BLINKING = preload("uid://cwg2nawoqdjh")
const ABSORBING_HALF = preload("uid://6yjy7belgtg5")
const ABSORBING_HALF_BLINKING = preload("uid://bi6plqkk2n5tm")
const ABSORBING_HARDCORE_FULL = preload("uid://b16qxc7vkmvi0")
const ABSORBING_HARDCORE_FULL_BLINKING = preload("uid://dmf0kdpipu7vg")
const ABSORBING_HARDCORE_HALF = preload("uid://pnswsyfpfcvp")
const ABSORBING_HARDCORE_HALF_BLINKING = preload("uid://d26fimia7qhn3")
const CONTAINER = preload("uid://6yk3vou7agms")
const CONTAINER_BLINKING = preload("uid://coulqxwv2rctr")
const CONTAINER_HARDCORE = preload("uid://be0j3nuks5qew")
const CONTAINER_HARDCORE_BLINKING = preload("uid://dx1vaj33inf7l")
const FROZEN_FULL = preload("uid://dibs82x703k5e")
const FROZEN_FULL_BLINKING = preload("uid://h3uk4kqxtvwa")
const FROZEN_HALF = preload("uid://bfyjw75yd1y1r")
const FROZEN_HALF_BLINKING = preload("uid://dcbt8sipgsyiq")
const FROZEN_HARDCORE_FULL = preload("uid://cjje1uqueuo8v")
const FROZEN_HARDCORE_FULL_BLINKING = preload("uid://dni0cty4iuiwc")
const FROZEN_HARDCORE_HALF = preload("uid://blkcdn5gv8v1r")
const FROZEN_HARDCORE_HALF_BLINKING = preload("uid://unuxjf0qtnna")
const FULL = preload("uid://cqi0jl45sk753")
const FULL_BLINKING = preload("uid://dgmwkkyy151q2")
const HALF = preload("uid://cgxlokter7vpl")
const HALF_BLINKING = preload("uid://dgxfwldt582ga")
const HARDCORE_FULL = preload("uid://do32mq04n8kqh")
const HARDCORE_FULL_BLINKING = preload("uid://clq8030xdhgw0")
const HARDCORE_HALF = preload("uid://c3i18msir38at")
const HARDCORE_HALF_BLINKING = preload("uid://d4jrxpkx3we56")
const POISONED_FULL = preload("uid://mrhw6sromos")
const POISONED_FULL_BLINKING = preload("uid://244q4id1m0fm")
const POISONED_HALF = preload("uid://bln4ddmcp2w84")
const POISONED_HALF_BLINKING = preload("uid://bf46tmpn5ne53")
const POISONED_HARDCORE_FULL = preload("uid://cb34k2q7hl7vo")
const POISONED_HARDCORE_FULL_BLINKING = preload("uid://bm3gyvb3xneg")
const POISONED_HARDCORE_HALF = preload("uid://bxmyqlpso208u")
const POISONED_HARDCORE_HALF_BLINKING = preload("uid://1qnpx3jyv72y")
const VEHICLE_CONTAINER = preload("uid://dv80hqv8ldi0k")
const VEHICLE_FULL = preload("uid://br6v8w3gp67tt")
const VEHICLE_HALF = preload("uid://cllj1psycj511")
const WITHERED_FULL = preload("uid://3gs4k01w3cv5")
const WITHERED_FULL_BLINKING = preload("uid://co1i3ikbkm6p1")
const WITHERED_HALF = preload("uid://cas13y5vykbxc")
const WITHERED_HALF_BLINKING = preload("uid://djwuxhyfysc6e")
const WITHERED_HARDCORE_FULL = preload("uid://rea20h7i2wdw")
const WITHERED_HARDCORE_FULL_BLINKING = preload("uid://bei4jcmnuxpty")
const WITHERED_HARDCORE_HALF = preload("uid://bmi5o7fdqisdv")
const WITHERED_HARDCORE_HALF_BLINKING = preload("uid://d0kwfdt1gblqm")
const BOWTIE = preload("uid://4mos83du6lnp")
const DEFAULT_0 = preload("uid://bct4wk1h6w8vc")
const DEFAULT_1 = preload("uid://dojen023e65pq")
const DEFAULT_2 = preload("uid://ct4ulq3gwo444")
const DEFAULT_3 = preload("uid://ssmhehiwd4w5")
const AIR = preload("uid://ob14yklfib1q")
const AIR_BURSTING = preload("uid://cxm75mlbtddjm")
const ARMOR_EMPTY = preload("uid://bqqkccdneevdl")
const ARMOR_FULL = preload("uid://dgtm2dynidqio")
const ARMOR_HALF = preload("uid://bjntwei2v1s1c")
const CROSSHAIR = preload("uid://c0440tbal0ars")
const CROSSHAIR_ATTACK_INDICATOR_BACKGROUND = preload("uid://d3iv33m10hho3")
const CROSSHAIR_ATTACK_INDICATOR_FULL = preload("uid://do51d273pbxt5")
const CROSSHAIR_ATTACK_INDICATOR_PROGRESS = preload("uid://dj3odpivc7bd1")
const EFFECT_BACKGROUND = preload("uid://c8ae7ub8fmpyq")
const EFFECT_BACKGROUND_AMBIENT = preload("uid://7wocsd2ry0au")
const EXPERIENCE_BAR_BACKGROUND = preload("uid://dss5ec0qjom1w")
const EXPERIENCE_BAR_PROGRESS = preload("uid://b6w5l4jyb4esi")
const FOOD_EMPTY = preload("uid://ycvfi3o7csfo")
const FOOD_EMPTY_HUNGER = preload("uid://cn24qb2yrcrcy")
const FOOD_FULL = preload("uid://i7exg1psqg37")
const FOOD_FULL_HUNGER = preload("uid://cmm551evttmpl")
const FOOD_HALF = preload("uid://cr8wad531ugnj")
const FOOD_HALF_HUNGER = preload("uid://bd84xrfoov47c")
const HOTBAR = preload("uid://dqj6ppyqy1ux4")
const HOTBAR_ATTACK_INDICATOR_BACKGROUND = preload("uid://bipuncsohlm3b")
const HOTBAR_ATTACK_INDICATOR_PROGRESS = preload("uid://buwmti6266g18")
const HOTBAR_OFFHAND_LEFT = preload("uid://b1cqs4yp42feu")
const HOTBAR_OFFHAND_RIGHT = preload("uid://gxb3hm7vii7i")
const HOTBAR_SELECTION = preload("uid://dnhbo0helnbcq")
const JUMP_BAR_BACKGROUND = preload("uid://yhfxacfs4xpa")
const JUMP_BAR_COOLDOWN = preload("uid://dq45wsxlih4md")
const JUMP_BAR_PROGRESS = preload("uid://cpdk7pu7ql5ih")
const LOCATOR_BAR_ARROW_DOWN = preload("uid://dpd0u8w4w4r2i")
const LOCATOR_BAR_ARROW_UP = preload("uid://bjkc4ku85vsev")
const LOCATOR_BAR_BACKGROUND = preload("uid://dvj6eds3rs5vp")
const SLOT = preload("uid://dtalk5n6tsvgs")
const SLOT_HIGHLIGHT_BACK = preload("uid://dwtocomqt4fog")
const SLOT_HIGHLIGHT_FRONT = preload("uid://bo3p0jda3rl6r")

signal current_hotbar_slot_changed(slot: int)
var current_hotbar_slot : int = 0:
	set(value):
		current_hotbar_slot = value
		current_hotbar_slot_changed.emit(current_hotbar_slot)

func _on_player_scrolled(is_up: bool) -> void:
	current_hotbar_slot = wrapi(current_hotbar_slot + (-1 if is_up else 1), 0, player.inv.hotbar.size())

func _on_current_hotbar_slot_changed(_slot: int) -> void:
	_update_hotbar_highlight()

func _update_hotbar_highlight() -> void:
	hot_bar_highlight.position.x = current_hotbar_slot * 20 - 1
var table_menu: Panel
var table_grid: GridContainer
var table_result: TextureRect
var table_inv: GridContainer
var table_hotbar: HBoxContainer
var furnace_menu: Panel
var smelting_fuel: TextureRect
var smelting_ingredient: TextureRect
var smelting_result: TextureRect
var furnace_inv: GridContainer
var furnace_hotbar: HBoxContainer
var chest_menu: Panel
var chest_contents: GridContainer
var chest_inv: GridContainer
var chest_hotbar: HBoxContainer

const FLUIDS_MESH_LIBRARY = preload("uid://bt86017oxii2w")
const TERRAIN_MESH_LIBRARY = preload("uid://dgqqtmwpwy6eu")


func _ready() -> void:
	player.scrolled.connect(_on_player_scrolled)
	player.open_menu.connect(_on_open_menu)
	player.open_inventory.connect(_on_open_inventory)
	player.open_chat.connect(_on_open_chat)
	player.open_debug_info.connect(_on_open_debug_info)
	player.go_back.connect(_on_go_back)
	block_icons = BlockIcons.new()
	add_child(block_icons)
	block_icons.setup(world)
	block_icons.icons_ready.connect(refresh_slots)
	_build_hotbar()
	_build_inventory()
	_build_table_menu()
	_build_furnace_menu()
	_build_chest_menu()
	_setup_inventory_slots()
	_build_tooltip()
	_build_creative_menu()
	_build_player_preview()
	refresh_slots()
	_refresh_ui()
	for r in RecipeData.RECIPES:
		if Registry.get_item(r.result) == null:
			push_warning("Recipe result '%s' has no item def" % r.result)
	var k := [%LowerVKB, %UpperVKB, %MiscVKB]
	for i in k.size():
		for key in k[i].find_children("*", "ColorRect", true, false):
			key.focus_entered.connect(func(): key.color = Color.YELLOW)
			key.focus_exited.connect(func(): key.color = Color.WHITE)
		# Make sure the bars hear about changes (guarded in case the editor already connected them)
	if not player.health_changed.is_connected(_on_player_health_changed):
		player.health_changed.connect(_on_player_health_changed)
	if not player.hunger_changed.is_connected(_on_player_hunger_changed):
		player.hunger_changed.connect(_on_player_hunger_changed)
	# Draw the starting state
	_on_player_health_changed(player.health)
	_on_player_hunger_changed(player.hunger)


var tooltip: PanelContainer
var tooltip_label: Label
var hover_area := -1
var hover_index := 0

func _stack_at(area: int, index: int):
	match area:
		SlotArea.ARMOR: return player.inv.player_armor[index]
		SlotArea.CRAFTING: return player.inv.inv_craft_grid[index]
		SlotArea.CRAFTING_TABLE: return player.inv.table_craft_grid[index]
		SlotArea.INVENTORY: return player.inv.inventory[index]
		SlotArea.HOTBAR: return player.inv.hotbar[index]
		SlotArea.RESULT: return craft_output
		SlotArea.INPUT, SlotArea.FUEL, SlotArea.OUTPUT: return player.inv.furnace_slots[index]
		SlotArea.CREATIVE: return player.inv.creative_menu[index]
		SlotArea.CHEST: return player.inv.single_chest_slots[index]
	return null

func _build_tooltip() -> void:
	tooltip = PanelContainer.new()
	tooltip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tooltip.visible = false
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.1, 0.0, 0.1, 0.9)
	sb.border_color = Color(0.3, 0.1, 0.5)
	sb.set_border_width_all(2)
	sb.set_content_margin_all(6)
	tooltip.add_theme_stylebox_override("panel", sb)
	tooltip_label = Label.new()
	tooltip_label.add_theme_font_size_override("font_size", 20)
	tooltip.add_child(tooltip_label)
	add_child(tooltip)   # added last so it draws on top

func _make_slot() -> TextureRect:
	var s := TextureRect.new()
	s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	#s.custom_minimum_size = Vector2(16, 16)
	s.custom_minimum_size = Vector2(18.0, 18.0)
	s.custom_maximum_size = Vector2(18.0, 18.0)
	s.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	return s

@onready var preview_viewport: SubViewport = $InventoryMenu/CenterContainer/Inventory/MarginContainer/VBoxContainer/MarginContainer/HBoxContainer2/PlayerWindow/SubViewportContainer/SubViewport

func _build_player_preview() -> void:
	var model: Node3D = player.get_node("player_model").duplicate()
	var cam := model.find_child("Camera3D", true, false)
	if cam: cam.free()              # the player's own camera, not wanted in the preview
	preview_viewport.add_child(model)
	model.position = Vector3(0, 0.4, 1.6)


func _build_creative_menu() -> void:
	var ids := Registry.items.keys(); ids.sort()
	for i in ids.size():
		player.inv.creative_menu[i] = {"id": ids[i], "count": 1}
		var s := _make_slot()
		creative_grid.add_child(s)
		_wire_slot(s, SlotArea.CREATIVE, i)
	for i in creative_grid.get_child_count():
		_fill_slot(creative_grid.get_child(i), player.inv.creative_menu[i])
	
	for i in creative_hot_bar.get_child_count():
		_wire_slot(creative_hot_bar.get_child(i), SlotArea.HOTBAR, i)
	for i in creative_hot_bar.get_child_count():
		_fill_slot(creative_hot_bar.get_child(i), player.inv.hotbar[i])

func _build_hotbar() -> void:
	pass

func _build_inventory() -> void:
	pass


func _build_table_menu() -> void:
	table_menu = %CraftingTable
	table_grid = $CraftingTable/CenterContainer/TextureRect/MarginContainer/VBoxContainer/MarginContainer/HBoxContainer/GridContainer
	for i in table_grid.get_child_count():
		_wire_slot(table_grid.get_child(i), SlotArea.CRAFTING_TABLE, i)
	table_result = $CraftingTable/CenterContainer/TextureRect/MarginContainer/VBoxContainer/MarginContainer/HBoxContainer/InvSlot9
	_wire_slot(table_result, SlotArea.RESULT, 0)

	table_inv = $CraftingTable/CenterContainer/TextureRect/MarginContainer/VBoxContainer/GridContainer2
	for i in table_inv.get_child_count():
		_wire_slot(table_inv.get_child(i), SlotArea.INVENTORY, i)

	table_hotbar = $CraftingTable/CenterContainer/TextureRect/MarginContainer/VBoxContainer/HBoxContainer
	for i in table_hotbar.get_child_count():
		_wire_slot(table_hotbar.get_child(i), SlotArea.HOTBAR, i)

func _build_chest_menu() -> void:
	chest_menu = %Chest
	chest_contents = $Chest/CenterContainer/TextureRect/MarginContainer/VBoxContainer/GridContainer2
	for i in chest_contents.get_child_count():
		_wire_slot(chest_contents.get_child(i), SlotArea.CHEST, i)

	chest_inv = $Chest/CenterContainer/TextureRect/MarginContainer/VBoxContainer/MarginContainer/GridContainer3
	for i in chest_inv.get_child_count():
		_wire_slot(chest_inv.get_child(i), SlotArea.INVENTORY, i)

	chest_hotbar = $Chest/CenterContainer/TextureRect/MarginContainer/VBoxContainer/HBoxContainer
	for i in chest_hotbar.get_child_count():
		_wire_slot(chest_hotbar.get_child(i), SlotArea.HOTBAR, i)

func open_chest(slots: Array) -> void:
	player.inv.single_chest_slots = slots   # same array reference, so edits write through to world.furnaces
	set_ui_state(UIState.CHEST)


func _build_furnace_menu() -> void:
	furnace_menu = %Furnace
	smelting_ingredient = %SmeltInput
	_wire_slot(smelting_ingredient, SlotArea.INPUT, 0)

	smelting_fuel = %SmeltFuel
	_wire_slot(smelting_fuel, SlotArea.FUEL, 1)

	smelting_result = %SmeltOutput
	_wire_slot(smelting_result, SlotArea.OUTPUT, 2)

	furnace_inv = %FurnaceInv
	for i in furnace_inv.get_child_count():
		var s := furnace_inv.get_child(i)
		_wire_slot(s, SlotArea.INVENTORY, i)

	furnace_hotbar = %FurnaceHB
	for i in furnace_hotbar.get_child_count():
		var s := furnace_hotbar.get_child(i)
		_wire_slot(s, SlotArea.HOTBAR, i)
	
	var lit_progress = %LitProgress
	var burn_progress = %BurnProgress

func open_furnace(slots: Array) -> void:
	player.inv.furnace_slots = slots   # same array reference, so edits write through to world.furnaces
	set_ui_state(UIState.FURNACE)

func _setup_inventory_slots() -> void:
	for i in armor_slots.get_child_count():
		_wire_slot(armor_slots.get_child(i), SlotArea.ARMOR, i)
	for i in inventory_crafting.get_child_count():
		_wire_slot(inventory_crafting.get_child(i), SlotArea.CRAFTING, i)
	_wire_slot(craft_result, SlotArea.RESULT, 0)
	for i in inv.get_child_count():
		_wire_slot(inv.get_child(i), SlotArea.INVENTORY, i)
	for i in inv_hot_bar.get_child_count():
		_wire_slot(inv_hot_bar.get_child(i), SlotArea.HOTBAR, i)

	cursor_icon = TextureRect.new()
	cursor_icon.size = Vector2(16 , 16)
	cursor_icon.scale = Vector2(Global.settings["ui_scale"], Global.settings["ui_scale"])
	cursor_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	cursor_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE  # never block clicks on slots
	cursor_icon.visible = false
	add_child(cursor_icon)  # added last, so it draws on top
	cursor_dot = TextureRect.new()
	cursor_dot.texture = CROSSHAIR
	cursor_dot.size = Vector2(15, 15)
	cursor_dot.scale = Vector2.ONE * Global.settings["ui_scale"]
	cursor_dot.modulate = Color(1.0, 0.85, 0.2)
	cursor_dot.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	cursor_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cursor_dot.visible = false
	add_child(cursor_dot)   # after cursor_icon, so it draws on top

var slot_registry: Array = []
var using_gamepad := false
var vcursor := Vector2.ZERO
var cursor_dot: TextureRect
const VCURSOR_SPEED := 700.0

func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		using_gamepad = false
	elif event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.5):
		using_gamepad = true   # for split-screen also check event.device == this player's device
	if event.is_action_pressed("accept"):
		var focused := get_viewport().gui_get_focus_owner()
		var resume := $MenuBG/PauseMenu/Resume
		var settings := $MenuBG/PauseMenu/Settings
		if focused in [resume, settings, save_quit_button, respawn_button, death_quit_button]:
			_press_button(focused)
		if focused == type_interface:
			is_typing = true
		elif _is_vkb_key(focused):
			_press_key(focused)
	if event.is_action_pressed("slot split") and is_typing: if type_interface.caret_column > 0: type_interface.delete_text(type_interface.caret_column - 1, type_interface.caret_column)
	if event.is_action_pressed("go back") and is_typing: is_typing = false

func _is_vkb_key(n: Node) -> bool:
	if not n is ColorRect: return false
	for kb in vkbs.values():
		if kb.is_ancestor_of(n): return true
	return false


func _press_key(key: Control) -> void:
	var text: String = key.get_node("Label").text   # every key has one Label child
	match text:
		"BACK":
			if type_interface.caret_column > 0:
				type_interface.delete_text(type_interface.caret_column - 1, type_interface.caret_column)
		"ENTER": _on_type_interface_text_submitted(type_interface.text)
		"SPACE": type_interface.insert_text_at_caret(" ")
		"abc", "ABC", "1&?":
			vkb_layout = text
			_refresh_ui()
			# focus the key in the same spot (MAJ or SYMB) on the new keyboard
			vkbs[text].get_node("HBoxContainer5/" + str(key.name)).grab_focus()
		_: type_interface.insert_text_at_caret(text)


# _refresh_ui(): replace the %UpperVKB line

# the signal handler
func _on_is_typing_changed(typing: bool) -> void:
	if typing and using_gamepad: vkb_layout = "ABC"   # always open on the same layout
	_refresh_ui()
	if typing and using_gamepad: vkbs[vkb_layout].get_node("HBoxContainer4/SPACE").grab_focus()
	elif ui_state == UIState.CHAT: type_interface.grab_focus()




func _pointer() -> Vector2:
	return vcursor if using_gamepad else get_viewport().get_mouse_position()


func _wire_slot(slot: TextureRect, area: int, index: int) -> void:
	slot_registry.append({"node": slot, "area": area, "index": index})
	slot.gui_input.connect(_on_slot_gui_input.bind(area, index))
	slot.mouse_entered.connect(func(): slot.texture = SLOT_HIGHLIGHT_BACK)
	slot.mouse_exited.connect(func(): slot.texture = null)
	slot.mouse_entered.connect(func(): hover_area = area; hover_index = index)
	slot.mouse_exited.connect(func(): if hover_area == area and hover_index == index: hover_area = -1)

var is_shift_pressed : bool = false

func _on_slot_gui_input(event: InputEvent, area: int, index: int) -> void:
	if event is InputEventMouseButton and event.pressed:
		_slot_click(event.button_index, area, index)

func _slot_click(button: int, area: int, index: int) -> void:
	var slots: Array
	is_shift_pressed = Input.is_key_pressed(KEY_SHIFT) or Input.is_action_pressed("quick move")
	if area == SlotArea.RESULT or area == SlotArea.OUTPUT:
		if button == MOUSE_BUTTON_LEFT: _take_result()
		refresh_slots()
		return
	if area == SlotArea.CREATIVE:
		var def := Registry.get_item(player.inv.creative_menu[index].id)
		if cursor_item != null:
			cursor_item = null   # holding something: clicking the menu deletes it
		elif button == MOUSE_BUTTON_LEFT:
			if is_shift_pressed: player.inv.add_item(def.id, def.max_stack); refresh_slots()
			else: cursor_item = {"id": def.id, "count": def.max_stack}
		elif button == MOUSE_BUTTON_RIGHT:
			cursor_item = {"id": def.id, "count": 1}
		refresh_slots()
		return
	if area == SlotArea.INPUT or area == SlotArea.FUEL: slots = player.inv.furnace_slots
	if area == SlotArea.ARMOR: slots = player.inv.player_armor
	if area == SlotArea.CRAFTING: slots = player.inv.inv_craft_grid
	if area == SlotArea.INVENTORY: slots = player.inv.inventory
	if area == SlotArea.HOTBAR: slots = player.inv.hotbar
	if area == SlotArea.CRAFTING_TABLE: slots = player.inv.table_craft_grid
	if area == SlotArea.CREATIVE: slots = player.inv.creative_menu
	if area == SlotArea.CHEST: slots = player.inv.single_chest_slots
	if cursor_item != null:
		if area == SlotArea.INPUT and not Registry.lookup(RecipeData.SMELTING, cursor_item.id): return
		if area == SlotArea.FUEL and not Registry.lookup(RecipeData.SMELTING_INFO, cursor_item.id): return
		if area == SlotArea.ARMOR and index == 0 and not Registry.get_item(cursor_item.id).has_tag(ItemDef.Tag.HEAD_ARMOR): return
		if area == SlotArea.ARMOR and index == 1 and not Registry.get_item(cursor_item.id).has_tag(ItemDef.Tag.CHEST_ARMOR): return
		if area == SlotArea.ARMOR and index == 2 and not Registry.get_item(cursor_item.id).has_tag(ItemDef.Tag.LEG_ARMOR): return
		if area == SlotArea.ARMOR and index == 3 and not Registry.get_item(cursor_item.id).has_tag(ItemDef.Tag.FOOT_ARMOR): return
	match button:
		MOUSE_BUTTON_LEFT: _left_click(slots, index, area)
		MOUSE_BUTTON_RIGHT: _right_click(slots, index)
		_: return
	refresh_slots()

func _left_click(slots: Array, i: int, area: SlotArea) -> void:
	var slot = slots[i]
	if is_shift_pressed and slot != null: _quick_move(slots, i, area); return
	# Same item on both sides: pour the cursor stack into the slot, up to the stack limit.
	if slot != null and cursor_item != null and slot.id == cursor_item.id:
		var max_stack := Registry.get_item(slot.id).max_stack
		var moved := mini(max_stack - slot.count, cursor_item.count)
		slot.count += moved
		cursor_item.count -= moved
		if cursor_item.count <= 0: cursor_item = null
		return
	# Otherwise swap.
	slots[i] = cursor_item
	cursor_item = slot

func _right_click(slots: Array, i: int) -> void:
	var slot = slots[i]
	if cursor_item == null:
		# Pick up half (rounded up).
		if slot == null: return
		var half := ceili(slot.count / 2.0)
		cursor_item = {"id": slot.id, "count": half}
		slot.count -= half
		if slot.count <= 0: slots[i] = null
	else:
		# Drop a single item into an empty slot or onto a matching stack.
		if slot == null:
			slots[i] = {"id": cursor_item.id, "count": 1}
		elif slot.id == cursor_item.id and slot.count < Registry.get_item(slot.id).max_stack:
			slot.count += 1
		else:
			return
		cursor_item.count -= 1
		if cursor_item.count <= 0: cursor_item = null

func _quick_move(slots: Array, i: int, area: SlotArea) -> void:
	var stack = slots[i]
	if stack == null: return
	var max_stack := Registry.get_item(stack.id).max_stack
	var dest: Array
	match area:
		SlotArea.HOTBAR: dest = player.inv.single_chest_slots if ui_state == UIState.CHEST else player.inv.inventory
		SlotArea.INVENTORY: dest = player.inv.single_chest_slots if ui_state == UIState.CHEST else player.inv.hotbar
		SlotArea.CHEST: dest = player.inv.inventory
		_: dest = player.inv.hotbar
	for fill_empty in [false, true]:
		for j in dest.size():
			if stack.count <= 0: break
			var d = dest[j]
			if not fill_empty and d != null and d.id == stack.id and d.count < max_stack:
				var moved := mini(max_stack - d.count, stack.count)
				d.count += moved
				stack.count -= moved
			elif fill_empty and d == null:
				var moved := mini(max_stack, stack.count)
				dest[j] = {"id": stack.id, "count": moved}
				stack.count -= moved
	if stack.count <= 0: slots[i] = null

var craft_output = null   # {"id":..., "count":...} or null

func _take_result() -> void:
	match ui_state:
		UIState.INVENTORY, UIState.CONTAINER:
			if craft_output == null: return
			var max_stack := Registry.get_item(craft_output.id).max_stack
			if cursor_item == null:
				cursor_item = craft_output.duplicate()
			elif cursor_item.id == craft_output.id and cursor_item.count + craft_output.count <= max_stack:
				cursor_item.count += craft_output.count
			else:
				return
			for i in player.inv.craft_grid.size():
				if player.inv.craft_grid[i] != null:
					player.inv.craft_grid[i].count -= 1
					if player.inv.craft_grid[i].count <= 0: player.inv.craft_grid[i] = null
		UIState.FURNACE:
			var out = player.inv.furnace_slots[2]
			if out == null: return
			var max_stack := Registry.get_item(out.id).max_stack
			if cursor_item == null:
				cursor_item = out
				player.inv.furnace_slots[2] = null
			elif cursor_item.id == out.id and cursor_item.count + out.count <= max_stack:
				cursor_item.count += out.count
				player.inv.furnace_slots[2] = null

func _return_cursor_item() -> void:
	if cursor_item != null:
		var stack = cursor_item
		cursor_item = null
		player.inv.add_item(stack.id, stack.count); refresh_slots()
	for grid in [player.inv.inv_craft_grid, player.inv.table_craft_grid]:
		for i in grid.size():
			if grid[i] != null:
				var r := player.inv.add_item(grid[i].id, grid[i].count); refresh_slots()
				if r != 0: world.spawn_drop(grid[i].id, grid[i].count, player.position)
				grid[i] = null
	refresh_slots()

func _update_craft_result() -> void:
	var r := Crafting.find_recipe(player.inv.craft_grid, player.inv.craft_width)
	var ok := not r.is_empty() and Registry.get_item(r.result) != null
	craft_output = {"id": r.result, "count": r.count} if ok else null

func _process(delta: float) -> void:
	var menu_open := ui_state == UIState.INVENTORY or ui_state == UIState.CONTAINER or ui_state == UIState.FURNACE or ui_state == UIState.CHEST or ui_state == UIState.CREATIVE
	cursor_dot.visible = using_gamepad and menu_open
	if using_gamepad and menu_open:
		_update_virtual_cursor(delta)
	if cursor_icon.visible:
		cursor_icon.position = _pointer() - cursor_icon.size / 2.0
	var stack = _stack_at(hover_area, hover_index) if hover_area >= 0 else null
	var show_tip: bool = stack != null and cursor_item == null and menu_open
	tooltip.visible = show_tip
	if show_tip:
		var def := Registry.get_item(stack.id)
		tooltip_label.text = def.display_name.capitalize() if def else str(stack.id)
		tooltip.reset_size()
		var pos := _pointer() + Vector2(16, -8)
		var limit := get_viewport().get_visible_rect().size - tooltip.size
		tooltip.position = Vector2(minf(pos.x, limit.x), clampf(pos.y, 0.0, limit.y))

func _is_clipped_out(node: Control, point: Vector2) -> bool:
	var p := node.get_parent()
	while p != null:
		if p is ScrollContainer and not (p as Control).get_global_rect().has_point(point):
			return true
		p = p.get_parent()
	return false

func _update_virtual_cursor(delta: float) -> void:
	var rect := get_viewport().get_visible_rect()
	var move := Input.get_vector("cursor left", "cursor right", "cursor up", "cursor down")
	vcursor = (vcursor + move * VCURSOR_SPEED * delta).clamp(rect.position, rect.end)
	cursor_dot.position = vcursor - cursor_dot.size * cursor_dot.scale / 2.0

	if ui_state == UIState.CREATIVE:   # right stick scrolls the item list
		var sc := %CreativeInventory/VBoxContainer/ScrollContainer as ScrollContainer
		sc.set_vertical_scroll_mode(ScrollContainer.SCROLL_MODE_SHOW_NEVER)
		sc.scroll_vertical += int(Input.get_axis("look up", "look down") * 900 * delta)
		sc.get_global_rect().has_point(vcursor)

	hover_area = -1
	for s in slot_registry:
		var n: Control = s.node
		if n.is_visible_in_tree() and n.get_global_rect().has_point(vcursor) and not _is_clipped_out(n, vcursor):
			hover_area = s.area
			hover_index = s.index
			break
	if hover_area == -1: return
	if Input.is_action_just_pressed(player.input_accept):
		_slot_click(MOUSE_BUTTON_LEFT, hover_area, hover_index)
	elif Input.is_action_just_pressed("slot split"):
		_slot_click(MOUSE_BUTTON_RIGHT, hover_area, hover_index)

func refresh_slots() -> void:
	_update_craft_result()
	rebuild_hotbar()
	update_inventory()
	cursor_icon.visible = cursor_item != null
	for child in cursor_icon.get_children():
		child.queue_free()
	if cursor_item != null:
		_set_icon(cursor_icon, cursor_item.id)
		if cursor_item.count > 1:
			cursor_icon.add_child(_make_count_label(cursor_item.count))

## Draws one stack (or nothing) into a slot: icon, plus a count in the corner when count > 1.
func _fill_slot(slot: Control, stack) -> void:
	for old in slot.get_children():
		old.queue_free()
	if stack == null: return
	var icon := TextureRect.new()
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.size = Vector2i(16, 16)
	icon.position = Vector2.ONE
	_set_icon(icon, stack.id)
	slot.add_child(icon)
	if stack.count > 1:
		slot.add_child(_make_count_label(stack.count))

func _make_count_label(count: int) -> Label:
	var label := Label.new()
	label.text = str(count)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.theme = load("res://assets/themes/mojangles.tres")
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE)
	return label

func rebuild_hotbar() -> void:
	for i in hot_bar.get_child_count():
		_fill_slot(hot_bar.get_child(i), player.inv.hotbar[i])
	_update_hotbar_highlight()

func update_inventory() -> void:
	for i in inv.get_child_count():
		_fill_slot(inv.get_child(i), player.inv.inventory[i])
	for i in inv_hot_bar.get_child_count():
		_fill_slot(inv_hot_bar.get_child(i), player.inv.hotbar[i])
	for i in armor_slots.get_child_count():
		_fill_slot(armor_slots.get_child(i), player.inv.player_armor[i])
	for i in inventory_crafting.get_child_count():
		_fill_slot(inventory_crafting.get_child(i), player.inv.inv_craft_grid[i])
	_fill_slot(craft_result, craft_output)
	for i in table_grid.get_child_count():
		_fill_slot(table_grid.get_child(i), player.inv.table_craft_grid[i])
	for i in table_inv.get_child_count():
		_fill_slot(table_inv.get_child(i), player.inv.inventory[i])
	for i in table_hotbar.get_child_count():
		_fill_slot(table_hotbar.get_child(i), player.inv.hotbar[i])
	_fill_slot(table_result, craft_output)
	for i in furnace_inv.get_child_count():
		_fill_slot(furnace_inv.get_child(i), player.inv.inventory[i])
	for i in furnace_hotbar.get_child_count():
		_fill_slot(furnace_hotbar.get_child(i), player.inv.hotbar[i])
	_fill_slot(smelting_ingredient, player.inv.furnace_slots[0])
	_fill_slot(smelting_fuel, player.inv.furnace_slots[1])
	_fill_slot(smelting_result, player.inv.furnace_slots[2])
	for i in creative_grid.get_child_count():
		_fill_slot(creative_grid.get_child(i), player.inv.creative_menu[i])
	for i in creative_hot_bar.get_child_count():
		_fill_slot(creative_hot_bar.get_child(i), player.inv.hotbar[i])
	for i in chest_contents.get_child_count():
		_fill_slot(chest_contents.get_child(i), player.inv.single_chest_slots[i])
	for i in chest_inv.get_child_count():
		_fill_slot(chest_inv.get_child(i), player.inv.inventory[i])
	for i in chest_hotbar.get_child_count():
		_fill_slot(chest_hotbar.get_child(i), player.inv.hotbar[i])

func _icon_for(id: StringName) -> Texture2D:
	var def := Registry.get_item(id)
	if def is BlockItemDef and def.id == def.block_id:
		var tex := block_icons.get_icon(id)   # null until rendered, then the flat sprite shows
		if tex != null: return tex
	return def.icon

## The renders are 64px, so they must be allowed to shrink to the slot size and use smooth filtering.
func _set_icon(rect: TextureRect, id: StringName) -> void:
	var tex := _icon_for(id)
	var rendered := tex != null and tex.has_meta(&"block_render")
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.texture = tex
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS if rendered else CanvasItem.TEXTURE_FILTER_NEAREST
	rect.modulate = Color.WHITE if rendered else BlockIcons.tint_for(id)
	
# ---------------------------------------------------------------------------------------------
# UI state
# ---------------------------------------------------------------------------------------------

func set_ui_state(new_state: UIState) -> void:
	vcursor = get_viewport().get_visible_rect().size / 2.0   # recentre when a screen opens
	hover_area = -1
	var old_state := ui_state
	if old_state == UIState.CREATIVE: cursor_item = null
	ui_state = new_state
	player.inv.craft_grid = player.inv.table_craft_grid if new_state == UIState.CONTAINER else player.inv.inv_craft_grid
	player.inv.craft_width = 3 if new_state == UIState.CONTAINER else 2
	if new_state != UIState.CHAT and is_typing: is_typing = false
	_refresh_ui()
	var was_crafting := old_state == UIState.INVENTORY or old_state == UIState.CONTAINER or old_state == UIState.FURNACE or old_state == UIState.CREATIVE or old_state == UIState.CHEST
	var is_crafting := new_state == UIState.INVENTORY or new_state == UIState.CONTAINER or new_state == UIState.FURNACE or new_state == UIState.CREATIVE or new_state == UIState.CHEST
	if was_crafting and not is_crafting:
		_return_cursor_item()
	if old_state == UIState.CHAT and new_state != UIState.CHAT:
		type_interface.release_focus()
	player.set_menu_open(new_state != UIState.PLAYING)
	player.set_game_paused(new_state == UIState.PAUSED or new_state == UIState.SETTINGS)
	refresh_slots()
	if new_state == UIState.PAUSED: %PauseMenu/Resume.grab_focus()
	elif new_state == UIState.INVENTORY: %InvHotBar/HBSlot1.grab_focus()
	# next to your existing PAUSED / INVENTORY grab_focus lines:
	elif new_state == UIState.DEAD: respawn_button.grab_focus()
	

## Show exactly the panels that belong to the current state, and hide the rest.
func _refresh_ui() -> void:
	var s := ui_state
	hud_hot_bar.visible = s != UIState.INVENTORY and s != UIState.DEAD and s != UIState.CONTAINER and s != UIState.FURNACE and s != UIState.CREATIVE and s != UIState.CHEST
	inventory_menu.visible = s == UIState.INVENTORY
	chat.visible = s == UIState.CHAT
	menu_bg.visible = s == UIState.PAUSED or s == UIState.SETTINGS
	pause_menu.visible = s == UIState.PAUSED
	settings_menu.visible = s == UIState.SETTINGS
	death_screen.visible = s == UIState.DEAD
	creative_inventory.visible = s == UIState.CREATIVE
	chest_menu.visible = s == UIState.CHEST
	# The debug overlay (toggled with the debug key) hides behind the inventory and pause menus.
	debug_info.visible = player.is_debug_enabled and (s == UIState.PLAYING or s == UIState.CHAT or s == UIState.DEAD)
	table_menu.visible = s == UIState.CONTAINER
	furnace_menu.visible = s == UIState.FURNACE
	for layout in vkbs:
		vkbs[layout].visible = is_typing and s == UIState.CHAT and layout == vkb_layout

## Inventory key. Opens the inventory while playing, closes it again, and does nothing anywhere else.
func _on_open_inventory() -> void:
	match ui_state:
		UIState.PLAYING: set_ui_state(UIState.INVENTORY if player.current_gamemode == player.Gamemode.SURVIVAL else UIState.CREATIVE)
		UIState.INVENTORY, UIState.CONTAINER, UIState.FURNACE, UIState.CREATIVE, UIState.CHEST: set_ui_state(UIState.PLAYING)

## Escape key (also used by the Resume button): back out of whatever is open.
func _on_open_menu() -> void:
	match ui_state:
		UIState.PLAYING: set_ui_state(UIState.PAUSED)
		UIState.INVENTORY, UIState.CHAT, UIState.PAUSED, UIState.CONTAINER, UIState.FURNACE, UIState.CREATIVE, UIState.CHEST: set_ui_state(UIState.PLAYING)
		UIState.SETTINGS: set_ui_state(UIState.PAUSED) # back to the pause menu
		# DEAD: Escape does nothing. You have to hit Respawn.

func _on_go_back() -> void:
	match ui_state:
		UIState.PLAYING: return
		UIState.INVENTORY, UIState.CHAT, UIState.PAUSED, UIState.CONTAINER, UIState.FURNACE, UIState.CREATIVE, UIState.CHEST: set_ui_state(UIState.PLAYING)

func _on_open_debug_info() -> void:
	player.is_debug_enabled = not player.is_debug_enabled
	_refresh_ui()

func _on_open_chat(is_command: bool) -> void:
	if ui_state != UIState.PLAYING: return
	set_ui_state(UIState.CHAT)
	if is_command:
		type_interface.text = "/"
		type_interface.caret_column = 1
	type_interface.grab_focus()

func _on_resume_pressed() -> void:
	if ui_state == UIState.PAUSED: set_ui_state(UIState.PLAYING)

func _on_settings_pressed() -> void:
	if ui_state == UIState.PAUSED: set_ui_state(UIState.SETTINGS)

# ---------------------------------------------------------------------------------------------
# Chat
# ---------------------------------------------------------------------------------------------

func _on_type_interface_text_submitted(new_text: String) -> void:
	if new_text == "": return

	if new_text.begins_with("/"):
		Commands.execute_command(new_text, player, world)
	else:
		_chat_print(str(player.username) + " > " + new_text)

	type_interface.clear()

## Adds one line to the chat. add_text() shows the text exactly as typed, whereas append_text()
## would treat things like [b] as formatting tags.
func _chat_print(line: String) -> void:
	chat_history.add_text(line)
	chat_history.newline()

func _on_player_is_dead_changed(is_true: bool) -> void:
	set_ui_state(UIState.DEAD if is_true else UIState.PLAYING)

## Each slot in the bar holds one icon. Full / half / empty is just a texture swap (null = empty),
## so nothing is ever freed or re-created.
func _set_icons(bar: Control, points: int, full_tex: Texture2D, half_tex: Texture2D, from_right := false) -> void:
	var n := bar.get_child_count()
	for i in n:
		var slot := (n - 1 - i) if from_right else i
		var container := bar.get_child(i)
		var icon: TextureRect
		if container.get_child_count() > 0:
			icon = container.get_child(0)
		else:
			icon = TextureRect.new()
			icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			container.add_child(icon)
		if points >= slot * 2 + 2: icon.texture = full_tex
		elif points == slot * 2 + 1: icon.texture = half_tex
		else: icon.texture = null

func _on_player_health_changed(hp: int) -> void:
	_set_icons(health_bar, hp, FULL, HALF)

func _on_player_hunger_changed(hunger: int) -> void:
	# Hunger drains from the left, like Minecraft, so count the slots from the right
	_set_icons(hunger_bar, hunger, FOOD_FULL, FOOD_HALF, true)

func _on_player_current_gamemode_changed(Gamemode: Variant) -> void:
	health_bar.visible = false if Gamemode == player.Gamemode.CREATIVE else true
	hunger_bar.visible = false if Gamemode == player.Gamemode.CREATIVE else true
	player.can_freefly = true if Gamemode == player.Gamemode.CREATIVE else false
	if player.freeflying: player.disable_freefly()


signal disconnect_player(player: Player)

func _on_save_pressed() -> void:
	if get_tree().get_node_count_in_group(&"players") > 1:
		world.save_game()
		disconnect_player.emit(player)
	else: world.save_game(); await get_tree().create_timer(1.0).timeout; get_tree().change_scene_to_file("res://scenes/main_menu.tscn")

func _press_button(btn: BaseButton) -> void:
	if btn == null: return
	if btn.toggle_mode:
		btn.button_pressed = true
	btn.button_down.emit()
	btn.pressed.emit()
