extends RefCounted

## 레전더리 네 명의 새 기술 그림. 판정과 시간은 legendary_kits_3d·legendary_fields_3d가 정하고 여기서는 보이기만 한다.
const Geo := preload("res://scripts/vfx/skill_geometry.gd")
const Contact := preload("res://scripts/vfx/skill_contact.gd")
const Blade := preload("res://scripts/vfx/skill_blade.gd")
const Projectile := preload("res://scripts/vfx/skill_projectile.gd")
const Standard := preload("res://scripts/vfx/skill_iron_standard.gd")
const Echo := preload("res://scripts/vfx/skill_shadow_decoy.gd")
const KITS := preload("res://scripts/vfx/skill_pro_kits.gd")   # 8묶음 새 그림(PRO.legacy면 안 씀)
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
const O := Vector3.ZERO
const GOLD := Color("ffad32")
const HOT := Color("fffee3")
const RED := Color("c2303c")
const WINE := Color("5a1430")
const PURPLE := Color("9752f5")
const GLINT := Color("d9c4ff")
const NIGHT := Color("28164c")
const VIOLET := Color("977aff")
const SILVER := Color("dfe9ff")

static var _meshes := {}


static func _mesh(key: String) -> ArrayMesh:
	if not _meshes.has(key):
		var g := Geo.new()
		match key:
			"chevrons": _chevrons(g)
			"pulse": _pulse(g, WINE, RED)
			"knot_ring": _pulse(g, NIGHT, VIOLET)
			"streak": _streak(g)
			"fangs": _fangs(g)
			"turned": _turned(g)
			"surveyed": _surveyed(g)
			"feather": _feather(g)
			"survey_ring": _survey_ring(g)
			"needle": _needle(g)
			"thread": _thread(g)
			"crescent": _crescent(g)
			"coil": _coil(g)
			"burst": _burst(g)
		_meshes[key] = g.bake()
	return _meshes[key]


static func _over(node: Node3D, height: float, clearance := 3.0) -> Vector3:
	var cb := Geo.view(node)
	return node.global_position + cb.y * height + cb.z * clearance


# --- 하르나: 진홍 꺾쇠와 금빛 ---

static func _chevrons(g: Geo) -> void:
	for i in 3:
		g.motion(-0.04 + i * 0.10, 0.80, Y * 1.5)
		for s: float in [-1.0, 1.0]:
			var top := Y * (1.1 + i * 1.35)
			var end := top + X * s * 2.2 - Y * 1.35
			g.shard(end, top + X * s * -0.12, Y * 0.44, WINE, RED, 0.7)
			g.shard(end + Y * 0.12, top + Y * 0.10, Y * 0.17, GOLD, HOT, 0.75)


static func _pulse(g: Geo, edge: Color, body: Color) -> void:
	for i in 4:
		var start := TAU * i / 4.0 + 0.12
		g.arc(1.0, 0.16, start, TAU / 4.0 - 0.24, edge, body, 0.0, -1.0, 0.0, false)
		g.arc(0.93, 0.05, start, TAU / 4.0 - 0.24, GOLD, HOT, 0.0, -1.0, 0.0, false)
		var d := X.rotated(Y, start - 0.12)
		g.shard(d * 0.78, d * 1.12, d.cross(Y) * 0.07, GOLD, HOT)


static func lead(actor: Node3D, foe: Node3D, joined: bool) -> void:
	var parent := actor.get_parent()
	var dir := (foe.global_position - actor.global_position).normalized()
	var at := Contact.impact(foe, 2.85, 2.6)
	if not ElementSkills3D.PRO.legacy:   # 8묶음: 금빛 찌르기·발밑 금빛 원판과 갈라짐
		KITS.harna_lead(parent, actor.global_position, foe.global_position, Contact.impact(foe), joined)
	Blade.thrust(parent, at, "sun", dir, 1.3)
	Contact.burst(parent, at, "sun", 1.25 if joined else 0.8)
	if joined:
		Geo.play(parent, _mesh("chevrons"), &"BannerChevrons", _over(foe, 2.2, 5.0), Geo.view(parent), 0.55, 0.03, 0.7)


