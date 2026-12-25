extends RefCounted
## 회전 베기(sword_round_cut) 전용 그림(2026-12-25). 피해·판정·시점은 SwordArts3D/ElementSkills3D 그대로이고 여기는 보이는 것만 맡는다.
## 흐름: 칼끝 반짝 + 실제 판정 원 예고선 → 두 바퀴 돌며 불빛 고리가 안쪽부터 넓어짐 → 피해 순간(hit)에 원이 꽉 차 달아오름
## → 고리가 기운 채 바깥으로 풀리며 결대로 찢어짐, 흙먼지 고리 → 둥글게 긁힌 바닥. 결정과 비교: D:/game-art/hero-skills-20261224/NEXT1.md
const PRO := preload("res://scripts/vfx/skill_pro.gd")
const Geo := preload("res://scripts/vfx/skill_geometry.gd")
const SWEEP := preload("res://scripts/vfx/skill_sweep.gd")
const SPIN := preload("res://shaders/skill_spin.gdshader")
const GROUND := preload("res://shaders/skill_spin_ground.gdshader")
const STREAK := preload("res://assets/vfx/sweep/streak.png")
const Y := Vector3.UP
const TURNS := 2.0
const LIFE := 1.5
## 고리: [재질, 돌 때 반지름, 피해 순간, 끝, 높이, 기울임(도), 기운 쪽(도), 앞머리 어긋남(바퀴), 찢어지는 데 걸리는 시간]
## (참고: 로스트아크 버서커 휠윈드 — 기울기가 다른 가는 고리 두세 겹과 앞머리의 굵은 초승달)
const RINGS := [
	["edge", 0.78, 1.0, 1.06, 2.5, 5.0, 20.0, 0.0, 0.26],
	["after", 0.62, 0.9, 1.12, 3.3, 13.0, 150.0, 0.46, 0.36],
	["after", 0.5, 0.74, 0.98, 1.7, 11.0, 265.0, 0.2, 0.3],
]
static var _mats := {}
static var _disk: ArrayMesh
static var _plane: PlaneMesh


static func _material(kind: String) -> ShaderMaterial:
	if _mats.has(kind):
		return _mats[kind]
	var m := ShaderMaterial.new()
	m.shader = GROUND if kind == "ground" else SPIN
	m.set_shader_parameter(&"streak", STREAK)
	m.render_priority = {"ground": 9, "after": 10}.get(kind, 11)
	if kind == "after":
		m.set_shader_parameter(&"width", 0.42)
		m.set_shader_parameter(&"thin", 0.45)
		m.set_shader_parameter(&"cover", 0.35)
		m.set_shader_parameter(&"core", 0.25)
		m.set_shader_parameter(&"energy", 0.95)
	_mats[kind] = m
	return m


## 온 바퀴 띠(바깥 반지름 1). 안쪽이 살짝 솟은 접시꼴.
static func _ring_mesh() -> ArrayMesh:
	if _disk != null:
		return _disk
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in 4:
		var v := j / 3.0
		var r := lerpf(0.4, 1.0, v)
		for i in 97:
			var a := TAU * i / 96.0
			st.set_uv(Vector2(i / 96.0, v))
			st.add_vertex(Vector3(sin(a) * r, 0.14 * (1.0 - v * v), cos(a) * r))
	for j in 3:
		for i in 96:
			var a := j * 97 + i
			for k in [a, a + 97, a + 1, a + 1, a + 97, a + 98]:
				st.add_index(k)
	_disk = st.commit()
	return _disk


static func _part(parent: Node3D, mesh: Mesh, kind: String) -> MeshInstance3D:
	var mi := Geo.make(parent, mesh, StringName("Spin_" + kind), parent.global_position, Basis.IDENTITY)
	mi.material_override = _material(kind)
	mi.set_instance_shader_parameter(&"seed", randf())
	return mi


