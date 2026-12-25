extends RefCounted

## 2026-12-23 상용 게임식 스킬 이펙트 재료 한 벌(사용자: "상용게임에서 사용하는 방식으로").
## 연속 그림 입자(GPUParticles3D) · 바닥 자국 판 · 재질/과정 공유(처음 쓸 때 멈칫 방지).
## 그림 원본과 다시 만드는 방법: D:/game-art/skill-vfx-pro-20261223/README.md
const FLIP := preload("res://shaders/skill_pro_flipbook.gdshader")
const GROUND := preload("res://shaders/skill_pro_ground.gdshader")
const DIR := "res://assets/vfx/pro/"
const VOL := preload("res://scripts/vfx/skill_pro_vol.gd")
const FIRE := [Color("4a0a0c"), Color("e8401a"), Color("ff9a26"), Color("fff0a0")]
const SMOKE := [Color("33272a"), Color("5e5150"), Color("837571"), Color("a89b93")]
const MIST := [Color("1f5f86"), Color("5fb8e0"), Color("9fdcf4"), Color("d8f4ff")]
const FOAM := [Color("8fc9dc"), Color("c9ecf6"), Color("eefaff"), Color("ffffff")]
const TRAIL := [Color("2c6f93"), Color("4f97ba"), Color("86c3dc"), Color("c2e6f2")]  # v3 물안개 꼬리(흰색 대신 청록 안개)
const SPRAY := [Color("5aa8cf"), Color("86c8e6"), Color("bfe6f6"), Color("eefaff")]  # v2 3차: 짙은 바깥색이 솜뭉치 테두리처럼 보였다
const WATER := [Color("124a78"), Color("2b8fcf"), Color("6fd2f2"), Color("e8fbff")]
# shortcut: 전후 비교 촬영용 스위치(true면 예전 이펙트). 사용자가 새 방식을 확정하면 예전 경로와 함께 지운다.
static var legacy := false
static var _mats := {}
static var _procs := {}
static var _quad: QuadMesh
static var _live_flashes := 0
static var _shake_until_ms := 0


## kind: flame · burst · smoke · mist · dust · ember · drop · spray(진행 방향으로 찢긴 물보라) · spray_drop · foam(흰 물살)
static func material(kind: String) -> ShaderMaterial:
	if _mats.has(kind):
		return _mats[kind]
	var m := ShaderMaterial.new()
	m.shader = FLIP
	m.render_priority = 11  # PixelView3D 외곽선 패스(0)와 기존 이펙트(10) 위
	var sheet: String = {"flame": "flame", "burst": "explosion_heat", "smoke": "smoke", "mist": "smoke", "spray": "smoke", "foam": "smoke", "trail": "smoke", "speedline": "smoke", "splash": "smoke", "veil": "smoke", "quake_dust": "smoke", "frost_mist": "smoke", "dust": "dust"}.get(kind, "bits")
	m.set_shader_parameter(&"sheet", load(DIR + sheet + ".png"))
	var colors: Array = FIRE
	match kind:
		"flame":
			m.set_shader_parameter(&"loop_frames", true)
			m.set_shader_parameter(&"bottom_pivot", 1.0)
			m.set_shader_parameter(&"erode_from", 0.45)
		"burst":
			m.set_shader_parameter(&"erode_from", 0.3)
		"smoke", "dust":
			m.set_shader_parameter(&"mode", 1)
			colors = SMOKE
			m.set_shader_parameter(&"rim", 0.06)
			m.set_shader_parameter(&"erode_from", 0.35)
		"mist":
			m.set_shader_parameter(&"mode", 1)
			colors = MIST
			m.set_shader_parameter(&"rim", 0.0)           # v2 4차: 테두리+불투명이면 파도 뒤에 솜뭉치로 떨어져 보였다
			m.set_shader_parameter(&"erode_from", 0.2)
			m.set_shader_parameter(&"opacity", 0.38)
		"ember":
			m.set_shader_parameter(&"mode", 2)
			m.set_shader_parameter(&"bit", 0)
			m.set_shader_parameter(&"rim", 0.0)
			m.set_shader_parameter(&"soft", 0.05)
			colors = [Color("ff6a1a"), Color("ffb040"), Color("ffe080"), Color("fff6d0")]
		"spray":
			m.set_shader_parameter(&"mode", 1)
			colors = SPRAY
			m.set_shader_parameter(&"rim", 0.0)          # 테두리 없이: 테두리가 있으면 흰 타원 조각처럼 보였다
			m.set_shader_parameter(&"erode_from", 0.08)  # v2 3차: 처음부터 찢겨 얇은 물막처럼
			m.set_shader_parameter(&"streak", 0.9)       # 길게 늘이면 떨어진 고드름처럼 보였다(v1)
			m.set_shader_parameter(&"opacity", 0.6)
		"trail", "speedline":
			# v3: 진행 방향으로 길게 늘어지는 물안개 꼬리 / 바닥 속도선(솜 조각 대신)
			m.set_shader_parameter(&"mode", 1)
			colors = TRAIL if kind == "trail" else FOAM
			m.set_shader_parameter(&"rim", 0.0)
			m.set_shader_parameter(&"erode_from", 0.15 if kind == "trail" else 0.3)
			m.set_shader_parameter(&"streak", 1.6 if kind == "trail" else 7.0)   # v3 2차: 가늘고 밝으면 흰 빗살처럼 보였다 → 넓고 어둡고 옅게 겹친다
			m.set_shader_parameter(&"opacity", 0.32 if kind == "trail" else 0.4)
			if kind == "trail":
				m.set_shader_parameter(&"edge_soft", 0.7)   # v3 3차: 또렷한 가장자리면 조각마다 떨어진 빗살로 보였다 → 번져 이어진 안개
		"foam":
			m.set_shader_parameter(&"mode", 1)
			colors = FOAM
			m.set_shader_parameter(&"rim", 0.0)
			m.set_shader_parameter(&"erode_from", 0.12)   # v2 2차: 늦게 녹으면 솜뭉치(팝콘)처럼 보였다 → 일찍부터 찢긴다
			m.set_shader_parameter(&"opacity", 0.8)
		"spray_drop":
			m.set_shader_parameter(&"mode", 2)
			m.set_shader_parameter(&"bit", 1)
			m.set_shader_parameter(&"rim", 0.12)
			m.set_shader_parameter(&"soft", 0.05)
			m.set_shader_parameter(&"streak", 2.5)
			colors = WATER
		"splash":
			# v4: 내려찍힐 때 터지는 큰 물덩이(물빛 몸에 밝은 가장자리, 테두리 없이)
			m.set_shader_parameter(&"mode", 1)
			colors = [Color("0b3358"), Color("185586"), Color("3a8fbf"), Color("9fdcef")]  # 흰색이 많으면 얼음 조각처럼 보였다
			m.set_shader_parameter(&"rim", 0.0)
			m.set_shader_parameter(&"erode_from", 0.1)    # v4 2차: 늦게 녹으면 떨어지는 동안 얼음 조각처럼 남았다
			m.set_shader_parameter(&"edge_soft", 0.4)   # 또렷한 모서리면 얼음덩이처럼 보였다(v4 3차)
			m.set_shader_parameter(&"opacity", 0.9)
		"veil":
			# v4 2차(참고 FF7R): 내려찍는 순간 몸통을 덮는 부드러운 흰 청록 물안개(딱딱한 물덩이는 얼음처럼 보였다)
			m.set_shader_parameter(&"mode", 1)
			colors = [Color("2c6f93"), Color("5fa9c9"), Color("a6dcec"), Color("e6f7fc")]  # 흰색이 많고 작으면 솜뭉치처럼 보였다(v4e)
			m.set_shader_parameter(&"rim", 0.0)
			m.set_shader_parameter(&"erode_from", 0.2)
			m.set_shader_parameter(&"edge_soft", 1.0)
			m.set_shader_parameter(&"opacity", 0.5)
		"frost_mist":  # 4묶음: 얼음 냉기(바닥에 낮게 깔리는 흰 하늘색 안개)
			m.set_shader_parameter(&"mode", 1)
			colors = [Color("4d7fa6"), Color("8fbfe0"), Color("cfe8f7"), Color("f4fbff")]
			m.set_shader_parameter(&"rim", 0.0)
			m.set_shader_parameter(&"erode_from", 0.2)
			m.set_shader_parameter(&"edge_soft", 1.0)
			m.set_shader_parameter(&"opacity", 0.45)
		"ice_chip":  # 4묶음: 깨져 튀는 얼음 조각(모난 조각, 밝은 하늘색)
			m.set_shader_parameter(&"mode", 2)
			m.set_shader_parameter(&"bit", 2)
			m.set_shader_parameter(&"rim", 0.35)
			m.set_shader_parameter(&"soft", 0.05)
			colors = [Color("3d78b0"), Color("7fc0ea"), Color("c8ecff"), Color("ffffff")]
		"spark":
			# 1묶음 방전: 사방으로 튀는 보랏빛 전기 불티(진행 방향으로 늘인 작은 조각)
			m.set_shader_parameter(&"mode", 2)
			m.set_shader_parameter(&"bit", 0)
			m.set_shader_parameter(&"rim", 0.0)
			m.set_shader_parameter(&"soft", 0.05)
			m.set_shader_parameter(&"streak", 4.0)
			colors = [Color("6a3cff"), Color("a98bff"), Color("e2d6ff"), Color("ffffff")]
		"meteor_spark":
			# 메테오 5차: 바깥으로 길게 튀는 불티. 4차까지 흰 네모로 보인 원인: 작은 조각 그림(bits.png) 칸 2가 진짜 네모(돌)이고,
			# 칸 0 마름모도 가장자리를 딱 잘라(edge_soft 0.05) 가장 밝은 색(c_high, 거의 흰색)으로 칠해 멀리서 흰 네모·마름모가 됐다.
			# → 마름모 칸을 부드러운 가장자리(edge_soft 0.9)로 진행 방향으로 아주 길게 늘이고, 가장 밝은 색도 노랑으로 둔다.
			m.set_shader_parameter(&"mode", 2)
			m.set_shader_parameter(&"bit", 0)
			m.set_shader_parameter(&"rim", 0.0)
			m.set_shader_parameter(&"soft", 0.05)
			m.set_shader_parameter(&"streak", 10.0)
			m.set_shader_parameter(&"edge_soft", 0.9)
			colors = [Color("8a1a05"), Color("ff5a10"), Color("ff9a2a"), Color("ffd870")]
			m.render_priority = 25   # 불구름 판(20, 깊이 안 씀)에 가려 안 보였다 → 그 위에
		"gold_spark", "iron_spark", "steel_spark":   # 6묶음 전설: 진행 방향으로 늘인 가는 불티
			m.set_shader_parameter(&"mode", 2)
			m.set_shader_parameter(&"bit", 0)
			m.set_shader_parameter(&"rim", 0.0)
			m.set_shader_parameter(&"soft", 0.05)
			m.set_shader_parameter(&"streak", 4.0)
			colors = {"gold_spark": [Color("b8741a"), Color("f0b03a"), Color("ffe08a"), Color("fffbe8")],
					"iron_spark": [Color("5a0c08"), Color("c0301a"), Color("ff8a4a"), Color("ffe0c0")],
					"steel_spark": [Color("4a6a9a"), Color("9ab8e0"), Color("e0ecff"), Color("ffffff")]}[kind]
		"quake_dust":
			# 1묶음 어스퀘이크: 땅에서 밀려 나가는 묵직한 흙먼지(회색 연기보다 누런 흙빛)
			m.set_shader_parameter(&"mode", 1)
			colors = [Color("3b2c1e"), Color("6b5338"), Color("98805e"), Color("c2ad88")]
			m.set_shader_parameter(&"rim", 0.0)
			m.set_shader_parameter(&"erode_from", 0.3)
			m.set_shader_parameter(&"edge_soft", 0.5)
			m.set_shader_parameter(&"opacity", 0.8)
		"rock":
			# v4: 내려찍힌 땅에서 튀는 흙·돌 조각(bits 칸 2 = 모난 조각)
			m.set_shader_parameter(&"mode", 2)
			m.set_shader_parameter(&"bit", 2)
			m.set_shader_parameter(&"rim", 0.15)
			m.set_shader_parameter(&"soft", 0.05)
			colors = [Color("2a2018"), Color("5a4634"), Color("8a6f52"), Color("b39a78")]
		"leaf":  # 3묶음: 바람에 뜯겨 날리는 풀잎·흙 조각
			m.set_shader_parameter(&"mode", 2)
			m.set_shader_parameter(&"bit", 1)
			m.set_shader_parameter(&"rim", 0.1)
			m.set_shader_parameter(&"soft", 0.1)
			colors = [Color("3d4a1e"), Color("6b7f2e"), Color("a3b55a"), Color("d8e3a0")]
		"drop":
			m.set_shader_parameter(&"mode", 2)
			m.set_shader_parameter(&"bit", 1)
			m.set_shader_parameter(&"rim", 0.12)
			m.set_shader_parameter(&"soft", 0.05)
			colors = WATER
	for i in 4:
		m.set_shader_parameter([&"c_edge", &"c_low", &"c_mid", &"c_high"][i], colors[i])
	_mats[kind] = m
	return m


## 입자 하나 묶음. shape: [반지름, 안쪽 반지름] 고리 / Vector3 상자 반폭 / 숫자 구.
## velocity: 위(+)로 솟는 속도, spread: 옆으로 퍼짐(도), gravity: 아래로 당김.
static func emitter(parent: Node, kind: String, at: Transform3D, shape: Variant, amount: int, lifetime: float,
		size: Vector2, velocity: Vector2, gravity := 0.0, spread := 25.0, emit_for := 0.0, delay := 0.0,
		explosive := 0.0, radial := Vector2.ZERO, damping := 0.0) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.name = &"ProVfx_" + kind
	var key := "%s|%s|%s|%s|%s|%s|%s|%s|%s" % [kind, shape, lifetime, size, velocity, gravity, spread, radial, damping]
	var pm: ParticleProcessMaterial = _procs.get(key)
	if pm == null:
		pm = ParticleProcessMaterial.new()
		if shape is Array:
			pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
			pm.emission_ring_axis = Vector3.UP
			pm.emission_ring_radius = shape[0]
			pm.emission_ring_inner_radius = shape[1]
			pm.emission_ring_height = 0.05
		elif shape is Vector3:
			pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
			pm.emission_box_extents = shape
		else:
			pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
			pm.emission_sphere_radius = float(shape)
		pm.direction = Vector3.UP
		pm.spread = spread
		pm.initial_velocity_min = velocity.x
		pm.initial_velocity_max = velocity.y
		pm.gravity = Vector3(0, -gravity, 0)
		pm.scale_min = size.x
		pm.scale_max = size.y
		pm.radial_velocity_min = radial.x   # v2: 가운데에서 바깥으로 굴러 나가는 흙먼지 덩어리 등
		pm.radial_velocity_max = radial.y
		pm.damping_min = damping
		pm.damping_max = damping
		pm.anim_speed_min = 1.0
		pm.anim_speed_max = 1.0
		if kind == "flame":
			pm.anim_offset_max = 1.0
			pm.anim_speed_min = 1.4
			pm.anim_speed_max = 2.0
		if kind in ["spray", "spray_drop", "trail", "speedline", "spark", "gold_spark", "iron_spark", "steel_spark", "meteor_spark"]:
			pm.particle_flag_align_y = true  # 입자 Y축 = 진행 방향 → 셰이더가 그 방향으로 늘인다
		if kind in ["smoke", "mist", "dust", "burst", "spray", "foam", "trail", "speedline", "splash", "veil", "quake_dust", "frost_mist"]:
			pm.angle_min = -180.0
			pm.angle_max = 180.0
			var grow := Curve.new()
			grow.add_point(Vector2(0, 0.55))
			grow.add_point(Vector2(1, 1.0))
			var ct := CurveTexture.new()
			ct.curve = grow
			pm.scale_curve = ct
		var fade := Gradient.new()
		fade.set_color(0, Color(1, 1, 1, 1))
		fade.set_color(1, Color(1, 1, 1, 1))
		if kind in ["ember", "drop", "spray_drop", "spray", "trail", "speedline", "spark", "leaf", "ice_chip", "meteor_spark"]:
			fade.set_color(1, Color(1, 1, 1, 0))
		var gt := GradientTexture1D.new()
		gt.gradient = fade
		pm.color_ramp = gt
		_procs[key] = pm
	p.process_material = pm
	if _quad == null:
		_quad = QuadMesh.new()
	p.draw_pass_1 = _quad
	p.material_override = material(kind)
	p.amount = amount
	p.lifetime = lifetime
	p.explosiveness = explosive
	p.randomness = 0.4
	p.one_shot = emit_for <= 0.0
	p.local_coords = false
	p.fixed_fps = 0
	p.interpolate = true
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-12, -2, -12), Vector3(24, 14, 24))
	p.emitting = false
	parent.add_child(p)
	p.global_transform = at
	p.add_to_group(&"skill_vfx_3d")
	var tree := parent.get_tree()
	# 일시정지·배속을 따르는 타이머로 켜고 끈다.
	# 장면이 먼저 지워져도 오류가 나지 않게 입자를 약하게 잡는다(타이머는 노드에 묶이지 않음).
	var ref: WeakRef = weakref(p)
	var start := func():
		var q: GPUParticles3D = ref.get_ref() as GPUParticles3D
		if q:
			q.emitting = true
	if delay > 0.0:
		tree.create_timer(delay, false).timeout.connect(start)
	else:
		start.call()
	var stop_at := delay + maxf(emit_for, 0.05)
	if emit_for > 0.0:
		tree.create_timer(stop_at, false).timeout.connect(func():
			var q: GPUParticles3D = ref.get_ref() as GPUParticles3D
			if q:
				q.emitting = false)
	tree.create_timer(stop_at + lifetime + 0.1, false).timeout.connect(p.queue_free)
	return p


