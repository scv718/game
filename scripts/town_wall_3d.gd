extends Node3D
class_name TownWall3D

## 통합(2026-10-27): 최전선 요새 크로스로드의 성벽. 평면은 FortressLayout3D.RINGS(외성벽 다각형,
## 서쪽 내성벽, 거점 성채)를 따른다.
## - 꼭짓점마다 탑, 성문 지점에 성문, 그 사이는 직선/무너진 구간을 길이에 맞춰 늘려 채운다.
## - 충돌: 구간마다 정적 BoxShape(BUILDING layer). 내비게이션 bake가 이 collider를 읽어
##   적·용병·주민은 성문으로만 드나든다. 성문 통로는 비워 둔다.
##   플레이어 건설 벽(wall_3d, WALL layer)과 달리 공격 대상이 아닌 지형 취급이다.
## - 밤: 탑과 성문 횃불 위치에 점광원(NIGHT에만).
## WorldContent3D 아래에 붙어 NavigationManager3D의 첫 bake보다 먼저 존재한다.

const STRAIGHT := preload("res://assets/production/lowpoly_walls/wall_straight.glb")
const BROKEN := preload("res://assets/production/lowpoly_walls/wall_broken.glb")
const TOWER := preload("res://assets/production/lowpoly_walls/wall_tower.glb")
const GATE := preload("res://assets/production/lowpoly_walls/wall_gate.glb")

## GLB 기준 치수(배율 1)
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

var _body: StaticBody3D
var _night_lights: Array = []
var _segment_count := 0
var _broken_xforms: Array[Transform3D] = []
var _gate_centers: Array[Vector3] = []


func _ready() -> void:
	_body = StaticBody3D.new()
	_body.name = "TownWallBody"
	_body.collision_layer = CollisionLayers3D.BUILDING
	_body.collision_mask = 0
	add_child(_body)
	for ring in FortressLayout3D.RINGS:
		_build_ring(ring)
	var game_time := get_node_or_null("/root/GameTime")
	if game_time != null:
		game_time.phase_changed.connect(_on_phase_changed)
		_set_night(game_time.get_phase() == game_time.Phase.NIGHT)
	else:
		_set_night(false)


func get_segment_count() -> int:
	return _segment_count


func get_gate_centers() -> Array[Vector3]:
	return _gate_centers


## 무너진 구간의 중심(성벽 중심선 위)과 방향(basis.z = 안쪽). 보수 비계 배치용.
func get_broken_transforms() -> Array[Transform3D]:
	return _broken_xforms


func _build_ring(ring: Dictionary) -> void:
	var s: float = ring["scale"]
	var ref: Vector2 = ring["ref"]
	for p in ring["points"]:
		_place_tower(Vector3(p.x, 0, p.y), s)
	var edge_index := 0
	for e in FortressLayout3D.ring_edges(ring):
		var a: Vector2 = e[0]
		var b: Vector2 = e[1]
		var length := a.distance_to(b)
		var dir := (b - a) / length
		var basis := _edge_basis(dir, (a + b) / 2.0, ref)
		# 이 변 위의 성문(선에서 1u 이내)은 구간에서 잘라낸다.
		var cuts: Array = []
		var gate_half := (GATE_OPEN / 2.0 + GATE_TOWER_W) * s
		for g in ring["gates"]:
			if FortressLayout3D.seg_distance(g, a, b) < 1.0:
				var tg: float = (g - a).dot(dir)
				cuts.append([tg - gate_half, tg + gate_half])
				_place_gate(Vector3(g.x, 0, g.y), basis, s)
		cuts.sort_custom(func(x, y): return x[0] < y[0])
		var k := 0
		var tower_half := TOWER_W * s / 2.0
		var cursor := tower_half
		var runs: Array = []
		for c in cuts:
			runs.append([cursor, c[0]])
			cursor = c[1]
		runs.append([cursor, length - tower_half])
		for r in runs:
			var run: float = r[1] - r[0]
			if run < 0.3:
				continue
			var n := maxi(1, int(round(run / (SEG_LEN * s))))
			var seg := run / float(n)
			for i in n:
				var t: float = r[0] + seg * (float(i) + 0.5)
				var c2 := a + dir * t
				var center := Vector3(c2.x, 0, c2.y)
				var broken := _is_broken(ring["name"], edge_index, k)
				_add_visual(BROKEN if broken else STRAIGHT,
					Transform3D(basis.scaled_local(Vector3(seg / SEG_LEN, s, s)), center))
				_add_box(Transform3D(basis, center + Vector3(0, WALL_H * s / 2.0, 0)),
					Vector3(seg, WALL_H * s, THICK * s))
				if broken:
					_broken_xforms.append(Transform3D(basis, center))
				k += 1
				_segment_count += 1
		edge_index += 1


## 모델 로컬: 길이 = +X, 바깥 = -Z(Blender +Y가 glTF 변환 후 -Z). 오른손 basis를 유지하려고
## 바깥이 기준점 쪽을 향하면 길이 방향을 뒤집는다.
static func _edge_basis(dir: Vector2, mid: Vector2, ref: Vector2) -> Basis:
	var along := Vector3(dir.x, 0, dir.y)
	var out := -along.cross(Vector3.UP)
	if Vector2(out.x, out.z).dot(mid - ref) < 0.0:
		along = -along
		out = -out
	return Basis(along, Vector3.UP, -out)


func _place_tower(pos: Vector3, s: float) -> void:
	_add_visual(TOWER, Transform3D(Basis.IDENTITY.scaled(Vector3(s, s, s)), pos))
	_add_box(Transform3D(Basis.IDENTITY, pos + Vector3(0, TOWER_H * s / 2.0, 0)),
		Vector3(TOWER_W * s, TOWER_H * s, TOWER_W * s))
	# 그림자를 끈 점광원이라 탑 몸체 안쪽 높이에 둬도 사방을 비춘다.
	_add_light(pos + Vector3(0, (TOWER_H - 1.0) * s, 0), 2.2, 9.0)


func _place_gate(pos: Vector3, basis: Basis, s: float) -> void:
	_gate_centers.append(pos)
	_add_visual(GATE, Transform3D(basis.scaled_local(Vector3(s, s, s)), pos))
	var along := basis.x
	var out := -basis.z
	for k in [-1.0, 1.0]:
		var c: Vector3 = pos + along * k * (GATE_OPEN / 2.0 + GATE_TOWER_W / 2.0) * s
		_add_box(Transform3D(basis, c + Vector3(0, GATE_H * s / 2.0, 0)),
			Vector3(GATE_TOWER_W * s, GATE_H * s, GATE_DEPTH * s))
		_add_light(c - out * 2.2 * s + Vector3(0, 2.8 * s, 0), 1.6, 6.0)


func _is_broken(ring_name: String, edge_index: int, k: int) -> bool:
	for b in FortressLayout3D.BROKEN:
		if b[0] == ring_name and b[1] == edge_index and b[2] == k:
			return true
	return false


func _add_visual(scene: PackedScene, xf: Transform3D) -> void:
	var node := scene.instantiate() as Node3D
	node.transform = xf
	add_child(node)
	BuildingDressing3D._toon_no_shadow(node)
	# 성벽은 지형 실루엣이라 그림자를 남긴다.
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON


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
