extends Node3D
## For things that aren't mobs: boats, falling blocks, and so on.

@export_group("Variants")
@export var variants: Dictionary[StringName, Texture2D]
## Which key of `variants` to wear (e.g. &"oak" for a boat). Can also be set from code before add_child.
@export var variant: StringName


func _ready() -> void:
	set_variant(variant)


func set_variant(id: StringName) -> void:
	variant = id
	if variants.has(id):
		EntitySkin.apply(self, variants[id])
