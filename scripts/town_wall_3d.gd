extends Node3D
class_name TownWall3D

## 두 문의 도시 성벽(2027-01-02). 평면은 FortressLayout3D(TOWN_WALL·TOWERS·GATES·wall_pieces), 모델은 CityArt3D.
## - 둘레 성벽은 구간(wall_pieces)마다 자기 충돌체와 모델을 가진 물체다: 부서지고, 고치고, 건설 모드에서 옮긴다.
## - 탑과 문루에 물린 벽 조각은 한 몸(TownWallBody)이라 부서지지 않고 옮길 수 없다.
## - 충돌: 정적 BoxShape(BUILDING layer). 내비게이션 bake가 이 collider를 읽어 적·용병·주민은 문으로만 드나든다.
## - 플레이어가 짓는 목책·돌 성벽(TownBuilder3D)도 make_segment로 만든다.
## WorldContent3D 아래에 붙어 NavigationManager3D의 첫 bake보다 먼저 존재한다.

const GATE_SCENE := preload("res://scenes/gate_3d.tscn")
const TOWN_GATE_SCRIPT := preload("res://scripts/town_gate_3d.gd")
const RUIN := preload("res://scripts/city_ruin_3d.gd")
## 양식별 기준 치수(배율 1). fortress = 둘레 성벽·플레이어 돌 성벽, palisade = 플레이어 목책.
const STYLES := {
	## 2026-11-17: 플레이어가 짓는 목책(뾰족 통나무). 돌 성벽(fortress)으로 업그레이드할 수 있다.
	"palisade": {"seg_len": 6.0, "thick": 1.4, "wall_h": 2.9},
	"fortress": {"seg_len": 8.0, "thick": FortressLayout3D.WALL_THICK / FortressLayout3D.BUILDING_SCALE, "wall_h": FortressLayout3D.WALL_HEIGHT / FortressLayout3D.BUILDING_SCALE},
}
## 어둠 속 사거리 판정용 불빛 반지름: 성벽 모퉁이, 문 양옆
const CORNER_LIGHT := 9.0
const GATE_LIGHT := 6.0

var rings: Array = FortressLayout3D.RINGS
var _body: StaticBody3D
var _night_lights: Array = []
var _segment_count := 0
var _gate_centers: Array[Vector3] = []


func _ready() -> void:
	_body = StaticBody3D.new()
	_body.name = "TownWallBody"
	_body.collision_layer = CollisionLayers3D.BUILDING
	_body.collision_mask = 0
	_body.add_to_group("terrain_footprints_3d")   # 문루·탑 상자 속에 길 지도 조각이 남지 않게 도려낸다
	add_child(_body)
	add_to_group("town_perimeter_3d")
	_build_city_wall()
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


## 문 통로 반폭.
static func gate_half_open(_ring: Dictionary, g: Vector2 = Vector2.INF) -> float:
	return FortressLayout3D.gate_half_open(g)


func _build_city_wall() -> void:
	var pieces := FortressLayout3D.wall_pieces()
	for i in pieces.size():
		var p: Dictionary = pieces[i]
		var piece := make_segment("fortress", FortressLayout3D.BUILDING_SCALE, p.length, i)
		piece.transform = Transform3D(p.basis, p.center)
		add_child(piece)
		_segment_count += 1
	CityArt3D.part(self, "walls", "wall_fixed")
	CityArt3D.flame(self, "walls", "flame_fixed")
	CityArt3D.part(self, "walls", "towers")
	for i in 10:
		CityArt3D.part(self, "walls", "Lookout%02d" % i)
	for t in FortressLayout3D.TOWERS:
		_add_box(Transform3D(Basis.IDENTITY, Vector3(t[0].x, t[2] / 2.0, t[0].y)), Vector3(t[1] * 2.0, t[2], t[1] * 2.0))
	for c in FortressLayout3D.TOWN_WALL:
		_add_light(Vector3(c.x, 11.0, c.y), CORNER_LIGHT)
	for g in FortressLayout3D.GATES:
		_place_gate(g)


