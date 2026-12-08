class_name MobEffectDef
extends Resource
## A status effect, as a data file (res://data/effects/speed.tres). It replaces the old Effects enum.
## Anything that needs an effect holds a reference to one of these (pick it in the inspector), so there are no
## numbers to look up, a typo is impossible, and renaming or moving the file can't silently break an item.

## "speed", "regeneration": never changes
@export var id: StringName
@export var display_name: String
@export_enum("beneficial", "harmful", "neutral") var category: String = "neutral"
## True for effects that act once when applied (instant health, instant damage, saturation) and have no duration.
@export var instant: bool = false
@export var color: Color = Color.WHITE
@export var icon: Texture2D
