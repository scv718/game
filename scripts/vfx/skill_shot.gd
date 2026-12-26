extends RefCounted
## 조준 사격(bow_aimed), 돌 탄환(e_bolt), 낙석(e_rockfall), 물탄(w_bolt), 전격탄(l_bolt), 바람 칼날(a_blade), 화염창(f_lance) 전용 그림(2026-12-25~26). 날아가는 길과 닿는 시점은 Projectile.fly 그대로이고 여기는 보이는 것만 맡는다.
## 조준 사격: 쇠뇌 끝에 빛살이 조여듦(skill_gather.gd) → 작은 발사 고리 → 바늘 같은 금빛 꼬리 → 꿰뚫린 고리와 뒤로 튀는 불티.
## 돌 탄환: 돌 조각이 지팡이 끝에 뭉침(skill_gather.gd) → 흙먼지를 끌며 도는 돌덩이 → 흰 충격과 함께 깨져 튀는 돌 → 흙먼지.
## 결정과 비교: D:/game-art/hero-skills-20261224/NEXT2.md, NEXT5.md
const PRO := preload("res://scripts/vfx/skill_pro.gd")
const Geo := preload("res://scripts/vfx/skill_geometry.gd")
const SWEEP := preload("res://scripts/vfx/skill_sweep.gd")
const PIERCE := preload("res://scripts/vfx/skill_pierce.gd")
const CRUSH := preload("res://scripts/vfx/skill_crush.gd")
const CUTS := preload("res://scripts/vfx/skill_cuts.gd")
const THRUST := preload("res://scripts/vfx/skill_thrust.gd")
const FIREBALL := preload("res://scripts/vfx/skill_fireball.gd")
const ROUND := preload("res://scripts/vfx/skill_round_cut.gd")
const CHAIN := preload("res://scripts/vfx/skill_chain.gd")
const DART := preload("res://shaders/skill_dart.gdshader")
const Y := Vector3.UP
const STONE := 1.9   # 돌덩이 지름(m)
const GALE := [Color(0.02, 0.22, 0.2), Color(0.3, 0.95, 0.72), Color(0.93, 1.0, 0.96)]
const FLAME := [Color(0.42, 0.05, 0.01), Color(1.0, 0.36, 0.05), Color(1.0, 0.93, 0.62)]
static var _mats := {}
static var _strip: QuadMesh


static func is_aimed(def: Dictionary) -> bool:
	return def.get("fx") == "aimed" and not ElementSkills3D.PRO.legacy


static func is_stone(def: Dictionary) -> bool:
	return def.get("proj") == "bolt_earth" and not ElementSkills3D.PRO.legacy


static func is_water(def: Dictionary) -> bool:
	return def.get("proj") == "bolt_water" and not ElementSkills3D.PRO.legacy


static func is_bolt(def: Dictionary) -> bool:
	return def.get("proj") == "bolt_lightning" and not ElementSkills3D.PRO.legacy


static func is_blade(def: Dictionary) -> bool:
	return def.get("proj") == "bolt_wind" and not ElementSkills3D.PRO.legacy


static func is_lance(def: Dictionary) -> bool:
	return def.get("hit") == "fire_lance_rare" and not ElementSkills3D.PRO.legacy


static func _tail(parent: Node, kind: String, at: Vector3) -> MeshInstance3D:
	if _strip == null:
		_strip = QuadMesh.new()
		_strip.center_offset = Vector3(-0.5, 0.0, 0.0)
	if not _mats.has(kind):
		var m := ShaderMaterial.new()
		m.shader = DART
		m.render_priority = 11
		m.set_shader_parameter(&"streak", SWEEP.STREAK)
		if kind == "water":
			m.set_shader_parameter(&"c_dark", Color(0.02, 0.12, 0.4))
			m.set_shader_parameter(&"c_body", Color(0.12, 0.55, 1.0))
			m.set_shader_parameter(&"c_hot", Color(0.82, 0.98, 1.0))
		if kind == "wind":
			m.set_shader_parameter(&"c_dark", GALE[0])
			m.set_shader_parameter(&"c_body", GALE[1])
			m.set_shader_parameter(&"c_hot", GALE[2])
		if kind == "stone":
			m.set_shader_parameter(&"grit", 1.0)
			m.set_shader_parameter(&"c_dark", Color(0.26, 0.17, 0.1))
			m.set_shader_parameter(&"c_body", Color(0.74, 0.6, 0.42))
			m.set_shader_parameter(&"c_hot", Color(1.0, 0.88, 0.66))
		_mats[kind] = m
	var mi := Geo.make(parent, _strip, StringName("ShotTail_" + kind), at, Basis.from_scale(Vector3.ONE * 0.01))
	mi.material_override = _mats[kind]
	mi.set_instance_shader_parameter(&"seed", randf())
	return mi


