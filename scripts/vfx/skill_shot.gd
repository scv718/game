extends RefCounted
## 조준 사격(bow_aimed), 저격(bow_snipe), 돌 탄환(e_bolt), 낙석(e_rockfall), 물탄(w_bolt), 물보라(w_spray), 전격탄(l_bolt), 바람 칼날(a_blade), 돌풍(a_gust), 화염창(f_lance) 전용 그림(2026-12-25~26). 날아가는 길과 닿는 시점은 Projectile.fly 그대로이고 여기는 보이는 것만 맡는다.
## 조준 사격: 쇠뇌 끝에 빛살이 조여듦(skill_gather.gd) → 작은 발사 고리 → 바늘 같은 금빛 꼬리 → 꿰뚫린 고리와 뒤로 튀는 불티.
## 돌 탄환: 돌 조각이 지팡이 끝에 뭉침(skill_gather.gd) → 흙먼지를 끌며 도는 돌덩이 → 흰 충격과 함께 깨져 튀는 돌 → 흙먼지.
## 결정과 비교: D:/game-art/hero-skills-20261224/NEXT2.md, NEXT5.md, NEXT6.md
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
const WIND_FRONT := preload("res://shaders/skill_gust.gdshader")
const DART := preload("res://shaders/skill_dart.gdshader")
const Y := Vector3.UP
const STONE := 1.9   # 돌덩이 지름(m)
const GALE := [Color(0.02, 0.22, 0.2), Color(0.3, 0.95, 0.72), Color(0.93, 1.0, 0.96)]
const FLAME := [Color(0.42, 0.05, 0.01), Color(1.0, 0.36, 0.05), Color(1.0, 0.93, 0.62)]
const WATER := [Color(0.02, 0.12, 0.4), Color(0.12, 0.55, 1.0), Color(0.82, 0.98, 1.0)]
const KILL := [Color(0.3, 0.02, 0.02), Color(1.0, 0.27, 0.1), Color(1.0, 0.95, 0.82)]
static var _mats := {}
static var _strip: QuadMesh
static var _gust_mesh: ArrayMesh


static func is_aimed(def: Dictionary) -> bool:
	return def.get("fx") == "aimed" and not ElementSkills3D.PRO.legacy


## 저격은 표의 hit 이름으로 알아본다(skill_playback.gd도 같다)
static func is_snipe(def: Dictionary) -> bool:
	return def.get("hit") == "critical_burst" and def.get("arrows", false) and not ElementSkills3D.PRO.legacy


static func is_spray(def: Dictionary) -> bool:
	return def.get("vfx") == "water_spray" and not ElementSkills3D.PRO.legacy


static func is_gust(def: Dictionary) -> bool:
	return def.get("vfx") == "wind_gust" and not ElementSkills3D.PRO.legacy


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
			THRUST._paint(m, WATER)
		if kind == "wind":
			THRUST._paint(m, GALE)
		if kind == "snipe":
			THRUST._paint(m, KILL)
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


## 저격(bow_snipe, 2026-12-26). 조준 사격은 짧은 금빛 바늘, 관통 화살은 끝까지 이어지는 금빛 줄이다. 저격만 표적에 조준 표시가 있고 탄도가 붉다.
## 흐름: 쏘는 순간 조준 표시가 표적에 뜸 → 탄이 공기 고리를 터뜨리며 날아가는 동안 조여듦 → 닿는 순간 다 닫히며 등 뒤로 터짐.
static func snipe(parent: Node, flight: MeshInstance3D, target: Node3D, seconds: float) -> void:
	_follow(parent, flight, seconds, "snipe", 9.0, 1.9)
	var cam := Geo.view(parent)
	var from := flight.global_position
	var way := SWEEP.contact(target, 2.85) - from
	var x := way.normalized()
	PIERCE._ring(parent, from + x * 0.5 + cam.z * 0.6, x, 4.4, 0.22, material("bore"))
	for k in 3:
		var f: float = [0.3, 0.56, 0.8][k]
		PIERCE._ring(parent, from + way * f + cam.z * PIERCE.PULL, x, 3.0 + 0.5 * k, 0.24, material("bore"), seconds * f)
	SWEEP._sparks(parent, "gold_spark", from, x + Y * 0.15, 9, 0.3, Vector2(7.0, 15.0), 24.0, 0.0)
	PRO.flash(parent, from, Color("ff9a60"), 1.5, 5.0, 0.02, 0.16)
	# 닿는 순간 발사점부터 등 뒤까지 붉은 줄이 한 번에 켜진다
	THRUST._spear(parent, "kill", from, x, way.length() + 6.5, 2.4, maxf(seconds - 0.03, 0.0), 0.04, 0.07, 0.34, material("pin"))
	_sight(parent, target, seconds)


