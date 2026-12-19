shader_type spatial;
render_mode unshaded, cull_back;

// 돌과 얼음은 같은 평면 법선을 쓴다. 얼음에만 빛을 받는 면과 서리 낀 모서리를 추가한다.
uniform vec3 dark : source_color = vec3(0.09, 0.27, 0.6);
uniform vec3 mid : source_color = vec3(0.18, 0.64, 0.99);
uniform vec3 light : source_color = vec3(0.67, 0.92, 1.0);
uniform vec3 tip : source_color = vec3(0.96, 1.0, 1.0);
uniform float frost : hint_range(0.0, 1.0) = 1.0;
varying float height;

void vertex() {
	height = VERTEX.y;
}

void fragment() {
	vec3 normal = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float lightness = dot(normal, normalize(vec3(-0.55, 0.75, 0.35))) * 0.5 + 0.5;
	float rim = pow(1.0 - max(dot(NORMAL, VIEW), 0.0), 2.0);
	vec3 color = mix(dark, mid, smoothstep(0.14, 0.64, lightness));
	color = mix(color, light, smoothstep(0.6, 0.98, lightness));
	color *= mix(0.58, 1.0, smoothstep(0.0, 0.52, height));
	color = mix(color, tip, 0.85 * smoothstep(0.63, 0.96, height));
	color = mix(color, light, frost * rim * 0.69);
	float reflection = 1.0 - smoothstep(0.01, 0.06, abs(height + 0.12 * normal.x - 0.54));
	ALBEDO = color + frost * reflection * light * 0.19;
}
