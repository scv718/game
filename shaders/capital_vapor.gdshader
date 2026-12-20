shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled;

// Small faceted puffs. Each cluster shares a phase, a rise and an opacity.
varying float vapor;
void vertex() {
	float age = fract(floor(TIME * 15.) / 48. + COLOR.r);
	float height = .9 + 2.8 * COLOR.g;
	VERTEX.y += age * height;
	VERTEX.z += height * age * age * .16;
	VERTEX.x += .21 * sin(age * 4.7 + COLOR.r * 6.28);
	vapor = smoothstep(.01,.25,age) * (1. - smoothstep(.48,.98,age)) * COLOR.b;
}
void fragment() {
	ALBEDO = vec3(.87,.91,.96);
	ALPHA = .53 * vapor;
}
