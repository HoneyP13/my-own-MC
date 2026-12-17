shader_type spatial;
render_mode cull_back, unshaded;

#include "res://assets/shaders/light.gdshaderinc"
#include "res://assets/shaders/animated_texture.gdshaderinc" // adjust to wherever you put it

// UV-based animated surface (magma, sea lantern, prismarine, crimson stem...).
// `strip` is the vertical strip of frames; the importer sets fps / interpolate from the .mcmeta file.
// UV 0..1 covers ONE frame, which is exactly what Java model UVs give you.

uniform sampler2D strip: source_color, filter_nearest_mipmap, repeat_enable;
uniform float fps = 10.0;            // 20 / the .mcmeta "frametime"
uniform bool interpolate = false;    // the .mcmeta "interpolate" flag
uniform float emission_strength = 0.0;

void fragment() {
	vec4 c = anim_sample(strip, UV, TIME * fps, interpolate);
	ALBEDO = c.rgb;
	EMISSION = c.rgb * emission_strength;
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ALBEDO *= block_light_factor(COLOR);
}
