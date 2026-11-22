shader_type spatial;
render_mode cull_back;

// Cube-shaped blocks with cut-out transparency AND a biome tint: leaves.
// Based on transparent.gdshader (same world-position projection, grow_amount and as_item).
//
//   albedo_texture   the grey leaf texture
//   colormap         foliage.png
//   leave climate_map / climate_origin / climate_size alone: BiomeTint fills them in at runtime.
// Spruce and birch leaves have a fixed colour in Minecraft instead: tick use_fixed_tint and set fixed_tint to
//   spruce (0.380, 0.600, 0.380)    birch (0.502, 0.655, 0.333)     (#619961 / #80A755 divided by 255)

uniform float grow_amount: hint_range(0.0, 2.0) = 0.0;
uniform sampler2D albedo_texture: source_color, repeat_enable, filter_nearest;
instance uniform float as_item = 0.0;

uniform sampler2D colormap: source_color, filter_linear, repeat_disable;
uniform bool use_fixed_tint = false;
uniform vec3 fixed_tint = vec3(0.380, 0.600, 0.380); // plain sRGB numbers (no colour picker, on purpose)
uniform sampler2D climate_map: filter_linear, repeat_disable, hint_default_white;
uniform vec2 climate_origin = vec2(-48.0, -48.0);
uniform vec2 climate_size = vec2(96.0, 96.0);
uniform vec2 item_climate = vec2(0.8, 0.4);

varying vec3 world_pos;
varying vec3 world_normal;
varying vec3 tint;

vec3 srgb_to_linear_color(vec3 c) {
	vec3 lo = c / 12.92;
	vec3 hi = pow((c + 0.055) / 1.055, vec3(2.4));
	return mix(hi, lo, step(c, vec3(0.04045)));
}

vec3 biome_color(vec2 climate) {
	float t = clamp(climate.x, 0.0, 1.0);
	float d = clamp(climate.y, 0.0, 1.0) * t;
	return textureLod(colormap, (vec2(1.0 - t, 1.0 - d) * 255.0 + 0.5) / 256.0, 0.0).rgb;
}

void vertex() {
	VERTEX -= NORMAL * grow_amount;
	bool item = as_item > 0.5;
	world_pos = item ? VERTEX + vec3(0.5) : (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = item ? NORMAL : normalize(mat3(MODEL_MATRIX) * NORMAL);
	vec2 climate = item ? item_climate
			: textureLod(climate_map, (MODEL_MATRIX[3].xz - climate_origin) / climate_size, 0.0).rg;
	tint = use_fixed_tint ? srgb_to_linear_color(fixed_tint) : biome_color(climate);
}

void fragment() {
	vec3 a = abs(world_normal);
	vec2 uv = (a.x >= a.y && a.x >= a.z) ? 1.0 - world_pos.zy
			: (a.y >= a.z)               ? 1.0 - world_pos.xz
			:                              1.0 - world_pos.xy;
	vec4 c = texture(albedo_texture, uv); // one lookup gives both colour and alpha

	ALBEDO = c.rgb * tint;
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
