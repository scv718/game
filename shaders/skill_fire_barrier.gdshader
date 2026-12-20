shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled, fog_disabled;

uniform sampler2D scene_depth : hint_depth_texture, filter_nearest, repeat_disable;

instance uniform float age = 0.0;
instance uniform float remaining = 3.0;
varying vec2 size_world;
varying vec2 on_screen;
varying float strength;
varying float cycle;

const vec3 COAL = vec3(0.074, 0.009, 0.014);
const vec3 FLAME = vec3(1.0, 0.048, 0.002);
const vec3 AMBER = vec3(1.0, 0.34, 0.009);
const vec3 HOT = vec3(1.0, 0.86, 0.36);

void vertex() {
	vec3 across = MODEL_MATRIX[0].xyz;
	vec3 outward = MODEL_MATRIX[2].xyz;
	size_world = vec2(length(across), length(outward));
	on_screen = (MODELVIEW_MATRIX * vec4(VERTEX, 0.0)).xy;
	strength = smoothstep(0.0, 0.28, remaining);
	cycle = 0.0;
	if (UV2.x > 0.5) {
		vec2 right = vec2(dot(across, INV_VIEW_MATRIX[0].xyz), dot(outward, INV_VIEW_MATRIX[0].xyz));
		right /= size_world * size_world;
		float seed = UV2.y;
		float t = seed * 6.283185 + age * (4.7 + 2.5 * seed);
		float pulse = 0.96 + 0.17 * sin(t) + 0.08 * sin(t * 2.13);
		float ignite = smoothstep(0.0, 0.18, age + 0.055 - abs(VERTEX.x) * 0.048);
		if (UV2.x < 1.5) {
			float spread = clamp(size_world.x * 0.135, 0.24, 1.75);
			VERTEX.xz += right * spread * ((UV.x - 0.5) * (1.12 + seed * 0.44) + 0.14 * sin(t) * UV.y);
			VERTEX.y = 0.025 + VERTEX.y * UV.y * pulse * (0.24 + 0.76 * ignite * strength);
		} else {
			cycle = fract(seed * 4.71 + age * (0.82 + seed * 0.64));
			float side = (UV.x - 0.5) * (0.14 + seed * 0.11) + sin(t) * 0.27 * cycle;
			VERTEX.xz += right * side;
			VERTEX.y = 0.085 + (cycle * VERTEX.y + UV.y * 0.25) * (0.48 + 0.52 * ignite);
		}
		VERTEX.xz = clamp(VERTEX.xz, vec2(-0.5), vec2(0.5));
	}
}

