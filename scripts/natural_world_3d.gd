extends Node3D
## Fixed environment dressing. All blockers use the existing resource collision
## layer, so placement and the canonical navigation baker see the same geometry.

const CLEARING := MapLayout3D.DEFENSE_PLAINS
const RIDGE_X := MapLayout3D.WESTERN_RIDGE_X
const CORRUPTION_EDGE := MapLayout3D.CORRUPTION_EDGE_X
const RIVER_END := WorldCoords3D.WORLD_HALF_UNITS + 5
const SEED := 731904
const PIXEL_TREE := preload("res://scripts/pixel_tree_visual_3d.gd")
const MAP_ART := preload("res://scripts/map_pixel_art_3d.gd")
const MAP_ZONES := preload("res://scripts/map_zones_3d.gd")
var rng := RandomNumberGenerator.new()
var models: Dictionary = {}
var bounds: Dictionary = {}
var forest_count := 0
var terrain_material: ShaderMaterial
var _cover := ImageTexture.new()
var river_collision: SurfaceTool

func _ready() -> void:
	name = "NaturalWorld3D"
	add_to_group("natural_world_3d")
	rng.seed = SEED
	_fill_rng.seed = SEED + 77
	_ground()
	_river()
	_forests()
	_plains_groves()
	_outer_forests()
	_rocklands()
	_corruption()
	_abyss()
	var zones := MAP_ZONES.new()
	zones.world = self
	add_child(zones)
	var camp := preload("res://scripts/lumber_camp_site_3d.gd").new()
	camp.position = Vector3(LUMBER_CAMP.x, 0, LUMBER_CAMP.y)
	add_child(camp)
	var frontier := preload("res://scripts/frontier_3d.gd").new()
	frontier.world = self
	add_child(frontier)
	var northern_terrain := preload("res://scripts/northern_terrain_3d.gd").new()
	northern_terrain.name = "NorthernTerrain"
	add_child(northern_terrain)
	northern_terrain.build(self, terrain_material)
	# TownFill is created later in the same frame. Share one mask across all receiving materials.
	if DisplayServer.get_name() != "headless":
		_paint_ground_cover.call_deferred()


func _paint_ground_cover() -> void:
	if is_inside_tree():
		preload("res://scripts/woodland_shade_3d.gd").new().paint(get_parent(), _cover)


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


static func river_x(z: float) -> float:
	return 336.0 + sin(z * 0.016 / 3.0) * 81.0 + sin(z * 0.033 / 3.0 + 0.7) * 27.0

static func river_width(z: float) -> float:
	return 26.0 + 8.0 * sin(z * 0.021 / 3.0 + 1.0)

## 장식용 지류는 tributary.gdshaderinc와 같은 곡선에서 합류한다.
static func tributary_center(z: float) -> float:
	var creek := FortressLayout3D.STREAM
	return lerpf(creek.x + creek.y * sin(z * creek.z), river_x(z), smoothstep(290.0, 565.0, absf(z)))


## Only for decorative plants and stones. Harvestables and solid trunks have their own placement rules.
static func clear_for_foliage(point: Vector2, margin: float) -> bool:
	if point.x > 145.0:
		if absf(point.x - river_x(point.y)) < river_width(point.y) * 0.5 + margin:
			return false
		if absf(point.y) < 565.0 and absf(point.x - tributary_center(point.y)) < FortressLayout3D.STREAM_HALF + margin:
			return false
	var clearance := 4.5 + margin
	if point.x > -24.0 and point.x < 145.0 and point.y > 280.0 and point.y < 730.0:
		if MAP_ZONES.trail_distance(point, MAP_ZONES.SOUTH_TRAIL) < clearance:
			return false
	if point.x > 258.0 and point.x < 534.0 and point.y > -630.0 and point.y < 20.0:
		if MAP_ZONES.trail_distance(point, MAP_ZONES.DUNGEON_TRAIL) < clearance:
			return false
	return true


## 왕도가 큰 강을 건너는 나무다리(MapZones3D)의 중심 z. 다리는 동서로 곧게 놓인다.
const ROYAL_BRIDGE_Z := 12.0
## 걸어서 건너는 자리. 왕도 여울은 다리 둘레 z 5~20만 연다(2026-12-11, 다리 옆 깊은 물로 건너지 않게).
## 강 충돌은 z 5칸 단위 조각이라 경계도 5의 배수에 맞추고, 길찾기 절개는 다리 폭(아래 _river)에 맞춘다.
static func is_ford(z: float) -> bool:
	return absf(z - 12.5) < 7.5 or absf(z - 350.0) < 15.0

