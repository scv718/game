extends RefCounted
## 가까이서 쓰는 짧은 기술 여섯(자루 치기 sword_pommel, 도끼 걸기 axe_hook, 힘줄 끊기 dagger_slow, 방패 강타 sword_shield_bash, 방패 밀어내기 sword_shield_push, 틈새 급습 dagger_interrupt) 전용 그림(2026-12-26). 피해·판정·시점은 그대로이고 여기는 보이는 것만 맡는다.
## 서로 다른 뜻으로 가른다: 자루 치기 = 날 없이 뭉툭하게 밀어붙인 충격, 도끼 걸기 = 등 뒤로 넘어간 갈고리가 시전자 쪽으로 끌고 옴, 힘줄 끊기 = 발목 높이에 납작하게 깔린 짧은 칼, 방패 강타 = 방패만 한 은빛 벽이 통째로 밀고 나감,
## 방패 밀어내기 = 작은 방패 면 셋이 나란히 서서 앞줄과 같은 걸음으로 밀려 감, 틈새 급습 = 긴 바늘 하나에 시전 고리가 깨져 흩어짐.
## 재료는 베기·찌르기·둔기 것을 그대로 쓰고 새 셰이더는 없다. 결정과 비교: D:/game-art/hero-skills-20261224/NEXT4.md, NEXT5.md, NEXT6.md
const PRO := preload("res://scripts/vfx/skill_pro.gd")
const Geo := preload("res://scripts/vfx/skill_geometry.gd")
const SWEEP := preload("res://scripts/vfx/skill_sweep.gd")
const PIERCE := preload("res://scripts/vfx/skill_pierce.gd")
const CRUSH := preload("res://scripts/vfx/skill_crush.gd")
const CUTS := preload("res://scripts/vfx/skill_cuts.gd")
const THRUST := preload("res://scripts/vfx/skill_thrust.gd")
const ROUND := preload("res://scripts/vfx/skill_round_cut.gd")
const Y := Vector3.UP
const PULL := 4.2   # 카메라 쪽으로 당기는 거리(m). 화면 자리는 그대로이고 앞에 겹쳐 선 적에게 가리지 않는다
const LOW_PULL := 7.0   # 발목 높이는 앞줄 몸에 더 깊이 가린다
const DRAG := 0.19  # 적이 끌려오는 시간(ElementSkills3D._shove와 같다)
const BRASS := [Color(0.3, 0.16, 0.04), Color(1.0, 0.72, 0.28), Color(1.0, 0.97, 0.86)]
const BLOOD := [Color(0.26, 0.02, 0.03), Color(0.96, 0.17, 0.13), Color(1.0, 0.95, 0.9)]
const VIOLET := [Color(0.13, 0.05, 0.3), Color(0.66, 0.38, 1.0), Color(0.99, 0.95, 1.0)]
const SILVER := [Color(0.07, 0.12, 0.26), Color(0.5, 0.72, 1.0), Color(0.97, 0.99, 1.0)]
static var _mats := {}


