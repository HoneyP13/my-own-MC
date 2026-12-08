class_name RepairableComponent
extends ItemComponent
## What repairs this item in an anvil. Item ids and/or tags (&"#planks").

@export var items: Array[StringName]


func get_id() -> StringName:
	return &"repairable"
