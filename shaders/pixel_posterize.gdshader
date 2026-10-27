// 픽셀 렌더 화면의 밝기만 단계화한다(채널별 단계화는 어두운 저채도 색의 색조를 틀어 탁하게 만든다).
shader_type canvas_item;
uniform float levels = 14.0;
void fragment() {
	vec3 c = texture(TEXTURE, UV).rgb;
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	float q = floor(l * levels + 0.5) / levels;
	COLOR = vec4(l > 0.0005 ? clamp(c * (q / l), 0.0, 1.0) : c, 1.0);
}