func _ground() -> void:
	var shader := Shader.new()
	shader.code = """
	shader_type spatial;
	render_mode cull_disabled, specular_disabled;
	varying vec3 world;
	varying vec3 massif_normal;
	uniform sampler2D terrain_noise : filter_linear_mipmap, repeat_enable;
	uniform vec3 stream;
	uniform float stream_half;
	uniform vec3 stream_water : source_color;
	uniform vec3 stream_light : source_color;
	#include "res://assets/production/tributary.gdshaderinc"
	#include "res://shaders/woodland_shade.gdshaderinc"
	#include "res://shaders/meadow.gdshaderinc"
	#include "res://shaders/trail_verge.gdshaderinc"
	float noise(vec2 p){return texture(terrain_noise,p*.025).r;}
	// 2026-11-08 컨셉아트 색감: 마을 바닥과 같은 PixelLab 풀·흙 그림을 맵 전체에 깐다.
	uniform sampler2D tex_grass : source_color, filter_nearest, repeat_enable;
	uniform sampler2D tex_dirt : source_color, filter_nearest, repeat_enable;
	uniform float grass_units = 4.0;
	uniform vec3 grass_tint = vec3(1.0);
	uniform float wall_x = -850.0;
	uniform float wall_z = -660.0;
	uniform float north_end = 340.0;
	uniform vec2 portal_w;
	uniform vec2 west_threshold;
	uniform vec2 portal_n;
	uniform float north_corrupt = 1.0;
	uniform int ridge_mode = 0;
	#include "res://assets/production/northern_terrain/frontier_surface.gdshaderinc"
	float north_pass_x(float z) {
		float distance_north = max(0.0,-z-1152.0);
		float bend = 46.0*sin(distance_north*.0063)-35.0*(1.0-cos(distance_north*.0049))
			+8.0*sin(distance_north*.0091);
		return mix(-20.8,-18.0,smoothstep(363.6,470.0,-z))+smoothstep(0.0,145.0,distance_north)*bend;
	}
	void vertex() {
		world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		massif_normal = MODEL_NORMAL_MATRIX * NORMAL;
		if (ridge_mode == 1 || ridge_mode == 2) {
			VERTEX.y += split_stone(world, normalize(massif_normal), terrain_noise);
			world = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
		}
	}
	void fragment(){
	if (ridge_mode != 0 && world.y < .06) discard;
	if (ridge_mode == 1 && world.z < -1165.0 + sin(world.x * .041) * 1.7) discard;
	vec2 p=world.xz/3.0;
	float n=noise(p*.045)*.65+noise(p*.12)*.35;
	float fine=noise(world.xz*2.8);
	vec3 grass=texture(tex_grass, world.xz / grass_units).rgb*mix(.86,1.1,n)*grass_tint;
	grass=mix(grass, grass*vec3(1.1,1.06,.82), smoothstep(.55,.8,n)*.5);
	float rx = river_axis(world.z);
	float rw = river_half_width(world.z)*2.;
	vec3 dirt_sample=texture(tex_dirt, world.xz / 43.0).rgb;
	vec3 dirt=dirt_sample*mix(.85,1.05,n);
	float bank=1.0-smoothstep(rw*.5+2.0,rw*.5+9.0,abs(world.x-rx)+noise(p*.2)*2.0);
	if (ridge_mode == 0 || (ridge_mode == 2 && world.y < 22.0)) {
		grass = meadow_paint(world.xz, grass, terrain_noise, 0.);
		if (bank > 0.) grass = wet_margin(world.xz, abs(world.x-rx) - rw*.5, grass, dirt_sample, 5.7);
	}
	// 전선: 바깥 관문에서 마을까지 이어지는 밟힌 흙 띠(서쪽·북쪽)와 관문 길
	float wn=(n-.5)*90.0;
	if (world.x < -230.) grass = west_verge(grass,world.xz,terrain_noise,dirt_sample);
	float nfront=smoothstep(-560.0,-640.0,world.z+wn*.6)*(1.0-smoothstep(north_end-40.0,north_end,world.x))*north_corrupt;
	grass=mix(grass,dirt,nfront*.8);
	float bend = sin((world.x-wall_x)*.027) * 3.4 * (1.0-smoothstep(wall_x-8.0,wall_x+4.0,world.x));
	float road_w=(world.x<-300.0)?1.0-smoothstep(3.4,6.8,abs(world.z-18.0-bend)+(fine-.5)*3.4):0.0;
	grass=mix(grass,dirt*.78,road_w*(1.-smoothstep(-715.,-668.,world.x)));
	if (ridge_mode == 0) grass = field_road(grass,world.xz,terrain_noise,dirt_sample);
	// 남쪽 끝: 마른 풀
	float dry=smoothstep(600.0,820.0,world.z+wn)*.35;
	grass=mix(grass,dirt*1.05,dry);
	// 성벽 너머 = 오염지대(잿빛 땅, 포탈 쪽으로 갈수록 보랏빛, 빛나는 균열)
	float front_x=wall_x+68.0*cos((world.z-18.0)*.011)+38.0*sin(world.z*.024);
	float cw=1.0-smoothstep(-84.0,75.0,world.x-front_x+wn*.77);
	float cnz=(1.0-smoothstep(wall_z-8.0,wall_z+1.0,world.z+(fine-.5)*5.0))*(1.0-smoothstep(north_end-6.0,north_end+6.0,world.x))*north_corrupt;
	float dead=max(cw,cnz);
	dead=max(dead,(1.0-smoothstep(28.0,62.0,length(world.xz-vec2(501.0,-614.0))+wn*.4))*.8*north_corrupt);
	float near_p=1.0-smoothstep(35.0,330.0,length(world.xz-west_threshold));
	float near_n=1.0-smoothstep(35.0,220.0,length(world.xz-portal_n));
	float near=max(near_p,near_n);
	// 2026-11-13: 매끈한 그라데이션 + 네온 선이 다른 지형(픽셀 그림)과 따로 놀아서 다시 만듦.
	// 바탕 = 흙 그림을 잿빛 보라로 물들인 것(풀과 같은 픽셀 결), 균열 = 2px 격자에 맞춘 어두운 틈, 빛은 포탈 근처에서만.
	vec3 dtex=dirt_sample;
	float dl=dot(dtex,vec3(.299,.587,.114));
	vec3 ash=vec3(.58,.51,.62)*(dl*1.9)*mix(.76,1.0,n);
	ash=mix(ash,vec3(.42,.27,.55)*(dl*1.9),near*.55);
	float patch=smoothstep(.56,.62,noise(world.xz*.21+7.0));
	ash*=mix(1.0,.80,patch);
	vec2 q=floor(world.xz*4.0)/4.0;
	float c1=noise(q*.09)*.8+noise(q*.3)*.2;
	float cd=abs(c1-.5);
	float crack=step(cd,.007);
	float crack_edge=step(cd,.016)-crack;
	vec2 dpw=q-portal_w; vec2 dpn=q-portal_n;
	float rw_=length(dpw); float rn_=length(dpn);
	// 포탈 둘레: 그을린 검은 테두리 + 갈라진 굵은 맥(포탈에서 멀어지면 가늘어지고 꺼진다)
	float scorch=max(1.0-smoothstep(150.0,210.0,rw_+(fine-.5)*10.0),1.0-smoothstep(90.0,130.0,rn_+(fine-.5)*8.0));
	// Broken shelves on the western rim, with narrow seams between exposed plates.
	float shelf = noise(q * vec2(.025,.055)) + (fine-.5)*.12;
	float shelf_mask = smoothstep(.42,.58,shelf) * near_p;
	ash = mix(ash, ash * vec3(.69,.67,.77), shelf_mask);
	// Parallel faults run out of the rift and taper into the ash plain.
	vec2 fault_pos = q-west_threshold;
	float trace = abs(abs(fault_pos.y+20.0*sin(fault_pos.x*.012)+wn*.18+(noise(q*.18)-.5)*8.0) - (26.0+max(fault_pos.x,0.0)*.31));
	float fault = 1.0-smoothstep(1.0,9.0,trace);
	ash=mix(ash,vec3(.14,.12,.15)*(dl+.3),fault*near_p*.80);
	float vein=(1.0-smoothstep(.35,1.5,trace))*near_p*smoothstep(.5,.68,shelf)*.36;
	// Shallow strata break open into the two existing faults. Keep the entire
	// spawn band open, with only a thin ash glaze over the travelled ground.
	if (world.x < -712. && dead > .025) {
		vec2 rock_uv = vec2(q.x+.37*q.y, q.y-.24*q.x);
		float bedrock = texture(terrain_noise, rock_uv/vec2(237.,104.)).r;
		float shards = texture(terrain_noise, rock_uv/vec2(74.,91.)).r;
		float splinters = texture(terrain_noise,q*.112).r;
		float t = .53*bedrock+.32*shards+.15*splinters;
		float belt = smoothstep(7.,26.,abs(fault_pos.y)) * smoothstep(.0,.91,dead);
		float scrapes = smoothstep(.34,.69,t + fault*.076);
		float seam = abs(fract((rock_uv.y+13.1*bedrock+3.6*shards)*.046)-.5);
		float gouge = (1.-smoothstep(.012,.039,seam)) * smoothstep(.41,.56,shards);
		float lift = floor(clamp(t*1.18,0.,1.)*6.)/6.;
		vec3 slate = mix(vec3(.056,.047,.073),vec3(.229,.194,.256),lift);
		slate = mix(slate,vec3(.117,.057,.177),near_p*.41);
		slate *= 1.04 - .48*gouge - .137*step(.68,shards);
		slate = mix(slate,vec3(.277,.227,.31),step(.73,splinters)*.61);
		float flake = smoothstep(.354,.587,scrapes+.22*step(.66,shards));
		ash = mix(ash,slate,belt*(.39+.45*flake));
		// The pale lip faces the rift. Its lower edge stays in shade.
		ash *= 1. + .23*belt*(1.-smoothstep(.019,.075,abs(t-.537)))*step(.5,splinters);
		ash *= 1. - .31*belt*step(.494,t)*(1.-step(.542,t));
		vein += (1.-smoothstep(.2,2.3,trace))*near_p*step(.34,shards)*.186;
	}
	vec3 terrain = mix(grass, ash, dead);
	terrain=mix(terrain,terrain*.5,crack_edge*dead);
	terrain=mix(terrain,vec3(.07,.05,.10),crack*dead);
	terrain=mix(terrain,vec3(.09,.06,.12),scorch*.8*dead);
	// Ash gathers at the shoulders of the old approach, leaving its worn bed visible.
	float track = road_w * cw * (1.0-smoothstep(-325.0,-300.0,world.x));
	terrain = mix(terrain, mix(ash,dirt*.63,.30),track*.72);
	float lit=max(step(rw_+(fine-.5)*14.0,300.0),step(rn_+(fine-.5)*10.0,190.0));
	// 서 있는 균열 발밑: 땅에 비친 보랏빛 웅덩이(2단계)
	float pool=max(1.0-length(dpw*vec2(.12,1.0))/36.0,1.0-length(dpn*vec2(.12,1.0))/22.0)+(fine-.5)*.25;
	terrain=mix(terrain,vec3(.30,.13,.48),step(.05,pool)*dead*.75*cnz);
	terrain=mix(terrain,vec3(.46,.24,.72),step(.72,pool)*dead*.7*cnz);
	lit *= mix(1.0,.16,cw);
	vec3 glow=vec3(.55,.20,.85)*(crack*lit*.8+vein*.9)*dead;
	terrain=mix(terrain,vec3(.50,.24,.74),clamp(crack*lit+vein,0.0,1.0)*dead*.9);
	glow*=.35;
	float tributary = abs(world.x - tributary_x(world.z, stream));
	if (abs(world.z) < 565.0) {
		if (tributary < stream_half + 7.) terrain = wet_margin(world.xz, tributary-stream_half, terrain, dirt_sample, 3.9);
		if (tributary < stream_half) terrain = tributary_water(world.x - tributary_x(world.z, stream), stream_half, world.z, stream_water, stream_light, TIME);
	}
	vec2 foot = world.xz-west_threshold;
	// Let the ash terrain continue behind the tear with dry, unlit rock.
	float hinterland = 1.0-smoothstep(-44.0,0.0,foot.x+(n-.5)*16.0);
	float strata = noise(vec2(q.x*.095+q.y*.04,q.y*.026));
	float shale = dl * (.82+.22*n+.18*smoothstep(.36,.58,strata)) * (1.0-.20*crack_edge);
	shale *= 1.0-.19*(1.0-smoothstep(.008,.05,abs(strata-.48)));
	terrain=mix(terrain,shale*vec3(.65,.62,.60),hinterland);
	glow*=1.0-hinterland;
	float reflection = 1.0 - smoothstep(3.0, 34.0, length(foot * vec2(0.65,1.5)) + (n-.5)*6.0);
	// A broad ash causeway tapers toward the occupied valley. Broken shoulders
	// and dark wheel ruts make the approach legible at tactical zoom.
	float lane_z = bend + 6.0*sin(max(foot.x,0.)*.024)*exp(-abs(foot.x)*.004);
	float approach = 1.0-smoothstep(230.,390.,length(foot*vec2(1.,1.45)));
	float width = mix(5.,11.,1.-smoothstep(10.,220.,abs(foot.x)));
	float lateral = abs(foot.y-lane_z);
	float road = (1.-smoothstep(width*.55,width+4.,lateral+(n-.5)*7.))*approach*smoothstep(-28.,-1.,foot.x);
	vec3 ballast = mix(ash,dirt*vec3(.86,.79,.76),.66);
	float ruts=1.-smoothstep(.35,1.35,abs(lateral-width*.31)+(fine-.5)*.7);
	terrain=mix(terrain,ballast*(1.-ruts*.22),road*.76);
	if (foot.x > 3. && foot.x < 472. && lateral < 28.) {
		float clay = texture(terrain_noise, q/58.+.071).r;
		float grit = texture(terrain_noise, q/10.2).r;
		float spread = smoothstep(4.,31.,foot.x) * (1.-smoothstep(386.,472.,foot.x));
		float berm = lateral / max(4.,width) + (clay-.5)*.37 + (grit-.5)*.19;
		float line = 1.-smoothstep(.057,.139,abs(berm-.46));
		float step_wear = (1.-smoothstep(.5,1.17,berm))*spread;
		float mud = floor(mix(clay,grit,.39)*5.)*.2;
		terrain = mix(terrain, mix(ash*.812, dirt*vec3(.94,.74,.827),.74)*(.72+.52*mud),step_wear*.69);
		terrain *= 1. - step_wear*line*.28 - .22*spread*(1.-smoothstep(.041,.169,abs(berm-.93)))*step(.38,clay);
		float pebbles = step(.737,grit)*(.42+.58*smoothstep(.4,.85,berm)) * (1.-smoothstep(1.,1.62,berm));
		terrain = mix(terrain,vec3(.335,.278,.31),pebbles*spread*.67);
	}
	terrain=mix(terrain,dirt*vec3(.92,.78,.89),reflection*.43);
	glow += reflection * vec3(.065,.012,.092);
	float north = -world.z;
	float wheel_span = world.x-north_pass_x(world.z);
	if (north > 355. && abs(wheel_span)<15. && world.y < 2.1) {
		float trail_width = mix(3.3, 9.5, smoothstep(363.6,490.0,north));
		float wiggle = 1.46*sin(north*.037) + .39*sin(north*.092);
		vec4 trail = worn_track(world.xz, wheel_span+wiggle, trail_width, terrain_noise, dirt_sample);
		float opening = smoothstep(355.0,368.0,north)*(1.0-smoothstep(.15,2.1,world.y));
		terrain = mix(terrain,trail.rgb,trail.a*opening*.93);
	}
	float edge_frost = smoothstep(1125.0,1198.0,north)*(1.0-smoothstep(1254.0,1343.0,north));
	float frost_pocket = smoothstep(.53,.78,noise(world.xz*.117+vec2(7.1,2.4)));
	float west_foothill = 1.0-smoothstep(49.0,136.0,abs(world.x+620.0));
	float east_foothill = 1.0-smoothstep(37.0,92.0,abs(world.x-225.0));
	float dust = edge_frost*frost_pocket*max(west_foothill,east_foothill)*(1.0-bank)*.19;
	terrain = mix(terrain,vec3(.50,.53,.53),dust);
	// Continue the rendered river into the unplayable backdrop beyond the
	// last collision strip, without extending the physics or navigation mesh.
	if (ridge_mode == 0 && abs(world.z)>1197. && abs(world.x-rx)<rw*.5) {
		float flow_z = floor(world.z*5.)*.2;
		float lateral_flow = floor((world.x-rx)*6.)/6.;
		terrain = river_course(lateral_flow,rw*.5,flow_z,TIME,0.,0.);
	}
	if (ridge_mode != 0) {
		vec3 surface_position = world;
		if (ridge_mode == 3) surface_position.y *= 2.4;
		vec3 face_normal = exposed_face(world, massif_normal);
		vec3 worn_stone = massif_surface(surface_position, face_normal, terrain, dead, terrain_noise);
		if (ridge_mode == 2 && world.x > 390.) {
			float face = 1.-smoothstep(.65, .97, face_normal.y);
			float foot_slope = max(face, smoothstep(4.,26.,world.y+wn*.079));
			terrain = mix(worn_stone,terrain,(1.-foot_slope)*smoothstep(390.,478.,world.x));
		} else terrain = worn_stone;
		NORMAL = normalize((VIEW_MATRIX * vec4(skylit_slope(face_normal), 0.)).xyz);
		if (ridge_mode == 3) {
			float shelf_stone = smoothstep(1.6, 7.0, world.y + (n-.5)*2.4);
			vec3 limestone = mix(vec3(.20,.22,.205), vec3(.37,.36,.31), floor(fine*5.0)*.25);
			terrain = mix(terrain, limestone, shelf_stone*.66);
		}
		if (ridge_mode == 2 && world.z > -1271. && world.z < -1170. && abs(world.x-rx)<31.) {
			vec4 torrent = headwater_surface(world, terrain, TIME);
			terrain = torrent.rgb;
			NORMAL = normalize(mix(NORMAL,(VIEW_MATRIX * vec4(0.,1.,0.,0.)).xyz,torrent.a*.71));
		}
		glow *= 1.0 - smoothstep(0.0, 13.0, world.y);
	}
	ALBEDO = under_canopy(terrain, world.xz);
	EMISSION = glow;
	ROUGHNESS = ridge_mode == 0 ? .95 : 1.0;
	}
	"""
	var material := ShaderMaterial.new()
	material.shader = shader
	terrain_material=material
	var noise:=FastNoiseLite.new()
	noise.seed=SEED
	noise.frequency=.018
	var texture:=NoiseTexture2D.new()
	texture.width=512
	texture.height=512
	texture.seamless=true
	texture.noise=noise
	material.set_shader_parameter("terrain_noise",texture)
	material.set_shader_parameter("canopy_cover", _cover)
	material.set_shader_parameter("meadow_marks", preload("res://assets/production/landscape/meadow.res"))
	var meadow := GroundTiles3D.use_hq_grass and ResourceLoader.exists(GroundTiles3D.GRASS_HQ)
	material.set_shader_parameter("tex_grass", load(GroundTiles3D.GRASS_HQ if meadow else GroundTiles3D.GROUND_TEXTURES["tex_grass"]))
	material.set_shader_parameter("tex_dirt", load(GroundTiles3D.GROUND_TEXTURES["tex_dirt"]))
	material.set_shader_parameter("grass_units", GroundTiles3D.GRASS_HQ_UNITS if meadow else 4.0)
	material.set_shader_parameter("grass_tint", GroundTiles3D.GRASS_TINT)
	const FRONTIER := preload("res://scripts/frontier_3d.gd")
	material.set_shader_parameter("wall_x", FRONTIER.WALL_X)
	material.set_shader_parameter("wall_z", FRONTIER.WALL_Z)
	material.set_shader_parameter("north_end", river_x(FRONTIER.WALL_Z) - river_width(FRONTIER.WALL_Z) * 0.5 + 2.0)
	var pw := WorldCoords3D.to_world_xz(MapLayout3D.outer_spawn_candidates()["west"]) + Vector3(-240, 0, 0)
	var pn := WorldCoords3D.to_world_xz(MapLayout3D.outer_spawn_candidates()["north"])
	material.set_shader_parameter("portal_w", Vector2(pw.x, pw.z))
	material.set_shader_parameter("west_threshold", Vector2(WorldCoords3D.WEST_GATE_THRESHOLD_X, pw.z))
	# 북쪽 포탈이 없으면 포탈 자리를 멀리 보내 보랏빛·그을림·웅덩이가 생기지 않게 하고, 북쪽 오염 땅도 끈다.
	var north_on: bool = FRONTIER.NORTH_PORTAL
	material.set_shader_parameter("portal_n", Vector2(pn.x, pn.z) if north_on else Vector2(1.0e6, 1.0e6))
	material.set_shader_parameter("north_corrupt", 1.0 if north_on else 0.0)
	material.set_shader_parameter("stream", FortressLayout3D.STREAM)
	material.set_shader_parameter("stream_half", FortressLayout3D.STREAM_HALF)
	material.set_shader_parameter("stream_water", GroundTiles3D.WATER)
	material.set_shader_parameter("stream_light", GroundTiles3D.WATER_LIGHT)
	var ground := get_parent().get_parent().get_node("GroundVisual") as MeshInstance3D
	ground.visible = false
	# Extend the backdrop beyond all gameplay bounds, hiding the rectangular edge.
	var plane := PlaneMesh.new()
	plane.size = Vector2(5000, 5000)
	_mesh("DistantGround", plane, material, Vector3(0, 0, 0))

