shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, depth_test_disabled, fog_disabled;
// 2026-12-24 메테오 5차: 블렌더 Mantaflow로 구운 폭발 연속 그림(8x8, 게임 카메라 각도).
// 그림은 색이 아니라 자료: R = 불 밝기(회색 렌더), G = 불덩이 속 깊이(크게 흐린 밝기), B = 덩어리 결(0.5 = 평평), A = 연기 밀도. 카메라를 보는 판에 그린다(적 몸 위로 보이게 깊이 시험 없음).
// flash = 1: 섬광 색(가운데 흰색 → 진한 노랑 → 주황, 가장자리는 불길 모양 그대로).
// flash = 0: 불구름(밝은 심 + 어두운 그을음, 끝에 얇은 연기부터 구멍 나며 걷힘).
// 7차: 그림은 5차 것으로 되돌리고, 흰 섬광 뒤 가운데가 먼저 식으며, 여운은 붉은 결만 남긴다. 가는 불줄기는 skill_meteor_rays가 위에 얹는다.
// 6차: 가운데는 뜨겁고 바깥은 어둡게 큰 차이, 0.3초 뒤 그을음을 엷게(적이 비쳐 보이게), 불은 붉게 식으며 오래 산다.

uniform sampler2D atlas : filter_linear_mipmap, repeat_disable;
instance uniform float thin_at = 0.35; // 이 나이부터 그을음이 엷어져 적이 비쳐 보인다
instance uniform float age = 0.0;      // 0→1
instance uniform float f0 = 0.0;       // 보여 줄 첫 칸
instance uniform float f1 = 63.0;      // 마지막 칸
instance uniform float flash = 0.0;
instance uniform float spin = 0.0;
instance uniform float opacity = 1.0;
// 메테오만 사용한다. 좌표는 회전하는 연속 그림 대신 착탄점과 반경을 공유한다.
// XY는 각 판의 중심 차이, ZW는 폭과 높이. 공용 폭발의 기본 크기는 0이다.
instance uniform vec4 impact_space = vec4(0.0);
instance uniform vec2 impact_time = vec2(0.0);
uniform sampler2D flow_map : filter_linear_mipmap, repeat_enable;

vec4 cell(float f, vec2 uv, float lod) {
	vec2 c = vec2(mod(f, 8.0), floor(f / 8.0));
	return textureLod(atlas, (c + clamp(uv, vec2(0.004), vec2(0.996))) / 8.0, lod);
}

