extends Node3D
## Fixed environment dressing. All blockers use the existing resource collision
## layer, so placement and the canonical navigation baker see the same geometry.

const CLEARING := MapLayout3D.DEFENSE_PLAINS
const RIDGE_X := MapLayout3D.WESTERN_RIDGE_X
const CORRUPTION_EDGE := MapLayout3D.CORRUPTION_EDGE_X
const RIVER_END := WorldCoords3D.WORLD_HALF_UNITS + 5
const SEED := 731904
const Banks := preload("res://scripts/riverbank_3d.gd")
const Materials := preload("res://scripts/countryside/landscape_materials.gd")
const Fields := preload("res://scripts/countryside/woodlots.gd")
const Roads := preload("res://scripts/countryside/country_roads.gd")
const Shapes := preload("res://assets/production/countryside/footprints.res")
const ROYAL_BRIDGE_Z := 12.0
var forest_count := 0
var materials: Materials
var rock_sprites := {}  # Frontier3D still accepts optional batches at the rift.
var _clock: Node


func _ready() -> void:
	name = "NaturalWorld3D"
	add_to_group("natural_world_3d")
	materials = Materials.new()
	_clock = get_node_or_null("/root/GameTime")
	_sync_sky()

	var banks := Banks.new()
	banks.name = "Riverbank"
	add_child(banks)
	banks.populate(self)
	var north := preload("res://scripts/northern_terrain_3d.gd").new()
	north.name = "NorthernTerrain"
	add_child(north)
	north.build(self, materials.land)
	_plant_blockers()
	if DisplayServer.get_name() != "headless":
		var fields := Fields.new()
		fields.name = "Woodlots"
		add_child(fields)
		forest_count = fields.build(self, materials)
		get_tree().process_frame.connect(_sync_sky)

	_abyss()
	var roads := Roads.new()
	roads.name = "MapZones3D"
	add_child(roads)
	roads.build(self, materials)
	var camp := preload("res://scripts/lumber_camp_site_3d.gd").new()
	camp.position = Vector3(LUMBER_CAMP.x, 0, LUMBER_CAMP.y)
	add_child(camp)
	var frontier := preload("res://scripts/frontier_3d.gd").new()
	frontier.world = self
	add_child(frontier)
	materials.install(frontier, "outlands", "frontier")


func _exit_tree() -> void:
	if get_tree().process_frame.is_connected(_sync_sky):
		get_tree().process_frame.disconnect(_sync_sky)


func _sync_sky() -> void:
	if not is_instance_valid(_clock):
		return
	var phase := float(_clock.get_phase())
	var t := .5 * (phase + clampf(_clock.get_phase_progress(), 0.0, 1.0))
	var night := smoothstep(.414, .577, t) * (1.0 - smoothstep(.942, 1.0, t))
	materials.set_night(night)


func set_season(quarter: float) -> void:
	materials.set_season(quarter)


func _plant_blockers() -> void:
	# One physics body per original tree. Shapes can be shared because every
	# felled tree has its own independent collision in WorldTree3D.
	var forms := {}
	var stems: PackedVector3Array = Shapes.get_meta("stems")
	for point in stems:
		if not forms.has(point.y):
			var box := BoxShape3D.new()
			box.size = Vector3(1.4, point.y, 1.4)
			forms[point.y] = box
		var body := StaticBody3D.new()
		body.name = "ForestTrunk"
		body.collision_layer = CollisionLayers3D.RESOURCE
		body.collision_mask = 0
		body.position = Vector3(point.x, 0, point.z)
		var shape := CollisionShape3D.new()
		shape.shape = forms[point.y]
		shape.position.y = point.y * .5
		body.add_child(shape)
		add_child(body)
	forest_count = stems.size()


## Existing decoration callers work on the inner side only. Terrain, groves
## and the outside shoulders are owned by the woodland cells.
static func clear_for_foliage(point: Vector2, margin: float) -> bool:
	return Geometry2D.is_point_in_polygon(point, Banks.boundary) and not Banks.in_creek(point, margin)


static func in_creek(point: Vector2, margin := 0.0) -> bool:
	return Banks.in_creek(point, margin)


