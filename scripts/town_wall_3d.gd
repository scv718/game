extends Node3D
class_name TownWall3D

## 통합(2026-10-27): 크로스로드식 옛 성벽. 마을 중심을 둘러싼 사각 성벽 + 사방 성문.
## 원작 설정(제국이 세운 국경 요새, 오래 방치되어 낡고 군데군데 무너짐)을 따른다.
## - 모서리 탑 4개, 각 면 중앙(축 위)에 성문. 성문 사이는 직선/무너진 구간을 길이에 맞춰 늘려 채운다.
## - 충돌: 구간마다 정적 BoxShape(BUILDING layer). 내비게이션 bake가 이 collider를 읽어
##   적·용병·주민은 성문으로만 드나든다. 성문 통로(6u)는 비워 둔다.
##   플레이어 건설 벽(wall_3d, WALL layer)과 달리 공격 대상이 아닌 지형 취급이다.
## - 밤: 탑 화로와 성문 횃불 위치에 점광원(NIGHT에만).
## WorldContent3D 아래에 붙어 NavigationManager3D의 첫 bake보다 먼저 존재한다.

const STRAIGHT := preload("res://assets/production/lowpoly_walls/wall_straight.glb")
const BROKEN := preload("res://assets/production/lowpoly_walls/wall_broken.glb")
const TOWER := preload("res://assets/production/lowpoly_walls/wall_tower.glb")
const GATE := preload("res://assets/production/lowpoly_walls/wall_gate.glb")

## 성벽 중심선의 반 크기(마을 중심 원점 기준). 집결점(±38)은 성문 바로 바깥이 된다.
const HALF := 36.0
const SEG_LEN := 8.0
const THICK := 2.2
const WALL_H := 4.2
const TOWER_W := 5.0
const TOWER_H := 6.0
const GATE_OPEN := 6.0
const GATE_TOWER_W := 3.6
const GATE_DEPTH := 3.6
const GATE_H := 5.6
const FIRE_LIGHT := Color(1.0, 0.62, 0.32)
## 무너진 구간: (면, 구간 인덱스). 부패지·포탈이 있는 서쪽이 가장 많이 상했다.
const BROKEN_SEGMENTS := [["west", 1], ["west", 5], ["north", 6], ["south", 2]]

var _body: StaticBody3D
var _night_lights: Array = []
var _segment_count := 0


func _ready() -> void:
	_body = StaticBody3D.new()
	_body.name = "TownWallBody"
	_body.collision_layer = CollisionLayers3D.BUILDING
	_body.collision_mask = 0
	add_child(_body)
	# 면 정의: 이름, 성벽 중심선 위 한 점, 길이 방향, 바깥 방향
	var sides := [
		["north", Vector3(0, 0, -HALF), Vector3.RIGHT, Vector3.FORWARD],
		["south", Vector3(0, 0, HALF), Vector3.LEFT, Vector3.BACK],
		["east", Vector3(HALF, 0, 0), Vector3.BACK, Vector3.RIGHT],
		["west", Vector3(-HALF, 0, 0), Vector3.FORWARD, Vector3.LEFT],
	]
	for s in sides:
		_build_side(s[0], s[1], s[2], s[3])
	for cx in [-HALF, HALF]:
		for cz in [-HALF, HALF]:
			_place_tower(Vector3(cx, 0, cz))
	var game_time := get_node_or_null("/root/GameTime")
	if game_time != null:
		game_time.phase_changed.connect(_on_phase_changed)
		_set_night(game_time.get_phase() == game_time.Phase.NIGHT)
	else:
		_set_night(false)


func get_segment_count() -> int:
	return _segment_count


## 성문 통로 중심(바깥 기준 목록). 테스트/연출용.
func get_gate_centers() -> Array[Vector3]:
	return [Vector3(0, 0, -HALF), Vector3(0, 0, HALF), Vector3(HALF, 0, 0), Vector3(-HALF, 0, 0)]


func _build_side(side: String, mid: Vector3, along: Vector3, out: Vector3) -> void:
	var basis := _basis_for(along, out)
	# 성문(면 중앙)
	var gate_w := GATE_OPEN + 2.0 * GATE_TOWER_W
	_add_visual(GATE, Transform3D(basis, mid))
	for k in [-1.0, 1.0]:
		var c: Vector3 = mid + along * k * (GATE_OPEN / 2.0 + GATE_TOWER_W / 2.0)
		_add_box(Transform3D(basis, c + Vector3(0, GATE_H / 2.0, 0)), Vector3(GATE_TOWER_W, GATE_H, GATE_DEPTH))
		_add_light(c - out * 2.2 + Vector3(0, 2.8, 0), 1.6, 6.0)
	# 성문 양쪽 ~ 모서리 탑 사이를 직선 구간으로 채운다.
	var run_start := gate_w / 2.0
	var run_end := HALF - TOWER_W / 2.0
	var run := run_end - run_start
	var n := maxi(1, int(round(run / SEG_LEN)))
	var seg := run / float(n)
	var index := 0
	for k in [-1.0, 1.0]:
		for i in n:
			var t := run_start + seg * (float(i) + 0.5)
			var c: Vector3 = mid + along * k * t
			var scene := STRAIGHT
			if _is_broken(side, index):
				scene = BROKEN
			var xf := Transform3D(basis.scaled_local(Vector3(seg / SEG_LEN, 1, 1)), c)
			_add_visual(scene, xf)
			_add_box(Transform3D(basis, c + Vector3(0, WALL_H / 2.0, 0)), Vector3(seg, WALL_H, THICK))
			index += 1
			_segment_count += 1


func _place_tower(pos: Vector3) -> void:
	_add_visual(TOWER, Transform3D(Basis.IDENTITY, pos))
	_add_box(Transform3D(Basis.IDENTITY, pos + Vector3(0, TOWER_H / 2.0, 0)), Vector3(TOWER_W, TOWER_H, TOWER_W))
	# 탑 횃불: 그림자를 끈 점광원이라 탑 몸체 안쪽 높이에 둬도 사방을 비춘다.
	_add_light(pos + Vector3(0, TOWER_H - 1.0, 0), 2.4, 10.0)


func _is_broken(side: String, index: int) -> bool:
	for b in BROKEN_SEGMENTS:
		if b[0] == side and b[1] == index:
			return true
	return false


## 모델 로컬: 길이 = +X, 바깥 = -Z(Blender +Y가 glTF 변환 후 -Z).
static func _basis_for(along: Vector3, out: Vector3) -> Basis:
	return Basis(along, Vector3.UP, -out)


func _add_visual(scene: PackedScene, xf: Transform3D) -> void:
	var node := scene.instantiate() as Node3D
	node.transform = xf
	add_child(node)
	_toon(node)


func _add_box(xf: Transform3D, size: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.transform = xf
	_body.add_child(cs)


func _add_light(pos: Vector3, energy: float, light_range: float) -> void:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = FIRE_LIGHT
	l.light_energy = energy
	l.omni_range = light_range
	l.omni_attenuation = 1.2
	l.shadow_enabled = false
	add_child(l)
	_night_lights.append(l)


func _on_phase_changed(phase: int, _day_number: int) -> void:
	var game_time := get_node_or_null("/root/GameTime")
	_set_night(game_time != null and phase == game_time.Phase.NIGHT)


func _set_night(on: bool) -> void:
	for l in _night_lights:
		(l as OmniLight3D).visible = on


static func _toon(node: Node) -> void:
	BuildingDressing3D._toon_no_shadow(node)
	# 성벽은 지형 실루엣이라 그림자를 남긴다.
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if node is MeshInstance3D:
		(node as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
