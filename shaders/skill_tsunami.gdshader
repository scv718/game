shader_type spatial;
// 2026-12-24 해일 v6: 단면 네 자세(0 솟음 · 1 ㄱ자 · 2 내려침 · 3 무너짐)를 정점마다 저장하고 pose로 이어 바꾼다(skill_tsunami.gd).
// VERTEX.zy = 자세 0, CUSTOM0 = 자세 1(xy)·2(zw), CUSTOM1.xy = 자세 3. 단면 길이·높이 단위(1 = 파도 높이).
// 겉: 굵기가 다른 흐름 줄(단면 방향으로 길게, 점 무늬 없음), 높이에 따라 남색 → 물빛, 꺾인 밑면은 짙은 그늘.
// white: 닿은 선(앞쪽 끝)부터 흰 물살로 바뀌며 찢겨 사라진다. 충돌 물살도 같은 셰이더라 몸통과 색이 이어진다.
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, blend_mix;

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;   // R 덩어리 · G 잔결
uniform sampler2D scene_depth : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec4 c_navy : source_color = vec4(0.02, 0.09, 0.22, 1.0);
uniform vec4 c_deep : source_color = vec4(0.04, 0.22, 0.46, 1.0);
uniform vec4 c_body : source_color = vec4(0.08, 0.40, 0.70, 1.0);
uniform vec4 c_light : source_color = vec4(0.46, 0.80, 0.96, 1.0);
uniform vec4 c_foam : source_color = vec4(0.93, 0.98, 1.0, 1.0);
uniform float across_repeat = 5.0;
uniform float tip_s = 0.53;          // 입술 끝의 단면 위치
uniform float under_s0 = 0.57;       // 꺾인 밑면 시작·끝
uniform float under_s1 = 0.77;
uniform float far_z = 1.3;           // white가 퍼지는 기준 길이(앞쪽 끝 = 닿은 선)
uniform float roll_white = 0.0;     // 충돌 물살: 위·앞(s 0.15~0.95)을 흰 물로(밑면은 물빛 그늘)
uniform float roll_break = 0.0;     // v7 충돌 물살: 늘 부서진 백파(거품 덩어리 + 찢긴 구멍, 위 가장자리에 물 혀·물기둥)
instance uniform float pose = 0.0;
instance uniform float reach_k = 1.0;   // 카메라 쪽으로 달릴 때 꼭대기를 더 앞으로
instance uniform float shade_k = 1.0;   // 밑면 그늘 세기
instance uniform float white = 0.0;
instance uniform float flow = 0.0;      // 흐른 시간(초): 정지·배속을 따른다
instance uniform float fade = 1.0;
instance uniform float phase = 0.0;
varying float s;
varying float ux;
varying float hy;
varying float zf;

vec2 pick(float p, vec2 a, vec4 bc, vec2 d) {
	if (p < 1.0) return mix(a, bc.xy, p);
	if (p < 2.0) return mix(bc.xy, bc.zw, p - 1.0);
	return mix(bc.zw, d, clamp(p - 2.0, 0.0, 1.0));
}