static func beat(actor: Node3D, allies: Array) -> void:
	var parent := actor.get_parent()
	if not ElementSkills3D.PRO.legacy:   # 8묶음: 퍼지는 금빛 고리 두 겹
		KITS.harna_beat(parent, actor.global_position, allies)
	var ring := Geo.make(parent, _mesh("pulse"), &"BeatRing", actor.global_position + Y * 0.25, Basis.IDENTITY)
	_expand(0.0, ring, 7.0)
	var tw := ring.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tw.tween_method(_expand.bind(ring, 7.0), 0.0, 1.0, 0.42)
	tw.tween_callback(ring.queue_free)
	for ally: Node3D in allies:
		Standard._send(parent, actor.global_position, ally.global_position)
		Geo.play(parent, _mesh("chevrons"), &"BeatSign", _over(ally, 6.3), Geo.view(parent).scaled(Vector3.ONE * 0.62), 0.6, 0.12, 0.7)


static func _expand(t: float, ring: MeshInstance3D, radius: float) -> void:
	var r := lerpf(1.0, radius, 1.0 - pow(1.0 - t, 2.2))
	ring.global_basis = Basis.IDENTITY.scaled(Vector3(r, 1.0, r))
	ring.set_instance_shader_parameter(&"opacity", 1.0 - smoothstep(0.45, 1.0, t))


static func answer(ally: Node3D, leader: Node3D) -> void:
	Standard._send(leader.get_parent(), ally.global_position, leader.global_position)
	Contact.burst(leader.get_parent(), _over(leader, 4.2), "sun", 0.42, 0.16)


# --- 네브: 보랏빛 그림자 ---

static func _streak(g: Geo) -> void:
	for band in 3:
		var side := Z * (band - 1) * 0.42
		for i in 17:
			var t := i / 16.0
			var w := Z * sin(PI * minf(1.0, t * 1.1)) * (0.42 if band == 1 else 0.17)
			var p := X * t + side * sin(t * PI) + Z * 0.22 * sin(t * 17.0 + band)
			g.rail(p - w, p + w, Color(NIGHT, 0.9), PURPLE, Color(NIGHT, 0.9), i == 0)


static func _fangs(g: Geo) -> void:
	g.arc(1.75, 0.42, 0.0, TAU, NIGHT, PURPLE, 0.0, -1.0, 0.0, false)
	for i in 8:
		var d := X.rotated(Y, TAU * i / 8.0)
		g.shard(d * 2.35, d * 1.05 + Y * (2.3 if i % 2 == 0 else 1.5), d.cross(Y) * 0.36, NIGHT, GLINT, 0.4)


static func _turned(g: Geo) -> void:
	for s: float in [-1.0, 1.0]:
		g.shard(X * s * 1.0 + Y * 0.8, -X * s * 0.75 - Y * 0.75, (Y - X * s).normalized() * 0.24, PURPLE, HOT)
	g.shard(-Y * 1.35, -Y * 0.55, X * 0.22, PURPLE, GLINT)


static func cross(actor: Node3D, foe: Node3D, echo: float) -> void:
	var parent := actor.get_parent()
	var dir := (foe.global_position - actor.global_position).slide(Y).normalized()
	Blade.cut(parent, Contact.impact(foe), "lightning", -0.5, 0.86)
	var root := Node3D.new()
	root.name = &"CrossShadow"
	parent.add_child(root)
	root.global_position = foe.global_position + dir * 3.0
	var life := echo + 0.32
	var shade := Echo.play(root, actor, life)
	var tw := root.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tw.tween_method(_shade.bind(shade, dir, echo), 0.0, life, life)
	tw.tween_callback(root.queue_free)