func _river() -> void:
	river_collision=SurfaceTool.new()
	river_collision.begin(Mesh.PRIMITIVE_TRIANGLES)
	var water := Shader.new()
	water.code = """
	shader_type spatial;
	render_mode cull_disabled, specular_disabled;
	#include "res://assets/production/tributary.gdshaderinc"
	#include "res://shaders/woodland_shade.gdshaderinc"
	uniform vec3 stream;
	uniform float stream_half;
	varying vec3 world;
	void vertex() {
		world = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
	}
	void fragment() {
		float z = floor(world.z*5.)*.2;
		float radius = river_half_width(z);
		float across = floor((UV.x*2.-1.)*radius*6.)/6.;
		float bar = abs(z-350.)+(tributary_noise(world.xz*.137)-.5)*5.8;
		float ford = 1.-smoothstep(8.,16.,bar);
		float shadow = 1.-smoothstep(3.2,5.7,abs(z-12.1));
		vec3 course = river_course(across,radius,z,TIME,0.,ford);
		// The western branch flows into the channel. Carry its surface across
		// the strip boundary instead of drawing a foam line across the mouth.
		if (abs(z)>411. && abs(z)<559. && UV.x<.48) {
			float channel = world.x-tributary_x(z,stream);
			float plume = (1.-smoothstep(3.6,stream_half+.95,abs(channel))) * (1.-smoothstep(.02,.48,UV.x));
			course = mix(course,river_course(channel,stream_half,z,TIME,1.,0.),plume);
		}
		ALBEDO = under_canopy(course, world.xz)*(1.-.22*shadow);
		ROUGHNESS = 1.;
	}
	"""
	var mat := ShaderMaterial.new()
	mat.shader = water
	mat.set_shader_parameter("stream", FortressLayout3D.STREAM)
	mat.set_shader_parameter("stream_half", FortressLayout3D.STREAM_HALF)
	mat.set_shader_parameter("canopy_cover", _cover)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(480):
		var z := -1200.0 + i * 5.0
		var a := Vector3(river_x(z)-river_width(z)*.5, .035, z)
		var b := Vector3(river_x(z)+river_width(z)*.5, .035, z)
		var c := Vector3(river_x(z+5)-river_width(z+5)*.5, .035, z+5)
		var d := Vector3(river_x(z+5)+river_width(z+5)*.5, .035, z+5)
		_triangle(st,a,c,b,Vector2(0,0),Vector2(0,1),Vector2(1,0))
		_triangle(st,b,c,d,Vector2(1,0),Vector2(0,1),Vector2(1,1))
		if absf(z) < RIVER_END and not is_ford(z+2.5):
			_river_block(a,b,c,d)
	st.generate_normals()
	_mesh("MeanderingRiver",st.commit(),mat)
	var body:=StaticBody3D.new()
	body.name="RiverBlock"
	body.collision_layer=CollisionLayers3D.RESOURCE
	body.collision_mask=0
	var shape:=CollisionShape3D.new()
	shape.shape=river_collision.commit().create_trimesh_shape()
	body.add_child(shape)
	add_child(body)
	for interval in [Vector2(-RIVER_END,ROYAL_BRIDGE_Z-2.5),Vector2(ROYAL_BRIDGE_Z+2.5,335),Vector2(365,RIVER_END)]:
		var obstacle:=NavigationObstacle3D.new()
		obstacle.name="RiverNavigationCut"
		obstacle.avoidance_enabled=false
		obstacle.affect_navigation_mesh=true
		obstacle.carve_navigation_mesh=true
		obstacle.height=8.0
		var left:=PackedVector3Array()
		var right:=PackedVector3Array()
		var steps:=int(ceil((interval.y-interval.x)/3.0))
		for j in range(steps+1):
			var z:=lerpf(interval.x,interval.y,float(j)/steps)
			left.append(Vector3(river_x(z)-river_width(z)*.5-.5,0,z))
			right.append(Vector3(river_x(z)+river_width(z)*.5+.5,0,z))
		right.reverse()
		left.append_array(right)
		obstacle.vertices=left
		add_child(obstacle)
	# Use the same position, scale and yaw draws as the original riverbank.
	# The world seed also determines the solid forest trunks created next.
	var shore := preload("res://scripts/riverbank_3d.gd").new()
	shore.name = "Riverbank"
	add_child(shore)
	for i in range(330):
		var z := rng.randf_range(-RIVER_END, RIVER_END)
		if is_ford(z): continue
		var side := -1.0 if i%2==0 else 1.0
		var pos := Vector3(river_x(z)+side*(river_width(z)*.5+rng.randf_range(1.5,5)),0,z)
		shore.add_margin(pos, i % 3 == 0, rng.randf_range(.8, 2.2), rng.randf() * TAU)
	shore.populate(self)