## 바닥 자국 판. life초 동안 age 0→1로 녹아 사라진다. reveal초 동안 가운데에서 바깥으로 드러난다.
static func ground(parent: Node, kind: String, center: Vector3, axes: Basis, life: float, reveal := 0.15,
		glow_until := 0.5, delay := 0.0, base := Color(0.08, 0.04, 0.03, 0.85), glow := Color(1.0, 0.45, 0.08), hot := Color(1.0, 0.9, 0.5)) -> MeshInstance3D:
	var key := "g|%s|%s|%s|%s|%s" % [kind, glow_until, base, glow, hot]
	var m: ShaderMaterial = _mats.get(key)
	if m == null:
		m = ShaderMaterial.new()
		m.shader = GROUND
		m.render_priority = 10
		m.set_shader_parameter(&"mark", load(DIR + "decal_" + kind + ".png"))
		m.set_shader_parameter(&"dissolve", load(DIR + "dissolve.png"))
		m.set_shader_parameter(&"glow_until", glow_until)
		m.set_shader_parameter(&"c_base", base)
		m.set_shader_parameter(&"c_glow", glow)
		m.set_shader_parameter(&"c_hot", hot)
		_mats[key] = m
	if _quad == null:
		_quad = QuadMesh.new()
	var mi := MeshInstance3D.new()
	mi.name = &"ProGround_" + kind
	mi.mesh = _quad
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	# 쿼드는 XY 평면 → 땅에 눕힌다.
	mi.global_transform = Transform3D(axes * Basis(Vector3.RIGHT, -PI / 2), center)
	mi.set_instance_shader_parameter(&"stretch", Vector2(axes.x.length(), axes.z.length()) / 4.0)
	mi.set_instance_shader_parameter(&"reveal", 0.0 if reveal > 0.0 else 1.0)
	mi.visible = delay <= 0.0
	mi.add_to_group(&"skill_vfx_3d")
	var tw := mi.create_tween()
	if delay > 0.0:
		tw.tween_interval(delay)
		tw.tween_callback(mi.show)
	if reveal > 0.0:
		tw.tween_method(func(v: float): mi.set_instance_shader_parameter(&"reveal", v), 0.0, 1.0, reveal)
	tw.tween_method(func(v: float): mi.set_instance_shader_parameter(&"age", v), 0.0, 1.0, life)
	tw.tween_callback(mi.queue_free)
	return mi


## 순간 조명(땅과 몸을 잠깐 물들인다). 화면을 하얗게 덮지 않을 만큼만.
static func flash(parent: Node, at: Vector3, color: Color, energy: float, light_range: float, hold: float, fall: float, delay := 0.0) -> void:
	# 여러 명이 동시에 써도 빛이 겹쳐 하얗게 번지지 않게, 이미 켜진 순간 조명 수만큼 나눈다.
	energy /= 1.0 + _live_flashes
	_live_flashes += 1
	var l := OmniLight3D.new()
	l.tree_exiting.connect(func(): _live_flashes -= 1)
	l.light_color = color
	l.omni_range = light_range
	l.omni_attenuation = 1.4
	l.light_energy = 0.0
	l.shadow_enabled = false
	parent.add_child(l)
	l.global_position = at
	var tw := l.create_tween()
	if delay > 0.0:
		tw.tween_interval(delay)
	tw.tween_property(l, "light_energy", energy, 0.06)
	tw.tween_interval(hold)
	tw.tween_property(l, "light_energy", 0.0, fall).set_ease(Tween.EASE_OUT)
	tw.tween_callback(l.queue_free)


## 불장막: 가운데에서 땅이 갈라지며 불붙고(발생) → 둘레에 불길 벽(절정) → 연기 오르며 녹아 꺼짐(사라짐) → 그을린 금(잔상).
## 둘레 불길이 실제 판정 반경 r을 그린다.
static func fire_curtain(parent: Node, center: Vector3, r: float) -> void:
	var y := Vector3.UP
	var at := Transform3D(Basis.IDENTITY, center + y * 0.18)
	ground(parent, "crack", center + y * 0.2, Basis.IDENTITY.scaled(Vector3.ONE * r * 2.3), 2.8, 0.16, 0.55)
	# 시뮬레이션 그림은 칸의 가운데 3분의 1쯤만 차지해 판을 크게 잡는다.
	emitter(parent, "burst", at.translated(y * 0.8), r * 0.22, 6, 0.5, Vector2(5.0, 6.5), Vector2(0.8, 1.8), 0.0, 60.0, 0.0, 0.0, 1.0)
	# 둘레만 높게 타서 범위가 읽히고, 안쪽은 낮은 불씨만 남아 적의 몸짓을 가리지 않는다.
	emitter(parent, "flame", at, [r * 0.99, r * 0.9], 34, 0.7, Vector2(1.3, 2.1), Vector2(0.2, 0.7), 0.0, 8.0, 1.4, 0.04, 0.15)
	emitter(parent, "flame", at, Vector3(r * 0.55, 0.0, r * 0.55), 8, 0.5, Vector2(0.6, 1.0), Vector2(0.1, 0.4), 0.0, 10.0, 0.5)
	emitter(parent, "smoke", at.translated(y * 1.4), [r * 0.95, r * 0.6], 9, 1.7, Vector2(4.5, 6.0), Vector2(1.0, 1.8), 0.0, 12.0, 1.1, 0.35)
	emitter(parent, "ember", at.translated(y * 0.4), [r, 0.0], 44, 1.1, Vector2(0.2, 0.32), Vector2(2.5, 5.0), 1.5, 30.0, 1.4)
	flash(parent, center + y * 1.6, Color("ff7a2a"), 3.0, r * 2.4, 0.2, 0.9)



## 화염 봉쇄: 가운데에서 양옆으로 땅이 갈라지며(발생) 판정 띠 전체에 불길(절정, duration초) → 불길이 잦아들며 녹고
## 연기가 남는다(사라짐) → 식어 가는 금(잔상). 불길은 판정 띠 안에서만 난다.
static func fire_strip(parent: Node, center: Vector3, outward: Vector3, span: float, depth: float, duration: float) -> void:
	var y := Vector3.UP
	var across := y.cross(outward).normalized()
	var face := Basis(across, y, outward)
	var at := Transform3D(face, center + y * 0.18)
	var linger := 0.4  # 모든 조각이 시전 뒤 3.6초 안에 끝난다(skill_vfx_3d 시험: 3.7초 뒤 모두 사라짐)
	# 판정 띠와 같은 크기의 그을음 위에 갈라진 금: 자국 가장자리가 곧 판정 경계.
	ground(parent, "scorch", center + y * 0.19, Basis(across * span * 1.05, y, outward * depth * 1.3), duration + linger, 0.2, 0.0, 0.0,
			Color(0.32, 0.06, 0.02, 1.0))  # 숯불 바닥: 띠 안쪽이 타고 있다는 신호
	ground(parent, "crack", center + y * 0.2, Basis(across * span, y, outward * depth * 1.1), duration + linger,
			0.2, duration / (duration + linger), 0.0, Color(0.06, 0.02, 0.01, 1.0))
	emitter(parent, "burst", at.translated(y * 0.6), Vector3(span * 0.3, 0.0, depth * 0.2), 6, 0.45, Vector2(4.0, 5.5), Vector2(0.6, 1.4), 0.0, 40.0, 0.0, 0.0, 1.0)
	# v2(검토: 불꽃이 띄엄띄엄 서 있음): 판정 띠 앞뒤 가장자리와 가운데에 이어진 불의 벽 세 장(뒤 = 짙은 붉은 몸통, 앞 = 밝은 불, 가운데 = 낮은 불).
	# 땅에서 0.25초에 솟아 duration 동안 타오르고 녹아 꺼진다. 입자 불꽃은 그 위에 결을 더한다.
	var life := duration + 0.2
	var keep := (duration - 0.3) / life
	VOL.shell(parent, VOL.wall(0.12), "fire_body", Transform3D(Basis(across * span * 1.02, y * 2.8, outward), center + outward * depth * 0.4), life, 0.0, 0.0, Vector3(1.0, 0.1, 1.0), 0.25, keep, 1.0)
	VOL.shell(parent, VOL.wall(0.1), "fire", Transform3D(Basis(across * span, y * 2.4, outward), center - outward * depth * 0.4), life, 0.02, 0.0, Vector3(1.0, 0.1, 1.0), 0.25, keep, 1.2)
	VOL.shell(parent, VOL.wall(0.15), "fire", Transform3D(Basis(across * span * 0.98, y * 1.7, outward), center + outward * depth * 0.05), life, 0.05, 0.0, Vector3(1.0, 0.1, 1.0), 0.3, keep, 1.5)
	# 1묶음(참고 Dota2 Jakiro Macropyre): 끊김 없이 이어진 "막는 벽"으로 읽히게 촘촘하게. 앞뒤 가장자리 불길 줄은 높고 빽빽하게(범위),
	# 가운데 줄은 중간 높이로 메워 띠 전체가 한 덩어리로 탄다. 적의 몸은 불 사이로 보이도록 가운데 줄은 가장자리보다 낮다.
	for side in [-1.0, 1.0]:
		emitter(parent, "flame", at.translated(outward * depth * 0.42 * side), Vector3(span * 0.49, 0.0, 0.08), 64, 0.7, Vector2(1.6, 2.4), Vector2(0.2, 0.7), 0.0, 6.0, duration - 0.35, 0.03, 0.1)
	emitter(parent, "flame", at, Vector3(span * 0.47, 0.0, depth * 0.22), 40, 0.55, Vector2(0.9, 1.4), Vector2(0.1, 0.5), 0.0, 10.0, duration - 0.5)
	emitter(parent, "burst", at.translated(y * 0.3), Vector3(span * 0.45, 0.0, depth * 0.2), 10, 0.6, Vector2(2.0, 2.8), Vector2(0.3, 0.8), 0.0, 20.0, duration - 0.6, 0.1)
	emitter(parent, "smoke", at.translated(y * 1.4), Vector3(span * 0.42, 0.0, depth * 0.3), 8, 1.4, Vector2(4.0, 5.5), Vector2(0.9, 1.6), 0.0, 12.0, duration - 1.2, 0.3)
	emitter(parent, "ember", at.translated(y * 0.4), Vector3(span * 0.48, 0.0, depth * 0.4), 34, 1.1, Vector2(0.2, 0.32), Vector2(2.5, 5.0), 1.5, 25.0, duration - 1.0)
	flash(parent, center + y * 1.6, Color("ff7a2a"), 2.4, span * 0.9, duration - 0.4, 0.6)


## ── 해일 v4(2026-12-23, 사용자: "저건 파도가 아니라 해일이잖아 / 높게 ㄱ자로오다가 몬스터를 향해 내려치고 파괴적으로 보여야지") ──
## 흐름: 물벽이 뒤로 빨려 들며 솟음(wait) → "ㄱ"자(곧은 물벽 + 앞으로 크게 꺾인 꼭대기)로 가속하며 달려옴(판정: 앞발이 지나간 적)
## → 적 무리 앞에서 0.1초 머리 위에 걸림 → 꺾인 꼭대기가 0.15초 동안 가속하며 내려찍음 → 닿는 순간 몸통은 터지는 물에 가려 사라지고
## 충격 빛 · 갈라진 땅 · 흙과 돌 · 물기둥 · 사방으로 퍼지는 충격 물결(판정: 범위 안 남은 적 모두). 총 시간(delay+travel)은 그대로.
const WAVE_H := 6.0           # 깊이 16m일 때 높이. 범위에 비례해 커진다(wave_height, 22m → 8.25m)
const WAVE_BOW := 0.8         # 초승달: 양 끝이 가운데보다 높이×0.8만큼 뒤처진다(메시와 판정이 같이 쓴다)
const WAVE_ACCEL := 0.3       # 달림 시간 중 처음 30% 동안 가속(힘을 모았다 확 터져 나감), 이후 최고 속도
const WAVE_REACH := 1.1       # 내려찍을 때 꺾인 꼭대기가 닿는 거리(높이 배율, 앞발 기준)
const WAVE_HANG := 0.05       # 머리 위에 걸려 있는 시간(초). v6: 내려침을 12프레임 보이게 0.1→0.05(합 0.25초는 그대로 = 달림 시점 같음)
const WAVE_SLAM := 0.2        # 내려찍는 시간(초). v6 0.15→0.2
## 겹: [높이 배율, 뒤처짐(m, 달리며 절반으로 줄어 따라붙음), 모양 위상, 솟음 지연 비율]
const WAVE_LAYERS := [[1.0, 0.0, 0.0, 0.0]]   # v6: 뒤 겹이 있으면 옆에서 봉우리가 겹치고 등이 비탈로 보였다 → 한 겹(등은 수직)


static func wave_height(depth: float) -> float:
	return WAVE_H * depth / 16.0


## 가로 위치 r(0 가운데 ~ 1 끝)에서 초승달 앞선이 가운데보다 뒤처진 거리(m). element_skills_3d 판정도 쓴다.
static func wave_lag(r: float, depth: float) -> float:
	var c := clampf(r, 0.0, 1.0)
	return WAVE_BOW * c * c * wave_height(depth)


## 달림 진행(u 0~1) → 앞선 비율(0~1). 처음엔 가속, 이후 등속.
static func _wave_f(u: float) -> float:
	var vmax := 1.0 / (1.0 - WAVE_ACCEL * 0.5)
	if u < WAVE_ACCEL:
		return vmax * u * u / (2.0 * WAVE_ACCEL)
	return minf(1.0, vmax * (u - WAVE_ACCEL * 0.5))


## v3: 마루 뒤로 길게 늘어지는 물안개 꼬리(입자는 조각마다 떨어진 빗살로 보여 이어진 판으로 바꿈). UV.y 0 = 마루, 1 = 꼬리 끝.
const WAKE_SHADER := """shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, blend_mix;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec4 c_low : source_color = vec4(0.17, 0.44, 0.58, 1.0);
uniform vec4 c_high : source_color = vec4(0.80, 0.93, 0.97, 1.0);
uniform float across_repeat = 5.0;
instance uniform float fade = 1.0;
instance uniform float flow = 0.0;
instance uniform float bow = 0.0;
instance uniform float aspect = 0.3;  // 꼬리 길이 / 폭: 결을 가로세로 같은 배율로(길게 늘이면 위에서 빗줄기 커튼처럼 보였다, v4 조사)
void vertex() {
	float x = VERTEX.x * 2.0;
	VERTEX.y -= bow * x * x;
}
void fragment() {
	float ry = UV.y * across_repeat * aspect;
	float n = texture(noise, vec2(UV.x * across_repeat, ry) * 0.5 + vec2(0.0, -flow * 0.4)).g;
	float n2 = texture(noise, vec2(UV.x * across_repeat, ry) * 1.1 + vec2(0.4, -flow * 0.9)).r;
	float body = pow(clamp(1.0 - UV.y, 0.0, 1.0), 1.4) * smoothstep(0.0, 0.08, UV.y);
	float ragged = texture(noise, vec2(UV.y * 1.3 - flow * 0.8, UV.x * 0.5)).r * 0.12;  // 옆 가장자리가 곧은 선으로 보이지 않게
	float ends = smoothstep(0.0, 0.3 + ragged, UV.x) * smoothstep(1.0, 0.7 - ragged, UV.x);
	float m = clamp(n * 0.7 + n2 * 0.5, 0.0, 1.0);
	ALBEDO = mix(c_low.rgb, c_high.rgb, smoothstep(0.35, 0.85, m));
	ALPHA = clamp(body * ends * smoothstep(0.25, 0.75, m) * 0.5 * fade, 0.0, 1.0);
}
"""
const SHADOW_SHADER := """shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, blend_mix;
uniform vec4 tint : source_color = vec4(0.01, 0.03, 0.08, 0.75);
instance uniform float fade = 1.0;
void fragment() {
	float near = pow(clamp(1.0 - UV.y, 0.0, 1.0), 1.6);  // UV.y가 1을 살짝 넘으면 pow(음수)=NaN → 빛번짐 흰 띠(v2 1차)
	float ends = smoothstep(0.0, 0.12, UV.x) * smoothstep(1.0, 0.88, UV.x);
	ALBEDO = tint.rgb;
	ALPHA = tint.a * near * ends * fade;
}
"""


static func _dir_basis(across: Vector3, dir: Vector3) -> Basis:
	var d := dir.normalized()
	var x := (across - d * across.dot(d)).normalized()
	return Basis(x, d, x.cross(d))


