class_name CustomNameComponent
extends ItemComponent
## A name typed on an anvil. Replaces the item's normal name.

@export var text: String


func get_id() -> StringName:
	return &"custom_name"
