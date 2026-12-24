shader_type spatial;
// 2026-12-23 상용 게임식 입자: 연속 그림 프레임 섞기 + 가장자리부터 녹아 사라지기 + 땅·몸과 부드럽게 섞기 + 3단 색 + 짙은 테두리.
// INSTANCE_CUSTOM.z = 그림 진행(0~1), .y = 수명 비율. COLOR = 입자 색·투명도(ParticleProcessMaterial).
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, blend_mix;

uniform sampler2D sheet : filter_linear_mipmap, repeat_disable;
uniform sampler2D scene_depth : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec2 frames = vec2(8.0, 8.0);
uniform bool loop_frames = false;
uniform int mode = 0;                 // 0 불(R=열) · 1 연기/안개(R=빛) · 2 작은 조각(R=빛, 칸 4개 중 bit)
uniform int bit = 0;
uniform vec4 c_edge : source_color = vec4(0.30, 0.03, 0.05, 1.0);
uniform vec4 c_low : source_color = vec4(0.95, 0.20, 0.06, 1.0);
uniform vec4 c_mid : source_color = vec4(1.0, 0.55, 0.10, 1.0);
uniform vec4 c_high : source_color = vec4(1.0, 0.93, 0.55, 1.0);
uniform float erode_from = 0.55;      // 수명의 이 비율부터 가장자리가 먹힌다
uniform float rim = 0.10;             // 짙은 테두리 두께(알파/열 단위)
uniform float soft = 0.8;             // 땅과 섞이는 거리(월드 단위)
uniform float bottom_pivot = 0.0;     // 1이면 그림 아래쪽이 입자 위치(불꽃이 땅에 붙는다)
uniform float opacity = 1.0;
uniform float edge_soft = 0.05;      // 가장자리 부드러움(기본은 또렷한 그림체, 해일 v3 꼬리 안개는 넓게)
uniform float streak = 0.0;           // >0이면 진행 방향(입자 Y축, align_y)으로 1+streak배 늘인 찢긴 물보라
varying float life;
varying float frame;

void vertex() {
	life = INSTANCE_CUSTOM.y;
	frame = INSTANCE_CUSTOM.z;
	float s = length(MODEL_MATRIX[0].xyz);
	float a = INSTANCE_CUSTOM.x;
	mat4 face = mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = VIEW_MATRIX * face * mat4(vec4(cos(a) * s, sin(a) * s, 0.0, 0.0), vec4(-sin(a) * s, cos(a) * s, 0.0, 0.0), vec4(0.0, 0.0, s, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	if (streak > 0.0) {
		// 속도 0인 순간 align_y 축이 NaN/0이 되면 NaN 화소가 빛번짐으로 흰 띠가 됐다(v2 1차) → 크기 0으로 숨김
		if (!(s > 1e-4) || isnan(s) || isinf(s)) s = 0.0;
		vec3 d = (VIEW_MATRIX * vec4(MODEL_MATRIX[1].xyz, 0.0)).xyz;
		if (any(isnan(d))) d = vec3(0.0, 1.0, 0.0);
		vec2 ax = length(d.xy) > 1e-5 ? normalize(d.xy) : vec2(0.0, 1.0);
		float k = s * (1.0 + streak);
		MODELVIEW_MATRIX = mat4(vec4(-ax.y * s, ax.x * s, 0.0, 0.0), vec4(ax.x * k, ax.y * k, 0.0, 0.0), vec4(0.0, 0.0, s, 0.0), VIEW_MATRIX * MODEL_MATRIX[3]);
	}
	VERTEX.y += bottom_pivot * 0.5;
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

vec4 cell(float f, vec2 uv) {
	vec2 c = vec2(mod(f, frames.x), floor(f / frames.x));
	return texture(sheet, (c + uv) / frames);
}

void fragment() {
	vec4 t;
	if (mode == 2) {
		t = texture(sheet, vec2((float(bit) + UV.x) / 4.0, UV.y));
	} else {
		float total = frames.x * frames.y;
		float f = frame * total;
		float f0 = floor(f);
		float f1 = f0 + 1.0;
		if (loop_frames) { f0 = mod(f0, total); f1 = mod(f1, total); }
		else { f0 = min(f0, total - 1.0); f1 = min(f1, total - 1.0); }
		t = mix(cell(f0, UV), cell(f1, UV), fract(f));
	}
	// 불은 열(R)을, 나머지는 알파를 녹는 기준으로 쓴다.
	float body = mode == 0 ? t.r * step(0.02, t.a) : t.a;
	float th = smoothstep(erode_from, 1.0, life) * 0.85 + 0.03;
	float a = smoothstep(th, th + edge_soft, body);
	float edge = a * (1.0 - smoothstep(th + 0.05, th + 0.05 + rim, body));
	vec3 col;
	if (mode == 0) {
		float h = body - th;
		col = h < 0.38 ? c_low.rgb : (h < 0.78 ? c_mid.rgb : c_high.rgb);
	} else {
		float l = t.r;
		col = l < 0.42 ? c_low.rgb : (l < 0.72 ? c_mid.rgb : c_high.rgb);
	}
	col = mix(col, c_edge.rgb, edge * 0.85);
	float depth = textureLod(scene_depth, SCREEN_UV, 0.0).r;
	vec4 world = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	float gap = VERTEX.z - world.z / world.w;
	float fade = clamp(gap / max(soft, 0.001), 0.0, 1.0);
	ALBEDO = clamp(col * COLOR.rgb, 0.0, 1.0);
	float al = a * COLOR.a * opacity * fade;
	ALPHA = isnan(al) ? 0.0 : clamp(al, 0.0, 1.0);
}
