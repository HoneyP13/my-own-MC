shader_type sky;

uniform sampler2D texture_0 : source_color, filter_linear, repeat_disable; // front
uniform sampler2D texture_1 : source_color, filter_linear, repeat_disable; // right
uniform sampler2D texture_2 : source_color, filter_linear, repeat_disable; // back
uniform sampler2D texture_3 : source_color, filter_linear, repeat_disable; // left
uniform sampler2D texture_4 : source_color, filter_linear, repeat_disable; // top
uniform sampler2D texture_5 : source_color, filter_linear, repeat_disable; // bottom

uniform float rotation_speed = 0.02; // radians per second, 0 = static
uniform float brightness = 1.0;

void sky() {
	// Slow spin around the Y axis
	float a = TIME * rotation_speed;
	float c = cos(a);
	float s = sin(a);
	vec3 d = vec3(EYEDIR.x * c - EYEDIR.z * s, EYEDIR.y, EYEDIR.x * s + EYEDIR.z * c);

	vec3 ad = abs(d);
	vec2 uv;
	vec3 col;

	if (ad.x >= ad.y && ad.x >= ad.z) {
		if (d.x > 0.0) { // +X = right
			uv = vec2(-d.z, -d.y) / ad.x * 0.5 + 0.5;
			col = texture(texture_1, uv).rgb;
		} else {         // -X = left
			uv = vec2(d.z, -d.y) / ad.x * 0.5 + 0.5;
			col = texture(texture_3, uv).rgb;
		}
	} else if (ad.y >= ad.z) {
		if (d.y > 0.0) { // +Y = top
			uv = vec2(d.x, d.z) / ad.y * 0.5 + 0.5;
			col = texture(texture_4, uv).rgb;
		} else {         // -Y = bottom
			uv = vec2(d.x, -d.z) / ad.y * 0.5 + 0.5;
			col = texture(texture_5, uv).rgb;
		}
	} else {
		if (d.z > 0.0) { // +Z = back
			uv = vec2(d.x, -d.y) / ad.z * 0.5 + 0.5;
			col = texture(texture_0, uv).rgb;
		} else {         // -Z = front (Godot's default forward)
			uv = vec2(-d.x, -d.y) / ad.z * 0.5 + 0.5;
			col = texture(texture_2, uv).rgb;
		}
	}

	COLOR = col * brightness;
}
