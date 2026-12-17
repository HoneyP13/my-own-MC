shader_type spatial;
render_mode cull_back, unshaded;

#include "res://assets/shaders/light.gdshaderinc"
#include "res://assets/shaders/biome_tint.gdshaderinc" // adjust to wherever you put it

// UV-based biome-tinted surface for importer / Blockbench meshes (grass block top, leaves, short grass, vines...).
// The importer makes one material per colormap (grass / foliage / dry_foliage) and one per fixed colour.
// BiomeTint.apply() finds it through the climate_map uniform in the include, same as the other tint shaders.

uniform sampler2D albedo_texture: source_color, filter_nearest_mipmap, repeat_disable; // the block atlas
uniform bool cutout = false;
uniform int tint_mode: hint_enum("Biome", "Fixed") = 0;
uniform vec3 fixed_tint = vec3(1.0);            // plain sRGB numbers, used when tint_mode = Fixed
instance uniform float as_item = 0.0;
uniform vec2 item_climate = vec2(0.8, 0.4);     // temperature, rainfall when drawn as an item: plains

varying vec3 tint;

void vertex() {
	if (tint_mode == 1) {
		tint = srgb_to_linear_color(fixed_tint);
	} else {
		vec2 cell_xz = (CUSTOM0.w > 0.5) ? UV2 : MODEL_MATRIX[3].xz; // chunk mesh: cell centre is in UV2
		tint = biome_color(as_item > 0.5 ? item_climate : climate_at(cell_xz));
	}
}

void fragment() {
	vec4 c = texture(albedo_texture, UV);
	ALBEDO = c.rgb * tint;
	ALBEDO *= block_light_factor(COLOR);
	if (cutout) {
		ALPHA = c.a;
		ALPHA_SCISSOR_THRESHOLD = 0.5;
	}
}
