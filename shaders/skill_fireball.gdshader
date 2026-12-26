shader_type spatial;
// 2026-12-25 화염구: 날아가는 불덩이 한 장(카메라를 보는 판, 로컬 +X = 진행 방향, 1 = 공 반지름). 지팡이 끝에서 모일 때도 같은 그림(tail = 0).
// 흰 심 → 노랑 → 주황 → 검붉은 가장자리, 꼬리는 덩어리로 끊어지며 뒤로 흐른다. blend_premul_alpha: 가장자리는 뒤를 어둡게 가려 낮에도 읽힌다.
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, blend_premul_alpha;

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
// 가장자리 → 심. 물탄은 거꾸로 가장자리가 흰 거품이고 속이 짙다
uniform vec3 c_edge = vec3(0.42, 0.04, 0.01);
uniform vec3 c_outer = vec3(1.0, 0.27, 0.03);
uniform vec3 c_inner = vec3(1.0, 0.66, 0.14);
uniform vec3 c_core = vec3(1.0, 0.97, 0.82);
uniform vec3 c_halo = vec3(1.0, 0.36, 0.06);
instance uniform float now = 0.0;     // 지난 시간(초)
instance uniform float tail = 1.0;    // 꼬리 길이 배율
instance uniform float power = 1.0;
instance uniform float seed = 0.0;
varying vec2 p;

void vertex() { p = VERTEX.xy; }

void fragment() {
	float back = max(-p.x, 0.0);
	float len = 5.6 * max(tail, 0.02);
	float s = back / len;                    // 꼬리 0 → 1
	float n1 = texture(noise, vec2(p.x * 0.13 + now * 1.5, p.y * 0.17 + seed)).r;
	float n2 = texture(noise, vec2(p.x * 0.29 + now * 2.7, p.y * 0.34 - seed)).r;
	float n = n1 * 0.6 + n2 * 0.4;
	float y = p.y + (n1 - 0.5) * 1.1 * smoothstep(0.0, 0.5, s);
	float ball = 1.0 - length(p);
	float w = 1.02 * pow(max(1.0 - s, 0.0), 0.75);
	float body = p.x > 0.0 ? ball : max(ball, (1.0 - abs(y) / max(w, 0.02)) * (1.0 - s * 0.7));
	body = s > 1.0 ? -1.0 : body;
	float f = body + (n - 0.5) * mix(0.55, 2.1, smoothstep(0.0, 0.7, s));   // 뒤로 갈수록 덩어리로 끊어진다
	float a = smoothstep(0.0, 0.22, f);
	float heat = clamp(f * (1.15 - 0.75 * s) + 0.35 * smoothstep(0.35, 0.9, ball), 0.0, 1.3);
	vec3 col = mix(c_edge, c_outer, smoothstep(0.08, 0.32, heat));
	col = mix(col, c_inner, smoothstep(0.34, 0.62, heat));
	col = mix(col, c_core, smoothstep(0.68, 0.95, heat));
	float halo = exp(-dot(p, p) * 0.55) * 0.35;
	ALBEDO = (col * a * 1.15 + c_halo * halo) * power;
	ALPHA = clamp(a * 0.8 * power, 0.0, 1.0);
}
