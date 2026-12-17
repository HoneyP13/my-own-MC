// Minecraft-style light for chunk meshes. Put this file at res://shaders/light.gdshaderinc
//
// The mesher writes COLOR = (sky light / 15, block light / 15, 0, 1). This turns it into a brightness.
// `sky_darken` is a global shader parameter (Project Settings > Shader Globals) that DayNight sets:
// 0 = full day, 11 = deep night. It is subtracted from the sky light, exactly like Minecraft does.

global uniform float sky_darken;

float block_light_factor(vec4 vertex_color) {
	// Things that are not chunk meshes (items, GridMap, mobs) have white vertex colours: leave them alone.
	if (vertex_color.b > 0.5) {
		return 1.0;
	}
	float sky = max(vertex_color.r * 15.0 - sky_darken, 0.0);
	float level = max(sky, vertex_color.g * 15.0);
	return max(0.05, pow(0.8, 15.0 - level));
}
