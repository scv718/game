extends Node3D
class_name TownFill3D

## 통합(2026-10-27): 최전선 요새 크로스로드의 성내 채움. 평면은 FortressLayout3D를 따른다.
## - 손으로 놓는 랜드마크(LAYOUT): 광장 분수대·노점, 서쪽 군사 구역(막사·훈련장·망루·천막촌),
##   북서 전사자 묘지와 추모비, 두 성벽 사이 살상 지대의 방책·화로, 성문 안 노포, 영주 저택 앞마당 정원.
## - 구역 채움(DISTRICTS): 민간 구역과 동문 밖 판자촌에 민가·석조집·판잣집을 결정적 난수 격자로
##   깐다. 길·성벽·핵심 건물·다른 집·초반 나무와 겹치는 칸은 건너뛰고, 정면은 가장 가까운 길을 본다.
## - 무너진 성벽 구간마다 안쪽에 보수 비계와 석재 더미를 둔다(TownWall3D.get_broken_transforms).
## - 집·막사·망루는 정적 BoxShape(BUILDING layer)로 내비게이션에 반영, 소품은 시각 전용.
## - 놓은 집들의 자갈 앞마당을 지면(GroundTiles3D.set_aprons)에 넘긴다.
## WorldContent3D 아래에서 TownWall3D 다음에 생성되어 첫 nav bake 전에 존재한다.

