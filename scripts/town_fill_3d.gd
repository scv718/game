extends Node3D
class_name TownFill3D

## 통합(2026-10-27): 성벽 안 채움(크로스로드식 밀집 성내). 원작처럼 구획 없이 자라난 용병 도시.
## - 민가·석조집·판잣집: 성벽 안쪽에 등을 대고 안쪽(도시 중심)을 향해 늘어선다.
##   가운데(핵심 건물과 플레이어 건설 공간)는 비워 둔다.
## - 용병 천막촌(북서), 성문 안쪽 노포·방책, 길가 상자·통·수레.
## - 집은 정적 BoxShape(BUILDING layer)로 내비게이션에 반영, 소품은 시각 전용.
## - 배치가 흙길이나 핵심 건물에 겹치면 건너뛰고 경고만 남긴다(지도 수정 시 안전장치).
## WorldContent3D 아래에서 TownWall3D 다음에 생성되어 첫 nav bake 전에 존재한다.

const DIR := "res://assets/production/lowpoly_town/"
## 종류: [glb, footprint(x, z), 충돌 여부, 밤 창문 빛]
const KINDS := {
	"fountain": ["town_fountain.glb", Vector2(6.6, 6.6), true, false],
	"house": ["town_house.glb", Vector2(4.4, 3.8), true, true],
	"stonehouse": ["town_stonehouse.glb", Vector2(4.8, 4.0), true, true],
	"shack": ["town_shack.glb", Vector2(3.8, 3.0), true, false],
	"tent": ["town_tent.glb", Vector2(3.1, 3.3), true, false],
	"crates": ["town_crates.glb", Vector2(1.4, 1.2), false, false],
	"barrels": ["town_barrels.glb", Vector2(1.2, 1.2), false, false],
	"cart": ["town_cart.glb", Vector2(2.6, 1.3), false, false],
	"ballista": ["town_ballista.glb", Vector2(2.0, 2.0), false, false],
	"barricade": ["town_barricade.glb", Vector2(4.0, 1.0), false, false],
}
## 회전: 0 = 정면 +Z(남쪽), PI = 북쪽, PI/2 = 동쪽, -PI/2 = 서쪽
const N := PI
const S := 0.0
const E := PI / 2.0
const W := -PI / 2.0
## [종류, x, z, 바라보는 방향]
const LAYOUT := [
	# 중앙 광장 분수대(광장 원 = GroundTiles3D.PLAZA)
	["fountain", 1.5, 1.0, S],
	# 북쪽 성벽 안쪽(남향)
	["stonehouse", -29.0, -30.5, S], ["house", -23.0, -31.0, S], ["shack", -17.5, -31.5, S],
	["house", -12.0, -31.0, S], ["shack", 10.5, -31.5, S], ["house", 16.0, -31.0, S],
	["stonehouse", 22.0, -30.5, S], ["house", 28.5, -31.0, S],
	# 남쪽 성벽 안쪽(북향)
	["house", -29.0, 31.0, N], ["shack", -23.5, 31.5, N], ["stonehouse", -17.5, 30.5, N],
	["house", -11.5, 31.0, N], ["house", 10.0, 31.0, N], ["shack", 15.5, 31.5, N],
	["house", 21.0, 31.0, N], ["stonehouse", 27.5, 30.5, N],
	# 서쪽 성벽 안쪽(동향)
	["house", -31.0, -23.0, E], ["shack", -31.5, -17.5, E], ["house", -31.0, 11.0, E],
	["stonehouse", -30.5, 17.0, E], ["shack", -31.5, 23.0, E],
	# 동쪽 성벽 안쪽(서향) - 거점 옆은 비운다
	["house", 31.0, -23.0, W], ["shack", 31.5, -17.0, W], ["house", 31.0, 13.0, W],
	["stonehouse", 30.5, 18.5, W], ["house", 31.0, 24.5, W],
	# 용병 천막촌(북서 안쪽)
	["tent", -23.0, -14.0, S], ["tent", -18.5, -16.5, S], ["tent", -24.0, -21.0, S],
	["tent", -17.0, -22.5, S],
	# 성문 안쪽 노포와 방책(길 옆, 바깥을 겨눔)
	["ballista", 5.5, -30.0, N], ["ballista", -5.0, 30.0, S], ["ballista", -30.0, 5.5, W],
	["ballista", 27.0, 8.0, E],
	["barricade", -30.5, -5.0, E], ["barricade", 31.5, 8.2, W], ["barricade", -6.0, -30.5, S],
	["barricade", 6.5, 30.5, S],
	# 길가 소품
	["crates", -8.5, -5.5, S], ["barrels", -10.0, -4.5, S], ["cart", 6.5, -9.0, E],
	["crates", 10.0, 5.2, S], ["barrels", -11.0, 3.4, S], ["crates", 14.5, 6.0, S],
	["cart", -19.5, 4.5, E], ["barrels", 18.0, 6.0, S], ["crates", -20.0, -3.0, S],
	["barrels", 4.5, 16.5, S], ["crates", -2.5, 16.0, S],
]
const WINDOW_LIGHT := Color(1.0, 0.7, 0.4)
## 핵심 건물 주변 비움 여유(footprint 반폭 + 이 값)
const CORE_MARGIN := 1.0

