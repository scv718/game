extends Node3D

const Geo := preload("res://scripts/vfx/skill_geometry.gd")
const STONE := preload("res://shaders/skill_meteor_stone.gdshader")
const WAKE := preload("res://shaders/skill_meteor_wake.gdshader")
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
const FIRE := Color("ff5518")
const GOLD := Color("ffb832")
const HOT := Color("fffbd1")
const COAL := Color("522237")
## 2026-12-23 화려함 보강: 떨어지는 동안 바닥이 달아오르고, 충돌에 바깥 충격파·불씨·연기·짧은 흔들림.
## 시험판(SmoothVfx3D)의 충격파·광원·입자 구성을 이 파일의 Geo 메시로 옮겼다. 화면 전체를 덮는 색은 쓰지 않는다.
## 2026-12-23 2차(레퍼런스: 디아블로 3·4 메테오 프레임 분석): 충돌 순간 크기를 판정 범위의 1.5~1.7배로 키우고,
## 불기둥·바위 파편·짙은 연기·불빛 남은 균열(약 3초)·맞은 적이 바깥으로 젖혀지는 반응을 더했다. 피해·범위·시점은 그대로다.
const AFTERMATH := 3.0
const FLASH_TIME := 0.6
const PILLAR_TIME := 0.6
const ROCKS := 10
const LEAN := 0.34
const EMBER_ENERGY := 2.6
const FLASH_ENERGY := 9.0
const OMEN_ENERGY := 2.4
const RING_TIME := 0.45
const SHAKE := 0.3
const SHAKE_TIME := 0.3
## 운석 여러 개가 겹쳐 떨어져도 흔들림은 하나만: 앞의 흔들림이 끝나기 전 충돌은 흔들지 않는다.
static var _shake_until_ms := 0

static var _meshes: Dictionary
var _radius: float
var _view: Basis
var _flight: Node3D
var _path: Vector3
var _stone: MeshInstance3D
var _wake: MeshInstance3D
var _sparks: MeshInstance3D
var _warning: MeshInstance3D
var _delay: float
var _timer: SceneTreeTimer
var _elapsed := 0.0
var _flash: OmniLight3D
var _wave: MeshInstance3D
var _ring: MeshInstance3D
var _heat: MeshInstance3D
var _omen: OmniLight3D
var _pillar: MeshInstance3D
var _ember: OmniLight3D


static func play(parent: Node, center: Vector3, radius: float, delay: float) -> void:
	if not is_instance_valid(parent) or not parent.is_inside_tree() or parent.is_queued_for_deletion() or radius <= 0.0:
		return
	if _meshes.is_empty():
		_meshes = {
			"stone": _stone_mesh(), "wake": _wake_mesh(), "sparks": _embers(),
			"warning": _circle(false), "wave": _circle(true),
			"impact": _burst(), "debris": _fragments(), "ash": _ash(), "scorch": _scorch(),
			"heat": _heat_disk(), "ring": _outer_ring(), "cinders": _cinders(), "smoke": _smoke(),
			"pillar": _pillar_mesh(), "fireball": _fireball(), "dome": _dome(), "cracks": _crack_glow(),
		}
	var fx := new()
	fx.name = &"SkillMeteor"
	fx.process_mode = Node.PROCESS_MODE_PAUSABLE
	parent.add_child(fx)
	fx.global_transform = Transform3D(Basis.IDENTITY, center)
	fx._start(radius, delay)


