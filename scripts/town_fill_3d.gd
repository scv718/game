extends Node3D
class_name TownFill3D

## 통합(2026-10-27): 변방 분지 크로스로드의 채움. 평면은 FortressLayout3D, 기준은 컨셉아트 3장.
## - 마을(LAYOUT): 성벽 없이 숲속 공터에 열린 마을. 분수 광장과 노점, 넉넉한 간격의 목골조 집,
##   집 사이 텃밭·울타리·나무, 길가 등불. 영주 저택 앞마당 정원.
## - 서쪽 군사 구역(방벽 안쪽): 막사·망루·훈련장·천막촌·전사자 묘지와 추모비.
## - 서쪽 전선: 목책 두 줄·화톳불·방책. 그 너머 오염 지대: 수정·죽은 나무.
## - 북쪽 고개 너머 균열, 남쪽 농장(풍차·농가·울타리), 동쪽 개울 돌다리, 동남쪽 채석장(기중기·바위).
## - 무너진 방벽 구간마다 안쪽에 보수 비계와 석재 더미(TownWall3D.get_broken_transforms).
## - 숲(FOREST_BELTS): 산기슭과 분지 가장자리를 침엽수·활엽수 MultiMesh로 채운다(시각 전용).
##   참고작처럼 고르게 흩지 않고 덩어리(군락)로 뭉쳐 숲 사이에 빈터가 생기게 한다.
## - 잔디테일(참고작 비교): 집마다 마당 소품 무리(상자·통·텃밭), 숲 가장자리와 마당 둘레 덤불,
##   길가·절벽 밑 작은 돌. 소품은 시각 전용.
## - 집·막사·망루 등은 정적 BoxShape(BUILDING layer)로 내비게이션에 반영, 소품은 시각 전용.
## - 배치가 길·성벽·산·개울·밭·핵심 건물과 겹치면 건너뛰고 경고만 남긴다(지도 수정 시 안전장치).
## - 놓은 집들의 흙 마당을 지면(GroundTiles3D.set_aprons)에 넘긴다.
## WorldContent3D 아래에서 TownWall3D 다음에 생성되어 첫 nav bake 전에 존재한다.