static func stream_course() -> PackedVector2Array:
	var path := PackedVector2Array()
	for p in Banks.stream:
		path.append(Vector2(p.x, p.y))
	return path


## A single X for each Z can only describe the main river. Consumers drawing
## the whole tributary should use stream_course() to retain the switchbacks.
static func tributary_center(z: float) -> float:
	return river_x(z)


static func river_x(z: float) -> float:
	return 336.0 + sin(z * 0.016 / 3.0) * 81.0 + sin(z * 0.033 / 3.0 + 0.7) * 27.0

static func river_width(z: float) -> float:
	return 26.0 + 8.0 * sin(z * 0.021 / 3.0 + 1.0)


## 걸어서 건너는 자리. 왕도 여울은 다리 둘레 z 5~20만 연다(2026-12-11, 다리 옆 깊은 물로 건너지 않게).
## 강 충돌은 z 5칸 단위 조각이라 경계도 5의 배수에 맞추고, 길찾기 절개는 다리 폭(아래 _river)에 맞춘다.
static func is_ford(z: float) -> bool:
	return absf(z - 12.5) < 7.5 or absf(z - 350.0) < 15.0


## 2026-11-13: 마을 남서쪽 가까운 숲의 벌목장 빈터(이 안에는 나무를 심지 않는다).
const LUMBER_CAMP := Vector2(-177.6, 213.6)  # 2026-11-29 마을 넓이 2배로 옮김(옛 -132, 168)

static func in_lumber_camp(p: Vector2) -> bool:
	# 남쪽(카메라 쪽)은 더 넓게 비운다: 키 큰 나무 그림이 마당을 가리지 않게
	var d := (p - LUMBER_CAMP - Vector2(0.0, 7.0)) / Vector2(37.0, 34.0)
	return d.length_squared() < 1.0