func _start(radius: float, delay: float) -> void:
	_radius = radius
	_view = Geo.view(self)
	_delay = delay
	if delay <= 0.0:
		_strike()
		return
	_warning = Geo.make(self, _meshes.warning, &"MeteorTelegraph", global_position + Y * 0.16,
			Basis.IDENTITY.scaled(Vector3.ONE * radius))
	_heat = Geo.make(self, _meshes.heat, &"MeteorHeat", global_position + Y * 0.12, Basis.IDENTITY.scaled(Vector3.ONE * radius))
	_omen = OmniLight3D.new()
	_omen.light_color = Color("ff6a2a")
	_omen.light_energy = 0.0
	_omen.omni_range = radius * 1.25
	add_child(_omen)
	_omen.position = Y * 1.0
	_flight = Node3D.new()
	add_child(_flight)
	_path = Y * 25.0 + _view.x * 10.4
	var axis := Geo.along(-_path.slide(_view.z), _view)
	_flight.basis = axis.scaled(Vector3.ONE * radius * 0.35)
	_stone = Geo.make(_flight, _meshes.stone, &"MeteorCrust", _flight.global_position, _flight.global_basis)
	_wake = Geo.make(_flight, _meshes.wake, &"MeteorWake", _flight.global_position, _flight.global_basis)
	_sparks = Geo.make(_flight, _meshes.sparks, &"MeteorEmbers", _flight.global_position, _flight.global_basis)
	_descend(0.0)
	_timer = get_tree().create_timer(delay, false, true)
	_timer.timeout.connect(_strike)


func _process(delta: float) -> void:
	if _timer != null:
		_descend(1.0 - _timer.time_left / _delay)
		return
	_elapsed += delta
	if _elapsed >= AFTERMATH:
		queue_free()
		return
	if is_instance_valid(_ember):
		_ember.light_energy = EMBER_ENERGY * (1.0 - smoothstep(0.4, AFTERMATH, _elapsed))
	if is_instance_valid(_pillar):
		# 불기둥: 0.08초 만에 솟고, 가늘어지며 사라진다.
		var p := _elapsed / PILLAR_TIME
		var h := _radius * (0.3 + 0.7 * smoothstep(0.0, 0.14, p))
		var w := _radius * lerpf(1.0, 0.4, smoothstep(0.1, 1.0, p))
		_pillar.basis = Basis(_view.x * w, _view.y * h, _view.z * _radius)
	if _elapsed >= FLASH_TIME:
		if is_instance_valid(_flash):
			_flash.queue_free()
			_wave.queue_free()
			_ring.queue_free()
		return
	var t := minf(_elapsed / 0.29, 1.0)
	_wave.scale = Vector3.ONE * _radius * (1.0 - 0.88 * (1.0 - t) * (1.0 - t))
	_wave.set_instance_shader_parameter(&"opacity", 1.0 - smoothstep(0.41, 1.0, t))
	_wave.visible = t < 1.0
	# 바깥 충격파: 판정 범위를 지나 1.35배까지 빠르게 퍼지고 옅어진다.
	var r := minf(_elapsed / RING_TIME, 1.0)
	_ring.scale = Vector3.ONE * _radius * (0.35 + 1.0 * (1.0 - pow(1.0 - r, 3.0)))
	_ring.set_instance_shader_parameter(&"opacity", 1.0 - smoothstep(0.25, 1.0, r))
	_ring.visible = r < 1.0 and ElementSkills3D.PRO.legacy   # v2(검토: 끝에 남는 큰 회색 고리가 어색함) → 새 방식은 굴러 나가는 흙먼지 덩어리(skill_pro.meteor_impact)
	_flash.light_energy = FLASH_ENERGY * pow(1.0 - smoothstep(0.02, FLASH_TIME, _elapsed), 1.6)


func _descend(t: float) -> void:
	_flight.position = Y * (_radius * 0.295) + _path * (1.0 - t * (0.41 + t * 0.59))
	_stone.basis = Basis(Vector3(0.82, -0.51, 0.34).normalized(), -1.3 + 2.87 * t)
	_wake.scale.x = lerpf(0.55, 0.82, smoothstep(0.0, 0.24, t)) + 0.29 * t
	_wake.set_instance_shader_parameter(&"phase", t)
	_sparks.set_instance_shader_parameter(&"phase", t)
	_warning.set_instance_shader_parameter(&"phase", t)
	_warning.set_instance_shader_parameter(&"opacity", lerpf(0.48, 1.0, smoothstep(0.0, 0.74, t)))
	# 바위가 가까워질수록 떨어질 자리가 달아오른다.
	_heat.set_instance_shader_parameter(&"opacity", 0.75 * t * t)
	_omen.light_energy = OMEN_ENERGY * t * t