## 탄(flight)을 따라가는 꼬리와, 있으면 도는 돌. 탄이 사라지면 꼬리가 표적 쪽으로 빨려 들며 없어진다.
static func _follow(parent: Node, flight: MeshInstance3D, seconds: float, kind: String, length: float, width: float, stone: Node3D = null) -> void:
	var tail := _tail(parent, kind, flight.global_position)
	var path: WeakRef = weakref(flight)
	var rock: WeakRef = weakref(stone)
	var pull := -0.6 if stone != null else 0.8   # 돌은 꼬리 앞에 보인다
	var start := flight.global_position
	var last := [flight.global_transform]
	var step := func(now: float) -> void:
		var f := path.get_ref() as Node3D
		if f != null and now < seconds:
			last[0] = f.global_transform
		var xf: Transform3D = last[0]
		var axes := xf.basis.orthonormalized()
		var gone := clampf((now - seconds) / 0.12, 0.0, 1.0)
		var size := minf(length, start.distance_to(xf.origin) + 0.2) * (1.0 - gone)
		tail.global_transform = Transform3D(axes.scaled_local(Vector3(maxf(size, 0.01), width, 1.0)), xf.origin + Geo.view(tail).z * pull)
		tail.set_instance_shader_parameter(&"now", now)
		tail.set_instance_shader_parameter(&"fade", 1.0 - gone)
		var r := rock.get_ref() as Node3D
		if r != null:
			place(r, xf.origin, now * 13.0, STONE)
	step.call(0.0)
	var tw := tail.create_tween()
	tw.tween_method(step, 0.0, seconds + 0.12, seconds + 0.12)
	tw.tween_callback(tail.queue_free)


static func aimed(parent: Node, flight: MeshInstance3D, seconds: float) -> void:
	_follow(parent, flight, seconds, "aimed", 5.6, 1.1)
	var x := flight.global_basis.x.normalized()
	PIERCE._ring(parent, flight.global_position + x * 0.4 + Geo.view(parent).z * 0.6, x, 2.5, 0.17)
	SWEEP._sparks(parent, "gold_spark", flight.global_position, x + Y * 0.15, 4, 0.24, Vector2(5.0, 10.0), 24.0, 0.0)


static func aimed_land(parent: Node, target: Node3D, dir: Vector3) -> void:
	var d := Vector3(dir.x, 0.0, dir.z).normalized()
	var at := SWEEP.contact(target, 2.6)
	PIERCE._ring(parent, at + Geo.view(parent).z * 1.6, d, 4.2, 0.25)
	SWEEP._sparks(parent, "gold_spark", at + d * 0.4, d + Y * 0.15, 8, 0.34, Vector2(8.0, 16.0), 18.0, 0.0)
	PRO.flash(parent, at, Color("ffd890"), 1.1, 3.5, 0.02, 0.14)
	SWEEP.react(parent, target, d * 0.45)


static func rock(parent: Node, at: Vector3) -> MeshInstance3D:
	ElementSkills3D._ensure_crystal()
	var mi := Geo.make(parent, ElementSkills3D._rock_mesh, &"StoneBolt", at, Basis.IDENTITY)
	mi.material_override = ElementSkills3D._rock_mat
	mi.set_instance_shader_parameter(&"seed", randf())
	return mi


## 돌 메시는 밑면이 기준점이라 가운데를 at에 맞추고 돌린다.
static func place(mi: Node3D, at: Vector3, spin: float, size: float) -> void:
	var b := (Basis(Vector3(0.5, 0.3, 0.8).normalized(), spin) * Basis(Vector3.RIGHT, 0.7)).scaled(Vector3.ONE * size)
	mi.global_transform = Transform3D(b, at - b * Vector3(0.0, 0.3, 0.0))


