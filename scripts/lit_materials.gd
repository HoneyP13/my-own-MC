class_name LitMaterials
extends RefCounted
## Chunk meshes need a shader to turn their light colours into brightness. Your normal block materials are
## StandardMaterial3D, which can't do that, so SectionView asks this class for a ShaderMaterial copy of each one
## (made once, then reused). Materials that are already ShaderMaterials are returned untouched: those are your
## own shaders (grass, leaves, water...) and they must use light.gdshaderinc themselves.
##
## What the copy keeps: albedo texture and colour, texture filter, transparency (opaque / alpha scissor / alpha),
## culling and UV scale/offset. What it drops: shading (it is unshaded, like Minecraft), normal maps, emission,
## roughness and friends.

const INCLUDE_PATH := "res://assets/shaders/light.gdshaderinc"   # change if you put the file elsewhere

static var _shaders := {}    # variant text -> Shader
static var _copies := {}     # original material -> ShaderMaterial


static func for_chunk(mat: Material) -> Material:
	if not (mat is BaseMaterial3D):
		return mat
	if _copies.has(mat):
		return _copies[mat]
	var b := mat as BaseMaterial3D
	var sm := ShaderMaterial.new()
	sm.shader = _shader_for(b)
	sm.set_shader_parameter("albedo_tex", b.albedo_texture)
	sm.set_shader_parameter("albedo_color", b.albedo_color)
	sm.set_shader_parameter("scissor", b.alpha_scissor_threshold)
	sm.set_shader_parameter("uv1_scale", b.uv1_scale)
	sm.set_shader_parameter("uv1_offset", b.uv1_offset)
	sm.render_priority = b.render_priority
	_copies[mat] = sm
	return sm


static func _shader_for(b: BaseMaterial3D) -> Shader:
	var modes := PackedStringArray(["unshaded"])
	match b.cull_mode:
		BaseMaterial3D.CULL_DISABLED: modes.append("cull_disabled")
		BaseMaterial3D.CULL_FRONT: modes.append("cull_front")
		_: modes.append("cull_back")
	var alpha := ""
	match b.transparency:
		BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR:
			alpha = "ALPHA_SCISSOR_THRESHOLD = scissor;\n\tALPHA = t.a;"
		BaseMaterial3D.TRANSPARENCY_ALPHA_HASH:
			alpha = "ALPHA_HASH_SCALE = 1.0;\n\tALPHA = t.a;"
		BaseMaterial3D.TRANSPARENCY_ALPHA, BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS:
			alpha = "ALPHA = t.a;"
			if b.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS:
				modes.append("depth_prepass_alpha")
	var hint := ""
	match b.texture_filter:
		BaseMaterial3D.TEXTURE_FILTER_NEAREST: hint = ", filter_nearest"
		BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS, BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS_ANISOTROPIC:
			hint = ", filter_nearest_mipmap"
		BaseMaterial3D.TEXTURE_FILTER_LINEAR: hint = ", filter_linear"
		BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS, BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC:
			hint = ", filter_linear_mipmap"
	var code := """shader_type spatial;
render_mode %s;
#include "%s"

uniform sampler2D albedo_tex : source_color%s;
uniform vec4 albedo_color : source_color = vec4(1.0);
uniform float scissor = 0.5;
uniform vec3 uv1_scale = vec3(1.0);
uniform vec3 uv1_offset = vec3(0.0);

void vertex() {
	UV = UV * uv1_scale.xy + uv1_offset.xy;
}

void fragment() {
	vec4 t = texture(albedo_tex, UV) * albedo_color;
	ALBEDO = t.rgb * block_light_factor(COLOR);
	%s
}
""" % [", ".join(modes), INCLUDE_PATH, hint, alpha]
	var shader: Shader = _shaders.get(code)
	if shader == null:
		shader = Shader.new()
		shader.code = code
		_shaders[code] = shader
	return shader
