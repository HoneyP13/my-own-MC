class_name SlotGrid
extends GridContainer
## A GridContainer that builds its own slots, so a screen no longer needs 36 hand-placed TextureRects.
##
## Attach this script to an existing grid node (for example %Inventory), set `columns` and `slot_count`
## in the inspector, and delete the old InvSlot children. The node is still a GridContainer and the slots
## are still its children in order, so hud.gd keeps working unchanged:
##     for i in inv.get_child_count(): _wire_slot(inv.get_child(i), SlotArea.INVENTORY, i)
## Children are created in _ready(), which runs before the HUD's own _ready(), so they exist in time.

## How many slots to create (27 for the main inventory, 9 for a hotbar, 54 for a double chest...).
@export var slot_count := 27
## Gamepad/keyboard navigation between the slots. Turn off if you wire focus by hand.
@export var gamepad_focus := true
## Optional: what to focus when moving up from the first row / down from the last row.
## Point these at another SlotGrid (the matching column is used) or at any single Control.
@export var neighbor_up: NodePath
@export var neighbor_down: NodePath

var slots: Array[TextureRect] = []


func _ready() -> void:
	rebuild()


func rebuild() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	slots.clear()
	for i in slot_count:
		var s := make_slot()
		s.name = "Slot%d" % i
		add_child(s)
		slots.append(s)
	if gamepad_focus:
		# Deferred so grids that sit later in the scene have built their slots before we point at them.
		_wire_focus.call_deferred()


## One empty slot. hud.gd's _make_slot() can simply `return SlotGrid.make_slot()` so there is one definition.
static func make_slot() -> TextureRect:
	var s := TextureRect.new()
	s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	s.texture_repeat = CanvasItem.TEXTURE_REPEAT_DISABLED
	s.custom_minimum_size = Vector2(18.0, 18.0)
	s.custom_maximum_size = Vector2(18.0, 18.0)
	s.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	return s


## A slot on the top or bottom row, used by neighbouring grids for focus.
func edge_slot(column: int, bottom: bool) -> TextureRect:
	if slots.is_empty():
		return null
	var cols := maxi(columns, 1)
	var rows := ceili(float(slots.size()) / cols)
	var idx := (rows - 1 if bottom else 0) * cols + column
	return slots[clampi(idx, 0, slots.size() - 1)]


func _wire_focus() -> void:
	var cols := maxi(columns, 1)
	var n := slots.size()
	for i in n:
		var s := slots[i]
		s.focus_mode = Control.FOCUS_ALL
		var row := i / cols
		var col := i % cols
		var row_start := row * cols
		var row_end := mini(row_start + cols, n) - 1
		_link(s, SIDE_LEFT, slots[i - 1 if col > 0 else row_end])
		_link(s, SIDE_RIGHT, slots[i + 1 if i < row_end else row_start])
		if i - cols >= 0:
			_link(s, SIDE_TOP, slots[i - cols])
		else:
			_link(s, SIDE_TOP, _outside(neighbor_up, col, true))
		if i + cols < n:
			_link(s, SIDE_BOTTOM, slots[i + cols])
		else:
			_link(s, SIDE_BOTTOM, _outside(neighbor_down, col, false))
		s.focus_previous = s.get_path_to(slots[maxi(i - 1, 0)])
		s.focus_next = s.get_path_to(slots[mini(i + 1, n - 1)])


func _outside(path: NodePath, column: int, from_bottom_of_target: bool) -> Control:
	if path.is_empty():
		return null
	var target := get_node_or_null(path)
	if target is SlotGrid:
		return (target as SlotGrid).edge_slot(column, from_bottom_of_target)
	return target as Control


func _link(from: Control, side: Side, to: Control) -> void:
	if to == null:
		return
	var p := from.get_path_to(to)
	match side:
		SIDE_LEFT: from.focus_neighbor_left = p
		SIDE_RIGHT: from.focus_neighbor_right = p
		SIDE_TOP: from.focus_neighbor_top = p
		SIDE_BOTTOM: from.focus_neighbor_bottom = p
