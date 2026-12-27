shader_type spatial;
// 해일 단면 네 자세(0 솟음 · 1 ㄱ자 · 2 내려침 · 3 무너짐)를 정점마다 저장하고 pose로 이어 바꾼다(skill_tsunami.gd).
// VERTEX.zy = 자세 0, CUSTOM0 = 자세 1(xy)·2(zw), CUSTOM1.xy = 자세 3. 단면 길이·높이 단위(1 = 파도 높이).
// 겉: 굵기가 다른 흐름 줄(단면 방향으로 길게, 점 무늬 없음), 높이에 따라 남색 → 물빛, 꺾인 밑면은 짙은 그늘.
// white는 접촉 전 입술부터, 착지 후 뒷면까지 퍼지는 쇄파의 진행도다.
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, blend_mix;

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;   // R 덩어리 · G 잔결
uniform sampler2D scene_depth : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec4 c_navy : source_color = vec4(0.02, 0.09, 0.22, 1.0);
uniform vec4 c_deep : source_color = vec4(0.04, 0.22, 0.46, 1.0);
uniform vec4 c_body : source_color = vec4(0.08, 0.40, 0.70, 1.0);
uniform vec4 c_light : source_color = vec4(0.46, 0.80, 0.96, 1.0);
uniform vec4 c_foam : source_color = vec4(0.93, 0.98, 1.0, 1.0);
instance uniform float across_repeat = 5.0;
uniform float tip_s = 0.53;          // 입술 끝의 단면 위치
uniform float under_s0 = 0.57;       // 꺾인 밑면 시작·끝
uniform float under_s1 = 0.77;
instance uniform float pose = 0.0;
instance uniform float shade_k = 1.0;   // 밑면 그늘 세기
instance uniform float white = 0.0;
instance uniform float flow = 0.0;      // 흐른 시간(초): 정지·배속을 따른다
instance uniform float fade = 1.0;
instance uniform float phase = 0.0;
varying float s;
varying float ux;
varying float hy;


vec2 pick(float p, vec2 a, vec4 bc, vec2 d) {
	if (p < 1.0) return mix(a, bc.xy, p);
	if (p < 2.0) return mix(bc.xy, bc.zw, p - 1.0);
	return mix(bc.zw, d, clamp(p - 2.0, 0.0, 1.0));
}

void vertex() {
	s = UV.y;
	ux = UV.x;
	vec2 q = pick(pose, VERTEX.zy, CUSTOM0, CUSTOM1.xy);
	float f = flow + phase;
	float x = VERTEX.x;
	float body = smoothstep(0.05, 0.3, s) * (1.0 - smoothstep(0.85, 1.0, s));
	float rip = sin(x * 5.3 + f * 1.9 + phase * 3.0) + 0.5 * sin(x * 12.7 - f * 3.1);
	float landing = smoothstep(1.58, 2.05, pose);
	float lower = smoothstep(2.0, 2.94, pose);
	q.y *= 1.0 + body * (0.12 + 0.09 * landing) * rip;
	// 폭을 따라 조금씩 다른 높이로 말려 내리되, 앞발과 닿은 입술은 떠오르지 않는다.
	float hook = 1.0 - smoothstep(0.018, 0.15, abs(s - 0.60));
	q.y *= 1.0 - hook * smoothstep(1.75, 2.0, pose) * 0.6;
	q.y *= 1.0 - lower * 0.35;
	q.x += body * (0.03 + landing * 0.036) * sin(x * 8.7 + f * 4.3 + s * 5.0);
	VERTEX.zy = q;
	hy = q.y;
}