static func stone(parent: Node, flight: MeshInstance3D, seconds: float) -> void:
	flight.visible = false
	var ball := rock(parent, flight.global_position)
	_follow(parent, flight, seconds, "stone", 4.6, 2.5, ball)
	ball.create_tween().tween_callback(ball.queue_free).set_delay(seconds)
	PRO.emitter(parent, "quake_dust", flight.global_transform.orthonormalized(), 0.3, 4, 0.5, Vector2(2.4, 3.6), Vector2(0.5, 1.5), 0.0, 60.0, 0.0, 0.0, 1.0).material_override = CUTS._dirt()


static func stone_land(parent: Node, target: Node3D, dir: Vector3) -> void:
	var d := Vector3(dir.x, 0.0, dir.z).normalized()
	var foot := target.global_position
	var at := SWEEP.contact(target, 2.3)
	var cam := Geo.view(parent)
	CRUSH._shock(parent, "knock", at + cam.z * 1.6, 5.0, 0.24, 0.0)
	PRO.chunks(parent, at - d * 0.5, 6, Vector2(0.5, 0.95), Vector2(4.0, 6.5), 0.0, 0.75, at.y - foot.y - 0.1)
	PRO.emitter(parent, "rock", Transform3D(PRO._dir_basis(Y.cross(d), Y - d * 0.3), at), 0.3, 20, 0.65, Vector2(0.2, 0.45), Vector2(4.0, 8.5), 20.0, 60.0, 0.0, 0.0, 1.0)
	var puff: GPUParticles3D = PRO.emitter(parent, "quake_dust", Transform3D(Basis.IDENTITY, at - Y * 0.7 + cam.z * 1.0), 0.4, 9, 0.9, Vector2(4.5, 7.0), Vector2(0.6, 1.6), 0.0, 60.0, 0.0, 0.0, 1.0, Vector2(2.0, 4.5), 5.0)
	puff.material_override = CUTS._dirt()
	PRO.flash(parent, at, Color("ffcf90"), 1.3, 4.0, 0.02, 0.16)
	SWEEP.react(parent, target, d * 0.7)


## 물탄(w_bolt, 2026-12-26): 물덩이는 화염구의 덩어리를 물색으로 다시 쓰고(skill_fireball.gd) 뒤로 물줄기가 흐른다. 맞으면 기울어진 물 왕관과 물방울, 젖은 땅.
static func water(parent: Node, flight: MeshInstance3D, seconds: float) -> void:
	_follow(parent, flight, seconds, "water", 4.4, 1.5)
	FIREBALL.fly(parent, flight, seconds, true)


static func water_land(parent: Node, target: Node3D, dir: Vector3) -> void:
	var d := Vector3(dir.x, 0.0, dir.z).normalized()
	var foot := target.global_position
	var at := SWEEP.contact(target, 2.5)
	if not _mats.has("splash"):
		var m := ShaderMaterial.new()
		m.shader = CRUSH.SHOCK
		m.render_priority = 12
		m.set_shader_parameter(&"streak", SWEEP.STREAK)
		m.set_shader_parameter(&"ring_width", 0.0)   # 고리가 있으면 조준경처럼 보인다
		m.set_shader_parameter(&"second", 0.0)
		m.set_shader_parameter(&"rays", 1.4)
		m.set_shader_parameter(&"c_body", Color(0.1, 0.6, 1.0))
		m.set_shader_parameter(&"c_hot", Color(0.86, 0.98, 1.0))
		_mats["splash"] = m
		var c := ShaderMaterial.new()   # 둔기의 바람 테를 물색으로: 바깥이 두꺼운 흰 거품인 물 왕관
		c.shader = CRUSH.WAVE
		c.render_priority = 11
		c.set_shader_parameter(&"streak", SWEEP.STREAK)
		c.set_shader_parameter(&"c_dark", Color(0.02, 0.1, 0.36))
		c.set_shader_parameter(&"c_dust", Color(0.14, 0.58, 1.0))
		c.set_shader_parameter(&"c_hot", Color(0.9, 1.0, 1.0))
		_mats["crown"] = c
	var cam := Geo.view(parent)
	THRUST._star(parent, "splash", at, d, 4.4, 0.18, _mats["splash"])
	var crown := Geo.make(parent, SWEEP._band(350.0), &"WaterCrown", at, Basis.from_scale(Vector3.ONE * 0.1))
	crown.material_override = _mats["crown"]
	crown.set_instance_shader_parameter(&"seed", randf())
	var tilt := Basis(Y.cross(d), 0.45) * Basis(d.cross(Y), Y, d)   # 날아온 쪽 반대로 기운 그릇
	var tw := crown.create_tween()
	tw.tween_method(func(t: float) -> void:
		var r := lerpf(0.9, 2.7, 1.0 - pow(1.0 - t, 2.6))
		crown.global_transform = Transform3D(tilt.scaled_local(Vector3(r, r * -5.0, r)), at - Y * (0.2 + 0.9 * t * t) + cam.z * 4.2)
		crown.set_instance_shader_parameter(&"t", t), 0.0, 1.0, 0.42)
	tw.tween_callback(crown.queue_free)
	PRO.emitter(parent, "spray_drop", Transform3D(PRO._dir_basis(Y.cross(d), d * 0.6 + Y), at + cam.z * 3.0), 0.5, 24, 0.6, Vector2(0.22, 0.45), Vector2(5.0, 10.0), 24.0, 55.0, 0.0, 0.0, 1.0).material_override = SWEEP._tuned("spray_drop", {&"edge_soft": 0.8, &"streak": 1.0}, 12)
	PRO.ground(parent, "scorch", foot + d * 0.6 + Y * 0.1, Basis(Y, randf() * TAU).scaled(Vector3.ONE * 3.6), 1.5, 0.12, 0.0, 0.05, Color(0.05, 0.1, 0.17, 0.6), Color.BLACK, Color.BLACK)
	PRO.flash(parent, at, Color("8fd4ff"), 1.2, 4.0, 0.02, 0.16)
	SWEEP.react(parent, target, d * 0.6)


