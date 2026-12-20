shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// UV.x는 뿌리에서 끝까지의 높이 비율이다. UV2는 불꽃 높이와 각 불길의 시작 위상이다.
varying float t;
varying float shape;
void vertex() {
	float height = UV2.x;
	float phase = UV2.y;
	t = UV.x;
	float f = 0.046 * sin(7.8*TIME + phase) + 0.085 * sin(5.11*TIME + phase * 3.);
	float swing = sin(TIME*5.6+phase+3.2*t)*.123 + sin(TIME*7.1+phase*3.7-t)*.087;
	float reach = height*t;
	VERTEX.x += swing*reach*t;
	VERTEX.z += cos(TIME*3.7+phase+1.8*t)*reach*.084;
	VERTEX.y += reach*(f-.057);
	shape = COLOR.g;
}
void fragment() {
	float heat = 1.-t;
	float front = smoothstep(.73,.86,shape);
	float glow = smoothstep(.18, .82,heat+front*.18);
	vec3 rim = vec3(1.12,.054,.006);
	vec3 inside = vec3(2.26,.44,.02);
	vec3 core = vec3(3.04,1.82,.286);
	ALBEDO = mix(rim,inside,smoothstep(.11,.63,heat));
	ALBEDO = mix(ALBEDO,core,glow*front*.89);
}