void fragment() {
	float f = flow + phase;
	float x = ux * 2.0 - 1.0;
	float tear = texture(noise, vec2(ux * across_repeat * 0.61, s * 1.5 - f * 0.47)).r;
	float lip_d = abs(s - 0.59 - 0.035 * (tear - 0.5));
	float brk = smoothstep(0.06, 0.38, white - lip_d * 0.74 - x * x * 0.085 + (tear - 0.5) * 0.14);
	vec2 wp = vec2(ux * across_repeat, s * 1.2);
	float warp = (texture(noise, wp * vec2(0.18, 0.5) + vec2(0.0, -f * 0.35)).r - 0.5) * 1.6
		+ (texture(noise, wp * vec2(0.5, 1.1) + vec2(0.3, -f * 0.6)).g - 0.5) * 0.5;
	float lane = ux * across_repeat * 1.7 + warp + (tear - 0.5) * 0.33;
	float L = abs(fract(lane) - 0.5);
	float thick = mix(0.018, 0.126, texture(noise, vec2(floor(lane) * 0.137, s * 0.4 - f * 0.2)).r);
	float line = 1.0 - smoothstep(thick, thick + 0.05, L);
	float dash = smoothstep(0.3, 0.55, texture(noise, vec2(floor(lane) * 0.071 + 0.2, s * 0.9 - f * 0.9)).g);   // 길게 끊긴 줄(점이 아님)
	line *= dash * (1.0 - brk);
	// 높이에 따른 물빛(매끈하게 이어짐, 얼룩 없음)
	float h = clamp(hy, 0.0, 1.2);
	vec3 col = mix(c_navy.rgb, c_deep.rgb, smoothstep(0.0, 0.35, h));
	col = mix(col, c_body.rgb, smoothstep(0.3, 0.75, h));
	col = mix(col, c_light.rgb, smoothstep(0.85, 1.15, h) * 0.6);
	float under = smoothstep(under_s0, under_s0 + 0.04, s) * (1.0 - smoothstep(under_s1 - 0.04, under_s1, s));
	col = mix(col, c_navy.rgb * 0.55, clamp(under * 0.75 * shade_k, 0.0, 0.92));
	col = mix(col, c_light.rgb, line * 0.36 * (1.0 - under));
	// 흰 물: 입술 끝(굵은 띠, 가장자리만 거칠게)과 앞발
	float rag = texture(noise, vec2(ux * across_repeat * 0.6, f * 0.4)).r;
	float tip = 1.0 - smoothstep(0.018 + 0.028 * rag, 0.052 + 0.042 * rag, abs(s - tip_s + (tear - 0.5) * 0.076));
	float foot = smoothstep(0.93 - 0.04 * rag, 0.99, s);
	col = mix(col, mix(c_light.rgb, c_foam.rgb, 0.52 + 0.46 * rag), max(tip, foot * 0.8));
	// 양 끝: 낮아지며 흰 물살로 부서진다
	float e = 1.0 - smoothstep(0.0, 0.12, min(ux, 1.0 - ux));
	col = mix(col, mix(c_light.rgb, c_foam.rgb, 0.5), e * 0.6);
	// 접촉한 부분만 먼저 희어진다. 등은 청색으로 말려 내려오며 아래쪽으로 사라진다.
	vec2 uv = vec2(ux * across_repeat, s * 2.5 - f * 1.2);
	float flecks = texture(noise, uv * 2.25 + vec2(f * 0.16, -f * 0.3)).g;
	float froth = tear * 0.62 + flecks * 0.38;
	float skim = smoothstep(1.44, 1.98, pose) * (1.0 - smoothstep(0.02, 0.16, lip_d));
	float bubbles = smoothstep(0.36, 0.65, froth + skim * 0.08);
	vec3 surf = mix(mix(c_deep.rgb, c_light.rgb, 0.58), c_foam.rgb, bubbles);
	col = mix(col, surf, max(skim * 0.82, brk * (0.48 + 0.5 * bubbles)));
	// 빛이 갈라져 흐르는 가는 물결과 포말 사이로 몸통의 남색을 남긴다.
	float glint = texture(noise, vec2(lane * 0.94, s * 1.45 - f * 1.5)).g;
	float lace = smoothstep(0.68, 0.89, glint + 0.14 * (tear - 0.5)) * (1.0 - under);
	col = mix(col, c_light.rgb, (1.0 - brk) * (1.0 - tip) * (0.085 * tear + 0.41 * lace));
	float a = 0.96;
	// 저부에서 올라오는 구멍과 머리의 분해가 시간차를 둔다. 한 프레임에 등 전체를 찢지 않는다.
	float edge = smoothstep(0.74, 1.0, abs(x));
	float back = (1.0 - smoothstep(0.0, 0.35, s)) + smoothstep(0.7, 1.0, s);
	float drain = white + back * 0.24 + edge * 0.23;
	float cut = smoothstep(0.48, 0.68, drain + (0.5 - froth) * 0.8);
	a *= 1.0 - cut * smoothstep(0.12, 0.4, white);
	a *= 1.0 - 0.29 * smoothstep(1.6, 2.0, pose) * (1.0 - tip);
	a *= 1.0 - step(1.0 - e * 1.1, texture(noise, vec2(ux * 9.0, s * 3.0 - f)).r) * e;
	a *= smoothstep(0.0, 0.04, s) * (1.0 - smoothstep(0.97, 1.0, s));
	float depth = textureLod(scene_depth, SCREEN_UV, 0.0).r;
	vec4 world = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	a *= clamp((VERTEX.z - world.z / world.w) / 0.08, 0.0, 1.0);   // fix4: 0.4면 땅·적에 가까워진 앞 끝이 회색 반투명 사다리꼴로 보였다(닿기 직전)
	ALBEDO = col;
	ALPHA = clamp(a * fade, 0.0, 1.0);
}
