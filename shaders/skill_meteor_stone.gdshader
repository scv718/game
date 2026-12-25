shader_type spatial;
render_mode unshaded, cull_back, fog_disabled;
// 2026-12-24 메테오 3차(검토: "검은 폴리곤 덩어리 같음"): 울퉁불퉁한 메시 위에 손으로 그린 듯한 빛을 직접 계산한다.
// 현무암 표면 요철(잡음 법선) + 달아오른 용암 균열(보로노이 경계 두 겹) + 떨어지는 쪽 앞면이 하얗게 달궈짐 + 불빛 받은 테두리.
// heat: 1 = 막 떨어지는 바위, 낮을수록 식은 돌(바닥에 남은 잔해가 식어 갈 때).

instance uniform float heat = 1.0;
instance uniform float lead = 1.0;   // 0이면 앞면 달굼 없음(튀는 파편·잔해)

varying vec3 local;

vec3 hash3(vec3 p) {
	p = vec3(dot(p, vec3(127.1, 311.7, 74.7)), dot(p, vec3(269.5, 183.3, 246.1)), dot(p, vec3(113.5, 271.9, 124.6)));
	return fract(sin(p) * 43758.5453);
}

float vnoise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float n000 = hash3(i).x, n100 = hash3(i + vec3(1, 0, 0)).x, n010 = hash3(i + vec3(0, 1, 0)).x, n110 = hash3(i + vec3(1, 1, 0)).x;
	float n001 = hash3(i + vec3(0, 0, 1)).x, n101 = hash3(i + vec3(1, 0, 1)).x, n011 = hash3(i + vec3(0, 1, 1)).x, n111 = hash3(i + vec3(1, 1, 1)).x;
	return mix(mix(mix(n000, n100, f.x), mix(n010, n110, f.x), f.y), mix(mix(n001, n101, f.x), mix(n011, n111, f.x), f.y), f.z);
}

// 보로노이 F2-F1: 칸 경계에서 0 → 갈라진 금
float cells(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	float d1 = 8.0, d2 = 8.0;
	for (int z = -1; z <= 1; z++) for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
		vec3 g = vec3(float(x), float(y), float(z));
		vec3 o = hash3(i + g);
		float d = length(g + o - f);
		if (d < d1) { d2 = d1; d1 = d; } else if (d < d2) { d2 = d; }
	}
	return d2 - d1;
}

void vertex() {
	local = VERTEX;
}

void fragment() {
	vec3 n = normalize(NORMAL);
	// 잔 요철: 잡음 기울기로 법선을 흔든다
	vec3 q = local * 6.0;
	float e = 0.08;
	float b0 = vnoise(q);
	vec3 grad = vec3(vnoise(q + vec3(e, 0, 0)) - b0, vnoise(q + vec3(0, e, 0)) - b0, vnoise(q + vec3(0, 0, e)) - b0) / e;
	vec3 gv = (VIEW_MATRIX * MODEL_MATRIX * vec4(grad, 0.0)).xyz;
	n = normalize(n - gv * 0.09);
	vec3 v = normalize(VIEW);
	float key = clamp(dot(n, normalize(vec3(-0.45, 0.65, 0.6))), 0.0, 1.0);
	float fres = pow(1.0 - clamp(dot(n, v), 0.0, 1.0), 2.2);
	float grain = vnoise(local * 14.0) * 0.6 + vnoise(local * 31.0) * 0.4;

	// 떨어지는 방향(화면 왼쪽 아래)으로 향한 면
	float head = dot(n.xy, normalize(vec2(-0.42, -0.9))) * lead;
	float front = smoothstep(0.15, 0.95, head);

	// 용암 균열: 잡음으로 비튼 칸 경계 중 일부만(덩어리마다 다르게) 갈라진다. 앞면일수록 넓고 밝다
	vec3 warp = local + 0.35 * vec3(vnoise(local * 3.1), vnoise(local * 3.1 + 5.2), vnoise(local * 3.1 + 9.7));
	float big = cells(warp * 1.9 + vec3(0.0, 0.0, 3.1));
	float fine = cells(warp * 4.6 + vec3(7.3, 1.0, 0.0));
	float patchy = smoothstep(0.35, 0.65, vnoise(local * 2.2 + 4.0));
	float w = 0.05 + 0.08 * front + 0.03 * heat;
	float crack = (1.0 - smoothstep(0.0, w, big)) * (0.35 + 0.65 * patchy) + (1.0 - smoothstep(0.0, w * 0.4, fine)) * 0.45 * patchy * front;
	float halo = (1.0 - smoothstep(0.0, w * 3.5, big)) * (0.35 + 0.65 * patchy);   // 금 둘레가 붉게 달아오름
	crack *= heat;
	halo *= heat;
	float pulse = 0.85 + 0.15 * sin(TIME * 9.0 + local.x * 5.0 + local.y * 3.0);

	// 4차(검토: 회색 돌빛 없애기): 검붉게 달아오른 돌. 밝은 면도 회갈색이 아닌 어두운 적갈색, 식을수록(heat↓) 검게.
	vec3 basalt = mix(vec3(0.035, 0.008, 0.006), mix(vec3(0.14, 0.07, 0.05), vec3(0.32, 0.07, 0.025), heat), key * (0.45 + 0.55 * grain));
	basalt *= 0.6 + 0.7 * grain;
	basalt *= mix(0.45, 1.0, smoothstep(0.3, 0.62, vnoise(local * 4.2 + 2.0)));   // 움푹한 곳·그을린 얼룩
	basalt = mix(basalt, vec3(0.6, 0.1, 0.02), halo * 0.75);
	// 불빛을 받은 테두리(뒤쪽 불꽃이 비춤)
	vec3 rim = vec3(1.0, 0.36, 0.08) * fres * (0.55 + 0.45 * heat);
	vec3 col = basalt + rim * 0.9;
	vec3 lava = mix(vec3(0.95, 0.18, 0.02), vec3(1.0, 0.62, 0.12), smoothstep(0.3, 0.9, crack));
	lava = mix(lava, vec3(1.0, 0.95, 0.72), smoothstep(0.85, 1.3, crack + front * 0.4));
	col = mix(col, lava * pulse, clamp(crack, 0.0, 1.0));
	// 앞면: 공기와 부딪혀 하얗게 달궈진 껍질(잡음으로 얼룩지게)
	float glaze = front * heat * smoothstep(0.3, 0.8, grain + front * 0.45);
	col = mix(col, vec3(1.0, 0.45, 0.08), glaze * 0.7);
	col = mix(col, vec3(1.0, 0.8, 0.45), smoothstep(0.5, 0.9, front) * heat * 0.75);
	col = mix(col, vec3(1.0, 0.97, 0.88), smoothstep(0.8, 1.0, front) * heat * 0.85);
	ALBEDO = col;
}