const TOWN := "res://assets/production/lowpoly_town/"
## 건물 표준(문 2.1·석조 1층 2.6·목골 2층 2.4·지붕 ~47도)으로 다시 만든 마을 집·막사
const HERO := "res://assets/production/lowpoly_hero/"
const FORT := "res://assets/production/lowpoly_fort/"
const MANOR := "res://assets/production/lowpoly_manor/"
const VALLEY := "res://assets/production/lowpoly_valley/"
const ENV := "res://assets/production/lowpoly_env/"
## 생산·지원 시설(설계 17장 B): 업종마다 지붕색·실루엣·문양 간판이 다르다. 지금은 마을 풍경으로 서 있고
## 기능(요리·포션·교역 등)은 각 서비스가 맡는다.
const SVC := "res://assets/production/lowpoly_services/"
const STREET_PROPS := "res://scenes/props/"
const DENSE_VILLAGE := preload("res://scripts/dense_village_layout_3d.gd")
## 종류: [glb 경로, footprint(x, z), 충돌 여부, 밤 불빛(0 없음 / 1 창문 / 2 화톳불 / 3 등불)]
const KINDS := {
	"fountain": [TOWN + "town_fountain.glb", Vector2(9.9, 9.9), true, 0],
	# 2026-11-17: 연금술 공방 → 연금술 길드 회관(Blender, build_services.alchemy_guild)
	"svc_alchemy": [SVC + "alchemy_guild.glb", Vector2(12.9, 12.3), true, 1],
	"svc_kitchen": [SVC + "kitchen.glb", Vector2(17.7, 12.6), true, 1],
	"svc_smithy": [HERO + "hero_smithy.glb", Vector2(17.4, 12.6), true, 1],
	"svc_warehouse": [SVC + "warehouse.glb", Vector2(15.0, 12.75), true, 1],
	# 2026-11-18: 교역소 회관 → 열린 장터(시장, Blender build_yard_market.market_square)
	"svc_trading": [SVC + "market_square.glb", Vector2(20.4, 15.9), true, 1],  # 2026-11-18 집보다 큰 장터(14 x 11 × 1.5)
	# 2026-11-18: 훈련 회관 → 허수아비·과녁 마당(Blender build_yard_market.training_yard), 병사 연습은 TrainingDrill3D
	"svc_training": [SVC + "training_yard.glb", Vector2(27.0, 19.5), true, 1],  # 2026-11-18 집보다 큰 마당(18 x 13 × 1.5)
	# 2026-11-18: 룬 공방(Blender build_runesmith.runesmith, 부지 8.75 x 8.94 × 1.5)
	"svc_runesmith": [SVC + "runesmith.glb", Vector2(13.2, 13.5), true, 1],
	"svc_expedition": [SVC + "expedition.glb", Vector2(15.3, 12.9), true, 1],
	"svc_infirmary": [SVC + "infirmary.glb", Vector2(14.7, 12.75), true, 1],
	# 2026-11-24 목욕탕(원정 피로 풀기). 그래픽 작업 보류 중(11-30까지)이라 옛 교역소 회관 모델을 임시로 쓴다.
	"svc_bathhouse": [SVC + "trading.glb", Vector2(14.7, 12.75), true, 1],
	"svc_memorial": [SVC + "memorial.glb", Vector2(13.5, 13.5), true, 2],
	# 2026-11-17: 공병소 → 건축 길드 회관(Blender, build_services.builders_guild)
	"svc_engineer": [SVC + "builders_guild.glb", Vector2(13.8, 12.6), true, 1],
	"svc_farm": [SVC + "farm.glb", Vector2(14.55, 12.15), true, 1],
	"longhouse": [HERO + "hero_hall.glb", Vector2(13.5, 14.7), true, 1],
	"hero_townhouse": [HERO + "hero_townhouse.glb", Vector2(13.5, 9.3), true, 1],
	"hero_hall": [HERO + "hero_hall.glb", Vector2(13.5, 14.7), true, 1],
	"house": [HERO + "hero_townhouse.glb", Vector2(13.5, 9.3), true, 1],
	"stonehouse": [HERO + "hero_stonehouse.glb", Vector2(10.2, 9.0), true, 1],
	"shack": [HERO + "hero_cottage.glb", Vector2(13.2, 9.9), true, 1],
	"tent": [TOWN + "town_tent.glb", Vector2(4.65, 4.95), true, 0],
	"crates": [TOWN + "town_crates.glb", Vector2(2.1, 1.8), false, 0],
	"barrels": [TOWN + "town_barrels.glb", Vector2(1.8, 1.8), false, 0],
	"cart": [TOWN + "town_cart.glb", Vector2(3.9, 1.95), false, 0],
	"ballista": [TOWN + "town_ballista.glb", Vector2(3.0, 3.0), false, 0],
	"barricade": [TOWN + "town_barricade.glb", Vector2(6.0, 1.5), false, 0],
	"barracks": [HERO + "hero_barracks.glb", Vector2(12.0, 9.9), true, 1],
	# 2026-11-05: Blender 감시탑 v2(돌 기단 + 넓은 망대, D:/game-art/pipeline/build_watchtower.py). 배율은 WatchTower3D.MODEL_SCALE.
	"watchtower": ["res://assets/production/damage_states/watchtower_100.glb", Vector2(7.0, 7.0), true, 2],
	# 2026-12-11 마력탑(Blender D:/game-art/pipeline/build_mage_tower.py). 불빛은 MageTower3D 구슬이 낸다.
	"mage_tower": ["res://assets/production/damage_states/mage_tower_100.glb", Vector2(7.0, 7.0), true, 0],
	"dummies": [FORT + "fort_dummies.glb", Vector2(5.1, 1.2), false, 0],
	"targets": [FORT + "fort_targets.glb", Vector2(4.8, 1.8), false, 0],
	"weaponrack": [FORT + "fort_weaponrack.glb", Vector2(3.3, 1.2), false, 0],
	"graves": [FORT + "fort_graves.glb", Vector2(9.0, 6.75), false, 0],
	"memorial": [FORT + "fort_memorial.glb", Vector2(5.4, 5.4), true, 2],
	"scaffold": [FORT + "fort_scaffold.glb", Vector2(9.3, 3.3), false, 0],
	"stall": [FORT + "fort_stall.glb", Vector2(5.1, 3.6), false, 0],
	"brazier": [FORT + "fort_brazier.glb", Vector2(1.35, 1.35), false, 2],
	"stonepile": [FORT + "fort_stonepile.glb", Vector2(3.0, 2.1), false, 0],
	"hedge": [MANOR + "hedge.glb", Vector2(4.5, 1.05), false, 0],
	"bed": [MANOR + "bed.glb", Vector2(3.6, 2.1), false, 0],
	"statue": [MANOR + "statue.glb", Vector2(2.175, 2.175), false, 0],
	"lamp": [MANOR + "lamp.glb", Vector2(0.6, 0.6), false, 3],
	"street_lamp": [STREET_PROPS + "hanging_street_lamp.tscn", Vector2(1.3, 1.3), false, 0],
	"bench": [STREET_PROPS + "village_bench.tscn", Vector2(3.75, 1.35), false, 0],
	"royal_standard": [TOWN + "royal_standard.glb", Vector2(1.8, 1.5), false, 0],
	"royal_planter": [TOWN + "royal_planter.glb", Vector2(2.4, 2.4), false, 0],
	"palisade": [VALLEY + "valley_palisade.glb", Vector2(12.0, 3.0), true, 0],
	"windmill": [VALLEY + "valley_windmill.glb", Vector2(6.9, 6.9), true, 1],
	# 2026-12-11: 장난감 같던 돌판 다리 → 판자 나무다리(Blender D:/game-art/bridge_river_20261211/build_bridge.py)
	"bridge": [VALLEY + "creek_bridge.glb", Vector2(18.75, 6.6), false, 0],
	"crystals": [VALLEY + "valley_crystals.glb", Vector2(4.05, 2.85), false, 0],
	"deadtree": [VALLEY + "valley_deadtree.glb", Vector2(1.8, 1.8), false, 0],
	"rift": [VALLEY + "valley_rift.glb", Vector2(15.45, 4.35), false, 0],
	"crane": [VALLEY + "valley_crane.glb", Vector2(12.3, 4.5), false, 0],
	# 2026-11-08 사용자: "돌을 돌산 하나로 표현"하던 valley_cliff 대신 계단식 채석장 암벽(Blender, D:/game-art/pipeline/build_quarry.py).
	"cliffrock": ["res://assets/production/quarry/quarry_face.glb", Vector2(51.0, 33.0), true, 0],
	"fence": [ENV + "env_fence.glb", Vector2(6.0, 0.6), false, 0],
	"oak": [ENV + "env_oak.glb", Vector2(2.4, 2.4), false, 0],
}
## 회전: 0 = 정면 +Z(남쪽), PI = 북쪽, PI/2 = 동쪽, -PI/2 = 서쪽
const N := PI
const S := 0.0
const E := PI / 2.0
const W := -PI / 2.0
## 길 위·특수 자리에 놓는 것이 정상인 종류(겹침 검사 생략)
const FREE_KINDS := ["fountain", "scaffold", "bridge", "rift"]
## [종류, x, z, 바라보는 방향]
const LAYOUT := [
	# 중앙 광장: 분수대, 네 귀퉁이 노점, 광장 둘레 등불
	["fountain", 0.0, 0.0, S],
	["stall", -12.0, 10.5, E], ["stall", 12.0, 10.5, W], ["stall", -12.0, -10.5, E], ["stall", 12.0, -10.5, W],
	["lamp", -8.55, -8.55, S], ["lamp", 8.55, 8.55, S], ["lamp", -8.55, 8.55, S], ["lamp", 8.55, -8.55, S],
	# 성 앞마당(동쪽 끝, 2026-11-04 이동): 서쪽 정문 안 등주, 성 뒤 생울타리. 선대 영주 석상 둘은 정문 밖 큰길 양옆
	["lamp", 81.2, -4.2, S], ["lamp", 81.2, 4.2, S],
	["hedge", 89.6, -16.8, S], ["hedge", 108.4, -16.8, S],
	["statue", 74.9, -5.25, S], ["statue", 74.9, 5.25, S],
	# 생산·지원 시설: 핵심 가게 바깥 블록에 큰길을 바라보게 선다(북쪽 줄 z -9.5, 남쪽 줄 z 11, 남쪽 골목 너머 z 42)
	["svc_alchemy", -84.5, -15.3, S], ["svc_expedition", -112.0, -15.3, S],
	["svc_kitchen", -66.9, 18.6, N], ["svc_infirmary", -98.8, 18.6, N],
	["svc_bathhouse", -85.2, 65.0, N],  # 2026-11-24 주방 남쪽 골목 너머(서쪽 성벽과 떨어진 빈터). 2026-11-29 넓힌 골목(z 55.9)을 비키게 65
	["svc_runesmith", 40.6, -86.7, W],  # 2026-11-18 대장간·건축 길드 동쪽 장인 거리
	# 옛 저택 자리(북쪽 중앙): 성이 동쪽으로 옮기며 비운 동쪽 시설 넷이 북쪽 흙길 양옆으로 옮겨 왔다
	["svc_warehouse", -14.2, -70.6, E], ["svc_trading", -14.2, -104.3, E],
	["svc_smithy", 14.2, -70.6, W], ["svc_engineer", 14.2, -99.2, W],
	["svc_training", 60.3, 84.5, N], ["svc_memorial", -60.3, 84.5, N],
	# 서쪽 군사 구역(마을 성벽과 서쪽 방벽 사이): 막사·망루·훈련장·천막촌·묘지
	["watchtower", -190.5, -92.9, E], ["watchtower", -190.5, 99.0, E],
	# (2026-11-22 사용자: 막사·발리스타·훈련 허수아비·과녁·무기걸이·화톳불·천막·묘지는 "안 맞는다"며 지움. 감시탑만 남김)
	# (2026-11-22 사용자: 서쪽 전선의 말뚝 목책·방책·화톳불은 "게임과 안 맞는다"며 지움. 목책은 플레이어가 짓는다)
	# (2026-11-08 사용자: 서쪽·북쪽 수정·고사목·균열 모델은 "이질감만 만든다"며 지움)
	# 남쪽 농장: 풍차·농가·울타리·수레
	# (2026-11-22 사용자: 숲속에 홀로 선 집 둘(장옥·민가)은 지움)
	# (2026-11-22 사용자: 남쪽 농가·풍차·논밭은 지움)
	# 동쪽 개울 돌다리(왕도), 동남쪽 채석장
	["bridge", 198.1, 22.1, -0.163],  # 큰길(180,19)→(217.8,25.2)이 개울을 건너는 자리, 길 방향으로
]
const CENTRAL_HOME_SLOTS := [
	# Northeast of the plaza: one house overlooks the yard, two face the lanes.
	[Vector3(14.8, 0.0, -31.5), S],
	[Vector3(8.4, 0.0, -19.9), W],
	[Vector3(20.7, 0.0, -14.9), E],
]
const PLAZA_DRESSING := [
	["street_lamp", 18.0, -4.2, W],
	["street_lamp", 18.0, 4.3, E],
	["street_lamp", -4.4, -17.0, S],
	["street_lamp", 4.4, 17.0, N],
	["bench", -6.3, -11.5, S], ["bench", 6.3, -11.5, S],
	["bench", -16.6, 5.4, N], ["bench", 6.3, 11.5, N],
	# Two planters mark the plaza's east exit from the grass beyond the paving.
	["royal_planter", 15.0, -5.5, S], ["royal_planter", 15.0, 5.5, S],
	# One pair of standards frames the avenue past the north alley junction.
	["royal_standard", 34.0, -7.0, S], ["royal_standard", 34.0, 7.0, N],
]
## 숲 띠: [사각형, 개수, 활엽수 비율]. 길·밭·개울·마을·산 몸통·건물은 비운다(시각 전용).
const FOREST_BELTS := [
	[Rect2(-201.0, -238.8, 132.7, 84.4), 264, 0.2], [Rect2(105.2, -238.8, 184.0, 130.5), 408, 0.25],
	[Rect2(226.2, -105.2, 126.0, 204.2), 288, 0.35], [Rect2(-205.2, 135.9, 112.3, 132.2), 264, 0.3],
	[Rect2(167.4, 86.7, 126.0, 84.9), 120, 0.4], [Rect2(-192.6, 276.6, 406.1, 84.0), 336, 0.3],
	[Rect2(205.2, 226.2, 147.0, 105.0), 144, 0.4], [Rect2(-80.6, -238.8, 55.4, 63.0), 72, 0.2],
	[Rect2(25.2, -238.8, 61.5, 63.0), 72, 0.2],
]
const VILLAGE_OAKS := 40
## 길가 집 종류 비중(목골조 집·석조집·오두막·회관)
const STREET_KINDS := [["house", 5], ["stonehouse", 3], ["shack", 2], ["longhouse", 1]]
const SEED := 7349
const WINDOW_LIGHT := Color(1.0, 0.7, 0.4)
const FIRE_LIGHT := Color(1.0, 0.6, 0.3)
## 핵심 건물 주변 비움 여유(footprint 반폭 + 이 값)
const CORE_MARGIN := 1.0
## 초반 벌목용 나무 주변은 비운다.
const TREE_CLEAR := 4.0