func _strike() -> void:
	_timer = null
	if not is_inside_tree() or is_queued_for_deletion() or get_parent().is_queued_for_deletion():
		queue_free()
		return
	if _flight != null:
		_flight.hide()
		_flight.queue_free()
		_warning.hide()
		_warning.queue_free()
		_heat.queue_free()
		_omen.queue_free()
	# 마을 바닥은 0.16~0.2로 고르지 않아, 바닥 자국은 0.23 위에 둔다(이전 0.11은 땅에 묻혀 안 보였다).
	var ground := global_position + Y * 0.17
	var axes := Basis.IDENTITY.scaled(Vector3.ONE * _radius)
	_wave = Geo.make(self, _meshes.wave, &"MeteorShockwave", ground, axes.scaled(Vector3.ONE * 0.12))
	Geo.play(self, _meshes.scorch, &"MeteorScorch", ground + Y * 0.06, axes, AFTERMATH - 0.05, 0.0, 0.6)
	if ElementSkills3D.PRO.legacy:
		Geo.play(self, _meshes.ash, &"MeteorDust", ground, axes, 1.14, 0.02)
	Geo.play(self, _meshes.debris, &"MeteorDebris", ground + _view.z * (_radius * 0.23), axes, 0.81)
	var focus := ground + (Y * 0.31 + _view.z * 0.53) * _radius
	Geo.play(self, _meshes.impact, &"MeteorImpact", focus, _view.scaled(Vector3.ONE * _radius * 1.45), 0.32, 0.0, 0.18)
	_flash = OmniLight3D.new()
	_flash.light_color = Color("ff913f")
	_flash.light_energy = FLASH_ENERGY
	_flash.omni_range = _radius * 1.6
	add_child(_flash)
	_flash.position = Y * _radius * 0.45
	_ring = Geo.make(self, _meshes.ring, &"MeteorOuterWave", ground + Y * 0.02, axes.scaled(Vector3.ONE * 0.35))
	Geo.play(self, _meshes.cinders, &"MeteorCinders", ground + Y * 0.1, axes, 1.5)
	Geo.play(self, _meshes.smoke, &"MeteorSmoke", ground + Y * 0.3, _view.scaled(Vector3.ONE * _radius), 1.35, 0.04, 0.42)
	Geo.play(self, _meshes.dome, &"MeteorFlashDome", ground + Y * 0.05, axes, 0.26, 0.0, 0.0)
	Geo.play(self, _meshes.fireball, &"MeteorFireball", focus, _view.scaled(Vector3.ONE * _radius), 0.55, 0.0, 0.3)
	Geo.play(self, _meshes.cracks, &"MeteorCrackGlow", ground + Y * 0.075, axes, AFTERMATH - 0.05, 0.0, 0.55)
	_pillar = Geo.play(self, _meshes.pillar, &"MeteorPillar", ground, _view.scaled(Vector3.ONE * _radius), PILLAR_TIME, 0.0, 0.35)
	_ember = OmniLight3D.new()
	_ember.light_color = Color("ff5a1e")
	_ember.light_energy = EMBER_ENERGY
	_ember.omni_range = _radius * 1.5
	add_child(_ember)
	_ember.position = Y * 0.7
	_throw_rocks(ground)
	_lean_hit(ground)
	if not ElementSkills3D.PRO.legacy:  # 2026-12-24 2묶음: 그림 입자 불덩이·연기·흙먼지·식어 가는 구덩이(부모에 붙여 3초 뒤에도 마저 사라짐)
		ElementSkills3D.PRO.meteor_impact(get_parent(), global_position, _radius)
	# 짧고 묵직하게: 겹쳐도 각 흔들림이 카메라 오프셋을 절대값으로 정해 커지지 않는다.
	if Time.get_ticks_msec() >= _shake_until_ms:
		_shake_until_ms = Time.get_ticks_msec() + int((SHAKE_TIME + 0.05) * 1000)
		ElementSkills3D._shake(self, SHAKE, SHAKE_TIME)