const TOWN := "res://assets/production/lowpoly_town/"
const FORT := "res://assets/production/lowpoly_fort/"
const MANOR := "res://assets/production/lowpoly_manor/"
## 종류: [glb 경로, footprint(x, z), 충돌 여부, 밤 불빛(0 없음 / 1 창문 / 2 화톳불 / 3 등불)]
const KINDS := {
	"fountain": [TOWN + "town_fountain.glb", Vector2(6.6, 6.6), true, 0],
	"house": [TOWN + "town_house.glb", Vector2(4.4, 3.8), true, 1],
	"stonehouse": [TOWN + "town_stonehouse.glb", Vector2(4.8, 4.0), true, 1],
	"shack": [TOWN + "town_shack.glb", Vector2(3.8, 3.0), true, 0],
	"tent": [TOWN + "town_tent.glb", Vector2(3.1, 3.3), true, 0],
	"crates": [TOWN + "town_crates.glb", Vector2(1.4, 1.2), false, 0],
	"barrels": [TOWN + "town_barrels.glb", Vector2(1.2, 1.2), false, 0],
	"cart": [TOWN + "town_cart.glb", Vector2(2.6, 1.3), false, 0],
	"ballista": [TOWN + "town_ballista.glb", Vector2(2.0, 2.0), false, 0],
	"barricade": [TOWN + "town_barricade.glb", Vector2(4.0, 1.0), false, 0],
	"barracks": ["res://assets/production/lowpoly_buildings/barracks.glb", Vector2(7.0, 6.0), true, 1],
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
}
## 회전: 0 = 정면 +Z(남쪽), PI = 북쪽, PI/2 = 동쪽, -PI/2 = 서쪽
const N := PI
const S := 0.0
const E := PI / 2.0
const W := -PI / 2.0
## [종류, x, z, 바라보는 방향]
const LAYOUT := [
	# 중앙 광장: 분수대(광장 원 = FortressLayout3D.PLAZA)와 노점
	["fountain", 1.5, 1.0, S],
	["stall", -7.0, -4.5, E], ["stall", 9.5, -6.0, W], ["stall", -6.5, 13.5, E], ["stall", 10.0, -11.0, W],
	["crates", -10.5, -6.0, S], ["barrels", 7.0, -15.0, S], ["cart", -24.0, 4.5, E],
	["barrels", -11.0, 3.4, S], ["crates", -4.5, 19.0, S], ["crates", -2.5, 16.5, S],
	# 영주 저택 앞마당: 진입로 양옆 등주, 저택 앞 생울타리, 화단, 선대 영주 석상 둘
	["lamp", 23.0, 4.0, S], ["lamp", 27.0, 4.0, S], ["lamp", 23.0, 6.8, S], ["lamp", 27.0, 6.8, S],
	["hedge", 20.0, 3.2, S], ["hedge", 30.0, 3.2, S], ["bed", 21.0, 6.2, S], ["bed", 29.0, 6.2, S],
	["statue", 18.0, 6.0, S], ["statue", 32.0, 6.0, S],
	["hedge", 17.2, -7.0, E], ["hedge", 32.8, -7.0, E],
	# 서쪽 군사 구역: 막사 두 동, 망루, 훈련장, 천막촌
	["barracks", -43.5, -14.0, E], ["barracks", -43.5, -23.5, E],
	["watchtower", -44.5, -35.0, E], ["watchtower", -44.5, 35.0, E],
	["dummies", -42.0, 9.0, E], ["dummies", -42.0, 15.0, E], ["targets", -44.5, 22.0, E],
	["weaponrack", -39.0, 6.5, E], ["brazier", -39.0, 12.0, S], ["brazier", -39.0, 19.0, S],
	["tent", -30.0, 27.0, S], ["tent", -25.5, 30.0, S], ["tent", -30.5, 34.0, S], ["tent", -25.0, 37.5, S],
	["tent", -31.0, 41.0, S], ["brazier", -27.5, 24.0, S],
	["crates", -39.0, -8.0, S], ["barrels", -39.5, -29.5, S],
	# 군사 구역 안쪽: 셋째 막사와 무기고(석조), 보급 상자
	["barracks", -28.0, 12.5, N], ["stonehouse", -28.0, -11.5, S], ["stonehouse", -27.5, -20.5, S],
	["crates", -24.0, -15.5, S], ["barrels", -32.0, 7.0, S], ["cart", -24.0, 17.5, E],
	# 북서 전사자 묘지와 군사 골목 끝 추모비
	["graves", -29.0, -39.0, S], ["graves", -22.5, -39.0, S], ["graves", -29.0, -33.5, S],
	["graves", -22.5, -33.5, S], ["memorial", -36.0, -35.5, S],
	# 두 성벽 사이 살상 지대: 방책 두 줄(엇갈림), 서문 길 양옆 화로
	["barricade", -57.5, -32.0, E], ["barricade", -57.5, -22.0, E], ["barricade", -57.5, -9.0, E],
	["barricade", -57.5, 9.0, E], ["barricade", -57.5, 22.0, E], ["barricade", -57.5, 32.0, E],
	["barricade", -53.5, -27.0, E], ["barricade", -53.5, -15.0, E], ["barricade", -53.5, 15.0, E],
	["barricade", -53.5, 27.0, E],
	["brazier", -56.0, -4.0, S], ["brazier", -56.0, 4.0, S],
	# 내성문 안쪽 노포(서쪽 조준), 북·남문 안쪽 노포
	["ballista", -45.0, -6.0, W], ["ballista", -45.0, 6.0, W],
	["ballista", 6.5, -45.0, N], ["ballista", -4.5, 45.0, S],
]
## 구역 채움: [사각형, 성 안 여부, 종류 가중치 [[종류, 비중]...], 이웃 간격]
const DISTRICTS := [
	[Rect2(-12, -47, 60, 33), true, [["house", 5], ["stonehouse", 3], ["shack", 2]], Vector2(6.4, 6.0)],
	[Rect2(-19, 15, 70, 33), true, [["house", 5], ["stonehouse", 2], ["shack", 3]], Vector2(6.4, 6.0)],
	[Rect2(37, -30, 20, 58), true, [["house", 4], ["stonehouse", 3], ["shack", 2]], Vector2(6.2, 6.2)],
	[Rect2(-19, -34, 10, 20), true, [["house", 4], ["shack", 3]], Vector2(6.2, 6.0)],
	# 동문 밖 판자촌(왕도 양옆, 성벽에 다 못 들어온 사람들)
	[Rect2(68, -20, 22, 16), false, [["shack", 5], ["tent", 3]], Vector2(5.2, 5.0)],
	[Rect2(68, 5, 22, 16), false, [["shack", 5], ["tent", 3]], Vector2(5.2, 5.0)],
]
const SEED := 7349
const WINDOW_LIGHT := Color(1.0, 0.7, 0.4)
const FIRE_LIGHT := Color(1.0, 0.6, 0.3)
## 핵심 건물 주변 비움 여유(footprint 반폭 + 이 값)
const CORE_MARGIN := 1.0
## 초반 벌목용 나무(WorldMap.STARTER_TREES, 논리 px * 0.125) 주변은 비운다.
const TREE_CLEAR := 4.0

var _body: StaticBody3D
var _night_lights: Array = []
var _placed := 0
var _skipped := 0
var _district_houses := 0
var _taken: Array[Rect2] = []
var _aprons: Array[Rect2] = []
var _trees: Array[Vector2] = []


