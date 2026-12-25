shader_type spatial;
// 2026-12-25 회전 베기 바닥(반지름 1 = 판정 반지름): 얇은 예고 원 → 칼바람이 돌며 긁은 둥근 자국.
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, blend_premul_alpha;

uniform sampler2D streak : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 c_line : source_color = vec4(1.0, 0.7, 0.34, 1.0);
instance uniform float reach = 4.5;
instance uniform float tele = 0.0;
instance uniform float head = 0.0;    // 돈 바퀴 수
instance uniform float age = 0.0;
instance uniform float seed = 0.0;
varying vec2 p;

void vertex() { p = VERTEX.xz; }

void fragment() {
	float r = length(p);
	float u = atan(p.x, p.y) / 6.28318 + 0.5;
	float arc = exp(-pow((1.0 - r) * reach / 0.08, 2.0)) + pow(min(r, 1.0), 7.0) * 0.18 * step(r, 1.0);
	float tel = arc * tele * smoothstep(1.03, 1.0, r);
	float open = smoothstep(u - 0.02, u + 0.02, head);
	float band = smoothstep(0.5, 0.78, r) * smoothstep(1.0, 0.97, r) * open;
	vec2 uv = vec2(u * 2.0 + seed, r * 1.5 + seed * 2.3);
	vec4 t = texture(streak, uv);
	float lip = texture(streak, uv + vec2(0.0, 0.016)).g;
	float keep = smoothstep(age * 1.2 - 0.15, age * 1.2 + 0.1, t.b);
	float groove = smoothstep(0.12, 0.45, t.g + t.r * t.b * 0.35) * band * keep;
	float soil = smoothstep(0.2, 0.7, lip) * band * keep * (1.0 - groove);
	float hot = t.g * band * (1.0 - smoothstep(0.0, 0.25, age));
	ALBEDO = c_line.rgb * (tel * 0.8 + hot * 1.1) + vec3(0.42, 0.34, 0.22) * soil * 0.5;
	ALPHA = clamp(groove * 0.72 + soil * 0.5 + tel * 0.25, 0.0, 1.0);
}