var _body: StaticBody3D
var _night_lights: Array = []
var _placed := 0
var _skipped := 0
var _forest_trees := 0
var _taken: Array[Rect2] = []
var _aprons: Array[Rect2] = []
var _trees: Array[Vector2] = []
var _grove_centers: Array[Vector2] = []
var _homes: Array = []
var _street_houses := 0
var _clutter_count := 0
var _night_on := false
var _village_lots: Dictionary[Node3D, Rect2] = {}


func _ready() -> void:
	_body = StaticBody3D.new()
	_body.name = "TownFillBody"
	_body.collision_layer = CollisionLayers3D.BUILDING
	_body.collision_mask = 0
	add_child(_body)
	for t in MapLayout3D.outer_starter_trees():
		_trees.append(t * WorldCoords3D.PX_TO_UNIT)
	for cluster in MapLayout3D.outer_forest_clusters():
		for t in cluster.get("trees", []):
			_trees.append(t * WorldCoords3D.PX_TO_UNIT)
	var cores := _core_rects()
	var i := 0
	for entry in LAYOUT:
		if not _place(entry[0], Vector3(float(entry[1]), 0.0, float(entry[2])), entry[3], cores, i % 2 == 0, true):
			_skipped += 1
			push_warning("TownFill3D: %s at (%s, %s) overlaps road/wall/core, skipped" % [entry[0], entry[1], entry[2]])
		i += 1
	# 2026-11-13: 벌목장 빈터에는 마당 소품·텃밭·나무를 두지 않는다
	var camp: Vector2 = preload("res://scripts/natural_world_3d.gd").LUMBER_CAMP
	_taken.append(Rect2(camp - Vector2(33, 26), Vector2(66, 52)))
	_line_streets(cores)
	_convert_street_houses_to_plots(cores)
	for entry in PLAZA_DRESSING:
		if not _place(entry[0], Vector3(entry[1], 0.0, entry[2]), entry[3], cores, false, true):
			push_warning("TownFill3D: %s at (%s, %s) overlaps road/wall/core, skipped" % [entry[0], entry[1], entry[2]])
	_place_repairs()
	_place_yards(cores)
	_place_village_blocks(cores)
	_add_field_fences()
	_plant_forests(cores)
	_scatter_clutter(cores)
	refresh_aprons()
	var game_time := get_node_or_null("/root/GameTime")
	if game_time != null:
		game_time.phase_changed.connect(_on_phase_changed)
		_set_night(game_time.get_phase() == game_time.Phase.NIGHT)
	else:
		_set_night(false)