## 조여드는 조준 표시: 고리 하나와 안쪽을 겨눈 바늘 넷. 표적을 따라간다.
static func _sight(parent: Node, target: Node3D, seconds: float) -> void:
	var at := SWEEP.contact(target, 2.7)
	if CRUSH._quad == null:
		CRUSH._quad = QuadMesh.new()
	var ring := Geo.make(parent, CRUSH._quad, &"SnipeSight", at, Basis.from_scale(Vector3.ONE * 7.0))
	ring.material_override = material("sight")
	var pins: Array[MeshInstance3D] = []
	for k in 4:
		var pin := Geo.make(parent, THRUST.strip(), &"SnipePin", at, Basis.from_scale(Vector3.ONE * 0.01))
		pin.material_override = material("pin")
		pin.set_instance_shader_parameter(&"front", 1.0)
		pins.append(pin)
	var ref: WeakRef = weakref(target)
	var last := [at]
	var step := func(p: float) -> void:
		var e := ref.get_ref() as Node3D
		if e != null and e.is_inside_tree():
			last[0] = SWEEP.contact(e, 2.7)
		var view := Geo.view(ring)
		var mid: Vector3 = last[0] + view.z * PIERCE.PULL
		ring.global_position = mid
		ring.set_instance_shader_parameter(&"t", lerpf(0.4, 0.06, p * p))
		for k in 4:
			var a := PI * 0.25 + PI * 0.5 * k + 0.9 * (1.0 - p) * (1.0 - p)
			var out := view.x * cos(a) + view.y * sin(a)
			pins[k].global_transform = Transform3D(Basis(-out * 2.0, view.z.cross(-out) * 0.85, view.z), mid + out * lerpf(4.8, 2.3, p * p))
	step.call(0.0)
	var tw := ring.create_tween()
	tw.tween_method(step, 0.0, 1.0, seconds)
	tw.tween_callback(func() -> void:
		for n: Node in [ring] + pins:
			if is_instance_valid(n):
				n.queue_free())