static func _wave_wake(parent: Node, half: float) -> MeshInstance3D:
	var m: ShaderMaterial = _mats.get("wave_wake")
	if m == null:
		var sh := Shader.new()
		sh.code = WAKE_SHADER
		m = ShaderMaterial.new()
		m.shader = sh
		m.render_priority = 11
		m.set_shader_parameter(&"noise", load(DIR + "noise_flow.png"))
		_mats["wave_wake"] = m
	var pm := PlaneMesh.new()
	pm.orientation = PlaneMesh.FACE_Z
	pm.subdivide_width = 24
	pm.size = Vector2.ONE
	var mi := MeshInstance3D.new()
	mi.name = &"ProTidalWake"
	mi.mesh = pm
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 6.0
	mi.set_instance_shader_parameter(&"fade", 0.0)
	parent.add_child(mi)
	mi.add_to_group(&"skill_vfx_3d")
	m.set_shader_parameter(&"across_repeat", half * 0.25)
	return mi


## 파도 앞 땅의 짙은 그림자(덮쳐 오는 높이를 보여 준다).
static func _wave_shadow(parent: Node) -> MeshInstance3D:
	var m: ShaderMaterial = _mats.get("wave_shadow")
	if m == null:
		var sh := Shader.new()
		sh.code = SHADOW_SHADER
		m = ShaderMaterial.new()
		m.shader = sh
		m.render_priority = 10
		_mats["wave_shadow"] = m
	if _quad == null:
		_quad = QuadMesh.new()
	var mi := MeshInstance3D.new()
	mi.name = &"ProTidalShadow"
	mi.mesh = _quad
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.add_to_group(&"skill_vfx_3d")
	return mi


## element_skills_3d._wave_front 대신 부른다. v6(2026-12-24): 몸통·충돌은 skill_tsunami.gd(네 자세 단면). 판정 on_step은 그대로.
static func tidal_wave(parent: Node, start: Vector3, forward: Vector3, size: Vector2, wait: float, travel: float, on_step: Callable) -> void:
	load("res://scripts/vfx/skill_tsunami.gd").run(parent, start, forward, size, wait, travel, on_step)   # load: 서로 preload하면 순환


## 달리는 동안 물벽을 따라가는 방출기들. 입자는 세계 좌표라 지나간 자리에 남는다(꼬리는 물안개 판이 맡는다).
static func _wave_riders(parent: Node, start: Vector3, forward: Vector3, across: Vector3, half: float, run_end: float, run: float, H: float) -> void:
	var y := Vector3.UP
	var riders := [
		# 꺾인 끝에서 뜯겨 앞으로 날리는 얇은 물막(적게)
		[emitter(parent, "spray", Transform3D(_dir_basis(across, forward + y * 0.3), start), Vector3(half * 0.85, 0.2, 0.3), 40, 0.35, Vector2(1.2, 2.0), Vector2(10.0, 15.0), 9.0, 14.0, run), H * 0.85, 0.8 * H],
		# 밑동을 따라 부글거리는 흰 물살(물벽에 붙어 달림)
		[emitter(parent, "foam", Transform3D(_dir_basis(across, forward * 0.6 + y), start), Vector3(half * 0.9, 0.1, 0.5), 80, 0.3, Vector2(1.2, 2.0), Vector2(1.0, 3.0), 3.0, 30.0, run), 0.4, 0.1],
		# 바닥에 깔리는 속도선
		[emitter(parent, "speedline", Transform3D(_dir_basis(across, forward), start), Vector3(half * 0.9, 0.0, 0.8), 60, 0.4, Vector2(0.4, 0.8), Vector2(8.0, 14.0), 0.0, 3.0, run), 0.25, -0.3],
		# 꺾인 끝에서 떨어지는 물방울
		[emitter(parent, "spray_drop", Transform3D(_dir_basis(across, forward - y * 0.3), start), Vector3(half * 0.85, 0.0, 0.3), 60, 0.5, Vector2(0.18, 0.32), Vector2(3.0, 6.0), 14.0, 20.0, run), H * 0.7, 0.9 * H],
	]
	for r in riders:
		var p: GPUParticles3D = r[0]
		var up: float = r[1]
		var ahead: float = r[2]
		if p.material_override == material("foam"):
			p.local_coords = true  # 밑동 거품은 물벽에 남겨지면 뒤에 솜뭉치 구름이 됐다(v2)
		var mover: Tween = p.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
		mover.tween_method(func(u: float): p.global_position = start + forward * (run_end * _wave_f(u) + ahead) + y * up, 0.0, 1.0, run)
	ground(parent, "wash", start + forward * run_end * 0.5 + y * 0.05, Basis(across * half * 2.0, y, forward * run_end), run + 1.6,
			run * 0.8, 0.2, 0.0, Color(0.03, 0.1, 0.18, 0.35), Color("3f8fb8"), Color("8fcfe8"))   # v6: 흰 거품 바닥이 위에서 흰 판으로 남았다 → 짙은 젖은 자국만


## ── 1묶음(2026-12-24): 방전 · 어스퀘이크 · 선풍 · 소용돌이 (화염 봉쇄는 fire_strip) ──
## 마법진 색만 바꾼 모양이 되지 않게 스킬마다 고유한 모양 하나: 방전 = 들쭉날쭉한 전기 고리, 어스퀘이크 = 갈라지는 땅과 흙먼지 충격파,
## 선풍 = 몸 둘레를 도는 바람 날, 소용돌이 = 가운데로 감겨 꺼지는 물 나선. 참고와 결정: D:/game-art/skill-vfx-pro-20261223/batch1/README.md

## 바닥에 눕힌 고리(반지름이 커지며 퍼지는 충격파). 판 반지름 = r_max, 고리 반지름 = radius(0~1) × r_max.
const RING_SHADER := """shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, blend_mix;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec4 c_core : source_color = vec4(1.0);
uniform vec4 c_edge : source_color = vec4(0.6, 0.4, 1.0, 1.0);
uniform float jag = 0.06;
uniform float width = 0.03;
uniform float soft = 0.0;
instance uniform float radius = 1.0;
instance uniform float fade = 1.0;
instance uniform float flow = 0.0;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float d = length(p);
	float a = atan(p.y, p.x) / 6.2831853 + 0.5;
	float n = texture(noise, vec2(a * 5.0, flow * 2.0)).r - 0.5;
	float n2 = texture(noise, vec2(a * 19.0 + 0.3, flow * 9.0)).g - 0.5;
	float rr = radius * (1.0 + (n * 2.0 + n2 * (1.0 - soft)) * jag);
	float w = width * (1.0 + soft * 2.0);
	float band = 1.0 - smoothstep(0.0, w, abs(d - rr));
	float trail = soft * 0.45 * smoothstep(rr * 0.55, rr, d) * (1.0 - step(rr, d)) * (0.6 + n);  // 먼지 고리: 지나간 안쪽에 옅은 자취
	float core = 1.0 - smoothstep(0.0, w * 0.4, abs(d - rr));
	ALBEDO = mix(c_edge.rgb, c_core.rgb, core * (1.0 - soft * 0.6));
	ALPHA = clamp((band * (0.75 + 0.25 * core) + trail) * fade * c_edge.a, 0.0, 1.0) * step(d, 1.0);
}
"""

const RING_LOOKS := {
	"spark": [Color("fbf6ff"), Color(0.7, 0.52, 1.0, 1.0), 0.08, 0.04, 0.0],
	"frost": [Color("ffffff"), Color(0.6, 0.86, 1.0, 1.0), 0.09, 0.08, 0.4],
	"dust": [Color("e6d3ae"), Color(0.62, 0.5, 0.34, 1.0), 0.05, 0.09, 1.0],
}


static func _ring(parent: Node, look: String, center: Vector3, r_max: float, grow: float, from := 0.05, delay := 0.0, hold := 0.0) -> void:
	var m: ShaderMaterial = _mats.get("ring_" + look)
	if m == null:
		var sh := Shader.new()
		sh.code = RING_SHADER
		m = ShaderMaterial.new()
		m.shader = sh
		m.render_priority = 10   # 적 공격 예고(11) 아래
		var lk: Array = RING_LOOKS[look]
		m.set_shader_parameter(&"noise", load(DIR + "noise_flow.png"))
		m.set_shader_parameter(&"c_core", lk[0])
		m.set_shader_parameter(&"c_edge", lk[1])
		m.set_shader_parameter(&"jag", lk[2])
		m.set_shader_parameter(&"width", lk[3])
		m.set_shader_parameter(&"soft", lk[4])
		_mats["ring_" + look] = m
	if _quad == null:
		_quad = QuadMesh.new()
	var mi := MeshInstance3D.new()
	mi.name = &"ProRing_" + look
	mi.mesh = _quad
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.global_transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * r_max * 2.0) * Basis(Vector3.RIGHT, -PI / 2), center + Vector3.UP * 0.12)
	mi.set_instance_shader_parameter(&"radius", from)
	mi.set_instance_shader_parameter(&"fade", 0.0 if delay > 0.0 else 1.0)
	mi.add_to_group(&"skill_vfx_3d")
	var tw := mi.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	if delay > 0.0:
		tw.tween_interval(delay)
		tw.tween_callback(func(): mi.set_instance_shader_parameter(&"fade", 1.0))
	tw.tween_method(func(v: float):
		mi.set_instance_shader_parameter(&"radius", lerpf(from, 0.97, 1.0 - pow(1.0 - v, 2.0)))
		mi.set_instance_shader_parameter(&"flow", v * grow), 0.0, 1.0, grow)
	if hold > 0.0:
		tw.tween_interval(hold)
	tw.tween_method(func(v: float): mi.set_instance_shader_parameter(&"fade", 1.0 - v), 0.0, 1.0, 0.16)
	tw.tween_callback(mi.queue_free)


static func discharge(parent: Node, center: Vector3, r: float) -> void:
	# v2(검토: 번쩍임이 짧고 고리가 안 보임): 몸에서 사방으로 굵은 번개 가지가 판정 반경까지 뻗고(두 번 깜빡), 몸에 밝은 전기 기둥,
	# 반경 안 적의 몸에 0.5초 전기가 감긴다. 흰색은 가지의 심과 몸의 기둥에만. (참고: Dota2 Razor Plasma Field, Zeus Static Field)
	var y := Vector3.UP
	var seed_v := int(Time.get_ticks_usec() % 100000)
	flash(parent, center + y * 1.4, Color("b48cff"), 6.0, r * 2.4, 0.08, 0.4)
	var flat := Basis.IDENTITY.scaled(Vector3(r * 1.02, 1.0, r * 1.02))
	VOL.shell(parent, VOL.branches(9, seed_v, 0.07, 0.5), "spark", Transform3D(flat, center), 0.42, 0.0, 0.0, Vector3(0.15, 1.0, 0.15), 0.1, 0.45)
	VOL.shell(parent, VOL.branches(7, seed_v + 7, 0.06, 0.8), "spark", Transform3D(flat.rotated(y, 0.3), center), 0.36, 0.12, 0.0, Vector3(0.3, 1.0, 0.3), 0.08, 0.4)
	VOL.shell(parent, VOL.branches(11, seed_v + 3, 0.035, 0.3), "spark", Transform3D(flat.scaled(Vector3(0.85, 1.0, 0.85)), center), 0.3, 0.22, 0.0, Vector3(0.4, 1.0, 0.4), 0.06, 0.4)
	VOL.shell(parent, VOL.tube(0.35, 0.55, 1.0), "spark", Transform3D(Basis.IDENTITY.scaled(Vector3(1.1, 2.6, 1.1)), center), 0.5, 0.0, 1.5, Vector3(0.6, 0.3, 0.6), 0.08, 0.4)
	emitter(parent, "spark", Transform3D(Basis.IDENTITY, center + y * 1.0), 0.4, 50, 0.4, Vector2(0.16, 0.28), Vector2(11.0, 17.0), 0.0, 100.0, 0.0, 0.0, 1.0)
	emitter(parent, "spark", Transform3D(Basis.IDENTITY, center + y * 0.3), [r * 0.95, r * 0.75], 30, 0.3, Vector2(0.14, 0.24), Vector2(3.0, 6.0), 0.0, 60.0, 0.0, 0.12, 1.0)
	ground(parent, "scorch", center + y * 0.06, Basis.IDENTITY.scaled(Vector3.ONE * r * 1.1), 1.0, 0.1, 0.45, 0.0,
			Color(0.08, 0.04, 0.12, 0.6), Color("8a5cff"), Color("efe6ff"))
	for e in parent.get_tree().get_nodes_in_group(&"enemies_3d"):
		var n := e as Node3D
		if n != null and n.global_position.distance_to(center) <= r + 0.5:
			body_spark(parent, n.global_position, 0.05 + n.global_position.distance_to(center) * 0.02)


## 적 몸에 감겨 0.5초 지글거리는 전기(방전·라이트닝 체인). 몸을 감싼 전기 관 + 튀는 불티.
static func body_spark(parent: Node, foot: Vector3, delay: float, life := 0.5) -> void:
	VOL.shell(parent, VOL.tube(0.42, 0.32, 1.0), "spark_body", Transform3D(Basis.IDENTITY.scaled(Vector3(1.0, 2.0, 1.0)), foot + Vector3.UP * 0.1), life, delay, 3.0, Vector3(1.3, 0.6, 1.3), 0.06, 0.35)
	emitter(parent, "spark", Transform3D(Basis.IDENTITY, foot + Vector3.UP * 1.0), 0.45, 10, 0.25, Vector2(0.12, 0.22), Vector2(2.0, 5.0), 0.0, 100.0, life * 0.8, delay)


## 어스퀘이크(상급) v2(검토: 베이지 납작한 원판): 지연 동안 금이 번지며 흙이 새어 나옴 → 쾅: 땅판이 바깥으로 기울며 들리고,
## 돌기둥이 안쪽부터 차례로 솟았다 무너지고, 흙먼지 덩어리가 바깥으로 굴러 나가고, 흙먼지 비탈 벽이 판정 반경까지 밀려 나간다.
## 원판·고리 자국 없음. (참고: Dota2 Earthshaker Echo Slam·Sand King Epicenter, LoL Malphite R 땅이 들리는 충격)
static func earthquake(parent: Node, center: Vector3, r: float, delay: float) -> void:
	var y := Vector3.UP
	var at := Transform3D(Basis.IDENTITY, center + y * 0.1)
	ground(parent, "crack", center + y * 0.07, Basis.IDENTITY.scaled(Vector3.ONE * r * 2.1), delay + 2.4, maxf(delay, 0.1), delay + 0.6, 0.0,
			Color(0.05, 0.035, 0.02, 0.95), Color("ff8a2a"), Color("ffe0a0"))
	emitter(parent, "quake_dust", at, Vector3(r * 0.6, 0.0, r * 0.6), 14, 0.7, Vector2(1.2, 2.0), Vector2(0.6, 1.4), 0.0, 20.0, delay)
	ElementSkills3D._shake(parent, 0.06, maxf(delay, 0.1))
	flash(parent, center + y * 2.0, Color("ffb46a"), 4.0, r * 2.2, 0.08, 0.5, delay)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(Time.get_ticks_usec() % 100000)
	# 들리는 땅판: 바깥으로 25~40° 기울어 솟는다(둘레 두 줄)
	for ring in [[0.45, 7], [0.78, 10]]:
		for i in int(ring[1]):
			var a := TAU * (i + rng.randf_range(-0.3, 0.3)) / int(ring[1])
			var out := Vector3(cos(a), 0, sin(a))
			var d := r * float(ring[0]) + rng.randf_range(-0.3, 0.3)
			var tilt := Basis(out.cross(y).normalized(), -deg_to_rad(rng.randf_range(25, 40))) * Basis(y, rng.randf() * TAU)
			ElementSkills3D._crystal(parent, center + out * d, tilt, rng.randf_range(1.4, 2.0), rng.randf_range(0.5, 0.8), delay + d / r * 0.12, 0.55, "boulder")
	# 솟았다 무너지는 돌기둥(안쪽부터)
	for i in 7:
		var a := TAU * (i + rng.randf_range(-0.25, 0.25)) / 7.0
		var d := r * rng.randf_range(0.35, 0.85)   # a2: 가운데는 적 무리에 묻혔다 → 둘레 쪽에 크게
		var lean := Basis(Vector3(cos(a), 0, sin(a)).cross(y).normalized(), -deg_to_rad(rng.randf_range(8, 22)))
		ElementSkills3D._crystal(parent, center + Vector3(cos(a), 0, sin(a)) * d, lean, rng.randf_range(1.3, 1.8), rng.randf_range(3.4, 4.8), delay + d / r * 0.15, 0.45, "stone")
	# 흙먼지 비탈 벽 두 겹이 판정 반경까지(위에서 넓은 띠, 가는 선 아님)
	VOL.shell(parent, VOL.tube(0.7, 1.0, 1.0), "dust_bright", Transform3D(Basis.IDENTITY.scaled(Vector3(r, 1.8, r)), center), 0.75, delay, 0.05, Vector3(0.25, 0.6, 0.25), 0.32, 0.4)
	VOL.shell(parent, VOL.tube(0.75, 1.0, 1.0), "dirt", Transform3D(Basis.IDENTITY.scaled(Vector3(r * 1.1, 1.2, r * 1.1)), center), 0.85, delay + 0.12, -0.05, Vector3(0.3, 0.8, 0.3), 0.4, 0.4)
	VOL.shell(parent, VOL.tube(0.25, 0.6, 1.3), "magma", Transform3D(Basis.IDENTITY.scaled(Vector3(1.6, 1.6, 1.6)), center), 0.4, delay, 0.3, Vector3(0.4, 0.2, 0.4), 0.08, 0.4)
	# a3(게임 거리에서 예전 밝은 고리보다 흐렸다): 쾅 하는 순간 판정 반경까지 뻗는 용암빛 갈라짐 가지(0.7초 식음)
	VOL.shell(parent, VOL.branches(9, int(Time.get_ticks_usec() % 100000), 0.09, 0.08), "magma_crack", Transform3D(Basis.IDENTITY.scaled(Vector3(r * 1.05, 1.0, r * 1.05)), center + y * 0.05), 0.8, delay, 0.0, Vector3(0.2, 1.0, 0.2), 0.08, 0.35)
	# 바깥으로 굴러 나가는 흙먼지 덩어리 + 솟구쳤다 떨어지는 돌
	emitter(parent, "quake_dust", at.translated(y * 0.4), [r * 0.35, r * 0.1], 30, 1.2, Vector2(2.4, 3.8), Vector2(0.5, 1.5), 0.0, 20.0, 0.0, delay, 1.0, Vector2(7.0, 10.0), 4.0)
	emitter(parent, "quake_dust", at.translated(y * 0.8), r * 0.3, 10, 1.1, Vector2(3.0, 4.5), Vector2(3.0, 5.0), 2.0, 30.0, 0.0, delay + 0.05, 1.0)
	emitter(parent, "rock", at, r * 0.5, 50, 1.0, Vector2(0.35, 0.8), Vector2(7.0, 12.0), 20.0, 40.0, 0.0, delay, 1.0)
	parent.get_tree().create_timer(delay, false).timeout.connect(func():
		if is_instance_valid(parent) and parent.is_inside_tree() and Time.get_ticks_msec() >= _shake_until_ms:
			_shake_until_ms = Time.get_ticks_msec() + 400
			ElementSkills3D._shake(parent, 0.3, 0.5))   # 메테오(0.35·0.9)보다 약하게