static func _material(kind: String) -> ShaderMaterial:
	if _mats.has(kind):
		return _mats[kind]
	var m := ShaderMaterial.new()
	m.shader = {"butt": THRUST.THRUST, "drag": THRUST.THRUST, "stun": PIERCE.SHOCK, "thud": CRUSH.WAVE, "hit_hook": PIERCE.SHOCK, "bind": ROUND.GROUND,
			"furrow": PIERCE.LINE, "nick": PIERCE.LINE, "skid": PIERCE.LINE, "plate": SWEEP.SLASH, "slam": PIERCE.SHOCK, "shoved": PIERCE.SHOCK, "needle": THRUST.THRUST, "snap": PIERCE.SHOCK}.get(kind, SWEEP.SLASH)
	m.set_shader_parameter(&"streak", SWEEP.STREAK)
	m.render_priority = 9 if kind in ["furrow", "nick", "skid", "bind"] else 12
	match kind:
		"butt":   # 자루 끝이 민 바람: 짧고 뭉툭하다
			m.set_shader_parameter(&"blunt", 1.0)
			THRUST._paint(m, BRASS)
		"stun":   # 짧은 번쩍임만. 매끈한 고리는 과녁처럼 읽힌다
			m.set_shader_parameter(&"ring_width", 0.0)
			m.set_shader_parameter(&"second", 0.0)
			m.set_shader_parameter(&"rays", 0.35)
			m.set_shader_parameter(&"c_body", BRASS[1])
		"thud":   # 친 쪽으로 밀려 나가는 두껍고 거친 공기 테: 날이 없는 충격
			m.set_shader_parameter(&"c_dark", Color(0.24, 0.15, 0.07))
			m.set_shader_parameter(&"c_dust", Color(1.0, 0.74, 0.36))
		"hook":
			m.set_shader_parameter(&"width", 0.8)
			THRUST._paint(m, BLOOD)
		"drag":   # 심까지 붉다: 희면 찌르기로 읽힌다
			THRUST._paint(m, [BLOOD[0], BLOOD[1], Color(1.0, 0.5, 0.36)])
		"hit_hook":   # 시전자 쪽으로 뾰족한 별
			m.set_shader_parameter(&"jet", 1.0)
			m.set_shader_parameter(&"second", 0.0)
			m.set_shader_parameter(&"ring_width", 0.0)
			m.set_shader_parameter(&"c_body", BLOOD[1])
		"low":
			m.set_shader_parameter(&"width", 0.75)
			m.set_shader_parameter(&"cover", 0.6)
			m.set_shader_parameter(&"energy", 1.45)
			THRUST._paint(m, VIOLET)
		"plate":   # 방패 앞의 매끈한 강철 면: 칼빛 셰이더를 가장 두껍게
			THRUST._paint(m, SILVER)
			m.set_shader_parameter(&"width", 0.9)
			m.set_shader_parameter(&"cover", 0.8)
		"push":   # 셋이 나란히 서므로 하나하나는 방패 강타보다 얇고 흰 살이 적다
			THRUST._paint(m, SILVER)
			m.set_shader_parameter(&"width", 0.95)
			m.set_shader_parameter(&"cover", 1.0)
			m.set_shader_parameter(&"core", 0.8)
		"needle":
			THRUST._paint(m, VIOLET)
		"spell":   # 깨지는 시전 고리
			THRUST._paint(m, VIOLET)
			m.set_shader_parameter(&"width", 0.34)
			m.set_shader_parameter(&"cover", 0.7)
			m.set_shader_parameter(&"energy", 1.5)
		"snap":
			m.set_shader_parameter(&"jet", 1.0)
			m.set_shader_parameter(&"second", 0.0)
			m.set_shader_parameter(&"ring_width", 0.0)
			m.set_shader_parameter(&"c_body", VIOLET[1])
		"slam", "shoved":
			m.set_shader_parameter(&"heart", 0.2 if kind == "shoved" else 1.0)
			m.set_shader_parameter(&"ring_width", 0.0)
			m.set_shader_parameter(&"second", 0.0)
			m.set_shader_parameter(&"rays", 0.9)
			m.set_shader_parameter(&"c_body", SILVER[1])
		"skid":
			m.set_shader_parameter(&"on_ground", true)
			m.set_shader_parameter(&"c_body", Color(0.8, 0.72, 0.6))
		"bind":   # 발목을 죄는 고리
			m.set_shader_parameter(&"c_line", VIOLET[1])
		"furrow", "nick":
			m.set_shader_parameter(&"on_ground", true)
			m.set_shader_parameter(&"c_body", BLOOD[1] if kind == "furrow" else VIOLET[1])
	_mats[kind] = m
	return m