## 새 셰이더 없이 이미 있는 것에 색만 바꾼 재질
static func material(kind: String) -> ShaderMaterial:
	if _mats.has(kind):
		return _mats[kind]
	var m := ShaderMaterial.new()
	m.shader = {"lance": THRUST.THRUST, "scald": CRUSH.SHOCK}.get(kind, SWEEP.SLASH)
	m.set_shader_parameter(&"streak", SWEEP.STREAK)
	m.render_priority = 12
	THRUST._paint(m, FLAME if kind in ["lance", "scald"] else GALE)
	match kind:
		"scald":   # 등 뒤로 뻗는 뾰족한 불꽃 별
			m.set_shader_parameter(&"jet", 1.0)
			m.set_shader_parameter(&"second", 0.0)
			m.set_shader_parameter(&"ring_width", 0.0)
		"gale":   # 날아가는 바람 칼날
			m.set_shader_parameter(&"width", 0.6)
			m.set_shader_parameter(&"cover", 0.5)
			m.set_shader_parameter(&"core", 0.8)
		"swirl":
			m.set_shader_parameter(&"wisp", true)
			m.set_shader_parameter(&"cover", 0.3)
			m.set_shader_parameter(&"energy", 1.6)
	_mats[kind] = m
	return m


## 전격탄(l_bolt, 2026-12-26): 지직거리는 작은 전기 구슬 하나가 날아간다. 재료는 라이트닝 체인의 번개 칸을 작게 쓴다.
## 체인은 시전자와 적들을 한순간에 잇는 굵은 줄기, 전격탄은 잇지 않고 날아가는 점과 짧은 꼬리다.
static func _spark_batch(parent: Node, at: Vector3, cap: int) -> MultiMeshInstance3D:
	var batch := CHAIN.Batch.new(CHAIN.Kit.material(false), cap, AABB(at - Vector3.ONE * 30.0, Vector3.ONE * 60.0))
	batch.name = &"SparkBolt"
	parent.add_child(batch)
	batch.top_level = true
	batch.global_transform = Transform3D.IDENTITY
	batch.add_to_group(&"skill_vfx_3d")
	return batch


