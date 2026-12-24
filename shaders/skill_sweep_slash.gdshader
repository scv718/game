shader_type spatial;
// 2026-12-25 가로 베기 칼빛. 부채꼴 띠(UV.x 시작 0 → 끝 1, UV.y 안쪽 0 → 칼끝 1) 위에 초승달을 셰이더로 깎는다.
// 어두운 몸통(가림) + 속성색 결 + 흰 앞날을 한 번에 그린다: blend_premul_alpha는 ALBEDO를 더하고 ALPHA만큼 뒤를 가린다.
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, blend_premul_alpha;

uniform sampler2D streak : filter_linear_mipmap_anisotropic, repeat_enable;   // R 굵은 결 · G 실선 · B 찢어지는 순서 · A 바람결
uniform vec4 c_dark : source_color = vec4(0.05, 0.09, 0.2, 1.0);
uniform vec4 c_body : source_color = vec4(0.38, 0.6, 0.85, 1.0);
uniform vec4 c_hot : source_color = vec4(1.0, 1.0, 0.95, 1.0);
uniform bool wisp = false;            // true면 앞날 없는 바람결
uniform float width = 0.85;           // 가장 굵은 곳의 두께(띠 폭 비율)
uniform float cover = 0.7;            // 어두운 몸통이 뒤를 가리는 정도
uniform float energy = 1.0;
uniform float core = 1.0;             // 흰 살의 양(뒤따르는 겹은 0: 겹쳐서 흰 덩어리가 되지 않게)
instance uniform float front = 0.0;   // 칼이 지나간 자리(UV.x)
instance uniform float trail = 1.0;   // 꼬리 길이(UV.x)
instance uniform float erode = 0.0;   // 0 온전 → 1 다 찢어짐
instance uniform float heat = 1.0;    // 앞날 밝기
instance uniform float seed = 0.0;

void fragment() {
	float s = (front - UV.x) / max(trail, 0.01);   // 칼날 0 → 꼬리 1
	float ends = smoothstep(0.0, 0.2, UV.x) * pow(smoothstep(1.0, 0.7, UV.x), 0.7);
	float shape = smoothstep(0.0, 0.16, s) * (1.0 - 0.8 * smoothstep(0.3, 1.0, s)) * ends;
	vec2 uv = vec2(UV.x * 0.62 - front * 0.18 + seed, UV.y * 0.9 + seed * 3.7);
	vec4 t = texture(streak, uv);
	vec4 fine = texture(streak, uv * vec2(1.7, 2.3) + vec2(0.31, 0.17));
	float d = (1.0 - UV.y) / max(width * shape, 0.001);   // 칼끝 0 → 안쪽 1
	float live = step(0.0, s) * step(s, 1.0) * step(0.004, shape);
	float torn = t.b * 0.65 + fine.b * 0.35;
	float th = erode * 1.25 + max(s, 0.0) * 0.38 + d * 0.34 - 0.3;
	float keep = smoothstep(th, th + 0.16, torn) * (1.0 - smoothstep(0.8, 1.05, d + (0.5 - torn) * 0.5));
	float rim = smoothstep(1.0, 0.985, UV.y);
	if (wisp) {
		float a = t.a * keep * rim * live * (1.0 - s) * sin(3.1416 * clamp(UV.y, 0.0, 1.0));
		ALBEDO = (c_body.rgb * 0.8 + c_hot.rgb * fine.g * 0.8) * a * energy;
		ALPHA = clamp(a * cover, 0.0, 1.0);
	} else {
		float grain = t.r * 0.75 + fine.r * 0.4;
		float body = keep * (1.0 - 0.5 * d);
		// 앞날: 바깥 끝을 따라가는 가는 흰 줄. 머리 쪽이 굵다
		float line = exp(-pow(d * 13.0, 2.0)) * smoothstep(0.0, 0.05, s) * (1.0 - smoothstep(0.6 - erode * 0.3, 1.0, s + (0.5 - torn) * 0.4));
		// 흰 살: 꽉 찬 순간에만, 안쪽 끝은 결대로 갈라진다
		float meat = smoothstep(0.62, 0.3, d + (0.55 - grain) * 0.95) * (1.0 - smoothstep(0.15, 0.75, s)) * heat * core;
		float fibre = fine.g * (1.0 - smoothstep(0.2, 1.0, d));
		vec3 col = c_dark.rgb * body * 0.5;
		col += c_body.rgb * body * (0.1 + grain * grain * 1.5) * (0.4 + 0.6 * heat);
		col = mix(col, c_hot.rgb * 1.15, clamp(meat, 0.0, 1.0) * keep);
		col += c_hot.rgb * (line * (0.5 + 1.3 * heat) + fibre * keep * (0.3 + 0.6 * heat)) * (1.0 - erode * 0.6);
		ALBEDO = col * energy * rim * live;
		ALPHA = clamp(max(body * cover * (0.45 + 0.55 * grain), line * 0.9 * heat) * rim * live * (1.0 - erode * 0.5), 0.0, 1.0);
	}
}