## 땅에 남는 긁힌 자국 한 줄
static func _scratch(parent: Node, kind: String, from: Vector3, dir: Vector3, length: float, width: float, delay: float, travel: float) -> void:
	var mi := PIERCE._band(parent, "ground", Vector3(from.x, from.y + 0.16, from.z), length, dir, Y.cross(dir).normalized(), width)
	mi.material_override = _material(kind)
	mi.set_instance_shader_parameter(&"travel", travel)
	var tw := mi.create_tween()
	tw.tween_interval(delay)
	tw.tween_method(func(now: float) -> void: mi.set_instance_shader_parameter(&"now", now), 0.0, 1.1, 1.1)
	tw.tween_callback(mi.queue_free)


static func pommel(parent: Node, origin: Vector3, dir: Vector3, target: Node3D, hit: float) -> void:
	var d := Vector3(dir.x, 0.0, dir.z).normalized()
	if d == Vector3.ZERO or not is_instance_valid(parent):
		return
	var at := SWEEP.contact(target, 2.8) if is_instance_valid(target) else origin + d * 2.2 + Y * 2.6
	THRUST._spear(parent, "butt", at - d * 2.7, d, 3.0, 2.3, hit - 0.05, 0.05, 0.02, 0.1, _material("butt"))
	PRO.emitter(parent, "quake_dust", Transform3D(PRO._dir_basis(Y.cross(d), Y * 0.3 - d), origin + Y * 0.25), 0.3, 3, 0.5, Vector2(1.8, 2.6), Vector2(1.5, 3.0), 0.0, 25.0, 0.0, maxf(hit - 0.06, 0.0), 1.0, Vector2.ZERO, 4.0).material_override = SWEEP._dust()


## 방패만 한 벽이 시전자와 함께 달려와 맞는 순간 적째로 밀고 나간다. 친 쪽으로 배가 부른 두꺼운 활이라 칼의 얇은 초승달과 다르다.
static func bash(parent: Node, origin: Vector3, dir: Vector3, target: Node3D, hit: float) -> void:
	var d := Vector3(dir.x, 0.0, dir.z).normalized()
	if d == Vector3.ZERO or not is_instance_valid(parent):
		return
	var at := SWEEP.contact(target, 2.5) if is_instance_valid(target) else origin + d * 2.4 + Y * 2.4
	var cam := Geo.view(parent)
	var flat := (cam.x * d.dot(cam.x) + cam.y * d.dot(cam.y)).normalized()
	var across := flat.cross(cam.z).rotated(flat, 0.45)
	var start := Vector3(origin.x, at.y, origin.z) + d * 0.6
	var lead := minf(0.1, hit)
	var pull := PULL if d.dot(cam.z) > -0.4 else -0.5   # 화면 안쪽으로 칠 때는 시전자 등을 덮지 않는다
	var wall := Geo.make(parent, SWEEP._band(130.0), &"BashWall", start, Basis.from_scale(Vector3.ONE * 0.1))
	wall.material_override = _material("plate")
	wall.set_instance_shader_parameter(&"seed", randf())
	wall.set_instance_shader_parameter(&"front", 1.3)
	wall.set_instance_shader_parameter(&"trail", 2.2)
	wall.visible = false
	var tw := wall.create_tween()
	tw.tween_interval(hit - lead)
	tw.tween_callback(wall.show)
	tw.tween_method(func(t: float) -> void:
		var rush := minf(t / lead, 1.0)
		var out := 1.0 - pow(1.0 - clampf((t - lead) / 0.3, 0.0, 1.0), 2.5)
		var r := lerpf(1.9, 2.8, rush) + 0.7 * out
		var p := start.lerp(at, rush * rush) + d * 1.5 * out
		wall.global_transform = Transform3D(Basis(across, flat.cross(across), flat).scaled(Vector3.ONE * r), p - flat * r * 0.62 + cam.z * pull)
		wall.set_instance_shader_parameter(&"erode", smoothstep(0.12, 0.3, t - lead)), 0.0, lead + 0.34, lead + 0.34)
	tw.tween_callback(wall.queue_free)
	for s: float in [-1.0, 1.0]:   # 박차고 나간 발밑 먼지
		PRO.emitter(parent, "quake_dust", Transform3D(PRO._dir_basis(Y.cross(d), Y * 0.25 - d + Y.cross(d) * s * 0.7), origin + Y * 0.25), 0.3, 3, 0.55, Vector2(2.0, 3.2), Vector2(2.0, 4.0), 0.0, 20.0, 0.0, maxf(hit - 0.1, 0.0), 1.0, Vector2.ZERO, 4.0).material_override = SWEEP._dust()


