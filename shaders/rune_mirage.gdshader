shader_type spatial;
render_mode unshaded, cull_back, depth_prepass_alpha;

// 신기루 룬: 뜨거운 공기에 비친 자기 모습. 옆으로 일렁이고 모래빛으로 바래 있다.
uniform sampler2D tex : source_color, filter_linear_mipmap;
uniform bool sprite = false;
uniform float age = 0.0;
uniform float strength = 1.0;
varying float altitude;

void vertex() {
	altitude = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
	mat4 look = sprite ? VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]) : MODELVIEW_MATRIX;
	look[3].x += 0.22 * sin(altitude * 2.6 - age * 9.0) + 0.1 * sin(altitude * 6.1 + age * 13.0);
	MODELVIEW_MATRIX = look;
}

void fragment() {
	vec4 source = texture(tex, UV);
	if (sprite && source.a < 0.45) {
		discard;
	}
	float value = dot(source.rgb, vec3(0.3, 0.59, 0.11));
	float band = 0.5 + 0.5 * sin(altitude * 5.0 - age * 7.0);
	ALBEDO = mix(source.rgb, mix(vec3(0.62, 0.36, 0.16), vec3(1.0, 0.92, 0.68), value * 1.5), 0.62) + band * vec3(0.12, 0.1, 0.05);
	ALPHA = mix(0.42, 0.82, band) * strength;
}
