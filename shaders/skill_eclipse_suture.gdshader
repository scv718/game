shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;

instance uniform float moon_age = 0.0;
instance uniform float moon_gold = 0.0;
instance uniform float moon_seam = 0.0;
instance uniform float moon_fade = 1.0;
instance uniform float moon_open = 1.0;
varying vec2 plane;

void vertex() {
	plane = VERTEX.xz;
}

float ray_star(vec2 p) {
	vec2 k = abs(p);
	return 1.0 - smoothstep(0.0, 1.0, (k.x + k.y + 9.0 * sqrt(k.x * k.y)) * 4.7);
}

void fragment() {
	vec2 p = vec2(plane.x, abs(plane.y));
	float rim = length(p) - 1.0;
	float cut = length(p + vec2(0.55, 0.0)) - 0.975;
	float crescent = max(rim, -cut);
	float px = max(0.015, fwidth(rim) * 0.62);
	float reveal = smoothstep(-0.13, 0.12, 0.10 + moon_age * 6.4 - p.y);
	float ink = 1.0 - smoothstep(0.036, 0.096 + px, crescent);
	float body = 1.0 - smoothstep(-px, px, crescent);
	float edge = 1.0 - smoothstep(0.01, 0.065 + px, abs(rim + 0.036));
	float inner = 1.0 - smoothstep(0.0, 0.06 + px, abs(cut - 0.024));
	float light_up = smoothstep(0.075, 0.305, moon_age);
	float reach = smoothstep(-0.14, 0.14, moon_gold * 1.35 - p.y - 0.15);
	float flare = ray_star(p - vec2(-0.213, 0.977));
	float glint = ray_star(p - vec2(1.16, 0.0));
	float filigree = (1.0 - smoothstep(0.021, 0.045 + px, abs(rim - 0.145))) * smoothstep(0.05, 0.24, p.x) * smoothstep(0.06, 0.16, p.y);
	float dusk = exp(-4.3 * abs(crescent));
	vec3 amethyst = vec3(0.27, 0.065, 0.76);
	vec3 frost = vec3(0.62, 0.91, 1.0);
	vec3 amber = vec3(1.0, 0.44, 0.008);
	vec3 pearl = vec3(1.0, 0.96, 0.59);
	vec3 base = mix(amethyst, amber, reach);
	vec3 core = mix(frost, pearl, reach);
	float moving = 1.0 - smoothstep(0.0, 0.20, abs(p.y - fract(0.09 + moon_age * 0.94)));
	vec3 shade = mix(vec3(0.042, 0.018, 0.19), base, 0.28 + 0.44 * light_up);
	shade = mix(shade, core, inner * 0.98 + 0.16 * moving);
	shade = mix(shade, frost, edge * 0.91);
	shade += (0.16 * reach + 0.31 * moon_seam) * vec3(1.0,0.69,0.34);
	float sparks = (flare + glint) * (1.2 + 0.38 * cos(moon_age * 14.0));
	float detail = max(filigree * light_up, sparks);
	float density = ink * (0.78 - 0.32 * body) + body * (edge + light_up * 0.58) + dusk * 0.31;
	vec3 paint = mix(base * 0.84, vec3(0.032, 0.012, 0.088), ink);
	paint = mix(paint, shade, body);
	paint = mix(paint, mix(frost, core, 0.18) + vec3(sparks), detail);
	ALBEDO = mix(vec3(0.19, 0.14, 0.26), paint, moon_open);
	ALPHA = clamp((density + detail) * reveal, 0.0, 1.0) * (0.26 + 0.74 * moon_open) * moon_fade;
}
