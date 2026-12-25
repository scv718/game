shader_type spatial;
// 2026-12-25 회전 베기: 몸을 한 바퀴 감는 고리 띠(UV.x 둘레 0 → 1, UV.y 안쪽 0 → 칼끝 1). 가로 베기 칼빛과 같은 결 그림을 쓰되 끝이 없이 돈다.
// 앞머리(head)는 희게 달군 초승달, 뒤는 주황 결로 이어지고, 다 돈 뒤에는 고리째 결대로 찢어진다.
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, blend_premul_alpha;

uniform sampler2D streak : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 c_dark : source_color = vec4(0.2, 0.05, 0.015, 1.0);
uniform vec4 c_body : source_color = vec4(1.0, 0.43, 0.09, 1.0);
uniform vec4 c_hot : source_color = vec4(1.0, 0.96, 0.82, 1.0);
uniform float width = 0.8;            // 가장 굵은 곳의 두께(띠 폭 비율)
uniform float thin = 0.3;             // 꼬리 두께(앞머리에 대한 비율)
uniform float cover = 0.62;
uniform float energy = 1.0;
uniform float core = 1.0;
instance uniform float head = 0.0;    // 지금까지 돈 바퀴 수
instance uniform float trail = 0.8;   // 꼬리 길이(바퀴)
instance uniform float full = 0.0;    // 1 = 고리 전체가 달아오름(피해 순간)
instance uniform float erode = 0.0;
instance uniform float heat = 1.0;
instance uniform float seed = 0.0;

void fragment() {
	float s = fract(head - UV.x) / max(trail, 0.01);         // 앞머리 0 → 꼬리 1
	float begun = step(0.0, head - fract(head - UV.x));
	float tail = (1.0 - smoothstep(0.55, 1.0, s));
	tail = max(tail, full);
	float shape = mix(smoothstep(0.0, 0.05, s) * mix(thin, 1.0, pow(max(1.0 - s, 0.0), 1.6)), 1.0, full * 0.35);
	vec2 uv = vec2(UV.x * 2.0 + seed, UV.y * 0.9 + seed * 3.7);
	vec4 t = texture(streak, uv - vec2(head * 0.35, 0.0));
	vec4 fine = texture(streak, vec2(UV.x * 4.0 + 0.31, UV.y * 2.2 + 0.17));
	float d = (1.0 - UV.y) / max(width * shape, 0.001);      // 칼끝 0 → 안쪽 1
	float torn = t.b * 0.65 + fine.b * 0.35;
	float th = erode * 1.35 + (1.0 - tail) * 0.5 + d * 0.34 - 0.3;
	float keep = smoothstep(th, th + 0.16, torn) * (1.0 - smoothstep(0.8, 1.05, d + (0.5 - torn) * 0.5));
	float live = begun * step(0.01, tail) * smoothstep(1.0, 0.985, UV.y);
	float grain = t.r * 0.75 + fine.r * 0.4;
	float body = keep * tail * (1.0 - 0.5 * d);
	float front = pow(max(1.0 - s, 0.0), 3.0);                // 앞머리만 희다
	float glow = max(front, full * 0.75) * heat;
	float line = exp(-pow(d * 11.0, 2.0)) * tail * (0.35 + 0.65 * max(front, full)) * (1.0 - smoothstep(0.5, 1.0, erode + (0.5 - torn) * 0.5));
	float meat = smoothstep(0.6, 0.25, d + (0.55 - grain) * 0.95) * glow * core;
	vec3 col = c_dark.rgb * body * 0.6;
	col += c_body.rgb * body * (0.12 + grain * grain * 1.5) * (0.45 + 0.55 * heat);
	col = mix(col, c_hot.rgb * 1.15, clamp(meat, 0.0, 1.0) * keep);
	col += c_hot.rgb * line * (0.4 + 1.2 * heat) * vec3(1.0, 0.85, 0.6) + mix(c_body.rgb, c_hot.rgb, 0.4) * fine.g * keep * tail * (1.0 - smoothstep(0.2, 1.0, d)) * (0.3 + 0.5 * heat);
	ALBEDO = col * energy * live;
	ALPHA = clamp(max(body * cover * (0.45 + 0.55 * grain), line * 0.85 * heat) * live * (1.0 - erode * 0.5), 0.0, 1.0);
}