static func snipe_land(parent: Node, target: Node3D, dir: Vector3) -> void:
	var d := Vector3(dir.x, 0.0, dir.z).normalized()
	var at := SWEEP.contact(target, 2.7)
	var cam := Geo.view(parent)
	PIERCE._ring(parent, at + cam.z * PIERCE.PULL, d, 7.4, 0.32, material("bore"))
	THRUST._star(parent, "gore", at, d, 6.4, 0.24, material("gore"))
	for s: float in [-1.0, 1.0]:   # 등 뒤로 터져 나가는 살(가운데 굵은 줄은 snipe가 긋는다)
		var way := d.rotated(cam.z, 0.42 * s)
		THRUST._spear(parent, "kill", at + way * 0.5, way, 4.6, 1.3, 0.012, 0.05, 0.05, 0.26, material("pin"))
	SWEEP._sparks(parent, "gold_spark", at + d * 0.6, d + Y * 0.12, 16, 0.42, Vector2(10.0, 22.0), 17.0, 0.0)
	PRO.emitter(parent, "quake_dust", Transform3D(PRO._dir_basis(Y.cross(d), d + Y * 0.1), target.global_position + d * 0.8 + Y * 0.3), 0.4, 6, 0.7, Vector2(2.4, 3.8), Vector2(4.0, 9.0), 0.0, 16.0, 0.0, 0.0, 1.0, Vector2.ZERO, 7.0).material_override = CUTS._dirt()
	PRO.ground(parent, "scorch", target.global_position + d * 2.6 + Y * 0.1, Basis(Y.cross(d) * 1.3, Y, d * 6.0), 1.5, 0.08, 0.3, 0.02, Color(0.1, 0.05, 0.04, 0.7))
	PRO.flash(parent, at, Color("ff8a50"), 1.6, 5.5, 0.03, 0.2)
	SWEEP.react(parent, target, d * 1.2)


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
	var cam := Geo.view(parent)
	THRUST._star(parent, "splash", at, d, 4.4, 0.18, material("splash"))
	var crown := Geo.make(parent, SWEEP._band(350.0), &"WaterCrown", at, Basis.from_scale(Vector3.ONE * 0.1))
	crown.material_override = material("crown")
	crown.set_instance_shader_parameter(&"seed", randf())
	var tilt := Basis(Y.cross(d), 0.45) * Basis(d.cross(Y), Y, d)   # 날아온 쪽 반대로 기운 그릇
	var tw := crown.create_tween()
	tw.tween_method(func(t: float) -> void:
		var r := lerpf(0.9, 2.7, 1.0 - pow(1.0 - t, 2.6))
		crown.global_transform = Transform3D(tilt.scaled_local(Vector3(r, r * -5.0, r)), at - Y * (0.2 + 0.9 * t * t) + cam.z * 4.2)
		crown.set_instance_shader_parameter(&"t", t), 0.0, 1.0, 0.42)
	tw.tween_callback(crown.queue_free)
	PRO.emitter(parent, "spray_drop", Transform3D(PRO._dir_basis(Y.cross(d), d * 0.6 + Y), at + cam.z * 3.0), 0.5, 24, 0.6, Vector2(0.22, 0.45), Vector2(5.0, 10.0), 24.0, 55.0, 0.0, 0.0, 1.0).material_override = _drops()
	PRO.ground(parent, "scorch", foot + d * 0.6 + Y * 0.1, Basis(Y, randf() * TAU).scaled(Vector3.ONE * 3.6), 1.5, 0.12, 0.0, 0.05, Color(0.05, 0.1, 0.17, 0.6), Color.BLACK, Color.BLACK)
	PRO.flash(parent, at, Color("8fd4ff"), 1.2, 4.0, 0.02, 0.16)
	SWEEP.react(parent, target, d * 0.6)


## 새 셰이더 없이 이미 있는 것에 색만 바꾼 재질
static func material(kind: String) -> ShaderMaterial:
	if _mats.has(kind):
		return _mats[kind]
	var m := ShaderMaterial.new()
	if kind == "gust":
		m.shader = WIND_FRONT
		m.set_shader_parameter(&"noise", load(PRO.DIR + "noise_flow.png"))
		m.render_priority = 10
		_mats[kind] = m
		return m
	m.shader = {"lance": THRUST.THRUST, "pin": THRUST.THRUST, "jet": THRUST.THRUST, "wind": THRUST.THRUST, "scald": CRUSH.SHOCK, "splash": CRUSH.SHOCK, "splat": CRUSH.SHOCK, "gore": CRUSH.SHOCK, "bore": CRUSH.SHOCK, "sight": CRUSH.SHOCK,
			"crown": CRUSH.WAVE}.get(kind, SWEEP.SLASH)
	m.set_shader_parameter(&"streak", SWEEP.STREAK)
	m.render_priority = 12
	THRUST._paint(m, {"lance": FLAME, "scald": FLAME, "pin": KILL, "bore": KILL, "sight": KILL, "gore": KILL, "wind": GALE, "splash": WATER, "splat": WATER, "crown": WATER, "jet": WATER}.get(kind, GALE))
	match kind:
		"bore":   # 탄이 뚫고 나간 납작한 공기 고리
			m.set_shader_parameter(&"squash", 0.34)
			m.set_shader_parameter(&"jet", 0.8)
			m.set_shader_parameter(&"second", 0.0)
		"sight":
			m.set_shader_parameter(&"rays", 0.0)
			m.set_shader_parameter(&"second", 0.0)
			m.set_shader_parameter(&"ring_width", 0.55)
		"splash", "splat", "gore":
			m.set_shader_parameter(&"heart", 0.2 if kind == "splat" else 1.0)
			m.set_shader_parameter(&"ring_width", 0.0)   # 고리가 있으면 조준경처럼 보인다
			m.set_shader_parameter(&"second", 0.0)
			m.set_shader_parameter(&"rays", 1.4)
		"crown":   # 물보라 바깥의 흰 거품
			m.render_priority = 11
			m.set_shader_parameter(&"c_dust", WATER[1])
		"jet":
			m.set_shader_parameter(&"blunt", 0.7)
			m.set_shader_parameter(&"c_hot", Color(0.5, 0.86, 1.0))   # 심까지 희면 광선처럼 보인다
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


