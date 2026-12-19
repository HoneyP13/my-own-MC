extends Control

@export var panorama_0: Array[Texture2D]
@export var panorama_1: Array[Texture2D]
@export var panorama_2: Array[Texture2D]
@export var panorama_3: Array[Texture2D]
@export var panorama_4: Array[Texture2D]
@export var panorama_5: Array[Texture2D]


@onready var cam := $Panorama/SubViewport/Camera3D
var mat: ShaderMaterial

func _ready() -> void:
	var env: Environment = cam.environment
	var sky: Sky = env.sky
	mat = sky.sky_material

func _on_option_button_item_selected(index: int) -> void:
	var panoramas := [panorama_0,panorama_1,panorama_2,panorama_3,panorama_4,panorama_5]
	for n in panoramas.size():
		mat.set_shader_parameter(&"texture_%s" % n, panoramas[n][index])
	