## 방패만 한 은빛 면 셋이 나란히 부채꼴로 나가 피해 순간 앞줄에 닿고, 그 뒤 적이 밀리는 시간(0.3초)과 거리(shove)만큼 같이 밀려 간다.
static func push(parent: Node, origin: Vector3, dir: Vector3, reach: float, angle: float, shove: float, hit: float) -> void:
	var d := Vector3(dir.x, 0.0, dir.z).normalized()
	if d == Vector3.ZERO or not is_instance_valid(parent):
		return
	var cam := Geo.view(parent)
	var lead := minf(0.1, hit)
	for k in 3:
		var way := d.rotated(Y, deg_to_rad(angle * 0.36) * (k - 1))
		var flat := (cam.x * way.dot(cam.x) + cam.y * way.dot(cam.y)).normalized()
		var across := flat.cross(cam.z).rotated(flat, 0.45)
		var wall := Geo.make(parent, SWEEP._band(110.0), &"PushWall", origin, Basis.from_scale(Vector3.ONE * 0.1))
		wall.material_override = _material("push")
		wall.set_instance_shader_parameter(&"seed", randf())
		wall.set_instance_shader_parameter(&"front", 1.3)
		wall.set_instance_shader_parameter(&"trail", 2.2)
		wall.visible = false
		var tw := wall.create_tween()
		tw.tween_interval(hit - lead)
		tw.tween_callback(wall.show)
		tw.tween_method(func(t: float) -> void:
			var rush := minf(t / lead, 1.0)
			var out := 1.0 - pow(1.0 - clampf((t - lead) / 0.3, 0.0, 1.0), 2.0)
			var r := lerpf(1.4, 2.9, rush) + 0.4 * out
			var p := origin + way * reach * lerpf(0.35, 0.85, rush * rush) + d * shove * out + Y * 1.7 + THRUST.behind(parent, d)
			wall.global_transform = Transform3D(Basis(across, flat.cross(across), flat).scaled(Vector3.ONE * r), p - flat * r * 0.62 + cam.z * PULL)
			wall.set_instance_shader_parameter(&"erode", smoothstep(0.14, 0.38, t - lead)), 0.0, lead + 0.4, lead + 0.4)
		tw.tween_callback(wall.queue_free)
	for k in 5:   # 벽 앞으로 말려 가는 흙먼지
		var out := d.rotated(Y, deg_to_rad(angle * 0.45) * (k - 2) / 2.0)
		PRO.emitter(parent, "quake_dust", Transform3D(PRO._dir_basis(Y.cross(out), out + Y * 0.12), origin + out * reach * 0.7 + Y * 0.3), 0.4, 4, 0.7, Vector2(2.2, 3.6), Vector2(4.0, 7.5), 0.0, 14.0, 0.0, hit - 0.03, 1.0, Vector2.ZERO, 7.0).material_override = CUTS._dirt()
	PRO.flash(parent, origin + d * reach * 0.7 + Y * 1.6, Color("cfe0ff"), 1.3, reach + 1.0, 0.03, 0.18, hit - 0.04)