static func bolt(parent: Node, flight: MeshInstance3D, seconds: float) -> void:
	flight.visible = false
	var start := flight.global_position
	var batch := _spark_batch(parent, start, 12)
	var light := OmniLight3D.new()
	light.light_color = Color("a9a2ff")
	light.light_energy = 1.6
	light.omni_range = 5.0
	batch.add_child(light)
	var path: WeakRef = weakref(flight)
	var s := randf() * 90.0
	var rnd := CHAIN.Kit.rnd
	var step := func(now: float) -> void:
		var f := path.get_ref() as Node3D
		if f == null:
			return
		var view := Geo.view(batch)
		var at := f.global_position + view.z * 1.6
		var x := f.global_basis.x.normalized()
		x -= view.z * x.dot(view.z)
		var flat := minf(x.length() * 1.4, 1.0)   # 화면 깊이 쪽으로 날면 꼬리가 짧아 보여야 한다
		x = x.normalized()
		var side := view.z.cross(x)
		var roll := floorf(now / CHAIN.STRIKE)
		light.global_position = f.global_position
		var length := minf(4.2, start.distance_to(f.global_position) + 0.3) * flat
		for k in 2:   # 머리로 이어지는 짧은 번개 꼬리
			var seed_v: float = rnd.call(s + k * 3.0, roll)
			batch.put(at - x * length, x * length / 0.94, side * [1.9, 1.4][k], view.z, Color(0.0, seed_v, 0.8, float(seed_v > 0.5)), Color(4.0 + floorf(rnd.call(s + 5.0 + k, roll) * 15.99), [0.85, 0.45][k], 1.08, 1.0))
		batch.card(at, view, 3.0, TAU * rnd.call(s, roll), 20.0 + floorf(8.0 * rnd.call(s + 9.0, roll)), 0.8, 1.0, rnd.call(s, 1.0), 0.6)
		batch.card(at, view, 2.3, 0.0, CHAIN.FLASH, 1.0, 1.0, rnd.call(s, roll), 0.9)
		batch.flush()
	step.call(0.0)
	var tw := batch.create_tween()
	tw.tween_method(step, 0.0, seconds, seconds)
	tw.tween_callback(batch.queue_free)


static func bolt_land(parent: Node, target: Node3D, dir: Vector3) -> void:
	var d := Vector3(dir.x, 0.0, dir.z).normalized()
	var at := SWEEP.contact(target, 2.5)
	var batch := _spark_batch(parent, at, 6)
	var s := randf() * 90.0
	var tw := batch.create_tween()
	tw.tween_method(func(t: float) -> void:
		var view := Geo.view(batch)
		var p := at + view.z * 3.0
		var roll := floorf(t / CHAIN.STRIKE)
		if t < 0.09:
			batch.card(p, view, lerpf(3.0, 2.0, t / 0.09), 0.0, CHAIN.FLASH, 1.0 - t * 5.0, 1.0 - t * 7.0, CHAIN.Kit.rnd(s, 2.0), 0.8)
		if t < 0.24:
			batch.card(p, view, lerpf(4.4, 3.6, t / 0.24), TAU * CHAIN.Kit.rnd(s, roll), 20.0 + floorf(8.0 * CHAIN.Kit.rnd(s + 2.0, roll)), 0.85 * exp(-t / 0.12), 1.0 - smoothstep(0.14, 0.24, t), CHAIN.Kit.rnd(s, 1.0), 0.5, t / 0.02 + 0.3)
		if t > 0.05:   # 몸에 잠깐 남는 전기
			batch.card(p - view.y * 0.4, view, 4.2, 0.0, 28.0 + floorf(8.0 * CHAIN.Kit.rnd(s + 5.0, roll)), 0.36 * exp(-t / 0.2), 1.0 - smoothstep(0.24, 0.4, t), CHAIN.Kit.rnd(s, 3.0), 0.5)
		batch.flush(), 0.0, 0.45, 0.45)
	tw.tween_callback(batch.queue_free)
	SWEEP._sparks(parent, "steel_spark", at, Y + d * 0.4, 9, 0.35, Vector2(6.0, 12.0), 70.0, 0.0)
	PRO.flash(parent, at, Color("b4a8ff"), 0.9, 4.0, 0.02, 0.18)
	SWEEP.react(parent, target, d * 0.4)


