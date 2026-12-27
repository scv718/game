shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled, fog_disabled;

// Preserve the screen positions of the actual bolt, marked enemy and door.
// A roof or a crowd dims these small signals without hiding their timing.
uniform sampler2D scene_depth : hint_depth_texture, filter_nearest, repeat_disable;
instance uniform float phase = 0.0;
instance uniform float opacity = 1.0;

void vertex() {
	if (UV.y > 0.0) {
		float t = clamp((phase - UV.x) / UV.y, 0.0, 1.0);
		VERTEX += CUSTOM0.xyz * t * (1.86 - 0.86 * t);
		VERTEX.y -= CUSTOM0.w * t * t;
		COLOR.a *= smoothstep(0.0, 0.055, t) * (1.0 - smoothstep(0.43, 1.0, t));
	}
}

void fragment() {
	float depth = textureLod(scene_depth, SCREEN_UV, 0.0).r;
	vec4 front = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, mix(CLIP_SPACE_FAR, 1.0, depth), 1.0);
	float covered = smoothstep(1.4, 6.0, front.z / front.w - VERTEX.z);
	vec3 ink = COLOR.rgb;
	if (!OUTPUT_IS_SRGB) {
		ink = ink * (ink * (ink * 0.305306011 + 0.682171111) + 0.012522878);
	}
	ALBEDO = ink;
	ALPHA = COLOR.a * opacity * mix(1.0, 0.83, covered);
}