var _body: StaticBody3D
var _night_lights: Array = []
var _placed := 0
var _skipped := 0


func _ready() -> void:
	_body = StaticBody3D.new()
	_body.name = "TownFillBody"
	_body.collision_layer = CollisionLayers3D.BUILDING
	_body.collision_mask = 0
	add_child(_body)
	var cores := _core_rects()
	var i := 0
	for entry in LAYOUT:
		_place(entry, cores, i)
		i += 1
	var game_time := get_node_or_null("/root/GameTime")
	if game_time != null:
		game_time.phase_changed.connect(_on_phase_changed)
		_set_night(game_time.get_phase() == game_time.Phase.NIGHT)
	else:
		_set_night(false)


## 자갈 앞마당을 깔 집 사각형(footprint + 1.6u). GroundTiles3D가 LAYOUT만으로 계산한다.
static func apron_rects() -> Array[Rect2]:
	var out: Array[Rect2] = []
	for entry in LAYOUT:
		var kind: String = entry[0]
		if kind not in ["house", "stonehouse", "shack"]:
			continue
		var foot: Vector2 = KINDS[kind][1]
		var yaw: float = entry[3]
		var size := Vector2(foot.y, foot.x) if absf(sin(yaw)) > 0.5 else foot
		size += Vector2(1.6, 1.6)
		out.append(Rect2(Vector2(float(entry[1]), float(entry[2])) - size / 2.0, size))
	return out


func get_placed_count() -> int:
	return _placed


func get_skipped_count() -> int:
	return _skipped


func _place(entry: Array, cores: Array[Rect2], index: int) -> void:
	var kind: String = entry[0]
	var pos := Vector3(float(entry[1]), 0.0, float(entry[2]))
	var yaw: float = entry[3]
	var spec: Array = KINDS[kind]
	var foot: Vector2 = spec[1]
	# 90도 회전이면 footprint 축이 바뀐다.
	var swapped := absf(sin(yaw)) > 0.5
	var size := Vector2(foot.y, foot.x) if swapped else foot
	var rect := Rect2(Vector2(pos.x, pos.z) - size / 2.0, size)
	# 분수대는 광장(포장) 한가운데에 놓이는 것이 정상이다.
	if kind != "fountain" and _blocked(rect, cores):
		_skipped += 1
		push_warning("TownFill3D: %s at %s overlaps road/core building, skipped" % [kind, pos])
		return
	var scene := load(DIR + String(spec[0])) as PackedScene
	var node := scene.instantiate() as Node3D
	node.position = pos
	node.rotation.y = yaw
	add_child(node)
	BuildingDressing3D._toon_no_shadow(node)
	if spec[2]:
		var shape := BoxShape3D.new()
		shape.size = Vector3(size.x - 0.4, 2.4, size.y - 0.4)
		var cs := CollisionShape3D.new()
		cs.shape = shape
		cs.position = pos + Vector3(0, 1.2, 0)
		_body.add_child(cs)
	# 집 절반 정도만 창문 빛(밤 거리가 고르게 밝지 않게)
	if spec[3] and index % 2 == 0:
		var front := Vector3(sin(yaw), 0.0, cos(yaw))
		_add_light(pos + front * (foot.y / 2.0 + 0.6) + Vector3(0, 1.3, 0))
	_placed += 1


## 흙길(덤불 회피와 같은 거리 함수) 또는 핵심 건물과 겹치면 막힌 것으로 본다.
func _blocked(rect: Rect2, cores: Array[Rect2]) -> bool:
	for c in cores:
		if c.intersects(rect):
			return true
	# 사각형 네 귀와 변 중점이 길 위에 있으면 막힘
	var pts := [rect.position, rect.end, Vector2(rect.position.x, rect.end.y), Vector2(rect.end.x, rect.position.y),
		rect.get_center(), Vector2(rect.get_center().x, rect.position.y), Vector2(rect.get_center().x, rect.end.y),
		Vector2(rect.position.x, rect.get_center().y), Vector2(rect.end.x, rect.get_center().y)]
	for p in pts:
		if GroundTiles3D.road_distance(p) < 0.0:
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


func _add_light(pos: Vector3) -> void:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = WINDOW_LIGHT
	l.light_energy = 0.9
	l.omni_range = 4.5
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
