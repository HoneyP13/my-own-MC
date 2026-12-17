# screen_overlay.gd
class_name ScreenOverlay extends Resource

@export var id: StringName
@export var texture: Texture2D
@export var tint := Color.WHITE        # alpha is the max opacity
@export var fade_in := 0.15
@export var fade_out := 0.3
@export var blend_add := false         # glints and flashes want additive
@export var layer_order := 0           # higher draws on top
@export var material: ShaderMaterial   # optional, e.g. wobble for nausea
