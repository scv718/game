shader_type spatial;
// 2026-12-25 관통 화살이 지나간 줄. 띠(UV.x 발사 0 → 사거리 끝 1) 하나를 처음부터 깔아 두고, 화살이 그 자리를 지난 뒤 흐른 시간(age)만으로 그린다.
// 지나는 순간 굵고 흰 줄 → 바늘처럼 가늘어지는 금빛 실 → 옆으로 풀어지는 결.
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, blend_premul_alpha, world_vertex_coords;

uniform sampler2D streak : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 c_body : source_color = vec4(1.0, 0.64, 0.16, 1.0);
uniform vec4 c_hot : source_color = vec4(1.0, 0.97, 0.84, 1.0);
uniform bool on_ground = false;       // 바닥: 스쳐 간 빛과 흙 긁힘
instance uniform float now = 0.0;
instance uniform float travel = 1.0;  // 끝까지 날아가는 시간(초)
instance uniform float span = 30.0;   // 길이(m)
instance uniform vec3 bend = vec3(0.0);  // 쇠뇌 끝과 실제 관통선의 어긋남: 처음 몇 m에서 이어 준다
instance uniform float join = 3.0;
varying float straight;
instance uniform float seed = 0.0;

void vertex() {
	straight = smoothstep(0.0, join, UV.x * span);
	VERTEX += bend * (1.0 - straight);
}

void fragment() {
	float age = now - UV.x * travel;
	float v = (UV.y - 0.5) * 2.0;
	float on = mix(1.0, straight * straight, smoothstep(0.06, 0.2, age));   // 휘어 이은 앞부분은 먼저 사라진다
	on *= step(0.0, age) * smoothstep(0.0, 0.8, UV.x * span) * smoothstep(1.0, 0.9, UV.x);
	vec2 uv = vec2(UV.x * span * 0.045 + seed, 0.0);
	if (on_ground) {
		float glow = exp(-v * v * 5.0) * smoothstep(0.0, 0.06, age) * exp(-age * 9.0) * 0.22;
		vec4 g = texture(streak, uv * vec2(1.6, 1.0) + vec2(0.0, v * 0.12 + seed));
		float keep = smoothstep(age * 0.9 - 0.12, age * 0.9 + 0.1, g.b);
		float groove = smoothstep(0.55, 0.15, abs(v) + (0.5 - g.r) * 0.45) * smoothstep(0.15, 0.6, g.r + g.g) * keep;
		ALBEDO = (c_body.rgb * glow + vec3(0.36, 0.28, 0.17) * groove * 0.25) * on;
		ALPHA = clamp(groove * 0.5 * on, 0.0, 1.0);
	} else {
		float tip = smoothstep(0.0, 0.05, age);   // 화살촉 쪽은 바늘처럼 모인다
		float w = mix(0.24, 0.06, smoothstep(0.02, 0.26, age)) * mix(0.15, 1.0, tip);
		float line = exp(-pow(v / w, 2.0)) * exp(-age * 2.7);
		float halo = exp(-pow(v / mix(0.08, 0.5, tip), 2.0)) * exp(-age * 9.0);
		float loose = 0.22 + age * 1.5;       // 실이 풀리며 옆으로 벌어진다
		vec4 t = texture(streak, uv + vec2(-now * 0.06, v / loose * 0.16 + seed));
		float keep = smoothstep(age * 1.7 - 0.1, age * 1.7 + 0.12, t.b);
		float hair = t.g * keep * smoothstep(1.0, 0.3, abs(v) / min(loose, 0.95)) * exp(-age * 1.9);
		ALBEDO = (c_hot.rgb * (line * 1.7 + hair * 0.8) + c_body.rgb * (halo * 0.95 + hair * 0.8 + line * 0.5)) * on;
		ALPHA = clamp((line * 0.8 + halo * 0.12 + hair * 0.2) * on, 0.0, 1.0);
	}
}
