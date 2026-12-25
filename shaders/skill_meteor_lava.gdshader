shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, fog_disabled;
// 2026-12-24 메테오 4차: 떨어진 자리 바닥. 판정 원(반지름 1)을 검게 태우고, 그 위 용암빛 균열이 3초 동안 식어 간다.
// 깊이 시험을 켜 적 발밑에 깔린다. age 0→1.

instance uniform float age = 0.0;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
varying vec2 p;

vec2 hash2(vec2 q) { return fract(sin(vec2(dot(q, vec2(127.1, 311.7)), dot(q, vec2(269.5, 183.3)))) * 43758.5453); }
float cells(vec2 q) {
	vec2 i = floor(q), f = fract(q);
	float d1 = 8.0, d2 = 8.0;
	for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
		vec2 g = vec2(float(x), float(y));
		float d = length(g + hash2(i + g) - f);
		if (d < d1) { d2 = d1; d1 = d; } else if (d < d2) { d2 = d; }
	}
	return d2 - d1;
}

void vertex() {
	p = VERTEX.xy;
}

void fragment() {
	float d = length(p);
	float n = texture(noise, p * 0.35 + vec2(0.31, 0.62)).r;
	float edge = 0.92 + 0.22 * (n - 0.5) * 2.0;
	float burn = 1.0 - smoothstep(edge - 0.25, edge, d);
	// 가운데에서 바깥으로 갈라지는 금: 극좌표로 늘인 칸 경계 + 잔금
	vec2 w = p + 0.18 * vec2(texture(noise, p * 0.6).r, texture(noise, p * 0.6 + 0.5).r);
	float big = cells(vec2(atan(w.y, w.x) * 2.2, length(w) * 4.5));
	float fine = cells(w * 7.0);
	float crack = (1.0 - smoothstep(0.04, 0.22, big)) + (1.0 - smoothstep(0.0, 0.11, fine)) * 0.8;
	// 4차-3: 게임 거리에서는 가는 금만으로 안 보였다 → 달아오른 돌 부스러기 얼룩을 더한다
	crack += smoothstep(0.6, 0.78, texture(noise, p * 1.4 + vec2(0.2, 0.9)).r) * 0.7;
	crack *= burn * (1.0 - smoothstep(0.85, 1.05, d / edge)) * (0.6 + 0.4 * n);
	float cool = smoothstep(0.0, 1.0, age);
	float heat = crack * (1.0 - cool * 0.85) * (0.75 + 0.25 * sin(TIME * 7.0 + p.x * 9.0));
	vec3 soot = mix(vec3(0.012, 0.008, 0.008), vec3(0.06, 0.025, 0.018), n);
	vec3 lava = mix(vec3(0.5, 0.05, 0.01), vec3(1.0, 0.45, 0.05), smoothstep(0.2, 0.6, heat));
	lava = mix(lava, vec3(1.0, 0.88, 0.5), smoothstep(0.6, 0.95, heat) * (1.0 - cool));
	vec3 col = mix(soot, lava * 1.4, clamp(heat * 1.4, 0.0, 1.0));
	// 갓 떨어졌을 때 바닥 전체가 붉게 달아올랐다가 식는다
	col += vec3(0.5, 0.1, 0.02) * burn * (1.0 - smoothstep(0.0, 0.35, age)) * (1.0 - d);
	ALBEDO = col;
	ALPHA = clamp(burn * 0.95 * (1.0 - smoothstep(0.82, 1.0, age)) + heat * 0.5, 0.0, 1.0);
}