## 바람 칼날(a_blade, 2026-12-26): 초록빛 초승달 세 겹이 포개져 구르며 날아간다. 칼로 벤 그림은 적 자리에서 나고 푸르거나 붉은데, 이것은 날아오고 바람결을 끈다.
static func blade(parent: Node, flight: MeshInstance3D, seconds: float) -> void:
	flight.visible = false
	_follow(parent, flight, seconds, "wind", 4.6, 2.2)
	var arcs: Array[MeshInstance3D] = []
	for k in 3:
		var arc := Geo.make(parent, SWEEP._band(150.0), &"WindBlade", flight.global_position, Basis.from_scale(Vector3.ONE * 0.01))
		arc.material_override = material("gale")
		arc.set_instance_shader_parameter(&"seed", randf())
		arc.set_instance_shader_parameter(&"front", 1.3)
		arc.set_instance_shader_parameter(&"trail", 2.2)
		arcs.append(arc)
	var path: WeakRef = weakref(flight)
	var start := flight.global_position
	var step := func(now: float) -> void:
		var f := path.get_ref() as Node3D
		if f == null:
			return
		var cam := Geo.view(arcs[0])
		var x := f.global_basis.x.normalized()
		var mid := (x - cam.z * x.dot(cam.z)).normalized()
		var travel := mid.cross(cam.z).rotated(mid, 0.5 + 0.5 * sin(now * 14.0))
		var gone := start.distance_to(f.global_position)
		for k in 3:
			var size: float = [2.7, 2.1, 1.5][k] * smoothstep(-0.02, 0.08, now)
			arcs[k].global_transform = Transform3D(Basis(travel, mid.cross(travel), mid).scaled(Vector3.ONE * maxf(size, 0.01)), f.global_position - mid * (size * 0.8 + minf(gone * 0.4, 0.95 * k)) + cam.z * 2.0)
			arcs[k].set_instance_shader_parameter(&"heat", 1.0 - 0.3 * k)
			arcs[k].set_instance_shader_parameter(&"erode", 0.1 + 0.12 * k)
	step.call(0.0)
	var tw := arcs[0].create_tween()
	tw.tween_method(step, 0.0, seconds, seconds)
	tw.tween_callback(func() -> void:
		for a in arcs:
			if is_instance_valid(a):
				a.queue_free())


static func blade_land(parent: Node, target: Node3D, dir: Vector3) -> void:
	var d := Vector3(dir.x, 0.0, dir.z).normalized()
	var at := SWEEP.contact(target, 2.5)
	var cam := Geo.view(parent)
	var mid := (cam.x * d.dot(cam.x) + cam.y * d.dot(cam.y)).normalized()
	# 칼날은 멈추지 않고 몸을 지나 빠져나가며 풀린다
	var pass_by := Geo.make(parent, SWEEP._band(150.0), &"WindBladeOut", at, Basis.from_scale(Vector3.ONE * 0.01))
	pass_by.material_override = material("gale")
	pass_by.set_instance_shader_parameter(&"seed", randf())
	pass_by.set_instance_shader_parameter(&"front", 1.3)
	pass_by.set_instance_shader_parameter(&"trail", 2.2)
	var travel := mid.cross(cam.z).rotated(mid, 0.5)
	var tw := pass_by.create_tween()
	tw.tween_method(func(t: float) -> void:
		var size := lerpf(2.7, 3.6, t)
		pass_by.global_transform = Transform3D(Basis(travel, mid.cross(travel), mid).scaled(Vector3.ONE * size), at + mid * (3.2 * (1.0 - pow(1.0 - t, 2.0)) - size * 0.8) + cam.z * 4.2)
		pass_by.set_instance_shader_parameter(&"heat", 1.0 - smoothstep(0.2, 0.8, t))
		pass_by.set_instance_shader_parameter(&"erode", smoothstep(0.25, 1.0, t)), 0.0, 1.0, 0.28)
	tw.tween_callback(pass_by.queue_free)
	for k in 2:   # 몸을 감아 도는 바람결
		var ring := Geo.make(parent, SWEEP._band(300.0), &"WindSwirl", at, Basis.from_scale(Vector3.ONE * 0.01))
		ring.material_override = material("swirl")
		ring.set_instance_shader_parameter(&"seed", randf())
		ring.set_instance_shader_parameter(&"trail", 1.1)
		var lean := Basis(cam.x, [0.35, -0.3][k]) * Basis(Y, randf() * TAU)
		var spin := ring.create_tween()
		spin.tween_method(func(t: float) -> void:
			var out := 1.0 - pow(1.0 - t, 2.0)
			ring.global_transform = Transform3D((lean * Basis(Y, 2.4 * out)).scaled(Vector3.ONE * lerpf(1.4, 3.0 - 0.5 * k, out)), at + Y * (0.7 * k - 0.5 + out) + cam.z * 3.0)
			ring.set_instance_shader_parameter(&"front", 0.35 + 0.95 * out)
			ring.set_instance_shader_parameter(&"erode", smoothstep(0.35, 1.0, t)), 0.0, 1.0, 0.42)
		spin.tween_callback(ring.queue_free)
	PRO.emitter(parent, "leaf", Transform3D(PRO._dir_basis(Y.cross(d), d + Y * 0.6), at), 0.4, 7, 0.6, Vector2(0.18, 0.32), Vector2(4.0, 8.0), 5.0, 45.0, 0.0, 0.0, 1.0)
	PRO.flash(parent, at, Color("9ff0d8"), 1.0, 4.0, 0.02, 0.16)
	SWEEP.react(parent, target, d * 0.5)


