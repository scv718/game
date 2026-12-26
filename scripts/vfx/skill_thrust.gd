extends RefCounted
## 찌르기 셋(정면 sword_lunge, 관통 sword_pierce, 쌍날 dagger_twin) 전용 그림(2026-12-26). 피해·판정·시점은 그대로이고 여기는 보이는 것만 맡는다.
## 서로 다른 모양으로 가른다: 정면 = 굵은 창날 빛 하나가 표적을 꿰뚫음, 관통 = 몸이 지나간 속 빈 길과 둥근 바람 머리, 쌍날 = 짧은 바늘 둘이 엇박자로 한 점에 꽂힘.
## 베기는 늘 휘어진 초승달이고 찌르기는 늘 곧다. 결정과 비교: D:/game-art/hero-skills-20261224/NEXT3.md
const PRO := preload("res://scripts/vfx/skill_pro.gd")
const Geo := preload("res://scripts/vfx/skill_geometry.gd")
const SWEEP := preload("res://scripts/vfx/skill_sweep.gd")
const PIERCE := preload("res://scripts/vfx/skill_pierce.gd")
const CRUSH := preload("res://scripts/vfx/skill_crush.gd")
const THRUST := preload("res://shaders/skill_thrust.gdshader")
const Y := Vector3.UP
const PULL := 4.2   # 카메라 쪽으로 당기는 거리(m). 화면 자리는 그대로이고 앞에 겹쳐 선 적에게 가리지 않는다
const LANE := 3.3   # 관통 길의 폭(m)
const ROSE := [Color(0.34, 0.05, 0.12), Color(1.0, 0.36, 0.46), Color(1.0, 0.95, 0.92)]
static var _mats := {}
static var _strip: QuadMesh


static func _material(kind: String) -> ShaderMaterial:
	if _mats.has(kind):
		return _mats[kind]
	var m := ShaderMaterial.new()
	m.shader = PIERCE.SHOCK if kind.begins_with("hit") else (PIERCE.LINE if kind == "trace" else THRUST)
	m.set_shader_parameter(&"streak", SWEEP.STREAK)
	m.render_priority = 9 if kind == "trace" else 12
	match kind:
		"ram":   # 망치로 찌를 때: 달궈진 구릿빛, 뭉툭한 끝
			m.set_shader_parameter(&"blunt", 1.0)
			_paint(m, [Color(0.26, 0.1, 0.03), Color(1.0, 0.56, 0.2), Color(1.0, 0.94, 0.78)])
		"twin":   # 차가운 은보라
			_paint(m, [Color(0.16, 0.12, 0.34), Color(0.62, 0.58, 1.0), Color(0.98, 0.97, 1.0)])
		"lane":
			m.set_shader_parameter(&"lane", 1.0)
			_paint(m, ROSE)
		"trace":
			m.set_shader_parameter(&"on_ground", true)
			_paint(m, ROSE)
		"hit_lunge", "hit_twin":   # 고리 없이 찌른 쪽으로 뾰족한 별
			m.set_shader_parameter(&"jet", 1.0)
			m.set_shader_parameter(&"second", 0.0)
			m.set_shader_parameter(&"ring_width", 0.0)
			m.set_shader_parameter(&"c_body", Color(0.45, 0.72, 1.0) if kind == "hit_lunge" else Color(0.62, 0.58, 1.0))
		"hit_lane":   # 꿰뚫린 납작한 고리
			m.set_shader_parameter(&"squash", 0.34)
			m.set_shader_parameter(&"jet", 0.7)
			m.set_shader_parameter(&"second", 0.0)
			m.set_shader_parameter(&"c_body", ROSE[1])
	_mats[kind] = m
	return m


static func _paint(m: ShaderMaterial, colors: Array) -> void:
	for i in 3:
		m.set_shader_parameter([&"c_dark", &"c_body", &"c_hot"][i], colors[i])


## 화면 안쪽(위쪽)으로 쓸 때는 시전자가 그림보다 앞에 서 있다: 앞으로 당기는 대신 이만큼 옮겨 등을 덮지 않게 한다.
static func behind(parent: Node, d: Vector3, pull := PULL) -> Vector3:
	var z := Geo.view(parent).z
	return z * -(pull + 0.5) if d.dot(z) < -0.4 else Vector3.ZERO


