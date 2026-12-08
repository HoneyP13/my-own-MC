class_name DyedColorComponent
extends ItemComponent
## Leather armor dyed an exact colour.

@export var rgb: Color = Color(0.63, 0.4, 0.26)


func get_id() -> StringName:
	return &"dyed_color"
