shader_type spatial;
render_mode unshaded;

#include "res://assets/shaders/light.gdshaderinc"
#include "res://assets/shaders/animated_texture.gdshaderinc" // adjust to wherever you put it

uniform float transparency: hint_range(0.0, 1.0) = 0.0;
uniform bool emissive = false;
uniform sampler2D albedo_texture: source_color, repeat_enable, filter_nearest_mipmap;

// Animation. Frame count comes from the texture; fps = 20 / frametime from the .mcmeta.
uniform float fps = 10.0;
uniform bool interpolate = false;

// Biome water tint. Turn on for water only (lava / anything emissive leaves it off).
// BiomeTint.apply() fills in climate_map / origin / size, same as the other tint shaders.
uniform bool use_biome_tint = false;
uniform sampler2D climate_map: filter_linear, repeat_enable, hint_default_white;
uniform vec2 climate_origin = vec2(-48.0, -48.0);
uniform vec2 climate_size = vec2(96.0, 96.0);

varying vec3 world_pos;
varying vec3 world_normal;
varying vec3 tint;

vec3 srgb_to_linear(vec3 c) {
	return pow(c, vec3(2.2));
}

// Approximation: vanilla water colours are hand-set per biome, not derived from temperature.
// This ramps through the real vanilla colours by temperature. Tweak the stops to taste.
vec3 water_color(float temperature) {
	vec3 frozen   = srgb_to_linear(vec3(0.224, 0.220, 0.788)); // #3938C9
	vec3 cold     = srgb_to_linear(vec3(0.239, 0.341, 0.839)); // #3D57D6
	vec3 normal   = srgb_to_linear(vec3(0.247, 0.463, 0.894)); // #3F76E4 (default water)
	vec3 lukewarm = srgb_to_linear(vec3(0.271, 0.678, 0.949)); // #45ADF2
	vec3 c = mix(frozen, cold, smoothstep(0.0, 0.4, temperature));
	c = mix(c, normal, smoothstep(0.4, 0.8, temperature));
	c = mix(c, lukewarm, smoothstep(0.85, 1.0, temperature));
	return c;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);

	tint = vec3(1.0);
	if (use_biome_tint) {
		vec2 cell_xz = (CUSTOM0.w > 0.5) ? UV2 : MODEL_MATRIX[3].xz; // chunk mesh: cell centre is in UV2
		vec2 climate = textureLod(climate_map, (cell_xz - climate_origin) / climate_size, 0.0).rg;
		tint = water_color(clamp(climate.x, 0.0, 1.0));
	}
}

void fragment() {
	vec3 a = abs(world_normal);
	vec2 uv = (a.x >= a.y && a.x >= a.z) ? 1.0 - world_pos.zy
			: (a.y >= a.z)               ? 1.0 - world_pos.xz
			:                              1.0 - world_pos.xy;
	vec4 c = anim_sample(albedo_texture, uv, TIME * fps, interpolate);

	ALBEDO = c.rgb * tint;
	EMISSION.rgb = emissive ? c.rgb : vec3(0);
	ALPHA -= emissive ? 0.0 : transparency;
	ALBEDO *= block_light_factor(COLOR);
}
