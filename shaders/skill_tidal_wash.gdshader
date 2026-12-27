shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, blend_mix;

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
instance uniform float age = 0.0;
instance uniform float impact = 1.28;
instance uniform float taper = 0.16;
instance uniform float aim = 0.4;
instance uniform float bow = 0.3;
varying vec2 surface;

void vertex() {
	surface = vec2(VERTEX.x, (VERTEX.z + 1.0) * 0.59);
}

float band(float d, float width) {
	return 1.0 - smoothstep(width * 0.25, width + fwidth(d) * 0.4, abs(d));
}

void fragment() {
	float x = surface.x;
	float z = surface.y;
	float a = abs(x);
	float t = age - impact;
	vec2 p = surface * vec2(2.7, 4.5);
	vec2 grain = texture(noise, p - vec2(0.0, age * 0.82)).rg;
	float knots = texture(noise, p * vec2(2.2, 3.0) - vec2(0.0, age * 2.0)).g;
	// 준비할 때 지정 지면 양옆에 전진하는 짧은 물결만 보인다.
	float show = smoothstep(0.0, 0.09, age) * (1.0 - smoothstep(aim, aim + 0.20, age));
	float run = clamp(age / max(aim + 0.18, 0.1), 0.0, 1.0);
	float wing = z - 0.1 - run * 0.78;
	float guide = band(a - 0.947 - 0.13 * wing + wing * wing * 1.7 + 0.012 * (grain.x - 0.5), 0.013)
			* band(wing, 0.19);
	guide += band(a - 0.9 - 0.16 * wing + wing * wing * 1.55, 0.008) * band(wing + 0.065, 0.11) * 0.56;
	float pin = band(a - 0.947 + 0.37 * (z - 0.89), 0.012) * band(z - 0.89, 0.055);
	float marker = show * (guide + pin * 0.62);
	// 바닥으로 말려든 물은 같은 활꼴을 따라 얕게 퍼지고, 끝이 느리게 풀린다.
	float local = t - a * a * 0.07;
	float wet = smoothstep(-0.036, 0.026, local) * (1.0 - smoothstep(0.33, 0.65, local));
	float reach = 1.0 - pow(1.0 - clamp(local / 0.5, 0.0, 1.0), 3.0);
	float d = z - (0.973 + 0.155 * reach) + (bow + taper * a) * x * x * (1.0 - 0.32 * reach)
			+ 0.054 * (grain.x - 0.5) + 0.014 * sin(17.0 * x - 9.0 * t);
	float lip = band(d, 0.028 + 0.032 * grain.y);
	float strand = band(d + 0.038 + 0.085 * reach + 0.022 * grain.x, 0.018);
	float vein = band(d + 0.085 + 0.19 * reach - 0.03 * grain.y, 0.015);
	float holes = smoothstep(0.30, 0.68, grain.y * 0.7 + 0.3 * knots);
	float skim = lip * (0.51 - reach * 0.39 + holes) + strand * holes + vein * 0.45 * holes;
	float pool = smoothstep(-0.46, -0.11, d + 0.084 * grain.x) * (1.0 - smoothstep(-0.064, 0.0, d));
	wet *= 1.0 - smoothstep(0.77 + grain.x * 0.1, 0.99, a);
	vec3 foam = mix(vec3(0.11, 0.53, 0.83), vec3(0.86, 0.98, 1.0), smoothstep(0.3, 0.88, skim));
	ALBEDO = mix(mix(vec3(0.009, 0.12, 0.21), foam, clamp(skim, 0.0, 1.0)), vec3(0.47, 0.9, 1.0), show);
	ALPHA = clamp(marker * 0.85 + wet * (0.48 * pool + skim), 0.0, 0.95);
}
