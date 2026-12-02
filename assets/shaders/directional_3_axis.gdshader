shader_type spatial;
render_mode cull_back, vertex_lighting, shadows_disabled, depth_prepass_alpha;

#include "res://assets/shaders/animated_texture.gdshaderinc" // adjust to wherever you put it

// Logs, pillars, anything with end caps on one pair of faces.
//
// The old version had a `direction` uniform. Uniforms live on the *material*, and every cell of the
// same MeshLibrary item shares that material, so changing it turned ALL of those blocks at once.
//
// This version works in the block's OWN space instead: texture_top is drawn on the block's local
// +Y / -Y faces and texture_side on the other four. Rotating a cell then turns the textures with
// it, so one MeshLibrary item covers every orientation:
//   - in the editor, rotate the GridMap cursor with A / S / D while painting
//   - in code, pass an orientation to GridMap.set_cell_item(cell, item, orientation)
//
// Either texture can be static (square) or an animated strip (tall); it's detected per texture.
//   crimson / warped stem:   texture_top = *_stem_top (static),  texture_side = *_stem (animated)
//   crimson / warped hyphae: texture_top and texture_side both = the animated *_stem texture

uniform sampler2D texture_top: source_color, repeat_enable, filter_nearest;  // the end caps
uniform sampler2D texture_side: source_color, repeat_enable, filter_nearest; // the bark

// Where the block's corner sits relative to the mesh origin. 0.5 = cube centred on its origin
// (a BoxMesh, or a cube made in Blender/Blockbench with the origin in the middle).
// Use 0.0 if your mesh has its origin at a corner.
uniform vec3 corner_offset = vec3(0.5);

uniform float fps = 10.0;          // 20 / the .mcmeta "frametime"
uniform bool interpolate = false;  // the .mcmeta "interpolate" flag

varying vec3 block_pos;    // position inside the block, 0..1, in the block's own (unrotated) space
varying vec3 block_normal; // face direction in the block's own space

void vertex() {
	// On a chunk mesh (CUSTOM0.w == 1) the block-local vertex and normal come from CUSTOM0 / CUSTOM1,
	// because VERTEX is already turned and moved into chunk space. Items and GridMap still use VERTEX / NORMAL.
	bool baked = CUSTOM0.w > 0.5;
	block_pos = (baked ? CUSTOM0.xyz : VERTEX) + corner_offset;
	block_normal = baked ? CUSTOM1.xyz : NORMAL;
}

void fragment() {
	float fp = TIME * fps;
	vec3 a = abs(block_normal);
	vec3 albedo;
	if (a.y > a.x && a.y > a.z) {
		albedo = anim_sample(texture_top, 1.0 - block_pos.xz, fp, interpolate).rgb;
	} else if (a.x > a.z) {
		albedo = anim_sample(texture_side, 1.0 - block_pos.zy, fp, interpolate).rgb;
	} else {
		albedo = anim_sample(texture_side, 1.0 - block_pos.xy, fp, interpolate).rgb;
	}
	ALBEDO = albedo;
}