func _place_village_blocks(cores: Array[Rect2]) -> void:
	var district := Node3D.new()
	district.name = "VillageBlocks"
	add_child(district)
	for entry in DENSE_VILLAGE.LOTS:
		var kind: String = entry[0]
		var path: String = DENSE_VILLAGE.OUTBUILDING if kind == "shed" else KINDS[kind][0]
		var model := (load(path) as PackedScene).instantiate() as Node3D
		model.position = Vector3(entry[1], 0, entry[2])
		model.rotation.y = deg_to_rad(entry[3])
		model.scale = Vector3.ONE * float(entry[4])
		district.add_child(model, true)
		var bounds := AABB()
		var meshes := model.find_children("*", "MeshInstance3D", true, false)
		for mesh: MeshInstance3D in meshes:
			var to_town := global_transform.affine_inverse() * mesh.global_transform
			var transformed := to_town * mesh.get_aabb()
			bounds = transformed if bounds.size == Vector3.ZERO else bounds.merge(transformed)
		var rect := Rect2(bounds.position.x, bounds.position.z, bounds.size.x, bounds.size.z)
		if _blocked(rect, cores, false) or _taken.any(func(other: Rect2): return other.intersects(rect)):
			push_warning("VillageBlocks: %s at %s overlaps an existing placement" % [kind, model.position])
			model.free()
			continue
		BuildingDressing3D._toon_no_shadow(model)
		for mesh: MeshInstance3D in meshes:
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		_village_lots[model] = rect
		_taken.append(rect.grow(0.2))
	_bind_village_visibility.call_deferred()


## Construction and restored layouts take priority over these visual-only lots.
func _bind_village_visibility() -> void:
	var navigation := get_tree().get_first_node_in_group(NavigationPolicy3D.SERVICE_GROUP) as NavigationManager3D
	if navigation != null:
		navigation.navigation_baked.connect(_refresh_village_visibility, CONNECT_DEFERRED)


func _refresh_village_visibility() -> void:
	var space := get_world_3d().direct_space_state
	var query := PhysicsShapeQueryParameters3D.new()
	# The dormant expansion footprint can hold decoration until the core building grows into it.
	query.collision_mask = CollisionLayers3D.MASK_PLACEMENT_BLOCKERS & ~CollisionLayers3D.RESERVED_LOT
	query.collide_with_areas = true
	for model: Node3D in _village_lots:
		var rect: Rect2 = _village_lots[model]
		var center := rect.get_center()
		var shape := BoxShape3D.new()
		shape.size = Vector3(rect.size.x, 2.0, rect.size.y)
		query.shape = shape
		query.transform.origin = to_global(Vector3(center.x, 1.05, center.y))
		model.visible = space.intersect_shape(query, 1).is_empty()


func get_placed_count() -> int:
	return _placed


## 손으로 놓은 LAYOUT 중 겹쳐서 빠진 개수(0이어야 정상).
func get_skipped_count() -> int:
	return _skipped


## 장식 숲 나무 수(띠 + 마을 활엽수).
func get_district_house_count() -> int:
	return _forest_trees


func _place(kind: String, pos: Vector3, yaw: float, cores: Array[Rect2], lit: bool, hand: bool, force := false) -> bool:
	# 2026-11-22 사용자: 나무 상자·통·수레 소품은 "우리 게임이랑 하나도 안 맞는다" → 어디에도 두지 않는다(마당 소품 포함).
	if kind in REMOVED_PROPS:
		return false
	var spec: Array = KINDS[kind]
	var rect := _footprint(kind, pos, yaw)
	if not force:
		if not kind in FREE_KINDS and _blocked(rect, cores, spec[2]):
			return false
		for t in _taken:
			if t.intersects(rect):
				if hand:
					push_warning("TownFill3D: %s overlaps another placed object" % kind)
				return false
		_taken.append(rect.grow(0.6 if spec[2] else 0.2))
	# 옮길 수 있는 건물(민가·시설)은 자기 충돌체를 가진 StaticBody 뿌리 아래에 둔다(건설 모드 이동).
	var movable := is_movable_kind(kind)
	var holder: Node3D = self
	if movable:
		var body := StaticBody3D.new()
		body.name = "%s_%d" % [kind, _placed]
		body.collision_layer = CollisionLayers3D.BUILDING
		body.collision_mask = 0
		body.position = pos
		body.rotation.y = yaw
		body.add_to_group("movable_3d")
		body.add_to_group("town_buildings_3d")
		body.set_meta("town_kind", kind)
		add_child(body)
		holder = body
		if kind in HOUSE_KINDS and not hand:
			body.add_to_group("houses_3d")
			body.set_meta("street_house", true)
		if kind == "watchtower":
			# 감시탑: 일반병·원거리 정예를 올려 밤에 쏜다(WatchTower3D).
			body.add_child(WatchTower3D.new())
		elif kind == "mage_tower":
			body.add_child(MageTower3D.new())
	var scene := load(String(spec[0])) as PackedScene
	var node := scene.instantiate() as Node3D
	node.position = Vector3.ZERO if movable else pos
	node.rotation.y = 0.0 if movable else yaw
	node.scale = Vector3.ONE * (WatchTower3D.MODEL_SCALE if kind in ["watchtower", "mage_tower"] else FortressLayout3D.BUILDING_SCALE)
	holder.add_child(node)
	BuildingDressing3D._toon_no_shadow(node)
	if kind in ["fountain", "stall"]:
		for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
			for surface in mesh.mesh.get_surface_count():
				var base := mesh.mesh.surface_get_material(surface)
				if base != null and base.resource_name == "pal_water":
					var water := ShaderMaterial.new()
					water.shader = preload("res://shaders/plaza_fountain.gdshader")
					mesh.set_surface_override_material(surface, water)
				elif kind == "stall" and base != null and base.resource_name == "pal_cloth_red":
					var cloth := ShaderMaterial.new()
					cloth.shader = preload("res://shaders/plaza_awning.gdshader")
					var colors := [Color("#954d38"), Color("#506956"), Color("#616981"), Color("#a57a44")]
					var quadrant := int(pos.x > 0.0) + 2 * int(pos.z > 0.0)
					cloth.set_shader_parameter("dyed", colors[quadrant])
					mesh.set_surface_override_material(surface, cloth)
	if kind == "deadtree":
		var art := preload("res://scripts/map_pixel_art_3d.gd")
		if art.add_sprite(holder, "blighted_stump", node.position, Vector2(4.5, 4.5)) != null:
			node.hide()
	if spec[2]:
		BuildingDressing3D.attach_solid_collision(node)

	if kind in ["windmill", "cliffrock", "watchtower", "mage_tower", "longhouse", "hero_townhouse", "hero_hall"] or kind.begins_with("svc_"):
		for mi in node.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if spec[2]:
		var shape := BoxShape3D.new()
		var foot: Vector2 = spec[1]
		var cs := CollisionShape3D.new()
		if movable:
			shape.size = Vector3(foot.x - 0.4, 2.4, foot.y - 0.4)
			cs.position = Vector3(0, 1.2, 0)
			cs.shape = shape
			holder.add_child(cs)
		else:
			shape.size = Vector3(rect.size.x - 0.4, 2.4, rect.size.y - 0.4)
			cs.position = pos + Vector3(0, 1.2, 0)
			cs.shape = shape
			_body.add_child(cs)
	if kind in ["house", "stonehouse", "shack", "barracks", "longhouse", "hero_townhouse", "hero_hall"] or kind.begins_with("svc_"):
		if movable:
			holder.set_meta("apron_grow", 0.8)
		else:
			_aprons.append(rect.grow(0.8))
	if kind.begins_with("svc_"):
		_register_service(node, kind, rect)
	var light_kind: int = spec[3]
	var light_root: Node3D = holder
	var base := Vector3.ZERO if movable else pos
	var light_yaw := 0.0 if movable else yaw
	if light_kind == 1 and lit:
		var front := Vector3(sin(light_yaw), 0.0, cos(light_yaw))
		_add_light(base + front * (spec[1].y / 2.0 + 0.6) + Vector3(0, 1.3, 0), WINDOW_LIGHT, 0.9, 4.5, light_root)
	elif light_kind == 2:
		_add_light(base + Vector3(0, 1.6 if kind != "watchtower" else 7.8, 0), FIRE_LIGHT, 1.6, 7.0, light_root)
	elif light_kind == 3:
		_add_light(base + Vector3(0, 2.3, 0), WINDOW_LIGHT, 1.0, 4.5, light_root)
	elif kind == "street_lamp":
		_night_lights.append(node.get_node("Model/NightLight"))
	_placed += 1
	return true


