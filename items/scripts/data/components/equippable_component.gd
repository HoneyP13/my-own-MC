class_name EquippableComponent
extends ItemComponent
## Can be worn (or held in a slot other than the hand).

@export_enum("head", "chest", "legs", "feet", "body", "mainhand", "offhand", "saddle") var slot: String = "head"
@export var equip_sound: StringName
## Which armor model/texture to draw it with.
@export var asset_id: StringName
@export var swappable: bool = true
@export var damage_on_hurt: bool = true


func get_id() -> StringName:
	return &"equippable"
