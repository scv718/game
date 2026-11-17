extends Node3D
class_name TownWall3D

## 통합(2026-10-27): 최전선 요새 크로스로드의 성벽과 담장. 평면은 FortressLayout3D.RINGS(외성벽 다각형,
## 서쪽 내성벽, 영주 저택 담장)를 따르고, 고리마다 양식(STYLES: 요새 성벽 / 저택 벽돌 담장)이 다르다.
## - 꼭짓점마다 탑, 성문 지점에 성문, 그 사이는 직선/무너진 구간을 길이에 맞춰 늘려 채운다.
## - 충돌: 구간마다 정적 BoxShape(BUILDING layer). 내비게이션 bake가 이 collider를 읽어
##   적·용병·주민은 성문으로만 드나든다. 성문 통로는 비워 둔다.
##   플레이어 건설 벽(wall_3d, WALL layer)과 달리 공격 대상이 아닌 지형 취급이다.
## - 밤: 탑과 성문 횃불 위치에 점광원(NIGHT에만).
## WorldContent3D 아래에 붙어 NavigationManager3D의 첫 bake보다 먼저 존재한다.

const WALLS := "res://assets/production/lowpoly_walls/"
const MANOR := "res://assets/production/lowpoly_manor/"
const GATE_SCENE := preload("res://scenes/gate_3d.tscn")
const TOWN_GATE_SCRIPT := preload("res://scripts/town_gate_3d.gd")
## 양식별 GLB와 기준 치수(배율 1). corner = 꼭짓점 탑/문기둥, corner_light = 꼭짓점 불빛 여부.
const STYLES := {
	## 2026-11-17: 플레이어가 짓는 목책(뾰족 통나무). 돌 성벽(fortress)으로 업그레이드할 수 있다.
	"palisade": {
		"straight": "res://assets/production/frontier_props/front_stakes.glb", "broken": "res://assets/production/frontier_props/front_stakes.glb",
		"corner": WALLS + "wall_tower.glb", "gate": WALLS + "wall_gate.glb",
		"seg_len": 6.0, "thick": 1.4, "wall_h": 2.9, "corner_w": 5.0, "corner_h": 6.0, "corner_light": false,
		"gate_open": 6.0, "gate_tower_w": 3.6, "gate_depth": 3.6, "gate_h": 5.6, "shadow": true,
	},
	"fortress": {
		"straight": WALLS + "wall_straight.glb", "broken": WALLS + "wall_broken.glb",
		"corner": WALLS + "wall_tower.glb", "gate": WALLS + "wall_gate.glb",
		"seg_len": 8.0, "thick": 2.2, "wall_h": 4.2, "corner_w": 5.0, "corner_h": 6.0, "corner_light": true,
		"gate_open": 6.0, "gate_tower_w": 3.6, "gate_depth": 3.6, "gate_h": 5.6, "shadow": true,
	},
	"garden": {
		"straight": MANOR + "gwall_straight.glb", "broken": MANOR + "gwall_straight.glb",
		"corner": MANOR + "gwall_pier.glb", "gate": MANOR + "gwall_gate.glb",
		"seg_len": 4.0, "thick": 0.6, "wall_h": 1.7, "corner_w": 0.95, "corner_h": 2.0, "corner_light": false,
		"gate_open": 4.0, "gate_tower_w": 0.9, "gate_depth": 0.9, "gate_h": 2.6, "shadow": false,
	},
}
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


## 고리의 성문 통로 반폭(테스트·배치용). g를 주면 그 성문의 폭 배율(FortressLayout3D.GATE_WIDTH_MULT)을 반영한다.
static func gate_half_open(ring: Dictionary, g: Vector2 = Vector2.INF) -> float:
	var mult := FortressLayout3D.gate_width_mult(g) if g != Vector2.INF else 1.0
	return float(STYLES[ring["style"]]["gate_open"]) / 2.0 * float(ring["scale"]) * mult