func _forests() -> void:
	# Authored overlapping groves, with scalloped edges and broad unplanted lanes.
	var groves := [Vector3(-40,0,-135),Vector3(40,0,-165),Vector3(160,0,-150),
		Vector3(205,0,-55),Vector3(205,0,65),Vector3(185,0,185),
		Vector3(65,0,180),Vector3(-30,0,155),Vector3(-85,0,205),
		Vector3(-5,0,-245),Vector3(180,0,-255),Vector3(285,0,80),Vector3(30,0,280)]
	for center in groves:
		var batches := _tree_batches()
		var species := PIXEL_TREE.species_at(center.z)
		for i in range(400):
			var angle := rng.randf()*TAU
			var radius := sqrt(rng.randf())*rng.randf_range(80,118)
			var pos: Vector3 = center*3.0+Vector3(cos(angle)*radius,0,sin(angle)*radius*.78)
			if CLEARING.grow(12).has_point(Vector2(pos.x,pos.z)): continue
			if preload("res://scripts/frontier_3d.gd").is_corrupt(Vector2(pos.x,pos.z)) or pos.z < preload("res://scripts/frontier_3d.gd").WALL_Z + 18.0 and pos.x < 330.0: continue
			if absf(pos.x-river_x(pos.z)) < river_width(pos.z)*.5+8: continue
			if in_lumber_camp(Vector2(pos.x,pos.z)): continue
			var height := rng.randf_range(12.0,20.0)
			var pick := rng.randf()
			var variant := species + mini(2, int(pick * 3.0))
			_add_tree(batches, variant, pos, height, 2)
			if WorldCoords3D.is_in_bounds_xz(pos):
				_block(pos,Vector3(1.4,10,1.4),"ForestTrunk")
			if i%5==0:
				_model("veg/bush_common",pos+Vector3(3,0,1),rng.randf_range(1.5,2.5))
		_draw_trees(batches)