## 분신은 적을 지나간 뒤 돌아서서 무기를 꺼낸다.
static func _shade(t: float, shade: Node3D, dir: Vector3, echo: float) -> void:
	shade.advance(t, 1.0 / 60.0)
	if t > echo * 0.72:
		shade.rotation.y = atan2(dir.x, dir.z)
		if shade._model != null:
			shade._model._sheath(false)


static func cross_back(actor: Node3D, foe: Node3D) -> void:
	var at := Contact.impact(foe)
	Blade.cut(actor.get_parent(), at, "lightning", 0.72, 1.12)
	Contact.burst(actor.get_parent(), at, "lightning", 0.72)


static func ankle(actor: Node3D, foe: Node3D, travel: float) -> void:
	var line := (foe.global_position - actor.global_position).slide(Y)
	var mi := Geo.make(actor.get_parent(), _mesh("streak"), &"AnkleShadow", actor.global_position + Y * 0.24, Geo.flat(line))
	_reach(0.0, mi, line)
	var tw := mi.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tw.tween_method(_reach.bind(mi, line), 0.0, 1.0, travel)
	tw.tween_method(func(t: float): mi.set_instance_shader_parameter(&"opacity", 1.0 - t), 0.0, 1.0, 0.35)
	tw.tween_callback(mi.queue_free)


static func _reach(t: float, mi: MeshInstance3D, line: Vector3) -> void:
	mi.global_basis = Geo.flat(line).scaled_local(Vector3(maxf(0.05, line.length() * t), 1.0, 1.6))


static func bite(foe: Node3D, seconds: float) -> void:
	Geo.play(foe.get_parent(), _mesh("fangs"), &"AnkleBite", foe.global_position + Y * 0.2, Basis.IDENTITY, seconds, 0.0, 0.75)
	Contact.burst(foe.get_parent(), Contact.impact(foe, 1.1), "lightning", 0.7)
	if not ElementSkills3D.PRO.legacy:   # 8묶음: 발목을 묶는 보랏빛 고리 + 낮은 보라 번쩍임(Shackleshot 묶임 참고)
		KITS.knot_bind(foe.get_parent(), foe.global_position)
		KITS.stitch_hit(foe.get_parent(), foe.global_position, Contact.impact(foe, 1.1))


## 적에게 붙는 표식. 규칙이 meta를 지우거나 시간이 끝나면 같은 틱에 사라진다.
static func badge(foe: Node3D, key: StringName, seconds: float) -> void:
	var label := "Badge_" + key
	var old := foe.get_node_or_null(NodePath(label))
	if old != null:
		old.name = &"OldBadge"
		old.queue_free()
	var mi := Geo.make(foe, _mesh("turned" if key == &"legend_turned" else "surveyed"), label, foe.global_position, Basis.IDENTITY)
	mi.top_level = true
	_pin(0.0, mi, key)
	var tw := mi.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tw.tween_method(_pin.bind(mi, key), 0.0, 1.0, seconds)
	tw.tween_callback(mi.queue_free)


static func _pin(t: float, mi: MeshInstance3D, key: StringName) -> void:
	var foe := mi.get_parent() as Node3D
	mi.visible = foe.has_meta(key) and foe.get("alive") == true
	mi.set_instance_shader_parameter(&"opacity", 1.0 - smoothstep(0.85, 1.0, t))
	if key == &"legend_turned":
		mi.global_transform = Transform3D(Geo.view(foe), _over(foe, 6.0))
	else:
		mi.global_transform = Transform3D(Basis(Y, t * 2.0), foe.global_position + Y * 0.3)


# --- 오르빈: 금색 깃 ---

static func _feather(g: Geo) -> void:
	for s: float in [-1.0, 1.0]:
		for i in 9:
			var t := i / 8.0
			var root := Y * (1.6 + t * 5.4)
			var width := sin(PI * lerpf(0.16, 0.95, t)) * 1.45
			g.shard(root, root + X * s * width + Y * (1.25 - 0.3 * t), Y * 0.40, Color("b9782c"), GOLD, 0.45)
	g.shard(O, Y * 8.9, X * 0.17, GOLD, HOT, 0.5)
	g.glow(Y * 5.0, X * 2.6, Y * 4.6, Color(GOLD, 0.34))


