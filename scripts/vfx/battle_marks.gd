extends RefCounted
## 전투 신호 셋(2026-12-26). 셋 다 옛 critical_burst(6m 햇살) 하나를 같이 써서 뜻이 구분되지 않았다.
## 돌격 신호 = 머리 위로 갈라져 치솟는 붉은 불길과 땅을 따라 부대원에게 번지는 붉은 물결. 우리 편 사망 = 하늘로 곧게 오르는 푸른 빛기둥(1.5초).
## 시설 무너짐 = 터 크기만큼 낮게 깔리는 흙먼지와 큰 돌 조각. 적이 쓰러질 때는 foe_fall.gd(뼛빛 재, 0.36초).
## 성문이 뚫림(breach) = 들판 쪽으로 터져 나가는 문짝 널과 흙먼지. 번쩍임은 용병 등 뒤에서 한 번만.
## 결정과 비교: D:/game-art/hero-skills-20261224/NEXT4.md, NEXT5.md
const PRO := preload("res://scripts/vfx/skill_pro.gd")
const Geo := preload("res://scripts/vfx/skill_geometry.gd")
const SWEEP := preload("res://scripts/vfx/skill_sweep.gd")
const CRUSH := preload("res://scripts/vfx/skill_crush.gd")
const CUTS := preload("res://scripts/vfx/skill_cuts.gd")
const THRUST := preload("res://scripts/vfx/skill_thrust.gd")
const ROUND := preload("res://scripts/vfx/skill_round_cut.gd")
const SOUL := preload("res://shaders/ally_fall.gdshader")
const Y := Vector3.UP
const SOUL_LIFE := 1.5
static var _mats := {}
static var _card: QuadMesh
static var _plank: BoxMesh
static var _souls := 0


static func _material(kind: String) -> ShaderMaterial:
	if _mats.has(kind):
		return _mats[kind]
	var m := ShaderMaterial.new()
	m.shader = {"cry": THRUST.THRUST, "soul": SOUL, "roar": CRUSH.WAVE, "dust": CRUSH.WAVE}.get(kind, ROUND.GROUND)
	m.set_shader_parameter(&"streak", SWEEP.STREAK)
	m.render_priority = 9
	match kind:
		"cry":
			THRUST._paint(m, [Color(0.3, 0.02, 0.02), Color(1.0, 0.2, 0.07), Color(1.0, 0.72, 0.36)])
			m.render_priority = 12
		"roar":
			m.set_shader_parameter(&"c_dark", Color(0.26, 0.02, 0.02))
			m.set_shader_parameter(&"c_dust", Color(0.72, 0.13, 0.05))
			m.set_shader_parameter(&"c_hot", Color(0.95, 0.4, 0.16))
		"dust":
			m.set_shader_parameter(&"c_dark", Color(0.2, 0.16, 0.12))
			m.set_shader_parameter(&"c_dust", Color(0.6, 0.5, 0.38))
			m.set_shader_parameter(&"c_hot", Color(0.86, 0.78, 0.64))
			m.render_priority = 11
		"rally":
			m.set_shader_parameter(&"c_line", Color(1.0, 0.36, 0.12))
		"grave":
			m.set_shader_parameter(&"c_line", Color(0.5, 0.78, 1.0))
		"soul":
			m.render_priority = 13
	_mats[kind] = m
	return m


## 땅에 붙은 고리: from에서 to(m)까지 seconds초에 번진다.
static func _ring(parent: Node, kind: String, at: Vector3, from: float, to: float, seconds: float, delay: float) -> void:
	var ring := Geo.make(parent, CRUSH.ground_mesh(), StringName("Mark_" + kind), at + Y * 0.14, Basis.from_scale(Vector3(from, 1.0, from)))
	ring.material_override = _material(kind)
	ring.set_instance_shader_parameter(&"head", -1.0)
	ring.visible = delay <= 0.0
	var tw := ring.create_tween()
	if delay > 0.0:
		tw.tween_interval(delay)
		tw.tween_callback(ring.show)
	tw.tween_method(func(t: float) -> void:
		var r := lerpf(from, to, 1.0 - pow(1.0 - t, 2.4))
		ring.global_basis = Basis.from_scale(Vector3(r, 1.0, r))
		ring.set_instance_shader_parameter(&"reach", r * 0.45)   # 선을 두껍게
		ring.set_instance_shader_parameter(&"tele", 1.5 * (1.0 - smoothstep(0.45, 1.0, t))), 0.0, 1.0, seconds)
	tw.tween_callback(ring.queue_free)


