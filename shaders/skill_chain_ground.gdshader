shader_type spatial;
// 라이트닝 체인이 바닥에 남기는 것: 비친 빛, 번개 모양으로 달아올랐다 식는 금, 그을음. 그림은 assets/vfx/chain/ground.png.
// INSTANCE_CUSTOM = 칸(-1은 비친 빛만), 금의 열, 그을음, 비친 빛 / COLOR.r = 드러난 정도, COLOR.g = 씨앗
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled, blend_premul_alpha;

uniform sampler2D atlas : filter_linear_mipmap, repeat_disable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
varying flat vec4 k;
varying flat vec4 q;

void vertex() {
	k = INSTANCE_CUSTOM;
	q = COLOR;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float n = texture(noise, UV * 0.7 + vec2(q.g)).r;
	float d = length(p) * mix(0.75, 1.25, n);
	float light = exp(-d * d * 4.0) * (1.0 - smoothstep(0.75, 1.0, length(p))) * k.w;
	vec3 col = mix(vec3(0.20, 0.09, 0.62), vec3(0.34, 0.42, 1.0), light) * light;
	float cover = 0.0;
	if (k.x > -0.5) {
		vec4 s = texture(atlas, (vec2(mod(k.x, 2.0), floor(k.x / 2.0)) + UV) * 0.5);
		float shown = 1.0 - smoothstep(q.r - 0.1, q.r, s.b);
		float vein = smoothstep(mix(0.45, 0.16, k.y), mix(0.7, 0.4, k.y), s.r) * shown;
		float soot = clamp(max(s.a * 2.2, smoothstep(0.12, 0.4, s.r) * 0.9 * shown), 0.0, 1.0) * k.z * smoothstep(1.0 - k.z, 1.3 - k.z, n + s.a * 0.7 + s.r * 0.5);
		cover = soot * 0.88;
		col = col * (1.0 - cover) + vec3(0.016, 0.011, 0.022) * cover;
		col += (mix(vec3(0.42, 0.13, 1.0), vec3(0.75, 0.85, 1.0) * 1.8, smoothstep(0.45, 1.0, k.y)) * vein + vec3(0.18, 0.05, 0.6) * s.r) * smoothstep(0.08, 0.3, k.y) * shown;
	}
	ALBEDO = col;
	ALPHA = cover;
}