## 2026-11-13 v3: 사용자 참고 이미지(공간이 찢어진 균열) — 땅에 박힌 소용돌이 대신 게이트처럼 서 있는 균열.
## 카메라를 향하는 판(나무와 같은 빌보드)에 도트 격자로 그린다: 들쭉날쭉한 검은 구멍 + 흰 보라 테두리 +
## 밖으로 뻗는 불꽃 줄기 + 청백색 불티. 투명 재질은 게임에서 안 그려져서 불투명 + discard.
const VORTEX_SHADER := """
shader_type spatial;
render_mode unshaded,cull_disabled;
uniform float px = 160.0;
uniform float aspect = 0.42;   // 판 가로/세로. 2026-11-15: 세로로 길게 찢어진 거대한 문
uniform float seed = 0.0;
float hash(vec2 c){ return fract(sin(dot(c, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p){
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
// 각도 a에서 이어지는(2π 주기) 노이즈
float ring(float a, float freq, float t){
	vec2 c = vec2(cos(a), sin(a)) * freq;
	return vnoise(c + vec2(seed * 3.7 + t, seed * 1.3 - t));
}
void vertex(){
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}
void fragment(){
	vec2 cell = floor(UV * vec2(px * aspect, px));
	vec2 uv = (cell + 0.5) / vec2(px * aspect, px);
	vec2 p = (uv - vec2(0.5, 0.5)) * vec2(2.0 * aspect, 2.0);   // 세로로 긴 판 → 등방 좌표
	p.y = -p.y;
	float t = floor(TIME * 6.0) / 6.0;                 // 6fps로 끊어 도트 애니메이션처럼
	float a = atan(p.y, p.x);
	// 물방울 모양(아래가 넓고 위가 뾰족) + 들쭉날쭉한 가장자리
	// 2026-11-15: 세로 높이는 그대로 두고 가로만 1.7배(판 0.42→0.72). 심연의 가로도 같은 비율로 넓힌다(2.25→1.32).
	vec2 q = (p + vec2(0.0, 0.12)) * vec2(0.92, 0.66);   // 땅을 딛고 화면 위까지 솟은 세로 균열
	float r = length(q);
	float hole = 0.40 + 0.11 * (ring(a, 1.6, t * 0.25) - 0.5) + 0.07 * (ring(a, 4.5, t * 0.5) - 0.5) - 0.07 * sin(a) ;
	float d = r - hole;
	// 바닥선: 균열 아래쪽을 땅 높이에서 잘라 '서 있는 문'으로 보이게 한다
	float floor_y = -0.80 + 0.02 * (ring(p.x * 2.0, 3.0, t) - 0.5);
	float below = floor_y - p.y;
	if (below > 0.05) discard;
	d = max(d, below * 1.4);
	// 불꽃 줄기: 각도마다 길이가 다르고 흔들린다
	float seg = floor(a * 14.0) / 14.0;   // 각도를 구간으로 끊어 줄기가 톱니처럼 선다
	float spike = 0.08 + 0.30 * pow(ring(seg, 7.0, t * 0.9), 2.0) + 0.14 * hash(vec2(seg * 31.0, floor(t * 3.0) + seed));
	float f = 1.0 - d / spike;                          // 1 = 테두리, 0 = 줄기 끝
	// ── 2026-11-15 도트 느낌: 큰 픽셀 칸 + 4x4 점묘(디더링)로 색 단계를 섞고, 어두운 외곽선을 두른다 ──
	vec2 bc = mod(cell, 4.0);
	float bayer = (mod(bc.x * 2.0 + bc.y * 3.0 + floor(bc.y * 0.5) * 2.0 + floor(bc.x * 0.5) * 5.0, 16.0) + 0.5) / 16.0;
	float dth = (bayer - 0.5);
	float spark = step(0.985, hash(vec2(cell.x, cell.y + floor(t * 6.0) * 3.0) + seed * 9.0)) * step(d, 0.5) * step(0.05, d);
	vec3 outline = vec3(0.09, 0.03, 0.17);
	vec3 col = vec3(0.70, 0.90, 1.0);
	if (d < 0.0) {
		// 안쪽(2026-11-15): 큰 면 덩어리 대신 가장자리에서 중심으로 한 층씩 꺼지는 '갈라진 심연'.
		// 층 경계는 각도 노이즈로 들쭉날쭉하고, 층 사이에 어두운 선, 얕은 층에는 밝은 실금이 간다.
		float inward = clamp(-d / hole, 0.0, 1.0);
		float jag = ring(a, 5.0, t * 0.12) * 0.24 + ring(a, 13.0, 0.0) * 0.12 + dth * 0.05;
		float lv = (inward + jag) * 5.0;
		float layer = floor(lv);
		col = layer < 1.0 ? vec3(0.36, 0.15, 0.60) : (layer < 2.0 ? vec3(0.22, 0.08, 0.42) : (layer < 3.0 ? vec3(0.12, 0.04, 0.25) : (layer < 4.0 ? vec3(0.06, 0.01, 0.13) : vec3(0.02, 0.00, 0.05))));
		if (fract(lv) < 0.14 && layer >= 1.0) col *= 0.55;                     // 층 경계 그늘
		float fis = abs(vnoise(q * 9.0 + seed * 5.0 + vec2(0.0, t * 0.1)) - 0.5);
		if (fis < 0.018 && layer < 3.0) col = vec3(0.56, 0.28, 0.86);          // 갈라진 실금
		if (hash(cell + seed) > 0.988 && hash(cell + floor(t * 3.0)) > 0.4 && layer >= 2.0) col = vec3(0.80, 0.84, 1.0);   // 별(1칸)
		if (d > -0.022) col = outline;                                       // 흰 테두리 안쪽 어두운 선
	} else {
		// 바깥: 흐린 발광이 아니라 계단진 에너지 줄기. 색은 흰 테두리 + 보라 3단계만 쓴다.
		float fd = f + dth * 0.10;
		if (f <= -0.07 && spark < 0.5) discard;
		if (f <= 0.0) col = outline;                                         // 줄기 바깥 외곽선
		else if (d < 0.034) col = vec3(1.0, 0.96, 1.0);                      // 흰 테두리
		else if (fd > 0.62) col = vec3(0.82, 0.56, 1.0);                     // 라일락
		else if (fd > 0.30) col = vec3(0.56, 0.26, 0.90);                    // 보라
		else col = vec3(0.30, 0.11, 0.56);                                   // 짙은 보라
	}
	if (spark > 0.5 && d >= 0.0) col = vec3(0.80, 0.90, 1.0);
	ALBEDO = col;
}
"""

