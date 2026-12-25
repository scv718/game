shader_type spatial;
// 2026-12-25 둔기 충격 바닥(반지름 1 = 사거리, +Z 앞): 부채꼴 예고선 → 바깥으로 밀려 나가는 충격 테 두 줄과 쓸린 결 → 달아올랐다 식는 금과 파인 흙.
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, blend_premul_alpha;

uniform sampler2D marks : filter_linear_mipmap_anisotropic, repeat_disable;   // R 금 · G 쓸린 결 · B 사라지는 순서
uniform vec4 c_line : source_color = vec4(1.0, 0.68, 0.4, 1.0);
uniform vec4 c_glow : source_color = vec4(1.0, 0.42, 0.1, 1.0);
uniform float half_angle = 0.96;
instance uniform float reach = 5.0;
instance uniform float tele = 0.0;
instance uniform float wave = 0.0;    // 충격 테의 반지름
instance uniform float push = 0.0;    // 밀려 나가는 결의 밝기
instance uniform float age = 0.0;
varying vec2 p;

void vertex() { p = VERTEX.xz; }

void fragment() {
	float r = length(p);
	float a = atan(p.x, p.y);
	float fan = smoothstep(half_angle + 0.02, half_angle - 0.02, abs(a)) * smoothstep(1.0, 0.985, r);
	float px = 1.0 / max(reach, 0.1);
	vec3 m = texture(marks, vec2(p.x / 2.1 + 0.5, max(p.y, 0.0) / 1.1)).rgb;
	m *= step(0.0, p.y);
	float ray = exp(-pow(r * sin(clamp(half_angle - abs(a), 0.0, 1.57)) / (0.06 * px), 2.0)) * smoothstep(0.25, 0.8, r);
	float tel = fan * (exp(-pow((1.0 - r) / (0.08 * px), 2.0)) + ray * 0.7 + pow(r, 6.0) * 0.2) * tele;
	float seen = fan * smoothstep(wave, wave - 0.1, r);
	// 충격 테: 앞은 날카롭고 안쪽으로 길게 풀린다
	float ragged = wave - (m.b - 0.5) * 0.07;
	float rim = (exp(-pow((r - ragged) / 0.028, 2.0)) + 0.55 * exp(-pow((r - ragged * 0.72) / 0.02, 2.0))) * fan * push;
	float wake = m.g * smoothstep(ragged - 0.62, ragged, r) * step(r, ragged) * fan * push;
	float keep = smoothstep(age * 1.25 - 0.2, age * 1.25 + 0.08, m.b);
	float crack = m.r * seen * smoothstep(1.0, 0.75, age);
	float groove = m.g * seen * keep * smoothstep(0.15, 0.4, r);
	float soot = seen * keep * smoothstep(0.1, 0.35, r) * smoothstep(1.0, 0.7, r) * 0.34 * (1.0 - age);
	float hot = 1.0 - smoothstep(0.02, 0.3, age);
	ALBEDO = c_line.rgb * (tel * 0.85 + rim * 1.5 + wake * 0.8) + c_glow.rgb * crack * hot * 1.6 + vec3(0.40, 0.31, 0.2) * groove * 0.3;
	ALPHA = clamp(crack * 0.9 * (1.0 - hot * 0.7) + groove * 0.5 + soot + tel * 0.25 + rim * 0.5 + wake * 0.2, 0.0, 1.0);
}
