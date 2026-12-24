shader_type spatial;
// 라이트닝 체인의 번개·터짐·불꽃(카메라를 보는 판, MultiMesh 한 번에 그림). 그림은 assets/vfx/chain/bolts.png.
// R=굵은 줄기, B=잔가지, G=겉빛, A=번개가 닿는 순서. heat 1(흰 심지+푸른 겉빛) → 0(보라 실로 식고 끊어짐).
// INSTANCE_CUSTOM = 칸, heat, 뻗은 정도, 밝기 / COLOR = 휘어짐, 씨앗, 겉빛 세기, 위아래 뒤집기
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled, blend_premul_alpha;

uniform sampler2D atlas : filter_linear_mipmap, repeat_disable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
varying flat vec4 k;
varying flat vec4 q;

void vertex() {
	k = INSTANCE_CUSTOM;
	q = COLOR;
	VERTEX.y += q.x * 4.0 * UV.x * (1.0 - UV.x);
}

vec2 cell_uv(float id, vec2 uv) {
	uv.y = mix(uv.y, 1.0 - uv.y, q.w);
	if (id < 4.0) return vec2(uv.x, (id + uv.y) / 16.0);                                                  // 긴 줄기
	if (id < 20.0) return vec2((mod(id, 4.0) + uv.x) / 4.0, (4.0 + floor((id - 4.0) / 4.0) + uv.y) / 16.0); // 짧은 줄기
	return vec2((mod(id, 4.0) + uv.x) / 4.0, 0.5 + (floor((id - 20.0) / 4.0) + uv.y) / 8.0);                // 터짐·몸 감김
}

void fragment() {
	float id = floor(k.x + 0.5);
	float h = k.y;
	float core;
	float halo;
	float glow;
	if (id < -1.5) {            // 튀는 불꽃: 머리가 굵고 꼬리가 가는 선
		float y = abs(UV.y - 0.5) * 2.0;
		float body = UV.x * (1.0 - smoothstep(0.86, 1.0, UV.x));
		core = 1.0 - smoothstep(0.12, 0.42, y / max(body, 0.02));
		halo = body * exp(-y * y * 5.0);
		glow = halo * 0.6;
	} else if (id < -0.5) {     // 맞는 순간의 불덩이: 가장자리가 들쭉날쭉한 빛
		vec2 p = UV * 2.0 - 1.0;
		float a = atan(p.y, p.x) / 6.2831853;
		float n = texture(noise, vec2(a * 2.0 + q.y, q.y * 1.7)).r * 0.6 + texture(noise, vec2(a * 5.0 - q.y, 0.3)).g * 0.4;
		float d = length(p);
		float r = d * mix(0.6, 1.9, n);
		core = 1.0 - smoothstep(0.16, 0.42, r);
		halo = exp(-r * r * 7.0);
		glow = exp(-d * d * 4.5) * (1.0 - smoothstep(0.7, 1.0, d));
	} else {
		vec4 s = texture(atlas, cell_uv(id, UV));
		float n = texture(noise, UV * vec2(1.3, 0.6) + vec2(q.y, q.y * 3.1)).r;
		float shown = 1.0 - smoothstep(k.z - 0.07, k.z, s.a);
		float lo = mix(0.52, 0.2, h) + (n - 0.5) * 0.12;
		float torn = smoothstep(0.32, 0.5, n + h * 1.3);   // 식으면 군데군데 끊어진다
		float trunk = smoothstep(lo, lo + 0.17, s.r) * torn;
		float twig = smoothstep(lo + 0.12, lo + 0.34, s.b) * smoothstep(0.02, 0.4, h);
		core = max(trunk, twig * 0.85) * shown;
		halo = max(s.r, s.b * 0.75) * shown * mix(torn, 1.0, h);
		glow = s.g * mix(shown, 1.0, 0.25);
	}
	float hot = smoothstep(0.25, 0.8, h);
	vec3 c_core = mix(vec3(0.42, 0.17, 1.0), vec3(1.0, 0.98, 1.0) * 1.7, hot);
	vec3 c_halo = mix(vec3(0.20, 0.05, 0.75), vec3(0.12, 0.45, 1.0) * 1.6, smoothstep(0.3, 0.8, h));
	vec3 c_glow = mix(vec3(0.16, 0.03, 0.55), vec3(0.22, 0.20, 1.0) * 0.95, h);
	vec3 col = c_core * core + c_halo * halo * (1.0 - core * 0.8) + c_glow * glow * q.z;
	float cover = clamp(core * 0.95 + halo * 0.5 + glow * 0.18 * q.z, 0.0, 1.0);
	ALBEDO = col * k.w;
	ALPHA = cover * min(k.w, 1.0);
}
