shader_type spatial;
// 2026-12-23 바닥 자국(땅에 눕힌 판): 그을음·갈라진 땅·젖은 자국. 문턱을 올려 가장자리부터 녹여 없앤다.
// A=자국, R=빛나는 금/물결. age(0~1)는 트윈이 갱신해 일시정지·배속을 따른다.
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, blend_mix;

uniform sampler2D mark : filter_linear_mipmap, repeat_disable;
uniform sampler2D dissolve : filter_linear_mipmap, repeat_enable;
uniform vec4 c_base : source_color = vec4(0.08, 0.04, 0.03, 0.85);
uniform vec4 c_glow : source_color = vec4(1.0, 0.45, 0.08, 1.0);
uniform vec4 c_hot : source_color = vec4(1.0, 0.9, 0.5, 1.0);
uniform float glow_until = 0.5;       // 금이 빛나는 기간(age 비율)
instance uniform float age = 0.0;
instance uniform float reveal = 1.0;  // 0→1: 가운데에서 바깥으로 드러난다
instance uniform vec2 stretch = vec2(1.0, 1.0);

void fragment() {
	vec4 m = texture(mark, UV);
	float n = texture(dissolve, UV * stretch * 0.5).r;
	float from_mid = length((UV - 0.5) * 2.0);
	float shown = smoothstep(from_mid - 0.15, from_mid, reveal * 1.2);
	float th = smoothstep(0.35, 1.0, age);
	float keep = smoothstep(th, th + 0.12, n * 0.8 + m.a * 0.35);
	float heat = m.r * (1.0 - smoothstep(glow_until * 0.4, glow_until, age));
	vec3 col = mix(c_base.rgb, heat > 0.55 ? c_hot.rgb : c_glow.rgb, step(0.18, heat));
	ALBEDO = col;
	ALPHA = clamp(max(m.a * c_base.a, step(0.18, heat)) * keep * shown, 0.0, 1.0);
}
