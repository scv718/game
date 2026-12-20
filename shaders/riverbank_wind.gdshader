shader_type spatial;
render_mode diffuse_toon, specular_disabled;

uniform bool floating = false;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	float phase = dot(root.xz,vec2(.07,.04));
	float gust = sin(phase+TIME*1.23) + .29*sin(TIME*2.17+root.z*.19);
	vec3 shift = vec3(0.);
	if (floating) {
		// The leaves stay on the waterline and drift by a few centimetres.
		shift = vec3(.063*gust, .016*sin(phase+TIME*2.11), .086*sin(TIME*.85+phase));
	} else {
		float bend = gust*max(0.,VERTEX.y-.16)*.112;
		shift = vec3(.32*bend,0.,-bend);
	}
	// Each cluster has its own yaw. Apply the wind in world coordinates.
	VERTEX += transpose(MODEL_NORMAL_MATRIX) * shift;
	// The shared library stores the same sRGB vertex swatches as the bank stones.
	COLOR.rgb = mix(COLOR.rgb/12.92, pow((COLOR.rgb+.055)/1.055,vec3(2.4)), step(vec3(.04045),COLOR.rgb));
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.0;
}
