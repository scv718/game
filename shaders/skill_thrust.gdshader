shader_type spatial;
// 2026-12-26 찌르기 셋이 같이 쓰는 띠(카메라를 보는 판: UV.x 뒤 0 → 찌르는 끝 1).
// lane 0 = 창날 모양 빛(정면 찌르기, 쌍날 찌르기), 1 = 몸이 지나간 길(관통 찌르기): 앞은 둥근 바람 머리, 양옆은 가는 줄, 속은 비어 사람이 보인다.
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, blend_premul_alpha;

uniform sampler2D streak : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 c_dark : source_color = vec4(0.12, 0.2, 0.36, 1.0);
uniform vec4 c_body : source_color = vec4(0.45, 0.72, 1.0, 1.0);
uniform vec4 c_hot : source_color = vec4(1.0, 0.99, 0.93, 1.0);
uniform float lane = 0.0;
uniform float blunt = 0.0;            // 1 = 끝이 뭉툭하다(망치로 찌를 때)
instance uniform float front = 0.0;   // 끝이 나아간 자리 0~1
instance uniform float fade = 0.0;    // 0 갓 찌름 → 1 사라짐
instance uniform float seed = 0.0;
varying float aspect;                 // 길이 / 폭: 바람 머리를 둥글게

void vertex() { aspect = length(MODEL_MATRIX[0].xyz) / length(MODEL_MATRIX[1].xyz); }

void fragment() {
	float v = (UV.y - 0.5) * 2.0;
	float x = UV.x / max(front, 0.02);
	float inside = step(x, 1.0);
	vec4 t = texture(streak, vec2(UV.x * 0.55 - fade * 0.35 + seed, v * 0.17 + seed));
	vec3 col;
	float a;
	if (lane < 0.5) {
		// 뒤는 실처럼 가늘고 앞의 4분의 1이 창날처럼 부풀었다가 뾰족하게 닫힌다
		float head = mix(0.64, 0.84, blunt);
		float w = x < head ? mix(0.05, 1.0, pow(x / head, 2.6)) : pow(max(1.0 - (x - head) / (1.0 - head), 0.0), mix(1.15, 0.4, blunt));
		w *= (1.0 - 0.75 * fade) * 0.78;
		float d = abs(v) / max(w, 0.002);
		float gone = smoothstep(fade * 1.5 - 0.35, fade * 1.5 + 0.05, x + (t.b - 0.5) * 0.35);   // 꼬리부터 결대로 끊긴다
		float core = smoothstep(0.62, 0.1, d) * (1.0 - smoothstep(0.25, 0.7, fade));
		float edge = smoothstep(1.0, 0.72, d);
		float halo = exp(-pow(v / max(w * 1.5, 0.05), 2.0)) * smoothstep(0.0, 0.5, x);
		float hair = t.g * smoothstep(1.0, 0.3, abs(v) / 0.8) * smoothstep(0.1, 0.5, x) * smoothstep(0.0, 0.3, fade) * (1.0 - fade);
		col = mix(c_dark.rgb, c_body.rgb, 0.35 + 0.65 * t.r) * edge * 0.9 + c_hot.rgb * core * 1.7 + c_body.rgb * (halo * 0.35 + hair * 0.8);
		a = max(edge * 0.75, core);
		float k = gone * inside * (1.0 - smoothstep(0.6, 1.0, fade));
		col *= k; a *= k;
	} else {
		float s = (front - UV.x) * aspect * 2.0;           // 머리에서 뒤로 간 거리(반폭 단위)
		float cap = max(1.0 - s, 0.0);                      // 앞쪽 반폭만큼은 둥글다
		float r = length(vec2(cap, v));
		float rim_at = 0.8;
		float th = mix(0.1, 0.035, smoothstep(0.0, 4.0, s)) * (1.0 - 0.5 * fade);
		float rim = exp(-pow((r - rim_at) / th, 2.0)) * mix(1.0, smoothstep(0.15, 0.55, t.g + t.r * 0.4), smoothstep(0.4, 1.6, s));
		float shell = smoothstep(rim_at - 0.5, rim_at, r) * step(r, rim_at) * smoothstep(2.6, 0.0, s) * (1.0 - fade);
		float hair = t.g * smoothstep(rim_at, 0.35, abs(v)) * smoothstep(0.6, 2.2, s) * exp(-s * 0.16);
		float spine = exp(-pow(v / (0.1 * (1.0 - fade) + 0.012), 2.0)) * smoothstep(0.2, 1.4, s) * exp(-s * 0.22);
		float tail = smoothstep(fade * 1.3 - 0.25, fade * 1.3 + 0.1, UV.x + (t.b - 0.5) * 0.3) * smoothstep(0.0, 0.12, UV.x);
		float k = tail * step(0.0, s) * (1.0 - smoothstep(0.55, 1.0, fade));
		col = (c_hot.rgb * (rim * smoothstep(1.4, 0.0, s) * 1.5 + rim * 0.35 + spine * 1.2 * (1.0 - fade))
				+ c_body.rgb * (rim * 0.9 + shell * 0.4 + hair * 0.75 + spine * 0.6)) * k;
		a = clamp(rim * 0.5 + spine * 0.4 + shell * 0.12 + hair * 0.1, 0.0, 1.0) * k;
	}
	float side = smoothstep(1.0, 0.9, abs(v));
	ALBEDO = col * side;
	ALPHA = clamp(a * side, 0.0, 1.0);
}