## 땅을 따라 밀려 나가는 테(둔기의 바람 테). from, to = x·z 반지름(m)
static func _wave(parent: Node, kind: String, at: Vector3, from: Vector2, to: Vector2, seconds: float, pull: float) -> void:
	var wave := Geo.make(parent, SWEEP._band(350.0), StringName("Mark_" + kind), at, Basis.from_scale(Vector3.ONE * 0.1))
	wave.material_override = _material(kind)
	wave.set_instance_shader_parameter(&"seed", randf())
	var cam := Geo.view(parent)
	var tw := wave.create_tween()
	tw.tween_method(func(t: float) -> void:
		var r := from.lerp(to, 1.0 - pow(1.0 - t, 2.6))
		wave.global_transform = Transform3D(Basis.from_scale(Vector3(r.x, 1.0, r.y)), at + Y * 0.3 + cam.z * pull)
		wave.set_instance_shader_parameter(&"t", t), 0.0, 1.0, seconds)
	tw.tween_callback(wave.queue_free)


## 머리 위로 갈라져 솟는 짧은 불길. 우리 편 사망은 곧은 푸른 기둥 하나라 모양부터 다르다.
static func _cry(parent: Node, at: Vector3, tongues: int, size: float, delay: float) -> void:
	var cam := Geo.view(parent)
	for k in tongues:
		var lean := deg_to_rad(30.0) * (k - (tongues - 1) * 0.5)
		var way := cam.y.rotated(cam.z, -lean)
		THRUST._spear(parent, "cry", at + cam.y * 6.2 + way * 0.5, way, size * (1.0 - absf(lean) * 0.4), size * 0.34, delay + 0.03 * absf(k - (tongues - 1) * 0.5), 0.1, 0.12, 0.24, _material("cry"))


static func charge(leader: Node3D, members: Array) -> void:
	var parent := leader.get_parent()
	var at := leader.global_position
	# 문 앞에 모여 두 부대가 함께 외쳐도 몸이 보이게 불길은 머리 위에만, 물결은 좁게
	_cry(parent, at, 3, 3.5, 0.0)
	_wave(parent, "roar", at, Vector2(1.2, 1.2), Vector2(5.5, 5.5), 0.45, 0.5)
	PRO.flash(parent, at + Y * 2.0, Color("ff7a4a"), 1.2, 5.0, 0.04, 0.25)
	for m: Node3D in members:   # 물결이 닿는 차례대로 힘을 받는다
		var delay := 0.08 + minf(at.distance_to(m.global_position) / 30.0, 0.5)
		_cry(parent, m.global_position, 1, 1.9, delay)
		_ring(parent, "rally", m.global_position, 0.8, 1.7, 0.45, delay)


## 우리 편이 쓰러진 자리. 화면을 세로로 가르는 유일한 그림이라 어지러운 전투에서도 찾을 수 있다. size: 용병 1, 병사는 작게.
static func ally_fall(parent: Node, at: Vector3, size: float) -> void:
	if not is_instance_valid(parent) or not parent.is_inside_tree():
		return
	if _card == null:
		_card = QuadMesh.new()
		_card.center_offset = Vector3(0.0, 0.5, 0.0)
	var cam := Geo.view(parent)   # 앞에 겹쳐 선 사람들 뒤에 숨지 않게 카메라 쪽으로 멀리 당긴다
	var beam := Geo.make(parent, _card, &"AllyFall", at + cam.z * 10.0, Basis(cam.x * 3.0 * size, cam.y * 13.0 * size, cam.z))
	beam.material_override = _material("soul")
	beam.set_instance_shader_parameter(&"seed", randf())
	beam.set_instance_shader_parameter(&"calm", 1.0 / (1.0 + 0.12 * _souls))   # 한꺼번에 여럿이 쓰러져도 화면이 하얘지지 않는다
	_souls += 1
	beam.tree_exiting.connect(func() -> void: _souls -= 1)
	var tw := beam.create_tween()
	tw.tween_method(func(t: float) -> void: beam.set_instance_shader_parameter(&"t", t), 0.0, 1.0, SOUL_LIFE)
	tw.tween_callback(beam.queue_free)
	_ring(parent, "grave", at, 0.6, 2.6 * size, 1.1, 0.0)
	PRO.flash(parent, at + Y * 1.5, Color("9cd0ff"), 1.3 * size, 5.0, 0.1, 0.5)


