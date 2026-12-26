extends RefCounted
## 빠른 베기(sword_quick_cut), 내려 베기(sword_heavy_cut), 결정타(sword_finisher) 전용 그림(2026-12-25~26). 피해·판정·시점은 그대로이고 여기는 보이는 것만 맡는다.
## 빠른 베기: 칼끝 반짝 → 표적 몸 위에서 엇갈리는 얇은 초승달 두 번 → 맞은 자리 작은 칼금.
## 내려 베기: 실제 판정 부채꼴 예고선 → 머리 뒤에서 앞 땅까지 세로로 도는 큰 초승달 → 땅을 때린 번쩍임과 앞으로 갈라지는 달궈진 금 → 흙먼지.
## 칼빛은 가로 베기, 땅은 둔기 충격의 재료를 그대로 쓴다. 결정과 비교: D:/game-art/hero-skills-20261224/NEXT2.md, NEXT6.md
const PRO := preload("res://scripts/vfx/skill_pro.gd")
const Geo := preload("res://scripts/vfx/skill_geometry.gd")
const SWEEP := preload("res://scripts/vfx/skill_sweep.gd")
const CRUSH := preload("res://scripts/vfx/skill_crush.gd")
const THRUST := preload("res://scripts/vfx/skill_thrust.gd")
const Y := Vector3.UP
const PULL := 4.2   # 카메라 쪽으로 당기는 거리(m). 화면 자리는 그대로이고 앞에 겹쳐 선 적에게 가리지 않는다
const LIFE := 1.6   # 갈라진 땅이 모두 사라지는 시간
const CRIMSON := [Color(0.16, 0.0, 0.02), Color(1.0, 0.1, 0.13), Color(1.0, 0.95, 0.9)]
static var _mats := {}


static func _material(kind: String) -> ShaderMaterial:
	if _mats.has(kind):
		return _mats[kind]
	var m := ShaderMaterial.new()
	m.shader = {"ground": CRUSH.GROUND, "pass": THRUST.THRUST, "wound": CRUSH.SHOCK}.get(kind, SWEEP.SLASH)
	m.set_shader_parameter(&"streak", SWEEP.STREAK)
	m.render_priority = {"ground": 9, "heavy_after": 11}.get(kind, 12)
	match kind:
		"ground":
			m.set_shader_parameter(&"marks", preload("res://assets/vfx/crush/ground.png"))
		"pass":
			THRUST._paint(m, CRIMSON)
		"wound":
			THRUST._paint(m, CRIMSON)
			m.set_shader_parameter(&"ring_width", 0.0)
			m.set_shader_parameter(&"second", 0.0)
			m.set_shader_parameter(&"rays", 1.3)
		"cross":   # 거의 곧은 칼금. 검붉은 몸통이 뒤를 가려 흰 날이 도드라진다
			THRUST._paint(m, CRIMSON)
			m.set_shader_parameter(&"width", 0.3)
			m.set_shader_parameter(&"cover", 1.0)
			m.set_shader_parameter(&"energy", 1.25)
		"quick":   # 기본 기술: 얇고 흰 살이 적다
			m.set_shader_parameter(&"width", 0.72)
			m.set_shader_parameter(&"cover", 0.55)
			m.set_shader_parameter(&"core", 0.9)
		"heavy", "heavy_after":   # 달궈진 쇠빛
			m.set_shader_parameter(&"c_dark", Color(0.24, 0.06, 0.02))
			m.set_shader_parameter(&"c_body", Color(1.0, 0.46, 0.12))
			m.set_shader_parameter(&"c_hot", Color(1.0, 0.94, 0.76))
			if kind == "heavy_after":
				m.set_shader_parameter(&"width", 0.6)
				m.set_shader_parameter(&"cover", 0.4)
				m.set_shader_parameter(&"core", 0.0)
	_mats[kind] = m
	return m


