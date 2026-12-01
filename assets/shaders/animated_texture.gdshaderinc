// Minecraft-style animated textures: one vertical strip of square frames
// (lava_still.png, water_still.png, magma.png, crimson_stem.png, ...).
//
// The frame count is worked out from the texture itself (height / width), so:
//   - a square texture = 1 frame = a normal static texture, nothing to configure
//   - a tall texture   = an animation, and it just plays
// Needs the sampler to use filter_nearest (no mipmaps), or frames will bleed into each other.
//
//   frame_pos  frames elapsed, i.e. TIME * fps  (fps = 20 / the .mcmeta "frametime")
//   blend      the .mcmeta "interpolate" flag: cross-fade into the next frame
vec4 anim_sample(sampler2D tex, vec2 uv, float frame_pos, bool blend) {
	ivec2 sz = textureSize(tex, 0);
	int n = max(sz.y / sz.x, 1);
	vec2 u = fract(uv);

	int f0 = int(floor(frame_pos)) % n;
	int f1 = (f0 + 1) % n;
	vec4 a = texture(tex, vec2(u.x, (u.y + float(f0)) / float(n)));
	vec4 b = texture(tex, vec2(u.x, (u.y + float(f1)) / float(n)));
	return mix(a, b, blend ? fract(frame_pos) : 0.0);
}
