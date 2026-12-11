shader_type spatial;
render_mode cull_back, vertex_lighting, shadows_disabled, depth_prepass_alpha;

uniform sampler2D texture_front: source_color, hint_default_black, repeat_enable, filter_nearest; // local +Z
uniform bool is_top = false;
uniform bool is_mirrored = false;
uniform vec3 corner_offset = vec3(0.5, 0.5, 0.095);

varying vec3 block_pos;
varying vec3 block_normal;

void vertex() {
	block_pos = VERTEX + corner_offset;
	block_normal = NORMAL;
}

void fragment() {
	vec3 a = abs(block_normal);
	vec2 uv;
	vec4 c;
	if (a.y > a.x && a.y > a.z) {
		bool faces_up = block_normal.y > 0.0;
		if (faces_up != is_top) {
			discard; // top face hidden when is_top is false, bottom face hidden when true
		}
		uv = block_pos.xz;
		c = texture(texture_front, uv);
	} else if (a.x > a.z) {
		bool faces_in = block_normal.x > 0.0;
		uv = is_mirrored ? uv = 1.0 - block_pos.zy: vec2(block_pos.z, 1.0 - block_pos.y);
		if (faces_in) {
			uv = is_mirrored ? vec2(block_pos.z, 1.0 - block_pos.y): 1.0 - block_pos.zy;
		}
		c = texture(texture_front, uv);
	} else {
		uv = is_mirrored ? 1.0 - block_pos.xy : vec2(block_pos.x, 1.0 - block_pos.y);
		c = texture(texture_front, uv);
	}
	if (c.a < 0.5) {
		discard;
	}
	ALBEDO = c.rgb;
}