static func _survey_ring(g: Geo) -> void:
	for i in 8:
		var d := X.rotated(Y, TAU * i / 8.0)
		g.shard(d * (0.80 if i % 2 == 0 else 0.88), d * 1.02, d.cross(Y) * 0.035, GOLD, HOT)
		g.arc(1.0, 0.035, TAU * i / 8.0 + 0.08, TAU / 8.0 - 0.16, Color("b9782c"), GOLD, 0.0, -1.0, 0.0, false)


static func _surveyed(g: Geo) -> void:
	for i in 3:
		var d := X.rotated(Y, TAU * i / 3.0)
		g.shard(d * 2.5, d * 1.5, d.cross(Y) * 0.32, GOLD, HOT)
		g.arc(1.95, 0.17, TAU * i / 3.0 + 0.3, TAU / 3.0 - 0.6, Color("b9782c"), GOLD, 0.0, -1.0, 0.0, false)


static func heel(actor: Node3D, point: Vector3, radius: float, delay: float, sure: Node3D) -> void:
	var parent := actor.get_parent()
	var from := Contact.source(actor, actor.global_position + Y * 1.2, (point - actor.global_position).normalized())
	Projectile.volley_warning(parent, point, radius, delay)
	var shaft = Projectile.fly(parent, from, point + Y * 0.5, delay, "snipe", 1.3, sure, 0.5, 1.4, actor)
	if not ElementSkills3D.PRO.legacy and shaft is Node3D:   # 8묶음 검토: 밝은 꼬리 줄
		KITS.arrow_trail(parent, shaft, delay, 1.3)


static func heel_hit(parent: Node, foe: Node3D, point: Vector3) -> void:
	if foe == null:
		Contact.burst(parent, point + Y * 0.5, "earth", 0.5)
		return
	var at := Contact.impact(foe, 1.6)
	Contact.burst(parent, at, "sun", 1.2)
	if not ElementSkills3D.PRO.legacy:   # 8묶음 검토: 발밑에서 튀는 불티·조각(활 공통 방식, 살짝 크게)
		KITS.arrow_hit(parent, at, foe.global_position, Vector3.ZERO, 1.3, "low")   # 하늘에서 꽂히는 화살이라 수평 방향 없음
	Blade.cut(parent, at, "sun", 1.35, 0.9)


static func guide(field: Node3D, actor: Node3D, def: Dictionary) -> Node3D:
	var art := Node3D.new()
	field.add_child(art)
	Geo.make(art, _mesh("feather"), &"Feather", field.global_position, Basis.IDENTITY)
	Geo.make(art, _mesh("survey_ring"), &"Ring", field.global_position + Y * 0.22, Basis.IDENTITY)
	var from := Contact.source(actor, actor.global_position + Y * 1.2, (field.global_position - actor.global_position).normalized())
	Projectile.fly(field, from, field.global_position + Y * 0.6, def.delay, "arrow", 1.1, null, 2.6)
	guide_step(art, 0.0, def)
	return art


static func guide_step(art: Node3D, age: float, def: Dictionary) -> void:
	var up := smoothstep(0.0, 0.16, age - float(def.delay))
	var fade := 1.0 - smoothstep(float(def.duration) - 0.4, float(def.duration), age - float(def.delay))
	var feather := art.get_child(0) as MeshInstance3D
	var ring := art.get_child(1) as MeshInstance3D
	var cb := Geo.view(art)
	feather.visible = up > 0.0
	feather.global_basis = (cb * Basis(Z, sin(age * 3.0) * 0.05)).scaled(Vector3.ONE * lerpf(0.55, 0.86, up))
	feather.set_instance_shader_parameter(&"opacity", fade)
	ring.global_basis = Basis(Y, age * 0.35).scaled(Vector3(def.radius, 1.0, def.radius))
	ring.set_instance_shader_parameter(&"opacity", fade * lerpf(0.35, 0.95, up))