## 짙은 흙먼지: 가로 베기의 먼지(SWEEP._dust)는 아주 옅어 충격이 약해 보인다
static func _dirt() -> ShaderMaterial:
	if not _mats.has("dirt"):
		var m := PRO.material("quake_dust").duplicate() as ShaderMaterial
		m.set_shader_parameter(&"edge_soft", 0.8)
		m.set_shader_parameter(&"opacity", 0.5)
		m.set_shader_parameter(&"erode_from", 0.55)
		m.render_priority = 10
		_mats["dirt"] = m
	return _mats["dirt"]


## 초승달 한 장. mid = 가운데에서 활의 배 쪽, travel = 칼이 나아가는 쪽. lead초에 지나가고 hold초 버티다 tear초에 찢어진다.
static func _arc(parent: Node, kind: String, at: Vector3, mid: Vector3, travel: Vector3, size: float, angle: float,
		delay: float, lead: float, hold: float, tear: float, trail := 1.2, mat: ShaderMaterial = null) -> void:
	var mi := Geo.make(parent, SWEEP._band(angle), StringName("Cut_" + kind), at, Basis(travel, mid.cross(travel), mid).scaled(Vector3.ONE * size))
	mi.material_override = mat if mat != null else _material(kind)
	mi.set_instance_shader_parameter(&"seed", randf())
	mi.set_instance_shader_parameter(&"trail", trail)
	mi.visible = delay <= 0.0
	var life := lead + hold + tear
	var tw := mi.create_tween()
	if delay > 0.0:
		tw.tween_interval(delay)
		tw.tween_callback(mi.show)
	tw.tween_method(func(t: float) -> void:
		mi.set_instance_shader_parameter(&"front", pow(minf(t / lead, 1.0), 1.25) + maxf(0.0, t - lead) * 0.8)
		mi.set_instance_shader_parameter(&"erode", smoothstep(lead + hold * 0.6, life, t))
		mi.set_instance_shader_parameter(&"heat", 1.0 - smoothstep(lead + hold * 0.6, lead + hold + 0.08, t)), 0.0, life, life)
	tw.tween_callback(mi.queue_free)


## 화면에서 본 방향 d를 turn만큼 돌린 쪽으로 배가 나온 초승달. flip이면 반대로 벤다. 판을 비스듬히 눕혀 깊이가 보인다.
static func _across(parent: Node, at: Vector3, d: Vector3, turn: float, flip: bool, size: float, delay: float) -> void:
	var cb := Geo.view(parent)
	var mid := (cb.x * d.dot(cb.x) + cb.y * d.dot(cb.y)).normalized().rotated(cb.z, turn)
	var travel := mid.cross(cb.z) * (-1.0 if flip else 1.0)
	if mid.dot(cb.x) < 0.0:   # 왼쪽을 칠 때도 첫 칼은 위에서 아래로
		travel = -travel
	travel = travel.rotated(mid, 0.55)
	_arc(parent, "quick", at - mid * size * 0.62 + cb.z * PULL, mid, travel, size, 150.0, delay, 0.05, 0.05, 0.16)


static func quick(parent: Node, caster: Node3D, origin: Vector3, dir: Vector3, target: Node3D, hit: float) -> void:
	var d := Vector3(dir.x, 0.0, dir.z).normalized()
	if d == Vector3.ZERO or not is_instance_valid(parent):
		return
	var at := SWEEP.contact(target, 2.5) if is_instance_valid(target) else origin + d * 2.0 + Y * 2.0
	_across(parent, at, d, 0.8, false, 4.2, hit - 0.045)
	_across(parent, at, d, -0.75, true, 3.9, hit + 0.085)
	SWEEP._glint(parent, caster, origin)