## 민가 종류(길가 자동 배치). 길가 민가만 일꾼 자리·마을 규모(houses_3d)에 센다.
const HOUSE_KINDS := ["house", "stonehouse", "shack", "longhouse"]
## 2026-11-22: 텃밭(bed)도 밭과 함께 뺀다.
const REMOVED_PROPS := ["crates", "barrels", "cart", "bed"]
## 새 게임 시작 민가 수(광장에서 가까운 순). 나머지 길가 자리는 풀밭으로 비워 플레이어가 자유롭게 짓는다.
const STARTING_HOUSES := 6


static func is_movable_kind(kind: String) -> bool:
	return kind in HOUSE_KINDS or kind in ["hero_townhouse", "hero_hall", "watchtower", "mage_tower"] or kind.begins_with("svc_")


## 무너진 방벽 안쪽에 보수 비계 + 석재 더미.
func _place_repairs() -> void:
	var wall := get_parent().get_node_or_null("TownWall3D")
	if wall == null:
		return
	var none: Array[Rect2] = []
	for xf in wall.get_broken_transforms():
		var inward: Vector3 = xf.basis.z.normalized()
		var yaw := atan2(inward.x, inward.z)
		_place("scaffold", xf.origin + inward * 2.3, yaw, none, false, false)
		_place("stonepile", xf.origin + inward * 5.0 + xf.basis.x.normalized() * 2.0, yaw, none, false, false)


## 숲 띠와 마을 안 활엽수를 MultiMesh로 심는다(결정적 난수).
func _plant_forests(cores: Array[Rect2]) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var pines: Array[Transform3D] = []
	var oaks: Array[Transform3D] = []
	_grove_centers.clear()
	for belt in FOREST_BELTS:
		var area: Rect2 = belt[0]
		# 군락 중심을 먼저 뽑고 나무는 그 둘레에 정규분포로 모은다(숲 사이 빈터).
		var centers: Array[Vector2] = []
		# 2026-11-13: 듬성듬성한 작은 나무 → 군락을 크게, 나무를 3배로, 키도 키워 숲답게
		for k in maxi(2, int(belt[1]) / 30):
			centers.append(area.position + Vector2(rng.randf() * area.size.x, rng.randf() * area.size.y))
		_grove_centers.append_array(centers)
		for i in int(belt[1]) * 3:
			var c: Vector2 = centers[rng.randi() % centers.size()]
			var p := c + Vector2(rng.randfn(0.0, 12.0), rng.randfn(0.0, 9.5))
			var s := rng.randf_range(2.4, 3.8)
			var yaw := rng.randf() * TAU
			var is_oak := rng.randf() < float(belt[2])
			if not _tree_ok(p, cores, 2.5):
				continue
			var xf := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(s, s, s)), Vector3(p.x, 0, p.y))
			if is_oak:
				oaks.append(xf)
			else:
				pines.append(xf)
	var vill := FortressLayout3D.VILLAGE
	for i in VILLAGE_OAKS:
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf()) * vill.z
		var p := Vector2(vill.x, vill.y) + Vector2(cos(a), sin(a)) * r
		var s := rng.randf_range(1.1, 1.6)
		if not _tree_ok(p, cores, 3.0):
			continue
		var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s))
		if not FortressLayout3D.inside_town(p):
			oaks.append(Transform3D(basis, Vector3(p.x, 0, p.y)))
	const PIXEL_TREE := preload("res://scripts/pixel_tree_visual_3d.gd")
	var batches := [[], [], [], [], [], []]
	for trees in [pines, oaks]:
		for xf: Transform3D in trees:
			if preload("res://scripts/natural_world_3d.gd").in_lumber_camp(Vector2(xf.origin.x, xf.origin.z)):
				continue   # 2026-11-13: 벌목장 빈터
			var species := PIXEL_TREE.species_at(xf.origin.z)
			if FortressLayout3D.inside_town(Vector2(xf.origin.x, xf.origin.z)):
				species = 3
			var size := posmod(hash(xf.origin), 3)
			var height := xf.basis.x.length() * (2.7 + size * 0.55)
			batches[species + size].append(Transform3D(Basis.from_scale(Vector3.ONE * height), xf.origin))
	for variant in batches.size():
		PIXEL_TREE.add_batch(self, batches[variant], variant)
	_forest_trees = pines.size() + oaks.size()


## Three low clumps share the village ground-art palette and sit flush with the lawn.
func _plant_flower_patch(center: Vector2, angle: float) -> void:
	const FLOWERS := preload("res://assets/production/map_zones/flowers.png")
	for offset in [Vector2(-0.95, 0.1), Vector2(0.15, -0.32), Vector2(1.05, 0.24)]:
		var flower := Sprite3D.new()
		flower.name = "VillageFlowers"
		flower.texture = FLOWERS
		flower.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		flower.pixel_size = 0.088 if offset.x < 1.0 else 0.072
		flower.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		flower.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
		flower.flip_h = offset.x < 0
		flower.shaded = true
		flower.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var at := center + Vector2(offset).rotated(angle)
		flower.position = Vector3(at.x, 0.85 + (float(offset.x) + 1.0) * 0.08, at.y)
		add_child(flower)


