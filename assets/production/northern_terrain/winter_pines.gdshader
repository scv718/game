shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
uniform sampler2D foliage : source_color, filter_nearest, repeat_disable;
uniform vec4 tint : source_color = vec4(1.0);

varying float canopy_snow;

void vertex() {
	vec3 extent = vec3(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz),length(MODEL_MATRIX[2].xyz));
	vec3 origin = MODEL_MATRIX[3].xyz;
	float north = -origin.z;
	float edge = smoothstep(1104.0,1184.0,north)*(1.0-smoothstep(1265.0,1378.0,north));
	float grove = fract(sin(dot(floor(origin.xz*.056),vec2(73.4,149.51)))*28471.7);
	canopy_snow = edge*smoothstep(77.0,120.0,origin.y)*smoothstep(.36,.76,grove)*.46;
	// Match the original camera-facing card and retain per-instance scale.
	mat4 billboard = mat4(INV_VIEW_MATRIX[0],INV_VIEW_MATRIX[1],INV_VIEW_MATRIX[2],vec4(origin,1.0));
	MODELVIEW_MATRIX = VIEW_MATRIX * billboard;
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	float wind = sin(TIME*1.23 + dot(origin.xz,vec2(0.07,0.04))) +
		0.35*sin(TIME*2.17 + origin.z*0.19);
	VERTEX.x += 0.022*wind*pow(1.0-UV.y,2.0);
	VERTEX *= extent;
}
void fragment() {
	vec4 leaf = texture(foliage,UV);
	float px = 1.0/float(textureSize(foliage,0).y);
	float edge = 1.0-texture(foliage,UV-vec2(0.0,px*2.4)).a;
	float green = smoothstep(-.005,.020,leaf.g-leaf.r*.93);
	float ledge = smoothstep(.36,.82,edge)*(1.0-smoothstep(.47,.81,UV.y));
	ALBEDO = mix(leaf.rgb*tint.rgb,vec3(.48,.52,.51),canopy_snow*green*ledge);
	ALPHA = leaf.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ROUGHNESS = 1.0;
}
