class_name UseCooldownComponent
extends ItemComponent
## After use, this item (and every item in the same group) can't be used again for a while (ender pearl).

@export var seconds: float = 1.0
@export var group: StringName


func get_id() -> StringName:
	return &"use_cooldown"
