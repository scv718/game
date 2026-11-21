shader_type spatial;
// 2026-11-21 건설 미리보기(청사진): 반투명은 지형 패스에 가려지므로 discard로 줄무늬·격자만 남긴다.
// grid=false: 건물 모델을 가로 줄무늬로(사이로 땅이 비친다). grid=true: 발자국 바닥에 격자 + 굵은 테두리.
render_mode unshaded, cull_disabled, depth_draw_opaque, shadows_disabled;

uniform vec4 tint : source_color = vec4(0.32, 0.62, 1.0, 1.0);
uniform bool grid = false;
uniform vec2 half_size = vec2(5.0, 5.0);
uniform float cell = 1.5;
uniform float stripe = 0.55;

varying vec3 world_pos;
varying vec3 local_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	local_pos = VERTEX;
}

void fragment() {
	vec3 col = tint.rgb;
	if (grid) {
		vec2 p = local_pos.xz;
		vec2 edge = half_size - abs(p);
		float border = min(edge.x, edge.y);
		vec2 g = abs(fract(p / cell + 0.5) - 0.5) * cell;
		bool line = min(g.x, g.y) < 0.09;
		// 사선 줄무늬(옅게 채움)
		bool hatch = fract((p.x + p.y) / 1.2) < 0.18;
		if (border > 0.35 && !line && !hatch) {
			discard;
		}
		col = border <= 0.35 ? tint.rgb * 1.15 : (line ? tint.rgb : tint.rgb * 0.7);
	} else {
		// 모델: 가로 줄무늬(월드 높이 기준) + 화면을 향한 면은 약간 밝게
		if (fract(world_pos.y / stripe) < 0.45) {
			discard;
		}
		col = mix(tint.rgb * 0.75, tint.rgb * 1.2, clamp(NORMAL.y * 0.5 + 0.5, 0.0, 1.0));
	}
	ALBEDO = col;
}
