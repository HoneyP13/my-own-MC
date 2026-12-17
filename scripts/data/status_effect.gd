# status_effect.gd
class_name StatusEffect extends Resource

@export var id: StringName
@export var icon: Texture2D     # replaces the preload constant
@export var particle_color: Color
@export var beneficial := true
@export var overlay: ScreenOverlay