## 선풍(기본): 시전자 둘레를 세 갈래 초승달 바람 날이 빠르게 한 바퀴 반 돈다(판정 반경 = 바깥 끝) → 흙먼지와 잎이 밖으로 튐.
## 짧고 또렷하게 0.6초. (참고: Dota2 Juggernaut Blade Fury, LoL Janna Monsoon)
const GUST_SHADER := """shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled, fog_disabled, blend_mix;  // 반경이 작아 적 몸에 가려지므로 몸 위로 비쳐 보이게(0.6초뿐)
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec4 c_body : source_color = vec4(0.78, 0.95, 0.88, 1.0);
uniform vec4 c_head : source_color = vec4(0.97, 1.0, 0.98, 1.0);
instance uniform float fade = 1.0;
instance uniform float flow = 0.0;
void fragment() {
	float along = UV.x;   // 0 꼬리 → 1 머리
	float across = abs(UV.y - 0.5) * 2.0;
	float n = texture(noise, vec2(along * 3.0 - flow * 2.5, UV.y * 1.5)).r;
	float streak = smoothstep(0.35, 0.75, texture(noise, vec2(along * 1.2 - flow * 3.0, UV.y * 6.0)).g + n * 0.3);
	float shape = pow(sin(3.14159 * along), 0.6) * (1.0 - smoothstep(0.35 + 0.5 * along, 1.0, across));
	float head = smoothstep(0.6, 0.95, along);
	ALBEDO = mix(c_body.rgb, c_head.rgb, max(head, streak * 0.6));
	ALPHA = clamp(shape * (0.55 + 0.45 * streak) * (0.75 + 0.25 * head) * fade, 0.0, 1.0);
}
"""
static var _gust_mesh: ArrayMesh


static func _gust_blades() -> ArrayMesh:
	if _gust_mesh != null:
		return _gust_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg := 20
	for k in 3:
		var a0 := TAU * k / 3.0
		var base := Array()
		for i in seg + 1:
			var u := float(i) / seg
			var a := a0 + u * deg_to_rad(120.0)
			var thick := 0.1 + 0.4 * sin(PI * u)   # 초승달: 가운데 두껍고 끝은 가늘다(반지름 비율)
			var h := 0.25 + 0.55 * u + 0.15 * k     # 머리 쪽이 살짝 올라가는 나선
			var dir := Vector3(cos(a), 0.0, sin(a))
			base.append([dir * (1.0 - thick) + Vector3.UP * h * 0.9, dir * 1.0 + Vector3.UP * h, u])
		for i in seg:
			var p: Array = base[i]
			var q: Array = base[i + 1]
			for v in [[p[0], p[2], 0.0], [q[0], q[2], 0.0], [q[1], q[2], 1.0], [p[0], p[2], 0.0], [q[1], q[2], 1.0], [p[1], p[2], 1.0]]:
				st.set_uv(Vector2(v[1], v[2]))
				st.add_vertex(v[0])
	_gust_mesh = st.commit()
	return _gust_mesh


## 선풍(기본) v2(검토: 흰 초승달 두 조각뿐): 청록 바람 날 세 겹(높이·크기·속도가 다름)이 몸 둘레를 빠르게 돌고, 가운데 밝은 작은 회오리,
## 딸려 도는 흙먼지와 잎이 바깥으로 튄다. 0.8초. (참고: Dota2 Juggernaut Blade Fury, LoL Janna Monsoon·Yasuo)
static func swirl(parent: Node, center: Vector3, r: float) -> void:
	var y := Vector3.UP
	var dur := 0.8
	VOL.shell(parent, VOL.blades(5, 110.0, 0.5, 0.3), "wind_shade", Transform3D(Basis.IDENTITY.scaled(Vector3(r * 1.02, 1.0, r * 1.02)), center + y * 0.08), dur, 0.0, 1.6, Vector3(0.4, 1.0, 0.4), 0.15, 0.5)
	VOL.shell(parent, VOL.blades(4, 150.0, 0.5, 0.9), "wind", Transform3D(Basis.IDENTITY.scaled(Vector3(r, 1.6, r)), center + y * 0.15), dur, 0.0, 2.0, Vector3(0.4, 0.6, 0.4), 0.14, 0.55)
	VOL.shell(parent, VOL.blades(3, 160.0, 0.4, 1.2), "wind_glow", Transform3D(Basis.IDENTITY.scaled(Vector3(r * 0.72, 2.0, r * 0.72)), center + y * 0.4), dur * 0.9, 0.03, 2.6, Vector3(0.5, 0.6, 0.5), 0.12, 0.55)
	VOL.shell(parent, VOL.tube(0.2, 0.75, 1.5), "wind_glow", Transform3D(Basis.IDENTITY.scaled(Vector3(1.3, 3.2, 1.3)), center), dur, 0.0, 3.0, Vector3(0.6, 0.2, 0.6), 0.15, 0.5)
	# a2: 위에서 보면 눕힌 날은 바닥 고리로만 보였다 → 판정 반경에 서서 도는 바람 벽 두 겹(위에서 두꺼운 띠, 몸 높이)
	VOL.shell(parent, VOL.tube(0.82, 1.05, 1.0), "wind_glow", Transform3D(Basis.IDENTITY.scaled(Vector3(r, 2.4, r)), center + y * 0.1), dur, 0.0, 2.4, Vector3(0.45, 0.4, 0.45), 0.16, 0.55)
	VOL.shell(parent, VOL.tube(0.7, 0.9, 1.0), "wind", Transform3D(Basis.IDENTITY.scaled(Vector3(r * 0.9, 1.7, r * 0.9)), center + y * 0.1), dur * 0.9, 0.04, -1.8, Vector3(0.5, 0.5, 0.5), 0.16, 0.55)
	var at := Transform3D(Basis.IDENTITY, center + y * 0.2)
	emitter(parent, "dust", at, [r * 0.6, r * 0.3], 24, 0.7, Vector2(1.2, 1.9), Vector2(1.0, 2.0), 0.0, 40.0, 0.0, 0.05, 1.0, Vector2(4.0, 7.0), 2.0)
	emitter(parent, "leaf", at.translated(y * 0.4), [r * 0.7, r * 0.2], 30, 0.8, Vector2(0.18, 0.3), Vector2(2.0, 5.0), 2.0, 50.0, 0.0, 0.05, 1.0, Vector2(4.0, 8.0))
	ground(parent, "wash", center + y * 0.05, Basis.IDENTITY.scaled(Vector3.ONE * r * 2.0), 0.8, 0.2, 0.0, 0.0,
			Color(0.06, 0.16, 0.14, 0.35), Color("8fe0cc"), Color("e6fff8"))


## 소용돌이(상급): 판정 반경의 물 나선이 가운데로 감겨 들며 꺼진다(적이 끌려가는 방향) → 둘레에서 물보라, 가운데로 빨려 드는 물방울
## → 끝에 가운데서 물기둥이 솟았다 떨어짐 → 젖은 자국. (참고: SMITE Poseidon Whirlpool, Dota2 Kunkka Torrent)
const VORTEX_SHADER := """shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, blend_mix;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec4 c_deep : source_color = vec4(0.02, 0.07, 0.16, 1.0);
uniform vec4 c_mid : source_color = vec4(0.1, 0.42, 0.6, 1.0);
uniform vec4 c_light : source_color = vec4(0.45, 0.82, 0.92, 1.0);
uniform vec4 c_foam : source_color = vec4(0.9, 0.97, 1.0, 1.0);
instance uniform float fade = 1.0;
instance uniform float flow = 0.0;
instance uniform float sink = 0.0;
void vertex() {
	float d = length(VERTEX.xz) * 2.0;
	VERTEX.y -= sink * pow(max(1.0 - d, 0.0), 2.0);
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float d = length(p);
	float a = atan(p.y, p.x);
	float sp = a / 6.2831853 * 3.0 + log(max(d, 0.02)) * 1.4 + flow;
	float n = texture(noise, vec2(sp * 0.5, d * 1.5 - flow * 0.3)).r;
	float arm = abs(fract(sp + (n - 0.5) * 0.3) - 0.5);
	float foam = (1.0 - smoothstep(0.03, 0.09, arm)) * smoothstep(0.15, 0.4, d) * step(0.34, n);
	float rim = smoothstep(0.84, 0.94, d) * (1.0 - smoothstep(0.94, 1.0, d)) * step(0.4, n);
	vec3 col = mix(c_deep.rgb, c_mid.rgb, smoothstep(0.05, 0.7, d));
	col = mix(col, c_light.rgb, (1.0 - smoothstep(0.08, 0.22, arm)) * 0.55 * smoothstep(0.1, 0.5, d));
	col = mix(col, c_foam.rgb, max(foam, rim));
	ALBEDO = col;
	ALPHA = clamp((1.0 - smoothstep(0.9, 1.0, d)) * 0.9 * fade, 0.0, 1.0);
}
"""


## 소용돌이(상급) v2(검토: 가운데 검은 구멍 + 테두리 고리만): 판정 반경의 사발 모양 물(바깥이 들려 깊이가 보임) 위로 나선 물결 두 겹이
## 서로 다른 빠르기로 돌며 가운데로 빨려 들고, 둘레에 솟은 물 벽이 함께 돈다 → 끝에 가운데에서 큰 물기둥이 솟았다 떨어진다.
## 가운데는 검지 않은 짙은 남색. (참고: SMITE Poseidon Whirlpool, Dota2 Kunkka Torrent 물기둥)
static func vortex(parent: Node, center: Vector3, r: float) -> void:
	var y := Vector3.UP
	var dur := 1.5
	var sc := Basis.IDENTITY.scaled(Vector3(r, 1.0, r))
	VOL.shell(parent, VOL.disk(0.0, 1.3, 1.8), "water_deep", Transform3D(sc, center + y * 0.06), dur, 0.0, 0.5, Vector3(0.4, 0.3, 0.4), 0.3, 0.7, -1.5)
	VOL.shell(parent, VOL.disk(0.05, 1.4, 1.8), "water_whirl", Transform3D(sc.scaled(Vector3(1.0, 1.05, 1.0)), center + y * 0.1), dur, 0.0, 0.8, Vector3(0.4, 0.3, 0.4), 0.3, 0.65, -2.0)
	VOL.shell(parent, VOL.disk(0.0, 0.8, 1.4), "water_glow", Transform3D(sc.scaled(Vector3(0.6, 1.0, 0.6)), center + y * 0.12), dur * 0.85, 0.05, 1.4, Vector3(0.5, 0.3, 0.5), 0.25, 0.6, -2.5)
	VOL.shell(parent, VOL.tube(1.0, 1.12, 1.0), "water", Transform3D(sc.scaled(Vector3(1.0, 1.6, 1.0)), center + y * 1.0), dur, 0.0, 0.6, Vector3(0.5, 0.2, 0.5), 0.35, 0.7, 1.5)
	var at := Transform3D(Basis.IDENTITY, center + y * 0.4)
	emitter(parent, "spray", at.translated(y * 1.2), [r * 0.98, r * 0.88], 40, 0.5, Vector2(1.0, 1.6), Vector2(2.0, 4.0), 6.0, 20.0, dur * 0.7)
	emitter(parent, "spray_drop", at.translated(y * 1.4), [r * 0.95, r * 0.7], 50, 0.7, Vector2(0.16, 0.28), Vector2(0.5, 1.5), 2.0, 30.0, dur * 0.6, 0.0, 0.0, Vector2(-6.0, -4.0))
	# 끝: 다 빨려 든 물이 크게 솟았다 떨어진다
	var t_col := dur * 0.62
	VOL.shell(parent, VOL.tube(0.3, 0.6, 1.5), "water", Transform3D(Basis.IDENTITY.scaled(Vector3(3.4, 10.0, 3.4)), center), 1.0, t_col, 0.4, Vector3(0.6, 0.05, 0.6), 0.22, 0.45, 1.8)
	VOL.shell(parent, VOL.tube(0.18, 0.35, 1.2), "water_glow", Transform3D(Basis.IDENTITY.scaled(Vector3(2.6, 11.0, 2.6)), center), 0.8, t_col + 0.03, -0.5, Vector3(0.5, 0.05, 0.5), 0.2, 0.4, 2.2)
	VOL.shell(parent, VOL.tube(0.6, 1.0, 1.0), "water", Transform3D(Basis.IDENTITY.scaled(Vector3(r * 0.7, 1.6, r * 0.7)), center), 0.7, t_col + 0.08, 0.0, Vector3(0.3, 1.0, 0.3), 0.35, 0.35)
	emitter(parent, "spray_drop", at.translated(y * 2.0), r * 0.3, 70, 1.1, Vector2(0.2, 0.34), Vector2(8.0, 14.0), 16.0, 30.0, 0.0, t_col + 0.05, 0.9)
	ground(parent, "wet", center + y * 0.04, Basis.IDENTITY.scaled(Vector3.ONE * r * 2.1), dur + 1.2, 0.3, 0.0, 0.0,
			Color(0.03, 0.1, 0.18, 0.55), Color("6fd2f2"), Color("e8fbff"))


## 메테오: 확정된 모습 그대로, 끝에 남던 큰 회색 고리(검토: 어색함)만 바깥으로 굴러 나가는 불규칙한 흙먼지 덩어리로 바꿨다.
static func meteor_impact(parent: Node, center: Vector3, r: float) -> void:
	var y := Vector3.UP
	var at := Transform3D(Basis.IDENTITY, center)
	# 5차: 둥근 불 입자(burst)는 공처럼 보여 빼고, 바깥으로 길게 튀는 불티 32개만.
	emitter(parent, "meteor_spark", at.translated(y * 0.9), [r * 0.7, r * 0.45], 36, 0.55, Vector2(0.2, 0.32), Vector2(4.0, 9.0), 10.0, 80.0, 0.0, 0.03, 1.0, Vector2(r * 2.4, r * 3.6), 3.0)
	# 2026-12-24 메테오 4차(검토: 검은 연기 덩어리·흰 네모 입자 빼기): 연기·돌 조각·불씨·흙먼지 입자와 금 그림 자국은 쓰지 않는다. 돌과 용암 균열 바닥은 skill_meteor가 맡는다.


