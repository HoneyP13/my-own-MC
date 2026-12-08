class_name CustomDataComponent
extends ItemComponent
## An open dictionary for anything that doesn't have a component yet. Handy while you are experimenting: put it here,
## and when it turns out to matter, promote it to a real component.

@export var data: Dictionary


func get_id() -> StringName:
	return &"custom_data"
