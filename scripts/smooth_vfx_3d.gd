extends RefCounted
class_name SmoothVfx3D
## 2026-12-14 시험: 도트를 뺀 화면(픽셀 카메라 끔 + 글로우 켬)에 맞춘 매끈한 3D 스킬 이펙트. 메테오 하나로 먼저 비교한다.
## 참고 게임(Triangle Strategy·Songs of Conquest)처럼 파티클·빛·광채로 만든다. 그림(스프라이트)은 쓰지 않는다.
## shortcut: 전역 스위치. 사용자가 비교 캡처를 보고 방향을 정하면 스킬 표 키로 옮기거나 지운다.
static var enabled := false

const SOFT := preload("res://shaders/vfx_soft_add.gdshader")


## 메테오: 떨어지는 동안(delay) 경고 원과 붉은 달아오름, 불꼬리를 단 바위가 비스듬히 떨어지고, 닿으면 섬광·불덩이·충격파·불씨·연기·구덩이.
static func meteor(center: Vector3, radius: float, delay: float, parent: Node) -> void:
	var tree := parent.get_tree()
	ElementSkills3D._ground_patch(center, radius, parent, ElementSkills3D._patch_tex(), Color(1.0, 0.35, 0.08), 0.35, maxf(delay, 0.1), 0.05, 0.2)
	ElementSkills3D._effect_light(center, Color(1.0, 0.35, 0.1), 3.0, radius * 1.4, delay, 0.05, parent)
	# 떨어지는 바위: 오른쪽 위에서 비스듬히
	var start := center + Vector3(radius * 1.2, 18.0, -radius * 0.6)
	var rock := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = radius * 0.16
	sphere.height = radius * 0.32
	var rm := StandardMaterial3D.new()
	rm.albedo_color = Color(0.18, 0.1, 0.07)
	rm.emission_enabled = true
	rm.emission = Color(1.0, 0.35, 0.05)
	rm.emission_energy_multiplier = 2.5
	sphere.material = rm
	rock.mesh = sphere
	parent.add_child(rock)
	rock.global_position = start
	var trail := _burst(parent, start, 60, 0.5, Color(1.0, 0.55, 0.15), Color(0.45, 0.05, 0.0, 0.0), radius * 0.22, 0.0, Vector3.ZERO, 0.0, false)
	trail.reparent(rock)
	trail.position = Vector3.ZERO
	var tw := rock.create_tween()
	tw.tween_property(rock, "global_position", center + Vector3.UP * 0.3, maxf(delay, 0.1)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(rock.queue_free)
	tree.create_timer(maxf(delay, 0.1)).timeout.connect(_impact.bind(center, radius, parent))


static func _impact(center: Vector3, radius: float, parent: Node) -> void:
	if not is_instance_valid(parent):
		return
	ElementSkills3D._effect_light(center, Color(1.0, 0.6, 0.25), 22.0, radius * 3.0, 0.03, 1.2, parent)
	ElementSkills3D._screen_wash(parent, Color(1.0, 0.5, 0.2), 0.18, 0.5)
	# 섬광(크고 짧게) · 불덩이(주황→빨강) · 불씨(빠르게 사방) · 연기(천천히 위로)
	_burst(parent, center + Vector3.UP * 1.0, 6, 0.18, Color(1.0, 0.95, 0.8), Color(1.0, 0.6, 0.2, 0.0), radius * 1.4, 0.0, Vector3.ZERO, 1.0, true)
	_burst(parent, center + Vector3.UP * 0.8, 90, 0.9, Color(1.0, 0.7, 0.25), Color(0.6, 0.08, 0.02, 0.0), radius * 0.55, radius * 1.8, Vector3(0, 2.0, 0), 1.0, true)
	_burst(parent, center + Vector3.UP * 0.5, 140, 1.1, Color(1.0, 0.8, 0.4), Color(1.0, 0.3, 0.05, 0.0), radius * 0.06, radius * 4.0, Vector3(0, -6.0, 0), 0.95, true)
	var smoke := _burst(parent, center + Vector3.UP * 1.0, 40, 2.4, Color(0.35, 0.28, 0.24, 0.55), Color(0.2, 0.18, 0.17, 0.0), radius * 0.6, radius * 0.6, Vector3(0, 1.5, 0), 0.8, true)
	((smoke.draw_pass_1 as QuadMesh).material as ShaderMaterial).set_shader_parameter("intensity", 0.6)  # 연기는 빛나지 않게
	_shockwave(center, radius, parent)
	ElementSkills3D._ground_patch(center, radius * 0.6, parent, ElementSkills3D._patch_tex(), Color(0.08, 0.05, 0.03), 1.0, 0.1, 2.5, 1.2)
	ElementSkills3D._ground_patch(center + Vector3.UP * 0.01, radius * 0.4, parent, ElementSkills3D._patch_tex(), Color(1.0, 0.45, 0.1), 0.9, 0.08, 0.6, 1.0)


## 한 번 터지는 입자 덩어리. one_shot=false면 계속 나오는 꼬리.
static func _burst(parent: Node, pos: Vector3, amount: int, life: float, c0: Color, c1: Color, size: float, speed: float, gravity: Vector3, explosive: float, one_shot: bool) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 180.0
	pm.initial_velocity_min = speed * 0.4
	pm.initial_velocity_max = speed
	pm.damping_min = speed * 0.8
	pm.damping_max = speed * 1.2
	pm.gravity = gravity
	pm.scale_min = 0.6
	pm.scale_max = 1.3
	var g := Gradient.new()
	g.set_color(0, c0)
	g.set_color(1, c1)
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_ramp = gt
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.5))
	curve.add_point(Vector2(0.3, 1.0))
	curve.add_point(Vector2(1, 0.7))
	var ct := CurveTexture.new()
	ct.curve = curve
	pm.scale_curve = ct
	p.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	var m := ShaderMaterial.new()
	m.shader = SOFT
	quad.material = m
	p.draw_pass_1 = quad
	p.amount = amount
	p.lifetime = life
	p.one_shot = one_shot
	p.explosiveness = explosive
	p.local_coords = false
	parent.add_child(p)
	p.global_position = pos
	p.emitting = true
	if one_shot:
		p.finished.connect(p.queue_free)
	return p


## 땅을 따라 퍼지는 빛나는 고리.
static func _shockwave(center: Vector3, radius: float, parent: Node) -> void:
	var torus := TorusMesh.new()
	torus.inner_radius = 0.9
	torus.outer_radius = 1.0
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = Color(1.0, 0.6, 0.25, 1.0)
	torus.material = m
	var ring := MeshInstance3D.new()
	ring.mesh = torus
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(ring)
	ring.global_position = center + Vector3.UP * 0.2
	ring.scale = Vector3(0.3, 0.15, 0.3)
	var tw := ring.create_tween()
	tw.tween_property(ring, "scale", Vector3(radius * 1.3, 0.3, radius * 1.3), 0.45).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.parallel().tween_property(m, "albedo_color:a", 0.0, 0.45)
	tw.tween_callback(ring.queue_free)
