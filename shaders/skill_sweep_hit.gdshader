shader_type spatial;
// 2026-12-25 가로 베기 명중 번쩍임(카메라를 보는 판). 벤 방향으로 긴 칼금 + 날카로운 별살 + 흩어지는 테두리. 칼끝 반짝임도 같이 쓴다.
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, blend_premul_alpha;

uniform sampler2D streak : filter_linear_mipmap, repeat_enable;
uniform vec4 c_body : source_color = vec4(0.4, 0.65, 0.95, 1.0);
uniform vec4 c_hot : source_color = vec4(1.0, 1.0, 0.95, 1.0);
instance uniform float t = 0.0;
instance uniform float turn = 0.0;    // 화면에서 벤 방향(라디안)
instance uniform float seed = 0.0;
instance uniform float cut = 1.0;     // 1 칼금, 0 작은 네 갈래 반짝임

void vertex() {
	float s = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * s, INV_VIEW_MATRIX[1] * s, INV_VIEW_MATRIX[2] * s, MODEL_MATRIX[3]);
}

void fragment() {
	vec2 q = (UV - 0.5) * vec2(2.0, -2.0);
	q = mat2(vec2(cos(turn), -sin(turn)), vec2(sin(turn), cos(turn))) * q;
	float r = length(q);
	float out_t = 1.0 - pow(1.0 - t, 3.0);
	float fade = 1.0 - smoothstep(0.25, 1.0, t);
	// 휘어진 칼금: 앞이 굵고 끝이 바늘처럼 가늘다
	float bend = q.y - 0.13 * q.x * q.x + 0.03;
	float thick = 0.075 * (1.0 - t) * pow(max(1.0 - abs(q.x) / (0.55 + 0.45 * out_t), 0.0), 0.8);
	float slash = exp(-pow(bend / max(thick, 0.0004), 2.0)) * step(0.0005, thick);
	float halo = exp(-pow(bend / max(thick * 3.6, 0.0004), 2.0)) * step(0.0005, thick);
	// 별살: 각도마다 길이가 다른 바늘
	float a = atan(q.y, q.x) / 6.28318;
	float n = texture(streak, vec2(seed, a * 1.0 + seed)).g + texture(streak, vec2(seed + 0.4, a * 2.0)).r * 0.6;
	float ray = smoothstep(0.35, 1.0, n) * smoothstep(0.35 + 0.6 * out_t, 0.05, r) * smoothstep(0.25 * out_t - 0.1, 0.3 * out_t + 0.02, r);
	float core = exp(-r * r * mix(26.0, 120.0, t));
	float cross_ = exp(-pow(q.y / max(0.05 * (1.0 - abs(q.x)), 0.001), 2.0)) + exp(-pow(q.x / max(0.05 * (1.0 - abs(q.y)), 0.001), 2.0));
	float edge = smoothstep(1.0, 0.85, max(abs(UV.x - 0.5), abs(UV.y - 0.5)) * 2.0);
	vec3 col;
	float al;
	if (cut > 0.5) {
		col = c_hot.rgb * (slash * 2.6 + core * 0.8 + ray * 0.8) + c_body.rgb * (halo * 0.7 + ray * 0.8 + core * 0.5);
		al = max(slash, core * 0.35);
	} else {
		float g = sin(3.1416 * t);
		col = (c_hot.rgb * (cross_ * smoothstep(1.0, 0.0, r / max(g, 0.05)) * 1.6 + exp(-r * r * 60.0) * 2.0) + c_body.rgb * exp(-r * r * 9.0) * 0.5) * g;
		al = 0.0;
		fade = 1.0;
	}
	ALBEDO = col * fade * edge;
	ALPHA = clamp(al * fade * edge, 0.0, 1.0);
}
