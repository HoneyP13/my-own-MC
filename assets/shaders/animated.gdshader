shader_type spatial;
render_mode cull_back, vertex_lighting, shadows_disabled, depth_prepass_alpha;

uniform sampler2D strip : source_color, filter_nearest, repeat_enable;
uniform int frame_count = 20;
uniform float fps = 10.0;          // 20 ticks/s ÷ mcmeta "frametime"
uniform bool interpolate = false;  // mcmeta "interpolate"
uniform float emission_strength = 0.0; // >0 for lava / magma
uniform float alpha = 1.0;         // ~0.7 for water

vec4 frame_sample(vec2 uv, int f) {
	vec2 u = vec2(fract(uv.x), fract(uv.y));
	return texture(strip, vec2(u.x, (u.y + float(f)) / float(frame_count)));
}

void fragment() {
	float t = TIME * fps;
	int f0 = int(floor(t)) % frame_count;
	vec4 c = frame_sample(UV, f0);
	if (interpolate) {
		int f1 = (f0 + 1) % frame_count;
		c = mix(c, frame_sample(UV, f1), fract(t));
	}
	ALBEDO = c.rgb;
	EMISSION = c.rgb * emission_strength;
	ALPHA = c.a * alpha;
}