## 라이트닝 체인 v2(검토: 전과 거의 같음): 공용 줄기(skill_lightning.arc)는 그대로, 체인 전용으로 ① 줄기를 따라 흐르는 빛 띠와 잔가지
## ② 건너뛰는 순간의 섬광 ③ 맞은 적 몸에 감기는 전기 ④ 맞은 자리 불티. 첫 적 발밑은 작게(확정).
## (참고: Dota2 Zeus Arc Lightning, Lion Mana Drain 흐르는 줄기, LoL Kennen 몸에 감기는 전기)
static func chain_hit(parent: Node, at: Vector3, foot: Vector3, first: bool, delay: float, from := Vector3.INF) -> void:
	emitter(parent, "spark", Transform3D(Basis.IDENTITY, at), 0.3, 14 if first else 30, 0.35, Vector2(0.16, 0.3), Vector2(5.0, 10.0), 0.0, 100.0, 0.0, delay, 1.0)
	body_spark(parent, foot, delay, 0.55)
	if from != Vector3.INF:
		var cam := parent.get_viewport().get_camera_3d() if parent.is_inside_tree() else null
		var view := (cam.global_position - at).normalized() if cam else Vector3.UP
		var seed_v := int(Time.get_ticks_usec() % 100000)
		VOL.shell(parent, VOL.bolt_strip(from, at, view, seed_v, 0.13, 3), "spark", Transform3D.IDENTITY, 0.4, delay, 0.0, Vector3.ONE, 0.01, 0.4)
		VOL.shell(parent, VOL.bolt_strip(from, at, view, seed_v + 5, 0.06, 2), "spark", Transform3D.IDENTITY, 0.3, delay + 0.1, 0.0, Vector3.ONE, 0.01, 0.4)
	# 건너뛰는 순간의 섬광: 작은 별 모양 번개 가지
	VOL.shell(parent, VOL.branches(6, int(at.x * 100.0) + int(at.z * 37.0), 0.05, 0.1), "spark", Transform3D(Basis.IDENTITY.scaled(Vector3(1.1, 1.0, 1.1) * (0.7 if first else 1.0)), at - Vector3.UP * 0.5), 0.2, delay, 0.0, Vector3(0.2, 1.0, 0.2), 0.05, 0.3)
	if not first:
		ground(parent, "scorch", foot + Vector3.UP * 0.22, Basis.IDENTITY.scaled(Vector3.ONE * 2.6), 1.0, 0.05, 0.45, delay,
				Color(0.08, 0.04, 0.12, 0.6), Color("8a5cff"), Color("efe6ff"))


## 지면 충격(basic, 부채꼴) v2(검토: 작은 부채 하나로 0.2초 만에 끝남): 발밑부터 부채꼴 끝까지 다섯 줄로 돌 가시가 차례로 솟고(0.3초에 끝 줄),
## 줄마다 흙이 터지고, 흙먼지 덩어리가 앞으로 밀려 나간다. 가시는 0.5초 머물다 꺼진다. 금은 가시 줄을 따라 붉게 빛난다.
## (참고: Dota2 Lion·Nyx Impale 줄지어 솟는 가시, Earthshaker Fissure, LoL Ornn Q)
static func earth_slam(parent: Node, origin: Vector3, dir: Vector3, reach: float, angle: float) -> void:
	var y := Vector3.UP
	var d := Vector3(dir.x, 0.0, dir.z).normalized()
	var half := deg_to_rad(angle * 0.5)
	var across := y.cross(d)
	flash(parent, origin + d * 1.5 + y * 0.8, Color("ffb46a"), 2.5, reach, 0.08, 0.35)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(Time.get_ticks_usec() % 100000)
	var rows := 5
	for row in rows:
		var f := (row + 0.8) / (rows + 0.3)
		var dist := reach * f
		var t := 0.06 * row
		var n := 1 + row   # a3: 작은 가시가 적 무리에 묻혔다 → 개수는 줄이고 크게, 밑동마다 용암빛
		for i in n:
			var k := (i + 0.5) / n * 2.0 - 1.0 + rng.randf_range(-0.12, 0.12)
			var ray := d.rotated(y, half * 0.9 * k)
			var lean := Basis(ray.cross(y).normalized(), -deg_to_rad(rng.randf_range(15, 30))) * Basis(y, rng.randf() * TAU)
			var at := origin + ray * (dist + rng.randf_range(-0.3, 0.3))
			# 검토 3차(2차 뒤에도 적 무리 속에서 안 보임: 돌빛이 오크 피부와 비슷, 0.5초에 사라짐) → 머리 위로 솟게 더 높이, 오래, 밑동 용암 기둥 키움
			ElementSkills3D._crystal(parent, at, lean, rng.randf_range(2.0, 2.6), rng.randf_range(5.0, 6.0) * (1.0 - 0.1 * f), t, 0.9 - t * 0.5, "stone")
			VOL.shell(parent, VOL.tube(0.55, 0.2, 1.0), "magma", Transform3D(Basis.IDENTITY.scaled(Vector3(1.5, 3.2, 1.5)), at), 0.6, t, 0.5, Vector3(0.4, 0.2, 0.4), 0.06, 0.4)
		var mid := origin + d * dist
		VOL.shell(parent, VOL.branches(5, rng.randi() % 100000, 0.1, 0.08), "magma_crack", Transform3D(Basis.IDENTITY.scaled(Vector3(dist * sin(half) * 1.1, 1.0, reach * 0.25)), mid + y * 0.06), 0.9, t, 0.0, Vector3(0.2, 1.0, 0.2), 0.06, 0.35)
		ground(parent, "crack", mid + y * 0.2, Basis(across * dist * sin(half) * 2.2, y, d * reach * 0.3), 1.6, 0.05, 0.5, t,
				Color(0.06, 0.04, 0.02, 0.95), Color("ff9a3a"), Color("fff0c0"))
		emitter(parent, "rock", Transform3D(_dir_basis(across, y + d * 0.3), mid + y * 0.3), Vector3(dist * sin(half) * 0.8, 0.0, 0.4), 6 + row * 2, 0.8, Vector2(0.35, 0.7), Vector2(6.0, 10.0), 20.0, 25.0, 0.0, t, 1.0)
		emitter(parent, "quake_dust", Transform3D(_dir_basis(across, d + y * 0.4), mid + y * 0.5), Vector3(dist * sin(half) * 0.7, 0.0, 0.3), 3 + row, 0.9, Vector2(2.2, 3.2), Vector2(2.0, 4.0), 0.0, 25.0, 0.0, t + 0.02, 1.0)
	VOL.shell(parent, VOL.fan(angle, 1.6), "dust_bright", Transform3D(Basis(across, y, d).scaled(Vector3(reach, 1.0, reach)), origin + y * 0.1), 0.7, 0.0, 0.0, Vector3(0.2, 0.5, 0.2), 0.3, 0.4, 1.2)


## 돌풍(basic, 부채꼴) v2(검토: 거의 안 보임): 청록 바람 결 두 겹이 부채꼴 전체를 채우며 앞으로 밀려 나가고(0.35초), 밝은 바람 결이
## 그 위를 앞서 달리며, 흙먼지와 풀잎이 앞으로 쓸려 간다. 0.7초. (참고: LoL Janna Q, Dota2 Invoker Tornado, Windranger Gale Force)
static func gust(parent: Node, origin: Vector3, dir: Vector3, reach: float, angle: float) -> void:
	var y := Vector3.UP
	var d := Vector3(dir.x, 0.0, dir.z).normalized()
	var across := y.cross(d)
	var face := Basis(across, y, d)
	var b := _dir_basis(across, d)
	var speed := reach / 0.32
	VOL.shell(parent, VOL.fan(angle, 1.2), "wind", Transform3D(face.scaled(Vector3(reach, 1.2, reach)), origin + y * 0.2), 0.7, 0.0, 0.0, Vector3(0.15, 0.4, 0.15), 0.32, 0.45, 2.0)
	VOL.shell(parent, VOL.fan(angle * 0.85, 1.6), "wind_glow", Transform3D(face.scaled(Vector3(reach * 0.95, 1.4, reach * 0.95)), origin + y * 0.4), 0.55, 0.05, 0.0, Vector3(0.15, 0.4, 0.15), 0.3, 0.4, 2.6)
	VOL.shell(parent, VOL.fan(angle * 1.05, 0.4), "wind_shade", Transform3D(face.scaled(Vector3(reach, 1.0, reach)), origin + y * 0.08), 0.7, 0.0, 0.0, Vector3(0.2, 1.0, 0.2), 0.35, 0.5, 1.6)
	emitter(parent, "speedline", Transform3D(b, origin + d * 0.6 + y * 0.9), Vector3(0.5, 0.1, 0.6), 40, 0.34, Vector2(1.3, 2.2), Vector2(speed * 0.8, speed), 0.0, angle * 0.42, 0.15, 0.0, 0.0)
	emitter(parent, "dust", Transform3D(b, origin + d * 1.2 + y * 0.15), Vector3(0.6, 0.05, 0.6), 30, 0.7, Vector2(1.6, 2.6), Vector2(speed * 0.35, speed * 0.55), 0.0, angle * 0.45, 0.2, 0.02, 0.0)
	emitter(parent, "leaf", Transform3D(b, origin + d * 1.0 + y * 0.5), 0.5, 34, 0.7, Vector2(0.22, 0.36), Vector2(speed * 0.5, speed * 0.75), 1.0, angle * 0.45, 0.2, 0.0, 0.0)
	ground(parent, "wash", origin + d * reach * 0.5 + y * 0.18, Basis(across * reach * sin(deg_to_rad(angle * 0.5)), y, d * reach * 0.55), 0.8, 0.18, 0.0, 0.05,
			Color(0.06, 0.16, 0.14, 0.3), Color("8fe0cc"), Color("e6fff8"))


## 물보라(basic, 부채꼴) v2(검토: 거의 안 보임): 손끝에서 물줄기 결이 부채꼴로 뿜어져 끝까지 밀려 나가고(0.4초), 짙은 물빛 몸통 위에
## 밝은 물살, 흩날리는 물방울, 끝 줄에서 튀는 물. (참고: LoL Nami R, Dota2 Morphling Waveform, Jakiro 원뿔 숨결)
static func spray_cone(parent: Node, origin: Vector3, dir: Vector3, reach: float, angle: float) -> void:
	var y := Vector3.UP
	var d := Vector3(dir.x, 0.0, dir.z).normalized()
	var across := y.cross(d)
	var face := Basis(across, y, d)
	var b := _dir_basis(across, d)
	var speed := reach / 0.4
	VOL.shell(parent, VOL.fan(angle * 1.05, 0.5), "water_deep", Transform3D(face.scaled(Vector3(reach, 1.0, reach)), origin + y * 0.12), 0.8, 0.0, 0.0, Vector3(0.12, 1.0, 0.12), 0.4, 0.5, 2.0)
	VOL.shell(parent, VOL.fan(angle, 1.8), "water", Transform3D(face.scaled(Vector3(reach, 1.2, reach)), origin + y * 0.3), 0.8, 0.0, 0.0, Vector3(0.12, 0.4, 0.12), 0.4, 0.45, 2.4)
	VOL.shell(parent, VOL.fan(angle * 0.8, 2.2), "water_glow", Transform3D(face.scaled(Vector3(reach * 0.95, 1.3, reach * 0.95)), origin + y * 0.5), 0.6, 0.05, 0.0, Vector3(0.12, 0.4, 0.12), 0.38, 0.4, 3.0)
	emitter(parent, "spray", Transform3D(b, origin + d * 0.8 + y * 1.0), 0.4, 40, 0.42, Vector2(1.8, 2.8), Vector2(speed * 0.75, speed), 4.0, angle * 0.42, 0.16, 0.0, 0.0)
	emitter(parent, "spray_drop", Transform3D(b, origin + d * 0.8 + y * 1.0), 0.3, 110, 0.5, Vector2(0.2, 0.36), Vector2(speed * 0.7, speed * 1.05), 6.0, angle * 0.45, 0.18, 0.0, 0.0)
	for k in 7:   # 끝 줄에서 물이 튄다(a3: 더 크고 높게)
		var ray := d.rotated(y, deg_to_rad(angle * 0.45) * (k - 3) / 3.0)
		VOL.shell(parent, VOL.tube(0.3, 0.8, 1.2), "water", Transform3D(Basis.IDENTITY.scaled(Vector3(1.3, 2.6, 1.3)), origin + ray * reach * 0.9), 0.6, 0.34 + 0.02 * absf(k - 3), 0.3, Vector3(0.5, 0.1, 0.5), 0.15, 0.3, 1.5)
		VOL.shell(parent, VOL.tube(0.2, 0.5, 1.2), "water_glow", Transform3D(Basis.IDENTITY.scaled(Vector3(0.9, 2.2, 0.9)), origin + ray * reach * 0.9), 0.45, 0.36 + 0.02 * absf(k - 3), -0.5, Vector3(0.5, 0.1, 0.5), 0.12, 0.3, 2.0)


## 회오리 깔때기 한 개(아래 좁고 위 넓음): 안쪽 그늘 → 청록 몸통 → 밝은 바람 결 → 흙 띠, 겹마다 도는 빠르기가 다르다.
## rough: 광풍용(더 거칠고 흙이 많음).
static func _funnel(parent: Node, center: Vector3, r: float, height: float, dur: float, delay: float, rough := false) -> void:
	var b := Basis.IDENTITY
	var g := Vector3(0.3, 0.15, 0.3)
	VOL.shell(parent, VOL.tube(0.1, 0.62, 1.7), "wind_shade", Transform3D(b.scaled(Vector3(r, height * 0.95, r)), center), dur, delay, 1.1, g, 0.25, 0.75, 1.0, 0.0)
	VOL.shell(parent, VOL.tube(0.14, 0.85, 1.6, 0.0), "wind", Transform3D(b.scaled(Vector3(r, height, r)), center), dur, delay, 1.6, g, 0.25, 0.72, 1.4)
	VOL.shell(parent, VOL.tube(0.18, 1.0, 1.5), "wind_glow", Transform3D(b.scaled(Vector3(r * 1.05, height * 1.05, r * 1.05)), center), dur * 0.95, delay + 0.03, 2.3, g, 0.28, 0.7, 1.8)
	VOL.shell(parent, VOL.tube(0.25, 0.55, 1.2), "dirt", Transform3D(b.scaled(Vector3(r, height * (0.6 if rough else 0.4), r)), center), dur, delay + 0.05, 1.9 if rough else 1.3, g, 0.3, 0.7, 1.6)
	if rough:
		VOL.shell(parent, VOL.tube(0.3, 1.15, 1.3), "dirt", Transform3D(b.scaled(Vector3(r * 1.1, height * 0.8, r * 1.1)).rotated(Vector3.UP, 1.0), center), dur * 0.9, delay + 0.1, -1.2, g, 0.3, 0.7, 1.2)


## 회오리(mid, 지연 0.3) v2(검토: 흰 분필 소용돌이): 지연 동안 바닥 흙먼지가 모여들며 돈다 → 판정 자리에 아래가 좁고 위가 넓은 청록 깔때기가
## 서서 1초 돈다(안쪽 그늘·흙 띠·밝은 바람 결 겹), 흙과 잎이 감겨 올라간다 → 흙먼지를 뿌리며 흩어진다.
## (참고: Dota2 Invoker Tornado 흙먼지 깔때기, LoL Janna Q, Brewmaster Cyclone)
static func tornado(parent: Node, center: Vector3, r: float, delay: float) -> void:
	var y := Vector3.UP
	emitter(parent, "dust", Transform3D(Basis.IDENTITY, center + y * 0.15), [r * 0.9, r * 0.5], 16, maxf(delay, 0.2), Vector2(0.8, 1.3), Vector2(0.3, 0.8), 0.0, 20.0, delay, 0.0, 0.0, Vector2(-4.0, -2.0))
	VOL.shell(parent, VOL.blades(4, 130.0, 0.5, 0.2), "wind_shade", Transform3D(Basis.IDENTITY.scaled(Vector3(r, 1.0, r)), center + y * 0.08), delay + 1.0, 0.0, 1.4, Vector3(1.2, 1.0, 1.2), maxf(delay, 0.2), 0.7)
	_funnel(parent, center, r * 0.85, r * 1.5, 1.0, delay)
	emitter(parent, "dust", Transform3D(Basis.IDENTITY, center + y * 0.3), [r * 0.5, r * 0.15], 30, 0.9, Vector2(1.4, 2.2), Vector2(3.0, 6.0), -1.0, 20.0, 0.8, delay)
	emitter(parent, "leaf", Transform3D(Basis.IDENTITY, center + y * 0.5), [r * 0.55, r * 0.1], 34, 0.9, Vector2(0.16, 0.28), Vector2(4.0, 8.0), -1.5, 25.0, 0.8, delay)
	emitter(parent, "quake_dust", Transform3D(Basis.IDENTITY, center + y * 0.4), [r * 0.5, r * 0.2], 16, 1.0, Vector2(2.0, 3.0), Vector2(0.5, 1.5), 0.0, 30.0, 0.0, delay + 0.85, 1.0, Vector2(5.0, 8.0), 3.0)
	ground(parent, "wash", center + y * 0.18, Basis.IDENTITY.scaled(Vector3.ONE * r * 2.0), delay + 1.4, 0.2, 0.0, delay,
			Color(0.06, 0.16, 0.14, 0.35), Color("8fe0cc"), Color("e6fff8"))