## 2026-11-15: 포탈을 캐릭터·소품과 같은 PixelLab 도트 그림으로 그린다(셰이더 그림은 그림이 없을 때만 쓴다).
## 카메라를 향하는 판에 가장 가까운 텍셀로 찍고, 밝은 픽셀만 6fps로 깜빡여 에너지가 살아 있게 한다.
## 2026-11-15 사용자 선택: 서쪽·북쪽 모두 PixelLab 세로 균열 그림(가로로 늘이거나 돌린 판은 픽셀이 뭉개져 버림).
## 2026-11-16 사용자 선택: PixelLab 후보 2번(불규칙하게 찢어진 구멍, 원본 D:/game-art/polish_pixellab/out/portal_irr_e.png).
## 이전 세로 균열(portal_rift_north.png)은 되돌릴 때를 위해 남겨 둔다.
const PORTAL_ART := "res://assets/production/frontier/portal_tear.png"
## 그림 아래쪽 땅 높이: 판 가운데가 땅에서 높이×PORTAL_LIFT 위(0.5면 그림 아래 끝이 땅). 아래 3%만 살짝 묻는다.
const PORTAL_LIFT := 0.47
const PORTAL_ART_NORTH := PORTAL_ART
## 2026-11-16 사용자 확정: 1번 불탄 종이 테두리 + PixelLab 일렁임 프레임(바깥 검은 불가사리 테두리는 사용자 요청으로 지움, 원본 D:/game-art/polish_pixellab/out/portal_tear_anim_withrim.png).
## 0번 프레임이 PORTAL_ART와 같은 자리·크기라 출현 가장자리 계산(_rift_edges)은 PORTAL_ART로 그대로 한다.
const PORTAL_ANIM := "res://assets/production/frontier/portal_tear_anim.png"
const PORTAL_ANIM_FRAMES := 8
const PORTAL_ANIM_FPS := 6.0
const PORTAL_SPRITE_SHADER := """
shader_type spatial;
render_mode unshaded,cull_disabled;
uniform sampler2D art : source_color, filter_nearest;
uniform vec2 texels = vec2(400.0, 400.0);
uniform float frames = 1.0;     // 띠 그림의 프레임 수(1이면 정지 그림)
uniform float fps = 6.0;
uniform float phase = 0.0;      // 포탈마다 프레임을 어긋나게
float hash(vec2 c){ return fract(sin(dot(c, vec2(127.1, 311.7))) * 43758.5453); }
void vertex(){
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}
void fragment(){
	float f = mod(floor(TIME * fps + phase), frames);
	vec2 uv = vec2((f + clamp(UV.x, 0.0, 0.9999)) / frames, UV.y);
	vec4 c = texture(art, uv);
	if (c.a < 0.5) discard;
	vec2 cell = floor(UV * texels);
	float t = floor(TIME * 6.0);
	float l = dot(c.rgb, vec3(0.299, 0.587, 0.114));
	vec3 col = c.rgb;
	// 2026-11-21 사용자 참고 그림(검은 구멍 + 자홍 번개 테두리): 안쪽 보라는 거의 검게, 테두리는 더 진하고 밝게.
	if (l < 0.42) col = mix(vec3(0.012, 0.004, 0.028), col * 0.45, smoothstep(0.06, 0.42, l) * 0.55);
	else col = min(mix(col, vec3(1.0, 0.45, 1.0), 0.35) * 1.25, vec3(1.0));
	// 밝은 에너지 픽셀은 한 단계씩 밝아졌다 어두워지며 일렁인다(픽셀 단위, 흐림 없음)
	if (l > 0.55 && hash(cell + vec2(t * 0.37, t)) > 0.78) col = min(col * 1.25 + vec3(0.06), vec3(1.0));
	// 어두운 심연에는 드물게 별 한 칸이 반짝인다
	if (l < 0.10 && hash(cell * 1.7 + t * 0.11) > 0.9965) col = vec3(0.80, 0.84, 1.0);
	ALBEDO = col;
}
"""