void vertex() {
	s = UV.y;
	ux = UV.x;
	vec2 q = pick(pose, VERTEX.zy, CUSTOM0, CUSTOM1.xy);
	float lip = smoothstep(0.2, 0.42, s) * (1.0 - smoothstep(0.8, 0.95, s));
	q.x += (reach_k - 1.0) * max(q.x, 0.0) * lip;
	// 봉우리: 가로로 높이가 출렁이고(크고 작은 봉우리) 시간에 따라 꿈틀거린다. 발(s 0·1)은 땅에 붙어 있다.
	float f = flow + phase;
	float x = VERTEX.x;
	float body = smoothstep(0.05, 0.3, s) * (1.0 - smoothstep(0.85, 1.0, s));
	q.y *= 1.0 + body * (0.12 * sin(x * 5.3 + f * 1.9 + phase * 3.0) + 0.06 * sin(x * 12.7 - f * 3.1));
	q.x += body * 0.03 * sin(x * 8.7 + f * 4.3 + s * 5.0);
	// v7 충돌 물살: 위 가장자리에 높이가 제각각인 물 혀·물기둥이 솟고, 앞쪽은 곳곳이 앞서거니 뒤서거니(곧은 선 없음)
	float bv = max(roll_break, smoothstep(0.0, 0.3, white));   // b4: 무너지는 몸통도(위에서 네모난 판이었다)
	if (bv > 0.0) {
		float crest_v = smoothstep(0.12, 0.3, s) * (1.0 - smoothstep(0.42, 0.62, s));
		float n = textureLod(noise, vec2(x * 1.9 + phase, flow * 0.22), 0.0).r;
		float jet = pow(clamp((n - 0.42) / 0.5, 0.0, 1.0), 1.6);
		float n2 = textureLod(noise, vec2(x * 0.7 + 0.31, flow * 0.35 + 0.5), 0.0).g;
		float n3 = textureLod(noise, vec2(x * 1.3 + 0.7, flow * 0.3 + 0.2), 0.0).r;
		q.y *= 1.0 - bv * 0.5 * smoothstep(0.3, 0.7, n3);   // 큰 물 덩이로 쪼개져 높이가 제각각
		q.y += bv * crest_v * jet * (0.55 + 0.4 * sin(flow * 9.0 + x * 13.0));
		q.x += bv * (crest_v * jet * 0.18 + (n2 - 0.5) * 0.45 * smoothstep(0.0, 0.25, s));
	}
	VERTEX.zy = q;
	hy = q.y;
	zf = q.x;
}

