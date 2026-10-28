extends Node3D
class_name TownFill3D

## 통합(2026-10-27): 변방 분지 크로스로드의 채움. 평면은 FortressLayout3D, 기준은 컨셉아트 3장.
## - 마을(LAYOUT): 성벽 없이 숲속 공터에 열린 마을. 분수 광장과 노점, 넉넉한 간격의 목골조 집,
##   집 사이 텃밭·울타리·나무, 길가 등불. 영주 저택 앞마당 정원.
## - 서쪽 군사 구역(방벽 안쪽): 막사·망루·훈련장·천막촌·전사자 묘지와 추모비.
## - 서쪽 고개(방벽 바깥): 목책 두 줄·망루·화톳불·방책. 고개 너머 오염 지대: 수정·죽은 나무.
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
## 종류: [glb 경로, footprint(x, z), 충돌 여부, 밤 불빛(0 없음 / 1 창문 / 2 화톳불 / 3 등불)]
const KINDS := {
	"fountain": [TOWN + "town_fountain.glb", Vector2(6.6, 6.6), true, 0],
	"svc_alchemy": [SVC + "alchemy.glb", Vector2(8.6, 8.2), true, 1],
	"svc_kitchen": [SVC + "kitchen.glb", Vector2(11.8, 8.4), true, 1],
	"svc_smithy": [HERO + "hero_smithy.glb", Vector2(11.6, 8.4), true, 1],
	"svc_warehouse": [SVC + "warehouse.glb", Vector2(10.0, 8.5), true, 1],
	"svc_trading": [SVC + "trading.glb", Vector2(10.4, 8.3), true, 1],
	"svc_training": [SVC + "training.glb", Vector2(11.4, 9.4), true, 1],
	"svc_expedition": [SVC + "expedition.glb", Vector2(10.2, 8.6), true, 1],
	"svc_infirmary": [SVC + "infirmary.glb", Vector2(9.8, 8.5), true, 1],
	"svc_memorial": [SVC + "memorial.glb", Vector2(9.0, 9.0), true, 2],
	"svc_engineer": [SVC + "engineer.glb", Vector2(9.2, 8.4), true, 1],
	"svc_farm": [SVC + "farm.glb", Vector2(9.7, 8.1), true, 1],
	"longhouse": [HERO + "hero_hall.glb", Vector2(9.0, 9.8), true, 1],
	"hero_townhouse": [HERO + "hero_townhouse.glb", Vector2(9.0, 6.2), true, 1],
	"hero_hall": [HERO + "hero_hall.glb", Vector2(9.0, 9.8), true, 1],
	"house": [HERO + "hero_townhouse.glb", Vector2(9.0, 6.2), true, 1],
	"stonehouse": [HERO + "hero_stonehouse.glb", Vector2(6.8, 6.0), true, 1],
	"shack": [HERO + "hero_cottage.glb", Vector2(8.8, 6.6), true, 1],
	"tent": [TOWN + "town_tent.glb", Vector2(3.1, 3.3), true, 0],
	"crates": [TOWN + "town_crates.glb", Vector2(1.4, 1.2), false, 0],
	"barrels": [TOWN + "town_barrels.glb", Vector2(1.2, 1.2), false, 0],
	"cart": [TOWN + "town_cart.glb", Vector2(2.6, 1.3), false, 0],
	"ballista": [TOWN + "town_ballista.glb", Vector2(2.0, 2.0), false, 0],
	"barricade": [TOWN + "town_barricade.glb", Vector2(4.0, 1.0), false, 0],
	"barracks": [HERO + "hero_barracks.glb", Vector2(8.0, 6.6), true, 1],
	"watchtower": [FORT + "fort_watchtower.glb", Vector2(3.6, 3.6), true, 2],
	"dummies": [FORT + "fort_dummies.glb", Vector2(3.4, 0.8), false, 0],
	"targets": [FORT + "fort_targets.glb", Vector2(3.2, 1.2), false, 0],
	"weaponrack": [FORT + "fort_weaponrack.glb", Vector2(2.2, 0.8), false, 0],
	"graves": [FORT + "fort_graves.glb", Vector2(6.0, 4.5), false, 0],
	"memorial": [FORT + "fort_memorial.glb", Vector2(3.6, 3.6), true, 2],
	"scaffold": [FORT + "fort_scaffold.glb", Vector2(6.2, 2.2), false, 0],
	"stall": [FORT + "fort_stall.glb", Vector2(3.4, 2.4), false, 0],
	"brazier": [FORT + "fort_brazier.glb", Vector2(0.9, 0.9), false, 2],
	"stonepile": [FORT + "fort_stonepile.glb", Vector2(2.0, 1.4), false, 0],
	"hedge": [MANOR + "hedge.glb", Vector2(3.0, 0.7), false, 0],
	"bed": [MANOR + "bed.glb", Vector2(2.4, 1.4), false, 0],
	"statue": [MANOR + "statue.glb", Vector2(1.45, 1.45), false, 0],
	"lamp": [MANOR + "lamp.glb", Vector2(0.4, 0.4), false, 3],
	"palisade": [VALLEY + "valley_palisade.glb", Vector2(8.0, 2.0), true, 0],
	"windmill": [VALLEY + "valley_windmill.glb", Vector2(4.6, 4.6), true, 1],
	"bridge": [VALLEY + "valley_bridge.glb", Vector2(12.5, 4.4), false, 3],
	"crystals": [VALLEY + "valley_crystals.glb", Vector2(2.7, 1.9), false, 0],
	"deadtree": [VALLEY + "valley_deadtree.glb", Vector2(1.2, 1.2), false, 0],
	"rift": [VALLEY + "valley_rift.glb", Vector2(10.3, 2.9), false, 0],
	"crane": [VALLEY + "valley_crane.glb", Vector2(8.2, 3.0), false, 0],
	"cliffrock": [VALLEY + "valley_cliff.glb", Vector2(18.0, 15.0), true, 0],
	"fence": [ENV + "env_fence.glb", Vector2(4.0, 0.4), false, 0],
	"oak": [ENV + "env_oak.glb", Vector2(1.6, 1.6), false, 0],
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
	["stall", -8.0, 7.0, E], ["stall", 8.0, 7.0, W], ["stall", -8.0, -7.0, E], ["stall", 8.0, -7.0, W],
	["lamp", -5.7, -5.7, S], ["lamp", 5.7, 5.7, S], ["lamp", -5.7, 5.7, S], ["lamp", 5.7, -5.7, S],
	["crates", -10.0, 4.0, S], ["barrels", 10.5, 4.0, S],
	# 영주 저택 앞마당(북쪽 중앙): 진입로 등주, 생울타리. 선대 영주 석상 둘은 철문 밖 진입로 양옆
	["lamp", -3.1, -28.7, S], ["lamp", 3.1, -28.7, S],
	["hedge", -7.0, -28.8, S], ["hedge", 7.0, -28.8, S],
	["statue", -4.9, -19.6, S], ["statue", 4.9, -19.6, S],
	# 생산·지원 시설: 핵심 가게 바깥 블록에 큰길을 바라보게 선다(북쪽 줄 z -9.5, 남쪽 줄 z 11, 남쪽 골목 너머 z 42)
	["svc_alchemy", -41.0, -9.5, S], ["svc_expedition", -53.5, -9.5, S],
	["svc_warehouse", 36.5, -9.5, S], ["svc_trading", 49.5, -9.5, S],
	["svc_kitchen", -33.0, 11.0, S], ["svc_infirmary", -47.5, 11.0, S],
	["svc_smithy", 34.5, 11.0, S], ["svc_engineer", 48.5, 11.0, S],
	["svc_training", 30.0, 41.0, S], ["svc_memorial", -30.0, 41.0, S],
	["svc_farm", 72.0, 82.0, S],
	# 서쪽 군사 구역(마을 성벽과 서쪽 방벽 사이): 막사·망루·훈련장·천막촌·묘지
	["barracks", -93.8, -22.4, E], ["barracks", -93.8, 25.2, E],
	["watchtower", -96.6, -44.8, E], ["watchtower", -96.6, 47.6, E],
	["dummies", -77.0, 15.4, E], ["dummies", -77.0, 23.8, E], ["targets", -78.4, 36.4, E],
	["weaponrack", -74.2, 9.1, E], ["brazier", -73.5, 18.2, S], ["brazier", -73.5, 30.8, S],
	["tent", -93.8, 60.2, S], ["tent", -85.4, 58.8, S], ["tent", -75.6, 53.2, S],
	["crates", -77.0, -11.2, S], ["barrels", -75.6, -36.4, S], ["ballista", -99.4, -7.0, W], ["ballista", -99.4, 8.4, W],
	["graves", -93.8, -58.8, S], ["graves", -74.2, -58.8, S], ["memorial", -84.0, -56.7, S],
	# 서쪽 고개(방벽 바깥): 목책 두 줄(가운데 길은 비움)·망루·화톳불·방책
	["palisade", -128.8, -11.9, E], ["palisade", -128.8, 11.9, E], ["palisade", -154.0, -12.6, E],
	["palisade", -154.0, 12.6, E], ["watchtower", -120.4, -16.8, W], ["watchtower", -120.4, 16.8, W],
	["brazier", -120.4, -5.6, S], ["brazier", -120.4, 6.3, S], ["brazier", -145.6, -5.6, S], ["brazier", -145.6, 6.3, S],
	["barricade", -138.6, -9.8, E], ["barricade", -138.6, 11.2, E], ["stonepile", -114.8, 12.6, S],
	# 고개 너머 오염 지대(서쪽 보라)
	["crystals", -186.2, -9.8, S], ["crystals", -207.2, 16.8, E], ["crystals", -229.6, -12.6, S],
	["crystals", -249.2, 30.8, W], ["crystals", -194.6, -9.1, N], ["crystals", -266.0, -8.4, S],
	["deadtree", -179.2, 14.0, S], ["deadtree", -203.0, 2.8, E], ["deadtree", -221.2, 22.4, S],
	["deadtree", -238.0, -22.4, W], ["deadtree", -254.8, 8.4, S], ["rift", -235.2, 2.8, E],
	# 북쪽 고개 너머 균열
	["rift", -5.6, -210.0, S], ["rift", -14.0, -240.8, E], ["deadtree", -19.6, -196.0, S],
	["deadtree", 11.2, -221.2, S], ["deadtree", -2.8, -254.8, S], ["crystals", 14.0, -245.0, S],
	["watchtower", -25.2, -120.4, S], ["watchtower", 25.2, -120.4, S], ["brazier", -8.4, -123.2, S], ["brazier", 8.4, -123.2, S],
	# 남쪽 농장: 풍차·농가·울타리·수레
	["windmill", 65.8, 128.8, S], ["longhouse", 72.8, 98.0, W], ["house", -47.6, 134.4, E],
	["fence", 16.8, 74.9, S], ["fence", 28.0, 74.9, S], ["fence", 39.2, 74.9, S], ["fence", 50.4, 74.9, S],
	["fence", -25.2, 118.3, S], ["fence", -14.0, 118.3, S], ["cart", 61.6, 81.2, E], ["crates", 72.8, 114.8, S],
	# 동쪽 개울 돌다리(왕도), 동남쪽 채석장
	["bridge", 101.6, 14.7, S], ["cliffrock", 210.0, 109.2, N], ["crane", 176.4, 103.6, W],
	["stonepile", 196.0, 81.2, S], ["stonepile", 173.6, 114.8, E], ["cart", 165.2, 86.8, E],
]
## 숲 띠: [사각형, 개수, 활엽수 비율]. 길·밭·개울·마을·산 몸통·건물은 비운다(시각 전용).
const FOREST_BELTS := [
	[Rect2(-103.6, -128.8, 70, 56), 176, 0.2], [Rect2(50.4, -128.8, 112, 77), 272, 0.25],
	[Rect2(120.4, -50.4, 84, 98), 192, 0.35], [Rect2(-106.4, 64.4, 61.6, 84), 176, 0.3],
	[Rect2(81.2, 42, 84, 42), 80, 0.4], [Rect2(-98, 154, 210, 56), 224, 0.3],
	[Rect2(106.4, 120.4, 98, 70), 96, 0.4], [Rect2(-39.2, -128.8, 25.2, 42), 48, 0.2],
	[Rect2(14, -128.8, 28, 42), 48, 0.2],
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
	_line_streets(cores)
	_place_repairs()
	_place_yards(cores)
	_plant_forests(cores)
	_scatter_clutter(cores)
	var ground := get_parent().get_node_or_null("GroundTiles3D")
	if ground != null:
		ground.set_aprons(_aprons)
	var game_time := get_node_or_null("/root/GameTime")
	if game_time != null:
		game_time.phase_changed.connect(_on_phase_changed)
		_set_night(game_time.get_phase() == game_time.Phase.NIGHT)
	else:
		_set_night(false)


func get_placed_count() -> int:
	return _placed


## 손으로 놓은 LAYOUT 중 겹쳐서 빠진 개수(0이어야 정상).
func get_skipped_count() -> int:
	return _skipped


## 장식 숲 나무 수(띠 + 마을 활엽수).
func get_district_house_count() -> int:
	return _forest_trees


func _place(kind: String, pos: Vector3, yaw: float, cores: Array[Rect2], lit: bool, hand: bool) -> bool:
	var spec: Array = KINDS[kind]
	var rect := _footprint(kind, pos, yaw)
	if not kind in FREE_KINDS and _blocked(rect, cores, spec[2]):
		return false
	for t in _taken:
		if t.intersects(rect):
			if hand:
				push_warning("TownFill3D: %s overlaps another placed object" % kind)
			return false
	_taken.append(rect.grow(0.6 if spec[2] else 0.2))
	var scene := load(String(spec[0])) as PackedScene
	var node := scene.instantiate() as Node3D
	node.position = pos
	node.rotation.y = yaw
	add_child(node)
	BuildingDressing3D._toon_no_shadow(node)
	if kind in ["windmill", "cliffrock", "watchtower", "longhouse", "hero_townhouse", "hero_hall"] or kind.begins_with("svc_"):
		for mi in node.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if spec[2]:
		var shape := BoxShape3D.new()
		shape.size = Vector3(rect.size.x - 0.4, 2.4, rect.size.y - 0.4)
		var cs := CollisionShape3D.new()
		cs.shape = shape
		cs.position = pos + Vector3(0, 1.2, 0)
		_body.add_child(cs)
	if kind in ["house", "stonehouse", "shack", "barracks", "longhouse", "hero_townhouse", "hero_hall"] or kind.begins_with("svc_"):
		_aprons.append(rect.grow(0.8))
	if kind.begins_with("svc_"):
		_register_service(node, kind, rect)
	var light_kind: int = spec[3]
	if light_kind == 1 and lit:
		var front := Vector3(sin(yaw), 0.0, cos(yaw))
		_add_light(pos + front * (spec[1].y / 2.0 + 0.6) + Vector3(0, 1.3, 0), WINDOW_LIGHT, 0.9, 4.5)
	elif light_kind == 2:
		_add_light(pos + Vector3(0, 1.6 if kind != "watchtower" else 5.6, 0), FIRE_LIGHT, 1.6, 7.0)
	elif light_kind == 3:
		_add_light(pos + Vector3(0, 2.3, 0), WINDOW_LIGHT, 1.0, 4.5)
	_placed += 1
	return true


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
		for k in maxi(2, int(belt[1]) / 14):
			centers.append(area.position + Vector2(rng.randf() * area.size.x, rng.randf() * area.size.y))
		_grove_centers.append_array(centers)
		for i in int(belt[1]):
			var c: Vector2 = centers[rng.randi() % centers.size()]
			var p := c + Vector2(rng.randfn(0.0, 5.5), rng.randfn(0.0, 4.5))
			var s := rng.randf_range(1.3, 2.2)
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
		oaks.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), Vector3(p.x, 0, p.y)))
	_multimesh(ENV + "env_pine.glb", pines, "ForestPines")
	_multimesh(ENV + "env_oak.glb", oaks, "ForestOaks")
	_forest_trees = pines.size() + oaks.size()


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
		var road_half := 2.0
		var sides: Array = [1, -1] if int(st[2]) == 0 else [int(st[2])]
		for side in sides:
			var n := Vector2(-dir.y, dir.x) * float(side)
			var front := -n
			var yaw := roundf(atan2(front.x, front.y) / (PI / 2.0)) * (PI / 2.0)
			var t := rng.randf_range(1.0, 3.0)
			while t < length:
				var kind := _pick(STREET_KINDS, rng.randf())
				var foot: Vector2 = KINDS[kind][1]
				if rng.randf() < 0.12:
					t += 5.0
					continue
				var c := a + dir * (t + foot.x / 2.0) + n * (road_half + 1.0 + foot.y / 2.0)
				if FortressLayout3D.inside_town(c) and \
						_place(kind, Vector3(c.x, 0, c.y), yaw, cores, count % 3 == 0, false):
					_homes.append([kind, c.x, c.y, yaw])
					count += 1
					t += foot.x + rng.randf_range(1.0, 2.5)
				else:
					t += 3.0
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
	for entry in LAYOUT:
		if entry[0] in ["house", "stonehouse", "longhouse", "shack", "barracks", "hero_townhouse", "hero_hall"]:
			homes.append(entry)
	for entry in homes:
		var foot: Vector2 = KINDS[entry[0]][1]
		var yaw: float = entry[3]
		var pos := Vector3(float(entry[1]), 0, float(entry[2]))
		var right := Vector3(cos(yaw), 0, -sin(yaw))
		var back := -Vector3(sin(yaw), 0, cos(yaw))
		var spots := [right * (foot.x / 2.0 + 1.3), -right * (foot.x / 2.0 + 1.3),
			back * (foot.y / 2.0 + 1.2) + right * rng.randf_range(-1.5, 1.5)]
		var n := rng.randi_range(1, 3)
		for i in n:
			var kind: String = ["crates", "barrels", "barrels", "bed", "cart"][rng.randi() % 5]
			var off: Vector3 = spots[(i + rng.randi()) % spots.size()]
			_place(kind, pos + off + right * rng.randf_range(-0.6, 0.6), yaw + (PI / 2.0 if kind == "cart" else 0.0),
				cores, false, false)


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
	shape.size = Vector3(rect.size.x * 0.8, 6.0, rect.size.y * 0.8)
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


func _add_light(pos: Vector3, color: Color, energy: float, light_range: float) -> void:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = color
	l.light_energy = energy
	l.omni_range = light_range
	l.omni_attenuation = 1.3
	l.shadow_enabled = false
	add_child(l)
	_night_lights.append(l)


func _on_phase_changed(phase: int, _day_number: int) -> void:
	var game_time := get_node_or_null("/root/GameTime")
	_set_night(game_time != null and phase == game_time.Phase.NIGHT)


func _set_night(on: bool) -> void:
	for l in _night_lights:
		(l as OmniLight3D).visible = on
