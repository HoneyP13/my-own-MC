shader_type spatial;
render_mode depth_draw_always, vertex_lighting;

// Grass block: top and the green fringe on the sides are tinted by biome, the dirt is not.
// Based on constant_texture_3: same world-position projection, same face flips, same as_item / grow_amount.
//
//   colormap            grass.png
//   texture_side_overlay  grass_block_side_overlay.png (grey fringe, see-through elsewhere) and tick use_side_overlay.
//                       Without it, leave use_side_overlay off: the fringe is found from the green pixels of texture_side.
//   leave climate_map / climate_origin / climate_size alone: BiomeTint fills them in at runtime.

uniform sampler2D texture_top: source_color, repeat_enable, filter_nearest;
uniform sampler2D texture_side: source_color, repeat_enable, filter_nearest;
uniform sampler2D texture_side_overlay: source_color, repeat_enable, filter_nearest, hint_default_transparent;
uniform sampler2D texture_bottom: source_color, repeat_enable, filter_nearest;
uniform bool use_side_overlay = false;
uniform float grow_amount: hint_range(0.0, 2.0) = 0.0;
instance uniform float as_item = 0.0;

uniform sampler2D colormap: source_color, filter_linear, repeat_disable;
uniform sampler2D climate_map: filter_linear, repeat_enable, hint_default_white;
uniform vec2 climate_origin = vec2(-48.0, -48.0);
uniform vec2 climate_size = vec2(96.0, 96.0);
uniform vec2 item_climate = vec2(0.8, 0.4); // temperature, rainfall used when drawn as an item (in hand, dropped): plains

varying vec3 world_pos;
varying vec3 world_normal;
varying vec3 tint; // the biome colour, the same for every face of a block

// grass.png / foliage.png: x = 1 - temperature, y = 1 - temperature * rainfall (Minecraft's own rule).
vec3 biome_color(vec2 climate) {
	float t = clamp(climate.x, 0.0, 1.0);
	float d = clamp(climate.y, 0.0, 1.0) * t;
	return textureLod(colormap, (vec2(1.0 - t, 1.0 - d) * 255.0 + 0.5) / 256.0, 0.0).rgb;
}

void vertex() {
	VERTEX.xz -= NORMAL.xz * grow_amount;
	bool item = as_item > 0.5;
	world_pos = item ? VERTEX + vec3(0.5) : (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = item ? NORMAL : normalize(mat3(MODEL_MATRIX) * NORMAL);
	// Where this block sits: on a chunk mesh the cell centre is in UV2 (MODEL_MATRIX[3] would be the whole
	// chunk's origin); for items and GridMap it is still MODEL_MATRIX[3].
	vec2 cell_xz = (CUSTOM0.w > 0.5) ? UV2 : MODEL_MATRIX[3].xz;
	vec2 climate = item ? item_climate
			: textureLod(climate_map, (cell_xz - climate_origin) / climate_size, 0.0).rg;
	tint = biome_color(climate);
}

void fragment() {
	vec3 a = abs(world_normal);
	vec3 albedo;
	if (a.y > a.x && a.y > a.z) {
		vec2 uv = 1.0 - world_pos.xz;
		albedo = (world_normal.y > 0.0) ? texture(texture_top, uv).rgb * tint : texture(texture_bottom, uv).rgb;
	} else {
		vec2 uv;
		if (a.x >= a.z) {
			uv = (world_normal.x > 0.0) ? 1.0 - world_pos.zy : vec2(world_pos.z, 1.0 - world_pos.y);
		} else {
			uv = (world_normal.z > 0.0) ? vec2(world_pos.x, 1.0 - world_pos.y) : 1.0 - world_pos.xy;
		}
		vec3 side = texture(texture_side, uv).rgb;
		float fringe;
		vec3 fringe_grey;
		if (use_side_overlay) {
			vec4 ov = texture(texture_side_overlay, uv);
			fringe = ov.a;
			fringe_grey = ov.rgb;
		} else {
			fringe = step(max(side.r, side.b) + 0.02, side.g); // green pixels = the grass fringe
			fringe_grey = vec3(dot(side, vec3(0.2126, 0.7152, 0.0722)));
		}
		albedo = mix(side, fringe_grey * tint, fringe);
	}
	ALBEDO = albedo;
}