## 옆에서 스며드는 어두운 바람 → 긴 바늘 하나 → (land) 시전 고리가 깨짐 → 물러나는 결
static func interrupt(parent: Node, caster: Node3D, origin: Vector3, dir: Vector3, target: Node3D, hit: float) -> void:
	var d := Vector3(dir.x, 0.0, dir.z).normalized()
	if d == Vector3.ZERO or not is_instance_valid(parent):
		return
	var at := THRUST.struck(parent, d, target, 2.6) if is_instance_valid(target) else origin + d * 2.0 + Y * 2.4
	var side := Y.cross(d)
	# 적의 뒤편(화면 안쪽)으로 돌아드는 자취라 적도 용병도 가리지 않는다
	var cam := Geo.view(parent)
	var away := side if side.dot(cam.z) < 0.0 else -side
	CUTS._arc(parent, "slip", Vector3(at.x, origin.y + 2.0, at.z) - d * 0.6 + away * 0.6, away, d, 4.6, 170.0, maxf(hit - 0.13, 0.0), 0.12, 0.05, 0.22, 1.3, _material("low"))
	THRUST._spear(parent, "needle", at - d * 3.8, d, 9.4, 2.3, hit - 0.04, 0.04, 0.06, 0.22, _material("needle"))
	THRUST._spear(parent, "needle", origin + d * 1.2 + Y * 1.2 + THRUST.behind(parent, d), -d, 3.2, 0.45, hit + 0.04, 0.1, 0.02, 0.18, _material("needle"))   # 한 걸음 물러선 자취
	SWEEP._glint(parent, caster, origin)


## 갈고리(초승달)가 옆에서 적의 등 뒤로 넘어갔다가, 맞는 순간부터 적과 함께 시전자 쪽으로 끌려온다.
static func hook(parent: Node, caster: Node3D, origin: Vector3, dir: Vector3, target: Node3D, hit: float) -> void:
	var d := Vector3(dir.x, 0.0, dir.z).normalized()
	if d == Vector3.ZERO or not is_instance_valid(parent):
		return
	var foot: Vector3 = target.global_position if is_instance_valid(target) else origin + d * 2.4
	var cam := Geo.view(parent)
	var ref: WeakRef = weakref(target)
	var lead := 0.1
	var claw := Geo.make(parent, SWEEP._band(200.0), &"HookClaw", foot, Basis(Y.cross(d), Y, d))
	claw.material_override = _material("hook")
	claw.set_instance_shader_parameter(&"seed", randf())
	claw.set_instance_shader_parameter(&"trail", 1.3)
	claw.visible = false
	var life := lead + DRAG + 0.16
	var last := [foot]
	var tw := claw.create_tween()
	tw.tween_interval(maxf(hit - lead, 0.0))
	tw.tween_callback(claw.show)
	tw.tween_method(func(t: float) -> void:
		var e := ref.get_ref() as Node3D
		if e != null and e.is_inside_tree():
			last[0] = e.global_position
		var size := 3.4 - 0.6 * smoothstep(lead, lead + DRAG, t)   # 끌면서 조여든다
		claw.global_transform = Transform3D(Basis(Y.cross(d), Y, d).rotated(d, 0.3).scaled(Vector3.ONE * size), last[0] + Y * 2.2 - d * 0.7 + cam.z * PULL)
		claw.set_instance_shader_parameter(&"front", pow(minf(t / lead, 1.0), 1.25) + maxf(0.0, t - lead) * 0.6)
		claw.set_instance_shader_parameter(&"erode", smoothstep(lead + DRAG * 0.7, life, t))
		claw.set_instance_shader_parameter(&"heat", 1.0 - smoothstep(lead + DRAG * 0.6, lead + DRAG + 0.08, t)), 0.0, life, life)
	tw.tween_callback(claw.queue_free)
	# 끌려오는 결: 뾰족한 끝이 시전자를 향한다
	var side := Y.cross(d)
	for k in 3:
		var at: Vector3 = foot + d * [2.6, 1.9, 1.9][k] + side * [0.0, 1.1, -1.1][k] + Y * [2.4, 1.7, 1.7][k]
		THRUST._spear(parent, "drag", at, -d, [5.6, 4.2, 4.2][k], [1.7, 1.2, 1.2][k], hit + 0.02 * k, DRAG * 0.7, 0.03, 0.16, _material("drag"))
	_scratch(parent, "furrow", foot + d * 0.7, -d, 3.2, 1.7, hit, DRAG)
	PRO.emitter(parent, "quake_dust", Transform3D(PRO._dir_basis(side, d + Y * 0.25), foot + Y * 0.25), 0.5, 5, 0.6, Vector2(2.0, 3.2), Vector2(1.0, 2.5), 0.0, 25.0, 0.0, hit, 1.0, Vector2.ZERO, 5.0).material_override = SWEEP._dust()
	SWEEP._glint(parent, caster, origin)


