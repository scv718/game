shader_type spatial;
// UV.x 0 금의 그늘, 1 충격선, 2 양 끝 예고, 3 솟는 단면, 4 튕겨 나간 파편. UV.y는 접촉 뒤의 도착 시각이다.
render_mode unshaded, skip_vertex_transform, depth_draw_never, cull_disabled, fog_disabled, blend_mix;

instance uniform float elapsed = -1.0;
instance uniform float prepare = 0.0;
varying flat float layer;
varying flat float since;

void vertex() {
	layer = UV.x;
	since = elapsed - UV.y;
	vec3 p = VERTEX;
	float offset = 0.0;
	if (layer > 3.5) {
		// 행동 범위를 그리는 선은 지면에 고정된다. 작은 파편만 양쪽 끝의 바깥으로 튄다.
		float t = clamp(since / 0.34, 0.0, 1.0);
		p.xz *= 1.0 + t * mix(0.47, 0.78, COLOR.b);
		p.y += (1.6 + 0.66 * COLOR.b) * (3.6 * t * (1.0 - t)) - 0.45 * t;
		offset = 7.0;
	} else if (layer > 2.5) {
		float up = smoothstep(0.0, 0.062, since) * (1.0 - smoothstep(0.14, 0.355, since));
		// 지면이 갈라진 방향으로 짧게 들린다.
		p.xz *= 0.92 + up * 0.08;
		p.y *= up;
		offset = 7.25 * up;
	} else if (layer > 0.5) {
		offset = layer > 1.5 ? 5.1 : 7.8 * (1.0 - smoothstep(0.18, 0.34, since));
	}
	VERTEX = (MODELVIEW_MATRIX * vec4(p, 1.0)).xyz + vec3(0.0, 0.0, offset);
}

void fragment() {
	vec3 c;
	float a;
	float hot = 1.0 - smoothstep(0.025, 0.21, since);
	if (layer < 0.5) {
		c = vec3(0.046, 0.029, 0.024);
		a = 0.84 * step(0.0, since) * (1.0 - smoothstep(0.30, 1.18, since));
	} else if (layer < 1.5) {
		c = mix(vec3(0.77, 0.165, 0.014), vec3(1.68, 0.94, 0.32), hot);
		a = step(0.0, since) * (1.0 - smoothstep(0.086, 0.36, since));
	} else if (layer < 2.5) {
		c = vec3(0.94, 0.77, 0.5);
		a = prepare * 0.61 * (1.0 - smoothstep(0.0, 0.092, since));
	} else {
		// 윗면과 그늘을 나누고 솟는 순간의 모서리만 밝힌다.
		c = mix(vec3(0.014, 0.009, 0.012), vec3(0.64, 0.52, 0.38), COLOR.r * COLOR.r);
		c += vec3(1.18, 0.67, 0.22) * hot * (COLOR.g * 0.87 + 0.045);
		a = smoothstep(0.0, 0.021, since) * (1.0 - smoothstep(0.17, 0.34, since));
	}
	ALBEDO = c;
	ALPHA = a;
}