## 시설이 무너진 자리. box = 시설이 차지한 자리(SiegeTarget3D.bounds)
static func collapse(parent: Node, box: AABB) -> void:
	if not is_instance_valid(parent) or not parent.is_inside_tree():
		return
	var c := box.get_center()
	c.y = box.position.y
	var half := Vector3(clampf(box.size.x * 0.5, 0.8, 7.0), 0.0, clampf(box.size.z * 0.5, 0.8, 7.0))
	var r := maxf(half.x, half.z)
	var cam := Geo.view(parent)
	var top := minf(box.size.y * 0.5, 3.0)
	_wave(parent, "dust", c, Vector2(half.x, half.z) * 0.7, Vector2(half.x, half.z) + Vector2.ONE * 3.2, 0.7, 4.0)
	# 무너진 벽 앞으로 당긴다: 터 한가운데에 두면 남은 벽 뒤에 다 숨는다
	PRO.emitter(parent, "quake_dust", Transform3D(Basis.IDENTITY, c + Y * 0.6 + cam.z * (half.z + 1.0)), half + Y * 0.2, roundi(12 + r * 3.0), 1.2, Vector2(5.0, 8.5), Vector2(0.6, 2.0), 0.0, 40.0, 0.0, 0.0, 1.0, Vector2(1.5, 4.0), 4.0).material_override = CUTS._dirt()
	PRO.emitter(parent, "rock", Transform3D(Basis.IDENTITY, c + Y * top + cam.z * (half.z + 1.0)), half * 0.7 + Y, roundi(16 + r * 4.0), 0.85, Vector2(0.25, 0.6), Vector2(3.0, 8.0), 22.0, 60.0, 0.0, 0.0, 1.0)
	for k in 2:
		PRO.chunks(parent, c + half * (0.45 if k else -0.45) + Y * top + cam.z * (half.z + 0.5), 4, Vector2(0.8, 1.5), Vector2(3.0, 5.0), 0.06 * k, 0.85, top + 0.4 * half.z)


## 성문이 뚫린 순간(2026-12-26). size = 통로의 폭과 두께(m). 부서진 문짝 널과 흙먼지가 통로에서 터져 들판 쪽으로 쏠린다.
## 문 바로 안쪽에 용병이 서 있으므로 무너짐(collapse)과 달리 안쪽 가운데는 비워 두고, 안쪽 먼지는 문기둥 앞 양옆에만 낮게 둔다.
static func breach(gate: Node3D, size: Vector2) -> void:
	var parent := gate.get_parent()
	if parent == null or not gate.is_inside_tree():
		return
	var c := gate.global_position
	var out := gate.global_basis.z.normalized()
	if size.y > size.x:
		out = gate.global_basis.x.normalized()
	if out.dot(c) < 0.0:   # 마을 한가운데(원점)에서 멀어지는 쪽
		out = -out
	var along := Y.cross(out)
	var half := maxf(size.x, size.y) * 0.5
	var cam := Geo.view(parent)
	# 들판 쪽이 화면 안쪽이면(서문) 먼지를 카메라로 3m 당겨도 안쪽 용병이 앞에 남는다. 들판이 화면 앞쪽이면(동문) 용병 앞을 지나므로 더 바깥에, 더 작게 둔다
	var near := out.dot(cam.z) > 0.2
	var pull := cam.z * 3.0
	var c_out := c + out * (4.5 if near else 2.5)
	CRUSH._shock(parent, "knock", c + Y * 3.0 + out * 2.0 + pull * 0.5, half * 1.5, 0.2, 0.0)
	PRO.flash(parent, c + Y * 2.5 + out * 2.0, Color("ffd9a8"), 1.6, half + 4.0, 0.03, 0.25)
	var dirt: ShaderMaterial = _mats.get("breach")   # 폭 20m 문이 무너진 먼지: 스킬 먼지보다 짙다
	if dirt == null:
		dirt = CUTS._dirt().duplicate()
		dirt.set_shader_parameter(&"opacity", 0.72)
		dirt.set_shader_parameter(&"c_mid", Color("7a6246"))
		dirt.set_shader_parameter(&"c_high", Color("a08662"))
		_mats["breach"] = dirt
	var throw := Basis(along, (out + Y * 0.2).normalized(), Vector3.ZERO)
	throw.z = throw.x.cross(throw.y)
	PRO.emitter(parent, "quake_dust", Transform3D(throw, c_out + Y * 1.4 + pull), Vector3(half * 0.85, 0.8, 0.8), roundi(half * 2.4), 1.4, Vector2(3.0, 5.0) if near else Vector2(6.0, 9.5), Vector2(1.5, 6.0), 0.0, 24.0, 0.0, 0.0, 1.0, Vector2.ZERO, 4.0).material_override = dirt
	for s: float in [-1.0, 1.0]:   # 안쪽은 문기둥 앞 양옆으로만 낮게: 가운데 선 용병은 비워 둔다
		PRO.emitter(parent, "quake_dust", Transform3D(PRO._dir_basis(along, Y * 0.2 - out), c + along * half * 0.8 * s + Y * 0.8 - out * 0.8), 0.8, 5, 1.1, Vector2(2.4, 4.0), Vector2(1.5, 4.0), 0.0, 22.0, 0.0, 0.0, 1.0, Vector2.ZERO, 4.0).material_override = dirt
		PRO.chunks(parent, c_out + along * half * 0.55 * s + Y * 2.4, 5, Vector2(0.7, 1.4), Vector2(4.0, 8.0), 0.0, 1.0, 1.7)
	PRO.emitter(parent, "rock", Transform3D(throw, c_out + Y * 2.5), Vector3(half * 0.8, 1.5, 0.3), roundi(half * 4.0), 0.9, Vector2(0.25, 0.6), Vector2(5.0, 11.0), 22.0, 45.0, 0.0, 0.0, 1.0)
	var boards := roundi(half * 2.0)   # 서문(22.5m) 22장, 작은 문(9m) 9장
	var big := clampf(half / 11.0, 0.5, 1.0)
	for k in boards:   # 문짝 널: 넷 중 하나만 안쪽으로 짧게, 나머지는 들판으로 멀리
		var inward := k % 4 == 3
		var from := c + along * half * lerpf(-0.85, 0.85, (k + 0.5) / boards) + Y * randf_range(0.8, 3.0 if inward else 8.0) * big
		_board(parent, from, out * (-1.8 if inward else randf_range(4.0, 10.0)) + along * randf_range(-2.0, 2.0) + Y * randf_range(1.0, 7.0) * (0.4 if inward else big), c.y + 0.14, big)