static func tendon(parent: Node, caster: Node3D, origin: Vector3, dir: Vector3, target: Node3D, hit: float) -> void:
	var d := Vector3(dir.x, 0.0, dir.z).normalized()
	if d == Vector3.ZERO or not is_instance_valid(parent):
		return
	var foot: Vector3 = target.global_position if is_instance_valid(target) else origin + d * 2.0
	var cam := Geo.view(parent)
	# 어느 쪽을 보고 베든 화면에서는 발목 앞을 옆으로 스치는 납작한 활이다(적 쪽으로 눕히면 허리 높이의 공처럼 보였다)
	var near := Vector3(cam.z.x, 0.0, cam.z.z).normalized()
	var way := cam.x * (1.0 if d.dot(cam.x) >= 0.0 else -1.0)
	for k in 2:
		CUTS._arc(parent, "low", foot - near * 1.5 + Y * (0.7 - 0.2 * k) + cam.z * LOW_PULL, near, way, 4.4 - 0.5 * k, 140.0, hit - 0.05 + 0.03 * k, 0.05, 0.06, 0.2 + 0.05 * k, 1.2, _material("low"))
	_scratch(parent, "nick", foot - way * 3.1 + near * 0.8, way, 6.2, 1.3, hit - 0.03, 0.06)
	SWEEP._glint(parent, caster, origin)


