// 화면 기반 1px 외곽선 - 재질색 변형(검은 선 대신 그 자리 색을 어둡게 한다).
// - 실루엣: 이웃 픽셀이 threshold 이상 더 가까우면 이 픽셀(먼 쪽)에 선을 그린다 -> 바깥쪽 1px.
// - 접힘: 오른쪽/아래 이웃과 법선 차이가 크면 선을 그린다(한쪽만 검사해 1px 유지).
// full-screen quad로 카메라 앞에 그린다(vertex에서 clip 좌표 직접 지정).
shader_type spatial;
render_mode unshaded, depth_draw_never, depth_test_disabled, cull_disabled, fog_disabled;

uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform sampler2D normal_tex : hint_normal_roughness_texture, filter_nearest;
uniform vec4 line_color : source_color = vec4(0.07, 0.06, 0.06, 1.0);
uniform float depth_threshold = 0.35;   // world unit(직교 카메라 view z)
uniform float normal_threshold = 0.75;  // dot이 이보다 작으면 접힘
uniform float crease_strength = 0.55;   // 접힘 선은 실루엣보다 옅게

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

float view_z(vec2 uv, mat4 inv_proj) {
	float d = texture(depth_tex, uv).r;
	vec4 v = inv_proj * vec4(uv * 2.0 - 1.0, d, 1.0);
	return -v.z / v.w;
}

vec3 view_n(vec2 uv) {
	return normalize(texture(normal_tex, uv).xyz * 2.0 - 1.0);
}

void fragment() {
	vec2 px = 1.0 / VIEWPORT_SIZE;
	vec2 uv = SCREEN_UV;
	// 화면 가장자리 픽셀은 바깥을 샘플링하므로 선을 그리지 않는다.
	if (uv.x < px.x || uv.y < px.y || uv.x > 1.0 - px.x || uv.y > 1.0 - px.y) {
		ALBEDO = texture(screen_tex, uv).rgb;
	} else {
	float z = view_z(uv, INV_PROJECTION_MATRIX);
	float silhouette = 0.0;
	vec2 offs[4] = vec2[](vec2(px.x, 0.0), vec2(-px.x, 0.0), vec2(0.0, px.y), vec2(0.0, -px.y));
	for (int i = 0; i < 4; i++) {
		float zn = view_z(uv + offs[i], INV_PROJECTION_MATRIX);
		if (z - zn > depth_threshold) {
			silhouette = 1.0;
		}
	}
	vec3 n = view_n(uv);
	float crease = 0.0;
	if (dot(n, view_n(uv + vec2(px.x, 0.0))) < normal_threshold
			|| dot(n, view_n(uv + vec2(0.0, px.y))) < normal_threshold) {
		crease = crease_strength;
	}
	vec3 base = texture(screen_tex, uv).rgb;
	// 실루엣은 그 자리 색의 40%, 접힘은 70% 밝기로 어둡게 한다.
	vec3 shade = base * mix(1.0, 0.4, silhouette);
	shade = mix(shade, base * 0.7, crease > 0.0 && silhouette == 0.0 ? 1.0 : 0.0);
	ALBEDO = shade;
	}
}