func _add_field_fences() -> void:
	var segments: Array[Transform3D] = []
	for field in FortressLayout3D.FIELDS:
		var c: Vector2 = field[0]
		var h: Vector2 = field[1]
		var corners := [c - h, c + Vector2(h.x, -h.y), c + h, c + Vector2(-h.x, h.y)]
		for edge in 4:
			var from: Vector2 = corners[edge]
			var to: Vector2 = corners[(edge + 1) % 4]
			var count := maxi(3, int(round(from.distance_to(to) / 6.0)))
			if edge == 2 and count % 2 == 0:
				count += 1
			var scale_x := from.distance_to(to) / float(count) / 6.0
			var yaw := PI / 2.0 if edge % 2 == 1 else 0.0
			for segment in count:
				if edge == 2 and segment == (count >> 1):
					continue
				var p := from.lerp(to, (float(segment) + 0.5) / float(count))
				var basis := Basis(Vector3.UP, yaw).scaled_local(Vector3(scale_x, 1.55, 1.0))
				segments.append(Transform3D(basis, Vector3(p.x, 0.0, p.y)))
	_multimesh(ENV + "env_fence.glb", segments, "FieldFences")


## 마을 성벽 안 길(FortressLayout3D.STREETS)을 따라 집을 늘어세운다. 정면은 길을 보고(90도 단위),
## 길 가장자리에서 한 걸음 물러나며, 집 사이는 1~2.5u 띄운다. 막힌 자리는 건너뛰고 가끔 빈 텃밭을 둔다.
func _line_streets(cores: Array[Rect2]) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED + 31
	var count := 0
	for st in FortressLayout3D.STREETS:
		var a: Vector2 = st[0]
		var b: Vector2 = st[1]
		var length := a.distance_to(b)
		var dir := (b - a) / length
		var road_half := 3.0
		var sides: Array = [1, -1] if int(st[2]) == 0 else [int(st[2])]
		for side in sides:
			var n := Vector2(-dir.y, dir.x) * float(side)
			var front := -n
			var yaw := roundf(atan2(front.x, front.y) / (PI / 2.0)) * (PI / 2.0)
			var t := rng.randf_range(1.5, 4.5)
			while t < length:
				var kind := _pick(STREET_KINDS, rng.randf())
				var foot: Vector2 = KINDS[kind][1]
				if rng.randf() < 0.12:
					t += 7.5
					continue
				var c := a + dir * (t + foot.x / 2.0) + n * (road_half + 1.5 + foot.y / 2.0)
				if FortressLayout3D.inside_town(c) and \
						_place(kind, Vector3(c.x, 0, c.y), yaw, cores, count % 3 == 0, false):
					_homes.append([kind, c.x, c.y, yaw])
					count += 1
					t += foot.x + rng.randf_range(1.5, 3.8)
				else:
					t += 4.5
	_street_houses = count


## 가중치 목록 [[종류, 비중]...]에서 r(0~1)로 하나 고른다.
static func _pick(weights: Array, r: float) -> String:
	var total := 0.0
	for w in weights:
		total += float(w[1])
	var acc := 0.0
	for w in weights:
		acc += float(w[1]) / total
		if r <= acc:
			return w[0]
	return weights[weights.size() - 1][0]


func get_street_house_count() -> int:
	return _street_houses


## 집마다 옆·뒤에 마당 소품 1~3개(상자·통·텃밭·수레). 자리가 막히면 건너뛴다.
func _place_yards(cores: Array[Rect2]) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED + 11
	var homes: Array = _homes.duplicate()
	var service_yards := {
		"svc_kitchen": ["barrels", "crates"], "svc_alchemy": ["bed", "barrels"],
		"svc_smithy": ["stonepile", "weaponrack"], "svc_trading": ["cart", "crates"],
		"svc_farm": ["cart", "barrels"], "svc_warehouse": ["crates", "cart"],
		"svc_engineer": ["stonepile", "crates"], "svc_runesmith": ["stonepile", "barrels"]
	}
	for entry in LAYOUT:
		if service_yards.has(entry[0]) or entry[0] in ["house", "stonehouse", "longhouse", "shack", "barracks", "hero_townhouse", "hero_hall"]:
			homes.append(entry)
	for entry in homes:
		var foot: Vector2 = KINDS[entry[0]][1]
		var yaw: float = entry[3]
		var pos := Vector3(float(entry[1]), 0, float(entry[2]))
		var right := Vector3(cos(yaw), 0, -sin(yaw))
		var back := -Vector3(sin(yaw), 0, cos(yaw))
		var spots := [right * (foot.x / 2.0 + 1.3), -right * (foot.x / 2.0 + 1.3),
			back * (foot.y / 2.0 + 1.2) + right * rng.randf_range(-1.5, 1.5)]
		var props: Array = service_yards.get(entry[0], ["crates", "barrels", "bed"])
		var n := mini(props.size(), spots.size())
		# 마당 소품은 그 집에 붙여 둔다(집을 옮기면 함께 움직이고, 집이 없으면 남지 않는다).
		var holder: Node3D = null
		for h in get_children():
			if h.is_in_group("town_buildings_3d") and is_equal_approx(h.position.x, pos.x) and is_equal_approx(h.position.z, pos.z):
				holder = h
		if holder == null:
			continue
		for i in n:
			var kind: String = props[i]
			var off: Vector3 = spots[i]
			if _place(kind, pos + off + right * rng.randf_range(-0.6, 0.6), yaw + (PI / 2.0 if kind == "cart" else 0.0),
					cores, false, false) and holder != null:
				get_child(get_child_count() - 1).reparent(holder)