static func guide_hit(field: Node3D, foe: Node3D) -> void:
	Contact.burst(field, Contact.impact(foe, 1.8), "sun", 0.62)


# --- 녹시아: 바늘과 실 ---

static func _needle(g: Geo) -> void:
	g.shard(-X * 2.4, X * 1.5, Y * 0.20, VIOLET, HOT, 0.62)
	g.arc(0.34, 0.10, 0.0, TAU, SILVER, HOT, 0.0, -1.0, 0.0, false)
	g.glow(O, X * 2.4, Y * 0.8, Color(VIOLET, 0.55))


static func _thread(g: Geo) -> void:
	for band in 2:
		for i in 33:
			var t := i / 32.0
			var k := sin(PI * t)
			var p := X * t + Y * (0.34 * sin(t * TAU * 2.0 + band * PI) * k - 0.55 * k)
			var w := Y * (0.13 if band == 0 else 0.08)
			g.rail(p - w, p + w, NIGHT, SILVER if band == 0 else VIOLET, VIOLET, i == 0)


static func _crescent(g: Geo) -> void:
	for i in 25:
		var t := i / 24.0
		var a := lerpf(-2.2, 2.2, t)
		var d := X * cos(a) + Y * sin(a)
		var w := sin(PI * t) * 0.62
		g.rail(d * (1.75 - w), d * 1.75, VIOLET, SILVER, GOLD, i == 0, 0.72)
	g.glow(O, X * 1.9, Y * 1.9, Color(VIOLET, 0.30))


static func _coil(g: Geo) -> void:
	for i in 3:
		g.arc(1.0, 0.24, i * 2.1, TAU * 0.78, NIGHT, VIOLET if i % 2 == 0 else GOLD, 0.0, -1.0, 1.1 + i * 1.75)
		g.arc(1.04, 0.09, i * 2.1 + 0.1, TAU * 0.74, VIOLET, HOT, 0.0, -1.0, 1.1 + i * 1.75)


static func _burst(g: Geo) -> void:
	g.motion(-0.05, 0.7)
	g.glow(O, X * 4.6, Y * 3.6, Color(VIOLET, 0.8))
	for i in 12:
		var a := TAU * i / 12.0
		var d := X * cos(a) + Y * sin(a)
		g.motion(-0.04, 0.85, d * (1.6 + (i % 3) * 0.7))
		g.shard(d * 0.5, d * (3.6 if i % 2 == 0 else 2.4), d.cross(Z) * 0.26, VIOLET if i % 2 == 0 else GOLD, HOT, 0.3)
	for s: float in [-1.0, 1.0]:
		g.motion(-0.04, 0.8, X * s * 1.2)
		for i in 21:
			var t := i / 20.0
			var a := lerpf(-1.5, 1.5, t)
			var d := X * s * cos(a) + Y * sin(a)
			g.rail(d * (3.1 - sin(PI * t) * 0.8), d * 3.1, NIGHT, SILVER, GOLD, i == 0, 0.7)


## 두 몸 사이를 잇는 한 땀.
static func stitch(parent: Node, a: Node3D, b: Node3D) -> void:
	var from := Contact.body(a)
	var to := Contact.body(b)
	if from.distance_to(to) < 0.05:
		return
	var axes := Geo.along(to - from, Geo.view(parent))
	var lift := Geo.view(parent).z * 3.5
	Geo.play(parent, _mesh("thread"), &"Stitch", from + lift, axes.scaled_local(Vector3(from.distance_to(to), 1, 1)), 0.34, 0.0, 0.35)
	var pin := Geo.make(parent, _mesh("needle"), &"StitchNeedle", from + lift, axes)
	var tw := pin.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tw.tween_property(pin, ^"global_position", to + lift, 0.14)
	tw.tween_callback(pin.queue_free)
	if not ElementSkills3D.PRO.legacy:
		ElementSkills3D.PRO.comet(parent, pin, "lightning", 0.14)   # 보라 바늘 탄
		KITS.stitch_hit(parent, b.global_position, Contact.impact(b))
		return
	Contact.burst(parent, Contact.impact(b), "silver", 0.45, 0.1)


