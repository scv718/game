extends RefCounted
## 관통 화살(bow_pierce) 전용 그림(2026-12-25). 볼트의 경로와 닿는 시점은 ElementSkills3D._cast_piercing_bolt 그대로이고 여기는 보이는 것만 맡는다.
## 흐름: 쇠뇌에 빛이 조여듦(skill_gather.gd) → 발사 고리와 뾰족한 빛 → 볼트 뒤로 끊기지 않는 긴 금빛 줄 → 꿰뚫린 적마다 납작한 고리와 뒤로 튀는 불티
## → 줄이 실처럼 풀리며 사라지고 바닥에 스친 자국. 결정과 비교: D:/game-art/hero-skills-20261224/NEXT1.md
const PRO := preload("res://scripts/vfx/skill_pro.gd")
const Contact := preload("res://scripts/vfx/skill_contact.gd")
const Geo := preload("res://scripts/vfx/skill_geometry.gd")
const SWEEP := preload("res://scripts/vfx/skill_sweep.gd")
const LINE := preload("res://shaders/skill_pierce.gdshader")
const SHOCK := preload("res://shaders/skill_shock.gdshader")
const STREAK := preload("res://assets/vfx/sweep/streak.png")
const Y := Vector3.UP
const PULL := 4.2   # 줄과 고리를 카메라 쪽으로 당기는 거리(m). 직교 카메라라 화면 자리는 그대로이고, 앞줄에 겹쳐 선 적에게 가리지 않는다
const FADE := 0.9   # 줄이 풀려 사라지는 시간
static var _strip: PlaneMesh
static var _quad: QuadMesh
static var _mats := {}


static func _material(kind: String) -> ShaderMaterial:
	if _mats.has(kind):
		return _mats[kind]
	var m := ShaderMaterial.new()
	m.shader = LINE if kind in ["line", "ground"] else SHOCK
	m.set_shader_parameter(&"streak", STREAK)
	m.render_priority = 9 if kind == "ground" else 12
	match kind:
		"ground":
			m.set_shader_parameter(&"on_ground", true)
		"ring":
			m.set_shader_parameter(&"squash", 0.34)
			m.set_shader_parameter(&"jet", 1.0)
			m.set_shader_parameter(&"second", 0.0)
		"gather":   # 고리를 넣으면 조준경처럼 보인다: 조여드는 살과 심만
			m.set_shader_parameter(&"second", 0.0)
			m.set_shader_parameter(&"ring_width", 0.0)
			m.set_shader_parameter(&"rays", 1.7)
	_mats[kind] = m
	return m


static func _band(parent: Node, kind: String, a: Vector3, length: float, x: Vector3, y: Vector3, width: float) -> MeshInstance3D:
	if _strip == null:   # 가로 40칸: 발사점의 어긋남을 부드럽게 휘어 잇는다
		_strip = PlaneMesh.new()
		_strip.orientation = PlaneMesh.FACE_Z
		_strip.size = Vector2.ONE
		_strip.center_offset = Vector3(0.5, 0.0, 0.0)
		_strip.subdivide_width = 40
	var mi := Geo.make(parent, _strip, StringName("Pierce_" + kind), a, Basis(x * length, y * width, x.cross(y)))
	mi.material_override = _material(kind)
	mi.set_instance_shader_parameter(&"span", length)
	mi.set_instance_shader_parameter(&"seed", randf())
	return mi


## start → end는 실제 관통선, muzzle은 눈에 보이는 쇠뇌 끝. 줄은 볼트가 지난 자리에만 나타난다.
static func shoot(parent: Node, muzzle: Vector3, start: Vector3, end: Vector3, travel: float, join: float) -> void:
	var length := start.distance_to(end)
	var x := (end - start) / length
	var cam := Geo.view(parent)
	var line := _band(parent, "line", start + cam.z * PULL, length, x, cam.z.cross(x).normalized(), 1.5)
	line.set_instance_shader_parameter(&"bend", muzzle - start)
	line.set_instance_shader_parameter(&"join", join)
	var trace := _band(parent, "ground", Vector3(start.x, 0.16, start.z), length, x, Y.cross(x).normalized(), 1.3)
	for mi: MeshInstance3D in [line, trace]:
		mi.set_instance_shader_parameter(&"travel", travel)
		var life := travel + (FADE if mi == line else 1.3)
		var tw := mi.create_tween()
		tw.tween_method(func(now: float) -> void: mi.set_instance_shader_parameter(&"now", now), 0.0, life, life)
		tw.tween_callback(mi.queue_free)
	_ring(parent, muzzle + x * 0.5 + cam.z * 0.6, x, 3.4, 0.2)
	SWEEP._sparks(parent, "gold_spark", muzzle, x + Y * 0.15, 8, 0.28, Vector2(6.0, 13.0), 24.0, 0.0)
	PRO.flash(parent, muzzle, Color("ffd890"), 1.5, 5.0, 0.02, 0.14)


static func _ring(parent: Node, at: Vector3, dir: Vector3, size: float, seconds: float, mat: ShaderMaterial = null, delay := 0.0) -> void:
	if _quad == null:
		_quad = QuadMesh.new()
	var cam := Geo.view(parent)
	var card := Geo.make(parent, _quad, &"PierceRing", at, Basis.from_scale(Vector3.ONE * size))
	card.material_override = mat if mat != null else _material("ring")
	card.set_instance_shader_parameter(&"turn", atan2(dir.dot(cam.y), dir.dot(cam.x)))
	card.set_instance_shader_parameter(&"seed", randf())
	card.visible = delay <= 0.0
	var tw := card.create_tween()
	if delay > 0.0:
		tw.tween_interval(delay)
		tw.tween_callback(card.show)
	tw.tween_method(func(t: float) -> void: card.set_instance_shader_parameter(&"t", t), 0.0, 1.0, seconds)
	tw.tween_callback(card.queue_free)


static func land(parent: Node, target: Node3D, dir: Vector3) -> void:
	var d := Vector3(dir.x, 0.0, dir.z).normalized()
	var at := SWEEP.contact(target, 2.6)
	_ring(parent, at + Geo.view(parent).z * PULL, d, 4.2, 0.26)
	SWEEP._sparks(parent, "gold_spark", at + d * 0.5, d + Y * 0.12, 9, 0.34, Vector2(10.0, 20.0), 14.0, 0.0)
	SWEEP.react(parent, target, d * 0.55)


static func warm(parent: Node, at: Vector3, target: Node3D) -> void:
	shoot(parent, at + Y, at + Y * 1.2, at + Vector3(6.0, 1.2, 0.0), 0.2, 3.0)
	land(parent, target, Vector3.RIGHT)