static func land(parent: Node, target: Node3D, dir: Vector3, art: String) -> void:
	var d := Vector3(dir.x, 0.0, dir.z).normalized()
	match art:
		"pommel":
			var at := SWEEP.contact(target, 2.8)
			var cam := Geo.view(parent)
			THRUST._star(parent, "stun", at, d, 5.4, 0.16, _material("stun"))
			var thud := Geo.make(parent, SWEEP._band(350.0), &"PommelThud", at, Basis.from_scale(Vector3.ONE * 0.1))
			thud.material_override = _material("thud")
			thud.set_instance_shader_parameter(&"seed", randf())
			var axis := (cam.z * 0.8 - d).normalized()   # 친 방향이되 화면 쪽으로 기울여 테의 속이 보이게 한다(옆에서 보면 줄 하나로 얇아진다)
			var up := (Y - axis * Y.dot(axis)).normalized()
			var face := Basis(up, axis, up.cross(axis))
			var push := thud.create_tween()
			push.tween_method(func(t: float) -> void:
				var out := 1.0 - pow(1.0 - t, 2.6)
				var r := lerpf(1.0, 2.7, out)
				thud.global_transform = Transform3D(face.scaled_local(Vector3(r, r * 3.0, r)), at + d * (0.5 * out - 0.3) + cam.z * PULL)
				thud.set_instance_shader_parameter(&"t", t), 0.0, 1.0, 0.3)
			push.tween_callback(thud.queue_free)
			PRO.emitter(parent, "quake_dust", Transform3D(PRO._dir_basis(Y.cross(d), d), at + d * 0.4), 0.3, 5, 0.4, Vector2(2.0, 3.2), Vector2(3.0, 6.0), 0.0, 30.0, 0.0, 0.0, 1.0, Vector2.ZERO, 8.0).material_override = CUTS._dirt()
			SWEEP._sparks(parent, "gold_spark", at, d + Y * 0.5, 5, 0.3, Vector2(4.0, 9.0), 60.0, 0.0)
			SWEEP.react(parent, target, d * 1.0)
		"shield_bash":
			var at := SWEEP.contact(target, 2.5)
			var cam := Geo.view(parent)
			var side := Y.cross(d)
			THRUST._star(parent, "slam", at, d, 5.6, 0.2, _material("slam"))
			for s: float in [-1.0, 1.0]:   # 넓은 면에 부딪힌 불티는 양옆으로 갈라지고, 밀린 발이 땅을 긁는다
				SWEEP._sparks(parent, "steel_spark", at, side * s + d * 0.35 + Y * 0.2, 7, 0.32, Vector2(7.0, 14.0), 24.0, 0.0)
				_scratch(parent, "skid", target.global_position + side * s * 0.55 - d * 0.4, d, 3.0, 0.8, 0.0, 0.25)
				PRO.emitter(parent, "quake_dust", Transform3D(PRO._dir_basis(side, d + side * s * 0.8 + Y * 0.15), target.global_position + side * s * 0.4 + Y * 0.3 + cam.z * 1.0), 0.3, 4, 0.7, Vector2(2.6, 4.2), Vector2(3.0, 6.0), 0.0, 18.0, 0.0, 0.0, 1.0, Vector2.ZERO, 6.0).material_override = CUTS._dirt()
			PRO.flash(parent, at, Color("cfe0ff"), 1.4, 4.5, 0.03, 0.18)
			SWEEP.react(parent, target, d * 1.1)
		"shield_push":
			var at := THRUST.struck(parent, d, target, 1.9)
			var side := Y.cross(d)
			THRUST._star(parent, "shoved", at, d, 5.0, 0.2, _material("shoved"))
			SWEEP._sparks(parent, "steel_spark", at, d + Y * 0.3, 5, 0.3, Vector2(6.0, 12.0), 34.0, 0.0)
			for s: float in [-1.0, 1.0]:
				_scratch(parent, "skid", target.global_position + side * s * 0.5 - d * 0.3, d, 2.6, 0.8, 0.0, 0.3)
			SWEEP.react(parent, target, d * 0.35 - Y * 0.2)
		"dagger_interrupt":
			var at := THRUST.struck(parent, d, target, 2.6)
			THRUST._star(parent, "snap", at, d, 6.4, 0.26, _material("snap"))
			_shatter(parent, at)
			SWEEP._sparks(parent, "steel_spark", at + d * 0.5, d + Y * 0.15, 9, 0.34, Vector2(9.0, 18.0), 16.0, 0.0)
			PRO.flash(parent, at, Color("b98aff"), 1.3, 4.5, 0.03, 0.18)
			SWEEP.react(parent, target, d * 0.8)
		"axe_hook":
			var at := SWEEP.contact(target, 2.4)
			THRUST._star(parent, "hit_hook", at, -d, 3.0, 0.16, _material("hit_hook"))
			SWEEP._sparks(parent, "iron_spark", at, Y * 0.3 - d, 8, 0.34, Vector2(7.0, 14.0), 24.0, 0.0)
			SWEEP.react(parent, target, d * -0.5)
		_:
			var cb := Geo.view(parent)
			var along := cb.x * (1.0 if d.dot(cb.x) >= 0.0 else -1.0)
			var at := SWEEP.contact(target, 0.9)
			var card := SWEEP._card(parent, at + cb.z * LOW_PULL, 5.0, 1.0, atan2(along.dot(cb.y), along.dot(cb.x)))
			var tw := card.create_tween()
			tw.tween_method(func(t: float) -> void: card.set_instance_shader_parameter(&"t", t), 0.0, 1.0, 0.2)
			tw.tween_callback(card.queue_free)
			SWEEP._sparks(parent, "steel_spark", at, along + Y * 0.2, 11, 0.32, Vector2(7.0, 15.0), 20.0, 0.0)
			_bind(parent, target)
			SWEEP.react(parent, target, d * 0.2 - Y * 0.5)   # 다리가 꺾여 주저앉는다


