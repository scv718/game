shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_disabled, shadows_disabled;

varying vec3 vapor;
varying float lift;
varying float phase;

void vertex() {
	VERTEX.xy -= UV * .005;
	phase = fract(dot(VERTEX.xz, vec2(12.7, 35.29)));
	lift = fract(TIME * (.335 + phase * .241) + 7.7 * phase);
	float radius = UV2.x * (.31 + lift * .93);
	float wave = sin(lift * 7.0 + phase * 11.8);
	VERTEX += vec3((.108 * wave - .065) * lift, lift * UV2.y, wave * lift * .094);
	VERTEX += (INV_VIEW_MATRIX[0].xyz * UV.x * .77 + INV_VIEW_MATRIX[1].xyz * UV.y * 1.71) * radius;
	vapor = pow(COLOR.rgb, vec3(2.2));
}

void fragment() {
	vec2 p = UV;
	p.x += .29 * sin(p.y * 2.7 + phase * 32. + lift * 9.);
	float veil = max(0., 1. - dot(p, p));
	ALBEDO = vapor;
	ALPHA = .114 * veil * veil * smoothstep(0., .23, lift) * (1. - smoothstep(.23, 1., lift));
}
