shader_type spatial;
render_mode unshaded, cull_disabled;

uniform bool night = false;
uniform vec2 launch_position = vec2(-9.412, -10.82);
varying vec2 lake;

void vertex() {
	lake = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	VERTEX.y += 0.014 * sin(dot(lake, vec2(0.94, 2.1)) + TIME * 1.53)
		+ 0.009 * sin(dot(lake, vec2(0.38, -2.47)) - TIME * 1.18);
}

float hash(vec2 p) {
	vec3 h = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	h += dot(h, h.yzx + 33.33);
	return fract((h.x + h.y) * h.z);
}

float wave(vec2 p) {
	vec2 f = fract(p);
	vec2 i = floor(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x),
		mix(hash(i + vec2(0, 1)), hash(i + 1.0), f.x), f.y);
}

float wake(vec2 p, vec2 radii, float crest) {
	float radius = length(p / radii);
	return (1.0 - smoothstep(0.0, 0.055, abs(radius - 1.0 - crest * 0.124)))
		+ 0.6 * (1.0 - smoothstep(0.0, 0.035, abs(radius - 1.24 - crest * 0.125)));
}

void fragment() {
	float t = TIME;
	vec2 p = lake;
	float far = smoothstep(2.0, 29.0, -p.y);
	float body = wave(p * vec2(0.46, 0.83) + vec2(t * 0.073, t * -0.095));
	vec2 ripple = vec2(p.x * 1.37 - 0.39 * t, (p.y + body * 0.173) * 7.5 + t * 0.52);
	float crest = wave(ripple) * 0.68 + wave(ripple * 1.65 + vec2(0.54, -1.06) * t) * 0.32;
	vec3 water = night ? mix(vec3(0.009, 0.056, 0.118), vec3(0.069, 0.137, 0.226), far)
		: mix(vec3(0.037, 0.435, 0.467), vec3(0.25, 0.554, 0.763), far);
	water *= 0.75 + 0.21 * body + 0.33 * crest;

	// The quay, moored rowing boat and launch darken the water next to their hulls.
	vec2 hull = mat2(vec2(0.962, 0.272), vec2(-0.272, 0.962)) * (p - launch_position);
	vec2 skiff = mat2(vec2(0.832, -0.555), vec2(0.555, 0.832)) * (p - vec2(-4.714, 0.515));
	float shade = min(length(hull / vec2(2.36, 0.906)), length(skiff / vec2(1.67, 0.65)));
	shade = min(shade, length(max(vec2(-2.75, -2.09) - p, vec2(0))) * 1.4 + 0.37);
	water *= 0.49 + 0.51 * smoothstep(0.614, 1.47, shade + crest * 0.14);

	// Intersect the reflected view ray with the sail's vertical plane. A second camera
	// is unnecessary for this narrow strip of water and its moving reflections.
	vec2 ray = p - CAMERA_POSITION_WORLD.xz;
	vec2 local_ray = mat2(vec2(0.962, 0.272), vec2(-0.272, 0.962)) * ray;
	float distance_to_sail = -hull.y / min(-0.03, local_ray.y);
	if (distance_to_sail > 0.0 && distance_to_sail < 1.82) {
		vec2 hit = vec2(hull.x + distance_to_sail * local_ray.x,
			(CAMERA_POSITION_WORLD.y + 0.328) * distance_to_sail) / 1.012;
		hit += vec2(crest - 0.51, body * 0.216 + crest - 0.611) * (0.46 + hit.y * 0.42);
		float outline = max(0.0, smoothstep(2.1, 2.17, abs(hit.x)));
		float height = 0.44 + 0.085 * hit.x * hit.x;
		float keel = (1.0 - outline) * (1.0 - smoothstep(height, height + 0.088, hit.y));
		float left = abs(hit.x + 0.282);
		float sail = (1.0 - smoothstep(3.42, 3.55, hit.y + left * 1.133)) * smoothstep(0.95, 1.047, hit.y);
		float mast = (1.0 - smoothstep(0.048, 0.102, left)) * (1.0 - smoothstep(3.72, 3.814, hit.y));
		water *= 1.0 - 0.62 * max(keel, mast);
		vec3 sail_color = hit.x > -0.28 ? vec3(0.95, 0.75, 0.47) : vec3(0.11, 0.39, 0.52);
		water = mix(water, sail_color * (night ? 0.174 : 0.874), 0.448 * sail * (1.0 - mast));
	}
	float tower = p.x - 2.96 + (9.83 - p.y) * 0.487 + 1.57 * (crest - 0.55);
	float bank = smoothstep(11.0, 23.72, -p.y + 0.99 * body);
	water *= 1.0 - bank * (0.114 + (1.0 - smoothstep(2.1, 4.51, abs(tower))) * 0.318);

	// Broken light, angled across the lake toward the shore.
	float sunpath = p.x - (0.467 * (p.y - 9.83) + 2.96) + 1.58 * (crest - 0.5);
	float trail = exp(-abs(sunpath) * 0.69);
	float tiny = smoothstep(0.707, 0.806, crest);
	float spark = smoothstep(0.813, 0.921, crest);
	float edge = wake(hull, vec2(2.287, 0.789), crest) + wake(skiff, vec2(1.614, 0.573), crest);
	vec3 foam = night ? vec3(0.214, 0.506, 0.771) : vec3(1.21, 1.42, 1.24);
	water += foam * (edge * smoothstep(0.292, 0.684, crest) * 0.45 + 0.141 * tiny + 0.592 * spark);
	water += foam * trail * (0.078 + 0.49 * tiny + 1.66 * spark);
	if (night) {
		float glow = exp(-abs(p.x + 2.566 + 0.48 * crest) * 4.28) * exp(-abs(p.y + 1.926) * 0.761);
		float shimmer = (exp(-4.21 * abs(tower)) + exp(-4.5 * abs(tower - 2.91))
			+ exp(-3.92 * abs(tower + 2.775))) * bank;
		water += vec3(1.51, 0.637, 0.16) * (glow + 0.322 * shimmer) * (0.35 + 1.71 * tiny);
	}
	ALBEDO = water;
}