## 시전 고리가 잠깐 온전했다가 다섯 조각으로 깨져 돌며 흩어진다: 행동이 끊겼다는 표시
static func _shatter(parent: Node, at: Vector3) -> void:
	var cam := Geo.view(parent)
	var parts: Array[MeshInstance3D] = []
	for k in 5:
		var part := Geo.make(parent, SWEEP._band(74.0), &"BrokenSpell", at, Basis.from_scale(Vector3.ONE * 0.01))
		part.material_override = _material("spell")
		part.set_instance_shader_parameter(&"seed", randf())
		part.set_instance_shader_parameter(&"front", 1.3)
		part.set_instance_shader_parameter(&"trail", 2.2)
		parts.append(part)
	var turn := randf() * TAU
	var tw := parts[0].create_tween()
	tw.tween_method(func(t: float) -> void:
		var out := 1.0 - pow(1.0 - clampf((t - 0.05) / 0.35, 0.0, 1.0), 2.2)
		for k in 5:
			var mid := cam.y.rotated(cam.z, turn + TAU * k / 5.0)
			var tilt := Basis(mid, out * [1.1, -0.9, 0.7, -1.2, 0.9][k]) * Basis(cam.z, out * [0.7, -0.5, 0.9, -0.8, 0.5][k])
			parts[k].global_transform = Transform3D((tilt * Basis(mid.cross(cam.z), cam.z, mid)).scaled(Vector3.ONE * 2.8), at + mid * out * [2.1, 1.5, 2.4, 1.7, 2.1][k] + cam.z * PULL)
			parts[k].set_instance_shader_parameter(&"heat", 1.0 - out)
			parts[k].set_instance_shader_parameter(&"erode", smoothstep(0.35, 1.0, out)), 0.0, 0.46, 0.46)
	tw.tween_callback(func() -> void:
		for p in parts:
			if is_instance_valid(p):
				p.queue_free())


## 발목을 죄어 드는 고리: 느려졌다는 표시. 적을 따라간다.
static func _bind(parent: Node, target: Node3D) -> void:
	var ref: WeakRef = weakref(target)
	var ring := Geo.make(parent, CRUSH.ground_mesh(), &"TendonBind", target.global_position + Y * 0.14, Basis.IDENTITY)
	ring.material_override = _material("bind")
	ring.set_instance_shader_parameter(&"head", -1.0)
	var tw := ring.create_tween()
	tw.tween_method(func(t: float) -> void:
		var r := lerpf(3.0, 1.5, 1.0 - pow(1.0 - minf(t * 2.0, 1.0), 3.0))
		var e := ref.get_ref() as Node3D
		var at: Vector3 = e.global_position + Y * 0.14 if e != null and e.is_inside_tree() else ring.global_position
		ring.global_transform = Transform3D(Basis.from_scale(Vector3(r, 1.0, r)), at)
		ring.set_instance_shader_parameter(&"reach", r)
		ring.set_instance_shader_parameter(&"tele", 1.5 * (1.0 - smoothstep(0.55, 1.0, t))), 0.0, 1.0, 0.55)
	tw.tween_callback(ring.queue_free)


static func warm(parent: Node, at: Vector3, target: Node3D) -> void:
	pommel(parent, at, Vector3.RIGHT, target, 0.08)
	bash(parent, at, Vector3.RIGHT, target, 0.16)
	hook(parent, null, at, Vector3.RIGHT, target, 0.19)
	tendon(parent, null, at, Vector3.RIGHT, target, 0.15)
	push(parent, at, Vector3.RIGHT, 4.0, 85.0, 1.6, 0.14)
	interrupt(parent, null, at, Vector3.RIGHT, target, 0.17)
	for art in ["pommel", "shield_bash", "axe_hook", "dagger_low", "shield_push", "dagger_interrupt"]:
		land(parent, target, Vector3.RIGHT, art)
