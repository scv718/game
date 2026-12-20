shader_type spatial;
render_mode cull_disabled, diffuse_toon, specular_disabled;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	float height = VERTEX.y;
	float gust = sin(dot(root.xz,vec2(.07,.04)) + TIME*1.23);
	// Lean into the same breeze as the trees, keeping the lower stem fixed.
	float sway = (gust + .29*sin(TIME*2.17 + root.z*.19)) * height*height*.75;
	vec3 breeze = transpose(mat3(MODEL_MATRIX)) * vec3(.32,0.,-1.);
	VERTEX += normalize(breeze)*sway;
}
void fragment() {
	ALBEDO = COLOR.rgb;
	NORMAL = normalize((VIEW_MATRIX * vec4(0., 1., 0., 0.)).xyz);
	ROUGHNESS = 1.;
}