static func _vertex(st: SurfaceTool, p: Vector3, heat: float, tone: float) -> void:
	st.set_normal(p.normalized())
	st.set_color(Color(heat, tone, 0.0))
	st.add_vertex(p)


static func _plate(st: SurfaceTool, corners: PackedVector3Array, rng: RandomNumberGenerator) -> void:
	var middle := Vector3.ZERO
	for v in corners:
		middle += v
	middle /= corners.size()
	var tone := rng.randf()
	var peak := middle * rng.randf_range(1.1, 1.33)
	var inset := rng.randf_range(0.088, 0.24)
	var height := rng.randf_range(0.965, 1.13)
	var points := PackedVector3Array()
	for i in corners.size():
		var a := corners[i]
		var b := corners[(i + 1) % corners.size()]
		var mid := (a + b) * 0.5
		var bend := sin((a - b).dot(Vector3(5.4, 9.3, 4.1)))
		var notch := a.cross(b) * 0.17 * bend + (a - b) * (0.16 * bend)
		points.append(a)
		points.append(mid * (1.01 + 0.105 * cos(mid.dot(Vector3(4.6, 7.0, 15.6)))) + notch)
	for i in points.size():
		var a := points[i]
		var b := points[(i + 1) % points.size()]
		var lip_a := a.lerp(middle, inset) * height
		var lip_b := b.lerp(middle, inset) * height
		_vertex(st, peak, 0.0, tone)
		_vertex(st, lip_a, 0.14, tone)
		_vertex(st, lip_b, 0.14, tone)
		_vertex(st, lip_a, 0.14, tone)
		_vertex(st, a, 1.0, tone)
		_vertex(st, b, 1.0, tone)
		_vertex(st, b, 1.0, tone)
		_vertex(st, lip_b, 0.14, tone)
		_vertex(st, lip_a, 0.14, tone)


static func _stone_mesh() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 73005
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: Array[PackedVector3Array] = []
	for i in 3:
		var ring := PackedVector3Array()
		for j in 6:
			var a := TAU * j / 6.0 + rng.randf_range(-0.19, 0.19) + 0.24 * i
			var r := rng.randf_range(0.75, 1.16) * (1.0 if i == 1 else 0.71)
			var x := 0.64 - i * 0.67 + rng.randf_range(-0.24, 0.24)
			ring.append(Vector3(x, r * cos(a) - x * 0.12, r * sin(a)))
		rings.append(ring)
	for j in 6:
		var k := (j + 1) % 6
		_plate(st, [Vector3(1.23, -0.23, 0.17), rings[0][j], rings[0][k]], rng)
		_plate(st, [Vector3(-1.09, 0.28, -0.13), rings[2][k], rings[2][j]], rng)
		for i in 2:
			_plate(st, [rings[i][j], rings[i + 1][j], rings[i + 1][k], rings[i][k]], rng)
	var material := ShaderMaterial.new()
	material.shader = STONE
	st.set_material(material)
	return st.commit()


static func _wake_mesh() -> QuadMesh:
	var quad := QuadMesh.new()
	quad.size = Vector2(6.8, 3.8)
	quad.center_offset = Vector3(-1.85, 0.0, -0.12)
	var material := ShaderMaterial.new()
	material.shader = WAKE
	material.render_priority = 11
	quad.material = material
	return quad


static func _embers() -> ArrayMesh:
	var g := Geo.new()
	g.glow(Vector3.ZERO, X * 1.94, Y * 1.71, Color(FIRE, 0.74))
	var rng := RandomNumberGenerator.new()
	rng.seed = 338
	for i in 30:
		var sign_y := -1.0 if i % 2 == 0 else 1.0
		var base := Vector3(rng.randf_range(-0.97, 0.49), sign_y * rng.randf_range(0.68, 1.01), 0.1)
		var side := sign_y * rng.randf_range(0.15, 0.84)
		var length := rng.randf_range(2.45, 5.01)
		g.motion(i / 30.0 - 0.13, rng.randf_range(0.27, 0.54), -X * length + Y * side)
		if i % 5 == 0:
			var p := base + Y * sign_y * 0.13
			g.shard(p - X * 0.65, p, Y * 0.13, FIRE, GOLD)
			g.quad(p - X * 0.19, p - Y * 0.11, p + X * 0.12, p + Y * 0.10, FIRE, COAL, COAL, FIRE)
		else:
			g.shard(base - X * rng.randf_range(0.3, 0.94), base, Y * rng.randf_range(0.027, 0.079), FIRE, HOT, 0.8)
	return g.bake()


