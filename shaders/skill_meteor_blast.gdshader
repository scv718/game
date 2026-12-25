shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled;
// 2026-12-24 메테오 5차: 충격 고리. 땅에 눕힌 판(로컬 XY, 반지름 1 = 판정 반지름)에 가장자리만 밝은 얇은 불 고리를 그린다.
// 판 채움 없음(4차의 갈색 판은 유리 접시처럼 보였다). 0.15초 동안 0.55→1.0으로 퍼지며 꺼진다. age 0→1은 스크립트가 넘긴다.

instance uniform float age = 0.0;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
varying vec2 p;

void vertex() {
	p = VERTEX.xy;
}

void fragment() {
	float d = length(p);
	float ang = atan(p.y, p.x);
	float r = mix(0.55, 1.0, 1.0 - pow(1.0 - age, 2.5));
	float n = texture(noise, vec2(ang * 0.6, age * 0.3)).r;
	float w = 0.025 + 0.03 * n;
	float ring = exp(-pow((d - r - 0.03 * (n - 0.5)) / w, 2.0));
	float broken = smoothstep(0.3, 0.55, texture(noise, vec2(ang * 1.3 + 0.2, 0.7)).r);
	float a = ring * mix(0.55, 1.0, broken) * (1.0 - smoothstep(0.45, 1.0, age));
	vec3 col = mix(vec3(1.0, 0.35, 0.05), vec3(1.0, 0.85, 0.45), ring);
	ALBEDO = col * a * 1.6;
}