func _place_gate(g: String) -> void:
	var spec: Dictionary = FortressLayout3D.GATES[g]
	var frame := FortressLayout3D.gate_frame(g)
	_gate_centers.append(Vector3(spec.at.x, 0.0, spec.at.y))
	var gate := GATE_SCENE.instantiate() as Gate3D
	gate.set_script(TOWN_GATE_SCRIPT)
	gate.set("gate_id", g)
	gate.set("passage_size", Vector2(spec.width, spec.depth))
	gate.set("door_height", spec.door)
	gate.setup(g)
	gate.state = Gate3D.GateState.OPEN
	gate.transform = frame
	add_child(gate)
	CityArt3D.boxes(_body, "gate_" + g, 14.0, frame)
	for k in [-1.0, 1.0]:
		_add_light(frame * Vector3(k * (float(spec.width) / 2.0 + 2.7), 4.2, 0.0), GATE_LIGHT)


## 모델 로컬: 길이 = +X, 바깥 = -Z. 바깥이 기준점(ref) 쪽을 향하면 길이 방향을 뒤집는다(Frontier3D).
static func _edge_basis(dir: Vector2, mid: Vector2, ref: Vector2) -> Basis:
	var along := Vector3(dir.x, 0, dir.y)
	var out := -along.cross(Vector3.UP)
	if Vector2(out.x, out.z).dot(mid - ref) < 0.0:
		along = -along
		out = -out
	return Basis(along, Vector3.UP, -out)


func _add_box(xf: Transform3D, size: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.transform = xf
	_body.add_child(cs)


func _add_light(pos: Vector3, radius: float) -> void:
	_night_lights.append(CityArt3D.night_mark(self, pos, radius))


func _on_phase_changed(phase: int, _day_number: int) -> void:
	var game_time := get_node_or_null("/root/GameTime")
	_set_night(game_time != null and phase == game_time.Phase.NIGHT)


func _set_night(on: bool) -> void:
	for l in _night_lights:
		(l as OmniLight3D).visible = on


## 성벽 한 구간. 뿌리는 BUILDING layer StaticBody3D이고 바깥 = -Z, 길이 = +X.
## 둘레 성벽(piece_index = wall_pieces 번호)과 플레이어 건설(TownBuilder3D, -1)이 같은 함수를 쓴다.
static func make_segment(style_name: String, s: float, length: float, piece_index := -1) -> StaticBody3D:
	var piece := StaticBody3D.new()
	piece.name = "WallSegment"
	piece.collision_layer = CollisionLayers3D.BUILDING
	piece.collision_mask = 0
	piece.add_to_group("town_wall_segments_3d")
	piece.add_to_group("movable_3d")
	if piece_index >= 0:
		piece.set_meta("wall_piece", piece_index)
	_dress_segment(piece, style_name, s, length)
	return piece


## 구간의 외형·충돌을 style로 (다시) 입힌다. 목책 → 돌 성벽 업그레이드도 이 함수로 바꾼다.
static func _dress_segment(piece: StaticBody3D, style_name: String, s: float, length: float) -> void:
	var st: Dictionary = STYLES[style_name]
	for child in piece.get_children():
		if child is CollisionShape3D or child.has_meta("wall_visual"):
			piece.remove_child(child)
			child.queue_free()
	piece.set_meta("wall_style", style_name)
	piece.set_meta("wall_length", length)
	piece.set_meta("wall_scale", s)
	_add_segment_visual(piece, style_name, s, length)
	var shape := BoxShape3D.new()
	shape.size = Vector3(length, float(st["wall_h"]) * s, float(st["thick"]) * s)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position.y = float(st["wall_h"]) * s / 2.0
	piece.add_child(cs)


static func _add_segment_visual(piece: StaticBody3D, style_name: String, s: float, length: float) -> void:
	if style_name == "fortress":
		var index := int(piece.get_meta("wall_piece", -1))
		piece.add_child(stone_visual(length, index))
		var flame := "flame_%03d" % index
		if CityArt3D.mesh("walls", flame) != null:
			CityArt3D.flame(piece, "walls", flame)
		return
	var visual := palisade_visual(length, s, bool(piece.get_meta(SiegeTarget3D.META_REINFORCED, false)))
	piece.add_child(visual)
	BuildingDressing3D._toon_no_shadow(visual)
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON


## 돌 성벽 외형. index < 0이면 플레이어가 짓는 구간(장식 없는 곧은 구간을 길이에 맞춰 늘린다).
static func stone_visual(length: float, index := -1) -> MeshInstance3D:
	var own: Array = CityArt3D.data().player_wall
	var mi := MeshInstance3D.new()
	mi.name = "StoneWall"
	mi.mesh = CityArt3D.mesh("walls", "wall_%03d" % (index if index >= 0 else int(own[0])))
	mi.material_override = CityArt3D.material("surface")
	mi.set_meta("wall_visual", true)
	mi.set_meta("whole", mi.mesh)
	if index < 0:
		mi.scale.x = length / float(own[1])
	return mi


## 돌 성벽 파손: 2/3·1/3 아래에서 성가퀴가 이지러지고, 무너지면 돌더미만 남는다.
static var _worn := {}
const CUSTOM_BITS := 0xFFF << Mesh.ARRAY_FORMAT_CUSTOM_BASE   # CUSTOM0~3의 형식(3비트씩)


static func _wear_stone(mi: MeshInstance3D, ratio: float) -> void:
	var whole: Mesh = mi.get_meta("whole")
	var step := 1.0 if ratio > 0.67 else (0.5 if ratio > 0.34 else (0.15 if ratio > 0.0 else 0.0))
	# SiegeTarget3D가 무너진 구간의 높이를 0.35배로 누르므로, 이미 낮은 돌더미는 그만큼 되돌린다.
	mi.scale.y = 1.0 / 0.35 if step == 0.0 else 1.0
	if step == 1.0:
		mi.mesh = whole
		return
	var key := [whole.get_instance_id(), step]
	if not _worn.has(key):
		var m := ArrayMesh.new()
		# 정점에 얹은 추가 값(CUSTOM)의 형식까지 그대로 넘겨야 표면이 만들어진다.
		var custom := (whole as ArrayMesh).surface_get_format(0) & CUSTOM_BITS
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, RUIN.wall(whole.surface_get_arrays(0), whole.get_aabb().size.x, step), [], {}, custom)
		_worn[key] = m
	mi.mesh = _worn[key]


