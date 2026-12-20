shader_type spatial;
render_mode unshaded, cull_disabled;

// The furnace stays lit. Only flame tips and individual sparks move.
varying vec3 heat;
varying float pulse;
void vertex() {
	heat = COLOR.rgb;
	float t = floor(TIME * 13.) / 13.;
	pulse = sin(t * 7.2 + VERTEX.x * 6.0) + .42 * cos(t * 11.3 + heat.g * 24.);
	if (heat.b > .90) {
		float rise = fract(t * .57 + heat.g);
		VERTEX.y += rise * 1.77;
		VERTEX.x += rise * sin(t * 2.1 + heat.g * 69.) * .52;
	} else {
		VERTEX.y += .11 * heat.g * pulse;
		VERTEX.x += .073 * heat.g * sin(8.0 * t + VERTEX.y);
	}
}

void fragment() {
	vec3 glow = mix(vec3(.95,.072,.016), vec3(1.0,.85,.19), clamp(heat.r + pulse*.09, 0.,1.));
	ALBEDO = glow * (1.05 + .18 * pulse);
}
