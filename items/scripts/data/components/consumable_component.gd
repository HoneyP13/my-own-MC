class_name ConsumableComponent
extends ItemComponent
## Makes an item something you use over time: eating, drinking.

@export var consume_seconds: float = 1.6
@export_enum("none", "eat", "drink", "block", "bow", "spear", "crossbow", "spyglass", "toot_horn", "brush") var animation: String = "eat"
## Sound path while consuming.
@export var sound: StringName
@export var has_consume_particles: bool = true
## What happens when it finishes. Each entry can be a different kind (ApplyEffectsConsume, RemoveEffectsConsume...).
@export var on_consume_effects: Array[ConsumeEffect]


func get_id() -> StringName:
	return &"consumable"


func finish(target: Node) -> void:
	for e in on_consume_effects:
		if e != null:
			e.apply(target)
