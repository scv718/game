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
const MANOR := "res://assets/production/capital/"
const GATE_SCENE := preload("res://scenes/gate_3d.tscn")
const NORTH_WARD := preload("res://scripts/ward_gate.gd")
const TOWN_GATE_SCRIPT := preload("res://scripts/town_gate_3d.gd")
## 양식별 GLB와 기준 치수(배율 1). corner = 꼭짓점 탑/문기둥, corner_light = 꼭짓점 불빛 여부.
const STYLES := {
	## 2026-11-29: 돌 성벽 v3(두께 6.0·높이 6.0, 통로 바깥 줄에 바리스타·마도구 자리). 탑·성문 GLB는 목책과 공유.
	## 2026-11-17: 플레이어가 짓는 목책(뾰족 통나무). 돌 성벽(fortress)으로 업그레이드할 수 있다.
	"palisade": {
		"straight": "res://assets/production/frontier_props/front_stakes.glb", "broken": "res://assets/production/frontier_props/front_stakes.glb",
		"corner": WALLS + "wall_tower.glb", "gate": WALLS + "wall_gate.glb",
		"seg_len": 6.0, "thick": 1.4, "wall_h": 2.9, "corner_w": 7.0, "corner_h": 8.4, "corner_light": false,
		"gate_open": 6.0, "gate_tower_w": 3.6, "gate_depth": 6.6, "gate_h": 7.6, "shadow": true,
	},
	"fortress": {
		"straight": WALLS + "wall_straight.glb", "broken": WALLS + "wall_broken.glb",
		"corner": WALLS + "wall_tower.glb", "gate": WALLS + "wall_gate.glb",
		"seg_len": 8.0, "thick": 6.0, "wall_h": 6.0, "corner_w": 7.0, "corner_h": 8.4, "corner_light": true,
		"gate_open": 6.0, "gate_tower_w": 3.6, "gate_depth": 6.6, "gate_h": 7.6, "shadow": true,
	},
	"garden": {
		"straight": MANOR + "balustrade.res", "broken": MANOR + "balustrade.res",
		"corner": MANOR + "corner_lantern.res", "gate": MANOR + "estate_arch.res",
		"seg_len": 4.0, "thick": 0.6, "wall_h": 1.7, "corner_w": 0.95, "corner_h": 2.0, "corner_light": false,
		"gate_open": 4.0, "gate_tower_w": 0.9, "gate_depth": 0.9, "gate_h": 2.6, "shadow": false,
	},
}
const FIRE_LIGHT := Color(1.0, 0.62, 0.32)

var rings: Array = FortressLayout3D.RINGS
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
	add_to_group("town_perimeter_3d")
	for ring in rings:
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
				if ring["name"] == "town_wall" and ring["style"] == "fortress" and not broken:
					# End bits follow the local X axis of the wall, even on reversed edges.
					var ends := (1 if i == 0 else 0) | (2 if i == n - 1 else 0)
					if ends in [1, 2] and basis.x.dot(Vector3(dir.x, 0.0, dir.y)) < 0.0:
						ends = 3 - ends
					NORTH_WARD.fit(piece, ring["gates"][0], ends)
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
	var tower := _add_visual(st["corner"], Transform3D(Basis.IDENTITY.scaled(Vector3(s, s, s)), pos), st["shadow"])
	if st == STYLES["fortress"]:
		BuildingDressing3D.add_detail(tower, preload("res://assets/production/westmarch/tower_masonry.res"))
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


static func _wall_model(path: String) -> Node3D:
	var asset := load(path)
	if asset is Mesh:
		var detail := MeshInstance3D.new()
		detail.mesh = asset
		detail.name = asset.resource_name
		return detail
	return (asset as PackedScene).instantiate() as Node3D


