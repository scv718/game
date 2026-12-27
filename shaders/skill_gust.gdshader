shader_type spatial;
// 한 번에 미는 바람. 최초의 가는 흐름이 각도를 잡고 공기와 잎이 그 안에서 말려 나간다.
render_mode unshaded, skip_vertex_transform, depth_draw_never, cull_disabled, fog_disabled, blend_mix;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
instance uniform float radius = 7.0;
instance uniform float half_arc = 0.611;
instance uniform float age = 0.0;
varying flat float part;
varying flat float seed;
varying flat float away;

vec3 ray(float angle) {
	return vec3(sin(angle), 0.0, cos(angle));
}

void vertex() {
	part = VERTEX.z;
	away = smoothstep(0.36, 0.72, -MODELVIEW_MATRIX[2].z);
	seed = fract((part + 0.73) * 0.618034);
	float u = UV.x * 2.0 - 1.0;
	float v = UV.y;
	float roll = 1.0 - pow(1.0 - min(age * 2.42, 1.0), 2.15);
	float r = radius * (0.46 + 0.54 * roll);
	vec3 p;
	float bias;
	if (part > 30.5) {
		// 양옆의 끝은 부채꼴 접선에서 뒤쪽으로 말린다. 카메라를 돌려도 폭과 굽는 방향을 따라갈 수 있게 한다.
		float side = part > 31.5 ? 1.0 : -1.0;
		vec3 d = ray(side * half_arc * 0.96);
		vec2 outwards = normalize((MODELVIEW_MATRIX * vec4(d, 0.0)).xy);
		vec2 across = vec2(-outwards.y, outwards.x) * side;
		float left = 1.0 - step(0.0, side);
		float phase = mix(-0.47, -0.15, left) + UV.x * mix(1.85 + 0.25 * roll, 2.55 + 1.9 * roll, left) + age * (0.90 + 1.5 * left);
		phase += UV.x * sin(age * 4.0 + seed * 6.0) * 0.55;
		float curl = (1.0 - 0.55 * UV.x) * (0.95 + 0.52 * roll) * (0.74 + 0.32 * left);
		float width = (v - 0.5) * mix(0.45 + left * 0.09, 0.08, UV.x);
		vec2 arch = outwards * cos(phase) + across * sin(phase);
		p = d * (r - 0.90 - left * (1.16 - roll)) + vec3(0.0, 0.38 + 0.46 * roll + (0.82 + 0.78 * roll) * left, 0.0);
		vec3 end_view = (MODELVIEW_MATRIX * vec4(p, 1.0)).xyz;
		end_view.xy += arch * (curl + width) - outwards * UV.x * (3.95 - 3.31 * left + 0.7 * sin(5.0 * age + left));
		end_view.z += 5.2 - 1.35 * away;
		VERTEX = end_view;
	} else if (part < 7.0 || part > 12.0) {
		bool leaf = part > 12.0;
		float a = leaf ? ((part - 13.0) / 17.0) * 2.0 - 1.0 : (part - 3.0) / 3.0;
		float drift = sin(age * 11.0 + part * 1.78);
		float dist = r * (0.63 + 0.38 * seed) + max(age - 0.32, 0.0) * (1.5 + 2.4 * seed);
		float lift = leaf ? 0.22 + (0.38 + 1.1 * seed) * sin(PI * age) + 0.2 * drift : 0.24;
		p = ray(a * half_arc * (0.74 + 0.42 * roll) + 0.054 * drift) * dist;
		p.y = lift;
		vec3 view_p = (MODELVIEW_MATRIX * vec4(p,1.0)).xyz;
		float spin = seed * 7.0 + (leaf ? age * (7.0 + seed * 8.0) : 0.0);
		vec2 corner = UV * 2.0 - 1.0;
		corner *= leaf ? vec2(0.38 + 0.26 * seed, 0.13 + 0.14 * abs(drift)) : vec2(1.42, 0.79);
		view_p.xy += mat2(vec2(cos(spin), sin(spin)), vec2(-sin(spin), cos(spin))) * corner;
		VERTEX = view_p + vec3(0.0, 0.0, leaf ? 4.65 : 2.7);
	} else {
		if (part < 12.0) {
			// 최초 피해와 동시에 반경을 짚고, 가느다란 꼬리는 앞면으로 모여든다.
			float lane = (part - 9.0) * 0.48;
			float theta = half_arc * lane + 0.115 * sin(UV.x * 4.2 + age * 5.7 + part) * sin(PI * UV.x);
			float at = radius * (0.97 + 0.03 * roll);
			float dist = mix(1.20 + age * 6.5, at, UV.x);
			p = ray(theta) * dist;
			p.y = 1.65 - UV.x * 0.84 + 0.45 * sin(3.8 * UV.x + part + 3.0 * age);
			p += vec3(cos(theta), 0.64, -sin(theta)) * (v - 0.5) * 0.5;
			bias = 4.4 - 1.4 * away;
		} else {
			// 활꼴의 단면은 아래에서 앞으로 솟은 뒤 등 쪽으로 감긴다.
			float theta = u * half_arc;
			float twist = -1.38 + 4.45 * v + 0.21 * sin(u * 4.0 + age * 6.0) + 0.17 * u;
			float curl = 0.85 + 0.18 * (1.0 - u*u) + 0.13 * sin(6.5 * u + 7.0 * age);
			p = ray(theta) * (r - (1.0 - cos(twist)) * curl * 1.32);
			p.y = 0.22 + (1.0 + sin(twist)) * curl * (1.13 + 0.39 * roll);
			bias = 5.15 - 2.15 * away * (1.0 - smoothstep(0.2, 0.7, abs(u)));
		}
		// 화면 위치는 그대로 두고 얇은 바람결이 가까운 병사의 몸속에서 끊기는 것만 줄인다.
		VERTEX = (MODELVIEW_MATRIX * vec4(p, 1.0)).xyz + vec3(0.0, 0.0, bias);
	}
}

