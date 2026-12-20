extends Node3D

## 청록 깃과 황동 매듭. 지면의 빈 조준점 → 지면에 박힌 화살 → 발목으로 당겨지는 줄을 분리한다.
const Geo := preload("res://scripts/vfx/skill_geometry.gd")
const WIRE := preload("res://shaders/skill_path_snare.gdshader")
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
const O := Vector3.ZERO
const INK := Color(0.045, 0.13, 0.18, 0.96)
const FEATHER := Color(0.12, 0.85, 0.76)
const LIGHT := Color(0.86, 1.17, 1.09)
const FLAX := Color(1.13, 0.83, 0.39)
const FADE := 0.23

static var _meshes := {}
static var _notes := {}
static var _ink: ShaderMaterial
var _start: Vector3
var _point: Vector3
var _axis: Vector3
var _radius: float
var _arc: float
var _shaft: MeshInstance3D
var _loop: MeshInstance3D
var _line: MeshInstance3D
var _knot: MeshInstance3D
var _ankle: Vector3
var _snap_delay := 0.0
var _snapped := false


static func _mesh(kind: StringName) -> ArrayMesh:
	if _meshes.has(kind):
		return _meshes[kind]
	var g := Geo.new()
	match kind:
		&"sight":
			for i in 4:
				var a := PI * 0.5 * i
				var d := X.rotated(Y, a)
				g.arc(1.03, 0.33, a - 0.56, 1.12, INK, LIGHT)
				var side := d.cross(Y)
				g.shard(d * 1.54, d * 0.56, side * 0.2, INK, LIGHT)
				g.shard(d * 1.4, d * 0.69, side * 0.12, FEATHER, LIGHT)
			g.glow(O, X * 0.64, Z * 0.64, FLAX)
		&"shaft":
			g.shard(-X * 2.28, O, Y * 0.16, INK, INK)
			g.shard(-X * 2.23, O, Y * 0.082, FLAX, LIGHT)
			g.shard(-X * 0.61, O, Y * 0.18, FEATHER, LIGHT, 0.32)
			for side in [Y, -Y]:
				g.quad(-X * 1.34, -X * 1.66 + side * 0.3, -X * 2.38 + side * 0.39, -X * 2.02, INK, INK, INK, INK)
				g.quad(-X * 1.44, -X * 1.74 + side * 0.24, -X * 2.27 + side * 0.32, -X * 2.02, LIGHT, LIGHT, FEATHER, FEATHER)
				g.shard(-X * 1.93, -X * 2.09 + side * 0.25, X * 0.06, FLAX, LIGHT)
			g.glow(-X * 0.15, X * 0.52, Y * 0.43, Color(LIGHT, 0.65))
		&"rope":
			# 반원 두 줄과 반대편의 짧은 말뚝은 실제 작동 반경 안에 놓인다.
			for i in 2:
				var a := PI * i
				var d := X.rotated(Y, a)
				g.arc(1.02, 0.39, a + 0.08, PI - 0.16, INK, INK, 0.0, -1.0, 0.0, false)
				g.arc(0.98, 0.24, a + 0.08, PI - 0.16, FEATHER, LIGHT, 0.0, -1.0, 0.035, false)
				g.shard(d * 0.94 - Y * 0.15, d + Y * 0.61, Z * 0.17, INK, FLAX)
				g.shard(O, d * 0.98 + Y * 0.31, Z * 0.152, INK, FLAX)
				g.glow(d + Y * 0.25, Z * 0.33, Y * 0.32, FEATHER)
		&"pull":
			g.shard(O, X, Y * 0.27, INK, FEATHER)
			g.shard(O, X, Y * 0.136, FLAX, LIGHT)
		&"knot":
			for i in 2:
				var a := PI * i
				g.arc(0.99, 0.32, a, PI, INK, LIGHT, 0.44, 0.71, 0.0, false)
				g.arc(0.89, 0.23, a + 0.57, PI * 0.93, FLAX, LIGHT, -0.18, 0.98, 0.24)
				var side := X.rotated(Y, a)
				g.shard(side * 0.62, side * 1.36 + Y * 0.56, Z * 0.18, FEATHER, LIGHT)
			g.glow(O, X * 1.35, Z * 1.35, Color(FEATHER, 0.22))
		&"earth", &"fray":
			var spark := kind == &"fray"
			for i in 10:
				var d := X.rotated(Y, 2.4 * i)
				var out := d * (0.72 + 0.33 * (i % 3)) + Y * (0.38 + 0.32 * (i % 4))
				g.motion(0.015 * (i % 4), 0.9, out * (1.4 if spark else 0.9), 0.5 if spark else 1.1)
				g.shard(d * 0.1, out * (0.75 if spark else 0.35), d.cross(Y) * 0.1, FEATHER if spark else INK, LIGHT if spark else FLAX)
			g.motion(0.0, 0.71)
			g.glow(Y * 0.12, X * 1.43, Z * 1.43, Color(LIGHT, 0.54) if spark else Color(FLAX, 0.47))
	var mesh := g.bake()
	if kind not in [&"earth", &"fray"]:
		if _ink == null:
			_ink = ShaderMaterial.new()
			_ink.shader = WIRE
			_ink.render_priority = 13
		mesh.surface_set_material(0, _ink)
	_meshes[kind] = mesh
	return mesh


