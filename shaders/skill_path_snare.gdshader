shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;

// A billboard in the front rank can cover the entire tripwire. Preserve the
// projected point and give only the static marks a limited depth allowance.
instance uniform float opacity = 1.0;

void vertex() {
	vec4 p = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	if (PROJECTION_MATRIX[3][3] > 0.5) {
		p.z += min(5.8, max(0.0, -p.z - 1.0));
	}
	POSITION = PROJECTION_MATRIX * p;
}

void fragment() {
	float glow = max(0.0, 1.0 - dot(UV2, UV2));
	ALBEDO = COLOR.rgb;
	if (!OUTPUT_IS_SRGB) {
		vec3 c = COLOR.rgb;
		ALBEDO = c * (c * (c * 0.305306011 + 0.682171111) + 0.012522878);
	}
	ALPHA = COLOR.a * opacity * glow * glow * glow;
}