func _plains_groves() -> void:
	var local_rng := RandomNumberGenerator.new()
	local_rng.seed = SEED + 1
	var layout := get_parent().get_parent().get_node_or_null("MapLayout") as MapLayout3D
	var routes: Array = []
	if layout != null:
		routes.append_array(layout.APPROACH_ROUTES.values())
		routes.append_array(layout.MAIN_ROADS.values())
	var edge_noise := FastNoiseLite.new()
	edge_noise.seed = SEED + 2
	edge_noise.frequency = 0.025
	var northwest := PackedVector2Array([
		Vector2(-735, -265), Vector2(-585, -315), Vector2(-445, -245),
		Vector2(-305, -218), Vector2(-175, -245), Vector2(-125, -435),
	])
	var southwest := PackedVector2Array([
		Vector2(-740, 265), Vector2(-590, 315), Vector2(-470, 275),
		Vector2(-335, 290), Vector2(-220, 335), Vector2(-120, 450),
	])
	var northeast := PackedVector2Array([
		Vector2(100, -455), Vector2(155, -345), Vector2(220, -255),
	])
	_plant_forest_belt(northwest, Rect2(-795, -540, 735, 435), 76.0, 15, 0, routes, edge_noise, local_rng)
	_plant_forest_belt(southwest, Rect2(-795, 120, 735, 420), 87.0, 15, 3, routes, edge_noise, local_rng)
	_plant_forest_belt(northeast, Rect2(65, -540, 205, 350), 58.0, 25, 0, routes, edge_noise, local_rng)