## 2026-12-11 목책 외형 교체(참고 사진: 뾰족하게 깎은 통나무 말뚝 + 안쪽 가로대). 예전 GLB 두 줄 + 상자 덮개를 대신한다.
## 한 구간 = 메시 하나(말뚝·가로대·흙둑 + 밤에도 약하게 빛나는 말뚝 끝 면). 길이·단계·파손별로 한 번 만들어 공유한다.
## 단계는 위에서 내려다봐도 갈리게 실루엣·색을 바꾼다(충돌 상자는 두 단계 모두 목책 그대로, 시각물은 두께 ±0.7 안):
## - Lv1 목책: 바랜 회갈색 말뚝 한 줄, 높이 들쭉날쭉·군데군데 틈, 밝은 깎은 끝, 가로대 두 줄.
## - Lv2 강화 목책: 굵고 높은 말뚝 두 줄(엇갈림), 쇠 씌운 회청색 끝, 가로대 세 줄+쇠띠, 안쪽 버팀목 빗살, 바깥 돌 받침.
## - Lv3 돌 성벽은 STYLES["fortress"] 그대로(바리스타·성벽 궁수 자리와 두께를 공유).
## 체력 절반 아래면 말뚝 몇 개가 부러지고 맨 위 가로대가 빠진 메시로 바꾼다(show_damage).
## 색은 도시 나무·돌과 같은 선형 값이다(2027-01-02: 밝아진 낮 해에 옛 색이 하얗게 날아갔다).
const PALISADE_LV1 := {"wood": Color(0.135, 0.092, 0.06), "rail": Color(0.1, 0.064, 0.04), "tip": Color(0.25, 0.185, 0.115)}
const PALISADE_LV2 := {"wood": Color(0.115, 0.07, 0.042), "rail": Color(0.085, 0.053, 0.033), "tip": Color(0.17, 0.18, 0.19),
	"iron": Color(0.052, 0.053, 0.048), "stone": Color(0.25, 0.231, 0.192)}
const PALISADE_BERM := Color(0.15, 0.115, 0.075)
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
		if n.has_meta("whole"):
			_wear_stone(n as MeshInstance3D, ratio)
			continue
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
