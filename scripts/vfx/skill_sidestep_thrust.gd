extends RefCounted

## 단검 끝은 실제 무기 소켓, 자국은 이미 지나온 지면에만 둔다. 몸과 손의 원래 자세는 가리지 않는다.
const Geo := preload("res://scripts/vfx/skill_geometry.gd")
const Contact := preload("res://scripts/vfx/skill_contact.gd")
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
const O := Vector3.ZERO
const SILVER := Color(1.30, 1.32, 1.14)
const EDGE := Color(0.54, 1.13, 1.12)
const SHADE := Color("443440")
const EARTH := Color("976244")
const SAND := Color("ffd996")
static var _point: ArrayMesh
static var _mark: ArrayMesh
static var _grit: ArrayMesh


static func stab(parent: Node, caster: MercenaryActor3D, enemy: Node3D) -> void:
	var dir := (enemy.global_position - caster.global_position).slide(Y).normalized()
	var view := Geo.view(caster)
	var tip := Contact.source(caster, caster.global_position + dir * 2.1 + Y * 2.4, dir)
	if _point == null:
		var g := Geo.new()
		g.glow(O, X * 1.18, Y * 0.65, Color(EDGE, 0.59))
		g.shard(-X * 1.45, X * 0.88, Y * 0.26, SHADE, EDGE, 0.62)
		g.shard(-X * 1.3, X * 0.98, Y * 0.15, EDGE, SILVER, 0.6)
		var flare := (Y * 0.72 + X * 0.27)
		g.shard(-flare, flare, X * 0.11, EDGE, SILVER)
		g.glow(O, X * 0.51, Y * 0.36, SILVER)
		_point = g.bake()
	# 직교 카메라의 시선 축으로만 당겨 손과 단검에 겹쳐도 끝점의 화면 좌표를 유지한다.
	var camera := caster.get_viewport().get_camera_3d()
	if camera != null and camera.projection == Camera3D.PROJECTION_ORTHOGONAL:
		tip += view.z * 3.2
	Geo.play(parent, _point, &"DaggerGlint", tip, Geo.along(dir.slide(view.z), view), 0.145, 0.0, 0.28)
	if not ElementSkills3D.PRO.legacy:   # 8묶음 검토: 짧고 날카로운 찌르기 빛 하나(기본기라 작게)
		preload("res://scripts/vfx/skill_pro_arms.gd").stab_glint(parent, caster.global_position + Y * 1.1, Contact.impact(enemy) + dir * 0.6)


static func trail(parent: Node, foot: Vector3, dir: Vector3) -> MeshInstance3D:
	if _mark == null:
		var g := Geo.new()
		for sign_z in [-1.0, 1.0]:
			var offset: Vector3 = Z * sign_z * 0.42
			g.shard(offset * 1.48, X + offset * 0.44, Z * 0.24, Color(EARTH, 0.64), SAND, 0.47)
			g.shard(offset * 1.67, X * 0.82 + offset * 0.74, Z * 0.086, SHADE, SILVER, 0.39)
		g.glow(X * 0.5, X * 0.5, Z * 0.87, Color(SAND, 0.46))
		_mark = g.bake()
	return Geo.make(parent, _mark, &"FootScrape", foot + Y * 0.12, Geo.flat(dir))


static func extend(mark: MeshInstance3D, now: Vector3, dir: Vector3, moved: float) -> void:
	# 다른 이동이 끼어들어도 이번 틱 끝점보다 멀리 미리 그리지 않는다.
	var axis := Geo.flat(dir)
	axis.x *= moved
	mark.global_transform = Transform3D(axis, now - dir * moved + Y * 0.12)


static func dust(parent: Node, at: Vector3, dir: Vector3) -> void:
	if _grit == null:
		var g := Geo.new()
		# 발바닥 바깥으로 튀는 흙은 진행 축을 넘지 않는다. 카메라 양쪽에서 발끝이 보이게 한다.
		for i in 8:
			var side := Z * (-1.0 if i % 2 else 1.0)
			var f := (i * 3 % 8) / 7.0
			var p := Y * 0.18 + side * (0.22 + f * 0.38)
			var kick := side * (0.52 + f * 0.36) + Y * (0.42 + (1.0 - f) * 0.42)
			g.motion(f * 0.07, 0.92 - f * 0.16, kick, 0.54)
			g.glow(p, X * 0.50, Z * 0.55, Color(EARTH, 0.68))
			g.glow(p + Y * 0.13, X * 0.48, Y * 0.46, Color(SAND, 0.55))
			g.shard(p, p + Y * 0.22 + side * 0.19, X * 0.11, EARTH, SAND)
			g.shard(p + Y * 0.14, p + Y * 0.29 + side * 0.09, side * 0.094, EARTH, SILVER)
		_grit = g.bake()
	Geo.play(parent, _grit, &"StepDust", at, Geo.flat(dir), 0.245, 0.0, 0.43)


static func fade(parent: Node, mark: MeshInstance3D) -> void:
	var tw := parent.create_tween()
	if is_instance_valid(mark):
		tw.tween_method(Geo._advance.bind(mark, 0.0), 0.0, 1.0, 0.16)
		tw.tween_interval(0.10)
	else:
		tw.tween_interval(0.16)
	tw.tween_callback(parent.queue_free)