func _ready() -> void:
	_body = StaticBody3D.new()
	_body.name = "TownFillBody"
	_body.collision_layer = CollisionLayers3D.BUILDING
	_body.collision_mask = 0
	add_child(_body)
	for t in MapLayout3D.outer_starter_trees():
		_trees.append(t * WorldCoords3D.PX_TO_UNIT)
	var cores := _core_rects()
	var i := 0
	for entry in LAYOUT:
		if not _place(entry[0], Vector3(float(entry[1]), 0.0, float(entry[2])), entry[3], cores, i % 2 == 0, true):
			_skipped += 1
			push_warning("TownFill3D: %s at (%s, %s) overlaps road/wall/core, skipped" % [entry[0], entry[1], entry[2]])
		i += 1
	_place_repairs()
	_fill_districts(cores)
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


func get_district_house_count() -> int:
	return _district_houses


func _place(kind: String, pos: Vector3, yaw: float, cores: Array[Rect2], lit: bool, hand: bool) -> bool:
	var spec: Array = KINDS[kind]
	var rect := _footprint(kind, pos, yaw)
	# 분수대는 광장(포장) 한가운데, 비계는 무너진 성벽 바로 앞에 놓이는 것이 정상이다.
	if kind != "fountain" and kind != "scaffold" and _blocked(rect, cores, spec[2]):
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
	if spec[2]:
		var shape := BoxShape3D.new()
		shape.size = Vector3(rect.size.x - 0.4, 2.4, rect.size.y - 0.4)
		var cs := CollisionShape3D.new()
		cs.shape = shape
		cs.position = pos + Vector3(0, 1.2, 0)
		_body.add_child(cs)
	if kind in ["house", "stonehouse", "shack", "barracks"]:
		_aprons.append(rect.grow(0.8))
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


## 무너진 성벽 안쪽에 보수 비계 + 석재 더미.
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


## 구역마다 결정적 난수 격자로 집을 깐다.
func _fill_districts(cores: Array[Rect2]) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var count := 0
	for d in DISTRICTS:
		var area: Rect2 = d[0]
		var inside: bool = d[1]
		var weights: Array = d[2]
		var step: Vector2 = d[3]
		var y := area.position.y + step.y / 2.0
		while y < area.end.y:
			var x := area.position.x + step.x / 2.0
			while x < area.end.x:
				var p := Vector2(x + rng.randf_range(-0.8, 0.8), y + rng.randf_range(-0.6, 0.6))
				var roll := rng.randf()
				var kind := _pick(weights, rng.randf())
				x += step.x
				# 빈터(텃밭·마당)를 남겨 격자처럼 보이지 않게 한다.
				if roll < 0.14:
					continue
				if inside != FortressLayout3D.inside_outer(p) or FortressLayout3D.inside_estate(p):
					continue
				var yaw := _face_road(p)
				if _place(kind, Vector3(p.x, 0, p.y), yaw, cores, count % 3 == 0, false):
					count += 1
			y += step.y
	_district_houses = count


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


## 네 방향 중 길에 가장 가까워지는 쪽을 정면으로 삼는다.
static func _face_road(p: Vector2) -> float:
	var best := S
	var best_d := INF
	for pair in [[S, Vector2(0, 4)], [N, Vector2(0, -4)], [E, Vector2(4, 0)], [W, Vector2(-4, 0)]]:
		var d: float = FortressLayout3D.road_distance(p + pair[1])
		if d < best_d:
			best_d = d
			best = pair[0]
	return best


static func _footprint(kind: String, pos: Vector3, yaw: float) -> Rect2:
	var foot: Vector2 = KINDS[kind][1]
	# 90도 회전이면 footprint 축이 바뀐다.
	var size := Vector2(foot.y, foot.x) if absf(sin(yaw)) > 0.5 else foot
	return Rect2(Vector2(pos.x, pos.z) - size / 2.0, size)


## 길·성벽·핵심 건물·초반 나무와 겹치면 막힌 것으로 본다. 충돌체가 있는 것은 성벽에서 더 띄운다.
func _blocked(rect: Rect2, cores: Array[Rect2], solid: bool) -> bool:
	for c in cores:
		if c.intersects(rect):
			return true
	var c0 := rect.get_center()
	var pts := [rect.position, rect.end, Vector2(rect.position.x, rect.end.y), Vector2(rect.end.x, rect.position.y),
		c0, Vector2(c0.x, rect.position.y), Vector2(c0.x, rect.end.y), Vector2(rect.position.x, c0.y), Vector2(rect.end.x, c0.y)]
	var wall_clear := 3.2 if solid else 1.8
	for p in pts:
		if FortressLayout3D.road_distance(p) < 0.0 or FortressLayout3D.wall_distance(p) < wall_clear:
			return true
	for t in _trees:
		if rect.grow(TREE_CLEAR).has_point(t):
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
