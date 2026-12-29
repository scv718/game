shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
varying vec3 dye;
void vertex() {
	dye = mix(COLOR.rgb/12.92,pow((COLOR.rgb+vec3(.055))/1.055,vec3(2.4)),step(vec3(.04045),COLOR.rgb));
	dye *= .67+.33*smoothstep(.0,.92,VERTEX.y);
}
void fragment() {
	ALBEDO=dye;
	EMISSION=dye*.115;
	METALLIC=UV.x;
	ROUGHNESS=UV.y;
	SPECULAR=.445;
}
