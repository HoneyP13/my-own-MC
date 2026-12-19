class_name Clouds
extends MeshInstance3D
## Flat vanilla-style cloud layer. One huge quad; the shader works out the cloud pattern from
## WORLD position, so moving the quad never shifts the clouds, and every split-screen camera
## sees the same sky. Each cell of clouds.png is `cell_size` blocks wide (12 in vanilla).

@export var sky: SkyTextures:                # your sky.tres; fine to set before or after add_child()
	set(v):
		sky = v
		_apply_sky()
@export var height := 192.0                  # Y of the layer
@export var speed := 0.6                     # blocks per second (vanilla: 0.03/tick)
@export var cell_size := 12.0
@export var fade_start := 220.0              # clouds fade out between these two distances
@export var fade_end := 420.0

var day_night: DayNight
var weather: Weather
var follow: Node3D                           # first player; only keeps the quad under the camera

var _mat := ShaderMaterial.new()
var _scroll := 0.0

const SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform sampler2D cloud_tex : filter_nearest, repeat_enable;
uniform float cell_size = 12.0;
uniform float tex_size = 256.0;
uniform vec2 scroll = vec2(0.0);
uniform vec4 tint : source_color = vec4(1.0);
uniform float opacity = 0.8;
uniform float fade_start = 220.0;
uniform float fade_end = 420.0;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = (wpos.xz + scroll) / (cell_size * tex_size);
	float a = texture(cloud_tex, uv).a;
	float d = length(wpos.xz - CAMERA_POSITION_WORLD.xz);
	a *= 1.0 - smoothstep(fade_start, fade_end, d);
	ALBEDO = tint.rgb;
	ALPHA = a * opacity * tint.a;
}
"""


func _ready() -> void:
	var shader := Shader.new()
	shader.code = SHADER
	_mat.shader = shader
	_apply_sky()
	_mat.set_shader_parameter(&"cell_size", cell_size)
	_mat.set_shader_parameter(&"fade_start", fade_start)
	_mat.set_shader_parameter(&"fade_end", fade_end)

	var quad := PlaneMesh.new()
	quad.size = Vector2(16384.0, 16384.0)
	mesh = quad
	material_override = _mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	extra_cull_margin = 16384.0
	top_level = true


func _apply_sky() -> void:
	if sky == null or sky.clouds == null:
		return
	_mat.set_shader_parameter(&"cloud_tex", sky.clouds)
	_mat.set_shader_parameter(&"tex_size", float(sky.clouds.get_width()))


func _process(delta: float) -> void:
	if sky == null or sky.clouds == null:
		return
	_scroll = fposmod(_scroll + speed * delta, cell_size * float(sky.clouds.get_width()))
	_mat.set_shader_parameter(&"scroll", Vector2(_scroll, 0.0))

	var x := 0.0
	var z := 0.0
	if follow != null:
		x = snappedf(follow.global_position.x, 512.0)
		z = snappedf(follow.global_position.z, 512.0)
	global_position = Vector3(x, height, z)

	# Colour: white by day, warm at dawn/dusk, near-black at night, grey in a storm.
	var daylight := 1.0
	var warm := 0.0
	if day_night != null:
		var h := sin(day_night.fraction() * TAU)
		daylight = smoothstep(-0.15, 0.3, h)
		warm = 1.0 - smoothstep(0.0, 0.35, absf(h))    # strongest when the sun is on the horizon
	var col := Color(0.07, 0.08, 0.14).lerp(Color.WHITE, daylight)
	col = col.lerp(Color(1.0, 0.7, 0.55), warm * 0.5 * daylight)
	var op := 0.8
	if weather != null:
		var o := weather.overcast()
		col = col.lerp(Color(0.35, 0.36, 0.4) * lerpf(0.35, 1.0, daylight), o)
		op = lerpf(0.8, 0.95, o)
		col = col.lerp(Color.WHITE, weather.flash * 0.6)
	_mat.set_shader_parameter(&"tint", col)
	_mat.set_shader_parameter(&"opacity", op)
