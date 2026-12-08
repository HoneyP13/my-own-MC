class_name DamageComponent
extends ItemComponent
## Damage THIS stack has taken. Lives on stacks, not on the ItemDef.

@export var damage: int = 0


func get_id() -> StringName:
	return &"damage"