## 맞는 자리. 화면 안쪽으로 쓸 때는 앞줄 용병보다 앞으로 꺼내는 공용 계산을 쓰지 않아 시전자 등 뒤에 남는다.
static func struck(parent: Node, d: Vector3, target: Node3D, height: float) -> Vector3:
	var push := behind(parent, d)
	if push == Vector3.ZERO:
		return SWEEP.contact(target, height)
	var fix := (Y - Geo.view(target).y) * height if target.get("_monster_model") != null else Vector3.ZERO
	return SWEEP.Contact.body(target, height) + fix + push


static func strip() -> QuadMesh:
	if _strip == null:
		_strip = QuadMesh.new()
		_strip.center_offset = Vector3(0.5, 0.0, 0.0)
	return _strip


## a에서 dir 쪽으로 length만큼 뻗는 띠. lead초에 끝까지 나가고 hold초 버티다 tear초에 꼬리부터 끊긴다.
static func _spear(parent: Node, kind: String, a: Vector3, dir: Vector3, length: float, width: float, delay: float, lead: float, hold: float, tear: float, mat: ShaderMaterial = null) -> void:
	var cam := Geo.view(parent)
	var mi := Geo.make(parent, strip(), StringName("Thrust_" + kind), a + cam.z * PULL, Basis(dir * length, cam.z.cross(dir).normalized() * width, cam.z))
	mi.material_override = mat if mat != null else _material(kind)
	mi.set_instance_shader_parameter(&"seed", randf())
	mi.visible = delay <= 0.0
	var tw := mi.create_tween()
	if delay > 0.0:
		tw.tween_interval(delay)
		tw.tween_callback(mi.show)
	var life := lead + hold + tear
	tw.tween_method(func(t: float) -> void:
		mi.set_instance_shader_parameter(&"front", 0.88 * pow(minf(t / lead, 1.0), 0.7) + 0.12 * maxf(0.0, t - lead) / (life - lead))   # 다 뻗은 뒤에도 조금 더 밀려 나간다
		mi.set_instance_shader_parameter(&"fade", clampf((t - lead - hold) / tear, 0.0, 1.0)), 0.0, life, life)
	tw.tween_callback(mi.queue_free)


static func _star(parent: Node, kind: String, at: Vector3, dir: Vector3, size: float, seconds: float, mat: ShaderMaterial = null) -> void:
	if CRUSH._quad == null:
		CRUSH._quad = QuadMesh.new()
	var cam := Geo.view(parent)
	var card := Geo.make(parent, CRUSH._quad, &"ThrustHit", at + cam.z * PULL, Basis.from_scale(Vector3.ONE * size))
	card.material_override = mat if mat != null else _material(kind)
	card.set_instance_shader_parameter(&"turn", atan2(dir.dot(cam.y), dir.dot(cam.x)))
	card.set_instance_shader_parameter(&"seed", randf())
	var tw := card.create_tween()
	tw.tween_method(func(t: float) -> void: card.set_instance_shader_parameter(&"t", t), 0.0, 1.0, seconds)
	tw.tween_callback(card.queue_free)


static func lunge(parent: Node, caster: Node3D, origin: Vector3, dir: Vector3, target: Node3D, hit: float) -> void:
	var d := Vector3(dir.x, 0.0, dir.z).normalized()
	if d == Vector3.ZERO or not is_instance_valid(parent):
		return
	var at := SWEEP.contact(target, 2.9) if is_instance_valid(target) else origin + d * 2.5 + Y * 2.4
	var ram := CRUSH.wields(caster)
	_spear(parent, "ram" if ram else "lunge", at - d * 4.0, d, 8.2, 2.7 if ram else 2.1, hit - 0.05, 0.05, 0.06, 0.2)
	SWEEP._glint(parent, caster, origin)
	# 박차고 나간 발밑 먼지
	PRO.emitter(parent, "quake_dust", Transform3D(PRO._dir_basis(Y.cross(d), Y * 0.3 - d), origin + Y * 0.25), 0.3, 4, 0.55, Vector2(2.0, 3.0), Vector2(2.0, 4.0), 0.0, 25.0, 0.0, hit - 0.08, 1.0, Vector2.ZERO, 4.0).material_override = SWEEP._dust()