static func _circle(impact: bool) -> ArrayMesh:
	var g := Geo.new()
	if impact:
		g.arc(0.97, 0.19, 0.0, TAU, Color(FIRE, 0.26), GOLD, 0.0, -1.0, 0.0, false)
		for i in 7:
			g.arc(0.98, 0.092, TAU * i / 7.0, 0.68, FIRE, HOT, 0.07, 0.91)
	else:
		g.arc(0.99, 0.066, 0.0, TAU, Color(FIRE, 0.54), GOLD, 0.0, -1.0, 0.0, false)
		g.glow(Vector3.ZERO, X * 0.97, Z * 0.97, Color(FIRE, 0.39))
		for i in 4:
			var a := TAU * i / 4.0
			var d := X * cos(a) + Z * sin(a)
			g.arc(1.0, 0.057, a - 0.25, 0.50, Color(GOLD, 0.67), HOT)
			g.motion(0.0, 1.18, -d * 0.66)
			g.shard(d * 0.92, d * 0.79, d.cross(Y) * 0.025, FIRE, HOT)
			g.motion()
	return g.bake()


static func _burst() -> ArrayMesh:
	var g := Geo.new()
	var o := Vector3.ZERO
	g.glow(o, X * 0.98, Y * 0.72, Color(FIRE, 0.78))
	g.glow(o, X * 0.51, Y * 0.49, GOLD)
	for i in 12:
		var a := PI * i / 11.0
		var d := Vector3(cos(a), sin(a), 0.0)
		var h := 0.37 + 0.14 * sin(i * 4.52) + (0.27 if i % 3 == 1 else 0.0)
		var side := d.cross(Z) * (0.184 if i % 3 == 1 else 0.115)
		g.motion(-0.11, 0.95, d * 0.23)
		g.shard(d * h - Y * 0.097, -d * 0.14, side, FIRE, GOLD, 0.73)
		g.shard(d * (h * 0.83) - Y * 0.091, -d * 0.14, side * 0.56, GOLD, HOT, 0.61)
	for i in 16:
		var a := PI * i / 15.0 + 0.104 * sin(i * 4.3)
		var d := Vector3(cos(a), sin(a), 0.0)
		var h := 0.55 + 0.24 * sin(i * 2.8)
		var w := 0.021 + 0.009 * cos(i * 5.63)
		g.motion(-0.03 + 0.078 * sin(i * 2.7), 0.92, d * h, 0.16)
		g.shard(d * 0.08, d * (0.15 + h * 0.56), d.cross(Z) * w, GOLD, HOT, 0.79)
	g.motion()
	g.glow(o, X * 0.43, Y * 0.38, HOT)
	g.glow(o, X * 0.79, Y * 0.067, HOT)
	g.glow(o, X * 0.058, Y * 0.62, HOT)
	return g.bake()


static func _fragments() -> ArrayMesh:
	var g := Geo.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 9211
	for i in 39:
		var a := i * 2.4
		var d := Vector3(cos(a), 0.0, sin(a))
		var side := d.cross(Y)
		var high := i % 3 != 1
		var h := rng.randf_range(0.75, 2.06) if high else rng.randf_range(0.19, 0.58)
		var r := rng.randf_range(0.61, 0.95)
		var p := d * rng.randf_range(0.011, 0.097)
		var vel := d * (r - p.length()) + Y * h
		g.motion(rng.randf_range(-0.02, 0.073), rng.randf_range(0.57, 0.93), vel, h)
		if i % 3 == 0:
			var w := rng.randf_range(0.038, 0.084)
			var b := side * w
			var top := p + Y * w * 1.67 + d * w
			var foot := p - Y * w * 0.48
			g.quad(p - b, top, p + b, foot, FIRE, COAL, COAL, GOLD)
			g.quad(p + b, top, p + d * w, foot, FIRE, COAL, COAL, GOLD)
		else:
			var tail := p - vel.normalized() * rng.randf_range(0.07, 0.23)
			g.shard(tail, p, side * 0.015, FIRE, HOT, 0.83)
			g.glow(p, d * 0.069, Y * 0.067, GOLD)
	return g.bake()


