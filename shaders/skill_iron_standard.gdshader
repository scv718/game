shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;

// Tactical time is supplied by the planted standard, including the first frozen frame.
instance uniform float command_age = 0.0;
varying float weave;

void vertex() {
	float t = command_age;
	float v = UV.y;
	float spread = smoothstep(0.0, 0.24, t - 0.062 * v);
	float ripple = 10.5 * UV.x + 2.8 * v - 4.8 * t;
	float fold = sin(27.0 * UV.x - 0.6 * v);
	VERTEX.x *= mix(0.062, 1.0, spread);
	VERTEX.x += v * spread * (0.38 * sin(4.7 * t - 4.1 * v) + 0.16 * sin(ripple));
	VERTEX.z += mix(0.26 * fold, (0.18 + 0.22 * v) * sin(ripple), spread);
	VERTEX.y += v * v * (0.22 * cos(ripple) + 1.32 * pow(1.0 - abs(UV.x * 2.0 - 1.0), 2.0));
	weave = 0.8 + mix(0.26 * fold, 0.19 * sin(ripple + 1.4), spread);
}

void fragment() {
	vec2 p = UV - vec2(0.5, 0.4);
	float x = abs(p.x);
	float edge = min(0.5 - x, min(UV.y, 1.0 - UV.y));
	vec3 wine = vec3(0.20, 0.009, 0.031);
	vec3 brass = vec3(1.0, 0.51, 0.072);
	vec3 ivory = vec3(1.0, 0.92, 0.52);
	vec3 fabric = mix(wine, vec3(0.90, 0.045, 0.03), weave * weave);
	if (edge < 0.078) fabric = vec3(0.12, 0.014, 0.023);
	if (edge < 0.058 && edge > 0.018) fabric = brass;
	// A central spearhead and two pairs of swept wings, repeated on the recipients.
	float arrow = abs(p.y + 0.123) + x * 1.24;
	bool spear = arrow < 0.147 || (x < 0.027 && p.y > -0.08 && p.y < 0.28);
	float slope = p.y + 0.72 * x;
	bool wing = (abs(slope - 0.112) < 0.042 && x < 0.32) || (abs(slope - 0.243) < 0.034 && x < 0.242);
	if (spear || wing) {
		float reveal = smoothstep(0.08, 0.31, command_age - 0.09 * x);
		fabric = mix(fabric, mix(brass, ivory, 0.9 - x), reveal);
	}
	if (abs(x - 0.35) + abs(p.y - 0.385) < 0.055) fabric = brass;
	float hem = 1.05 - smoothstep(1.58, 1.97, command_age) * 1.12;
	float end = UV.y + 0.025 * sin(14.0 * UV.x + command_age * 4.8);
	if (end > hem) discard;
	if (end > hem - 0.027) fabric = ivory;
	ALBEDO = fabric * weave;
}
