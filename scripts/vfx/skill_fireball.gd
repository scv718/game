extends RefCounted
## 화염구(f_fireball) 전용 그림(2026-12-25). 피해·판정·날아가는 시간은 ElementSkills3D 그대로이고 여기는 보이는 것만 맡는다.
## 흐름: 지팡이 끝에 불덩이가 모임(skill_gather.gd) → 덩어리 불꼬리를 끌며 날아감 → 판정 원(2.5m)만 한 짧은 폭발 → 그을린 땅에 불씨.
## 가장 자주 나오는 기본 기술이라 폭발은 메테오의 재료를 작게, 짧게, 몇 장만 빌려 쓴다. 결정과 비교: D:/game-art/hero-skills-20261224/NEXT1.md
const PRO := preload("res://scripts/vfx/skill_pro.gd")
const Geo := preload("res://scripts/vfx/skill_geometry.gd")
const SWEEP := preload("res://scripts/vfx/skill_sweep.gd")
const METEOR := preload("res://scripts/vfx/skill_meteor.gd")
const BALL := preload("res://shaders/skill_fireball.gdshader")
const Y := Vector3.UP
const SIZE := 0.62   # 불덩이 반지름(m)
const LIFE := 1.7    # 그을린 땅까지 모두 사라지는 시간
static var _quad: QuadMesh
static var _water: ShaderMaterial


static func ball_mesh() -> QuadMesh:
	if _quad == null:
		var m := ShaderMaterial.new()
		m.shader = BALL
		m.render_priority = 12
		m.set_shader_parameter(&"noise", preload("res://assets/vfx/pro/dissolve.png"))
		_quad = QuadMesh.new()
		_quad.size = Vector2(9.0, 5.0)
		_quad.center_offset = Vector3(-2.4, 0.0, 0.0)
		_quad.material = m
	return _quad


## 물탄(w_bolt): 같은 덩어리 모양에 흰 거품 가장자리와 짙은 물속
static func water_material() -> ShaderMaterial:
	if _water == null:
		_water = (ball_mesh().material as ShaderMaterial).duplicate()
		var colors := {&"c_edge": Vector3(0.8, 0.97, 1.0), &"c_outer": Vector3(0.12, 0.62, 0.98), &"c_inner": Vector3(0.03, 0.3, 0.78), &"c_core": Vector3(0.3, 0.76, 1.0), &"c_halo": Vector3(0.05, 0.4, 0.9)}
		for key in colors:
			_water.set_shader_parameter(key, colors[key])
	return _water


## 기존 탄(flight)은 경로만 맡기고 숨긴다. 불덩이가 그 자리를 따라간다.
static func fly(parent: Node, flight: MeshInstance3D, seconds: float, water := false) -> void:
	flight.visible = false
	var ball := Geo.make(parent, ball_mesh(), &"FireballFlight", flight.global_position, flight.global_basis.orthonormalized().scaled(Vector3.ONE * SIZE))
	ball.set_instance_shader_parameter(&"seed", randf())
	var size := SIZE * (1.3 if water else 1.0)
	var length := 0.3 if water else 1.0   # 물은 꼬리가 짧아야 불로 보이지 않는다
	var light := OmniLight3D.new()
	light.light_color = Color("5ab8ff") if water else Color("ff8a38")
	light.light_energy = 1.5
	light.omni_range = 5.0
	ball.add_child(light)
	if water:
		ball.material_override = water_material()
	var embers: GPUParticles3D = PRO.emitter(parent, "spray_drop" if water else "ember", ball.global_transform.orthonormalized(), 0.3, 16, 0.4, Vector2(0.09, 0.17), Vector2(0.4, 1.4), 1.5, 180.0, seconds)
	# 탄이 먼저 지워져도 오류가 나지 않게 약하게 잡는다(HITCH.md)
	var path: WeakRef = weakref(flight)
	var sparks: WeakRef = weakref(embers)
	var step := func(now: float) -> void:
		var f := path.get_ref() as Node3D
		if f == null:
			return
		ball.global_transform = Transform3D(f.global_basis.orthonormalized().scaled(Vector3.ONE * size), f.global_position)
		ball.set_instance_shader_parameter(&"now", now)
		ball.set_instance_shader_parameter(&"tail", length * smoothstep(0.0, 0.14, now))
		var e := sparks.get_ref() as Node3D
		if e != null:
			e.global_position = f.global_position
	step.call(0.0)
	var tw := ball.create_tween()
	tw.tween_method(step, 0.0, seconds, seconds)
	tw.tween_callback(ball.queue_free)