## 2026-11-21 사용자 참고 그림(밤하늘을 찢은 검은 구멍에서 사방으로 뻗는 자홍 번개): 균열 뒤에 겹치는 빛무리·번개 판.
## 덧셈 합성이라 검은 곳은 아무것도 더하지 않는다. 균열 그림과 같은 도트 크기로 끊어 그린다.
const RIFT_GLOW_SHADER := """
shader_type spatial;
// 이 월드는 반투명 물체가 그려지지 않으므로(2026-11-21 확인) 불투명 픽셀 + 디더링으로 빛무리를 낸다(도트 느낌에도 맞다).
render_mode unshaded, cull_disabled;
uniform vec2 cells = vec2(600.0, 600.0);
uniform float rim = 0.30;       // 구멍 반지름(판 가운데에서 가장자리까지 1)
uniform float seed = 0.0;
uniform float bolts = 22.0;
float h1(float n){ return fract(sin(n * 127.1 + seed * 311.7) * 43758.5453); }
float bayer(vec2 c){
	vec2 m = mod(c, 4.0);
	float i = m.x + m.y * 4.0;
	// 4x4 Bayer 행렬
	float t[16] = float[16](0.,8.,2.,10.,12.,4.,14.,6.,3.,11.,1.,9.,15.,7.,13.,5.);
	return (t[int(i)] + 0.5) / 16.0;
}
void vertex(){
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	// 균열 그림보다 살짝 뒤에 둬 구멍 가장자리 아래로 빛이 이어지게 한다
	VERTEX.z -= 6.0;
}
void fragment(){
	vec2 cell = floor(UV * cells);
	vec2 p = ((cell + 0.5) / cells - 0.5) * 2.0;
	float r = length(p);
	if (r < rim * 0.55) discard;
	float a = atan(p.y, p.x);
	vec3 col = vec3(0.0);
	bool hit = false;
	// 사방으로 뻗는 번개: 갈래마다 잠깐 켜졌다 꺼지고, 켜질 때마다 각도·길이가 바뀐다
	for (int i = 0; i < 24; i++) {
		float fi = float(i);
		if (fi >= bolts) break;
		float rate = 1.4 + h1(fi) * 2.2;
		float epoch = floor(TIME * rate + h1(fi + 3.0) * 10.0);
		if (h1(epoch * 13.1 + fi * 7.7) < 0.5) continue;
		if (r < rim * 0.95) continue;
		float ang = h1(epoch * 3.7 + fi * 1.3) * 6.2832;
		float len = rim * 1.3 + h1(epoch * 5.1 + fi) * (0.82 - rim * 1.3);
		if (r > len) continue;
		// 꺾인 선: 반지름을 마디로 나눠 마디마다 옆으로 튀고, 마디 안에서는 곧게 이어진다
		float seg = floor(r * 28.0);
		float k0 = (h1(seg * 1.7 + epoch * 0.9 + fi * 9.1) - 0.5);
		float k1 = (h1((seg + 1.0) * 1.7 + epoch * 0.9 + fi * 9.1) - 0.5);
		float jag = mix(k0, k1, fract(r * 28.0)) * 0.05 / max(r, 0.3);
		float da = a - ang - jag;
		float d = abs(atan(sin(da), cos(da))) * r;
		float w = (0.8 + 1.0 * (1.0 - r)) * 2.0 / cells.x;   // 굵기: 1~2칸
		float fade = 1.0 - smoothstep(len * 0.55, len, r);
		if (d < w && fade > bayer(cell + 1.0) * 0.8) { col = vec3(1.0, 0.85, 1.0); hit = true; }
		else if (!hit && d < w * 2.6 && fade * 0.7 > bayer(cell)) { col = vec3(0.80, 0.25, 0.98); hit = true; }
	}
	if (!hit) {
		// 테두리 바깥으로 번지는 자홍 빛무리: 멀어질수록 디더 점이 성겨진다
		// 가장자리는 각도마다 길이가 달라 불규칙하게 번진다
		float reach = rim * (0.28 + 0.22 * h1(floor(a * 9.0) + 40.0) + 0.06 * sin(TIME * 1.7 + a * 5.0));
		float halo = clamp(1.0 - (r - rim * 0.78) / (reach + rim * 0.22), 0.0, 1.0);
		float pulse = 0.85 + 0.15 * sin(TIME * 2.3);
		float v = halo * halo * halo * pulse;
		if (v * 0.85 <= bayer(cell)) discard;
		col = mix(vec3(0.30, 0.04, 0.42), vec3(0.85, 0.30, 1.0), smoothstep(0.55, 1.0, v));
	}
	ALBEDO = col;
}
"""
## 빛무리·번개 판 크기(균열 높이 배)와 구멍 반지름(판 반폭 기준).
const RIFT_GLOW_SCALE := 2.8
const RIFT_GLOW_RIM := 0.30

