// 2026-12-07 픽셀풍 결정의 짙은 남색 테두리(뒤집은 껍데기). 결정 중심에서 바깥으로 조금 부풀린 뒷면만 그린다.
shader_type spatial;
render_mode unshaded, cull_front;

uniform vec3 color : source_color = vec3(0.05, 0.12, 0.26);
uniform float width = 0.09;

void vertex() {
	VERTEX += normalize(VERTEX - vec3(0.0, 0.35, 0.0)) * width;
}

void fragment() {
	ALBEDO = color;
}