## 2026-11-08 맵 확장 후 비어 있던 바깥 고리(방어 평원 밖, 성벽 안)를 숲으로 채운다.
## 노이즈로 빽빽한 숲과 빈터를 나누고 길·강·전선·던전·석재 지대·출현 지점은 비운다. 시각 전용(충돌 없음).
func _outer_forests() -> void:
	const FRONTIER := preload("res://scripts/frontier_3d.gd")
	var local_rng := RandomNumberGenerator.new()
	local_rng.seed = SEED + 21
	var layout := get_parent().get_parent().get_node_or_null("MapLayout") as MapLayout3D
	var routes: Array = []
	if layout != null:
		routes.append_array(layout.APPROACH_ROUTES.values())
		routes.append_array(layout.MAIN_ROADS.values())
	var spawns: Array = []
	for k in MapLayout3D.outer_spawn_candidates().values():
		var w := WorldCoords3D.to_world_xz(k)
		spawns.append(Vector2(w.x, w.z))
	var noise := FastNoiseLite.new()
	noise.seed = SEED + 22
	noise.frequency = 0.0065
	var north_end := river_x(FRONTIER.WALL_Z) - river_width(FRONTIER.WALL_Z) * 0.5 + 2.0
	var plains := CLEARING.grow(-20.0)
	var half := WorldCoords3D.WORLD_HALF_UNITS + 60.0
	var batches := _tree_batches()
	for x in range(int(FRONTIER.WALL_X) + 18, int(half), 13):
		for z in range(int(-half), int(half), 13):
			var pt := Vector2(x, z) + Vector2(local_rng.randf_range(-5, 5), local_rng.randf_range(-5, 5))
			if FRONTIER.is_corrupt(pt, north_end) or plains.has_point(pt):
				continue
			if FRONTIER.NORTH_PORTAL and pt.y < FRONTIER.WALL_Z + 18.0 and pt.x < north_end:
				continue
			if not FRONTIER.NORTH_PORTAL and absf(pt.y - FRONTIER.WALL_Z) < 22.0:
				continue  # 북쪽 성벽 바로 앞뒤는 비운다
			if absf(pt.x - FRONTIER.NORTH_GATE_X) < 120.0 and pt.y < -330.0:
				continue
			if pt.x < -300.0 and absf(pt.y - FRONTIER.WEST_GATE_Z) < 200.0:
				continue
			if absf(pt.x - river_x(pt.y)) < river_width(pt.y) * 0.5 + 12.0:
				continue
			if pt.distance_to(MAP_ZONES.DUNGEON_CENTER) < 80.0 or pt.distance_to(Vector2(284, 142)) < 80.0:
				continue
			if pt.x > 100.0 and pt.x < 460.0 and absf(pt.y - 10.0) < 45.0:
				continue
			if FortressLayout3D.in_field(pt, 14.0) or _near_forest_route(pt, routes):
				continue
			var near_spawn := false
			for sp in spawns:
				if pt.distance_to(sp) < 70.0:
					near_spawn = true
			if near_spawn:
				continue
			var d := noise.get_noise_2d(pt.x, pt.y)
			if d < -0.12 or local_rng.randf() > clampf(0.62 + d * 2.0, 0.0, 0.97):
				continue
			if in_lumber_camp(pt):
				continue
			var species := 0 if pt.y < 120.0 + d * 200.0 else 3
			if pt.y > 55.0 and pt.y < 420.0:
				var broadleaf_chance := smoothstep(55.0, 420.0, pt.y + d * 105.0)
				var blend := float(posmod(hash(Vector2i(pt)), 1000)) / 1000.0
				species = 3 if blend < broadleaf_chance else 0
			var size := clampi(local_rng.randi_range(0, 3) - int(d < 0.05), 0, 2)
			_add_tree(batches, species + size, Vector3(pt.x, 0.0, pt.y), (9.0 + size * 4.0) * local_rng.randf_range(0.9, 1.12), 3)
	# Keep the seed and draw order of the other outer groves.
	for variant in batches.size():
		var kept := []
		for tree: Transform3D in batches[variant]:
			var p := Vector2(tree.origin.x, tree.origin.z)
			var dungeon_lane := p.x > 258.0 and p.x < 534.0 and p.y > -630.0 and p.y < 20.0 \
				and MAP_ZONES.trail_distance(p, MAP_ZONES.DUNGEON_TRAIL) < 22.0
			var replaces_south := p.y > 565.0 + 76.0 * sin(p.x * 0.009) and p.y > 500.0
			if dungeon_lane or replaces_south or not clear_for_foliage(p, 4.5):
				forest_count -= 1
			else:
				kept.append(tree)
		batches[variant] = kept
	# Continue the outer treeline behind the northern play boundary. A separate
	# seed preserves the positions of all trees inside the playable forest.
	var rim_rng := RandomNumberGenerator.new()
	rim_rng.seed = SEED + 109
	for x in range(421, 1215, 13):
		for z in range(-1221, -1467, -13):
			var point := Vector2(x, z) + Vector2(rim_rng.randf_range(-5., 5.), rim_rng.randf_range(-5., 5.))
			var grain := noise.get_noise_2dv(point)
			var ridge := 1311.0 + 71.*sin(point.x*.018) + 47.*sin(point.x*.041) + 34.*grain
			var fade := 1.0 - smoothstep(ridge - 84., ridge + 47., -point.y)
			fade *= smoothstep(418.0, 524.0, point.x)
			if grain < -0.12 or rim_rng.randf() > fade * clampf(.6 + grain*2., .0, .965):
				continue
			for j in 3:
				var tip := point + Vector2.from_angle(rim_rng.randf_range(-PI,PI)) * rim_rng.randf_range(.6,6.4)
				var size := rim_rng.randi_range(0,2)
				var h := (9.0 + 4.0*size) * rim_rng.randf_range(.87,1.12)
				batches[size].append(Transform3D(Basis.from_scale(Vector3.ONE*h),Vector3(tip.x,0.,tip.y)))
				forest_count += 1
	_draw_trees(batches)
	var south_spawn := WorldCoords3D.to_world_xz(MapLayout3D.outer_spawn_candidates()["south"])
	_southern_woodland(routes, Vector2(south_spawn.x, south_spawn.z))


func _southern_woodland(routes: Array, spawn: Vector2) -> void:
	var local_rng := RandomNumberGenerator.new()
	local_rng.seed = SEED + 97
	var cover := FastNoiseLite.new()
	cover.seed = SEED + 98
	cover.frequency = 0.004
	var batches := _tree_batches()
	# An open meadow separates two broad stands. The canopy fades both at
	# the riverbank and at the last camera-visible rows behind the play edge.
	for x in range(-825, 1201, 13):
		for z in range(487, 1391, 13):
			var point := Vector2(x, z) + Vector2(local_rng.randf_range(-6.2, 6.2), local_rng.randf_range(-6.2, 6.2))
			var north_edge := 565.0 + 76.0 * sin(point.x * 0.009)
			var depth := smoothstep(north_edge - 45.0, north_edge + 80.0, point.y)
			var grain := cover.get_noise_2dv(point)
			var back_edge := 1260.0 + 103.0 * sin(point.x * 0.006) + grain * 55.0
			var taper := 1.0 - smoothstep(back_edge - 90.0, back_edge + 55.0, point.y)
			var side_fade := smoothstep(-820.0, -670.0, point.x) * (1.0 - smoothstep(970.0, 1180.0, point.x))
			var meadow_center := Vector2(122, 701)
			var meadow := ((point - meadow_center) / Vector2(117, 170)).length() + grain * 0.16
			var edge := smoothstep(0.72, 1.2, meadow)
			var density := depth * taper * side_fade * edge * clampf(0.92 + grain * 0.65, 0.32, 1.0)
			if local_rng.randf() >= density:
				continue
			if absf(point.x - river_x(point.y)) < river_width(point.y) * 0.5 + 18.0:
				continue
			if point.distance_to(spawn) < 60.0 or _near_forest_route(point, routes):
				continue
			if MAP_ZONES.trail_distance(point, MAP_ZONES.SOUTH_TRAIL) < 18.0:
				continue
			var size := clampi(local_rng.randi_range(0, 3) - int(density < 0.48), 0, 2)
			var height := (11.0 + size * 4.5) * local_rng.randf_range(0.88, 1.16)
			_add_tree(batches, 3 + size, Vector3(point.x, 0.0, point.y), height)
	_draw_trees(batches)


