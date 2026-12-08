class_name MaxDamageComponent
extends ItemComponent
## Durability: how much damage the item takes before it breaks. (The damage a particular stack has taken so far
## is a DamageComponent on that stack.)

@export var max_damage: int = 0


func get_id() -> StringName:
	return &"max_damage"
