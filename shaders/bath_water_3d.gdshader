shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// 얕은 나무탕 가장자리와 낙수점에서 번지는 물결
varying vec2 pool;

void vertex() {
	pool = VERTEX.xz;
}

void fragment() {
	float t = TIME;
	vec2 p = pool;
	float d = length(p - vec2(0.0, -0.68));
	float r = length(p) / 1.244;
	float ripple = sin(40.0 * d - 5.4 * t) * exp(-2.3 * d);
	float wave = sin(13.0 * p.y + sin(5.0 * p.x + t)) + sin(8.0 * p.x - 1.3 * t + 7.0 * p.y);
	float edge = smoothstep(0.61, 1.0, r);
	float l = 0.5 + 0.2 * wave + 0.24 * ripple;
	ALBEDO = mix(vec3(0.028, 0.24, 0.27), vec3(0.14, 0.49, 0.47), l) * (1.0 - 0.48 * edge);
	ALBEDO += vec3(0.27, 0.42, 0.38) * (smoothstep(0.86, 0.92, l) + smoothstep(0.61, 0.78, ripple));
	NORMAL_MAP = normalize(vec3(0.036 * sin(p.x * 10.0 + t), 0.04 * wave + 0.086 * ripple, 1.0)) * 0.5 + 0.5;
	ROUGHNESS = 0.29;
	SPECULAR = 0.44;
}
