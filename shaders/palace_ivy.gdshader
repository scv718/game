shader_type spatial;
render_mode diffuse_toon, specular_disabled;

varying vec3 foliage_color;
varying vec3 branch;
void vertex() {
	branch = VERTEX;
	foliage_color = COLOR.rgb;
	float phase = dot(MODEL_MATRIX[3].xz, vec2(.172,.237));
	float wind = sin(TIME*1.36 + phase + VERTEX.z*.33) + .49*sin(TIME*2.21+phase);
	VERTEX.z += wind * smoothstep(1.43,7.31,VERTEX.y) * .091;
}
float sprig(vec3 p) {
	p = fract(floor(p) * vec3(.141,.144,.175));
	p += dot(p, p.yzx+17.18);
	return fract((p.x+p.z)*p.y);
}
void fragment() {
	float leaf = sprig(branch*4.31);
	float light = mix(.83,1.12,step(.55,leaf));
	light *= mix(.84,1.21,smoothstep(1.7,7.25,branch.y));
	if (sprig(branch*1.83) > .87) light += .17;
	ALBEDO = pow(foliage_color,vec3(2.2))*light;
	ROUGHNESS = 1.;
}