void fragment() {
	float f = flow + phase;
	// 흐름 줄: 가로(ux)를 비튼 좌표의 등고선. 단면 방향(s)으로 길게 늘어지고, 굵기는 곳곳에서 다르다.
	float brk = max(roll_break, smoothstep(0.0, 0.3, white));   // v7: 충돌 물살·무너지는 몸통은 매끈한 면 대신 부서진 백파
	// fix5: 내려찍기 끝 0.25(f91~94)에 땅으로 내려오는 입술·밑면이 회색 반투명 사다리꼴로 보였다 → 그 부분만 먼저 부서진 백파로
	brk = max(brk, smoothstep(1.55, 1.85, pose) * smoothstep(0.45, 0.7, s));
	vec2 wp = vec2(ux * across_repeat, s * 1.2);
	float warp = (texture(noise, wp * vec2(0.18, 0.5) + vec2(0.0, -f * 0.35)).r - 0.5) * 1.6
		+ (texture(noise, wp * vec2(0.5, 1.1) + vec2(0.3, -f * 0.6)).g - 0.5) * 0.5;
	float lane = ux * across_repeat * 1.7 + warp;
	float L = abs(fract(lane) - 0.5);
	float thick = mix(0.03, 0.17, texture(noise, vec2(floor(lane) * 0.137, s * 0.4 - f * 0.2)).r);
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
	col = mix(col, c_light.rgb, line * 0.55 * (1.0 - under));
	// 흰 물: 입술 끝(굵은 띠, 가장자리만 거칠게)과 앞발
	float rag = texture(noise, vec2(ux * across_repeat * 0.6, f * 0.4)).r;
	float tip = 1.0 - smoothstep(0.025 + 0.04 * rag, 0.06 + 0.05 * rag, abs(s - tip_s));
	float foot = smoothstep(0.93 - 0.04 * rag, 0.99, s);
	col = mix(col, c_foam.rgb, max(tip, foot * 0.8));
	// 양 끝: 낮아지며 흰 물살로 부서진다
	float e = 1.0 - smoothstep(0.0, 0.12, min(ux, 1.0 - ux));
	col = mix(col, mix(c_light.rgb, c_foam.rgb, 0.5), e * 0.6);
	// 닿은 선(앞쪽)부터 흰 물살로
	float wz = clamp(zf / far_z, 0.0, 1.2) + (rag - 0.5) * 0.25;
	float wm = smoothstep(1.05 - white * 1.5, 1.25 - white * 1.5, wz);
	col = mix(col, mix(c_foam.rgb, c_light.rgb, line * 0.4), wm);
	// 충돌 물살: 말린 꼭대기(s 0.1~0.6)만 흰 물, 말린 안쪽·앞면은 물빛 그늘로 남겨 위·앞에서도 굴러오는 통으로 읽히게(a4: 전부 희면 흰 판)
	float crest = smoothstep(0.2, 0.32, s) * (1.0 - smoothstep(0.5, 0.6, s));   // a5: 등(s<0.2)까지 희면 위에서 흰 띠 → 꼭대기 좁은 띠만
	col = mix(col, mix(c_foam.rgb, c_light.rgb, 0.35 * line), roll_white * (crest + 0.25 * (1.0 - crest) * (1.0 - under)));
	float a = 0.96;
	// v7 백파: 크기가 다른 거품 덩어리(흰색) 사이로 몸통과 같은 짙은 파랑이 비치고, 찢긴 구멍은 뚫린다. white가 오를수록 구멍이 커져 흩어진다.
	if (brk > 0.0) {
		vec2 fu = vec2(ux * across_repeat * 2.4, s * 8.0);   // b1: s를 덜 늘리면 세로 줄(폭포) → 둥근 덩어리
		float n1 = texture(noise, fu * 0.33 + vec2(f * 0.13, -f * 0.8)).r;
		float n2 = texture(noise, fu * 0.95 + vec2(-f * 0.21, -f * 1.5)).g;
		float n3 = texture(noise, fu * 2.3 + vec2(0.37, -f * 2.6)).r;
		float fn = n1 * 0.55 + n2 * 0.3 + n3 * 0.15;
		float clump = smoothstep(0.54, 0.6, fn);   // b6: 닿는 프레임에 거품이 너무 넓어 옅은 판
		vec3 dark = mix(c_navy.rgb, c_body.rgb, 0.35 + 0.5 * n2);
		vec3 bcol = mix(dark, c_light.rgb, smoothstep(0.47, 0.54, fn) * 0.2);
		bcol = mix(bcol, c_foam.rgb, clump);
		float bk = smoothstep(0.0, 0.12, brk);   // fix2: brk가 0~1 사이면 구멍이 반쯤만 뚫려 회색 반투명 막(닿는 프레임) → 조금만 넘어도 완전히
		col = mix(col, bcol, bk);
		float ee = 1.0 - smoothstep(0.0, 0.4, min(ux, 1.0 - ux));   // b1: 양 끝이 곧은 세로선 → 끝으로 갈수록 크게 뜯긴다
		float es = 1.0 - smoothstep(0.0, 0.2, min(s, 1.0 - s));   // b2: 위에서 보면 뒷발·앞발 선이 곧은 가로선 → 뜯는다
		float th = 0.36 + 0.5 * white + 0.65 * ee * ee + 0.45 * es * es;
		float fh = n1 * 0.75 + n2 * 0.25;   // b6: 잔구멍이 많으면 반투명한 옅은 막처럼 보인다 → 큰 구멍
		float hole = 1.0 - smoothstep(th, th + 0.04, fh);
		a *= 1.0 - hole * bk;
	}
	a *= 1.0 - smoothstep(0.55, 0.95, white * (0.7 + 0.6 * texture(noise, vec2(ux * across_repeat * 0.9, s * 2.0 - f * 0.5)).g));
	a *= 1.0 - step(1.0 - e * 1.1, texture(noise, vec2(ux * 9.0, s * 3.0 - f)).r) * e;
	a *= smoothstep(0.0, 0.04, s) * smoothstep(1.0, 0.97, s);
	float depth = textureLod(scene_depth, SCREEN_UV, 0.0).r;
	vec4 world = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	a *= clamp((VERTEX.z - world.z / world.w) / 0.08, 0.0, 1.0);   // fix4: 0.4면 땅·적에 가까워진 앞 끝이 회색 반투명 사다리꼴로 보였다(닿기 직전)
	ALBEDO = col;
	ALPHA = clamp(a * fade, 0.0, 1.0);
}
