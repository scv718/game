// Continuous pigment and relief shared by the building and paving materials.
float village_hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.11369, 0.13787));
	q += dot(q, q.yzx + 19.19);
	return fract((q.x + q.y) * q.z);
}

float village_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 t = fract(p);
	t = t * t * (3.0 - 2.0 * t);
	return mix(mix(village_hash(cell), village_hash(cell + vec2(1, 0)), t.x),
		mix(village_hash(cell + vec2(0, 1)), village_hash(cell + 1.0), t.x), t.y);
}

// Returns pigment, bevel, and raised surface coverage. Units are stone/tile courses.
vec3 village_course(vec2 p, float gap, float curve) {
	float bleed = village_noise(p * 2.1) - 0.5;
	p += vec2(bleed * 0.15, bleed * 0.09);
	float row = floor(p.y);
	p.x += mod(row, 2.0) * 0.5 + village_hash(vec2(11.0, row)) * 0.43;
	vec2 slot = floor(p);
	vec2 f = fract(p);
	vec2 edge = min(f, 1.0 - f);
	float seam = min(edge.x, edge.y - curve * pow(abs(f.x - 0.5) * 2.0, 3.0));
	float aa = clamp(length(fwidth(p)) * 0.45, 0.012, 0.27);
	float cover = smoothstep(gap - aa, gap + aa, seam);
	float bevel = smoothstep(gap - aa, gap + aa + 0.17, seam);
	return vec3(village_hash(slot), bevel, cover);
}

float village_pigment(vec2 p) {
	return village_noise(p * 0.7) * 0.60 + village_noise(p * 2.4) * 0.29
		+ village_noise(p * 7.5) * 0.11;
}

vec3 village_relief_normal(vec3 view_pos, vec3 n, float height) {
	vec3 dx = dFdx(view_pos);
	vec3 dy = dFdy(view_pos);
	vec3 rx = cross(dy, n);
	vec3 ry = cross(n, dx);
	float denom = dot(dx, rx);
	vec3 gradient = sign(denom) * (rx * dFdx(height) + ry * dFdy(height));
	return normalize(max(abs(denom), 0.00001) * n - gradient);
}
