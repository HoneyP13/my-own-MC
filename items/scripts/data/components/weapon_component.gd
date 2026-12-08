class_name WeaponComponent
extends ItemComponent
## Makes an item a weapon: what hitting costs it, and whether it can break a shield.

## Durability lost per attack.
@export var item_damage_per_attack: int = 1
## How long a hit disables a blocking shield. 0 = it doesn't.
@export var disable_blocking_for_seconds: float = 0.0


func get_id() -> StringName:
	return &"weapon"
