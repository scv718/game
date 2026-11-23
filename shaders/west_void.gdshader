// 2026-11-21 사용자: "낮에 줌아웃하면 포탈 뒤까지 보인다" → 서쪽 끝(걸을 수 있는 땅 끝) 너머를
// 땅 대신 별이 박힌 보라 허공으로 덮는다(참고 그림: 허공에 뜬 섬 끝에 선 균열).
// 이 월드는 반투명 재질이 그려지지 않으므로 불투명 + 픽셀 칸으로 그린다.
shader_type spatial;
render_mode unshaded, cull_disabled;

uniform float edge_x = -1150.0;   // 허공이 시작되는 x(이보다 서쪽)
uniform float rag = 16.0;         // 절벽 가장자리 들쭉날쭉 폭
uniform float cell = 4.0;         // 도트 한 칸(유닛)

varying vec3 world;

float hash(vec2 p){ return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise2(vec2 p){
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1)), f.x), f.y);
}

void vertex(){
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment(){
	vec2 c = floor(world.xz / cell);
	vec2 p = (c + 0.5) * cell;
	// 절벽 선: z를 따라 들쭉날쭉(큰 굴곡 + 잔 톱니)
	float edge = edge_x - rag * (0.55 * noise2(vec2(0.0, p.y * 0.012)) + 0.45 * noise2(vec2(3.0, p.y * 0.07)));
	float depth = edge - p.x;            // 허공 안쪽으로 들어간 거리
	if (depth < 0.0) discard;
	float t = floor(TIME * 6.0) / 6.0;
	// 바탕: 아주 어두운 보라, 느리게 흐르는 성운
	float neb = noise2(p * 0.004 + vec2(t * 0.01, 0.0)) * 0.65 + noise2(p * 0.013 - vec2(0.0, t * 0.02)) * 0.35;
	vec3 col = vec3(0.020, 0.008, 0.040) + vec3(0.07, 0.015, 0.11) * smoothstep(0.45, 0.85, neb);
	// 별: 드물게, 몇 개는 깜빡인다
	float h = hash(c);
	if (h > 0.9965) col = mix(vec3(0.55, 0.45, 0.75), vec3(0.95, 0.9, 1.0), step(0.5, hash(c + floor(TIME * 1.5))));
	// 절벽 바로 바깥: 땅이 끊긴 가장자리에 어두운 그림자 띠와 보라 빛 테
	if (depth < cell * 1.5) col = vec3(0.30, 0.08, 0.42);
	else if (depth < cell * 4.0) col = vec3(0.010, 0.004, 0.020);
	ALBEDO = col;
}
