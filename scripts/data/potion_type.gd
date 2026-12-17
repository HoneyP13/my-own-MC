# potion_type.gd
class_name PotionType extends Resource

@export var id: StringName
@export var tint: Color
@export var effects: Array[StatusEffect]
@export var duration := 180.0
