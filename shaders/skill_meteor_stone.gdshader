shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;

varying vec3 radial;
varying vec3 local;

void vertex() {
	radial = mat3(MODELVIEW_MATRIX) * VERTEX;
	local = VERTEX;
}

void fragment() {
	vec3 p = normalize(radial);
	vec3 plane = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	plane *= sign(dot(plane, p));
	float head = dot(p.xy, vec2(-0.52, -0.85));
	float leading = smoothstep(-0.33, 0.96, head);
	float edge = 1.0 - abs(p.z);
	float light = clamp(0.42 + dot(plane, vec3(-0.32, 0.65, 0.56)) * 0.45 + (COLOR.g - 0.5) * 0.7, 0.0, 1.0);
	vec3 slag = mix(vec3(0.028, 0.010, 0.023), vec3(0.24, 0.057, 0.033), light);
	vec3 chip = local * 13.0;
	float grain = sin(chip.z + chip.x) * sin(chip.y * 1.4 - chip.z * 0.81);
	float seam = abs(sin(chip.x * 0.52 + chip.y * 0.47 + chip.z * 0.39 + 0.37 * sin(chip.z * 0.94 + chip.y * 0.41)));
	float hairline = (1.0 - smoothstep(0.024, 0.17, seam)) * smoothstep(-0.26, 0.49, grain);
	float crack = COLOR.r * (0.82 + 0.31 * grain + 0.16 * COLOR.g) + 0.54 * hairline;
	slag *= 0.91 + 0.32 * grain;
	float rim = smoothstep(0.42, 0.98, edge) * (0.32 + 0.68 * leading);
	float hot = max(crack, rim);
	hot += (1.0 - hot) * leading * (0.12 + 0.15 * light);
	vec3 lava = mix(vec3(1.0, 0.050, 0.004), vec3(1.0, 0.43, 0.018), smoothstep(0.33, 0.62, hot));
	lava = mix(lava, vec3(1.0, 0.93, 0.48), smoothstep(0.61, 0.95, hot));
	ALBEDO = mix(slag, lava, smoothstep(0.08, 0.45, hot));
	EMISSION = lava * (0.55 * smoothstep(0.49, 0.95, hot));
}
