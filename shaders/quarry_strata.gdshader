shader_type spatial;
render_mode diffuse_toon, specular_disabled;

varying vec3 local_rock;
varying vec3 pigment;
varying float flatness;

float fleck(vec3 cell) {
	cell = fract(cell * vec3(.10731, .10994, .13387));
	cell += dot(cell, cell.yzx + 31.27);
	return fract((cell.x + cell.y) * cell.z);
}

void vertex() {
	local_rock = VERTEX;
	pigment = pow(COLOR.rgb, vec3(2.2));
	flatness = NORMAL.y;
}

void fragment() {
	vec3 p = floor(local_rock * 4.45) / 4.45;
	// Split the freshly cut stone into sloping beds and smaller blocks.
	float grain = fleck(floor(p * 4.45));
	float shift = p.y + p.x*.187 - p.z*.441 + .14 * sin(p.z * 1.9 + p.x);
	vec3 seam = vec3(p.x * .81 + p.z*.25, shift * 1.15, p.z * .52);
	float chip = fleck(floor(seam * 2.1));
	float seam_color = fleck(floor(seam + .17 * grain));
	float edge = fract(shift * .762 + .058 * grain);
	float value = .858 + step(.54, chip)*.102 + step(.43, seam_color)*.13 + step(.86, grain)*.09;
	if (edge < .057 && chip < .56) value *= .716;
	if (edge > .924 && grain > .72) value *= 1.23;
	vec3 color = pigment * value;
	// Weathered band on the undisturbed upper bank.
	float crest = smoothstep(.36, .9, flatness) * smoothstep(-2.1, 1.1, -12.6 - p.z + 1.1 * sin(p.x * .8));
	float moss = step(.55, chip*.42 + seam_color*.46 + grain*.22);
	color = mix(color, mix(vec3(.081,.105,.048), vec3(.206,.212,.062), grain), crest * (.41 + .59 * moss));
	ALBEDO = color;
	ROUGHNESS = 1.;
}