static func heavy(parent: Node, caster: Node3D, origin: Vector3, dir: Vector3, reach: float, angle: float, hit: float) -> void:
	var d := Vector3(dir.x, 0.0, dir.z).normalized()
	if d == Vector3.ZERO or not is_instance_valid(parent):
		return
	var cam := Geo.view(parent)
	var root := Geo.make(parent, CRUSH.ground_mesh(), &"HeavyCut", origin + Y * 0.13, Basis(Y.cross(d), Y, d).scaled(Vector3(reach, 1.0, reach)))
	root.material_override = _material("ground")
	_material("ground").set_shader_parameter(&"half_angle", deg_to_rad(angle * 0.5))
	root.set_instance_shader_parameter(&"reach", reach)
	var step := func(now: float) -> void:
		var after := now - hit + 0.03
		root.set_instance_shader_parameter(&"tele", smoothstep(0.0, 0.08, now) * (1.0 - smoothstep(hit - 0.02, hit + 0.08, now)))
		root.set_instance_shader_parameter(&"wave", lerpf(0.25, 1.08, 1.0 - pow(1.0 - clampf(after / 0.16, 0.0, 1.0), 2.0)) if after > 0.0 else 0.0)
		root.set_instance_shader_parameter(&"push", 0.8 * (1.0 - smoothstep(0.08, 0.26, after)))
		root.set_instance_shader_parameter(&"age", clampf((now - hit) / LIFE, 0.0, 1.0))
	step.call(0.0)
	var tw := root.create_tween()
	tw.tween_method(step, 0.0, hit + LIFE, hit + LIFE)
	tw.tween_callback(root.queue_free)
	# 세로로 선 판은 화면 위아래로 벨 때 실처럼 얇아진다 → 늘 카메라 쪽으로 눕힌다
	var side := Y.cross(d)
	var up := (Y - side * 0.7 * (-1.0 if side.dot(cam.z) < 0.0 else 1.0)).normalized()
	for k in 2:
		var lift := deg_to_rad([48.0, 62.0][k])
		var mid: Vector3 = d * cos(lift) + up * sin(lift)
		var travel: Vector3 = d * sin(lift) - up * cos(lift)
		_arc(parent, ["heavy", "heavy_after"][k], origin + d * 0.7 + Y * 0.9 + cam.z * PULL, mid, travel, reach * [0.84, 0.72][k], 150.0,
				hit - 0.1 + 0.02 * k, 0.1, 0.06, [0.2, 0.26][k])
	SWEEP._glint(parent, caster, origin)
	var spot := origin + d * reach * 0.62
	CRUSH._shock(parent, "shock", spot + Y * 0.8 + cam.z * PULL, reach * 1.25, 0.24, hit - 0.02)
	for s: float in [-1.0, 1.0]:   # 갈라진 금 양옆으로 흙이 갈려 나간다
		var out := (side * s + d * 0.5).normalized()
		var puff: GPUParticles3D = PRO.emitter(parent, "quake_dust", Transform3D(PRO._dir_basis(Y.cross(out), out + Y * 0.35), spot + Y * 0.3 + cam.z * 2.0), reach * 0.14, 7, 0.95, Vector2(5.0, 8.0), Vector2(3.0, 6.5), 0.0, 20.0, 0.0, hit - 0.02, 1.0, Vector2.ZERO, 6.0)
		puff.material_override = _dirt()
	PRO.emitter(parent, "rock", Transform3D(PRO._dir_basis(side, d * 0.5 + Y), spot + Y * 0.3), reach * 0.16, 26, 0.7, Vector2(0.24, 0.55), Vector2(6.0, 12.0), 22.0, 34.0, 0.0, hit - 0.01, 1.0)
	PRO.chunks(parent, spot + Y * 0.3, 5, Vector2(0.35, 0.6), Vector2(5.0, 7.0), hit - 0.01, 0.75)
	SWEEP._sparks(parent, "gold_spark", spot + Y * 0.6, Y + d * 0.4, 12, 0.4, Vector2(7.0, 14.0), 50.0, hit)
	PRO.flash(parent, spot + Y * 1.4, Color("ffc890"), 1.6, reach, 0.02, 0.16, hit - 0.04)