## 덤불(숲 가장자리·마당 둘레)과 작은 돌(길가·절벽 밑·풀밭)을 MultiMesh로 흩는다.
func _scatter_clutter(cores: Array[Rect2]) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED + 23
	var bushes: Array[Transform3D] = []
	var rocks: Array[Transform3D] = []
	# 숲 가장자리 덤불 고리
	for c in _grove_centers:
		for i in 7:
			var a := rng.randf() * TAU
			var p: Vector2 = c + Vector2(cos(a), sin(a)) * rng.randf_range(8.0, 12.0)
			_add_clutter(bushes, p, rng.randf_range(0.7, 1.3), rng, cores)
	# 집 둘레 덤불
	for entry in LAYOUT + _homes:
		if entry[0] in ["house", "stonehouse", "longhouse", "shack"]:
			var home := Vector2(float(entry[1]), float(entry[2]))
			for i in (1 if FortressLayout3D.inside_town(home) else 2):
				var a := rng.randf() * TAU
				var p := Vector2(float(entry[1]), float(entry[2])) + Vector2(cos(a), sin(a)) * rng.randf_range(4.0, 6.0)
				_add_clutter(bushes, p, rng.randf_range(0.6, 1.0), rng, cores)
	# 길가 돌: 길 구간마다 가장자리 바로 바깥에 드문드문
	for r in FortressLayout3D.ROADS:
		var a: Vector2 = r[0]
		var b: Vector2 = r[1]
		var length := a.distance_to(b)
		var dir := (b - a) / maxf(length, 0.001)
		var side := Vector2(-dir.y, dir.x)
		var t := rng.randf_range(2.0, 6.0)
		while t < length:
			var p := a + dir * t + side * (float(r[2]) + rng.randf_range(0.5, 1.2)) * (1.0 if rng.randf() < 0.5 else -1.0)
			if not FortressLayout3D.inside_town(p):
				_add_clutter(rocks, p, rng.randf_range(0.3, 0.55), rng, cores)
			t += rng.randf_range(7.0, 14.0)
	# 절벽 밑 돌무더기와 풀밭 돌
	for m in FortressLayout3D.MOUNTAINS:
		var c: Vector2 = m[1]
		for i in 6:
			var a := rng.randf() * TAU
			var p := c + Vector2(cos(a), sin(a)) * rng.randf_range(14.0, 26.0)
			if not FortressLayout3D.in_mountain(p) and FortressLayout3D.in_mountain(p, 5.0):
				_add_clutter(rocks, p, rng.randf_range(0.6, 1.3), rng, cores)
	for i in 200:
		var p := Vector2(rng.randf_range(-98, 182), rng.randf_range(-119, 196))
		if FortressLayout3D.inside_town(p) or FortressLayout3D.road_distance(p) < 3.0:
			continue
		_add_clutter(rocks, p, rng.randf_range(0.3, 0.7), rng, cores)
	_multimesh(ENV + "env_bush.glb", bushes, "Bushes")
	_multimesh(ENV + "env_rock.glb", rocks, "Pebbles")
	_clutter_count = bushes.size() + rocks.size()


func _add_clutter(out: Array[Transform3D], p: Vector2, s: float, rng: RandomNumberGenerator, cores: Array[Rect2]) -> void:
	var yaw := rng.randf() * TAU
	if FortressLayout3D.road_distance(p) < 0.3 or FortressLayout3D.in_field(p, 0.3) \
			or FortressLayout3D.in_stream(p, 0.8) or FortressLayout3D.in_mountain(p) \
			or FortressLayout3D.wall_distance(p) < 2.5 or FortressLayout3D.inside_estate(p):
		return
	for c in cores:
		if c.has_point(p):
			return
	for t in _taken:
		if t.has_point(p):
			return
	out.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(s, s, s)), Vector3(p.x, 0, p.y)))


func get_clutter_count() -> int:
	return _clutter_count


func _tree_ok(p: Vector2, cores: Array[Rect2], road_clear: float) -> bool:
	if FortressLayout3D.road_distance(p) < road_clear or FortressLayout3D.in_field(p, 1.0) \
			or (road_clear < 3.0 and FortressLayout3D.inside_town(p)) \
			or FortressLayout3D.in_stream(p, 2.0) or FortressLayout3D.in_mountain(p) \
			or FortressLayout3D.wall_distance(p) < 4.0 or FortressLayout3D.inside_estate(p):
		return false
	# 동쪽 큰 강(NaturalWorld3D) 물 위와 둑에도 심지 않는다. 다리 어귀(강가 길 둘레)는 다리를 가리지 않게 더 비운다.
	const NATURAL := preload("res://scripts/natural_world_3d.gd")
	var river_gap := absf(p.x - NATURAL.river_x(p.y)) - NATURAL.river_width(p.y) * 0.5
	if river_gap < 6.0 or (river_gap < 16.0 and FortressLayout3D.road_distance(p) < 12.0):
		return false
	for c in cores:
		if c.grow(1.5).has_point(p):
			return false
	for t in _taken:
		if t.grow(1.0).has_point(p):
			return false
	for t in _trees:
		if p.distance_to(t) < 1.5:
			return false
	return true


## GLB의 메시(여러 조각)를 조각마다 MultiMesh 하나로 그린다.
func _multimesh(path: String, xfs: Array[Transform3D], node_name: String) -> void:
	if xfs.is_empty():
		return
	var src := (load(path) as PackedScene).instantiate() as Node3D
	var holder := Node3D.new()
	holder.name = node_name
	add_child(holder)
	_mm_build(src, Transform3D.IDENTITY, xfs, holder)
	src.free()


func _mm_build(node: Node, parent_xf: Transform3D, xfs: Array[Transform3D], holder: Node3D) -> void:
	var xf := parent_xf
	if node is Node3D:
		xf = parent_xf * (node as Node3D).transform
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		var mesh := ((node as MeshInstance3D).mesh as Mesh).duplicate() as Mesh
		for s in mesh.get_surface_count():
			var base := mesh.surface_get_material(s)
			var mat := (base.duplicate() if base is StandardMaterial3D else StandardMaterial3D.new()) as StandardMaterial3D
			mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
			mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
			mat.roughness = 1.0
			mesh.surface_set_material(s, mat)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = xfs.size()
		for i in xfs.size():
			mm.set_instance_transform(i, xfs[i] * xf)
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		holder.add_child(mmi)
	for c in node.get_children():
		_mm_build(c, xf, xfs, holder)


static func _footprint(kind: String, pos: Vector3, yaw: float) -> Rect2:
	var foot: Vector2 = KINDS[kind][1]
	# 90도 회전이면 footprint 축이 바뀐다.
	var size := Vector2(foot.y, foot.x) if absf(sin(yaw)) > 0.5 else foot
	return Rect2(Vector2(pos.x, pos.z) - size / 2.0, size)


## 시설 등록: 호버 설명(BuildingHoverInfo)용 그룹·메타, 기능 화면이 있는 시설은 클릭 영역(INTERACTABLE).
func _register_service(node: Node3D, kind: String, rect: Rect2) -> void:
	node.add_to_group("service_buildings_3d")
	node.set_meta("service_type", kind)
	node.set_meta("footprint", rect.size)
	if not ServiceInteractable3D.has_target(kind):
		return
	var area := ServiceInteractable3D.new()
	area.name = "Interact"
	area.service_type = kind
	area.collision_layer = CollisionLayers3D.INTERACTABLE
	area.collision_mask = 0
	var shape := BoxShape3D.new()
	# 건물 노드가 BUILDING_SCALE로 커져 있으므로 자식 영역은 그만큼 나눈다.
	shape.size = Vector3(rect.size.x * 0.8, 6.0, rect.size.y * 0.8) / FortressLayout3D.BUILDING_SCALE
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position = Vector3(0, 3.0, 0)
	area.add_child(cs)
	node.add_child(area)


