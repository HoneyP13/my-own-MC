class_name AttackRangeComponent
extends ItemComponent
## How far this item can hit. Reaches are in blocks.

@export_range(0.0, 64.0, 0.1) var min_reach: float = 0.0
@export_range(0.0, 64.0, 0.1) var max_reach: float = 3.0
@export_range(0.0, 64.0, 0.1) var min_creative_reach: float = 0.0
@export_range(0.0, 64.0, 0.1) var max_creative_reach: float = 5.0
## How much bigger than its real size a target counts as when aiming at it.
@export_range(0.0, 1.0, 0.01) var hitbox_margin: float = 0.3
@export var mob_factor: float = 1.0


func get_id() -> StringName:
	return &"attack_range"


func reach(creative: bool) -> float:
	return max_creative_reach if creative else max_reach
