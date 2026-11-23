shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
uniform sampler2D foliage : source_color, filter_nearest, repeat_disable;
uniform vec4 tint : source_color = vec4(1.0);

void vertex() {
	vec3 extent = vec3(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz),length(MODEL_MATRIX[2].xyz));
	vec3 origin = MODEL_MATRIX[3].xyz;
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
	ALBEDO = leaf.rgb * tint.rgb;
	ALPHA = leaf.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ROUGHNESS = 1.0;
}
