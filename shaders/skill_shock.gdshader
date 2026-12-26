shader_type spatial;
// 2026-12-25 충격 번쩍임(카메라를 보는 판): 흰 심 + 터져 나가는 고리 + 바깥으로 뻗는 짧은 살. 둔기 명중, 관통 화살의 발사와 명중이 같이 쓴다.
// squash < 1이면 고리를 진행 방향(turn)으로 납작하게 눕혀 몸을 꿰뚫은 고리로, jet > 0이면 그쪽으로 뾰족한 빛이 뻗는다.
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, blend_premul_alpha;

uniform sampler2D streak : filter_linear_mipmap, repeat_enable;
uniform vec4 c_body : source_color = vec4(1.0, 0.66, 0.2, 1.0);
uniform vec4 c_hot : source_color = vec4(1.0, 0.97, 0.86, 1.0);
uniform float squash = 1.0;
uniform float jet = 0.0;
uniform float second = 1.0;           // 뒤따르는 둘째 고리
uniform float ring_width = 1.0;       // 0 = 고리 없음
uniform float rays = 1.0;
uniform float heart = 1.0;            // 흰 심의 세기: 한꺼번에 여럿이 맞는 기술은 낮춰 흰 점이 줄지어 보이지 않게
instance uniform float t = 0.0;
instance uniform float turn = 0.0;
instance uniform float seed = 0.0;

void vertex() {
	float s = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * s, INV_VIEW_MATRIX[1] * s, INV_VIEW_MATRIX[2] * s, MODEL_MATRIX[3]);
}

void fragment() {
	vec2 q = (UV - 0.5) * vec2(2.0, -2.0);
	q = mat2(vec2(cos(turn), -sin(turn)), vec2(sin(turn), cos(turn))) * q;
	float out_t = 1.0 - pow(1.0 - t, 3.0);
	vec2 e = vec2(q.x / squash, q.y);
	float r = length(e);
	float ang = atan(e.y, e.x) / 6.28318;
	float n = texture(streak, vec2(seed, ang * 2.0 + seed)).r;
	float ring_r = mix(0.12, 0.8, out_t) + (n - 0.5) * 0.03;
	float w = mix(0.1, 0.014, out_t) * max(ring_width, 0.01);
	float ring = exp(-pow((r - ring_r) / w, 2.0)) * mix(1.0, smoothstep(0.2, 0.6, n), t) * step(0.001, ring_width);
	ring += second * 0.7 * exp(-pow((r - ring_r * 0.6) / (w * 0.7), 2.0)) * smoothstep(0.1, 0.3, t);
	float spin = texture(streak, vec2(seed + 0.3, ang * 1.0 + seed)).g + texture(streak, vec2(seed + 0.7, ang * 3.0)).g * 0.7;
	float ray = smoothstep(0.3, 0.9, spin) * smoothstep(0.5 + 0.5 * out_t, 0.1, r) * smoothstep(0.35 * out_t - 0.12, 0.4 * out_t + 0.02, r);
	ray *= rays;
	float core = exp(-dot(q, q) * mix(26.0, 120.0, out_t)) * (1.0 - smoothstep(0.3, 0.8, t)) * heart;
	float reach = mix(0.45, 1.0, out_t);
	float spike = jet * exp(-pow(q.y / max(0.075 * (1.0 - t) * (1.0 - max(q.x, -q.x * 2.2) / reach), 0.0008), 2.0)) * step(-reach * 0.45, q.x) * step(q.x, reach);
	float fade = 1.0 - smoothstep(0.45, 1.0, t);
	float edge = smoothstep(1.0, 0.85, max(abs(UV.x - 0.5), abs(UV.y - 0.5)) * 2.0);
	vec3 col = c_hot.rgb * (core * 2.2 + ring * 0.9 + spike * 1.8 + ray * 0.6) + c_body.rgb * (ray * 0.9 + ring * 0.7 + exp(-dot(q, q) * 7.0) * 0.35 * (1.0 - t));
	ALBEDO = col * fade * edge;
	ALPHA = clamp((core + ring * 0.45 + spike * 0.5) * fade * edge, 0.0, 1.0);
}
