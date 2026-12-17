shader_type spatial;
render_mode cull_back;

#include "res://assets/shaders/biome_tint.gdshaderinc" // adjust to wherever you put it

// Cube-shaped blocks with cut-out transparency (leaves, glass, ...).
// Replaces transparent.gdshader AND tinted_transparent.gdshader.
//
//   tint_mode None   = glass, plain cut-out blocks
//   tint_mode Biome  = oak / jungle / acacia leaves (colormap = foliage.png)
//   tint_mode Fixed  = spruce (0.380, 0.600, 0.380)   birch (0.502, 0.655, 0.333)

uniform float grow_amount: hint_range(0.0, 2.0) = 0.0;
uniform sampler2D albedo_texture: source_color, repeat_enable, filter_nearest;
instance uniform float as_item = 0.0;

uniform int tint_mode: hint_enum("None", "Biome", "Fixed") = 0;
uniform vec3 fixed_tint = vec3(0.380, 0.600, 0.380); // plain sRGB numbers (no colour picker, on purpose)
uniform vec2 item_climate = vec2(0.8, 0.4);           // used when drawn as an item: plains

varying vec3 world_pos;
varying vec3 world_normal;
varying vec3 tint;

void vertex() {
	VERTEX -= NORMAL * grow_amount;
	bool item = as_item > 0.5;
	world_pos = item ? VERTEX + vec3(0.5) : (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = item ? NORMAL : normalize(mat3(MODEL_MATRIX) * NORMAL);

	tint = vec3(1.0);
	if (tint_mode == 1) {
		vec2 cell_xz = (CUSTOM0.w > 0.5) ? UV2 : MODEL_MATRIX[3].xz;
		tint = biome_color(item ? item_climate : climate_at(cell_xz));
	} else if (tint_mode == 2) {
		tint = srgb_to_linear_color(fixed_tint);
	}
}

void fragment() {
	vec3 a = abs(world_normal);
	vec2 uv = (a.x >= a.y && a.x >= a.z) ? 1.0 - world_pos.zy
			: (a.y >= a.z)               ? 1.0 - world_pos.xz
			:                              1.0 - world_pos.xy;
	vec4 c = texture(albedo_texture, uv);

	ALBEDO = c.rgb * tint;
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ALBEDO *= COLOR.rgb; // TEST
}