## 포탈 판의 가로/세로 비율(세로로 긴 균열).
const PORTAL_ASPECT := 0.95

static func make_vortex(parent: Node3D, label: String, pos: Vector3, height: float, art: String = PORTAL_ART) -> MeshInstance3D:
	if ResourceLoader.exists(art):
		return _make_portal_sprite(parent, label, pos, height, art)
	var shader := Shader.new()
	shader.code = VORTEX_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = shader
	# 픽셀 한 칸 = 2.5유닛: 최대 줌아웃에서도 칸이 화면 3픽셀쯤 되어 도트로 읽힌다
	mat.set_shader_parameter("px", clampf(height / 2.5, 96.0, 320.0))
	mat.set_shader_parameter("aspect", PORTAL_ASPECT)
	mat.set_shader_parameter("seed", fmod(absf(pos.x) * 0.013 + absf(pos.z) * 0.007, 1.0))
	var quad := QuadMesh.new()
	quad.size = Vector2(height * PORTAL_ASPECT, height)
	quad.center_offset = Vector3(0, height * 0.40, 0)
	var core := MeshInstance3D.new()
	core.name = label
	core.mesh = quad
	core.material_override = mat
	core.position = pos + Vector3(0, 0.5, 0)
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	core.extra_cull_margin = height
	parent.add_child(core)
	return core

static func _make_portal_sprite(parent: Node3D, label: String, pos: Vector3, height: float, art: String) -> MeshInstance3D:
	var tex := load(art) as Texture2D
	var shader := Shader.new()
	shader.code = PORTAL_SPRITE_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = shader
	var frame_size := Vector2(tex.get_size())
	if art == PORTAL_ART and ResourceLoader.exists(PORTAL_ANIM):
		var strip := load(PORTAL_ANIM) as Texture2D
		if strip != null and strip.get_height() == tex.get_height() and strip.get_width() == tex.get_width() * PORTAL_ANIM_FRAMES:
			mat.set_shader_parameter("frames", float(PORTAL_ANIM_FRAMES))
			mat.set_shader_parameter("fps", PORTAL_ANIM_FPS)
			mat.set_shader_parameter("phase", float(absi(label.hash()) % PORTAL_ANIM_FRAMES))
			tex = strip
	mat.set_shader_parameter("art", tex)
	mat.set_shader_parameter("texels", frame_size)
	var aspect := frame_size.x / frame_size.y
	var quad := QuadMesh.new()
	quad.size = Vector2(height * aspect, height)
	# 북쪽 그림은 아래 9%가 바닥 빛 원판이라 땅에 묻는다. 서쪽(옆으로 눕힌) 그림은 원판이 없어 거의 묻지 않는다.
	quad.center_offset = Vector3(0, height * PORTAL_LIFT, 0)
	var core := MeshInstance3D.new()
	core.name = label
	core.mesh = quad
	core.material_override = mat
	core.position = pos + Vector3(0, 0.5, 0)
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	core.extra_cull_margin = height
	parent.add_child(core)
	_add_rift_glow(core, height, frame_size.y, quad.center_offset)
	return core


static func _add_rift_glow(core: MeshInstance3D, height: float, texel_rows: float, center: Vector3) -> void:
	var shader := Shader.new()
	shader.code = RIFT_GLOW_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = shader
	var side := height * RIFT_GLOW_SCALE
	var cells := texel_rows * RIFT_GLOW_SCALE
	mat.set_shader_parameter("cells", Vector2(cells, cells))
	mat.set_shader_parameter("rim", RIFT_GLOW_RIM)
	mat.set_shader_parameter("seed", fmod(absf(core.position.x) * 0.017 + absf(core.position.z) * 0.011, 1.0))
	var quad := QuadMesh.new()
	quad.size = Vector2(side, side)
	quad.center_offset = center
	var glow := MeshInstance3D.new()
	glow.name = "RiftGlow"
	glow.mesh = quad
	glow.material_override = mat
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glow.extra_cull_margin = side
	core.add_child(glow)

