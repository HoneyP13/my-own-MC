class_name Inventory
extends Node

var furnace_slots : Array = [null, null, null]
var single_chest_slots : Array
var double_chest_slots : Array
var hotbar : Array
var inventory: Array
var inv_craft_grid: Array
var inv_craft_result
var player_armor: Array
var table_craft_grid: Array
var craft_grid: Array          # whichever grid is active right now
var craft_width := 2
var creative_menu: Array
var chest_insides: Array

@onready var player: Player = get_parent()
signal refresh_slots()

func _init() -> void:
	player_armor.resize(4)
	inv_craft_grid.resize(4)
	table_craft_grid.resize(9)
	craft_grid = inv_craft_grid
	inventory.resize(27)
	hotbar.resize(9)
	single_chest_slots.resize(27)
	double_chest_slots.resize(54)
	creative_menu.resize(Registry.items.size())

func add_item(item_id: StringName, amount: int = 1) -> int:
	var def: ItemDef = Registry.get_item(item_id)
	if def == null:
		push_warning("No item defined for '%s'" % item_id)
		return 0
	# 1) top up an existing stack (hotbar first, then inventory)
	for slots in [hotbar, inventory]:
		for i in slots.size():
			var s = slots[i]
			if s != null and s.id == item_id and s.count < def.max_stack:
				var moved := mini(def.max_stack - s.count, amount)
				s.count += moved
				amount -= moved
				if amount == 0:
					refresh_slots.emit()
					return 0
	# 2) otherwise use empty slots
	for slots in [hotbar, inventory]:
		for i in slots.size():
			if slots[i] == null:
				var moved := mini(def.max_stack, amount)
				slots[i] = {"id": item_id, "count": moved}
				amount -= moved
				if amount == 0:
					refresh_slots.emit()
					return 0
	return amount
