shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled;
// 2026-12-24 메테오 4차(검토: "불덩어리가 주인공이어야"): 바위를 통째로 감싸 소용돌이치는 두꺼운 불 + 2배 넘게 긴 불꼬리.
// 카메라 향 판 두 장이 같은 재질을 쓴다. front = 0: 바위 뒤(꼬리·후광), front = 1: 바위 앞(불 혀가 몸을 덮고 틈으로 바위가 보임).
// 로컬 +X = 날아가는 방향, 바위 반지름 ≈ 1.

instance uniform float phase = 0.0;
instance uniform float opacity = 1.0;
instance uniform float front = 0.0;
varying vec2 p;

float h(vec2 q) { return fract(sin(dot(q, vec2(127.1, 311.7))) * 43758.5453); }
float n2(vec2 q) {
	vec2 i = floor(q), f = fract(q);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 q) { return n2(q) * 0.5 + n2(q * 2.03 + 3.7) * 0.28 + n2(q * 4.1 + 1.3) * 0.14 + n2(q * 8.3 + 7.1) * 0.08; }

void vertex() {
	p = VERTEX.xy;
}

void fragment() {
	float t = TIME + phase * 2.0;
	float back = max(0.0, -p.x);
	vec2 q = vec2(p.x < 0.0 ? p.x * 0.17 : p.x * 1.05, p.y * (1.0 + back * 0.04));
	float d = length(q);
	float ang = atan(p.y, p.x);
	// 소용돌이: 각도를 따라 돌고 꼬리 쪽으로 흘러가는 잡음
	float swirl = fbm(vec2(ang * 1.6 + t * 3.0 + d * 1.2, d * 2.2 - t * 7.0));
	float lick = fbm(vec2(p.x * 1.3 + t * 16.0, p.y * 3.2 + swirl * 2.0));
	float a;
	vec3 col;
	if (front < 0.5) {
		float edge = 1.55 + 0.75 * swirl + 0.35 * lick;
		float body = 1.0 - smoothstep(edge - 0.75, edge, d);
		float tail = 1.0 - smoothstep(5.5, 11.0, back);
		// 꼬리는 가운데가 뜨겁고 끝으로 갈수록 붉게 찢어진다
		float shred = smoothstep(0.25, 0.6, lick + 0.35 - back * 0.035);
		a = body * tail * mix(1.0, shred, smoothstep(1.0, 4.0, back));
		float core = 1.0 - smoothstep(0.5, 1.6, d + lick * 0.5);
		col = mix(vec3(0.85, 0.1, 0.02), vec3(1.0, 0.45, 0.06), smoothstep(0.1, 0.7, a));
		col = mix(col, vec3(1.0, 0.9, 0.55), core);
		col *= 1.0 + 0.8 * core;
	} else {
		// 앞 불: 바위 윤곽 둘레는 두껍게, 몸 위로는 갈라진 불 혀만(틈으로 바위·균열이 보인다)
		float ring = smoothstep(0.38, 0.85, d + 0.25 * (lick - 0.5)) *   // 5차: 바위와 불 사이가 빈 원처럼 보였다 → 안쪽부터 불로 덮는다
			(1.0 - smoothstep(1.1 + 0.5 * swirl, 1.55 + 0.6 * swirl, d));
		// 4차-3: 극좌표 잡음이 별 모양 줄무늬를 만들어, 꼬리 쪽으로 흘러가는 불 혀로 바꿨다
		float tongues = smoothstep(0.45, 0.7, fbm(vec2(p.x * 1.7 + t * 13.0, p.y * 2.6 + swirl))) * (1.0 - smoothstep(0.75, 1.15, d));
		float lead = smoothstep(-0.2, 0.9, p.x);   // 앞쪽(날아가는 쪽)이 가장 밝게 달궈진다
		a = max(ring, tongues * (0.45 + 0.4 * lead)) * (1.0 - smoothstep(2.5, 4.5, back));
		col = mix(vec3(1.0, 0.3, 0.04), vec3(1.0, 0.75, 0.3), lead);
		col = mix(col, vec3(1.0, 0.95, 0.8), lead * ring * 0.6);
	}
	ALBEDO = col * a * opacity;
}