void fragment() {
	vec2 q = UV - 0.5;
	q = mat2(vec2(cos(spin), sin(spin)), vec2(-sin(spin), cos(spin))) * q;
	vec2 uv = q + 0.5;
	float inside = step(abs(q.x), 0.5) * step(abs(q.y), 0.5);
	float f = mix(f0, f1, age);
	float a0 = floor(f);
	float a1 = min(a0 + 1.0, 63.0);
	vec4 t = mix(cell(a0, uv, 0.0), cell(a1, uv, 0.0), fract(f));
	float lum = t.r;
	// 열 = 밝기 × 깊이: 가운데 흰색 → 노랑 → 가장자리 주황·검붉은 색(atlas.py가 깊이를 미리 흐려 둠).
	float deep = t.g;
	float soot = t.a * smoothstep(0.08, 0.3, age);   // 6차: 처음엔 그을음 없이 불만(초반 불줄기가 갈색 연기로 보였다)
	float bump = (t.b - 0.5) * 2.0;   // 덩어리의 밝은 쪽 / 그늘
	vec3 col;
	float a;
	float far = length(UV - 0.5) * 2.0;
	float core = mix(1.2, 0.55, smoothstep(0.05, 0.8, far));   // 6차: 가운데 뜨겁고 바깥은 어두운 큰 덩어리 차이
	float heat = lum * (0.55 + 0.6 * deep) * (flash > 0.5 ? 1.25 : core * (1.0 - 0.6 * smoothstep(0.15, 0.6, age)) * (1.0 + 0.7 * (1.0 - smoothstep(0.05, 0.3, age))));   // 불구름은 시간이 갈수록 붉게 식는다
	// 7차: 흰 섬광 뒤에는 가운데부터 식어 어두운 속과 밝은 둘레로 갈린다(참고 영상 +0.2초)
	heat *= flash > 0.5 ? 1.0 : 1.0 - 0.4 * smoothstep(0.16, 0.34, age) * (1.0 - smoothstep(0.36, 0.5, age)) * (1.0 - smoothstep(0.1, 0.55, far));
	// 덩어리 결은 조금만(6차: 0.45는 +0.12초에 고른 표범 무늬가 됐다)
	heat = clamp(heat + bump * (flash > 0.5 ? 0.12 : 0.2), 0.0, 1.2);
	vec3 ramp = mix(vec3(0.55, 0.08, 0.02), vec3(1.0, 0.36, 0.04), smoothstep(0.08, 0.3, heat));
	ramp = mix(ramp, vec3(1.0, 0.72, 0.16), smoothstep(0.32, 0.6, heat));
	ramp = mix(ramp, vec3(1.0, 0.96, 0.82), smoothstep(0.66, 0.95, heat));
	if (flash > 0.5) {
		col = ramp * (1.05 + 0.25 * bump);
		a = smoothstep(0.03, 0.2, lum) * (1.0 - smoothstep(0.6, 1.0, age));
	} else {
		vec3 fire = ramp * (1.0 + 0.35 * bump);
		float hot = max(smoothstep(0.12, 0.3, heat), 1.0 - smoothstep(0.14, 0.32, age));   // 식은 곳은 그을음 색으로(안쪽에 검은 얼룩). 7차: 처음엔 가장자리에 갈색 테가 생기지 않게 불색만
		vec3 sootc = mix(vec3(0.04, 0.025, 0.02), vec3(0.2, 0.07, 0.03), smoothstep(0.0, 0.12, lum));
		col = mix(sootc, fire, hot);
		float thin = smoothstep(thin_at - 0.1, thin_at + 0.05, age);
		// 0.3초 뒤: 그을음은 엷게, 불은 엷은 판 대신 밝은 곳만 또렷한 붉은 불줄기로 남긴다(엷은 주황 판은 흙탕물 색이 됐다)
		float base = smoothstep(0.03, 0.18, lum);
		float late = smoothstep(0.5, 0.85, age);   // 끝으로 갈수록 불이 약해져도 붉은 불씨 줄기는 남게 문턱을 낮춘다
		float vein = smoothstep(0.36, 0.6, lum * 0.75 + max(bump, 0.0) * 0.9 + 0.08 * deep) * 0.95;
		// 늦게는 둘레보다 밝은 곳(불씨 줄기)만: 엷은 주황 판은 풀밭 위에서 흙탕물 색이 됐다
		// 7차: 5차 그림은 늦은 불이 넓게 퍼져 흙빛 얼룩이 됐다 → 가운데 쪽의 또렷한 결만
		vein = max(vein * (1.0 - 0.6 * late), smoothstep(0.06, 0.2, lum - deep + 0.5 * bump) * late * 0.7) * mix(1.0, 0.8, smoothstep(0.3, 0.45, age)) * (1.0 - smoothstep(0.35, 0.8, far) * smoothstep(0.35, 0.6, age));
		a = clamp(max(soot * 0.8 * (1.0 - 0.8 * thin), mix(base, vein, thin)), 0.0, 1.0);
		col = mix(col, col * vec3(1.12, 0.52, 0.34), smoothstep(0.2, 0.55, age)) * (1.0 + 0.5 * thin * hot);
		// 7차: 0.15초부터 윤곽이 방향마다 다르게 패여 둥근 공으로 남지 않는다(판마다 spin이 달라 패인 곳이 다르다)
		float w = atan(q.y, q.x);
		float notch = 0.5 + 0.27 * sin(w * 3.0 + spin * 5.0) + 0.16 * sin(w * 7.0 - spin * 3.0) + 0.07 * sin(w * 13.0 + spin);
		float rim = mix(1.1, mix(0.42, 0.95, notch), smoothstep(0.12, 0.34, age));
		a *= 1.0 - smoothstep(rim - 0.16, rim + 0.06, far + 0.12 * bump);
		// 걷힘: 얇은 연기부터 구멍이 나며 사라진다
		float clear = 0.6 * smoothstep(0.6, 1.0, age);
		a *= smoothstep(clear, clear + 0.22, soot * 0.8 + lum * 0.7);
		a *= 1.0 - smoothstep(0.88, 1.0, age);
	}
	// 앞의 섬광 뒤에 따라오는 세 장도 지면의 같은 틈을 공유한다.
	// 반지름만으로 걷으면 테두리가 고리로 남아, 불길이 휘는 자리마다 먼저 틈이 열린다.
	if (impact_space.z > 0.0) {
		float now = impact_time.x + age * impact_time.y;
		vec2 p = (UV - 0.5) * impact_space.zw + impact_space.xy;
		float cooling = smoothstep(0.055, 0.245, now);
		vec2 grain_uv = p * mix(0.65, 0.46, cooling) + vec2(0.72, 0.74 + now * 0.33);
		vec2 wisps = textureLod(flow_map, grain_uv, 0.0).rg - 0.5;
		vec2 drift = p + vec2(0.1, 0.04) + wisps * 0.57;
		float dist = length(drift * vec2(1.0, 1.14));
		// 발밑은 먼저 걷히고 한쪽으로 뻗은 불티 아래에 불길이 남는다.
		float cut = 0.46 + 0.17 * cooling + 0.1 * p.y;
		float rim_fire = smoothstep(cut - 0.21, cut + 0.19, dist - 0.39 * wisps.x + 0.16 * bump);
		float pockets = smoothstep(-0.21, 0.28, wisps.x + 0.94 * wisps.y + 0.28 * bump - 0.07 * p.x);
		float flame = rim_fire * mix(0.13, 1.0, pockets);
		float split_time = 0.067 + 0.042 * flame + 0.016 * wisps.y;
		float opened = smoothstep(0.023, split_time, now);
		float density = 0.024 + flame * (0.74 - 0.39 * cooling);
		float warm = smoothstep(0.01, 0.067, now) * (1.0 - smoothstep(0.28, 0.51, now));
		col *= mix(vec3(1.0), vec3(1.42, 0.66, 0.18) * (0.64 + 0.3 * flame + 0.08 * bump), warm);
		a *= mix(1.0, density, opened * (1.0 - smoothstep(0.31, 0.57, now)));
	}
	ALBEDO = col;
	ALPHA = clamp(a * opacity * inside, 0.0, 1.0);
}
