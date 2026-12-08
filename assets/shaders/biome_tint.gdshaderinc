// Shared biome-tint code. #include this from any shader that tints by biome
// (plants, leaves, grass block, ...). Put it next to animated_texture.gdshaderinc.
//
//   colormap         grass.png or foliage.png
//   climate_map      filled in at runtime by BiomeTint.apply()
//   climate_origin / climate_size   same, leave alone

uniform sampler2D colormap: source_color, filter_linear, repeat_disable;
uniform sampler2D climate_map: filter_linear, repeat_enable, hint_default_white;
uniform vec2 climate_origin = vec2(-48.0, -48.0);
uniform vec2 climate_size = vec2(96.0, 96.0);

// grass.png / foliage.png: x = 1 - temperature, y = 1 - temperature * rainfall (Minecraft's own rule).
vec3 biome_color(vec2 climate) {
	float t = clamp(climate.x, 0.0, 1.0);
	float d = clamp(climate.y, 0.0, 1.0) * t;
	return textureLod(colormap, (vec2(1.0 - t, 1.0 - d) * 255.0 + 0.5) / 256.0, 0.0).rgb;
}

// Call from vertex(). cell_xz is the block's position on the XZ plane.
vec2 climate_at(vec2 cell_xz) {
	return textureLod(climate_map, (cell_xz - climate_origin) / climate_size, 0.0).rg;
}

vec3 srgb_to_linear_color(vec3 c) {
	vec3 lo = c / 12.92;
	vec3 hi = pow((c + 0.055) / 1.055, vec3(2.4));
	return mix(hi, lo, step(c, vec3(0.04045)));
}
