extends RefCounted
## 가로 베기(sword_sweep)를 철퇴·망치로 쓸 때의 그림(2026-12-25). 피해·판정·시점은 그대로이고 여기는 보이는 것만 맡는다. 칼을 쓰는 용병은 skill_sweep.gd.
## 흐름: 실제 판정 부채꼴 예고선 + 무기가 끄는 둔탁한 바람 → 피해 순간(hit)에 땅을 때려 충격 테 두 줄이 부채꼴로 밀려 나감
## → 흙먼지 벽과 돌조각 → 갈라져 달아오른 금이 식으며 남음. 결정과 비교: D:/game-art/hero-skills-20261224/NEXT1.md
const PRO := preload("res://scripts/vfx/skill_pro.gd")
const Geo := preload("res://scripts/vfx/skill_geometry.gd")
const SWEEP := preload("res://scripts/vfx/skill_sweep.gd")
const GROUND := preload("res://shaders/skill_crush.gdshader")
const WAVE := preload("res://shaders/skill_crush_wave.gdshader")
const SHOCK := preload("res://shaders/skill_shock.gdshader")
const STREAK := preload("res://assets/vfx/sweep/streak.png")
const Y := Vector3.UP
const LIFE := 1.9
const WAVE_LIFE := 0.4
## 밀려 나가는 공기 겹: [처음 반지름, 끝, 높이, 옆 기울임(도), 늦음(초)]
const WAVES := [[0.62, 1.12, 2.0, -4.0, 0.03], [0.5, 0.86, 1.2, 4.0, 0.075]]
static var _mats := {}
static var _plane: PlaneMesh
static var _quad: QuadMesh


## 날이 없는 무기인가(rigs.json의 무기 종류)
static func wields(caster: Node3D) -> bool:
	var model: Node3D = caster.get("_model3d") if is_instance_valid(caster) else null
	return model is MercModel3D and str(model._rig.get("kind", "")) in ["blunt", "hammer"]


static func _material(kind: String) -> ShaderMaterial:
	if _mats.has(kind):
		return _mats[kind]
	var m := ShaderMaterial.new()
	m.shader = {"ground": GROUND, "wave": WAVE, "shock": SHOCK, "knock": SHOCK}.get(kind, SWEEP.SLASH)
	m.set_shader_parameter(&"streak", STREAK)
	m.render_priority = {"ground": 9, "drag": 10, "wave": 11}.get(kind, 13)
	match kind:
		"ground":
			m.set_shader_parameter(&"marks", preload("res://assets/vfx/crush/ground.png"))
		"shock":
			m.set_shader_parameter(&"second", 0.0)
			m.set_shader_parameter(&"ring_width", 1.8)
			m.set_shader_parameter(&"squash", 0.5)   # 바닥에 누운 고리로
			m.set_shader_parameter(&"rays", 0.25)
		"knock":   # 맞은 적: 고리까지 겹치면 어지럽다 → 번쩍임과 뻗는 살만
			m.set_shader_parameter(&"second", 0.0)
			m.set_shader_parameter(&"ring_width", 0.0)
		"drag":   # 무기가 끄는 바람: 흰 날 없이 흙빛 결만
			m.set_shader_parameter(&"c_dark", Color(0.16, 0.11, 0.07))
			m.set_shader_parameter(&"c_body", Color(0.8, 0.62, 0.4))
			m.set_shader_parameter(&"c_hot", Color(1.0, 0.86, 0.62))
			m.set_shader_parameter(&"core", 0.0)
			m.set_shader_parameter(&"cover", 0.5)
			m.set_shader_parameter(&"energy", 0.75)
	_mats[kind] = m
	return m


static func ground_mesh() -> PlaneMesh:
	if _plane == null:
		_plane = PlaneMesh.new()
		_plane.size = Vector2(2.1, 2.1)
	return _plane


