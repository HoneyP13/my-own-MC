class_name ToolComponent
extends ItemComponent
## Makes an item a mining tool.

@export var default_mining_speed: float = 1.0
## How much durability one broken block costs.
@export var damage_per_block: int = 1
@export var can_destroy_blocks_in_creative: bool = true
## The stacked part: any number of ToolRule records. Add one per kind of block the tool is good at.
@export var rules: Array[ToolRule]


func get_id() -> StringName:
	return &"tool"


func mining_speed(block_id: StringName, block_tags: Array = []) -> float:
	for r in rules:
		if r != null and r.speed >= 0.0 and r.matches(block_id, block_tags):
			return r.speed
	return default_mining_speed


func is_correct_for_drops(block_id: StringName, block_tags: Array = []) -> bool:
	for r in rules:
		if r != null and r.correct_for_drops != "unset" and r.matches(block_id, block_tags):
			return r.correct_for_drops == "yes"
	return false