## 부채꼴로 밀려 나가는 물보라 한 겹. crest만큼 바깥이 들려 파도 머리가 된다.
static func _front(parent: Node, kind: String, origin: Vector3, d: Vector3, reach: float, angle: float, height: float, crest: float, delay: float, seconds: float) -> void:
	var cam := Geo.view(parent)
	var mi := Geo.make(parent, SWEEP._band(angle + 14.0), StringName("Fan_" + kind), origin, Basis.from_scale(Vector3.ONE * 0.1))
	mi.material_override = material(kind)
	mi.set_instance_shader_parameter(&"seed", randf())
	mi.visible = delay <= 0.0
	var tw := mi.create_tween()
	if delay > 0.0:
		tw.tween_interval(delay)
		tw.tween_callback(mi.show)
	var pull := 2.6 if d.dot(cam.z) > -0.4 else -0.5   # 화면 안쪽으로 쏠 때는 시전자 등을 덮지 않는다
	tw.tween_method(func(t: float) -> void:
		var r := reach * lerpf(0.3, 1.03, 1.0 - pow(1.0 - minf(t * 1.5, 1.0), 2.2))
		mi.global_transform = Transform3D(Basis(Y.cross(d) * r, Y * -crest / 0.16, d * r), origin + Y * (height + crest) + cam.z * pull)
		mi.set_instance_shader_parameter(&"t", t)
		mi.set_instance_shader_parameter(&"front", 0.3 + 1.0 * minf(t * 1.8, 1.0))   # 바람결(SLASH) 재질일 때만 쓰인다
		mi.set_instance_shader_parameter(&"trail", 1.2)
		mi.set_instance_shader_parameter(&"erode", smoothstep(0.4, 1.0, t)), 0.0, 1.0, seconds)
	tw.tween_callback(mi.queue_free)


## 물보라(w_spray, 2026-12-26): 물탄은 덩어리 하나가 날아가 솟고, 물보라는 손앞에서 부채꼴로 쏟아져 발밑을 쓸고 간다. 피해는 쏘는 순간이라 물도 곧장 나간다.
static func spray(parent: Node, origin: Vector3, dir: Vector3, reach: float, angle: float) -> void:
	var d := Vector3(dir.x, 0.0, dir.z).normalized()
	var from := origin + d * 0.9 + Y * 1.5
	_front(parent, "crown", origin, d, reach, angle, 0.3, 1.5, 0.0, 0.5)
	_front(parent, "crown", origin, d, reach * 0.72, angle * 0.86, 0.5, 1.1, 0.05, 0.42)
	for k in 5:   # 부챗살로 뻗는 물줄기
		var way := d.rotated(Y, deg_to_rad(angle * 0.42) * (k - 2) / 2.0)
		THRUST._spear(parent, "jet", from + THRUST.behind(parent, d), (way * reach - Y * 0.9).normalized(), reach * [0.8, 0.96, 0.86, 1.0, 0.74][k], [0.9, 1.3, 1.0, 1.2, 0.8][k], 0.012 * absi(k - 2), 0.16, 0.02, 0.24, material("jet"))
	PRO.emitter(parent, "spray_drop", Transform3D(PRO._dir_basis(Y.cross(d), d + Y * 0.25), from), 0.3, 44, 0.5, Vector2(0.2, 0.42), Vector2(reach * 1.0, reach * 2.1), 12.0, angle * 0.42, 0.0, 0.0, 1.0).material_override = _drops()
	for k in 3:
		var way := d.rotated(Y, deg_to_rad(angle * 0.3) * (k - 1))
		PRO.ground(parent, "scorch", origin + way * reach * [0.62, 0.72, 0.6][k] + Y * 0.1, Basis(Y, randf() * TAU).scaled(Vector3.ONE * reach * 0.46), 1.4, 0.15, 0.0, 0.1, Color(0.05, 0.1, 0.17, 0.5), Color.BLACK, Color.BLACK)
	PRO.flash(parent, from + d * reach * 0.4, Color("8fd4ff"), 1.2, reach * 0.7, 0.03, 0.2)