## 화염창(f_lance, 2026-12-26): 쏘는 순간 꽂히는 곧고 긴 불의 창. 화염구는 둥근 덩어리가 날아와 퍼지지만 창은 퍼지지 않고 등 뒤로 뚫고 나간다.
static func lance(parent: Node, from: Vector3, to: Vector3) -> void:
	var way := to - from
	var length := way.length()
	if length < 0.1:
		return
	way /= length
	THRUST._spear(parent, "lance", from, way, length + 4.0, 1.6, 0.0, 0.035, 0.07, 0.28, material("lance"))
	THRUST._star(parent, "scald", from - way * 0.2, way, 2.6, 0.16, material("scald"))
	# 지나간 자리에서 떨어지는 불씨
	var along := Basis(way, Y, way.cross(Y).normalized()).orthonormalized()
	PRO.emitter(parent, "ember", Transform3D(along, from + way * length * 0.55 + Geo.view(parent).z * 2.0), Vector3(length * 0.42, 0.15, 0.15), 16, 0.6, Vector2(0.14, 0.26), Vector2(0.3, 1.6), 3.0, 60.0, 0.0, 0.03, 1.0).material_override = SWEEP._tuned("ember", {&"edge_soft": 0.9, &"c_mid": Color("ff9a30"), &"c_high": Color("ffc860")}, 22)


static func lance_land(parent: Node, target: Node3D, dir: Vector3) -> void:
	var d := Vector3(dir.x, 0.0, dir.z).normalized()
	var at := SWEEP.contact(target, 2.7)
	var cam := Geo.view(parent)
	THRUST._star(parent, "scald", at, d, 3.6, 0.2, material("scald"))
	for k in 3:   # 등 뒤로 뿜는 불줄기 셋
		var way := d.rotated(cam.z, 0.3 * (k - 1))
		THRUST._spear(parent, "lance", at + way * 0.4 + cam.z * 2.0, way, [2.2, 3.6, 2.2][k], [0.6, 1.0, 0.6][k], 0.02 + 0.015 * absi(k - 1), 0.05, 0.03, 0.2, material("lance"))
	SWEEP._sparks(parent, "gold_spark", at + d * 0.5, d + Y * 0.15, 11, 0.38, Vector2(9.0, 19.0), 16.0, 0.0)
	PRO.ground(parent, "scorch", target.global_position + d * 1.6 + Y * 0.1, Basis(Y.cross(d) * 1.5, Y, d * 4.6), 1.4, 0.08, 0.3, 0.03, Color(0.12, 0.07, 0.04, 0.65))
	PRO.flash(parent, at, Color("ff9a48"), 0.9, 4.0, 0.03, 0.2)
	SWEEP.react(parent, target, d * 0.7)


