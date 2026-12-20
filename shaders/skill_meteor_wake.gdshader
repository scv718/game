shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;

instance uniform float phase = 0.0;
varying vec2 plane;

void vertex() {
	plane = vec2(-VERTEX.x, VERTEX.y);
}

void fragment() {
	float x = plane.x;
	float y = plane.y;
	float u = max(0.0, x);
	float f = u * 4.45 - phase * 22.0;
	float drift = (sin(f * 0.84) * 0.075 + sin(f * 1.64 + 0.72) * 0.035) * u;
	float curl = y + drift;
	float ripple = sin(curl * 8.6 + 0.5 * cos(f) + u * 0.54) * sin(f * 0.45 + curl * 2.4);
	float t = u / 4.85;
	float w = 1.07 + 0.16 * sin(u * 2.2) - 0.88 * t;
	float cut = abs(curl) + (0.09 + 0.2 * t) * ripple + 0.042 * sin(2.4 * f + y * 3.0);
	float bow = length(vec2(min(0.0, x) * 0.89, y)) - 1.04;
	float outer = max(bow, cut - w);
	outer = max(outer, (x - 3.61) * 0.63 + 0.48 * sin(7.5 * curl + f * 0.29) + ripple * 0.21);
	float inner = max(bow, cut - 0.98 + t * 1.36);
	inner = max(inner, (x - 2.12) * 0.65 + sin(6.0 * curl + f * 0.19) * 0.32);
	float ink = 1.0 - smoothstep(-0.12, 0.055, outer);
	float core = 1.0 - smoothstep(-0.32, 0.025, inner);
	float halo = max(0.0, 1.0 - dot(vec2((x - 0.91) * 0.39, y * 0.55), vec2((x - 0.91) * 0.39, y * 0.55)));
	float fire = ink * (1.0 - smoothstep(0.32, 1.0, t));
	vec3 orange = mix(vec3(1.0, 0.033, 0.004), vec3(1.0, 0.29, 0.009), smoothstep(0.0, 0.57, -outer));
	vec3 yellow = mix(vec3(1.0, 0.49, 0.018), vec3(1.0, 0.96, 0.56), core);
	ALBEDO = mix(orange, yellow, core);
	EMISSION = yellow * (core * 0.42);
	ALPHA = max(halo * halo * 0.43, max(fire * 0.89, core));
}
