class_name AttributeModifier
extends ComponentData
## "+7 attack damage while in the main hand": one record in AttributeModifiersComponent.modifiers.

## Which attribute. Suggestions pop up in the inspector but any name is accepted.
@export_custom(PROPERTY_HINT_ENUM_SUGGESTION, "attack_damage,attack_speed,armor,armor_toughness,max_health,movement_speed,knockback_resistance,attack_knockback,mining_efficiency,block_break_speed,block_interaction_range,entity_interaction_range,jump_strength,gravity,luck,safe_fall_distance,step_height,sneaking_speed,water_movement_efficiency") var type: StringName
## Unique name of this modifier, so it can be found and removed again ("base_attack_damage").
@export var modifier_id: StringName
@export var amount: float = 0.0
@export_enum("add_value", "add_multiplied_base", "add_multiplied_total") var operation: String = "add_value"
@export_enum("any", "hand", "armor", "mainhand", "offhand", "head", "chest", "legs", "feet", "body", "saddle") var slot: String = "any"
@export_enum("default", "hidden", "override") var display: String = "default"
## Only used when display is "override".
@export var display_text: String


## Does this modifier apply to something held or worn in `where` ("mainhand", "head"...)?
func applies_to(where: String) -> bool:
	match slot:
		"any": return true
		"hand": return where == "mainhand" or where == "offhand"
		"armor": return where in ["head", "chest", "legs", "feet", "body"]
		_: return slot == where
