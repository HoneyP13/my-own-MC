class_name CookingFuelComponent
extends ItemComponent
## Burns in a furnace.

@export var burn_seconds: float = 0.0


func get_id() -> StringName:
	return &"cooking_fuel"