static func guide(caster: Node3D, point: Vector3, radius: float) -> MeshInstance3D:
	var mark := Geo.make(caster, _mesh(&"sight"), &"SnareAim", point, Basis.IDENTITY)
	mark.top_level = true
	sight(mark, caster.global_position, point, radius, 0.0)
	return mark


static func sight(mark: MeshInstance3D, origin: Vector3, point: Vector3, radius: float, t: float) -> void:
	var size := radius * (1.34 - 0.34 * t)
	mark.global_transform = Transform3D(Geo.flat(point - origin).scaled_local(Vector3(size, 1, size)), point + Y * 0.13)
	mark.set_instance_shader_parameter(&"opacity", 0.82 + 0.18 * t)


func shoot(from: Vector3, point: Vector3, radius: float) -> void:
	_start = from
	_point = point
	_axis = (point - from).slide(Y).normalized()
	_radius = radius
	_arc = minf(5.8, 0.7 * WorldCoords3D.distance_xz(from, point))
	_shaft = Geo.make(self, _mesh(&"shaft"), &"SnareArrow", from, Basis.IDENTITY)
	fly(0.0)


func head(t: float) -> Vector3:
	return _start.lerp(_point, t) + Y * (_arc * t * (1.0 - t))


func fly(t: float) -> void:
	var tangent := _point - _start + Y * (_arc * (1.0 - 2.0 * t))
	_shaft.global_transform = Transform3D(Geo.along(tangent, Geo.view(self)).scaled_local(Vector3(1.16, 1.48, 1)), head(t))


func _plant_pose(sway: float) -> Basis:
	return Geo.along(_axis * (0.57 + sway) - Y, Geo.view(self)).scaled_local(Vector3(1.42, 1.82, 1))


func plant() -> void:
	_loop = Geo.make(self, _mesh(&"rope"), &"TripLine", _point + Y * 0.16, Geo.flat(_axis))
	Geo.play(self, _mesh(&"earth"), &"SnareLanding", _point, Geo.flat(_axis), 0.24)
	waiting(0.0, 3.0)
	_sound(0)


func waiting(age: float, duration: float) -> void:
	_shaft.global_basis = _plant_pose(0.13 * sin(55.0 * age) * exp(-12.0 * age))
	var size := _radius * (0.91 + 0.09 * smoothstep(0.0, 0.042, age))
	_loop.global_basis = Geo.flat(_axis).scaled_local(Vector3(size, 1.0, size))
	_loop.set_instance_shader_parameter(&"opacity", 1.0 - 0.42 * smoothstep(duration - 0.5, duration, age))


func snap(enemy: EnemyActor3D, on_landing: bool) -> void:
	_snap_delay = 0.065 if on_landing else 0.0
	_line = Geo.make(self, _mesh(&"pull"), &"DrawCord", _point, Basis.IDENTITY)
	_knot = Geo.make(self, _mesh(&"knot"), &"AnkleKnot", _point, Basis.IDENTITY)
	_ankle = enemy.global_position + Y * 0.25
	pull(enemy, 0.0, 0.6)