static func _ash() -> ArrayMesh:
	var g := Geo.new()
	for i in 15:
		var a := i * 2.4
		var d := Vector3(cos(a), 0.0, sin(a))
		var p := d * 0.19 + Y * 0.043
		var w := 0.21 + sin(i * 5.62) * 0.053
		var tone := Color("453444a9").lerp(Color("a7674196"), float(i % 4) / 3.0)
		g.motion(i * 0.011, 0.82, d * (0.64 + cos(3.71 * i) * 0.13) + Y * w, 0.1)
		g.glow(p, d.cross(Y) * w * 1.4, Y * w, tone)
		g.glow(p, d * w, d.cross(Y) * w * 1.35, tone)
	return g.bake()


static func _scorch() -> ArrayMesh:
	var g := Geo.new()
	# 적이 몰린 가운데는 몸에 가리므로, 그을음은 판정 범위 바깥까지 번지게 한다.
	g.glow(Vector3.ZERO, X * 2.0, Z * 1.85, Color("120709"))
	g.glow(Vector3.ZERO, X * 1.1, Z * 1.0, Color("160608"))
	for i in 11:
		var a := TAU * i / 11.0 + 0.19 * sin(i * 5.4)
		var d := Vector3(cos(a), 0.0, sin(a))
		var b := d.cross(Y)
		g.motion(0.0, 0.92)
		for j in 5:
			var f := j * 0.25
			var p := d * (0.1 + f * (1.0 + 0.2 * cos(i * 2.1))) + b * 0.06 * sin(9.55 * i + 3.91 * j)
			var w := b * (0.055 * (1.0 - f * 0.7))
			g.rail(p - w, p + w, COAL, GOLD.lerp(FIRE, f), COAL, j == 0)
	return g.bake()


## 떨어질 자리의 열기: 낮은 원판 두 겹. 불투명도는 낙하 진행도로 올린다.
static func _heat_disk() -> ArrayMesh:
	var g := Geo.new()
	g.glow(Vector3.ZERO, X * 1.0, Z * 1.0, Color(FIRE, 0.5))
	g.glow(Vector3.ZERO, X * 0.55, Z * 0.55, Color(GOLD, 0.42))
	return g.bake()


## 바깥 충격파: 얇은 금빛 고리.
static func _outer_ring() -> ArrayMesh:
	var g := Geo.new()
	g.arc(1.0, 0.05, 0.0, TAU, Color(FIRE, 0.55), HOT, 0.0, -1.0, 0.0, false)
	g.arc(0.94, 0.12, 0.0, TAU, Color(FIRE, 0.0), Color(GOLD, 0.35), 0.0, -1.0, 0.0, false)
	return g.bake()


## 사방으로 튀었다 떨어지는 불씨: 범위 밖까지 날아가 떨어진다.
static func _cinders() -> ArrayMesh:
	var g := Geo.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 51731
	for i in 72:
		var a := i * 2.399 + rng.randf_range(-0.2, 0.2)
		var d := Vector3(cos(a), 0.0, sin(a))
		var up := rng.randf_range(0.7, 2.1)
		var vel := d * rng.randf_range(0.8, 1.9) + Y * up
		g.motion(rng.randf_range(0.0, 0.1), rng.randf_range(0.45, 0.9), vel, up * 1.1)
		var p := d * 0.1 + Y * 0.08
		g.shard(p - vel.normalized() * rng.randf_range(0.07, 0.17), p, d.cross(Y) * 0.018, FIRE, HOT, 0.8)
		if i % 3 == 0:
			g.glow(p, X * 0.07, Y * 0.07, GOLD)
	return g.bake()