## 광풍(high, 지연 0.4) v2(검토: 회오리보다 확실히 크고 거칠게): 판 전체 바닥을 서로 반대로 도는 바람 띠 세 겹이 쓸고, 가운데 회오리보다
## 크고 흙이 많은 깔때기(겹 하나 더) + 둘레 작은 깔때기 셋, 흙·잎·돌이 감겨 오르고, 끝에 흙먼지가 사방으로 밀려 나간다. 1.4초.
## (참고: Dota2 Invoker Tornado, LoL Janna R 사방으로 밀어내는 바람)
static func gale(parent: Node, center: Vector3, r: float, delay: float) -> void:
	var y := Vector3.UP
	for i in 3:
		var rr: float = r * [1.0, 0.75, 0.5][i]
		var sgn := -1.0 if i % 2 == 0 else 1.0
		VOL.shell(parent, VOL.blades(3, 110.0, 0.18, 0.5), "wind" if i != 1 else "wind_glow", Transform3D(Basis.IDENTITY.scaled(Vector3(rr, 1.2, rr)), center + y * (0.1 + 0.25 * i)), 1.4 + delay * 0.5, delay * 0.5, sgn * (1.3 + 0.3 * i), Vector3(0.5, 1.0, 0.5), 0.35, 0.7)
	_funnel(parent, center, r * 0.6, r * 1.6, 1.4, delay, true)
	for k in 3:
		var a := TAU * k / 3.0 + 0.4
		_funnel(parent, center + Vector3(cos(a), 0, sin(a)) * r * 0.68, r * 0.24, r * 0.8, 1.1, delay + 0.1 * k, true)
	emitter(parent, "dust", Transform3D(Basis.IDENTITY, center + y * 0.3), [r * 0.7, r * 0.2], 40, 1.0, Vector2(1.6, 2.6), Vector2(3.0, 7.0), -1.0, 25.0, 1.1, delay)
	emitter(parent, "leaf", Transform3D(Basis.IDENTITY, center + y * 0.4), [r * 0.8, r * 0.1], 50, 1.0, Vector2(0.16, 0.3), Vector2(4.0, 9.0), -1.5, 40.0, 1.1, delay)
	emitter(parent, "rock", Transform3D(Basis.IDENTITY, center + y * 0.4), [r * 0.6, r * 0.1], 20, 1.0, Vector2(0.25, 0.5), Vector2(5.0, 9.0), 6.0, 30.0, 1.0, delay)
	emitter(parent, "quake_dust", Transform3D(Basis.IDENTITY, center + y * 0.4), [r * 0.6, r * 0.2], 30, 1.2, Vector2(2.6, 4.0), Vector2(0.5, 1.5), 0.0, 30.0, 0.0, delay + 1.2, 1.0, Vector2(7.0, 11.0), 3.5)
	ground(parent, "wash", center + y * 0.18, Basis.IDENTITY.scaled(Vector3.ONE * r * 2.1), delay + 1.8, 0.25, 0.0, delay * 0.5,
			Color(0.1, 0.12, 0.08, 0.4), Color("bfe0b0"), Color("f8fff0"))
	parent.get_tree().create_timer(delay, false).timeout.connect(func():
		if is_instance_valid(parent) and parent.is_inside_tree():
			ElementSkills3D._shake(parent, 0.14, 0.35))


## 물줄기(basic, 직선) v2: 좁은 물 부채(곧게 뻗는 물줄기 몸통 + 밝은 심)가 길을 따라 쏘아지고, 물방울과 끝에서 솟는 물.
static func jet(parent: Node, origin: Vector3, dir: Vector3, length: float, width: float) -> void:
	var y := Vector3.UP
	var d := Vector3(dir.x, 0.0, dir.z).normalized()
	var across := y.cross(d)
	var face := Basis(across, y, d)
	var b := _dir_basis(across, d)
	var speed := length / 0.3
	VOL.shell(parent, VOL.fan(14.0, 0.8), "water", Transform3D(face.scaled(Vector3(length, 1.2, length)), origin + y * 0.6), 0.6, 0.0, 0.0, Vector3(0.1, 1.0, 0.1), 0.3, 0.45, 2.6)
	VOL.shell(parent, VOL.fan(8.0, 1.0), "water_glow", Transform3D(face.scaled(Vector3(length, 1.2, length)), origin + y * 0.75), 0.45, 0.03, 0.0, Vector3(0.1, 1.0, 0.1), 0.28, 0.4, 3.2)
	emitter(parent, "spray_drop", Transform3D(b, origin + d * 0.6 + y * 1.1), 0.25, 70, 0.45, Vector2(0.2, 0.34), Vector2(speed * 0.7, speed * 0.95), 6.0, 9.0, 0.14, 0.0, 0.0)
	VOL.shell(parent, VOL.tube(0.3, 0.8, 1.2), "water", Transform3D(Basis.IDENTITY.scaled(Vector3(1.2, 2.2, 1.2)), origin + d * length * 0.95), 0.6, 0.3, 0.3, Vector3(0.5, 0.1, 0.5), 0.15, 0.3, 1.5)
	ground(parent, "wet", origin + d * length * 0.5 + y * 0.18, Basis(across * width * 0.6, y, d * length * 0.5), 1.4, 0.25, 0.0, 0.05,
			Color(0.03, 0.1, 0.18, 0.5), Color("6fd2f2"), Color("e8fbff"))


static func _gust_material() -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = GUST_SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	m.render_priority = 10
	m.set_shader_parameter(&"noise", load(DIR + "noise_flow.png"))
	_mats["gust"] = m
	return m


## 3묶음: 부채꼴로 퍼져 나가는 앞머리(활 모양 띠). 바람·물·흙이 색과 결만 다르고, 스킬마다 함께 나오는 입자·자국이 다르다.
## 빽빽한 적 무리에 입자가 묻혀 안 보였다(a1·a2) → 선풍처럼 몸 위로 비쳐 보이는 띠를 앞세운다.
const ARC_SHADER := """shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled, fog_disabled, blend_mix;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec4 c_body : source_color = vec4(0.7, 0.95, 0.85, 1.0);
uniform vec4 c_edge : source_color = vec4(1.0);
uniform float streaks = 6.0;
instance uniform float fade = 1.0;
instance uniform float flow = 0.0;
void fragment() {
	float along = UV.x;               // 부채꼴 한쪽 끝 0 → 다른 끝 1
	float across = UV.y;              // 안쪽 0 → 바깥(앞머리) 1
	float n = texture(noise, vec2(along * streaks, across * 0.6 - flow)).r;
	float ends = smoothstep(0.0, 0.18, along) * smoothstep(1.0, 0.82, along);
	float lead = smoothstep(0.55, 0.95, across);
	float body = smoothstep(0.0, 0.6, across) * (1.0 - smoothstep(0.97, 1.0, across));
	ALBEDO = mix(c_body.rgb, c_edge.rgb, lead * (0.5 + 0.5 * n));
	ALPHA = clamp(body * ends * (0.6 + 0.4 * n) * (0.6 + 0.4 * lead) * fade * c_body.a, 0.0, 1.0);
}
"""
const ARC_LOOKS := {
	"wind": [Color(0.75, 0.96, 0.88, 0.9), Color("ffffff"), 7.0],
	"water": [Color(0.18, 0.55, 0.85, 0.95), Color("e8fbff"), 5.0],
	"earth": [Color(0.74, 0.6, 0.4, 1.0), Color("fff0c8"), 4.0],  # a4: 어두운 흙색은 밤 풀밭에 묻혔다
	"steel": [Color(0.72, 0.84, 1.0, 0.95), Color("ffffff"), 6.0],  # 6묶음 발테르 대지 분쇄
}
static var _arc_meshes := {}