static func burst(parent: Node, center: Vector3, radius: float) -> void:
	METEOR._ensure_meshes()
	var fx := METEOR.new()
	fx.name = &"FireballBurst"
	fx.process_mode = Node.PROCESS_MODE_PAUSABLE
	parent.add_child(fx)
	fx.set_process(false)   # 운석 갱신은 쓰지 않는다
	fx.global_position = center
	fx._radius = radius
	fx._view = Geo.view(fx)
	var at := center + Y * 1.3 + fx._view.z * 0.6
	fx._flip(0, &"FireballFlash", at + fx._view.z * 0.4, radius * 1.25, 0.085, 5.0, 10.0, 1.0, randf() * TAU, 0.0)
	fx._flip(1, &"FireballCloud", at, radius * 1.45, 0.36, 8.0, 23.0, 0.0, randf() * TAU, 0.02)
	fx._blast(center + Y * 0.1)
	var rng := RandomNumberGenerator.new()
	var rays: Array[Dictionary] = []
	for i in 34:   # 둥근 공으로 보이지 않게 윤곽을 찢는다
		var far := pow(rng.randf(), 1.6)
		fx._ray(rays, rng.randf() * TAU, rng.randf_range(0.3, 0.62), lerpf(0.26, 0.82, far), rng.randf_range(0.14, 0.26), rng.randf_range(0.0, 0.08), rng.randf_range(0.18, 0.34), rng.randf_range(0.1, 0.35), rng.randf_range(0.5, 1.1), 0.0, 1.0, rng)
	fx._spawn_rays(rays, at)
	PRO.ground(parent, "scorch", center + Y * 0.2, Basis(Y, randf() * TAU).scaled(Vector3.ONE * radius * 1.9), LIFE, 0.06, 0.5, 0.0, Color(0.13, 0.08, 0.05, 0.6))
	PRO.ground(parent, "crack", center + Y * 0.22, Basis(Y, randf() * TAU).scaled(Vector3.ONE * radius * 1.5), LIFE, 0.05, 0.75, 0.0, Color(0.1, 0.05, 0.03, 0.7))
	# 공용 불씨는 가장자리가 딱 잘려 멀리서 흰 점으로 보인다 → 부드러운 주황
	for e: GPUParticles3D in [
			PRO.emitter(parent, "ember", Transform3D(Basis.IDENTITY, center + Y * 0.6), radius * 0.35, 18, 0.7, Vector2(0.16, 0.3), Vector2(3.0, 6.5), 7.0, 60.0, 0.0, 0.0, 1.0),
			PRO.emitter(parent, "ember", Transform3D(Basis.IDENTITY, center + Y * 0.3), radius * 0.55, 8, 0.8, Vector2(0.12, 0.22), Vector2(0.6, 1.4), -0.6, 25.0, 0.8, 0.25)]:
		e.material_override = SWEEP._tuned("ember", {&"edge_soft": 0.9, &"c_mid": Color("ff9a30"), &"c_high": Color("ffc860")}, 22)
	fx.get_tree().create_timer(1.0, false).timeout.connect(fx.queue_free)


static func warm(parent: Node, at: Vector3) -> void:
	fly(parent, Geo.make(parent, ball_mesh(), &"FireballPath", at, Basis.IDENTITY), 0.2)
	burst(parent, at, 2.5)
