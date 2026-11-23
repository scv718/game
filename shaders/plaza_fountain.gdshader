shader_type spatial;
render_mode diffuse_toon, specular_disabled;
varying vec3 basin;
varying float upward;
void vertex() {
	basin = VERTEX;
	upward = abs(NORMAL.y);
	// The stone base is capped at 0.85, the lip at 0.93.
	if (VERTEX.y < 0.80) { VERTEX.y += 0.125; }
}
void fragment() {
	vec3 p = floor(basin*18.0)/18.0;
	float t = floor(TIME*9.0)/9.0;
	float radius = length(p.xz);
	float ring = fract(radius*1.75 - t*0.78 + 0.06*sin(p.z*4.0+t));
	float ripple = smoothstep(0.78,0.93,ring)*smoothstep(0.18,0.7,radius);
	float streak = smoothstep(0.68,0.96,fract(p.y*2.5+t*1.3+p.x*2.1));
	float shine = mix(streak,ripple,step(0.55,upward));
	ALBEDO = mix(vec3(0.055,0.20,0.19),vec3(0.30,0.52,0.46),shine);
	ROUGHNESS = 0.82;
}