static func _arc_mesh(angle: float) -> ArrayMesh:
	var key := int(angle)
	if _arc_meshes.has(key):
		return _arc_meshes[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg := 24
	var half := deg_to_rad(angle * 0.5)
	for i in seg:
		var u0 := float(i) / seg
		var u1 := float(i + 1) / seg
		var a0 := lerpf(-half, half, u0)
		var a1 := lerpf(-half, half, u1)
		# 로컬 +Z가 앞. 안쪽 반지름 0.55, 바깥 1.0
		var p := [Vector3(sin(a0), 0, cos(a0)) * 0.55, Vector3(sin(a1), 0, cos(a1)) * 0.55, Vector3(sin(a1), 0, cos(a1)), Vector3(sin(a0), 0, cos(a0))]
		var uv := [Vector2(u0, 0), Vector2(u1, 0), Vector2(u1, 1), Vector2(u0, 1)]
		for k in [0, 1, 2, 0, 2, 3]:
			st.set_uv(uv[k])
			st.add_vertex(p[k])
	_arc_meshes[key] = st.commit()
	return _arc_meshes[key]


## 앞머리 한 장: from_r → reach 까지 grow초에 퍼지며 끝에서 옅어진다. height = 땅에서 띄우는 높이.
static func _arc_front(parent: Node, look: String, origin: Vector3, dir: Vector3, reach: float, angle: float, grow: float, delay: float, height: float, from_r := 0.15) -> void:
	var m: ShaderMaterial = _mats.get("arc_" + look)
	if m == null:
		var sh := Shader.new()
		sh.code = ARC_SHADER
		m = ShaderMaterial.new()
		m.shader = sh
		m.render_priority = 10
		var lk: Array = ARC_LOOKS[look]
		m.set_shader_parameter(&"noise", load(DIR + "noise_flow.png"))
		m.set_shader_parameter(&"c_body", lk[0])
		m.set_shader_parameter(&"c_edge", lk[1])
		m.set_shader_parameter(&"streaks", lk[2])
		_mats["arc_" + look] = m
	var mi := MeshInstance3D.new()
	mi.name = &"ProArc_" + look
	mi.mesh = _arc_mesh(angle)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = reach
	parent.add_child(mi)
	var d := Vector3(dir.x, 0.0, dir.z).normalized()
	var face := Basis(Vector3.UP.cross(d), Vector3.UP, d)
	mi.global_position = origin + Vector3.UP * height
	mi.set_instance_shader_parameter(&"fade", 0.0)
	mi.add_to_group(&"skill_vfx_3d")
	var tw := mi.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	if delay > 0.0:
		tw.tween_interval(delay)
	tw.tween_method(func(v: float):
		var rr := reach * lerpf(from_r, 1.0, 1.0 - pow(1.0 - v, 2.0))
		mi.basis = face.scaled(Vector3(rr, 1.0, rr))
		mi.set_instance_shader_parameter(&"flow", v * 2.0)
		mi.set_instance_shader_parameter(&"fade", minf(v * 6.0, 1.0) * (1.0 - smoothstep(0.6, 1.0, v))), 0.0, 1.0, grow)
	tw.tween_callback(mi.queue_free)



## 보라 낙뢰(high) v2: 지연 동안 판 위에 보라 전기 막(위로 좁아지는 반투명 돔)이 서고 바닥에 전기 가지가 지글거림(예고)
## → 기존 낙뢰 다섯 줄기(공용 _bolt) → 내리칠 때마다 바닥 가지가 다시 번쩍(세 번), 판 안 적 몸에 전기 → 돔이 녹아 사라짐. 고리·원판 없음.
## (참고: Dota2 Disruptor Static Storm 판 위 전기 막, Zeus Thundergod's Wrath, LoL Xerath R·Kennen R 몸에 감기는 전기)
static func storm_field(parent: Node, center: Vector3, r: float, delay: float) -> void:
	var y := Vector3.UP
	var seed_v := int(Time.get_ticks_usec() % 100000)
	ground(parent, "crack", center + y * 0.22, Basis.IDENTITY.scaled(Vector3.ONE * r * 2.0), delay + 1.6, maxf(delay, 0.1), delay + 0.6, 0.0,
			Color(0.06, 0.03, 0.1, 0.8), Color("8a5cff"), Color("efe6ff"))
	VOL.shell(parent, VOL.tube(1.0, 0.45, 0.8), "spark_dome", Transform3D(Basis.IDENTITY.scaled(Vector3(r, 5.0, r)), center), delay + 1.1, 0.0, 0.3, Vector3(0.6, 0.3, 0.6), maxf(delay, 0.15), 0.6, 1.0)
	var flat := Basis.IDENTITY.scaled(Vector3(r, 1.0, r))
	VOL.shell(parent, VOL.branches(10, seed_v, 0.05, 0.2), "spark", Transform3D(flat, center), maxf(delay, 0.15), 0.0, 0.4, Vector3(0.3, 1.0, 0.3), maxf(delay, 0.15), 0.8)
	for k in 3:   # 내리칠 때마다 바닥 전기 가지가 다시 번쩍
		VOL.shell(parent, VOL.branches(12, seed_v + 11 * k, 0.07, 0.35), "spark", Transform3D(flat.rotated(y, 0.7 * k), center), 0.3, delay + 0.12 * k, 0.0, Vector3(0.3, 1.0, 0.3), 0.06, 0.4)
	VOL.shell(parent, VOL.tube(0.25, 0.5, 1.0), "spark", Transform3D(Basis.IDENTITY.scaled(Vector3(2.0, 7.0, 2.0)), center), 0.45, delay, 1.0, Vector3(0.5, 0.2, 0.5), 0.06, 0.4)
	emitter(parent, "spark", Transform3D(Basis.IDENTITY, center + y * 0.3), Vector3(r * 0.7, 0.0, r * 0.7), 60, 0.25, Vector2(0.2, 0.36), Vector2(2.0, 5.0), 0.0, 80.0, delay + 0.8, 0.0)
	emitter(parent, "spark", Transform3D(Basis.IDENTITY, center + y * 0.6), r * 0.6, 50, 0.35, Vector2(0.16, 0.3), Vector2(6.0, 11.0), 0.0, 90.0, 0.0, delay, 1.0)
	flash(parent, center + y * 3.0, Color("b48cff"), 5.0, r * 2.4, 0.3, 0.5, delay)
	ground(parent, "scorch", center + y * 0.2, Basis.IDENTITY.scaled(Vector3.ONE * r * 1.6), 1.4, 0.1, 0.4, delay,
			Color(0.08, 0.04, 0.12, 0.6), Color("8a5cff"), Color("efe6ff"))
	for e in parent.get_tree().get_nodes_in_group(&"enemies_3d"):
		var n := e as Node3D
		if n != null and n.global_position.distance_to(center) <= r + 0.5:
			body_spark(parent, n.global_position, delay + 0.05, 0.7)


## 서리 감옥(high) v2: 판 전체 바닥이 하늘색 금으로 얼어붙는 순간, 둘레에서 얼음 돔(위로 좁아지는 반투명 얼음 막, 서리 결이 흐름)이
## 0.2초에 솟아 기절 시간 동안 가두고, 안쪽에 낮게 깔린 냉기 → 끝에 돔이 깨져 얼음 조각이 튀고 녹는다. 흰색은 얼음 결의 가장 밝은 곳만.
## (참고: LoL Lissandra R 얼음 금과 덮는 얼음, Sejuani R 얼음 충격, Dota2 Winter Wyvern Cold Embrace 얼음 덩이)
static func frost_prison(parent: Node, center: Vector3, r: float, hold: float) -> void:
	var y := Vector3.UP
	flash(parent, center + y * 1.5, Color("bfe6ff"), 3.5, r * 2.0, 0.08, 0.4)
	ground(parent, "crack", center + y * 0.22, Basis.IDENTITY.scaled(Vector3.ONE * r * 2.1), hold + 1.4, 0.12, hold + 0.4, 0.0,
			Color(0.55, 0.75, 0.9, 0.55), Color("7fd0ff"), Color("ffffff"))
	var life := hold + 0.5
	var keep := hold / life
	VOL.shell(parent, VOL.tube(1.0, 0.5, 0.9), "frost", Transform3D(Basis.IDENTITY.scaled(Vector3(r, 3.6, r)), center), life, 0.0, 0.05, Vector3(0.8, 0.05, 0.8), 0.2, keep, 0.6)
	VOL.shell(parent, VOL.tube(0.95, 0.45, 0.9), "frost_glow", Transform3D(Basis.IDENTITY.scaled(Vector3(r * 0.97, 3.4, r * 0.97)), center), life, 0.03, -0.08, Vector3(0.8, 0.05, 0.8), 0.22, keep, 0.9)
	VOL.shell(parent, VOL.tube(0.8, 1.0, 1.0), "frost", Transform3D(Basis.IDENTITY.scaled(Vector3(r * 1.05, 1.2, r * 1.05)), center), 0.6, 0.0, 0.0, Vector3(0.3, 1.0, 0.3), 0.25, 0.4)
	emitter(parent, "frost_mist", Transform3D(Basis.IDENTITY, center + y * 0.3), [r * 0.9, r * 0.2], 26, hold + 0.6, Vector2(2.5, 4.0), Vector2(0.3, 0.8), 0.0, 30.0, 0.0, 0.05, 1.0)
	emitter(parent, "ice_chip", Transform3D(Basis.IDENTITY, center + y * 0.4), r * 0.5, 40, 0.9, Vector2(0.25, 0.5), Vector2(5.0, 10.0), 16.0, 50.0, 0.0, 0.0, 1.0)
	# 끝: 돔이 깨져 튀는 얼음
	emitter(parent, "ice_chip", Transform3D(Basis.IDENTITY, center + y * 2.0), [r * 0.9, r * 0.6], 60, 0.9, Vector2(0.3, 0.55), Vector2(3.0, 7.0), 16.0, 60.0, 0.0, hold, 1.0, Vector2(3.0, 6.0))
	flash(parent, center + y * 2.0, Color("cfefff"), 2.5, r * 1.8, 0.05, 0.3, hold)


## 얼음 송곳(mid) v2: 지연 동안 바닥에 서리 금이 번지며 냉기가 낮게 깔림(예고) → 기존 얼음 송곳이 솟는 순간 바깥으로 눕힌 얼음 물결 벽이 퍼지고,
## 가운데 밝은 냉기 기둥, 튀는 얼음 조각. (참고: Dota2 Tusk Ice Shards, Crystal Maiden Crystal Nova, LoL Lissandra W)
static func ice_spikes(parent: Node, center: Vector3, r: float, delay: float) -> void:
	var y := Vector3.UP
	ground(parent, "crack", center + y * 0.22, Basis.IDENTITY.scaled(Vector3.ONE * r * 1.9), delay + 1.8, maxf(delay, 0.1), delay + 0.3, 0.0,
			Color(0.55, 0.75, 0.9, 0.45), Color("7fd0ff"), Color("ffffff"))
	emitter(parent, "frost_mist", Transform3D(Basis.IDENTITY, center + y * 0.2), [r * 0.8, r * 0.2], 10, maxf(delay, 0.2) + 0.4, Vector2(2.0, 3.0), Vector2(0.2, 0.5), 0.0, 20.0, delay)
	VOL.shell(parent, VOL.tube(0.7, 1.0, 1.0), "frost", Transform3D(Basis.IDENTITY.scaled(Vector3(r * 1.05, 1.5, r * 1.05)), center), 0.7, delay, 0.0, Vector3(0.25, 0.8, 0.25), 0.3, 0.4)
	VOL.shell(parent, VOL.tube(0.25, 0.55, 1.2), "frost_glow", Transform3D(Basis.IDENTITY.scaled(Vector3(1.6, 4.0, 1.6)), center), 0.5, delay, 0.6, Vector3(0.5, 0.1, 0.5), 0.12, 0.4)
	emitter(parent, "ice_chip", Transform3D(Basis.IDENTITY, center + y * 0.4), Vector3(r * 0.6, 0.2, r * 0.6), 44, 0.8, Vector2(0.22, 0.42), Vector2(4.0, 8.0), 16.0, 35.0, 0.0, delay, 1.0)
	emitter(parent, "frost_mist", Transform3D(Basis.IDENTITY, center + y * 0.3), [r * 0.5, r * 0.1], 16, 1.2, Vector2(2.2, 3.4), Vector2(0.3, 0.8), 0.0, 30.0, 0.0, delay, 1.0, Vector2(4.0, 6.0), 3.0)


## 서리 분출(basic) v2: 몸에서 냉기가 0.3초에 판정 끝까지 바깥으로 눕힌 얼음 물결 벽으로 퍼지고(두 겹), 몸에 밝은 냉기 기둥,
## 기존 얼음 결정이 솟고, 냉기가 바깥으로 굴러 나간다. 고리·원판 없음. (참고: Dota2 Crystal Maiden Crystal Nova, Lich Frost Nova, LoL Lissandra W)
static func frost_burst(parent: Node, center: Vector3, r: float) -> void:
	var y := Vector3.UP
	flash(parent, center + y * 1.2, Color("bfe6ff"), 3.0, r * 1.8, 0.06, 0.35)
	# a2: 몸에 묻혀 약했다 → 판 전체가 하늘색 금으로 얼어붙고, 얼음 결 가지가 판정 끝까지 뻗는다
	ground(parent, "crack", center + y * 0.22, Basis.IDENTITY.scaled(Vector3.ONE * r * 2.1), 1.6, 0.12, 0.8, 0.0,
			Color(0.55, 0.75, 0.9, 0.55), Color("7fd0ff"), Color("ffffff"))
	VOL.shell(parent, VOL.branches(10, int(Time.get_ticks_usec() % 100000), 0.08, 0.1), "frost_glow", Transform3D(Basis.IDENTITY.scaled(Vector3(r * 1.05, 1.0, r * 1.05)), center + y * 0.05), 0.8, 0.0, 0.0, Vector3(0.2, 1.0, 0.2), 0.12, 0.4)
	VOL.shell(parent, VOL.tube(0.7, 1.0, 1.0), "frost", Transform3D(Basis.IDENTITY.scaled(Vector3(r, 1.8, r)), center), 0.8, 0.0, 0.1, Vector3(0.2, 0.6, 0.2), 0.3, 0.45)
	VOL.shell(parent, VOL.tube(0.75, 1.0, 1.0), "frost_glow", Transform3D(Basis.IDENTITY.scaled(Vector3(r * 0.92, 1.3, r * 0.92)), center), 0.5, 0.05, -0.1, Vector3(0.2, 0.6, 0.2), 0.3, 0.4)
	VOL.shell(parent, VOL.tube(0.3, 0.6, 1.2), "frost_glow", Transform3D(Basis.IDENTITY.scaled(Vector3(1.2, 3.2, 1.2)), center), 0.45, 0.0, 0.8, Vector3(0.5, 0.2, 0.5), 0.1, 0.4)
	emitter(parent, "frost_mist", Transform3D(Basis.IDENTITY, center + y * 0.3), [r * 0.3, r * 0.1], 22, 0.9, Vector2(2.2, 3.4), Vector2(0.5, 1.2), 0.0, 30.0, 0.0, 0.03, 1.0, Vector2(6.0, 9.0), 4.0)
	emitter(parent, "ice_chip", Transform3D(Basis.IDENTITY, center + y * 0.8), 0.6, 30, 0.6, Vector2(0.2, 0.36), Vector2(7.0, 11.0), 8.0, 80.0, 0.0, 0.0, 1.0)


## 대지 가시(mid) v2: 지연 동안 바닥이 갈라지며 붉게 달아오름(예고) → 기존 돌 가시가 솟는 순간 가운데 용암빛 기둥, 바깥으로 눕힌 흙먼지 물결 벽,
## 튀는 돌, 바깥으로 굴러 나가는 흙먼지. 고리 없음. (참고: Dota2 Lion·Nyx Impale, Tiny Avalanche, LoL Malphite R)
static func earth_spikes(parent: Node, center: Vector3, r: float, delay: float) -> void:
	var y := Vector3.UP
	ground(parent, "crack", center + y * 0.22, Basis.IDENTITY.scaled(Vector3.ONE * r * 2.2), delay + 1.8, maxf(delay, 0.1), delay + 0.4, 0.0,
			Color(0.06, 0.04, 0.02, 0.9), Color("ff8a2a"), Color("ffe0a0"))
	emitter(parent, "quake_dust", Transform3D(Basis.IDENTITY, center + y * 0.15), Vector3(r * 0.6, 0.0, r * 0.6), 8, 0.5, Vector2(1.0, 1.6), Vector2(0.5, 1.2), 0.0, 20.0, delay)
	VOL.shell(parent, VOL.tube(0.25, 0.6, 1.3), "magma", Transform3D(Basis.IDENTITY.scaled(Vector3(1.4, 2.0, 1.4)), center), 0.4, delay, 0.4, Vector3(0.4, 0.2, 0.4), 0.08, 0.4)
	VOL.shell(parent, VOL.tube(0.7, 1.0, 1.0), "dust_bright", Transform3D(Basis.IDENTITY.scaled(Vector3(r * 1.05, 1.8, r * 1.05)), center), 0.75, delay, 0.05, Vector3(0.25, 0.6, 0.25), 0.3, 0.4)
	emitter(parent, "rock", Transform3D(Basis.IDENTITY, center + y * 0.4), Vector3(r * 0.6, 0.2, r * 0.6), 50, 1.0, Vector2(0.5, 1.0), Vector2(8.0, 12.0), 20.0, 30.0, 0.0, delay, 1.0)
	# a2: 기존 가시(1.2~2.4m)는 적 무리에 묻혔다 → 둘레 쪽에 키 큰 돌 가시 아홉 개가 안쪽부터 솟고, 밑동마다 용암빛
	var rng := RandomNumberGenerator.new()
	rng.seed = int(Time.get_ticks_usec() % 100000)
	for i in 9:
		var a := TAU * (i + rng.randf_range(-0.3, 0.3)) / 9.0
		var out := Vector3(cos(a), 0, sin(a))
		var d := r * rng.randf_range(0.4, 0.9)
		var lean := Basis(out.cross(y).normalized(), -deg_to_rad(rng.randf_range(12, 28))) * Basis(y, rng.randf() * TAU)
		ElementSkills3D._crystal(parent, center + out * d, lean, rng.randf_range(1.1, 1.5), rng.randf_range(3.0, 4.2), delay + d / r * 0.15, 0.6, "stone")
		VOL.shell(parent, VOL.tube(0.5, 0.2, 1.0), "magma", Transform3D(Basis.IDENTITY.scaled(Vector3(1.0, 1.4, 1.0)), center + out * d), 0.45, delay + d / r * 0.15, 0.5, Vector3(0.4, 0.2, 0.4), 0.08, 0.4)
	VOL.shell(parent, VOL.branches(8, rng.seed, 0.08, 0.08), "magma_crack", Transform3D(Basis.IDENTITY.scaled(Vector3(r, 1.0, r)), center + y * 0.05), 0.7, delay, 0.0, Vector3(0.2, 1.0, 0.2), 0.08, 0.35)
	emitter(parent, "quake_dust", Transform3D(Basis.IDENTITY, center + y * 0.5), [r * 0.4, r * 0.1], 20, 1.1, Vector2(2.2, 3.4), Vector2(0.5, 1.5), 0.0, 30.0, 0.0, delay, 1.0, Vector2(6.0, 9.0), 4.0)


## 물기둥(mid, 단일) v2: 발밑 물이 끓듯 짧게 솟구쳤다(0.1초) 굵은 물기둥(짙은 물빛 몸통 + 밝은 심 + 바깥 물막)이 크게 솟고,
## 밑동에서 물 벽이 바깥으로 퍼지며, 물방울이 떨어진다. (참고: Dota2 Kunkka Torrent, LoL Nami Q)
static func geyser(parent: Node, at: Vector3) -> void:
	var y := Vector3.UP
	# 검토(4묶음 2차): 위에서 내려다보면 6.5m 관이 짧게 줄고 윗부분은 물빛 셰이더가 흐려 예전과 같아 보였다 → 11m로, 꼭대기 물보라 왕관과 떨어지는 물방울
	VOL.shell(parent, VOL.tube(0.35, 0.6, 1.3), "water", Transform3D(Basis.IDENTITY.scaled(Vector3(2.0, 11.0, 2.0)), at), 1.0, 0.0, 0.4, Vector3(0.6, 0.05, 0.6), 0.2, 0.45, 1.8)
	VOL.shell(parent, VOL.tube(0.2, 0.35, 1.2), "water_glow", Transform3D(Basis.IDENTITY.scaled(Vector3(1.6, 12.0, 1.6)), at), 0.8, 0.02, -0.5, Vector3(0.5, 0.05, 0.5), 0.18, 0.4, 2.2)
	emitter(parent, "spray", Transform3D(Basis.IDENTITY, at + y * 8.5), 0.8, 14, 0.8, Vector2(2.0, 3.2), Vector2(2.0, 4.0), 10.0, 70.0, 0.0, 0.15, 1.0, Vector2(2.0, 4.0))
	VOL.shell(parent, VOL.tube(0.55, 1.0, 1.0), "water", Transform3D(Basis.IDENTITY.scaled(Vector3(2.8, 1.4, 2.8)), at), 0.7, 0.05, 0.0, Vector3(0.3, 1.0, 0.3), 0.3, 0.35)
	emitter(parent, "spray_drop", Transform3D(Basis.IDENTITY, at + y * 1.2), 0.4, 80, 1.1, Vector2(0.22, 0.4), Vector2(10.0, 16.0), 18.0, 30.0, 0.0, 0.05, 0.9)
	ground(parent, "wet", at + y * 0.2, Basis.IDENTITY.scaled(Vector3.ONE * 3.4), 2.0, 0.2, 0.0, 0.0,
			Color(0.03, 0.1, 0.18, 0.55), Color("6fd2f2"), Color("e8fbff"))


## 낙석(basic) v2: 기존 떨어지는 바위는 그대로, 닿는 순간 땅이 붉게 갈라지고 짧은 충격 빛, 바깥으로 눕힌 흙먼지 물결 벽,
## 돌 파편이 튀고 흙먼지 덩어리가 바깥으로 굴러 나간다. 고리 없음. (참고: Dota2 Tiny Avalanche, Earth Spirit Boulder Smash)
static func rockfall(parent: Node, center: Vector3, r: float, delay: float) -> void:
	var y := Vector3.UP
	ground(parent, "crack", center + y * 0.22, Basis.IDENTITY.scaled(Vector3.ONE * r * 2.2), delay + 1.4, 0.06, delay + 0.35, delay,
			Color(0.06, 0.04, 0.02, 0.9), Color("a8561c"), Color("d89a60"))   # 검토 2차: 불빛 줄임
	# 검토 2차: 둥근 반투명 돔(dust_bright 관)·용암 별(magma_crack)·센 불빛이 바위보다 먼저 보였다 → 없애고, 떨어지는 3D 바위와 파편이 주인공
	var rng := RandomNumberGenerator.new()
	rng.seed = int(Time.get_ticks_usec() % 100000)
	var size := r * 1.35   # fix4: 1.0도 적 무리 속에 묻혔다. 검토 2차 뒤: 0.62는 어두운 땅 위에서 작은 점이었다
	# 떨어질 자리에 그림자가 짙어진다(바위가 어디로 오는지 읽힌다)
	ground(parent, "scorch", center + y * 0.04, Basis.IDENTITY.scaled(Vector3.ONE * size * 2.4), delay + 0.2, delay, 0.0, 0.0,
			Color(0.02, 0.015, 0.01, 0.6), Color(0.0, 0.0, 0.0), Color(0.0, 0.0, 0.0))
	var top := center + y * 12.0 + Vector3(rng.randf_range(-1.0, 1.0), 0.0, rng.randf_range(-1.0, 1.0))
	var rock := ElementSkills3D._crystal(parent, top, Basis(Vector3(1, 0.3, 0.2).normalized(), rng.randf() * TAU), size, size * 0.85, 0.0, delay + 0.2, "rock")   # fix4: 밝은 바위 재질(어두운 석재는 밤 땅에 묻힘)
	var tw := rock.create_tween().set_parallel()
	tw.tween_property(rock, "global_position", center + y * size * 0.3, delay).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(rock, "rotation", rock.rotation + Vector3(2.5, 0.0, 1.5), delay)
	emitter(rock, "quake_dust", Transform3D(Basis.IDENTITY, top), size * 0.4, 16, 0.45, Vector2(1.2, 2.0), Vector2(0.3, 0.8), 0.0, 40.0, delay)   # 떨어지며 끄는 흙먼지 꼬리
	for k in 5:   # 깨져 튀는 큰 돌 조각
		var out := Vector3(cos(k * TAU / 5.0 + 0.4), 0.0, sin(k * TAU / 5.0 + 0.4))
		ElementSkills3D._crystal(parent, center + out * r * 0.5, Basis(out.cross(y).normalized(), -0.7), rng.randf_range(1.2, 1.7), rng.randf_range(1.2, 1.7), delay, 0.8, "rock")   # fix4: 밝은 바위 재질(어두운 석재는 밤 땅에 묻힘)
	flash(parent, center + y * 1.0, Color("ffb46a"), 0.8, r * 1.6, 0.04, 0.2, delay)
	VOL.shell(parent, VOL.tube(0.3, 0.7, 1.3), "dirt", Transform3D(Basis.IDENTITY.scaled(Vector3(2.0, 3.2, 2.0)), center), 0.7, delay, 0.3, Vector3(0.4, 0.2, 0.4), 0.15, 0.4)
	emitter(parent, "rock", Transform3D(Basis.IDENTITY, center + y * 0.3), r * 0.4, 50, 0.9, Vector2(0.7, 1.3), Vector2(7.0, 12.0), 22.0, 45.0, 0.0, delay, 1.0)
	emitter(parent, "quake_dust", Transform3D(Basis.IDENTITY, center + y * 0.5), [r * 0.4, r * 0.1], 18, 1.0, Vector2(3.0, 4.6), Vector2(0.5, 1.5), 0.0, 30.0, 0.0, delay, 1.0, Vector2(6.0, 9.0), 4.0)
	# 최종 검토: 맞는 순간이 약했다 → 흙먼지가 적 키 높이(2 m 넘게)로 솟고, 큰 돌 파편이 0.4초 넘게 포물선으로 튄다. 불빛·돔 없음.
	emitter(parent, "quake_dust", Transform3D(Basis.IDENTITY, center + y * 0.6), r * 0.35, 30, 1.0, Vector2(3.0, 4.6), Vector2(4.0, 6.5), -0.5, 25.0, 0.0, delay, 1.0, Vector2(0.0, 0.0), 3.0)
	emitter(parent, "dust", Transform3D(Basis.IDENTITY, center + y * 0.8), r * 0.3, 16, 0.8, Vector2(2.0, 3.2), Vector2(3.0, 5.0), -0.3, 35.0, 0.0, delay, 1.0)
	# 8묶음 보강: 적 무리 속에서 안 보였다 → 흙먼지 기둥이 적 머리(약 2 m) 위 3~5 m까지 솟고, 돌 덩이도 머리 위로 높이 뜬다.
	emitter(parent, "dust", Transform3D(Basis.IDENTITY, center + y * 2.6), r * 0.25, 22, 1.1, Vector2(2.6, 4.2), Vector2(4.0, 7.5), -0.8, 18.0, 0.0, delay, 1.0)
	emitter(parent, "quake_dust", Transform3D(Basis.IDENTITY, center + y * 3.6), r * 0.3, 14, 1.2, Vector2(3.2, 5.0), Vector2(1.5, 3.5), -0.4, 50.0, 0.0, delay + 0.05, 1.0)
	chunks(parent, center + y * 2.2, 9, Vector2(0.8, 1.3), Vector2(7.0, 10.0), delay, 0.9, 2.4)   # 2차: 0.45~0.8은 적 무리에 가려 안 보였다. 8묶음: 머리 위로(최고 약 4~5 m)


## 큰 돌 파편(3D 바위 덩이)이 바깥·위로 튀어 포물선을 그리며 떨어진다. life초 동안 날고 땅에서 줄어 사라진다.
static func chunks(parent: Node, at: Vector3, n: int, size: Vector2, speed: Vector2, delay: float, life: float, drop := 0.3) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(Time.get_ticks_usec() % 100000) + n
	for k in n:
		var a := TAU * k / n + rng.randf_range(-0.3, 0.3)
		var v := Vector3(cos(a), 0.0, sin(a)) * rng.randf_range(speed.x, speed.y) * 0.6 + Vector3.UP * rng.randf_range(speed.x, speed.y)
		var w := rng.randf_range(size.x, size.y)
		var c := ElementSkills3D._crystal(parent, at, Basis(Vector3(rng.randf(), 1, rng.randf()).normalized(), rng.randf() * TAU), w, w * 0.8, delay, life - 0.1, "rock")
		var tw := c.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
		tw.tween_interval(delay)
		tw.tween_method(func(t: float):
			var p := at + v * t + Vector3.DOWN * 9.0 * t * t
			c.global_position = Vector3(p.x, maxf(p.y, at.y - drop), p.z)
			c.rotation += Vector3(0.15, 0.1, 0.05), 0.0, life, life)


## ── 5묶음 v2(2026-12-24): 기본 단일·투사체 ── 참고와 결정: D:/game-art/skill-vfx-pro-20261223/batch5/README.md
## 날아가는 탄(기존 Projectile.fly)의 경로·시점·추적은 그대로 두고 모습만 바꾼다: 밝은 심 + 속성색 몸통(겹 두 장, 진행 방향으로 늘인 관) + 꼬리 입자.
## 맞는 순간: 속성색 터짐(바깥으로 눕힌 짧은 관 벽 + 밝은 심 기둥) + 속성 입자. 기본 스킬도 0.4초 이상 남는다.
## (참고: Dota2 Lina Dragon Slave·Skywrath Arcane Bolt·Zeus Lightning Bolt, LoL Brand Q 밝은 노란 심과 주황 꼬리)
const COMET := {
	# 속성: [심 겹, 몸통 겹, 꼬리 입자, 꼬리 입자 2, 빛 색]
	"fire": ["fire", "fire_body", "ember", "smoke", Color("ff8a2a")],
	"lightning": ["spark", "spark_body", "spark", "spark", Color("b48cff")],
	"water": ["water_glow", "water", "spray", "spray_drop", Color("6fd2f2")],
	"ice": ["frost_glow", "frost", "frost_mist", "mist", Color("bfe6ff")],
	"earth": ["magma", "dust", "rock", "quake_dust", Color("ffb46a")],
	"wind": ["wind_glow", "wind", "speedline", "leaf", Color("9ff0d8")],
}


static func comet(parent: Node, flight_mesh: Node3D, element: String, flight: float, big := false) -> void:
	if not COMET.has(element) or not is_instance_valid(flight_mesh):
		return
	var c: Array = COMET[element]
	var s := 1.5 if big else 1.0
	flight_mesh.visible = element == "earth"   # 예전 탄 메시는 경로만 맡는다(돌 탄환은 돌덩이 메시를 그대로 보인다)
	var head := Node3D.new()
	head.name = &"ProComet"
	head.top_level = true
	parent.add_child(head)
	head.add_to_group(&"skill_vfx_3d")
	head.global_position = flight_mesh.global_position
	var parts: Array[MeshInstance3D] = []
	# 5묶음 검토: 넓은 관 입구가 앞을 향해 빗자루·원뿔로 보였다 → 앞은 둥글고 밝은 머리 구, 관은 가늘게 뒤로만 늘어진다
	var orb := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.32 * s
	sph.height = 0.64 * s
	sph.radial_segments = 16
	sph.rings = 8
	orb.mesh = sph
	orb.material_override = _orb_mat(c[4])
	orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	head.add_child(orb)
	for k in 2:
		var mi := MeshInstance3D.new()
		mi.mesh = VOL.tube(0.3, 0.02, 0.8) if k == 0 else VOL.tube(0.42, 0.0, 0.6)
		mi.material_override = VOL.material(c[k])
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		head.add_child(mi)
		parts.append(mi)
	var trail := emitter(parent, c[2], Transform3D(Basis.IDENTITY, head.global_position), 0.2 * s, 26 if element != "earth" else 10, 0.35, Vector2(0.06, 0.12) * s if c[2] == "spark" else Vector2(0.4, 0.7) * s if c[2] == "flame" else (Vector2(0.1, 0.18) * s if c[2] == "ember" else Vector2(0.2, 0.36) * s), Vector2(0.3, 1.2), 0.0, 180.0, flight)
	var trail2 := emitter(parent, c[3], Transform3D(Basis.IDENTITY, head.global_position), 0.25 * s, 14, 0.5, Vector2(0.9, 1.4) * s if c[3] in ["frost_mist", "quake_dust"] else (Vector2(0.05, 0.1) * s if c[3] == "spark" else Vector2(0.2, 0.32) * s), Vector2(0.2, 0.8), 0.0, 180.0, flight)
	var light := OmniLight3D.new()
	light.light_color = c[4]
	light.light_energy = 1.6
	light.omni_range = 3.5 * s
	light.shadow_enabled = false
	head.add_child(light)
	var last := [head.global_position]
	# 탄·꼬리 입자는 약하게 잡는다: 먼저 지워지면 직접 잡은 lambda가 부를 때마다 오류를 찍는다(HITCH.md)
	var mesh_ref: WeakRef = weakref(flight_mesh)
	var trail_refs := [weakref(trail), weakref(trail2)]
	var step := func(v: float):
		var fm := mesh_ref.get_ref() as Node3D
		if fm == null or not is_instance_valid(head):
			return
		var p: Vector3 = fm.global_position
		var d: Vector3 = p - last[0]
		if d.length() > 0.01:
			# 관의 Y축 = 진행 반대(꼬리가 뒤로 늘어진다)
			var back := -d.normalized()
			var side := back.cross(Vector3.UP if absf(back.y) < 0.95 else Vector3.RIGHT).normalized()
			var b := Basis(side, back, side.cross(back))
			parts[0].global_transform = Transform3D(b.scaled_local(Vector3(0.85, 3.0, 0.85) * s), p)   # v3: 더 굵고 길게
			parts[1].global_transform = Transform3D(b.scaled_local(Vector3(1.4, 4.6, 1.4) * s), p)
		last[0] = p
		head.global_position = p
		for r: WeakRef in trail_refs:
			var q := r.get_ref() as Node3D
			if q != null:
				q.global_position = p
		for m in parts:
			m.set_instance_shader_parameter(&"t", v * flight * 3.0)
			m.set_instance_shader_parameter(&"fade", 1.0)
	var tw := head.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tw.tween_method(step, 0.0, 1.0, flight)
	tw.tween_callback(head.queue_free)


static var _orbs := {}
static func _orb_mat(col: Color) -> StandardMaterial3D:
	if not _orbs.has(col):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.albedo_color = col.lerp(Color.WHITE, 0.45)
		m.no_depth_test = false
		_orbs[col] = m
	return _orbs[col]


## 맞는 순간(단일·투사체 폭발): 속성색 짧은 관 벽이 바깥으로 퍼지고 밝은 심 기둥, 속성 입자. r = 터지는 반지름.
static func impact(parent: Node, foot: Vector3, at: Vector3, element: String, r := 2.0) -> void:   # v3: 1.6은 무리 속에서 예전과 구분이 안 됐다
	if not COMET.has(element):
		return
	var c: Array = COMET[element]
	if element == "lightning":
		r *= 0.8   # v4: 보라 빛 기둥이 중급(라이트닝 체인)보다 커 보였다
	# 최종 검토: 위가 벌어진 투명 컵(관)과 둥근 테가 모든 속성에서 똑같이 보였다 → 관·고리 벽을 빼고 속성마다 다른 모양.
	# 가운데에는 위로 좁아지는 작은 심(뾰족 끝, 윗테 없음)만 남긴다.
	VOL.shell(parent, VOL.tube(0.3, 0.0, 1.0), c[1] if element == "lightning" else c[0], Transform3D(Basis.IDENTITY.scaled(Vector3(0.7 * r, 1.6 * r, 0.7 * r)), foot), 0.3, 0.0, 0.8, Vector3(0.6, 0.1, 0.6), 0.08, 0.3, 2.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(Time.get_ticks_usec() % 100000)
	match element:
		"fire":   # 불꽃 혀: 바깥으로 기운 뾰족한 불길 여섯 갈래
			for k in 6:
				var a := TAU * k / 6.0 + rng.randf_range(-0.3, 0.3)
				var out := Vector3(cos(a), 0.0, sin(a))
				var lean := Basis(out.cross(Vector3.UP).normalized(), -deg_to_rad(rng.randf_range(22.0, 40.0)))
				VOL.shell(parent, VOL.tube(0.3, 0.0, 1.0), "fire" if k % 2 == 0 else "fire_body", Transform3D(lean.scaled_local(Vector3(0.5 * r, rng.randf_range(1.2, 1.7) * r, 0.5 * r)), foot + out * 0.3 * r), 0.6, 0.02 * k, 0.0, Vector3(0.5, 0.1, 0.5), 0.12, 0.4, 2.2)
		"water":   # 튀는 물방울: 위·바깥으로 터졌다 떨어지는 굵은 물방울 + 낮은 물보라
			emitter(parent, "spray_drop", Transform3D(Basis.IDENTITY, at), 0.3 * r, 34, 0.7, Vector2(0.14, 0.26) * r, Vector2(5.0, 8.5), 16.0, 70.0, 0.0, 0.0, 1.0)
			emitter(parent, "spray", Transform3D(Basis.IDENTITY, foot + Vector3.UP * 0.3), 0.4 * r, 10, 0.6, Vector2(0.6, 1.0) * r, Vector2(1.5, 3.0), 2.0, 80.0, 0.0, 0.0, 1.0)
		"wind":   # 얇은 베는 줄: 몸을 가로지르는 가는 바람 날 세 줄이 엇갈려 지나간다
			for k in 3:
				var bs := Basis(Vector3.UP, rng.randf() * PI) * Basis(Vector3.RIGHT, -1.15) * Basis(Vector3.BACK, rng.randf_range(-0.4, 0.4))
				VOL.shell(parent, VOL.wall(0.0), "wind_glow", Transform3D(bs.scaled_local(Vector3(2.6 * r, 0.16 * r, 1.0)), at + Vector3.UP * (0.3 * k - 0.4) - bs.y * 0.08 * r), 0.34, 0.09 * k, 0.0, Vector3(0.2, 1.0, 1.0), 0.07, 0.4, 3.0)
		"ice":   # 결정 조각: 맞은 자리에서 바깥으로 기운 얼음 결정이 솟았다 부서진다
			for k in 4:   # 8묶음: 6개는 첫 사용 32~35 ms → 4개로 줄이고 하나하나 조금 굵게
				var a := TAU * k / 4.0 + rng.randf_range(-0.3, 0.3)
				var out := Vector3(cos(a), 0.0, sin(a))
				ElementSkills3D._crystal(parent, foot + out * 0.35 * r, Basis(out.cross(Vector3.UP).normalized(), -deg_to_rad(rng.randf_range(25.0, 45.0))), rng.randf_range(0.45, 0.6) * r, rng.randf_range(0.9, 1.3) * r, 0.0, 0.45, "ice")
		"earth":   # 파편과 먼지: 돌 조각이 솟았다 무너지고 흙먼지
			for k in 4:
				var a := TAU * k / 4.0 + rng.randf_range(-0.4, 0.4)
				var out := Vector3(cos(a), 0.0, sin(a))
				ElementSkills3D._crystal(parent, foot + out * 0.4 * r, Basis(out.cross(Vector3.UP).normalized(), -deg_to_rad(rng.randf_range(20.0, 40.0))) * Basis(Vector3.UP, a), rng.randf_range(0.45, 0.6) * r, rng.randf_range(0.6, 0.9) * r, 0.0, 0.45, "rock")
	var t := Transform3D(Basis.IDENTITY, at)
	if element == "lightning":   # 검토: 흰 종이 별 조각 → 보라 전기 줄기 몇 가닥 + 짧은 섬광
		var cam := parent.get_viewport().get_camera_3d() if parent.is_inside_tree() else null
		var view := (cam.global_position - at).normalized() if cam else Vector3.UP
		var sv := int(Time.get_ticks_usec() % 100000)
		for k in 4:
			var out := Vector3(cos(k * 1.7 + 0.3), 0.6 - 0.35 * k, sin(k * 1.7 + 0.3)).normalized() * 1.5 * r
			VOL.shell(parent, VOL.bolt_strip(at, at + out, view, sv + k * 7, 0.07, 2), "spark", Transform3D.IDENTITY, 0.32, 0.03 * k, 0.0, Vector3.ONE, 0.01, 0.4)
	emitter(parent, c[2], t, 0.3 * r, 36, 0.5, Vector2(0.06, 0.12) * r if c[2] == "spark" else Vector2(0.5, 0.9) * r if c[2] == "flame" else (Vector2(0.08, 0.14) * r if c[2] == "ember" else Vector2(0.22, 0.4) * r), Vector2(4.0, 8.0), 6.0, 90.0, 0.0, 0.0, 1.0)
	emitter(parent, c[3], t, 0.3 * r, 10, 0.7, Vector2(1.2, 2.0) * r if c[3] in ["frost_mist", "quake_dust"] else (Vector2(0.05, 0.1) * r if c[3] == "spark" else Vector2(0.2, 0.34) * r), Vector2(1.0, 3.0), 0.0, 80.0, 0.0, 0.02, 1.0, Vector2(2.0, 4.0))
	flash(parent, at + Vector3.UP * 0.5, c[4], 3.0, 4.0 * r, 0.05, 0.3)


## 창(화염창·서리창): 손에서 표적까지 0.1초에 꿰뚫는 속성색 창(가늘고 긴 관 두 겹, 끝이 뾰족) + 지나간 자리 꼬리 입자, 0.4초에 녹는다.
static func spear(parent: Node, from: Vector3, to: Vector3, element: String) -> void:
	if not COMET.has(element):
		return
	var c: Array = COMET[element]
	var d := to - from
	var len := d.length()
	if len < 0.1:
		return
	var up := d / len
	var side := up.cross(Vector3.UP if absf(up.y) < 0.95 else Vector3.RIGHT).normalized()
	var b := Basis(side, up, side.cross(up))
	VOL.shell(parent, VOL.tube(0.35, 0.02, 0.9), c[0], Transform3D(b.scaled_local(Vector3(0.5, len, 0.5)), from), 0.42, 0.0, 2.0, Vector3(1.0, 0.1, 1.0), 0.1, 0.4, 3.0)
	VOL.shell(parent, VOL.tube(0.6, 0.05, 0.8), c[1], Transform3D(b.scaled_local(Vector3(0.8, len * 1.05, 0.8)), from), 0.45, 0.0, -1.5, Vector3(1.0, 0.1, 1.0), 0.1, 0.4, 2.0)
	emitter(parent, c[2], Transform3D(_dir_basis(side, -up), from + d * 0.5), Vector3(0.1, len * 0.45, 0.1), 24, 0.4, Vector2(0.3, 0.55) if c[2] in ["flame", "spark"] else Vector2(0.18, 0.3), Vector2(0.5, 1.5), 0.0, 40.0, 0.1)


## 발화: 맞은 적 발밑에서 불기둥이 0.6초 솟아 타오르고(속성색 두 겹 + 밝은 심), 불씨가 오른다.
static func ignite(parent: Node, foot: Vector3) -> void:
	# v3: 무리 속에서 안 보였다 → 머리 위까지(3.4m) 솟는 불기둥(기본 스킬이라 중·상급보다 작게)
	VOL.shell(parent, VOL.tube(0.6, 0.25, 1.0), "fire_body", Transform3D(Basis.IDENTITY.scaled(Vector3(1.4, 3.4, 1.4)), foot), 0.8, 0.0, 0.6, Vector3(0.6, 0.1, 0.6), 0.2, 0.5, 1.4)
	VOL.shell(parent, VOL.tube(0.4, 0.15, 1.0), "fire", Transform3D(Basis.IDENTITY.scaled(Vector3(1.1, 3.0, 1.1)), foot), 0.7, 0.03, -0.8, Vector3(0.6, 0.1, 0.6), 0.18, 0.5, 1.8)
	emitter(parent, "ember", Transform3D(Basis.IDENTITY, foot + Vector3.UP * 0.8), 0.5, 24, 1.0, Vector2(0.2, 0.32), Vector2(2.0, 4.5), -1.0, 25.0, 0.5)
	flash(parent, foot + Vector3.UP, Color("ff8a2a"), 2.5, 4.0, 0.2, 0.4)
