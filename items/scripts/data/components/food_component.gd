class_name FoodComponent
extends ItemComponent
## What eating this does to hunger. (How long it takes and what else happens is the ConsumableComponent.)

@export var nutrition: int = 0
@export var saturation: float = 0.0
@export var can_always_eat: bool = false


func get_id() -> StringName:
	return &"food"
