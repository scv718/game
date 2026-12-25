shader_type spatial;
render_mode unshaded, blend_premul_alpha, cull_disabled, depth_draw_never, depth_test_disabled, fog_disabled, shadows_disabled;
// 2026-12-25 메테오 7차: 불덩이 위에 얹는 가는 불줄기·어두운 결·위로 솟는 바늘 불티. 한 번에 그리는 판 묶음(MultiMesh)이고 모두 지난 시간 age만의 함수다.
// 그림(assets/vfx/meteor/rays.png, 직접 계산): R = 가는 불길 올, G = 넓은 불빛, B = 길이 방향 결. 왼쪽 = 뿌리, 오른쪽 = 바늘 끝.
// COLOR = 시작(초), 사는 시간(초), 밖으로 밀려 가는 거리(판 길이의 배), 뜨거움 / INSTANCE_CUSTOM = 칸(0~15), 씨앗, 종류(0 불줄기, 1 어두운 결, 2 바늘 불티), 세기

uniform sampler2D atlas : filter_linear_mipmap_anisotropic, repeat_disable;
instance uniform float age = 0.0;
varying flat vec4 k;
varying flat float t;
varying flat float hot;

void vertex() {
	k = INSTANCE_CUSTOM;
	hot = COLOR.a;
	t = (age - COLOR.r) / COLOR.g;
	float out_t = 1.0 - pow(1.0 - clamp(t, 0.0, 1.0), k.z > 1.5 ? 2.2 : 3.0);
	float grow = k.z > 1.5 ? smoothstep(0.0, 0.12, t) * mix(1.0, 0.35, t) : mix(0.3, 1.0, 1.0 - pow(1.0 - clamp(t / 0.55, 0.0, 1.0), 3.0));
	VERTEX.x = VERTEX.x * grow + COLOR.b * out_t;
	VERTEX.y *= k.z > 1.5 ? 1.0 : mix(1.0, 0.6, clamp(t, 0.0, 1.0));   // 늙을수록 가늘게
	if (t < 0.0 || t >= 1.0) {
		VERTEX = vec3(0.0);
	}
}

void fragment() {
	vec2 uv = UV;
	vec3 col;
	float a;
	float cover;
	if (k.z > 1.5) {   // 바늘 불티: 양 끝이 뾰족한 가는 선, 앞머리가 가장 밝다
		float w = pow(uv.x, 1.6) * smoothstep(0.0, 0.1, 1.0 - uv.x);
		float line = clamp(1.0 - abs(uv.y - 0.5) * 2.0 / max(w, 0.02), 0.0, 1.0);
		a = line * smoothstep(0.0, 0.5, uv.x) * (1.0 - smoothstep(0.55, 1.0, t));
		col = mix(vec3(1.0, 0.30, 0.04), vec3(1.0, 0.86, 0.50), clamp(line * uv.x * 1.5 - 0.7 * t, 0.0, 1.0)) * 1.25;
		cover = 0.6;
	} else {
		vec2 c = vec2(mod(k.x, 2.0), floor(k.x / 2.0));
		vec3 s = texture(atlas, (c + clamp(uv, vec2(0.004, 0.02), vec2(0.996, 0.98))) / vec2(2.0, 8.0)).rgb;
		// 결은 바깥으로 흐른다. 시간이 갈수록 문턱이 올라 뿌리와 결의 약한 곳부터 끊어진다 → 뭉툭하게 흐려지지 않고 가늘어지며 사라진다.
		float grain = textureLod(atlas, (c + vec2(fract(uv.x * 0.7 + k.y - t * 0.35), clamp(uv.y, 0.02, 0.98))) / vec2(2.0, 8.0), 1.0).b;
		float root = smoothstep(0.0, 0.25, uv.x - 0.45 * t * t);
		float body = s.r * (0.45 + 0.75 * grain);
		float cut = mix(0.05, 0.75, t * t);
		a = smoothstep(cut, cut + 0.22, body) * root;
		if (k.z > 0.5) {   // 어두운 결: 불덩이를 바깥으로 갈라 보이게 하는 검붉은 틈
			col = mix(vec3(0.60, 0.15, 0.02), vec3(0.16, 0.03, 0.012), smoothstep(0.18, 0.28, age));   // 흰 섬광 위에서는 주홍(검으면 잿빛 얼룩), 가라앉은 뒤에는 깊은 틈
			a = max(a, s.g * 0.55 * root) * smoothstep(0.0, 0.3, t) * (1.0 - smoothstep(0.55, 1.0, t)) * k.w;
			cover = 1.0;
		} else {
			float heat = clamp(hot * (0.45 + 0.75 * body) * (1.0 - 0.55 * uv.x) * (1.15 - 0.85 * t), 0.0, 1.2);
			col = mix(vec3(0.62, 0.07, 0.015), vec3(1.0, 0.34, 0.04), smoothstep(0.05, 0.28, heat));
			col = mix(col, vec3(1.0, 0.70, 0.17), smoothstep(0.30, 0.55, heat));
			col = mix(col, vec3(1.0, 0.95, 0.78), smoothstep(0.62, 0.95, heat)) * 1.1;
			float glow = s.g * root * (1.0 - t) * (1.0 - t) * 0.30;
			col = col * a + vec3(1.0, 0.33, 0.05) * glow;
			a = max(a, 0.02);
			col /= a;
			cover = 0.85;
		}
		a *= k.z > 0.5 ? 1.0 : k.w;
	}
	ALBEDO = col * a;
	ALPHA = clamp(a * cover, 0.0, 1.0);
}