## 짙은 연기: 카메라를 향한 덩어리가 1초쯤 솟으며 바깥으로 흩어진다. 아랫부분은 불빛을 받아 붉다.
static func _smoke() -> ArrayMesh:
	var g := Geo.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7741
	for i in 24:
		var a := i * 2.4
		var d := Vector3(cos(a), sin(a) * 0.45, 0.0)
		var p := d * rng.randf_range(0.1, 0.55)
		var w := rng.randf_range(0.5, 0.8)
		var lit := 1.0 if i < 8 else 0.0
		var tone := Color("1d1719").lerp(Color("3b302f"), rng.randf()).lerp(Color("8a3a20"), lit * 0.55)
		g.motion(i * 0.01, rng.randf_range(0.75, 1.0), Y * rng.randf_range(0.7, 1.3) + d * rng.randf_range(0.4, 0.8))
		g.glow(p, X * w * 1.25, Y * w, tone)
	return g.bake()


## 불기둥: 카메라를 향한 판. 노드 크기를 _process에서 세로로 늘였다 가늘게 줄인다.
static func _pillar_mesh() -> ArrayMesh:
	var g := Geo.new()
	g.glow(Y * 1.0, X * 0.7, Y * 1.3, Color(FIRE, 0.9))
	g.glow(Y * 0.95, X * 0.38, Y * 1.2, GOLD)
	g.glow(Y * 0.8, X * 0.17, Y * 1.0, HOT)
	g.glow(Y * 0.05, X * 1.0, Y * 0.4, Color(GOLD, 0.95))
	var rng := RandomNumberGenerator.new()
	rng.seed = 4401
	for i in 16:
		var x := rng.randf_range(-0.3, 0.3)
		var h := rng.randf_range(1.3, 2.4)
		g.motion(rng.randf_range(0.0, 0.25), rng.randf_range(0.45, 0.75), Y * h + X * x * 0.8)
		var p := X * x + Y * rng.randf_range(0.1, 0.6)
		g.shard(p - Y * rng.randf_range(0.3, 0.6), p, X * rng.randf_range(0.07, 0.14), FIRE, GOLD if i % 2 else HOT, 0.7)
	return g.bake()


## 충돌 순간의 불덩이: 카메라를 향한 빛 덩어리들이 부풀며 흩어진다.
static func _fireball() -> ArrayMesh:
	var g := Geo.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 2207
	for i in 11:
		var a := TAU * i / 11.0 + rng.randf_range(-0.2, 0.2)
		var d := Vector3(cos(a), sin(a) * 0.8 + 0.25, 0.0)
		var w := rng.randf_range(0.42, 0.65)
		g.motion(0.0, rng.randf_range(0.65, 1.0), d * rng.randf_range(0.5, 0.9))
		g.glow(d * 0.15, X * w, Y * w, Color(FIRE, 0.8) if i % 2 else Color(GOLD, 0.85))
	g.motion(0.0, 0.6, Y * 0.2)
	g.glow(Vector3.ZERO, X * 0.55, Y * 0.5, HOT)
	return g.bake()


## 바닥 섬광: 판정 범위의 1.7배 원판이 0.26초에 꺼진다.
static func _dome() -> ArrayMesh:
	var g := Geo.new()
	g.glow(Vector3.ZERO, X * 1.7, Z * 1.7, Color(FIRE, 0.55))
	g.glow(Vector3.ZERO, X * 1.0, Z * 1.0, Color(GOLD, 0.75))
	return g.bake()


## 갈라진 땅의 불빛: 균열 끝과 가운데에 남는 잉걸불 점. 3초 동안 천천히 식는다.
static func _crack_glow() -> ArrayMesh:
	var g := Geo.new()
	g.glow(Vector3.ZERO, X * 1.2, Z * 1.2, Color(FIRE, 0.6))
	g.glow(Vector3.ZERO, X * 0.5, Z * 0.5, GOLD)
	var rng := RandomNumberGenerator.new()
	rng.seed = 8813
	for i in 22:
		var a := TAU * i / 22.0 + rng.randf_range(-0.15, 0.15)
		var d := Vector3(cos(a), 0.0, sin(a))
		var p := d * rng.randf_range(0.45, 1.15)
		var w := rng.randf_range(0.08, 0.15)
		g.glow(p, d * w * 2.2, d.cross(Y) * w, Color(GOLD, 0.85) if i % 3 == 0 else Color(FIRE, 0.8))
	return g.bake()


