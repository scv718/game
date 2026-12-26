shader_type spatial;
// 2026-12-26 적이 쓰러질 때(카메라를 보는 판 하나): 몸 자리의 흐린 빛이 한순간 → 어두운 조각 몇 개가 흩어지며 위로 삭아 없어짐.
// 하룻밤에 수백 번 나오므로 더하는 빛을 쓰지 않는다(덮는 섞기): 아무리 겹쳐도 하얗게 타지 않는다.
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, blend_premul_alpha, shadows_disabled;

uniform vec4 c_glow : source_color = vec4(0.9, 0.84, 0.72, 1.0);
uniform vec4 c_shard : source_color = vec4(0.15, 0.12, 0.1, 1.0);
instance uniform float t = 0.0;
instance uniform float seed = 0.0;
instance uniform float calm = 1.0;    // 여럿이 한꺼번에 쓰러지면 낮아진다

void vertex() {
	float s = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * s, INV_VIEW_MATRIX[1] * s, INV_VIEW_MATRIX[2] * s, MODEL_MATRIX[3]);
}

float hash(float n) { return fract(sin(n * 91.345 + seed * 47.13) * 4375.85); }

void fragment() {
	vec2 q = (UV - 0.5) * vec2(2.0, -2.0);
	float out_t = 1.0 - pow(1.0 - t, 2.6);
	// 몸 크기의 세로로 긴 빛이 가장자리부터 모난 재로 부서진다. 0.15초 안에 끝난다
	vec2 cell = floor(q * 11.0 + vec2(q.y * 3.0, 0.0));
	float body = 1.0 - length(q * vec2(2.3, 1.55)) - 0.55 * hash(cell.x + cell.y * 17.0);
	float glow = smoothstep(0.0, 0.16, body - 2.1 * max(t - 0.05, 0.0)) * (1.0 - smoothstep(0.12, 0.42, t)) * 0.85;
	float shard = 0.0;
	float lit = 0.0;
	for (int i = 0; i < 8; i++) {
		float n = float(i);
		float a = 6.28318 * (n + hash(n) * 0.8) / 8.0;
		float far = mix(0.35, 0.8, hash(n + 9.0));
		vec2 at = vec2(cos(a), sin(a) * 1.1) * (0.16 + far * out_t) + vec2(0.0, 0.3 * t * t);
		float turn = a + (hash(n + 21.0) - 0.5) * 7.0 * out_t;
		vec2 l = q - at;
		l = vec2(l.x * cos(turn) + l.y * sin(turn), l.y * cos(turn) - l.x * sin(turn));
		float size = mix(0.05, 0.13, hash(n + 33.0)) * (1.0 - smoothstep(0.35 + 0.3 * hash(n + 5.0), 1.0, t));
		float d = abs(l.x) * 0.75 + abs(l.y) * 1.15;      // 모난 조각
		float m = smoothstep(size, size * 0.6, d) * step(0.004, size);
		shard = max(shard, m);
		lit = max(lit, m * smoothstep(-size, size, l.y) * (1.0 - smoothstep(0.05, 0.6, t)));   // 갓 떨어진 조각은 한쪽이 밝다
	}
	float al = max(glow, shard * 0.85) * calm;
	ALBEDO = mix(c_glow.rgb * (0.72 + 0.4 * hash(cell.x * 3.0 + cell.y * 29.0)) * glow, mix(c_shard.rgb, c_glow.rgb, lit * 0.75) * shard * 0.85, shard) * calm;
	ALPHA = clamp(al, 0.0, 1.0);
}
