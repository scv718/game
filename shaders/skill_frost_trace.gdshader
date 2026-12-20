shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, fog_disabled, shadows_disabled;

// 지면의 UV 반지름 1이 게임의 실제 경계다. 전술 시계만으로 번지고 해빙된다.
instance uniform float frozen_age = 0.0;
instance uniform float thaw_progress = 0.0;

float vein(vec2 p, vec2 a, vec2 b, float w, float aa) {
	vec2 ab = b - a;
	float t = clamp(dot(p - a, ab) / dot(ab, ab), 0.0, 1.0);
	float d = length(p - a - ab * t);
	return 1.0 - smoothstep(w * 0.5, w + aa, d);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float aa = clamp(fwidth(r) * 0.6, 0.012, 0.064);
	float a = atan(p.y, p.x + 0.00001);
	float sector = TAU / 6.0;
	float angle = mod(a + 0.5 * sector, sector) - 0.5 * sector;
	vec2 q = vec2(cos(angle), abs(sin(angle))) * r;
	float frost = 0.52 + 0.23 * cos(11.0 * a - 2.0 * r) + 0.17 * cos(17.0 * a + 5.0 * r);
	float crystal = vein(q, vec2(0.06, 0.0), vec2(0.83, 0.0), 0.022, aa);
	crystal = max(crystal, vein(q, vec2(0.42, 0.0), vec2(0.65, 0.19), 0.016, aa));
	crystal = max(crystal, vein(q, vec2(0.65, 0.0), vec2(0.76, 0.11), 0.018, aa));
	float facet = 0.5 + 0.5 * cos(6.0 * a + 0.2 * sin(12.0 * a));
	float rim = 1.0 - smoothstep(0.029, 0.064 + aa * 0.45, abs(r - 0.88 + (frost - 0.5) * 0.06));
	float edge = smoothstep(0.78, 0.98, r);
	float spread = smoothstep(0.0, 0.15, frozen_age);
	float melt = smoothstep(0.0, 1.0, thaw_progress);
	float opening = 1.0 - smoothstep(spread - 0.11, spread + 0.19, r);
	float cracks = max(rim, crystal * (0.55 + 0.36 * frost) * opening);
	float wet = smoothstep(0.03, 0.84, melt) * (1.0 - smoothstep(0.84, 1.0, melt));
	vec3 bed = mix(vec3(0.075, 0.33, 0.62), vec3(0.30, 0.81, 0.95), facet * 0.63 + frost * 0.3);
	bed = mix(bed, vec3(0.06, 0.19, 0.33), edge);
	vec3 ice = mix(bed, vec3(0.84, 1.10, 1.18), cracks);
	ALBEDO = mix(ice, vec3(0.44, 0.89, 1.0), 0.48 * wet);
	float body = mix(0.30, 0.70, max(opening, edge));
	float cover = max(body, 0.97 * cracks);
	float pools = smoothstep(melt - 0.45, melt + 0.09, 1.02 - r + 0.19 * frost);
	ALPHA = cover * (1.0 - smoothstep(1.0 - aa, 1.0, r)) * mix(1.0, pools, melt) * (1.0 - melt);
}
