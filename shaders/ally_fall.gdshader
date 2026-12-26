shader_type spatial;
// 2026-12-26 우리 편이 쓰러진 자리(카메라를 보는 세로 판: 아래 끝 = 발밑). 번쩍 선 빛기둥 → 실처럼 가늘어지고, 그 안을 혼불 하나가 꼬리를 끌며 오른다.
// 적의 뼛빛 재(foe_fall)와 색, 모양, 길이가 모두 반대다: 차갑고, 세로로 길고, 1.5초 남는다. 가운데만 밝아 옆 사람을 가리지 않는다.
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, blend_premul_alpha, shadows_disabled;

uniform sampler2D streak : filter_linear_mipmap, repeat_enable;
uniform vec4 c_body : source_color = vec4(0.3, 0.66, 1.0, 1.0);
uniform vec4 c_hot : source_color = vec4(0.92, 0.98, 1.0, 1.0);
instance uniform float t = 0.0;
instance uniform float seed = 0.0;
instance uniform float calm = 1.0;

void fragment() {
	float x = (UV.x - 0.5) * 2.0;
	float h = 1.0 - UV.y;                                  // 발밑 0 → 하늘 1
	vec4 g = texture(streak, vec2(h * 0.35 - t * 0.7 + seed, x * 0.14 + seed));
	float w = mix(0.34, 0.05, smoothstep(0.0, 0.45, t));
	float up = smoothstep(1.0, 0.35, h) * smoothstep(0.0, 0.02, h);
	float gone = 1.0 - smoothstep(0.5, 0.95, t);
	float beam = exp(-pow(x / w, 2.0)) * up * gone;
	float halo = exp(-pow(x / (w * 2.4 + 0.06), 2.0)) * up * gone * (0.45 + 0.55 * g.r);
	// 혼불: 머리는 둥글고 꼬리는 흔들리며 아래로 풀린다
	float at = mix(0.12, 0.82, 1.0 - pow(1.0 - t, 1.7));
	float below = (at - h) * 4.33;                          // 판의 세로/가로 비
	float sway = sin(h * 16.0 - t * 9.0 + seed * 6.0) * 0.08 * smoothstep(0.0, 1.0, below);
	float head = exp(-(x * x * 14.0 + below * below * 9.0));
	float tail = exp(-pow((x - sway) / (0.16 * exp(-below * 0.7) + 0.015), 2.0)) * step(0.0, below) * exp(-below * 0.9);
	float soul = (head * 1.3 + tail) * smoothstep(0.05, 0.2, t) * (1.0 - smoothstep(0.75, 1.0, t));
	float flare = exp(-(x * x * 5.0 + h * h * 220.0)) * (1.0 - smoothstep(0.0, 0.3, t));
	float edge = smoothstep(1.0, 0.8, abs(x));
	ALBEDO = (c_hot.rgb * (beam * 0.75 + soul * 1.2 + flare) + c_body.rgb * (halo * 0.7 + soul * 0.9 + flare * 0.8)) * edge * calm;
	ALPHA = clamp((beam * 0.35 + soul * 0.6 + halo * 0.12) * edge * calm, 0.0, 1.0);
}