static func needle(a: Node3D, b: Node3D) -> void:
	stitch(a.get_parent(), a, b)


static func tether(field: Node3D, count: int) -> Node3D:
	var art := Node3D.new()
	field.add_child(art)
	for i in count:
		Geo.make(art, _mesh("thread"), &"Thread", field.global_position, Basis.IDENTITY)
		Geo.make(art, _mesh("crescent"), &"Crescent", field.global_position, Basis.IDENTITY)
	return art


static func tether_step(art: Node3D, ends: Array[EnemyActor3D], age: float, duration: float) -> void:
	if ends.size() < 2 or ends.any(func(e): return not is_instance_valid(e)):
		return
	var cb := Geo.view(art)
	var fade := 1.0 - smoothstep(duration - 0.35, duration, age)
	var points := ends.map(func(e): return Contact.body(e, 3.4) + cb.z * 3.4)
	var lines := points.size() if points.size() > 2 else 1   # 셋이면 삼각형으로 잇는다
	for i in art.get_child_count() / 2:
		var thread := art.get_child(i * 2) as MeshInstance3D
		var moon := art.get_child(i * 2 + 1) as MeshInstance3D
		thread.visible = i < lines
		moon.visible = i < points.size()
		if thread.visible:
			var line: Vector3 = points[(i + 1) % points.size()] - points[i]
			thread.global_transform = Transform3D(Geo.along(line, cb).scaled_local(Vector3(maxf(0.05, line.length()), 1.0 + 0.35 * sin(age * 7.0), 1.0)), points[i])
			thread.set_instance_shader_parameter(&"opacity", fade)
		if moon.visible:
			moon.global_transform = Transform3D(cb * Basis(Z, age * 1.4 + i * PI), points[i])
			moon.set_instance_shader_parameter(&"opacity", fade)


static func knot(field: Node3D, actor: Node3D, foe: Node3D) -> Node3D:
	stitch(actor.get_parent(), actor, foe)
	if not ElementSkills3D.PRO.legacy:
		KITS.knot_bind(actor.get_parent(), foe.global_position)
	var coil := Geo.make(field, _mesh("coil"), &"KnotCoil", foe.global_position, Basis.IDENTITY)
	knot_step(coil, 0.0, 0.0)
	return coil


static func knot_step(coil: Node3D, t: float, ratio: float) -> void:
	var r := lerpf(3.3, 1.9, maxf(t * 0.6, ratio))
	coil.global_basis = Basis(Y, t * 9.0).scaled(Vector3(r, 1.0, r))
	(coil as MeshInstance3D).set_instance_shader_parameter(&"opacity", smoothstep(0.0, 0.08, t) * lerpf(0.72, 1.0, ratio))


static func knot_burst(parent: Node, at: Vector3, radius: float, ratio: float) -> void:
	if not ElementSkills3D.PRO.legacy:
		KITS.knot_burst(parent, at, radius, ratio)
		return
	var cb := Geo.view(parent)
	Geo.play(parent, _mesh("burst"), &"KnotBurst", at + cb.y * 3.0 + cb.z * 5.0, cb.scaled(Vector3.ONE * lerpf(0.8, 1.25, ratio)), 0.5, 0.0, 0.8)
	ring_burst(parent, at, radius)


static func ring_burst(parent: Node, at: Vector3, radius: float) -> void:
	var ring := Geo.make(parent, _mesh("knot_ring"), &"KnotRing", at + Y * 0.25, Basis.IDENTITY)
	_expand(0.0, ring, radius)
	var tw := ring.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tw.tween_method(_expand.bind(ring, radius), 0.0, 1.0, 0.35)
	tw.tween_callback(ring.queue_free)
