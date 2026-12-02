shader_type spatial;
render_mode cull_disabled, vertex_lighting, shadows_disabled, depth_prepass_alpha;

// Crossed-quad plants (short grass, tall grass, ferns) with a biome tint. Cut-out transparency.
// Based on greenery.gdshader (same world-position projection and grow_amount).
//
//   albedo_texture   the grey plant texture
//   colormap         grass.png
//   leave climate_map / climate_origin / climate_size alone: BiomeTint fills them in at runtime.
// Flowers and crops are NOT tinted in Minecraft: keep those on the plain greenery shader.

uniform float grow_amount: hint_range(0.0, 0.5) = 0.0;
uniform sampler2D albedo_texture: source_color, repeat_enable, filter_nearest;
uniform bool diagonal = false;

uniform sampler2D colormap: source_color, filter_linear, repeat_disable;
uniform sampler2D climate_map: filter_linear, repeat_enable, hint_default_white;
uniform vec2 climate_origin = vec2(-48.0, -48.0);
uniform vec2 climate_size = vec2(96.0, 96.0);

varying vec3 world_pos;
varying vec3 world_normal;
varying vec3 tint;

vec3 biome_color(vec2 climate) {
	float t = clamp(climate.x, 0.0, 1.0);
	float d = clamp(climate.y, 0.0, 1.0) * t;
	return textureLod(colormap, (vec2(1.0 - t, 1.0 - d) * 255.0 + 0.5) / 256.0, 0.0).rgb;
}

vec2 rotate_2d(vec2 p, float angle_rad) {
	float c = cos(angle_rad);
	float s = sin(angle_rad);
	return mat2(vec2(c, -s), vec2(s, c)) * p;
}


void vertex() {
	VERTEX -= NORMAL * grow_amount;
	if (diagonal) {
		VERTEX.xz = rotate_2d(VERTEX.xz, radians(45.0));
	}
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
	// Where this block sits: on a chunk mesh the cell centre is in UV2 (MODEL_MATRIX[3] would be the whole
	// chunk's origin); for items and GridMap it is still MODEL_MATRIX[3].
	vec2 cell_xz = (CUSTOM0.w > 0.5) ? UV2 : MODEL_MATRIX[3].xz;
	vec2 climate = textureLod(climate_map, (cell_xz - climate_origin) / climate_size, 0.0).rg;
	tint = biome_color(climate);
}

void fragment() {
	vec2 w = pow(abs(world_normal.xz), vec2(8.0));
	w /= max(w.x + w.y, 0.00001);

	vec4 tex_x = texture(albedo_texture, 1.0 - world_pos.zy);
	vec4 tex_z = texture(albedo_texture, 1.0 - world_pos.xy);
	vec4 c = tex_x * w.x + tex_z * w.y;

	ALBEDO = c.rgb * tint;
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
