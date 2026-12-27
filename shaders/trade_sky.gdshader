shader_type sky;

// The plazas are viewed low across the skyline. Keep the gradient in the visible band.
uniform bool night = false;
uniform vec2 moon_at = vec2(0.342, 0.19);
uniform vec3 sky_color : source_color = vec3(0.43, 0.72, 0.92);

float random_corner(vec2 xy) {
	vec3 p = fract(xy.xyx * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float haze(vec2 p) {
	vec2 cell = floor(p);
	vec2 a = fract(p);
	vec2 s = a * a * (3.0 - 2.0 * a);
	float low = mix(random_corner(cell), random_corner(cell + vec2(1,0)), s.x);
	float high = mix(random_corner(cell + vec2(0,1)), random_corner(cell + 1.0), s.x);
	return mix(low, high, s.y);
}

void sky() {
	float elevation = max(0.0, EYEDIR.y);
	vec2 xy = EYEDIR.xy / max(0.2, -EYEDIR.z);
	float high = smoothstep(-0.018, 0.241, elevation);
	vec3 color;
	if (night) {
		color = mix(vec3(0.082, 0.108, 0.211), vec3(0.015, 0.021, 0.077), high);
		vec2 cell = floor(xy * 48.0);
		vec2 r = vec2(random_corner(cell + 5.3), random_corner(cell + 1.6));
		float size = mix(0.024, 0.065, r.x);
		float star = 1.0 - smoothstep(0.005, size, length(fract(xy * 48.0) - r * 0.74 - 0.13));
		color += vec3(1.36, 1.62, 2.02) * star * step(0.74, random_corner(cell)) * smoothstep(0.05, 0.16, elevation);
		vec2 moon = xy - moon_at;
		float lit = (1.0 - smoothstep(0.018, 0.019, length(moon))) * smoothstep(0.016, 0.017, length(moon - vec2(0.008, 0.006)));
		color += vec3(1.35, 1.62, 1.95) * (lit + 0.11 * exp(-48.0 * length(moon)));
	} else {
		color = mix(vec3(0.944, 0.945, 0.903), sky_color * 0.84, high);
		vec2 uv = xy * vec2(6.3, 17.0) + vec2(3.1, 0.1);
		float clouds = haze(uv) * 0.60 + haze(uv * 2.4) * 0.27 + haze(uv * 6.2) * 0.13;
		color = mix(color, vec3(1.14, 1.14, 1.02), 0.84 * smoothstep(0.56, 0.704, clouds));
	}
	COLOR = color;
}
