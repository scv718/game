extends RefCounted
## 전투 신호 셋(2026-12-26). 셋 다 옛 critical_burst(6m 햇살) 하나를 같이 써서 뜻이 구분되지 않았다.
## 돌격 신호 = 머리 위로 갈라져 치솟는 붉은 불길과 땅을 따라 부대원에게 번지는 붉은 물결. 우리 편 사망 = 하늘로 곧게 오르는 푸른 빛기둥(1.5초).
## 시설 무너짐 = 터 크기만큼 낮게 깔리는 흙먼지와 큰 돌 조각. 적이 쓰러질 때는 foe_fall.gd(뼛빛 재, 0.36초).
## 결정과 비교: D:/game-art/hero-skills-20261224/NEXT4.md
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


static func warm(parent: Node, at: Vector3) -> void:
	_cry(parent, at, 1, 3.0, 0.0)
	_wave(parent, "roar", at, Vector2.ONE, Vector2.ONE * 3.0, 0.3, 1.0)
	_ring(parent, "rally", at, 1.0, 3.0, 0.3, 0.0)
	ally_fall(parent, at, 1.0)
	collapse(parent, AABB(at - Vector3(2, 0, 2), Vector3(4, 4, 4)))
