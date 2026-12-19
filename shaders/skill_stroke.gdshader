shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;

// UV = (birth, lifetime) within one effect. Lifetime 0 is a persistent stroke.
// CUSTOM0 stores displacement and fall in the local coordinates of the effect.
instance uniform float phase = 0.0;
instance uniform float opacity = 1.0;

void vertex() {
	if (UV.y > 0.0) {
		float t = clamp((phase - UV.x) / UV.y, 0.0, 1.0);
		float travel = t * (1.65 - 0.65 * t);
		VERTEX += CUSTOM0.xyz * travel;
		VERTEX.y -= CUSTOM0.w * t * t;
		COLOR.a *= smoothstep(0.0, 0.075, t) * (1.0 - smoothstep(0.32, 1.0, t));
	}
}

void fragment() {
	// UV2 is zero along hard brush strokes, [-1,1] across soft glints.
	float glow = clamp(1.0 - dot(UV2, UV2), 0.0, 1.0);
	vec3 ink = COLOR.rgb;
	if (!OUTPUT_IS_SRGB) {
		ink = ink * (ink * (ink * 0.305306011 + 0.682171111) + 0.012522878);
	}
	ALBEDO = ink;
	ALPHA = COLOR.a * opacity * glow * glow * glow;
}