## 길·성벽·산·개울·밭·핵심 건물·초반 나무와 겹치면 막힌 것으로 본다.
func _blocked(rect: Rect2, cores: Array[Rect2], solid: bool) -> bool:
	for c in cores:
		if c.intersects(rect):
			return true
	var c0 := rect.get_center()
	var pts := [rect.position, rect.end, Vector2(rect.position.x, rect.end.y), Vector2(rect.end.x, rect.position.y),
		c0, Vector2(c0.x, rect.position.y), Vector2(c0.x, rect.end.y), Vector2(rect.position.x, c0.y), Vector2(rect.end.x, c0.y)]
	var wall_clear := 3.2 if solid else 1.8
	for p in pts:
		if FortressLayout3D.road_distance(p) < 0.0 or FortressLayout3D.wall_distance(p) < wall_clear \
				or FortressLayout3D.in_stream(p, 0.5) or FortressLayout3D.in_field(p) or FortressLayout3D.in_mountain(p):
			return true
	for t in _trees:
		if rect.grow(TREE_CLEAR if solid else 1.0).has_point(t):
			return true
	return false


func _core_rects() -> Array[Rect2]:
	var out: Array[Rect2] = []
	for b in get_tree().get_nodes_in_group("core_buildings_3d"):
		var core_type: String = b.get("core_type")
		if not BuildingDressing3D.CONFIG.has(core_type):
			continue
		var foot: Vector2 = BuildingDressing3D.CONFIG[core_type][0] + Vector2.ONE * (2.0 * CORE_MARGIN)
		var p := (b as Node3D).global_position
		out.append(Rect2(Vector2(p.x, p.z) - foot / 2.0, foot))
	return out


func _add_light(pos: Vector3, color: Color, energy: float, light_range: float, parent: Node = null) -> void:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = color
	l.light_energy = energy
	l.omni_range = light_range
	l.omni_attenuation = 1.3
	l.shadow_enabled = false
	(parent if parent != null else self).add_child(l)
	_night_lights.append(l)
	l.visible = _night_on
	NightLight3D.register(l, light_range)


func _on_phase_changed(phase: int, _day_number: int) -> void:
	var game_time := get_node_or_null("/root/GameTime")
	_set_night(game_time != null and phase == game_time.Phase.NIGHT)


func _set_night(on: bool) -> void:
	_night_on = on
	_night_lights = _night_lights.filter(func(l): return is_instance_valid(l))
	for l in _night_lights:
		(l as OmniLight3D).visible = on


## ── 민가 (2026-11-04) ──────────────────────────────────────────
## 새 게임에는 광장에서 가까운 길가 민가 STARTING_HOUSES채만 서 있고, 나머지 길가 자리는 풀밭으로 비운다.
## 플레이어는 건설 모드에서 원하는 곳에 민가를 짓는다(TownBuilder3D). 민가 1채 = 시설 일꾼 자리 +2(SquadCapacity).
func _convert_street_houses_to_plots(cores: Array[Rect2]) -> void:
	var houses: Array = get_children().filter(func(c): return c.is_in_group("houses_3d"))
	var plaza := Vector2(FortressLayout3D.PLAZA.x, FortressLayout3D.PLAZA.z)
	houses.sort_custom(func(a, b): return Vector2(a.position.x, a.position.z).distance_to(plaza) < Vector2(b.position.x, b.position.z).distance_to(plaza))
	var kept: Array = []
	for i in houses.size():
		var house: Node3D = houses[i]
		if i < STARTING_HOUSES:
			kept.append(house)
			continue
		var lot := _footprint(house.get_meta("town_kind"), house.position, house.rotation.y)
		_taken.erase(lot.grow(0.6))
		remove_child(house)
		house.queue_free()
	_homes = _homes.filter(func(entry): return kept.any(func(h): return is_equal_approx(h.position.x, float(entry[1])) and is_equal_approx(h.position.z, float(entry[2]))))
	var unlit_homes := kept.filter(func(h): return h.find_children("*", "OmniLight3D", false, false).is_empty())
	for i in mini(unlit_homes.size(), CENTRAL_HOME_SLOTS.size()):
		var house: Node3D = unlit_homes[i]
		var kind: String = house.get_meta("town_kind")
		var slot: Array = CENTRAL_HOME_SLOTS[i]
		var old_pos := house.position
		var old_lot := _footprint(kind, old_pos, house.rotation.y).grow(0.6)
		var lot := _footprint(kind, slot[0], slot[1])
		var clearance := lot.grow(1.2)
		if _blocked(clearance, cores, true) or _taken.any(func(t): return t != old_lot and t.intersects(clearance)):
			continue
		_taken.erase(old_lot)
		_taken.append(lot.grow(0.6))
		house.position = slot[0]
		house.rotation.y = slot[1]
		for entry in _homes:
			if is_equal_approx(entry[1], old_pos.x) and is_equal_approx(entry[2], old_pos.z):
				entry[1] = house.position.x
				entry[2] = house.position.z
				entry[3] = house.rotation.y
				break


## 민가 한 채를 짓는다(위치·겹침 검사와 비용은 호출자). 만든 민가 뿌리(StaticBody3D)를 돌려준다.
func build_house_at(kind: String, pos: Vector3, yaw: float) -> Node3D:
	if not kind in HOUSE_KINDS:
		return null
	var before := get_child_count()
	_place(kind, Vector3(pos.x, 0.0, pos.z), yaw, [], true, false, true)
	var house: Node3D = null
	for i in range(before, get_child_count()):
		var child := get_child(i)
		if child.is_in_group("houses_3d"):
			house = child
	refresh_aprons()
	NavigationPolicy3D.request_rebuild_debounced(get_tree())
	return house


## 감시탑(또는 마력탑 kind "mage_tower") 한 채를 짓는다(위치·비용 검사는 호출자). 만든 탑 뿌리를 돌려준다.
func build_tower_at(pos: Vector3, yaw: float, kind := "watchtower") -> Node3D:
	var before := get_child_count()
	_place(kind, Vector3(pos.x, 0.0, pos.z), yaw, [], true, false, true)
	var tower: Node3D = null
	for i in range(before, get_child_count()):
		var child := get_child(i)
		if child.get_meta("town_kind", "") == kind:
			tower = child
	NavigationPolicy3D.request_rebuild_debounced(get_tree())
	return tower


static func house_footprint(kind: String) -> Vector2:
	return KINDS[kind][1]


## 마당 흙빛(apron)을 지금 건물 위치로 다시 계산한다(건물을 옮긴 뒤 호출).
func refresh_aprons() -> void:
	var aprons: Array[Rect2] = _aprons.duplicate()
	for node in get_tree().get_nodes_in_group("town_buildings_3d"):
		if node.has_meta("apron_grow"):
			aprons.append(_footprint(String(node.get_meta("town_kind")), node.global_position, node.global_rotation.y).grow(float(node.get_meta("apron_grow"))))
	var ground := get_parent().get_node_or_null("GroundTiles3D")
	if ground != null:
		ground.set_aprons(aprons)
	# Coalesce moves and save restoration, then query after the physics update.
	var next_tick := get_tree().physics_frame
	if not _village_lots.is_empty() and not next_tick.is_connected(_refresh_village_visibility):
		next_tick.connect(_refresh_village_visibility, CONNECT_DEFERRED | CONNECT_ONE_SHOT)
