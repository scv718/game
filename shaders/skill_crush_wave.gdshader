shader_type spatial;
// 2026-12-25 둔기가 밀어낸 공기(부채꼴 띠: UV.x 한쪽 → 다른 쪽, UV.y 안쪽 0 → 바깥 1). 칼빛과 달리 앞날이 없고,
// 바깥 테가 두껍고 뭉툭하며 그 안으로 방사 결이 길게 풀린다(참고: 도타2 마르스 방패 치기).
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, blend_premul_alpha;

uniform sampler2D streak : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 c_dark : source_color = vec4(0.17, 0.11, 0.07, 1.0);
uniform vec4 c_dust : source_color = vec4(0.86, 0.6, 0.34, 1.0);
uniform vec4 c_hot : source_color = vec4(1.0, 0.95, 0.82, 1.0);
uniform float energy = 1.0;
instance uniform float t = 0.0;       // 0 → 1
instance uniform float seed = 0.0;

void fragment() {
	float ends = smoothstep(0.0, 0.1, UV.x) * smoothstep(1.0, 0.9, UV.x);
	float r = UV.y;
	vec4 g = texture(streak, vec2(r * 0.3 - t * 0.16 + seed, UV.x * 1.1 + seed));      // 가로 결을 방사 방향으로 세운다
	vec4 f = texture(streak, vec2(r * 0.42 - t * 0.24 - seed, UV.x * 2.3 + 0.4));
	float grain = g.r * 0.7 + f.r * 0.45;
	float torn = g.b * 0.6 + f.b * 0.4;
	float edge = 0.97 - 0.1 * (texture(streak, vec2(UV.x * 1.7 + seed, 0.6)).r - 0.3);   // 테의 바깥 선은 고르지 않다
	float thick = mix(0.3, 0.12, smoothstep(0.1, 0.8, t));
	float rim = smoothstep(edge, edge - 0.05, r) * smoothstep(edge - thick, edge - thick * 0.3, r + (grain - 0.5) * 0.09);
	float wake = smoothstep(0.05, 0.85, r) * smoothstep(edge, edge - 0.04, r);
	float th = smoothstep(0.25, 1.0, t) * 1.3 + (1.0 - r) * 0.55 - 0.3;
	float keep = smoothstep(th, th + 0.2, torn) * ends;
	float heat = 1.0 - smoothstep(0.12, 0.5, t);
	float body = keep * wake * (0.25 + 0.75 * grain);
	vec3 col = c_dark.rgb * body * 0.5 + c_dust.rgb * body * (0.25 + grain * grain) * (0.55 + 0.45 * heat);
	col = mix(col, mix(c_dust.rgb, c_hot.rgb, 0.35 + 0.65 * heat), rim * keep * (0.65 + 0.35 * grain) * (0.4 + 0.6 * heat));
	col += c_hot.rgb * f.g * keep * wake * (0.25 + 0.75 * heat);
	ALBEDO = col * energy;
	ALPHA = clamp((body * 0.5 + rim * keep * 0.55) * (1.0 - smoothstep(0.75, 1.0, t)), 0.0, 1.0);
}