## 낙석(e_rockfall, 2026-12-26). 무게는 돌과 땅이 맡고 먼지는 발목 높이로만 깐다: 옛것은 3~5m로 솟은 먼지가 용병을 0.4초 가렸다.
## 흐름: 판정 원과 짙어지는 그림자 → 돌이 빨라지며 떨어짐 → 땅이 갈라지고 납작한 충격, 돌이 잠깐 박혔다 깨짐 → 낮은 먼지 고리.
static func rockfall(parent: Node, center: Vector3, r: float, delay: float) -> void:
	var cam := Geo.view(parent)
	var size := r * 1.3
	var ring := Geo.make(parent, CRUSH.ground_mesh(), &"RockfallRing", center + Y * 0.13, Basis.from_scale(Vector3(r, 1.0, r)))
	ring.material_override = ROUND._material("ground")
	ring.set_instance_shader_parameter(&"reach", r)
	ring.set_instance_shader_parameter(&"head", -1.0)
	var fade := ring.create_tween()
	fade.tween_method(func(now: float) -> void: ring.set_instance_shader_parameter(&"tele", smoothstep(0.0, 0.08, now) * (1.0 - smoothstep(delay, delay + 0.15, now))), 0.0, delay + 0.15, delay + 0.15)
	fade.tween_callback(ring.queue_free)
	PRO.ground(parent, "scorch", center + Y * 0.05, Basis.from_scale(Vector3.ONE * size * 1.9), delay + 0.1, delay, 0.0, 0.0,
			Color(0.02, 0.015, 0.01, 0.65), Color.BLACK, Color.BLACK)
	PRO.ground(parent, "crack", center + Y * 0.16, Basis.from_scale(Vector3.ONE * r * 2.1), 1.3, 0.05, 0.22, delay,
			Color(0.06, 0.04, 0.02, 0.9), Color("a8561c"), Color("e0a468"))
	# 떨어지는 돌과 뒤로 곧게 끌리는 흙바람
	var foot := center + Y * size * 0.32 + cam.z * 5.0
	var top := foot + Y * 13.0 - cam.x * 2.5
	var way := (foot - top).normalized()
	var ball := rock(parent, top)
	var tail := _tail(parent, "stone", top)
	var axes := Basis(way, cam.z.cross(way).normalized(), cam.z)
	var fall := ball.create_tween()
	fall.tween_method(func(now: float) -> void:
		var p := minf(now / delay, 1.0)
		var at := top.lerp(foot, p * p)
		place(ball, at, now * 7.0, size)
		tail.global_transform = Transform3D(axes.scaled_local(Vector3(maxf(top.distance_to(at) * 0.9, 0.01), size * 1.3, 1.0)), at - cam.z * 0.4)
		tail.set_instance_shader_parameter(&"now", now)
		tail.set_instance_shader_parameter(&"fade", 0.8 * (1.0 - smoothstep(delay, delay + 0.08, now))), 0.0, delay + 0.08, delay + 0.08)
	fall.tween_callback(tail.queue_free)
	fall.tween_callback(ball.queue_free)
	CRUSH._shock(parent, "shock", center + Y * 0.7 + cam.z * 4.2, r * 2.9, 0.26, delay - 0.01)
	# 깨진 큰 조각은 낮게 옆으로, 부스러기만 위로 튄다
	PRO.chunks(parent, center + Y * 0.5, 6, Vector2(0.9, 1.5), Vector2(4.2, 6.0), delay + 0.05, 0.6, 0.4)
	PRO.emitter(parent, "rock", Transform3D(Basis.IDENTITY, center + Y * 0.4 + cam.z * 3.5), r * 0.3, 26, 0.65, Vector2(0.2, 0.45), Vector2(6.0, 11.0), 24.0, 50.0, 0.0, delay, 1.0)
	PRO.emitter(parent, "quake_dust", Transform3D(Basis.IDENTITY, center + Y * 0.25), [r * 0.55, r * 0.3], 16, 0.65, Vector2(3.6, 5.4), Vector2(0.1, 0.4), 0.0, 20.0, 0.0, delay, 1.0, Vector2(6.0, 9.0), 8.0).material_override = CUTS._dirt()
	PRO.flash(parent, center + Y * 1.2, Color("ffcf90"), 1.2, r * 1.8, 0.02, 0.16, delay - 0.03)


static func warm(parent: Node, at: Vector3, target: Node3D) -> void:
	for kind in ["arrow", "earth", "water", "lightning", "wind"]:
		var flight := ElementSkills3D.FX.Projectile.fly(parent, at, at + Vector3(3.0, 0.5, 0.0), 0.3, kind)
		if kind == "arrow":
			aimed(parent, flight, 0.3)
		elif kind == "water":
			water(parent, flight, 0.3)
		elif kind == "lightning":
			bolt(parent, flight, 0.3)
		elif kind == "wind":
			blade(parent, flight, 0.3)
		else:
			stone(parent, flight, 0.3)
	rockfall(parent, at, 2.5, 0.35)
	aimed_land(parent, target, Vector3.RIGHT)
	stone_land(parent, target, Vector3.RIGHT)
	water_land(parent, target, Vector3.RIGHT)
	bolt_land(parent, target, Vector3.RIGHT)
	blade_land(parent, target, Vector3.RIGHT)
	lance(parent, at + Y, at + Vector3(6.0, 1.0, 0.0))
	lance_land(parent, target, Vector3.RIGHT)