func pull(enemy: EnemyActor3D, age: float, duration: float) -> void:
	var view := Geo.view(self)
	if is_instance_valid(enemy) and enemy.is_inside_tree():
		_ankle = enemy.global_position + Y * 0.25
	var elapsed := age - _snap_delay
	var t := smoothstep(0.0, 0.105, elapsed)
	var foot := _ankle
	var anchor := _point + Y * 0.44
	var size := _radius * (1.0 - t * 0.35)
	_loop.global_transform = Transform3D(Geo.flat(_axis).scaled_local(Vector3(size, 1, size)), anchor.lerp(foot, t))
	_shaft.global_basis = _plant_pose(t * 0.63)
	var tension := 1.0 - smoothstep(0.095, 0.19, elapsed)
	for part in [_shaft, _loop, _line]:
		part.visible = tension > 0.0
		part.set_instance_shader_parameter(&"opacity", tension)
	var span := foot - anchor
	var length := maxf(0.03, span.length() * t)
	_line.global_transform = Transform3D(Geo.along(span, view).scaled_local(Vector3(length, 1, 1)), anchor)
	_knot.global_transform = Transform3D(Geo.flat(_axis).scaled(Vector3.ONE * (1.41 - 0.37 * t)), foot)
	_knot.set_instance_shader_parameter(&"opacity", t * (1.0 - smoothstep(duration - 0.17, duration, age)))
	if not _snapped and elapsed >= 0.05:
		_snapped = true
		Geo.play(self, _mesh(&"fray"), &"SnareBreak", foot + view.z * 3.0, Geo.flat(span), 0.24)
		_sound(1)


func loosen() -> void:
	_sound(2)


func cut(at: Vector3) -> void:
	_shaft.hide()
	Geo.play(self, _mesh(&"earth"), &"SnareBlocked", at, Geo.flat(_axis), FADE)
	_sound(3)


func fade(t: float) -> void:
	if _loop == null:
		return
	_loop.global_position = _point + Y * (0.16 - 0.14 * t)
	var size := _radius * (1.0 - 0.32 * t)
	_loop.global_basis = Geo.flat(_axis).scaled_local(Vector3(size, 1.0 - t * 0.9, _radius * (1.0 + t * 0.22)))
	_shaft.global_basis = _plant_pose(3.1 * t * t)
	for part in [_shaft, _loop]:
		part.set_instance_shader_parameter(&"opacity", 1.0 - smoothstep(0.08, 1.0, t))


func _sound(index: int) -> void:
	var audio := get_node_or_null("/root/AudioManager")
	if audio != null:
		audio.play_sfx(sound(index), [-7.0, -7.0, -13.0, -11.0][index])


## 흙에 박히는 나무, 당겨져 튀는 줄, 느슨하게 풀리는 줄을 각기 다른 감쇠음으로 합성한다.
static func sound(index: int) -> AudioStreamWAV:
	if _notes.has(index):
		return _notes[index]
	var rng := RandomNumberGenerator.new()
	rng.seed = 8107 + index
	var length: float = [0.19, 0.245, 0.21, 0.118][index]
	var rate := 24000
	var pcm := PackedByteArray()
	pcm.resize(roundi(length * rate) * 2)
	for n in pcm.size() >> 1:
		var t := float(n) / rate
		var noise := rng.randf_range(-1.0, 1.0)
		var v := 0.0
		match index:
			0:
				v = sin(TAU * (121.0 * t + 1.28 * (1.0 - exp(-97.0 * t)))) * 0.95
				v += (noise * 0.72 + 0.57 * sin(TAU * 682.0 * t)) * exp(-65.0 * t)
			1:
				var p := TAU * (460.0 * t + 4.8 * (1.0 - exp(-116.0 * t)))
				v = sin(p) * 0.61 + sin(p * 2.04) * 0.31 + sin(p * 4.2) * 0.18 + noise * exp(-126.0 * t)
			2:
				v = 0.48 * sin(TAU * (372.0 * t - 601.0 * t * t)) + noise * 0.21
			3:
				v = 0.73 * noise + 0.58 * sin(TAU * 1550.0 * t) * exp(-83.0 * t)
		var env := exp(-4.4 * t / length) * smoothstep(0.0, 0.0016, t) * (1.0 - smoothstep(0.7, 1.0, t / length))
		pcm.encode_s16(n * 2, roundi(32760.0 * tanh(v * env)))
	var sample := AudioStreamWAV.new()
	sample.format = AudioStreamWAV.FORMAT_16_BITS
	sample.mix_rate = rate
	sample.data = pcm
	_notes[index] = sample
	return sample
