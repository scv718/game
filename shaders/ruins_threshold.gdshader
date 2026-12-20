shader_type spatial;
render_mode unshaded;

varying vec2 local_point;
void vertex() {
	local_point = VERTEX.xy;
}
void fragment() {
	vec2 p = floor(local_point * 14.) / 14.;
	float t = floor(TIME * 12.) / 12.;
	float haze = .38 + .31 * sin(p.x * 1.33 + t) + .19 * cos(p.x * 2.57 - t * .74);
	float mist = max(0., 1. - smoothstep(2.62, 4.48 + haze, p.y));
	float rim = smoothstep(3.6,5.1,length(vec2(p.x,max(p.y - 7.1,0.))));
	vec3 base = mix(vec3(.002,.004,.012), vec3(.022,.046,.056), rim);
	ALBEDO = mix(base, vec3(.027,.215,.217), .64 * mist * (.71 + .41 * haze));
}
