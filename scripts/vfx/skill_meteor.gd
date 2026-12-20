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
const AFTERMATH := 1.6
const FLASH_TIME := 0.32
const FLASH_ENERGY := 5.2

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


static func play(parent: Node, center: Vector3, radius: float, delay: float) -> void:
	if not is_instance_valid(parent) or not parent.is_inside_tree() or parent.is_queued_for_deletion() or radius <= 0.0:
		return
	if _meshes.is_empty():
		_meshes = {
			"stone": _stone_mesh(), "wake": _wake_mesh(), "sparks": _embers(),
			"warning": _circle(false), "wave": _circle(true),
			"impact": _burst(), "debris": _fragments(), "ash": _ash(), "scorch": _scorch(),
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
	if _elapsed >= FLASH_TIME:
		if is_instance_valid(_flash):
			_flash.queue_free()
			_wave.queue_free()
		return
	var t := minf(_elapsed / 0.29, 1.0)
	_wave.scale = Vector3.ONE * _radius * (1.0 - 0.88 * (1.0 - t) * (1.0 - t))
	_wave.set_instance_shader_parameter(&"opacity", 1.0 - smoothstep(0.41, 1.0, t))
	_wave.visible = t < 1.0
	_flash.light_energy = FLASH_ENERGY * (1.0 - smoothstep(0.025, FLASH_TIME, _elapsed))


func _descend(t: float) -> void:
	_flight.position = Y * (_radius * 0.295) + _path * (1.0 - t * (0.41 + t * 0.59))
	_stone.basis = Basis(Vector3(0.82, -0.51, 0.34).normalized(), -1.3 + 2.87 * t)
	_wake.scale.x = lerpf(0.55, 0.82, smoothstep(0.0, 0.24, t)) + 0.29 * t
	_wake.set_instance_shader_parameter(&"phase", t)
	_sparks.set_instance_shader_parameter(&"phase", t)
	_warning.set_instance_shader_parameter(&"phase", t)
	_warning.set_instance_shader_parameter(&"opacity", lerpf(0.48, 1.0, smoothstep(0.0, 0.74, t)))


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
	var ground := global_position + Y * 0.17
	var axes := Basis.IDENTITY.scaled(Vector3.ONE * _radius)
	_wave = Geo.make(self, _meshes.wave, &"MeteorShockwave", ground, axes.scaled(Vector3.ONE * 0.12))
	Geo.play(self, _meshes.scorch, &"MeteorScorch", ground - Y * 0.06, axes, AFTERMATH - 0.05, 0.0, 0.42)
	Geo.play(self, _meshes.ash, &"MeteorDust", ground, axes, 1.14, 0.02)
	Geo.play(self, _meshes.debris, &"MeteorDebris", ground + _view.z * (_radius * 0.23), axes, 0.81)
	var focus := ground + (Y * 0.31 + _view.z * 0.53) * _radius
	Geo.play(self, _meshes.impact, &"MeteorImpact", focus, _view.scaled(Vector3.ONE * _radius), 0.26, 0.0, 0.15)
	_flash = OmniLight3D.new()
	_flash.light_color = Color("ff913f")
	_flash.light_energy = FLASH_ENERGY
	_flash.omni_range = _radius * 1.32
	add_child(_flash)
	_flash.position = Y * _radius * 0.45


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
	g.glow(Vector3.ZERO, X * 0.82, Z * 0.71, Color("291522ed"))
	g.glow(Vector3.ZERO, X * 0.49, Z * 0.46, Color("280f15d9"))
	for i in 9:
		var a := TAU * i / 9.0 + 0.19 * sin(i * 5.4)
		var d := Vector3(cos(a), 0.0, sin(a))
		var b := d.cross(Y)
		g.motion(0.0, 0.74)
		for j in 5:
			var f := j * 0.25
			var p := d * (0.069 + f * (0.41 + 0.14 * cos(i * 2.1))) + b * 0.038 * sin(9.55 * i + 3.91 * j)
			var w := b * (0.029 * (1.0 - f))
			g.rail(p - w, p + w, COAL, GOLD.lerp(FIRE, f), COAL, j == 0)
	return g.bake()