func _add_visual(path: String, xf: Transform3D, shadow: bool) -> Node3D:
	var node := _wall_model(path)
	node.transform = xf
	add_child(node)
	BuildingDressing3D._toon_no_shadow(node)
	if not shadow:
		return node
	# 요새 성벽은 지형 실루엣이라 그림자를 남긴다.
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return node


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
	NightLight3D.register(l, light_range)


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
	for child in piece.get_children():
		if child is CollisionShape3D or child.has_meta("wall_visual"):
			piece.remove_child(child)
			child.queue_free()
	piece.set_meta("wall_style", style_name)
	piece.set_meta("wall_length", length)
	piece.set_meta("wall_scale", s)
	_add_segment_visual(piece, style_name, s, length, broken)
	var shape := BoxShape3D.new()
	shape.size = Vector3(length, float(st["wall_h"]) * s, float(st["thick"]) * s)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position.y = float(st["wall_h"]) * s / 2.0
	piece.add_child(cs)


static func _add_segment_visual(piece: StaticBody3D, style_name: String, s: float, length: float, broken := false) -> void:
	var st: Dictionary = STYLES[style_name]
	var visual: Node3D
	if style_name == "palisade" and not broken:
		visual = palisade_visual(length, s, bool(piece.get_meta(SiegeTarget3D.META_REINFORCED, false)))
	else:
		visual = _wall_model(st["broken"] if broken else st["straight"])
		visual.set_meta("wall_visual", true)
		visual.scale = Vector3(length / float(st["seg_len"]), s, s)
	piece.add_child(visual)
	BuildingDressing3D._toon_no_shadow(visual)
	if st["shadow"]:
		for mi in [visual] + visual.find_children("*", "MeshInstance3D", true, false):
			if mi is MeshInstance3D:
				(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if style_name == "fortress" and not broken:
		BuildingDressing3D.add_detail(visual, preload("res://assets/production/westmarch/rampart.res"))


## 2026-12-11 목책 외형 교체(참고 사진: 뾰족하게 깎은 통나무 말뚝 + 안쪽 가로대). 예전 GLB 두 줄 + 상자 덮개를 대신한다.
## 한 구간 = 메시 하나(말뚝·가로대·흙둑 + 밤에도 약하게 빛나는 말뚝 끝 면). 길이·단계·파손별로 한 번 만들어 공유한다.
## 단계는 위에서 내려다봐도 갈리게 실루엣·색을 바꾼다(충돌 상자는 두 단계 모두 목책 그대로, 시각물은 두께 ±0.7 안):
## - Lv1 목책: 바랜 회갈색 말뚝 한 줄, 높이 들쭉날쭉·군데군데 틈, 밝은 깎은 끝, 가로대 두 줄.
## - Lv2 강화 목책: 굵고 높은 말뚝 두 줄(엇갈림), 쇠 씌운 회청색 끝, 가로대 세 줄+쇠띠, 안쪽 버팀목 빗살, 바깥 돌 받침.
## - Lv3 돌 성벽은 STYLES["fortress"] 그대로(바리스타·성벽 궁수 자리와 두께를 공유).
## 체력 절반 아래면 말뚝 몇 개가 부러지고 맨 위 가로대가 빠진 메시로 바꾼다(show_damage).
const PALISADE_LV1 := {"wood": Color(0.56, 0.48, 0.37), "rail": Color(0.45, 0.38, 0.29), "tip": Color(0.84, 0.74, 0.55)}
const PALISADE_LV2 := {"wood": Color(0.64, 0.44, 0.26), "rail": Color(0.50, 0.33, 0.19), "tip": Color(0.62, 0.66, 0.72),
	"iron": Color(0.24, 0.25, 0.28), "stone": Color(0.52, 0.50, 0.47)}
const PALISADE_BERM := Color(0.52, 0.41, 0.27)
static var _palisade_meshes := {}


## 목책 외형 노드(충돌 없음). 건설 미리보기(TownBuilder3D)도 같은 걸 쓴다. length = 실제 길이, s = 배율.
static func palisade_visual(length: float, s: float, reinforced := false, worn := false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = "Palisade"
	mi.mesh = palisade_mesh(length / s, reinforced, worn)
	mi.scale = Vector3.ONE * s
	mi.set_meta("wall_visual", true)
	mi.set_meta("palisade_key", [length / s, reinforced])
	return mi


## 모델 단위(배율 전) 길이 L의 목책 메시. 길이 = +X, 바깥 = -Z, 바닥 y = 0.
static func palisade_mesh(L: float, reinforced: bool, worn: bool) -> ArrayMesh:
	var key := "%.2f/%s/%s" % [L, reinforced, worn]
	if _palisade_meshes.has(key):
		return _palisade_meshes[key]
	var pal: Dictionary = PALISADE_LV2 if reinforced else PALISADE_LV1
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%.2f/%s" % [L, reinforced])  # 파손 메시도 같은 말뚝 배치에서 시작
	var body := SurfaceTool.new()
	body.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tips := SurfaceTool.new()
	tips.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h0 := 2.85 if reinforced else 2.25
	var r := 0.21 if reinforced else 0.19
	var step := 0.46 if reinforced else 0.42
	var rows: Array = [-0.32, 0.04] if reinforced else [-0.18]
	var n := int(floor((L - 0.2) / step))
	var snapped := {}
	if worn:
		var wr := RandomNumberGenerator.new()
		wr.seed = hash(key)
		for i in maxi(2, n / 5):
			snapped[wr.randi_range(0, n - 1)] = true
	_pbox(body, Vector3(0, 0.07, 0), Vector3(L + 0.3, 0.14, 1.1), PALISADE_BERM)
	if reinforced:
		var sx := -L / 2.0 + 0.3
		while sx < L / 2.0 - 0.2:
			var w := rng.randf_range(0.45, 0.75)
			_pbox(body, Vector3(sx + w / 2.0, 0.16, -0.5), Vector3(w, rng.randf_range(0.18, 0.3), 0.34), (pal["stone"] as Color).darkened(rng.randf_range(0.0, 0.15)))
			sx += w + 0.05
	for ri in rows.size():
		var z: float = rows[ri]
		for i in n:
			var x := -L / 2.0 + step * (i + 0.5 + 0.5 * ri) + rng.randf_range(-0.06, 0.06)
			var gap := not reinforced and rng.randf() < 0.08  # 사진처럼 군데군데 틈
			var h := h0 * rng.randf_range(0.86, 1.08)
			var lean := Vector3(rng.randf_range(-0.05, 0.05), 0, rng.randf_range(-0.04, 0.03))
			var rr := r * rng.randf_range(0.85, 1.12)
			var c := (pal["wood"] as Color).darkened(rng.randf_range(0.0, 0.18))
			if gap or x > L / 2.0 - 0.15:
				continue
			if snapped.has(i) and ri == 0:
				_pole(body, Vector3(x, -0.1, z), Vector3(x, h * 0.35, z) + lean, rr, 6, c)  # 부러진 밑동
				continue
			var top := Vector3(x, h, z) + lean * h
			_pole(body, Vector3(x, -0.1, z), top, rr, 6, c)
			_cone(tips, top, top + Vector3(0, rr * 3.2, 0) + lean, rr, 6, pal["tip"])
	# 가로대: 말뚝 안쪽(+Z)에 대고 묶는다.
	var back: float = float(rows.back()) + r + 0.06
	var rail_y: Array = [0.25, 0.55, 0.82] if reinforced else [0.42, 0.72]
	for k in rail_y.size():
		var sag := rng.randf_range(-0.08, 0.08)
		if worn and k == rail_y.size() - 1:
			continue
		var y: float = h0 * float(rail_y[k])
		_pole(body, Vector3(-L / 2.0 + 0.05, y + sag, back), Vector3(L / 2.0 - 0.05, y - sag, back), 0.1 if reinforced else 0.085, 5, pal["rail"])
		if reinforced:
			var bx := -L / 2.0 + 0.8
			while bx < L / 2.0 - 0.5:
				_pbox(body, Vector3(bx, y, back), Vector3(0.12, 0.26, 0.26), pal["iron"])
				bx += 1.6
	# Lv2 버팀목: 안쪽 땅에서 위 가로대로 비스듬히(위에서 보면 빗살).
	if reinforced:
		var px := -L / 2.0 + 0.7
		while px < L / 2.0 - 0.4:
			_pole(body, Vector3(px, 0.0, 0.58), Vector3(px, h0 * 0.8, back), 0.1, 5, (pal["rail"] as Color).darkened(0.1))
			px += 1.35
	var mesh := body.commit()
	tips.commit(mesh)
	var wood := StandardMaterial3D.new()
	wood.vertex_color_use_as_albedo = true
	wood.roughness = 1.0
	mesh.surface_set_material(0, wood)
	var cap := wood.duplicate() as StandardMaterial3D
	cap.emission_enabled = true
	cap.emission = pal["tip"]
	cap.emission_energy_multiplier = 0.22
	mesh.surface_set_material(1, cap)
	_palisade_meshes[key] = mesh
	return mesh


## a→b 각진 기둥(면마다 평면 법선).
static func _pole(st: SurfaceTool, a: Vector3, b: Vector3, r: float, sides: int, c: Color) -> void:
	var axis := (b - a).normalized()
	var u := axis.cross(Vector3.UP if absf(axis.y) < 0.9 else Vector3.RIGHT).normalized()
	var v := axis.cross(u)
	for i in sides:
		var t0 := TAU * i / sides
		var t1 := TAU * (i + 1) / sides
		var d0 := (u * cos(t0) + v * sin(t0)) * r
		var d1 := (u * cos(t1) + v * sin(t1)) * r
		_quad(st, a + d0, a + d1, b + d1, b + d0, c.lightened(maxf(0.0, 0.1 * cos(t0 + 0.8))), d0 + d1)


## 깎은 끝: 반지름 r 밑면 중심 base → apex.
static func _cone(st: SurfaceTool, base: Vector3, apex: Vector3, r: float, sides: int, c: Color) -> void:
	for i in sides:
		var t0 := TAU * i / sides
		var t1 := TAU * (i + 1) / sides
		var side := Vector3(cos(t0) + cos(t1), 0, sin(t0) + sin(t1))
		_tri(st, base + Vector3(cos(t0), 0, sin(t0)) * r, base + Vector3(cos(t1), 0, sin(t1)) * r, apex,
			c.lightened(maxf(0.0, 0.1 * cos(t0 + 0.8))), side + (apex - base).normalized() * 0.1)


static func _pbox(st: SurfaceTool, center: Vector3, size: Vector3, c: Color) -> void:
	var h := size / 2.0
	var p := func(x: float, y: float, z: float) -> Vector3: return center + Vector3(x * h.x, y * h.y, z * h.z)
	_quad(st, p.call(-1, 1, -1), p.call(-1, 1, 1), p.call(1, 1, 1), p.call(1, 1, -1), c.lightened(0.06), Vector3.UP)
	_quad(st, p.call(-1, -1, 1), p.call(1, -1, 1), p.call(1, 1, 1), p.call(-1, 1, 1), c, Vector3.BACK)
	_quad(st, p.call(1, -1, -1), p.call(-1, -1, -1), p.call(-1, 1, -1), p.call(1, 1, -1), c.darkened(0.08), Vector3.FORWARD)
	_quad(st, p.call(1, -1, 1), p.call(1, -1, -1), p.call(1, 1, -1), p.call(1, 1, 1), c.darkened(0.04), Vector3.RIGHT)
	_quad(st, p.call(-1, -1, -1), p.call(-1, -1, 1), p.call(-1, 1, 1), p.call(-1, 1, -1), c.darkened(0.04), Vector3.LEFT)


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color, out := Vector3.ZERO) -> void:
	_tri(st, a, b, c, col, out)
	_tri(st, a, c, d, col, out)


## 법선이 out(면 바깥 방향 힌트; 없으면 꼭짓점 순서 그대로) 쪽을 보게 감는다. Godot 앞면 = 바깥에서 볼 때 시계 방향.
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color, out := Vector3.ZERO) -> void:
	var nrm := (b - a).cross(c - a).normalized()
	if out != Vector3.ZERO and nrm.dot(out) < 0.0:
		nrm = -nrm
		var t := b
		b = c
		c = t
	for p in [a, c, b]:
		st.set_color(col)
		st.set_normal(nrm)
		st.add_vertex(p)


