shader_type spatial;
render_mode diffuse_toon, specular_disabled;
uniform vec4 dyed : source_color = vec4(0.48,0.20,0.14,1.);
varying vec3 cloth;
void vertex() {
	cloth = VERTEX;
	float loose = smoothstep(0.8,1.33,cloth.z);
	VERTEX.y += loose*0.065*sin(TIME*2.1+cloth.x*2.5+MODEL_MATRIX[3].x);
	VERTEX.z += loose*0.035*sin(TIME*1.7+cloth.x*3.);
}
void fragment() {
	float panel = fract((cloth.x+1.7)/0.84);
	vec3 linen = vec3(0.52,0.42,0.26);
	ALBEDO = mix(dyed.rgb,linen,step(0.53,panel)*0.87);
	ALBEDO *= mix(0.83,1.0,smoothstep(0.0,0.10,panel));
	ROUGHNESS = 1.;
}
