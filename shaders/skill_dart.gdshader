shader_type spatial;
// 2026-12-25 날아가는 것의 꼬리(카메라를 보는 띠: UV.x 꼬리 끝 0 → 머리 1). grit 0 = 바늘 같은 빛줄(조준 사격), 1 = 덩어리로 끊어지는 흙먼지(돌 탄환).
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, blend_premul_alpha;

uniform sampler2D streak : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 c_dark : source_color = vec4(0.4, 0.2, 0.03, 1.0);
uniform vec4 c_body : source_color = vec4(1.0, 0.64, 0.16, 1.0);
uniform vec4 c_hot : source_color = vec4(1.0, 0.97, 0.84, 1.0);
uniform float grit = 0.0;
instance uniform float now = 0.0;
instance uniform float fade = 1.0;
instance uniform float seed = 0.0;

void fragment() {
	float s = 1.0 - UV.x;                 // 머리 0 → 꼬리 1
	float v = (UV.y - 0.5) * 2.0;
	vec4 t = texture(streak, vec2(s * 0.5 - now * 1.3 + seed, v * 0.16 + seed));
	vec4 f = texture(streak, vec2(s * 0.9 - now * 2.1 - seed, v * 0.3 + 0.4));
	float w = smoothstep(0.0, mix(0.07, 0.02, grit), s) * pow(1.0 - s, 0.8);
	vec3 col;
	float a;
	if (grit < 0.5) {
		float line = exp(-pow(v / max(0.2 * w, 0.001), 2.0));
		float halo = exp(-pow(v / max(0.62 * w, 0.001), 2.0));
		float hair = t.g * smoothstep(1.0, 0.2, abs(v) / max(w, 0.01)) * smoothstep(0.05, 0.4, s);
		col = c_hot.rgb * (line * 1.5 + hair * 0.5) + c_body.rgb * (halo * 0.75 + hair * 0.6);
		a = line * 0.7 + halo * 0.18;
		col *= 1.0 - s * 0.5;
	} else {
		float n = t.r * 0.6 + f.r * 0.4;
		float b = w * (0.75 + 0.25 * s) - abs(v) + (n - 0.5) * mix(0.35, 1.5, s);
		a = smoothstep(0.0, 0.3, b) * (1.0 - s * 0.6);
		float heat = smoothstep(0.35, 0.95, b) * (1.0 - smoothstep(0.1, 0.6, s));
		col = mix(c_dark.rgb, c_body.rgb, smoothstep(0.1, 0.7, b + (f.r - 0.4) * 0.5)) * a * 0.8 + c_hot.rgb * (heat * 0.7 + f.g * a * 0.35 * (1.0 - s));
		a *= 0.72;
	}
	float edge = smoothstep(1.0, 0.85, abs(v));
	ALBEDO = col * fade * edge;
	ALPHA = clamp(a * fade * edge, 0.0, 1.0);
}
