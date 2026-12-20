shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;

// 세 층의 얇은 연무. 전술 시간이 멈추면 소용돌이와 가장자리도 멈춘다.
instance uniform float haze_age = 0.0;
instance uniform float haze_left = 2.5;
instance uniform float layer = 0.0;

float grain(vec2 p) {
	vec3 q = fract(p.xyx * vec3(0.1031, 0.11369, 0.13787));
	q += dot(q, q.yzx + 19.19);
	return fract((q.x + q.y) * q.z);
}

float cloud(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(grain(cell), grain(cell + vec2(1., 0.)), f.x),
		mix(grain(cell + vec2(0., 1.)), grain(cell + 1.0), f.x), f.y);
}

void vertex() {
	vec2 q = UV * 2.0 - 1.0;
	float r = length(q);
	if (layer < 3.0) {
		float flow = sin(7.6 * q.x + 1.8 * haze_age + layer) * cos(5.4 * q.y - 2.6 * haze_age);
		VERTEX.y += layer * (0.24 + 0.085 * flow) * (1.0 - smoothstep(0.68, 1.0, r));
	} else {
		float t = haze_age * 3.1 + layer * 2.74;
		VERTEX.z -= (0.21 + 0.13 * sin(t + q.x)) * sin(t + layer);
		VERTEX.x += sin(t * 0.77 + q.y) * 0.15;
	}
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	if (r > 1.0) { discard; }
	float t = haze_age * (0.82 + 0.065 * layer);
	float squash = 1.0 - smoothstep(0.0, 0.36, haze_left);
	float a = 0.20 * layer + t * (0.62 - 0.42 * r) + 0.18 * sin(4.0 * r - t);
	vec2 q = mat2(vec2(cos(a), -sin(a)), vec2(sin(a), cos(a))) * p;
	float roll = cloud(q * 3.15 + vec2(t * 0.54, -t * 0.3) + layer * 0.36);
	vec2 eddy = q * 6.4 + vec2(roll, -roll) + vec2(t * 0.55, 0.17 * layer);
	float wisp = cloud(eddy) * 0.72 + 0.28 * cloud(eddy * 2.1 - t * 0.3);
	float body = clamp(0.65 * wisp + 0.65 * roll, 0.0, 1.0);
	float patch = smoothstep(0.34 + 0.21 * squash, 0.89, body);
	float wide = smoothstep(0.0, 0.19, haze_age);
	float radial = 1.0 - smoothstep(0.67 + 0.20 * roll - 0.09 * layer, 1.0, r);
	float low = (1.0 - smoothstep(0.5, 1.0, layer));
	float opacity = (0.21 * low + 0.475 * patch) * radial * (1.0 - 0.22 * layer);
	opacity *= 1.0 - smoothstep(0.24 + 0.76 * wide, 0.53 + 0.76 * wide, r);
	vec3 smoke = mix(vec3(0.046, 0.088, 0.139), vec3(0.50, 0.68, 0.79), patch);
	float lip = low * (1.0 - smoothstep(0.009, 0.049, abs(r - 0.962)));
	smoke = mix(smoke, vec3(0.65, 0.91, 0.98), lip);
	opacity += lip * (0.16 + 0.61 * roll) * smoothstep(0.0, 0.23, haze_left);
	if (layer > 2.5) {
		float fluff = 1.0 - smoothstep(0.23, 0.99, r + 0.32 * (0.59 - body));
		float crest = smoothstep(0.15, 1.0, 0.58 * roll + 0.63 * wisp - 0.29 * p.y);
		smoke = mix(vec3(0.068, 0.144, 0.217), vec3(0.66, 0.82, 0.93), crest);
		opacity = (0.27 + 0.52 * crest) * fluff * smoothstep(0.0, 0.14, haze_age);
	}
	ALBEDO = smoke;
	ALPHA = clamp(opacity, 0.0, 0.94) * smoothstep(-0.26, 0.10, haze_left);
}
