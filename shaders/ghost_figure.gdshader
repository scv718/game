// 추모관의 망령: 전신 그림을 청록 한 색으로 물들이고 아래로 갈수록 흩어지게 한다.
shader_type canvas_item;

uniform float strength = 0.9;

void fragment() {
	float sway = sin(UV.y * 9.0 - TIME * 1.6) * 0.006 * UV.y;
	vec4 source = texture(TEXTURE, UV + vec2(sway, 0.0));
	float light = dot(source.rgb, vec3(0.3, 0.59, 0.11));
	vec3 tint = mix(vec3(0.03, 0.2, 0.21), vec3(0.62, 1.0, 0.92), smoothstep(0.05, 0.85, light));
	COLOR = vec4(tint, source.a * strength * (1.0 - smoothstep(0.72, 1.0, UV.y) * 0.85));
}