static func _drops() -> ShaderMaterial:
	return SWEEP._tuned("spray_drop", {&"edge_soft": 0.8, &"streak": 1.0}, 12)


static func spray_land(parent: Node, target: Node3D, dir: Vector3) -> void:
	var d := Vector3(dir.x, 0.0, dir.z).normalized()
	var at := SWEEP.contact(target, 1.9)
	THRUST._star(parent, "splash", at, d, 2.8, 0.2, material("splat"))
	PRO.emitter(parent, "spray_drop", Transform3D(PRO._dir_basis(Y.cross(d), d * 0.7 + Y), at + Geo.view(parent).z * 2.0), 0.3, 8, 0.5, Vector2(0.2, 0.36), Vector2(4.0, 8.0), 22.0, 45.0, 0.0, 0.0, 1.0).material_override = _drops()
	SWEEP.react(parent, target, d * 0.5)


## 돌풍. 부채꼴 앞면 한 겹과 꼬리, 잎, 먼지를 한 메시에 담아 같은 시간과 반경으로 보낸다.
## VERTEX.z는 셰이더에서 읽는 부분 번호다.
static func _wind_front() -> ArrayMesh:
	if _gust_mesh:
		return _gust_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var first := 0
	# 먼지 7개, 흐름 5줄, 낮게 말리는 앞면, 잎 18장, 양끝의 소용돌이 2개. 뒤에 그릴수록 더 선명해진다.
	for part in 33:
		var nx := 1
		if part == 12 or part > 30:
			nx = 40
		elif part >= 7 and part < 12:
			nx = 14
		var ny := 18 if part == 12 else 1
		for row in ny + 1:
			for col in nx + 1:
				var uv := Vector2(float(col) / nx, float(row) / ny)
				st.set_uv(uv)
				st.add_vertex(Vector3(uv.x, uv.y, part))
		for row in ny:
			for col in nx:
				var a := first + row * (nx + 1) + col
				var b := a + nx + 1
				for index in [a, a + 1, b, b, a + 1, b + 1]:
					st.add_index(index)
		first += (nx + 1) * (ny + 1)
	_gust_mesh = st.commit()
	_gust_mesh.custom_aabb = AABB(Vector3(-6.0, -1.0, -1.0), Vector3(12.0, 6.0, 12.0))
	return _gust_mesh


static func gust(parent: Node, origin: Vector3, dir: Vector3, reach: float, angle: float) -> void:
	var d := Vector3(dir.x, 0.0, dir.z).normalized()
	if d.is_zero_approx():
		return
	var mi := Geo.make(parent, _wind_front(), &"Fan_gust", origin, Basis(Y.cross(d), Y, d))
	mi.material_override = material("gust")
	mi.set_instance_shader_parameter(&"radius", reach)
	mi.set_instance_shader_parameter(&"half_arc", deg_to_rad(0.5 * angle))
	var tw := mi.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tw.tween_method(func(age: float): mi.set_instance_shader_parameter(&"age", age), 0.0, 1.0, 0.50)
	tw.tween_callback(mi.queue_free)
	PRO.flash(parent, origin + d * reach * 0.4 + Y * 1.5, Color("9ff0d8"), 0.8, reach * 0.7, 0.03, 0.2)


static func gust_land(parent: Node, target: Node3D, dir: Vector3) -> void:
	var d := Vector3(dir.x, 0.0, dir.z).normalized()
	SWEEP._sparks(parent, "steel_spark", SWEEP.contact(target, 2.0), d + Y * 0.2, 4, 0.3, Vector2(6.0, 12.0), 22.0, 0.0)
	SWEEP.react(parent, target, d * 0.6)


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
	snipe(parent, ElementSkills3D.FX.Projectile.fly(parent, at, at + Vector3(3.0, 0.5, 0.0), 0.3, "snipe"), target, 0.3)
	snipe_land(parent, target, Vector3.RIGHT)
	spray(parent, at, Vector3.RIGHT, 9.0, 70.0)
	spray_land(parent, target, Vector3.RIGHT)
	gust(parent, at, Vector3.RIGHT, 7.0, 70.0)
	gust_land(parent, target, Vector3.RIGHT)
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