func _build_ring(ring: Dictionary) -> void:
	var s: float = ring["scale"]
	var ref: Vector2 = ring["ref"]
	var st: Dictionary = STYLES[ring["style"]]
	for p in ring["points"]:
		_place_tower(Vector3(p.x, 0, p.y), s, st)
	var edge_index := 0
	for e in FortressLayout3D.ring_edges(ring):
		var a: Vector2 = e[0]
		var b: Vector2 = e[1]
		var length := a.distance_to(b)
		var dir := (b - a) / length
		var basis := _edge_basis(dir, (a + b) / 2.0, ref)
		# 이 변 위의 성문(선에서 1u 이내)은 구간에서 잘라낸다.
		var cuts: Array = []
		for g in ring["gates"]:
			if FortressLayout3D.seg_distance(g, a, b) < 1.0:
				var mult := FortressLayout3D.gate_width_mult(g)
				var gate_half := (float(st["gate_open"]) / 2.0 + float(st["gate_tower_w"])) * s * mult
				var tg: float = (g - a).dot(dir)
				cuts.append([tg - gate_half, tg + gate_half])
				_place_gate(Vector3(g.x, 0, g.y), basis, s * mult, st)
		cuts.sort_custom(func(x, y): return x[0] < y[0])
		var k := 0
		var tower_half := float(st["corner_w"]) * s / 2.0
		var seg_len: float = st["seg_len"]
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
			var n := maxi(1, int(round(run / (seg_len * s))))
			var seg := run / float(n)
			for i in n:
				var t: float = r[0] + seg * (float(i) + 0.5)
				var c2 := a + dir * t
				var center := Vector3(c2.x, 0, c2.y)
				var broken := _is_broken(ring["name"], edge_index, k)
				# 구간마다 자기 충돌체를 가진 물체로 둔다(건설 모드에서 구간 단위로 옮기기·새로 짓기).
				var piece := make_segment(String(ring["style"]), s, seg, broken)
				piece.transform = Transform3D(basis, center)
				add_child(piece)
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


func _place_tower(pos: Vector3, s: float, st: Dictionary) -> void:
	var w: float = float(st["corner_w"]) * s
	var h: float = float(st["corner_h"]) * s
	_add_visual(st["corner"], Transform3D(Basis.IDENTITY.scaled(Vector3(s, s, s)), pos), st["shadow"])
	_add_box(Transform3D(Basis.IDENTITY, pos + Vector3(0, h / 2.0, 0)), Vector3(w, h, w))
	if st["corner_light"]:
		# 그림자를 끈 점광원이라 탑 몸체 안쪽 높이에 둬도 사방을 비춘다.
		_add_light(pos + Vector3(0, h - 1.0 * s, 0), 2.2, 9.0)


func _place_gate(pos: Vector3, basis: Basis, s: float, st: Dictionary) -> void:
	_gate_centers.append(pos)
	# 요새 성문은 TownGate3D가 자기 모델(탑·아치·문짝, 파손 단계)을 그린다(2026-11-08 v2).
	if st != STYLES["fortress"]:
		_add_visual(st["gate"], Transform3D(basis.scaled_local(Vector3(s, s, s)), pos), st["shadow"])
	var along := basis.x
	var out := -basis.z
	var open: float = st["gate_open"]
	var tw: float = st["gate_tower_w"]
	var gh: float = st["gate_h"]
	if st == STYLES["fortress"]:
		var gate := GATE_SCENE.instantiate() as Gate3D
		gate.set_script(TOWN_GATE_SCRIPT)
		gate.set("passage_size", Vector2(open * s, 0.6 * s))
		gate.set("door_height", gh * s * 0.7)
		gate.set("doors_outward", s > float(FortressLayout3D.BUILDING_SCALE) + 0.01)
		if absf(pos.x) > absf(pos.z):
			gate.setup("west" if pos.x < 0 else "east")
		else:
			gate.setup("north" if pos.z < 0 else "south")
		gate.state = Gate3D.GateState.OPEN
		gate.transform = Transform3D(basis, pos)
		add_child(gate)
	for k in [-1.0, 1.0]:
		var c: Vector3 = pos + along * k * (open / 2.0 + tw / 2.0) * s
		_add_box(Transform3D(basis, c + Vector3(0, gh * s / 2.0, 0)),
			Vector3(tw * s, gh * s, float(st["gate_depth"]) * s))
		_add_light(c - out * minf(2.2, tw) * s + Vector3(0, minf(2.8, gh) * s, 0), 1.6, 6.0)


