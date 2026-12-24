// 밤에 돌아온 망령의 3D 몸(용병·병사·던전 몬스터 공통). 원래 무늬의 밝기만 남겨 보라로 물들이고 가장자리를 밝힌다.
// 어두운 옷도 검게 묻히지 않게 가장 어두운 곳까지 보라가 남는다. MercModel3D 재질과 같은 이름(tex, tint, flash)을 쓴다.
shader_type spatial;
render_mode unshaded, cull_disabled;

uniform sampler2D tex : source_color, filter_linear_mipmap, hint_default_white;
uniform vec4 tint : source_color = vec4(1.0);
uniform vec4 shade : source_color = vec4(1.0);   // 포탈에서 나올 때와 불빛 밖의 어두움
uniform float flash = 0.0;

void fragment() {
	vec3 c = texture(tex, UV).rgb * tint.rgb;
	float light = sqrt(clamp(dot(c, vec3(0.2126, 0.7152, 0.0722)), 0.0, 1.0));
	vec3 ghost = mix(vec3(0.035, 0.01, 0.13), vec3(0.19, 0.085, 0.56), smoothstep(0.05, 0.55, light));
	ghost = mix(ghost, vec3(0.66, 0.5, 1.0), smoothstep(0.5, 1.0, light));
	ghost = mix(ghost, c * vec3(0.62, 0.5, 0.95), 0.25);
	float edge = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 3.0);
	ghost = mix(ghost, vec3(0.7, 0.45, 1.0), 0.45 * edge);
	ALBEDO = mix(ghost, vec3(0.9, 0.15, 0.1), flash) * shade.rgb;
}
