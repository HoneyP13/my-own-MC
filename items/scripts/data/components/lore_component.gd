class_name LoreComponent
extends ItemComponent
## Extra description lines under the name.

@export var lines: Array[String]


func get_id() -> StringName:
	return &"lore"
