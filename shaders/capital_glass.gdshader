shader_type spatial;
render_mode unshaded, cull_disabled;

varying vec3 facet;
varying float height;
void vertex() {
	facet = COLOR.rgb;
	height = VERTEX.y;
	VERTEX.y += 0.12 * sin(TIME * 1.8);
	VERTEX.x += .055 * cos(TIME * 1.8);
}
void fragment() {
	float seam = abs(fract(height * .26 - floor(TIME * 14.0) / 44.0) - .50);
	float glow = 1.0 - smoothstep(.01, .10, seam);
	ALBEDO = mix(facet * facet, vec3(.8,1.,1.), glow * .67);
}
