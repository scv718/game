shader_type spatial;
// 2026-12-25 가로 베기 바닥: 실제 판정 부채꼴(반지름 1 = 사거리)의 얇은 예고선, 칼바람이 긁고 간 자국.
// 정점 좌표가 곧 판정 좌표다(+Z 앞). 납작한 판 한 장에 둘 다 그린다.
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, blend_premul_alpha;

uniform sampler2D streak : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 c_line : source_color = vec4(0.75, 0.9, 1.0, 1.0);
uniform float half_angle = 0.96;
instance uniform float reach = 5.0;
instance uniform float tele = 0.0;    // 예고선 밝기
instance uniform float open = 0.0;    // 예고선이 가운데에서 양끝으로 펼쳐짐
instance uniform float front = 0.0;   // 긁힌 자국이 나타난 자리
instance uniform float age = 0.0;
instance uniform float seed = 0.0;
varying vec2 p;

void vertex() { p = VERTEX.xz; }

void fragment() {
	float r = length(p);
	float a = atan(p.x, p.y);
	float u = a / (2.0 * half_angle) + 0.5;
	float px = 1.0 / max(reach, 0.1);
	// 예고: 바깥 호 한 줄 + 양옆 선 + 안쪽으로 옅어지는 빛
	float inside = smoothstep(half_angle + 0.01, half_angle - 0.01, abs(a)) * smoothstep(1.0, 1.0 - 0.05 * px, r);
	float reveal = smoothstep(open, open - 0.12, abs(a) / half_angle);
	float arc = exp(-pow((1.0 - r) / (0.075 * px), 2.0));
	float ray = exp(-pow(r * sin(clamp(half_angle - abs(a), 0.0, 1.57)) / (0.06 * px), 2.0)) * smoothstep(0.25, 0.8, r);
	float glow = pow(r, 6.0) * 0.22;
	float tel = inside * reveal * (arc + ray * 0.7 + glow) * tele;
	// 긁힌 자국: 칼이 지나간 방향의 홈(어두움)과 밀려난 흙(밝음)
	float band = smoothstep(0.55, 0.8, r) * smoothstep(1.0, 0.97, r) * smoothstep(0.0, 0.1, u) * smoothstep(1.0, 0.9, u) * smoothstep(front, front - 0.12, u);
	vec2 uv = vec2(u * 0.6 + seed, r * 1.5 + seed * 2.3);
	vec4 t = texture(streak, uv);
	float lip = texture(streak, uv + vec2(0.0, 0.016)).g;
	float keep = smoothstep(age * 1.2 - 0.15, age * 1.2 + 0.1, t.b);
	float groove = smoothstep(0.12, 0.45, t.g + t.r * t.b * 0.35) * band * keep;
	float soil = smoothstep(0.2, 0.7, lip) * band * keep * (1.0 - groove);
	float hot = t.g * band * (1.0 - smoothstep(0.0, 0.22, age));
	ALBEDO = c_line.rgb * (tel * 0.9 + hot * 0.9) + vec3(0.42, 0.34, 0.22) * soil * 0.5;
	ALPHA = clamp(groove * 0.72 + soil * 0.5 + tel * 0.25, 0.0, 1.0);
}