func _abyss() -> void:
	var portal := get_parent().get_node("DistantPortal") as Node3D
	for child in portal.get_children(): child.free()
	portal.position = WorldCoords3D.to_world_xz(MapLayout3D.outer_spawn_candidates()["west"]) + Vector3(-240, 0, 0)
	var tear := MeshInstance3D.new()
	tear.name = "AbyssCore"
	var surface := QuadMesh.new()
	surface.size = Vector2(208, 148)
	surface.center_offset = Vector3(0, 45, 0)
	tear.mesh = surface
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/west_sky_rift.gdshader")
	tear.material_override = mat
	tear.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	portal.add_child(tear)
	# The mouth leans back into the frontier and opens toward the southeast road.
	tear.rotation = Vector3(deg_to_rad(-17.0), WEST_DAY_YAW, 0.0)
	_west_threshold = Vector3(WorldCoords3D.WEST_GATE_THRESHOLD_X, 0.0, portal.global_position.z)
	tear.global_position = _west_threshold
	_west_tear = tear
	_bind_rift_camera.call_deferred()
	if preload("res://scripts/frontier_3d.gd").NORTH_PORTAL:
		var north := WorldCoords3D.to_world_xz(MapLayout3D.outer_spawn_candidates()["north"])
		make_vortex(self, "NorthVortex", north, 420.0, PORTAL_ART_NORTH)

const WALKABLE_WEST_X := -WorldCoords3D.WORLD_HALF_UNITS + 8.0
const WEST_DAY_YAW := deg_to_rad(85.0)
const WEST_NIGHT_YAW := deg_to_rad(88.0)
var _west_tear: MeshInstance3D
var _west_threshold := Vector3.INF


func _bind_rift_camera() -> void:
	# 타입(CameraController3D)을 쓰지 않는다: 이 스크립트를 미리 불러오는 -s 테스트에서 카메라 스크립트가
	# 자동 로드(GameTime) 등록 전에 컴파일되어 "Identifier not found: GameTime"으로 깨지던 원인.
	var camera: Node = get_tree().get_first_node_in_group("camera_controller_3d")
	if camera != null and camera.has_signal("view_pitch_changed"):
		camera.view_pitch_changed.connect(_align_west_rift.bind(camera))
		_align_west_rift(camera)


func _align_west_rift(camera: Node) -> void:
	var day: float = camera.get("day_pitch_degrees")
	var span: float = float(camera.get("night_pitch_degrees")) - day
	var blend := 0.0 if is_zero_approx(span) else clampf((float(camera.get("pitch_degrees")) - day) / span, 0.0, 1.0)
	_west_tear.rotation.y = lerpf(WEST_DAY_YAW, WEST_NIGHT_YAW, blend)


func west_rift_exit(z: float, margin := 2.0) -> Vector3:
	if not _west_threshold.is_finite():
		return Vector3.INF
	# Intersection of the fixed mouth plane and ground at this spawn lane.
	var x := _west_threshold.x - (z - _west_threshold.z) / tan(_west_tear.rotation.y)
	return Vector3(maxf(WALKABLE_WEST_X, x + margin), 0.0, z)


func _rift_aspect() -> float:
	var tex := load(PORTAL_ART) as Texture2D
	return float(tex.get_width()) / float(tex.get_height()) if tex != null else 0.5


## 북쪽 균열: 그림이 출현 지점 바로 위에 서 있으므로 그 발밑(연못) 앞쪽 땅. 폭은 그림 폭의 일부.
func north_rift_exit(t: float) -> Vector3:
	var north := WorldCoords3D.to_world_xz(MapLayout3D.outer_spawn_candidates()["north"])
	var half := 420.0 * _rift_aspect() * 0.28
	return north + Vector3(lerpf(-half, half, clampf(t, 0.0, 1.0)), 0.0, 6.0)
