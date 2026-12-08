shader_type spatial;
render_mode cull_disabled, vertex_lighting, shadows_disabled, depth_prepass_alpha;

#include "res://assets/shaders/biome_tint.gdshaderinc" // adjust to wherever you put it

// Crossed-quad plants (grass, ferns, flowers, crops). Cut-out transparency.
// Replaces greenery.gdshader AND tinted_greenery.gdshader:
//   use_biome_tint OFF = flowers, crops, saplings (not tinted in Minecraft)
//   use_biome_tint ON  = short grass, tall grass, ferns (set colormap to grass.png)

// Positive values pull the quads inward along their normals (it shrinks the mesh).
uniform float grow_amount: hint_range(0.0, 0.5) = 0.0;
uniform sampler2D albedo_texture: source_color, repeat_enable, filter_nearest;

// Turn the cross 45 degrees. Rotates around the block's own centre (the mesh origin).
// Use `pivot` only if your plant mesh has its origin at a corner (then pivot = vec2(0.5)).
uniform bool diagonal = false;
uniform vec2 pivot = vec2(0.0);

uniform bool use_biome_tint = false;

varying vec3 world_pos;
varying vec3 world_normal;
varying vec3 tint;

vec2 rotate_2d(vec2 p, float angle_rad) {
	float c = cos(angle_rad);
	float s = sin(angle_rad);
	return mat2(vec2(c, -s), vec2(s, c)) * p;
}

void vertex() {
	bool baked = CUSTOM0.w > 0.5; // chunk mesh: VERTEX is already in chunk space

	// The texture projection is worked out from the UNROTATED quad, so rotating the
	// geometry never squashes or shifts the texture.
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);

	if (diagonal) {
		// Rotate around the block centre, not around (0,0) of whatever space VERTEX is in.
		// On a chunk mesh the block-local position comes from CUSTOM0, so we only add the
		// *change* the rotation makes to it.
		vec3 local = baked ? CUSTOM0.xyz : VERTEX;
		vec2 d = local.xz - pivot;
		VERTEX.xz += rotate_2d(d, radians(45.0)) - d;
		NORMAL.xz = rotate_2d(NORMAL.xz, radians(45.0)); // keeps lighting correct
	}
	VERTEX -= NORMAL * grow_amount;

	tint = vec3(1.0);
	if (use_biome_tint) {
		vec2 cell_xz = baked ? UV2 : MODEL_MATRIX[3].xz; // chunk mesh: cell centre is in UV2
		tint = biome_color(climate_at(cell_xz));
	}
}

void fragment() {
	// Blend the X and Z projections by how much the quad faces each axis (weights add up to 1).
	vec2 w = pow(abs(world_normal.xz), vec2(8.0));
	w /= max(w.x + w.y, 0.00001);

	vec4 tex_x = texture(albedo_texture, 1.0 - world_pos.zy);
	vec4 tex_z = texture(albedo_texture, 1.0 - world_pos.xy);
	vec4 c = tex_x * w.x + tex_z * w.y;

	ALBEDO = c.rgb * tint;
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
