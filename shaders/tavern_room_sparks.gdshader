shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_disabled,shadows_disabled;
varying vec3 hue;
varying float strength;
float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(.1337,.1423,.1374));
	q += dot(q,q.zxy + 44.71);
	return fract((q.y + q.x)*q.z);
}
void vertex() {
	float r = UV2.x;
	float duration = UV2.y;
	float rand = hash(floor((VERTEX.xz-.005*vec2(UV.x,0.))*300.+.5));
	float t = fract(TIME*(.66+.54*rand) + 3.42*rand);
	hue = pow(COLOR.rgb,vec3(2.2));
	strength = (1.-smoothstep(.57,1.,t))*smoothstep(.0,.21,t);
	float wobble = sin(4.1*t+19.65*rand)*.106+cos(t*7.3-rand*36.)*.082;
	VERTEX.xy -= .005*UV;
	VERTEX.x += wobble;
	VERTEX.y += t*duration;
	VERTEX.z += t*.067;
	VERTEX += (INV_VIEW_MATRIX[0].xyz*UV.x*.74+INV_VIEW_MATRIX[1].xyz*UV.y*1.62)*r;
}
void fragment() {
	ALBEDO = hue*3.;
	ALPHA = (1.-smoothstep(.16,1.,dot(UV,UV)))*strength;
}
