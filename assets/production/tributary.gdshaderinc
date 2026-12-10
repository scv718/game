float tributary_x(float z, vec3 tributary_shape) {
	float trunk = 336.0 + sin(z * (0.016 / 3.0)) * 81.0 + sin(z * (0.033 / 3.0) + 0.7) * 27.0;
	float local_x = tributary_shape.x + tributary_shape.y * sin(z * tributary_shape.z);
	return mix(local_x, trunk, smoothstep(290.0, 565.0, abs(z)));
}

float tributary_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = fract(sin(dot(i, vec2(127.1, 311.7))) * 43758.5453);
	float b = fract(sin(dot(i + vec2(1.0, 0.0), vec2(127.1, 311.7))) * 43758.5453);
	float c = fract(sin(dot(i + vec2(0.0, 1.0), vec2(127.1, 311.7))) * 43758.5453);
	float d = fract(sin(dot(i + vec2(1.0, 1.0), vec2(127.1, 311.7))) * 43758.5453);
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

// 개울 물빛(2026-12-11): 가운데 깊고 둑 쪽 얕게, 물길 방향으로 길게 늘어난 물살이 천천히 흘러내리고 둑 가에 거품 한 줄.
// across = 물길 가운데에서 잰 x 거리(부호 있음), half = 반폭, z = 물길 방향 좌표.
vec3 tributary_water(float across, float half, float z, vec3 water, vec3 light, float time) {
	float d = abs(across) / half;
	vec3 col = mix(water * 0.86, mix(water, light, 0.3), smoothstep(0.4, 1.0, d));
	float n = tributary_noise(vec2(across * 0.9, z * 0.11 - time * 0.3));
	col = mix(col, light, step(0.74, n) * (1.0 - smoothstep(0.5, 0.8, d)) * 0.75);
	return mix(col, light * 1.08, step(0.9, d) * 0.65);
}
