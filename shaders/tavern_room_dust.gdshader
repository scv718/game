shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_disabled, shadows_disabled;

varying vec3 color;
varying float brightness;

void vertex() {
	VERTEX.xy -= UV * .005;
	float seed = fract(dot(VERTEX.xz, vec2(.731, .473)) * 43.5);
	float drift = 70.2 * seed + TIME * (.46 + .84 * UV2.y);
	float swirl = sin(drift);
	float beat = .5 + .5 * sin(TIME * 1.1 + seed * 45.2);
	float near_window = smoothstep(2.18, 4., VERTEX.x);
	brightness = (.15 + .42 * near_window) * (.1 + .9 * beat);
	color = pow(COLOR.rgb, vec3(2.2)) * 1.28;
	VERTEX += vec3(sin(drift + 1.56) * .29, swirl * .24, sin(TIME * .354 + 61. * seed) * .185);
	float radius = UV2.x * (.72 + .31 * beat);
	VERTEX += (INV_VIEW_MATRIX[0].xyz * UV.x + INV_VIEW_MATRIX[1].xyz * UV.y) * radius;
}

void fragment() {
	ALBEDO = color;
	ALPHA = brightness * (1. - smoothstep(.05, .85, dot(UV, UV)));
}