void fragment() {
	vec2 st = UV * 2.0 - 1.0;
	float a = 0.0;
	vec3 rgb = vec3(0.0);
	if (part < 7.0) {
		float grain = texture(noise, UV * 0.83 + vec2(seed, -age * 0.52)).r;
		rgb = vec3(0.51, 0.36, 0.17);
		a = (1.0 - smoothstep(0.1, 1.0, length(st))) * grain * 0.86 * (1.0 - smoothstep(0.28, 0.87, age));
	} else if (part < 12.0) {
		float line = (1.0 - smoothstep(0.05, 1.0, abs(st.y))) * sin(PI * UV.x);
		rgb = mix(vec3(0.09, 0.70, 0.50), vec3(0.86, 1.0, 0.81), line);
		a = line * (1.0 - smoothstep(0.13, 0.50, age)) * 0.78;
	} else if (part < 13.0) {
		float u = st.x;
		float speck = texture(noise, vec2(UV.x * 1.4, UV.y - age * 0.86)).r;
		float v = UV.y + 0.060 * sin(u * 4.6 + 5.2 * age) + 0.072 * (speck - 0.5);
		float wind = 1.0 - smoothstep(0.020, 0.145, abs(v - 0.34));
		float edge = 1.0 - smoothstep(0.012, 0.057, abs(v - 0.35));
		float eddy = 1.0 - smoothstep(0.0, 0.062, abs(v - 0.72 - u * 0.08));
		float width = 1.0 - smoothstep(0.87, 1.0, abs(u));
		float gloss = max(edge, eddy * 0.84);
		float breath = smoothstep(0.03, 0.30, v) * (1.0 - smoothstep(0.36, 0.94, v));
		rgb = mix(vec3(0.008, 0.26, 0.20), vec3(0.087, 0.72, 0.50), wind);
		rgb = mix(rgb, vec3(0.83, 1.0, 0.86), gloss);
		a = 0.245 * breath + wind * 0.45 + gloss * (0.15 + 0.54 * speck);
		a *= 1.0 - 0.84 * away * (1.0 - smoothstep(0.18, 0.62, abs(u)));
		a *= width * (1.0 - smoothstep(0.36, 0.8, age + 0.28 * (0.5 - speck)));
	} else if (part > 30.5) {
		float curl = 1.0 - smoothstep(0.10, 0.98, abs(st.y));
		rgb = mix(vec3(0.02, 0.62, 0.46), vec3(0.88, 1.0, 0.80), curl);
		a = curl * (1.0 - smoothstep(0.57, 1.0, UV.x)) * (1.0 - smoothstep(0.12 + seed * 0.24, 0.67, age)) * mix(0.85, 0.60, step(31.5, part));
	} else {
		float blade = abs(st.y - 0.18 * (1.0 - st.x * st.x)) + 0.92 * abs(st.x);
		a = (1.0 - smoothstep(0.56, 1.0, blade)) * (1.0 - smoothstep(0.45 + 0.2 * seed, 0.99, age));
		rgb = mix(vec3(0.20, 0.51, 0.045), vec3(0.94, 0.84, 0.20), seed);
		rgb *= 1.0 - 0.50 * step(st.y, 0.07);
	}
	ALBEDO = rgb;
	ALPHA = clamp(a, 0.0, 1.0);
}