## 바위 파편: 운석 껍질 조각이 사방으로 튀어 땅에 떨어진 뒤 잠깐 남았다가 작아져 사라진다.
func _throw_rocks(ground: Vector3) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(ground.x * 131.0 + ground.z * 71.0)
	for i in ROCKS:
		var rock := Geo.make(self, _meshes.stone, &"MeteorRock", ground, Basis.IDENTITY)
		rock.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		var a := TAU * i / ROCKS + rng.randf_range(-0.3, 0.3)
		var land := ground + Vector3(cos(a), 0.0, sin(a)) * _radius * rng.randf_range(0.65, 1.45) - Y * 0.1
		var start := ground + Y * _radius * 0.25
		var peak := _radius * rng.randf_range(0.45, 1.05)
		var size := _radius * rng.randf_range(0.09, 0.16)
		var spin := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)).normalized()
		var turns := rng.randf_range(4.0, 9.0)
		var fly := func(t: float, k: float) -> void:
			rock.position = start.lerp(land, t) + Y * (4.0 * peak * t * (1.0 - t)) - global_position
			rock.basis = Basis(spin, turns * t).scaled(Vector3.ONE * size * k)
		var tw := rock.create_tween()
		tw.tween_method(func(t: float) -> void: fly.call(t, 1.0), 0.0, 1.0, rng.randf_range(0.42, 0.62))
		tw.tween_interval(rng.randf_range(0.5, 0.8))
		tw.tween_method(func(k: float) -> void: fly.call(1.0, k), 1.0, 0.0, 0.3)
		tw.tween_callback(rock.queue_free)


## 맞은 적: 모델만 폭발 바깥쪽으로 젖혔다가 돌아온다. 실제 위치·피해·판정은 건드리지 않는다.
func _lean_hit(ground: Vector3) -> void:
	for e in EnemyGrid3D.near(get_tree(), ground, _radius):
		var model = e.get("_monster_model") if is_instance_valid(e) else null
		if not (model is Node3D) or not is_instance_valid(model) or not (model.get_parent() is Node3D):
			continue
		var away: Vector3 = (e.global_position - ground) * Vector3(1, 0, 1)
		if away.length_squared() < 0.01:
			away = _view.x * -1.0
		var dist := away.length() / _radius
		var axis: Vector3 = (model.get_parent() as Node3D).global_basis.orthonormalized().inverse() * Y.cross(away.normalized())
		_lean(model, axis.normalized(), LEAN * (1.0 - 0.45 * clampf(dist, 0.0, 1.0)))


static func _lean(model: Node3D, axis: Vector3, amount: float) -> void:
	# 여러 메테오가 겹쳐도 원래 자세로 돌아오게: 첫 반응이 원래 자세를 맡기고, 마지막 반응이 되돌린다.
	var count: int = model.get_meta(&"meteor_lean_count", 0)
	if count == 0:
		model.set_meta(&"meteor_lean_base", model.basis)
	model.set_meta(&"meteor_lean_count", count + 1)
	var base: Basis = model.get_meta(&"meteor_lean_base")
	var tilt := func(angle: float) -> void:
		model.basis = Basis(axis, angle) * base
	var tw := model.create_tween()
	tw.tween_method(tilt, 0.0, amount, 0.07).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_method(tilt, amount, 0.0, 0.4).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_callback(func() -> void:
		var left: int = model.get_meta(&"meteor_lean_count", 1) - 1
		if left <= 0:
			model.basis = model.get_meta(&"meteor_lean_base", base)
			model.remove_meta(&"meteor_lean_count")
			model.remove_meta(&"meteor_lean_base")
		else:
			model.set_meta(&"meteor_lean_count", left))