func _is_broken(ring_name: String, edge_index: int, k: int) -> bool:
	for b in FortressLayout3D.BROKEN:
		if b[0] == ring_name and b[1] == edge_index and b[2] == k:
			return true
	return false


func _add_visual(path: String, xf: Transform3D, shadow: bool) -> void:
	var node := (load(path) as PackedScene).instantiate() as Node3D
	node.transform = xf
	add_child(node)
	BuildingDressing3D._toon_no_shadow(node)
	if not shadow:
		return
	# 요새 성벽은 지형 실루엣이라 그림자를 남긴다.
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


## 성벽 한 구간(직선 또는 무너진 모양). 뿌리는 BUILDING layer StaticBody3D이고 바깥 = -Z, 길이 = +X.
## 링 생성과 플레이어 건설(TownBuilder3D)이 같은 함수를 쓴다.
static func make_segment(style_name: String, s: float, length: float, broken := false) -> StaticBody3D:
	var st: Dictionary = STYLES[style_name]
	var seg_len: float = st["seg_len"]
	var piece := StaticBody3D.new()
	piece.name = "WallSegment"
	piece.collision_layer = CollisionLayers3D.BUILDING
	piece.collision_mask = 0
	piece.add_to_group("town_wall_segments_3d")
	piece.add_to_group("movable_3d")
	_dress_segment(piece, style_name, s, length, broken)
	return piece


## 구간의 외형·충돌을 style로 (다시) 입힌다. 목책 → 돌 성벽 업그레이드도 이 함수로 바꾼다.
static func _dress_segment(piece: StaticBody3D, style_name: String, s: float, length: float, broken := false) -> void:
	var st: Dictionary = STYLES[style_name]
	var seg_len: float = st["seg_len"]
	for child in piece.get_children():
		if child is CollisionShape3D or child.has_meta("wall_visual"):
			piece.remove_child(child)
			child.queue_free()
	piece.set_meta("wall_style", style_name)
	piece.set_meta("wall_length", length)
	piece.set_meta("wall_scale", s)
	var visual := (load(st["broken"] if broken else st["straight"]) as PackedScene).instantiate() as Node3D
	visual.set_meta("wall_visual", true)
	visual.scale = Vector3(length / seg_len, s, s)
	piece.add_child(visual)
	BuildingDressing3D._toon_no_shadow(visual)
	if st["shadow"]:
		for mi in visual.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var shape := BoxShape3D.new()
	shape.size = Vector3(length, float(st["wall_h"]) * s, float(st["thick"]) * s)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position.y = float(st["wall_h"]) * s / 2.0
	piece.add_child(cs)


## 강화 목책 외형: 말뚝을 조금 더 높이 세운다(같은 모델, 높이 ×1.25).
static func mark_reinforced(piece: StaticBody3D) -> void:
	for child in piece.get_children():
		if child.has_meta("wall_visual") and not child.has_meta("reinforced_look"):
			(child as Node3D).scale.y *= 1.25
			child.set_meta("reinforced_look", true)


## 목책을 돌 성벽으로 바꿔 입힌다(외형·충돌). 체력은 SiegeTarget3D.upgrade_wall이 맡는다.
static func restyle_segment(piece: StaticBody3D, style_name: String) -> void:
	_dress_segment(piece, style_name, float(piece.get_meta("wall_scale", FortressLayout3D.BUILDING_SCALE)),
		float(piece.get_meta("wall_length", 12.0)))
	if piece.has_meta("siege_bounds"):
		piece.remove_meta("siege_bounds")