static func _part(parent: Node3D, mesh: Mesh, kind: String) -> MeshInstance3D:
	var mi := Geo.make(parent, mesh, StringName("Crush_" + kind), parent.global_position, Basis.IDENTITY)
	mi.material_override = _material(kind)
	mi.set_instance_shader_parameter(&"seed", randf())
	return mi


static func play(parent: Node, origin: Vector3, dir: Vector3, reach: float, angle: float, hit: float) -> void:
	var d := Vector3(dir.x, 0.0, dir.z).normalized()
	if d == Vector3.ZERO or not is_instance_valid(parent):
		return
	var root := Node3D.new()
	root.name = &"SweepCrush"
	parent.add_child(root)
	root.add_to_group(&"skill_vfx_3d")
	root.global_transform = Transform3D(Basis(Y.cross(d) * SWEEP.TURN, Y, d), origin)   # 로컬 +Z = 앞, X = 무기가 나아가는 쪽
	var ground := _part(root, ground_mesh(), "ground")
	ground.transform = Transform3D(Basis.from_scale(Vector3(reach, 1.0, reach)), Y * 0.13)
	_material("ground").set_shader_parameter(&"half_angle", deg_to_rad(angle * 0.5))
	ground.set_instance_shader_parameter(&"reach", reach)
	var drag := _part(root, SWEEP._band(angle + 16.0), "drag")
	var waves: Array[MeshInstance3D] = []
	for w in WAVES:
		waves.append(_part(root, SWEEP._band(angle + 16.0), "wave"))
	# 카메라 쪽으로 당기면 화면 자리는 그대로이고(직교 카메라) 적 몸에 덜 가린다
	var near := root.global_basis.inverse() * Geo.view(parent).z * 3.4   # 적이 부채꼴만큼 커서 얕게 당기면 몸 뒤로 다 숨는다
	var start := hit - SWEEP.LEAD
	var step := func(now: float) -> void:
		var after := now - hit + 0.05   # 테가 피해 순간에 이미 부채꼴 대부분을 덮게 0.05초 먼저 떠난다
		ground.set_instance_shader_parameter(&"tele", smoothstep(0.0, 0.05, now) * (1.0 - smoothstep(hit - 0.02, hit + 0.08, now)))
		ground.set_instance_shader_parameter(&"wave", lerpf(0.2, 1.08, 1.0 - pow(1.0 - clampf(after / 0.16, 0.0, 1.0), 2.0)) if after > 0.0 else 0.0)
		ground.set_instance_shader_parameter(&"push", 1.0 - smoothstep(0.09, 0.3, after))
		ground.set_instance_shader_parameter(&"age", clampf((now - hit) / LIFE, 0.0, 1.0))
		var t := now - start
		drag.visible = t > 0.0 and t < SWEEP.LEAD + 0.16
		if drag.visible:
			drag.transform = Transform3D(Basis(Vector3.BACK, deg_to_rad(-8.0)).scaled(Vector3.ONE * reach * 0.86), Y * 2.6 + near)
			drag.set_instance_shader_parameter(&"front", SWEEP._front(t))
			drag.set_instance_shader_parameter(&"trail", 0.8)
			drag.set_instance_shader_parameter(&"heat", 0.5)
			drag.set_instance_shader_parameter(&"erode", smoothstep(SWEEP.LEAD * 0.8, SWEEP.LEAD + 0.16, t))
		for i in waves.size():
			var w: Array = WAVES[i]
			var u: float = (after - w[4]) / WAVE_LIFE
			waves[i].visible = u > 0.0 and u < 1.0
			if waves[i].visible:
				var out := 1.0 - pow(1.0 - minf(u * 2.2, 1.0), 2.5)   # 0.18초 만에 다 밀려나고 나머지는 흩어진다
				waves[i].transform = Transform3D(Basis(Vector3.BACK, deg_to_rad(w[3])).scaled(Vector3.ONE * reach * lerpf(w[0], w[1], out)), Y * w[2] + near)
				waves[i].set_instance_shader_parameter(&"t", u)
	step.call(0.0)
	var tw := root.create_tween()
	tw.tween_method(step, 0.0, hit + LIFE, hit + LIFE)
	tw.tween_callback(root.queue_free)
	_shock(parent, "shock", origin + d * reach * 0.42 + Y * 0.8 + Geo.view(parent).z * 3.0, reach * 1.3, 0.24, hit - 0.03)
	for k in 5:
		var out := d.rotated(Y, deg_to_rad(angle) * ((k + 0.5) / 5.0 - 0.5))
		var puff: GPUParticles3D = PRO.emitter(parent, "quake_dust", Transform3D(PRO._dir_basis(Y.cross(out), out + Y * 0.3), origin + out * reach * 0.55 + Y * 0.3), 0.5, 5, 0.9, Vector2(2.0, 3.6), Vector2(4.0, 9.0), 0.0, 14.0, 0.0, hit - 0.02, 1.0, Vector2.ZERO, 7.0)
		puff.material_override = SWEEP._dust()
	PRO.emitter(parent, "rock", Transform3D(PRO._dir_basis(Y.cross(d), d * 0.7 + Y), origin + d * reach * 0.5 + Y * 0.3), reach * 0.3, 22, 0.7, Vector2(0.2, 0.5), Vector2(6.0, 12.0), 22.0, 38.0, 0.0, hit - 0.01, 1.0)
	PRO.chunks(parent, origin + d * reach * 0.6 + Y * 0.3, 6, Vector2(0.24, 0.42), Vector2(5.0, 7.5), hit - 0.01, 0.75)
	PRO.flash(parent, origin + d * reach * 0.5 + Y * 1.4, Color("ffe0b0"), 1.8, reach + 1.5, 0.02, 0.16, hit - 0.04)


