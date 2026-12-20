shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled, fog_disabled;

// Only the thin warning and the upper rim use this material. The earth, tracks
// and debris always use the normal depth test. Keep a subdued line on boots
// and low shields, fade it out under taller silhouettes and roofs.
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
instance uniform float opacity = 1.0;

void fragment() {
	float z = textureLod(scene_depth, SCREEN_UV, 0.0).r;
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, mix(CLIP_SPACE_FAR, 1.0, z));
	vec4 surface = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	float gap = surface.z / surface.w - VERTEX.z;
	float visibility = (1.0 - 0.31 * smoothstep(0.1, 2.65, gap)) * (1.0 - smoothstep(6.1, 10.3, gap));
	float glow = clamp(1.0 - dot(UV2, UV2), 0.0, 1.0);
	vec3 ink = COLOR.rgb;
	if (!OUTPUT_IS_SRGB) {
		ink = ink * (ink * (ink * 0.305306011 + 0.682171111) + 0.012522878);
	}
	ALBEDO = ink * 1.13;
	ALPHA = COLOR.a * opacity * visibility * glow * glow * glow;
}
