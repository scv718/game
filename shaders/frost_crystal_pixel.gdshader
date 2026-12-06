// 2026-12-07 서리 분출 픽셀풍 3D 결정: 면 방향 밝기를 3단 팔레트로 끊고, 단계 사이는 픽셀 격자 디더링(도트 느낌).
// 끝부분은 흰 하이라이트. PixelView3D 저해상도 화면에서 그려지므로 FRAGCOORD가 곧 도트 한 칸이다.
shader_type spatial;
render_mode unshaded, cull_back;

uniform vec3 dark : source_color = vec3(0.13, 0.32, 0.62);
uniform vec3 mid : source_color = vec3(0.36, 0.68, 0.98);
uniform vec3 light : source_color = vec3(0.78, 0.94, 1.0);
uniform vec3 tip : source_color = vec3(0.97, 1.0, 1.0);
uniform vec3 light_dir = vec3(-0.55, 0.75, 0.35);

varying float h;

void vertex() {
	h = VERTEX.y;  // 메시 밑면 0, 끝 1
}

float bayer4(vec2 p) {
	int x = int(mod(p.x, 4.0));
	int y = int(mod(p.y, 4.0));
	int m[16] = int[](0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5);
	return (float(m[y * 4 + x]) + 0.5) / 16.0 - 0.5;
}

void fragment() {
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float l = clamp(dot(n, normalize(light_dir)) * 0.5 + 0.5, 0.0, 1.0);
	l += bayer4(FRAGCOORD.xy) * 0.12;
	vec3 c = l < 0.42 ? dark : (l < 0.68 ? mid : light);
	if (h + bayer4(FRAGCOORD.xy + 2.0) * 0.08 > 0.82) {
		c = tip;
	}
	ALBEDO = c;
}
