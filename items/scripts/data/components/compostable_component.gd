class_name CompostableComponent
extends ItemComponent
## Can go in a composter. `chance` is the odds that adding it raises the level.

@export_range(0.0, 1.0, 0.01) var chance: float = 0.3


func get_id() -> StringName:
	return &"compostable"