static func play(parent: Node, caster: Node3D, origin: Vector3, dir: Vector3, radius: float, hit: float) -> void:
	var d := Vector3(dir.x, 0.0, dir.z).normalized()
	if d == Vector3.ZERO or not is_instance_valid(parent):
		return
	# 무기 끝에 붙는 평소 띠는 두 바퀴 도는 동안 머리 높이의 납작한 줄로만 보여 고리와 겹친다: 여기서 끝낸다
	var model: Node = caster.get("_model3d") if is_instance_valid(caster) else null
	if model != null:
		for trail in model.find_children("BladeTrail*", "", false, false):
			trail.seconds = trail.elapsed
	var root := Node3D.new()
	root.name = &"RoundCut"
	parent.add_child(root)
	root.add_to_group(&"skill_vfx_3d")
	root.global_transform = Transform3D(Basis(Y.cross(d), Y, d), origin)   # 로컬 +Z = 첫 적 쪽
	if _plane == null:
		_plane = PlaneMesh.new()
		_plane.size = Vector2(2.1, 2.1)
	var ground := _part(root, _plane, "ground")
	ground.transform = Transform3D(Basis.from_scale(Vector3(radius, 1.0, radius)), Y * 0.12)
	ground.set_instance_shader_parameter(&"reach", radius)
	var rings: Array[MeshInstance3D] = []
	for r in RINGS:
		rings.append(_part(root, _ring_mesh(), r[0]))
	# 카메라 쪽으로 당기면 화면 자리는 그대로이고(직교 카메라) 적 몸에 덜 가린다
	var near := root.global_basis.inverse() * Geo.view(parent).z * 1.6
	var step := func(now: float) -> void:
		var spin := TURNS * pow(clampf(now / hit, 0.0, 1.0), 1.35) + maxf(0.0, now - hit) * 1.6
		var after := maxf(0.0, now - hit)
		ground.set_instance_shader_parameter(&"tele", smoothstep(0.0, 0.05, now) * (1.0 - smoothstep(hit, hit + 0.16, now)))
		ground.set_instance_shader_parameter(&"head", (spin - 1.0) * 1.05)   # 자국은 둘째 바퀴가 긁는다
		ground.set_instance_shader_parameter(&"age", clampf(after / LIFE, 0.0, 1.0))
		for i in rings.size():
			var r: Array = RINGS[i]
			var mi := rings[i]
			mi.visible = after < 0.06 + r[8]
			if not mi.visible:
				continue
			var grow := smoothstep(0.0, hit, now)
			var out := 1.0 - pow(1.0 - clampf(after / 0.35, 0.0, 1.0), 2.0)
			var size: float = radius * lerpf(lerpf(r[1], r[2], grow), r[3], out)
			var axis := Vector3.RIGHT.rotated(Y, deg_to_rad(r[6]))
			mi.transform = Transform3D(Basis(axis, deg_to_rad(r[5] * (1.0 + 0.5 * out))).scaled(Vector3.ONE * size), Y * r[4] + near)
			mi.set_instance_shader_parameter(&"head", maxf(0.0, spin - r[7]))
			mi.set_instance_shader_parameter(&"trail", 0.85)
			mi.set_instance_shader_parameter(&"full", smoothstep(hit - 0.05, hit, now))
			mi.set_instance_shader_parameter(&"heat", 1.0 - smoothstep(0.05, 0.16, after))
			mi.set_instance_shader_parameter(&"erode", smoothstep(0.04, 0.06 + r[8], after))
	step.call(0.0)
	var tw := root.create_tween()
	tw.tween_method(step, 0.0, hit + LIFE, hit + LIFE)
	tw.tween_callback(root.queue_free)
	SWEEP._glint(parent, caster, origin)
	# 둘째 바퀴를 따라 불티가 접선으로 튀고, 피해 순간 흙먼지가 고리로 밀려난다
	for k in 6:
		var out := d.rotated(Y, TAU * k / 6.0)
		SWEEP._sparks(parent, "gold_spark", origin + out * radius * 0.85 + Y * 1.4, Y.cross(out) + out * 0.5 + Y * 0.2, 7, 0.4, Vector2(9.0, 17.0), 20.0, hit * (0.68 + 0.3 * k / 5.0))
	var dust: GPUParticles3D = PRO.emitter(parent, "quake_dust", Transform3D(Basis.IDENTITY, origin + Y * 0.25), [radius * 0.85, radius * 0.6], 18, 0.8, Vector2(2.2, 3.6), Vector2(0.3, 0.9), 0.0, 30.0, 0.0, hit - 0.04, 1.0, Vector2(4.0, 7.0), 5.0)
	dust.material_override = SWEEP._tuned("quake_dust", {&"edge_soft": 0.9, &"opacity": 0.42, &"erode_from": 0.1}, 9)
	PRO.flash(parent, origin + Y * 2.2, Color("ffb268"), 1.9, radius + 3.0, 0.05, 0.24, hit - 0.06)


static func warm(parent: Node, at: Vector3) -> void:
	play(parent, null, at, Vector3.RIGHT, 4.5, 0.34)