static func _shock(parent: Node, kind: String, at: Vector3, size: float, seconds: float, delay: float, mat: ShaderMaterial = null) -> void:
	if _quad == null:
		_quad = QuadMesh.new()
	var card := Geo.make(parent, _quad, &"CrushShock", at, Basis.from_scale(Vector3.ONE * size))
	card.material_override = mat if mat != null else _material(kind)
	card.set_instance_shader_parameter(&"seed", randf())
	card.set_instance_shader_parameter(&"turn", PI / 2.0)
	card.visible = delay <= 0.0
	var tw := card.create_tween()
	if delay > 0.0:
		tw.tween_interval(delay)
		tw.tween_callback(card.show)
	tw.tween_method(func(t: float) -> void: card.set_instance_shader_parameter(&"t", t), 0.0, 1.0, seconds)
	tw.tween_callback(card.queue_free)


## 맞은 적 하나: 칼금 대신 둥근 충격과 바깥으로 튀는 돌가루, 몸은 앞으로 크게 밀렸다 돌아온다.
static func land(parent: Node, target: Node3D, dir: Vector3) -> void:
	var d := Vector3(dir.x, 0.0, dir.z).normalized()
	var at := SWEEP.contact(target, 2.3)
	_shock(parent, "knock", at + Geo.view(parent).z * 0.5, randf_range(4.2, 5.0), 0.24, 0.0)
	SWEEP._sparks(parent, "gold_spark", at, d + Y * 0.4, 6, 0.35, Vector2(6.0, 12.0), 45.0, 0.0)
	PRO.emitter(parent, "rock", Transform3D(PRO._dir_basis(Y.cross(d), d + Y * 0.8), at), 0.3, 6, 0.5, Vector2(0.1, 0.22), Vector2(4.0, 8.0), 18.0, 40.0, 0.0, 0.0, 1.0)
	SWEEP.react(parent, target, d * 0.85)


static func warm(parent: Node, at: Vector3, target: Node3D) -> void:
	play(parent, at, Vector3.RIGHT, 5.2, 110.0, 0.18)
	land(parent, target, Vector3.RIGHT)