## 2026-11-22 사용자: "목책이 부서지는 그런 게 없음". 피해 연출:
## - 맞을 때마다 짧게 흔들리고 나뭇조각(hit_spark)이 튄다.
## - 체력이 줄수록 바깥으로 기울고 내려앉는다(남은 체력이 눈에 보이게).
## - 무너지면 크게 쓰러진다(SiegeTarget3D가 높이도 줄인다). 수리하면 ratio 1로 되돌린다.
const MAX_LEAN := 0.22
const MAX_SINK := 0.5
const FALLEN_LEAN := 0.9


static func show_damage(piece: Node3D, ratio: float, hit := false) -> void:
	if piece == null or not is_instance_valid(piece):
		return
	var lean := FALLEN_LEAN if ratio <= 0.0 else (1.0 - clampf(ratio, 0.0, 1.0)) * MAX_LEAN
	var sink := (1.0 - clampf(ratio, 0.0, 1.0)) * MAX_SINK
	for child in piece.get_children():
		if not child.has_meta("wall_visual") or not child is Node3D:
			continue
		var n := child as Node3D
		if n.has_meta("palisade_key"):
			var k: Array = n.get_meta("palisade_key")
			var worn := palisade_mesh(float(k[0]), bool(k[1]), ratio < 0.5)
			if (n as MeshInstance3D).mesh != worn:
				(n as MeshInstance3D).mesh = worn
				BuildingDressing3D._toon_no_shadow(n)
				(n as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if not n.has_meta("base_xf"):
			n.set_meta("base_xf", n.transform)
		var base: Transform3D = n.get_meta("base_xf")
		# 바깥(-Z)으로 기운다: X축 회전(음수 = 꼭대기가 -Z로)
		n.transform = Transform3D(base.basis.rotated(Vector3.RIGHT, -lean), base.origin - Vector3(0, sink, 0))
		if hit and ratio > 0.0 and n.is_inside_tree():
			var t := n.create_tween()
			var p := n.position
			t.tween_property(n, "position", p + Vector3(0.18, 0, -0.12), 0.04)
			t.tween_property(n, "position", p + Vector3(-0.14, 0, 0.08), 0.05)
			t.tween_property(n, "position", p, 0.05)
	if hit and piece.is_inside_tree():
		if ratio <= 0.0 and not ElementSkills3D.PRO.legacy:
			return   # 무너지는 그림은 SiegeTarget3D.damage가 맡는다
		var vfx := load("res://scripts/vfx_player_3d.gd")
		vfx.play("hit_spark" if ratio > 0.0 else "ground_slam", piece.global_position + Vector3.UP * 1.6, piece.get_parent())


## 강화 목책 외형으로 바꿔 입힌다(meta "reinforced"를 세운 뒤 부른다). 충돌·체력은 그대로, 입은 피해 연출은 다시 건다.
static func mark_reinforced(piece: StaticBody3D) -> void:
	for child in piece.get_children():
		if child.has_meta("wall_visual"):
			piece.remove_child(child)
			child.queue_free()
	_add_segment_visual(piece, str(piece.get_meta("wall_style", "palisade")), float(piece.get_meta("wall_scale", FortressLayout3D.BUILDING_SCALE)),
		float(piece.get_meta("wall_length", 12.0)))
	if piece.has_meta(SiegeTarget3D.META_HP):
		show_damage(piece, float(SiegeTarget3D.current_hp(piece)) / maxf(SiegeTarget3D.max_hp(piece), 1))


## 목책을 돌 성벽으로 바꿔 입힌다(외형·충돌). 체력은 SiegeTarget3D.upgrade_wall이 맡는다.
static func restyle_segment(piece: StaticBody3D, style_name: String) -> void:
	_dress_segment(piece, style_name, float(piece.get_meta("wall_scale", FortressLayout3D.BUILDING_SCALE)),
		float(piece.get_meta("wall_length", 12.0)))
	if piece.has_meta("siege_bounds"):
		piece.remove_meta("siege_bounds")
