// 2026-12-06 발테르 갑주를 받은 아군: 캐릭터 실루엣을 따라 은은한 선(오오라).
// 캐릭터 스프라이트와 같은 칸(AtlasTexture)을 쓰는 Sprite3D에 붙인다. UV는 시트 전체 기준이라 sheet로 이웃을 본다.
// 사용자 머티리얼이면 빌보드가 빠지므로 여기서 카메라를 보게 한다.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, shadows_disabled;

uniform sampler2D sheet : filter_nearest;
uniform vec4 color : source_color = vec4(0.86, 0.88, 0.95, 0.5);
uniform float width = 2.0;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	vec2 px = 1.0 / vec2(textureSize(sheet, 0));
	if (texture(sheet, UV).a > 0.5) {
		discard;   // 캐릭터 몸은 그대로 두고 바깥 선만
	}
	float near = 0.0;
	for (int x = -2; x <= 2; x++) {
		for (int y = -2; y <= 2; y++) {
			if (float(abs(x) + abs(y)) <= width) {
				near = max(near, texture(sheet, UV + vec2(float(x), float(y)) * px).a);
			}
		}
	}
	if (near < 0.5) {
		discard;
	}
	ALBEDO = color.rgb;
	ALPHA = color.a;
}