## 튀어 나가 땅에 눕는 부서진 널 한 장
static func _board(parent: Node, at: Vector3, v: Vector3, floor_y: float, big: float) -> void:
	if _plank == null:
		_plank = BoxMesh.new()
		_plank.size = Vector3(0.6, 0.16, 1.0)
		var wood := StandardMaterial3D.new()
		wood.albedo_color = Color(0.62, 0.38, 0.2)
		wood.roughness = 1.0
		_plank.material = wood
	var board := Geo.make(parent, _plank, &"GateBoard", at, Basis.IDENTITY)
	var long := randf_range(1.6, 4.2) * big
	var spin := Vector3(randf_range(-7.0, 7.0), randf_range(-3.0, 3.0), randf_range(-7.0, 7.0))
	var turn := Vector3(randf() * TAU, randf() * TAU, 0.0)
	var drop := at.y - floor_y
	var down := (v.y + sqrt(v.y * v.y + 44.0 * drop)) / 22.0   # 땅에 닿는 때(중력 22)
	var tw := board.create_tween()
	tw.tween_method(func(t: float) -> void:
		var air := minf(t, down)
		var r := turn + spin * air
		if t > down:   # 땅에 눕는다
			r = Vector3(0.0, r.y, 0.0)
		var gone := 1.0 - smoothstep(1.5, 1.8, t)
		board.global_transform = Transform3D(Basis.from_euler(r).scaled_local(Vector3(maxf(gone, 0.01) * big, 1.0, long * maxf(gone, 0.01))), Vector3(at.x + v.x * air, at.y + v.y * air - 11.0 * air * air, at.z + v.z * air)), 0.0, 1.8, 1.8)
	tw.tween_callback(board.queue_free)


static func warm(parent: Node, at: Vector3) -> void:
	_board(parent, at + Y, Y, at.y, 1.0)
	_cry(parent, at, 1, 3.0, 0.0)
	_wave(parent, "roar", at, Vector2.ONE, Vector2.ONE * 3.0, 0.3, 1.0)
	_ring(parent, "rally", at, 1.0, 3.0, 0.3, 0.0)
	ally_fall(parent, at, 1.0)
	collapse(parent, AABB(at - Vector3(2, 0, 2), Vector3(4, 4, 4)))