func _plant_forest_belt(spine: PackedVector2Array, area: Rect2, width: float, spacing: int,
		species: int, routes: Array, edge_noise: FastNoiseLite, local_rng: RandomNumberGenerator) -> void:
	var batches := _tree_batches()
	for x in range(int(area.position.x), int(area.end.x), spacing):
		for z in range(int(area.position.y), int(area.end.y), spacing):
			var point := Vector2(x, z) + Vector2(local_rng.randf_range(-5, 5), local_rng.randf_range(-5, 5))
			if absf(point.y - 18.0) < 48.0 or absf(point.x + 18.0) < 55.0:
				continue
			if FortressLayout3D.in_stream(point, 9.0) or FortressLayout3D.in_field(point, 12.0):
				continue
			if absf(point.x - river_x(point.y)) < river_width(point.y) * 0.5 + 10.0:
				continue
			if _near_forest_route(point, routes):
				continue
			var distance := INF
			for i in range(1, spine.size()):
				var closest := Geometry2D.get_closest_point_to_segment(point, spine[i - 1], spine[i])
				distance = minf(distance, closest.distance_to(point))
			var edge := distance / width + edge_noise.get_noise_2d(point.x, point.y) * 0.45
			if edge > 1.0 or local_rng.randf() < (0.04 if edge < 0.7 else 0.25):
				continue
			if in_lumber_camp(point):
				continue
			var size := clampi(local_rng.randi_range(0, 3) - int(edge > 0.7), 0, 2)
			var pos := Vector3(point.x, 0.0, point.y)
			_add_tree(batches, species + size, pos, (9.0 + size * 4.0) * local_rng.randf_range(0.9, 1.1), 3)
			_block(pos, Vector3(1.4, 3.0, 1.4), "ForestTrunk")
	_draw_trees(batches)


func _near_forest_route(point: Vector2, routes: Array) -> bool:
	for route in routes:
		for i in range(1, route.size()):
			var a := WorldCoords3D.to_world_xz(route[i - 1])
			var b := WorldCoords3D.to_world_xz(route[i])
			var closest := Geometry2D.get_closest_point_to_segment(point, Vector2(a.x, a.z), Vector2(b.x, b.z))
			if closest.distance_squared_to(point) < 35.0 * 35.0:
				return true
	return false


func _tree_batches() -> Array:
	var batches := []
	for i in PIXEL_TREE.FILES.size():
		batches.append([])
	return batches


## 2026-11-13: 마을 남서쪽 가까운 숲의 벌목장 빈터(이 안에는 나무를 심지 않는다).
const LUMBER_CAMP := Vector2(-177.6, 213.6)  # 2026-11-29 마을 넓이 2배로 옮김(옛 -132, 168)

static func in_lumber_camp(p: Vector2) -> bool:
	# 남쪽(카메라 쪽)은 더 넓게 비운다: 키 큰 나무 그림이 마당을 가리지 않게
	var d := (p - LUMBER_CAMP - Vector2(0.0, 7.0)) / Vector2(37.0, 34.0)
	return d.length_squared() < 1.0

## fill = 이 나무 둘레에 덧심는 나무 수(시각 전용, 충돌 없음). 2026-11-13: 나무가 듬성듬성해 숲처럼 안 보인다는
## 지적 → 격자 나무마다 둘레를 채워 수관이 맞닿는 빽빽한 숲으로 만든다.
func _add_tree(batches: Array, variant: int, pos: Vector3, height: float, fill := 0) -> void:
	batches[variant].append(Transform3D(Basis.from_scale(Vector3.ONE * height), pos))
	forest_count += 1
	var species := variant - variant % 3
	for k in fill:
		var a := _fill_rng.randf() * TAU
		var r := _fill_rng.randf_range(3.2, 7.4)
		var q := Vector2(pos.x + cos(a) * r, pos.z + sin(a) * r)
		if in_lumber_camp(q) or FortressLayout3D.in_field(q, 6.0) or FortressLayout3D.in_stream(q, 5.0):
			continue
		if FortressLayout3D.road_distance(q) < 6.0 or absf(q.x - river_x(q.y)) < river_width(q.y) * 0.5 + 6.0:
			continue
		if absf(q.y - 18.0) < 44.0 and q.x < -100.0 or absf(q.x + 18.0) < 50.0 and q.y < -100.0:
			continue   # 서쪽·북쪽 진입로
		var size := _fill_rng.randi_range(0, 2)
		batches[species + size].append(Transform3D(Basis.from_scale(Vector3.ONE * (9.0 + size * 4.0) * _fill_rng.randf_range(0.85, 1.15)), Vector3(q.x, 0.0, q.y)))
		forest_count += 1

var _fill_rng := RandomNumberGenerator.new()


func _draw_trees(batches: Array, ash := false) -> void:
	var yard := WorldCoords3D.to_world_xz(MapLayout3D.outer_stone_deposit())
	for variant in batches.size():
		var trees: Array = batches[variant]
		# Short saplings on the near edge keep the workshop in view from the west-facing camera.
		# This only changes foliage, preserving all trunk positions and the forest seed.
		for i in trees.size():
			var tree: Transform3D = trees[i]
			var delta := tree.origin - yard
			# Taper the last few crowns beside the track into the eastern wood.
			if tree.origin.x > 456.0 and tree.origin.x < 514.0 and absf(tree.origin.z-3.1) < 14.0:
				var depth := smoothstep(460.,510.,tree.origin.x)
				var side := smoothstep(5.,14.,absf(tree.origin.z-3.1))
				var tip := minf(tree.basis.y.length(), 2.86+16.*maxf(depth,side))
				tree.basis = Basis.from_scale(Vector3.ONE*tip)
				trees[i] = tree
			if delta.x < 17.0 or delta.x > 47.0 or absf(delta.z) > 22.0:
				continue
			var height := tree.basis.y.length()
			var edge := smoothstep(11.0, 22.0, absf(delta.z))
			var limit := maxf(4.1, (delta.x - 16.0) * 0.71)
			tree.basis = Basis.from_scale(Vector3.ONE * lerpf(minf(limit, height), height, edge))
			trees[i] = tree
		PIXEL_TREE.add_batch(self, trees, variant, ash)


## 도트 바위 그림 묶음: id → [Transform3D]. frontier_3d가 _ready에서 한꺼번에 그린다(MultiMesh).
const ROCK_SPRITES := ["rock_boulder_a", "rock_boulder_b", "rock_tall", "rock_boulder_a", "rock_small"]
var rock_sprites := {}

func add_rock_sprite(index: int, pos: Vector3, size: float) -> bool:
	var id: String = ROCK_SPRITES[index % ROCK_SPRITES.size()]
	if not ResourceLoader.exists("res://assets/production/frontier/%s.png" % id):
		return false
	if not rock_sprites.has(id):
		rock_sprites[id] = []
	rock_sprites[id].append(Transform3D(Basis.from_scale(Vector3.ONE * size), pos))
	return true

func _rocklands() -> void:
	# 2026-11-22 사용자: 들판의 큰 바위(광석) 무더기는 지움. 먼 능선만 남긴다.
	for center in []:
		for i in range(20):
			var pos: Vector3 = center*3.0+Vector3(rng.randf_range(-25,25),0,rng.randf_range(-20,20))
			if CLEARING.has_point(Vector2(pos.x, pos.z)):
				continue
			var height := rng.randf_range(3.0,11.0)
			# 2026-11-13: 나무와 같은 도트 그림(PixelLab) 바위. 그림이 없으면 Blender 바위로 대신한다.
			if not add_rock_sprite(i, pos, height * 1.7):
				var boulder := load("res://assets/production/quarry/boulder_%d.glb" % (1 + i % 5)) as PackedScene
				if boulder != null:
					var b := boulder.instantiate() as Node3D
					b.transform = Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * height / 3.0), pos)
					add_child(b)
					BuildingDressing3D._toon_no_shadow(b)
			if WorldCoords3D.is_in_bounds_xz(pos):
				_block(pos,Vector3(height*.85,height, height*.85),"RockMass")
	# Distant low ridgelines break up the silhouette without changing playable Y=0.
	for i in range(17):
		var angle := TAU*float(i)/17
		var pos := Vector3(cos(angle)*rng.randf_range(1280,1390),0,sin(angle)*rng.randf_range(1280,1390))
		var hill_r := rng.randf_range(130,170)
		var hill_h := rng.randf_range(30,50)
		# 2026-11-21: 서쪽 끝 너머는 허공(WestVoid)이라 그쪽 능선은 세우지 않는다(허공 위로 솟아 보였다).
		if pos.x < WALKABLE_WEST_X + 60.0:
			continue
		if pos.z < -WorldCoords3D.WORLD_HALF_UNITS and pos.x + hill_r >= -160.0 and pos.x - hill_r <= 51.0:
			continue
		# Draw the old backdrop outside the last decorative rows. Its coarse
		# silhouette used to cut the forest in half at the southern camera limit.
		if pos.z > absf(pos.x):
			pos.z = maxf(pos.z, 1390.0 + hill_r)
		elif pos.z < -absf(pos.x):
			pos.z = minf(pos.z, -1470.0 - hill_r)
		elif pos.x > 0.0:
			pos.x = maxf(pos.x, 1225.0 + 1.22 * hill_r)
		else:
			continue
		_hill(pos,hill_r,hill_h,i)