static func pierce(parent: Node, caster: Node3D, origin: Vector3, dir: Vector3, far: float, hit: float) -> void:
	var d := Vector3(dir.x, 0.0, dir.z).normalized()
	if d == Vector3.ZERO or not is_instance_valid(parent):
		return
	var length := far + 2.0
	_spear(parent, "lane", origin - d * 0.8 + Y * 2.2, d, length + 1.4, LANE, hit - 0.13, 0.12, 0.05, 0.3)
	SWEEP._glint(parent, caster, origin)
	var trace := PIERCE._band(parent, "ground", Vector3(origin.x, origin.y + 0.16, origin.z), length, d, Y.cross(d).normalized(), 1.5)
	trace.material_override = _material("trace")
	trace.set_instance_shader_parameter(&"travel", 0.13)
	var tw := trace.create_tween()
	tw.tween_interval(hit - 0.1)
	tw.tween_method(func(now: float) -> void: trace.set_instance_shader_parameter(&"now", now), 0.0, 1.3, 1.3)
	tw.tween_callback(trace.queue_free)
	for k in 3:   # 지나간 길 양옆으로 먼지가 밀려난다
		var side := Y.cross(d) * (1.0 if k % 2 else -1.0)
		PRO.emitter(parent, "quake_dust", Transform3D(PRO._dir_basis(d, side + d * 0.8 + Y * 0.15), origin + d * far * (0.3 + 0.3 * k) + side * 0.5 + Y * 0.25), 0.4, 4, 0.6, Vector2(2.0, 3.2), Vector2(2.0, 4.5), 0.0, 20.0, 0.0, hit - 0.07 + 0.04 * k, 1.0, Vector2.ZERO, 5.0).material_override = SWEEP._dust()
	PRO.flash(parent, origin + d * far * 0.6 + Y * 1.8, Color("ffb0b4"), 1.3, 5.0, 0.03, 0.16, hit - 0.04)


## 오른손은 위에서, 왼손(gap초 뒤)은 아래에서 같은 점을 찌른다.
static func twin(parent: Node, caster: Node3D, origin: Vector3, dir: Vector3, target: Node3D, hit: float, gap: float) -> void:
	var d := Vector3(dir.x, 0.0, dir.z).normalized()
	if d == Vector3.ZERO or not is_instance_valid(parent):
		return
	var at := SWEEP.contact(target, 2.4) if is_instance_valid(target) else origin + d * 2.0 + Y * 2.0
	var cam := Geo.view(parent)
	var flat := (cam.x * d.dot(cam.x) + cam.y * d.dot(cam.y)).normalized()
	for k in 2:
		var way := flat.rotated(cam.z, [-0.3, 0.3][k])
		_spear(parent, "twin", at - way * 2.9, way, 5.2, 1.8, hit - 0.04 + gap * k, 0.04, 0.03, 0.14)
	SWEEP._glint(parent, caster, origin)


static func land(parent: Node, target: Node3D, dir: Vector3, art: String, ink: String) -> void:
	var d := Vector3(dir.x, 0.0, dir.z).normalized()
	if ink == "blunt":
		CRUSH.land(parent, target, d)
		return
	match art:
		"lunge":
			var at := SWEEP.contact(target, 2.9)
			_star(parent, "hit_lunge", at, d, 4.6, 0.24)
			SWEEP._sparks(parent, "steel_spark", at + d * 0.6, d + Y * 0.15, 10, 0.34, Vector2(9.0, 18.0), 16.0, 0.0)   # 등 뒤로 뚫고 나간다
			SWEEP.react(parent, target, d * 0.75)
		"pierce":
			var at := SWEEP.contact(target, 2.3)
			_star(parent, "hit_lane", at, d, 4.0, 0.26)
			SWEEP._sparks(parent, "iron_spark", at + d * 0.4, d + Y * 0.12, 8, 0.32, Vector2(8.0, 16.0), 18.0, 0.0)
			SWEEP.react(parent, target, d * 0.6)
		_:
			var at := SWEEP.contact(target, 2.4)
			_star(parent, "hit_twin", at + Vector3(randf_range(-0.2, 0.2), randf_range(-0.2, 0.2), 0.0), d, 3.1, 0.18)
			SWEEP._sparks(parent, "steel_spark", at, d + Y * 0.3, 4, 0.26, Vector2(6.0, 11.0), 26.0, 0.0)
			SWEEP.react(parent, target, d * 0.35)


static func warm(parent: Node, at: Vector3, target: Node3D) -> void:
	lunge(parent, null, at, Vector3.RIGHT, target, 0.14)
	_spear(parent, "ram", at + Y, Vector3.RIGHT, 5.0, 2.0, 0.0, 0.05, 0.06, 0.2)
	pierce(parent, null, at, Vector3.RIGHT, 5.0, 0.16)
	twin(parent, null, at, Vector3.RIGHT, target, 0.1, 0.14)
	for art in ["lunge", "pierce", "dagger_twin"]:
		land(parent, target, Vector3.RIGHT, art, "steel")