void fragment() {
	// Keep the flames behind soldiers and masonry. Only a broken ground contour
	// remains visible when the gate or a crowd hides the footprint.
	float depth = textureLod(scene_depth, SCREEN_UV, 0.0).r;
	vec4 surface = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	float gap = surface.z / surface.w - VERTEX.z;
	bool covered = gap > 0.015;
	if (covered && UV2.x > 0.5) {
		discard;
	}
	vec3 color;
	float alpha;
	if (UV2.x < 0.5) {
		vec2 p = (UV - 0.5) * size_world;
		vec2 inside = 0.5 * size_world - abs(p);
		float edge = min(inside.x, inside.y);
		float s = sin(4.3 * p.x + 1.75 * age) + 0.56 * sin(8.7 * p.x - 2.7 * age);
		float aa = clamp(fwidth(edge), 0.034, 0.24);
		float rim = 0.96 + 0.22 * cos(p.x * 2.6 - 1.3 * age + p.y) + 0.11 * s;
		float lip = 1.0 - smoothstep(0.025, 0.10 * rim + aa, edge);
		float border = 1.0 - smoothstep(0.09, 0.31 + 0.12 * rim, edge);
		float seam = 1.0 - smoothstep(0.016, 0.15, abs(p.y + 0.13 * s));
		float fire = 1.0 - smoothstep(0.0, 0.58, abs(UV.y - 0.5) + s * 0.079);
		float corner = 1.0 - smoothstep(0.18, 0.61, max(inside.x, inside.y));
		float flow = sin(10.0 * p.y + 1.92 * s - 3.26 * age);
		float streak = sin(5.7 * p.x + 1.62 * flow - 4.2 * age) * cos(2.37 * p.y + 1.74 * age + s);
		float glow = smoothstep(-0.16, 0.74, streak + 0.14 * s);
		float heat = clamp((0.56 + 0.26 * flow) * fire + 0.44 * glow + 0.22 * border, 0.0, 1.0);
		float ember = max(lip * (0.21 + 0.74 * glow), 0.48 * glow * smoothstep(0.26, 0.87, flow));
		color = mix(COAL, FLAME, heat);
		color = mix(color, AMBER, max(seam * 0.72, ember));
		color = mix(color, HOT, lip * (0.08 + 0.79 * corner));
		alpha = max(0.41 + heat * 0.48, max(lip * clamp(rim, 0.67, 1.0), 0.76 * seam));
		color *= 0.58 + 0.42 * strength;
		if (covered) {
			float side = inside.x < inside.y ? p.y : p.x;
			float dash = smoothstep(-0.48, 0.04, cos(side * 6.283185));
			float cap = 1.0 - smoothstep(0.51, 0.87, max(inside.x, inside.y));
			float line = 1.0 - smoothstep(0.05, 0.095 + aa, edge);
			float far_cover = smoothstep(4.0, 14.0, gap);
			float signal = max(cap, dash * 0.63);
			color = mix(FLAME, AMBER, 0.32 + 0.55 * line);
			color = mix(color, HOT, cap * line * 0.79);
			alpha = (line * signal * 0.88 + border * 0.08) * mix(0.13, 1.0, far_cover);
			// Three small embers identify the strip when deep behind a tower.
			vec2 mark = on_screen / clamp(min(size_world.x, size_world.y) * 0.31, 0.2, 1.0);
			float col = clamp(round(mark.x / 0.69), -1.0, 1.0);
			float tilt = 0.10 * sin(age * 6.0 + col * 1.9);
			float y = mark.y + abs(col) * 0.18 - tilt;
			float diamond = abs(mark.x - col * 0.69 - y * 0.22) * 1.95 + abs(y) * (1.17 + 0.68 * abs(col));
			float spark = (1.0 - smoothstep(0.70, 1.00, diamond)) * far_cover * strength;
			color = mix(color, mix(HOT, FLAME, smoothstep(0.15, 0.77, diamond)), spark);
			alpha = max(alpha, 0.89 * spark) * (0.60 + 0.40 * strength);
		}
	} else if (UV2.x < 1.5) {
		float t = UV2.y * 6.283185 + age * (4.7 + 2.5 * UV2.y);
		float h = UV.y;
		float curl = sin(7.6 * h - t) * h * 0.51 + sin(12.3 * h - t * 1.89) * h * 0.28;
		float x = 2.0 * UV.x - 1.0;
		float w = abs(x + curl) + h * (0.70 + 0.27 * h);
		float edge = w + 0.135 * sin(1.34 * t + 6.4 * x - 7.1 * h);
		float outline = 1.0 - smoothstep(0.78, 0.98, edge);
		float inner = 1.0 - smoothstep(0.40, 0.74, abs(x + 0.78 * curl) + 0.96 * h);
		float center = 1.0 - smoothstep(0.16, 0.52, abs(x + 0.66 * curl) + 0.99 * h);
		float base = smoothstep(0.0, 0.16, h + 0.07 * sin(4.0 * x + t) - 0.04 * x * x);
		color = mix(FLAME, AMBER, 0.99 * inner);
		color = mix(color, HOT, center);
		alpha = max(0.86 * outline, center) * (1.0 - smoothstep(0.82, 1.0, h)) * base * strength;
	} else {
		float diamond = abs(UV.x - 0.5) + abs(UV.y - 0.5);
		color = mix(HOT, FLAME, cycle * cycle);
		alpha = (1.0 - smoothstep(0.31, 0.54, diamond)) * sin(cycle * 3.14159) * strength;
	}
	ALBEDO = color;
	ALPHA = alpha;
}