## 결정타: 가는 붉은 선으로 적을 지나쳐 가고(정적), 피해 순간 적의 몸에서 큰 X가 벌어진다(finish_land). 내려 베기는 휜 칼빛과 갈라진 땅, 결정타는 곧은 두 줄이고 땅은 그대로다.
static func finisher(parent: Node, caster: Node3D, origin: Vector3, dir: Vector3, target: Node3D, hit: float) -> void:
	var d := Vector3(dir.x, 0.0, dir.z).normalized()
	if d == Vector3.ZERO or not is_instance_valid(parent):
		return
	var at := SWEEP.contact(target, 2.6) if is_instance_valid(target) else origin + d * 2.5 + Y * 2.4
	SWEEP._glint(parent, caster, origin)
	var start := Vector3(origin.x, at.y, origin.z) - d * 0.6
	THRUST._spear(parent, "pass", start, d, start.distance_to(at) + 4.4, 0.9, 0.14, 0.06, maxf(hit - 0.2, 0.0), 0.16, _material("pass"))
	PRO.emitter(parent, "quake_dust", Transform3D(PRO._dir_basis(Y.cross(d), Y * 0.3 - d), origin + Y * 0.25), 0.3, 5, 0.55, Vector2(2.2, 3.4), Vector2(2.5, 5.0), 0.0, 25.0, 0.0, 0.13, 1.0, Vector2.ZERO, 4.0).material_override = _dirt()


static func finish_land(parent: Node, target: Node3D, dir: Vector3) -> void:
	var d := Vector3(dir.x, 0.0, dir.z).normalized()
	var cam := Geo.view(parent)
	var at := SWEEP.contact(target, 2.6)
	var foot := target.global_position
	THRUST._star(parent, "wound", at, d, 7.0, 0.24, _material("wound"))
	for k in 2:
		var way: Vector3 = (cam.x * [1.0, -1.0][k] - cam.y * 0.9).normalized()   # 위에서 아래로 긋는다
		var mid: Vector3 = way.cross(cam.z) * [1.0, -1.0][k]
		_arc(parent, "cross", at - mid * 9.0 * 0.95 + cam.z * PULL, mid, way, 9.0, 62.0, 0.05 * k, 0.035, 0.11, 0.28, 2.2)
		for s: float in [-1.0, 1.0]:   # 칼금 끝으로 튀는 붉은 불티
			SWEEP._sparks(parent, "iron_spark", at + way * s * 1.2, way * s, 6, 0.4, Vector2(9.0, 18.0), 12.0, 0.05 * k)
		PRO.ground(parent, "scorch", foot + Y * (0.1 + 0.01 * k), Basis(Y, atan2(d.x, d.z) + [0.8, -0.8][k]) * Basis.from_scale(Vector3(0.5, 1.0, 6.0)), 1.5, 0.05, 0.0, 0.05 * k, Color(0.16, 0.02, 0.02, 0.8), Color.BLACK, Color.BLACK)
	PRO.flash(parent, at, Color("ff5a4a"), 1.7, 5.5, 0.04, 0.22)
	SWEEP.react(parent, target, d * 1.1)


## 맞은 적 하나. 내려 베기는 칼금이 세로로 서고 몸이 앞으로 밀린다.
static func land(parent: Node, target: Node3D, dir: Vector3, heavy_hit: bool) -> void:
	var d := Vector3(dir.x, 0.0, dir.z).normalized()
	if heavy_hit:
		SWEEP.land(parent, target, d, 1.05, d * 0.35 - Y)
	else:
		SWEEP.land(parent, target, d, 0.75)


static func warm(parent: Node, at: Vector3, target: Node3D) -> void:
	quick(parent, null, at, Vector3.RIGHT, target, 0.1)
	heavy(parent, null, at, Vector3.RIGHT, 5.2, 55.0, 0.32)
	land(parent, target, Vector3.RIGHT, true)
	finisher(parent, null, at, Vector3.RIGHT, target, 0.34)
	finish_land(parent, target, Vector3.RIGHT)