func _hill(pos: Vector3, radius: float, height: float, variant: int) -> void:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ring in range(12):
		for sector in range(48):
			var points: Array[Vector3]=[]
			for pair in [Vector2(ring,sector),Vector2(ring+1,sector),Vector2(ring,sector+1),Vector2(ring+1,sector+1)]:
				var r:float=pair.x/12.0
				var a:float=pair.y/48.0*TAU
				var outline:=1.0+sin(a*3+variant)*.12+cos(a*5)*.08
				points.append(Vector3(cos(a)*r*radius*outline,pow(1.0-r*r,2)*height,sin(a)*r*radius*.8*outline))
			_triangle(st,points[0],points[1],points[2])
			_triangle(st,points[2],points[1],points[3])
	st.generate_normals()
	_mesh("DistantRidge",st.commit(),terrain_material,pos)

func _river_block(a:Vector3,b:Vector3,c:Vector3,d:Vector3)->void:
	# Its 3m top intersects the existing placement query (0..4m); the matching
	# NavigationObstacle3D outlines carve the river from the canonical bake.
	var aa:=Vector3(a.x,3,a.z)
	var bb:=Vector3(b.x,3,b.z)
	var cc:=Vector3(c.x,3,c.z)
	var dd:=Vector3(d.x,3,d.z)
	_triangle(river_collision,aa,cc,bb)
	_triangle(river_collision,bb,cc,dd)
	for edge in [[aa,cc],[dd,bb]]:
		var p:Vector3=edge[0]
		var q:Vector3=edge[1]
		_triangle(river_collision,p,q,Vector3(p.x,-1,p.z))
		_triangle(river_collision,q,Vector3(q.x,-1,q.z),Vector3(p.x,-1,p.z))
	if is_ford(a.z-2.5) or a.z <= -RIVER_END + 5:
		_triangle(river_collision,bb,aa,Vector3(aa.x,-1,aa.z))
		_triangle(river_collision,bb,Vector3(aa.x,-1,aa.z),Vector3(bb.x,-1,bb.z))
	if is_ford(c.z+2.5) or c.z >= RIVER_END:
		_triangle(river_collision,cc,dd,Vector3(cc.x,-1,cc.z))
		_triangle(river_collision,dd,Vector3(dd.x,-1,dd.z),Vector3(cc.x,-1,cc.z))

func _corruption() -> void:
	# 2026-11-08 사용자: 오염지대에 흩뿌린 도트 소품(고사목·수정·균열 등)은 "느낌이 하나도 안 난다"며 전부 지우라 함.
	# 바닥 색과 연기 띠만 남긴다.
	# Smoky low ribbons spread out toward the source, leaving the clearing clean.
	var smoke_shader := Shader.new()
	smoke_shader.code = """
	shader_type spatial;
	render_mode unshaded,cull_disabled,depth_draw_never;
	void fragment(){vec2 p=UV*2.0-1.0;float a=1.0-smoothstep(.15,1.0,length(p));
	a*=.55+.25*sin(p.x*11.0+sin(p.y*7.0+TIME*.4));
	ALBEDO=vec3(.025,.009,.035);ALPHA=a*.40;}
	"""
	var smoke := ShaderMaterial.new()
	smoke.shader=smoke_shader
	for i in range(16):
		var quad := QuadMesh.new()
		quad.size=Vector2(rng.randf_range(20,42),rng.randf_range(8,15))
		var m := _mesh("CorruptionMist",quad,smoke,Vector3(rng.randf_range(-WorldCoords3D.WORLD_HALF_UNITS + 30,CORRUPTION_EDGE - 30),3,rng.randf_range(-500,500)))
		m.rotation_degrees.x=-35

func _model(key: String, pos: Vector3, height: float) -> Node3D:
	if not models.has(key):
		models[key]=VisualAssetCatalog3D.load_model(key)
		if models[key]==null: return null
		var probe: Node3D=models[key].instantiate()
		bounds[key]=_bounds(probe,Transform3D.IDENTITY)
		probe.free()
	var node: Node3D=models[key].instantiate()
	var box: AABB=bounds[key]
	var factor := height/maxf(box.size.y,.1)
	node.scale=Vector3.ONE*factor
	node.rotation.y=rng.randf()*TAU
	node.position=pos-Vector3(0,box.position.y*factor,0)
	add_child(node)
	return node

func _bounds(node: Node, parent_transform: Transform3D) -> AABB:
	var t := parent_transform
	if node is Node3D: t=t*node.transform
	var result := AABB()
	if node is MeshInstance3D: result=t*node.get_aabb()
	for child in node.get_children():
		var box := _bounds(child,t)
		if box.size!=Vector3.ZERO: result=box if result.size==Vector3.ZERO else result.merge(box)
	return result

func _block(pos: Vector3, size: Vector3, label: String) -> void:
	var body := StaticBody3D.new()
	body.name=label
	body.collision_layer=CollisionLayers3D.RESOURCE
	body.collision_mask=0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size=size
	shape.shape=box
	shape.position.y=size.y*.5
	body.add_child(shape)
	body.position=pos
	add_child(body)

func _patch(pos: Vector3, radius: Vector2, color: Color, label: String) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(40):
		var a:=TAU*i/40.0
		var b:=TAU*(i+1)/40.0
		_triangle(st,Vector3.ZERO,Vector3(cos(b)*radius.x,0,sin(b)*radius.y),Vector3(cos(a)*radius.x,0,sin(a)*radius.y))
	st.generate_normals()
	var mat:=StandardMaterial3D.new()
	mat.albedo_color=color
	_mesh(label,st.commit(),mat,pos)

func _mesh(label: String, mesh: Mesh, mat: Material, pos:=Vector3.ZERO) -> MeshInstance3D:
	var node:=MeshInstance3D.new()
	node.name=label
	node.mesh=mesh
	node.material_override=mat
	node.position=pos
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node

func _triangle(st: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,ua:=Vector2.ZERO,ub:=Vector2.ZERO,uc:=Vector2.ZERO) -> void:
	st.set_uv(ua);st.add_vertex(a)
	st.set_uv(uc);st.add_vertex(c)
	st.set_uv(ub);st.add_vertex(b)
