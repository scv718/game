extends Node3D
const KITS := preload("res://scripts/vfx/skill_pro_kits.gd")   # 8묶음 새 그림(PRO.legacy면 안 씀)

const Geo := preload("res://scripts/vfx/skill_geometry.gd")
const MOON := preload("res://shaders/skill_eclipse_suture.gdshader")
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
const VIOLET := Color("977aff")
const AZURE := Color("99edff")
const NIGHT := Color("28164c")
const GOLD := Color("ffb22c")
const IVORY := Color("fffbdd")

static var _disk: PlaneMesh
static var _star: ArrayMesh
static var _spark: ArrayMesh
static var _fissure: ArrayMesh
static var _flash: ArrayMesh
static var _bind: ArrayMesh
static var _notes: Dictionary

var _center: Vector3
var _gates: Array
var _radius: float
var _size: float
var _duration: float
var _deadline: float
var _axis: Basis
var _age := 0.0
var _accepted := [-1.0, -1.0]
var _arcs: Array[MeshInstance3D] = []
var _silk: Array[MeshInstance3D] = []
var _pins: Array[MeshInstance3D] = []
var _knot: MeshInstance3D
var _strike: MeshInstance3D
var _cracks: MeshInstance3D
var _cuffs: Dictionary


static func _build() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = MOON
	mat.render_priority = 15
	_disk = PlaneMesh.new()
	_disk.material = mat
	_disk.size = Vector2(2.94, 2.94)
	var g := Geo.new()
	g.glow(Vector3.ZERO, X * 3.1, Z * 3.1, Color(VIOLET, 0.62))
	for i in 4:
		var d := X.rotated(Y, PI * 0.5 * i)
		var side := d.cross(Y)
		g.shard(d * 0.02, d * 1.8, side * 0.39, VIOLET, IVORY, 0.18)
		g.shard(d * 0.07, d * 1.37, side * 0.17, AZURE, IVORY, 0.23)
		g.shard(d * 3.28, d * 2.69, side * 0.26, VIOLET, IVORY)
		g.shard(d * 2.63, d * 2.18, side * 0.13, AZURE, IVORY)
		g.arc(2.97, 0.17, i * PI * 0.50 + 0.26, 0.88, NIGHT, AZURE)
		var tip := (d + side).normalized()
		g.shard(tip * 0.58, tip * 1.48, tip.cross(Y) * 0.16, NIGHT, AZURE)
	_star = g.bake()
	g = Geo.new()
	g.glow(Vector3.ZERO, X * 0.94, Z * 0.94, GOLD)
	g.shard(-X * 0.86, X * 0.86, Z * 0.15, GOLD, IVORY)
	g.shard(-Z * 0.55, Z * 0.55, X * 0.11, VIOLET, IVORY)
	_spark = g.bake()
	g = Geo.new()
	for i in 2:
		g.arc(1.63, 0.41, PI * i - 1.26, 2.52, NIGHT, GOLD, 0.55)
		g.arc(1.73, 0.16, PI * i - 1.23, 2.46, GOLD, IVORY, 0.55)
		for side: float in [-1.0, 1.0]:
			var tip := X.rotated(Y, PI * i + side * 0.83)
			g.shard(tip * 1.2, tip * 1.93 + Y * 1.79, tip.cross(Y) * 0.25, VIOLET, IVORY)
	_bind = g.bake()
	_build_strike()


static func _build_strike() -> void:
	var g := Geo.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 18492
	g.glow(Vector3.ZERO, X * 4.8, Z * 4.8, Color(VIOLET, 0.71))
	for i in 10:
		var dir := X.rotated(Y, (float(i) + rng.randf_range(-0.26, 0.26)) * TAU / 10.0)
		var side := dir.cross(Y)
		var radius := rng.randf_range(3.75, 5.38)
		var previous := Vector3.ZERO
		var fork := Vector3.ZERO
		for j in 6:
			var t := j / 5.0
			var p := dir * (t * radius) + side * rng.randf_range(-0.36, 0.36)
			var width := lerpf(0.43, 0.043, t)
			if j == 3:
				fork = p
			g.rail(p - side * width, p + side * width, NIGHT, IVORY if i % 3 == 0 else AZURE, NIGHT, j == 0)
			previous = p
		g.shard(fork - side * 0.19, fork + side * 1.15 + dir * 0.96, side * 0.23, NIGHT, AZURE)
		g.shard(previous, previous + side * 0.43 + dir * 0.65, side * 0.19, NIGHT, GOLD)
	_fissure = g.bake()
	g = Geo.new()
	g.motion(-0.055, 0.64)
	g.glow(Y * 0.62, X * 5.3, Y * 3.8, Color("ffd682"))
	for s: float in [-1.0,1.0]:
		g.shard(-X * s * 1.1 + Y, X * s * 6.45 + Y, Y * 0.42, GOLD, IVORY, 0.3)
		g.shard(Y * 0.05, Y * 7.14 + X * s * 0.49, X * 0.48, VIOLET, IVORY, 0.16)
		# 맞물린 두 자락이 한 번 튕긴다. 바닥 균열과 달리 떠오르는 빛은 짧게 걷힌다.
		g.motion(-0.045, 0.72, X * s * 1.46 + Y * 0.84, 0.78)
		for j in 18:
			var t := float(j) / 17.0
			var knot := sin(t * PI)
			var p := X * s * (knot * 2.72 + 0.23) + Y * (t * 4.85 - 0.91) + Z * s * (t - 0.5) * 1.75
			var w := X * (knot * 0.43 + 0.008)
			g.rail(p - w, p + w, VIOLET, IVORY, GOLD, j == 0)
		g.motion(-0.055, 0.64)
	for i in 19:
		var d := X.rotated(Y, i * TAU / 19.0)
		var rise := rng.randf_range(1.0, 4.8)
		g.motion(rng.randf_range(-0.064, 0.08), rng.randf_range(0.65, 0.91), d * rng.randf_range(1.0, 4.0) + Y * rise, rise)
		g.shard(d * 0.3, d * 1.4 + Y * 0.87, d.cross(Y) * 0.24, GOLD if i % 2 else VIOLET, IVORY)
	_flash = g.bake()


func start(point: Vector3, gates: Array, def: Dictionary) -> void:
	if _disk == null:
		_build()
	_center = point + Y * 0.23
	_radius = def.radius
	_size = def.entry_radius
	_duration = def.root
	_deadline = float(def.warning) + float(def.duration)
	_axis = Geo.flat(gates[1] - gates[0])
	_knot = Geo.make(self, _star, &"LunarKnot", _center, _axis.scaled_local(Vector3.ONE * _radius / 3.0))
	for i in 2:
		var p: Vector3 = gates[i] + Y * 0.26
		_gates.append(p)
		_arcs.append(Geo.make(self, _disk, &"MoonGate", p, Geo.flat(_center - p)))
		_silk.append(Geo.make(self, _filament(p), &"MoonThread", p, Basis.IDENTITY))
		_pins.append(Geo.make(self, _spark, &"Needle", p, Geo.flat(_center - p)))
	advance(0.0, 0, 0, 0.0)
	if not ElementSkills3D.PRO.legacy:
		for p in _gates:
			KITS.eclipse_gate(_world(), p)
	_sound(0)


func _curve(point: Vector3, t: float) -> Vector3:
	var d := (_center - point).slide(Y)
	var radial := d.normalized()
	var bend := radial.cross(Y)
	return point + d * t + bend * (sin(t * PI) * 1.1)


func _filament(point: Vector3) -> ArrayMesh:
	var g := Geo.new()
	var f := (_center - point).slide(Y).normalized()
	var side := f.cross(Y)
	for i in 25:
		var a := i / 24.0
		var p := _curve(point, a) - point
		var w := 0.104 + 0.06 * pow(absf(sin(a * PI * 4.0)), 2.0)
		g.rail(p - side * w, p + side * w, NIGHT, AZURE, VIOLET, i == 0)
	return g.bake()


func ignite(side: int) -> void:
	_accepted[side] = _age
	_sound(1 + side)


func advance(age: float, connected: int, blocked: int, progress: float) -> void:
	_age = age
	var close := smoothstep(0.0, 1.0, progress)
	var fade := 1.0 if progress > 0.0 else 1.0 - smoothstep(_deadline - 0.16, _deadline, age)
	var toward_camera := Geo.view(self).z
	_knot.set_instance_shader_parameter(&"opacity", fade * (0.81 + 0.19 * close) * smoothstep(0.0, 0.22, age))
	for i in 2:
		var received := (connected & (1 << i)) != 0
		var open := (blocked & (1 << i)) == 0
		var arc := _arcs[i]
		var gate: Vector3 = _gates[i]
		var face := Geo.flat(_center - gate)
		var final := _axis if i == 0 else _axis.rotated(Y, PI)
		var plus := smoothstep(0.0, 0.083, age - float(_accepted[i])) if received else 0.0
		var here := _curve(gate, close) - final.x * close * 0.54 + Y * (sin(close * PI) * 0.91)
		here += toward_camera * (close * 3.2)
		arc.global_transform = Transform3D(face.slerp(final, close).scaled_local(Vector3.ONE * _size), here)
		arc.set_instance_shader_parameter(&"moon_age", age)
		arc.set_instance_shader_parameter(&"moon_fade", fade)
		arc.set_instance_shader_parameter(&"moon_gold", plus)
		arc.set_instance_shader_parameter(&"moon_seam", close)
		arc.set_instance_shader_parameter(&"moon_open", 1.0 if open else 0.0)
		_silk[i].visible = open
		_silk[i].set_instance_shader_parameter(&"opacity", fade * smoothstep(0.09, 0.33, age) * (0.56 + plus * 0.28 + close * 0.16))
		_pins[i].visible = received and open
		_pins[i].set_instance_shader_parameter(&"opacity", fade)
		_pins[i].global_position = _curve(gate, fmod((age - float(_accepted[i])) * 1.9, 1.0)) + Y * 0.08


func seal(enemies: Array[EnemyActor3D]) -> void:
	_knot.hide()
	for i in 2:
		_arcs[i].hide()
		_silk[i].hide()
		_pins[i].hide()
	_cracks = Geo.make(self, _fissure, &"StarFault", _center, _axis)
	var view := Geo.view(self)
	_strike = Geo.make(self, _flash, &"MoonStrike", _center + view.z * 6.2, view)
	for foe in enemies:
		_cuffs[foe.get_instance_id()] = Geo.make(self, _bind, &"CrescentBind", foe.global_position, _axis)
	if not ElementSkills3D.PRO.legacy:
		KITS.eclipse_seal(_world(), _center, _radius, enemies)
	after(0.0)
	_sound(3)


func after(seconds: float) -> void:
	var opacity := 1.0 - smoothstep(_duration - 0.18, _duration, seconds)
	var view := Geo.view(self)
	_strike.global_transform = Transform3D(view, _center + view.z * 6.2)
	_strike.set_instance_shader_parameter(&"phase", minf(1.0, seconds / 0.33))
	_strike.visible = seconds < 0.33 and ElementSkills3D.PRO.legacy   # 새 방식은 KITS.eclipse_seal의 달빛 줄기가 맡는다
	_cracks.set_instance_shader_parameter(&"opacity", (0.84 + 0.16 * exp(-seconds * 10.0)) * opacity)
	for id: int in _cuffs:
		var foe := instance_from_id(id) as EnemyActor3D
		var badge: MeshInstance3D = _cuffs[id]
		badge.visible = is_instance_valid(foe) and foe.alive and foe.is_inside_tree()
		if badge.visible:
			badge.global_position = foe.global_position + Y * 0.32 + view.z * 2.1
			badge.set_instance_shader_parameter(&"opacity", opacity)


func _sound(index: int) -> void:
	var audio := get_node_or_null("/root/AudioManager")
	if audio != null:
		audio.play_sfx(sound(index), [-8.0, -14.0, -14.0, -6.0][index])


static func sound(index: int) -> AudioStreamWAV:
	if _notes.has(index):
		return _notes[index]
	var rng := RandomNumberGenerator.new()
	rng.seed = 4971 + index
	var length: float = [0.43, 0.18, 0.18, 0.47][index]
	var hz: float = [523.25, 783.99, 1046.50, 196.0][index]
	var rate := 24000
	var pcm := PackedByteArray()
	pcm.resize(roundi(length * rate) * 2)
	for n in pcm.size() >> 1:
		var t := float(n) / rate
		var p := TAU * hz * t
		var voice := sin(p) * 0.38 + sin(p * 2.003) * 0.22 + sin(p * 3.76) * 0.08
		if index == 3:
			voice += sin(TAU * (94.0 * t + 1.33 * (1.0 - exp(-88.0 * t)))) * 0.94
			voice += (rng.randf_range(-0.88, 0.88) + 0.42 * sin(p * 6.4)) * exp(-68.0 * t)
		elif index == 0:
			voice += 0.28 * sin(1.5 * p + sin(t * 29.0))
		var env := exp(-4.4 * t / length) * smoothstep(0.0, 0.004, t) * (1.0 - smoothstep(0.7, 1.0, t / length))
		pcm.encode_s16(n * 2, roundi(32760.0 * tanh(voice * env)))
	var sample := AudioStreamWAV.new()
	sample.format = AudioStreamWAV.FORMAT_16_BITS
	sample.mix_rate = rate
	sample.data = pcm
	_notes[index] = sample
	return sample


## 새 그림은 봉합 노드가 아니라 전장에 붙인다(노드가 먼저 사라져도 끝까지 보이게).
func _world() -> Node:
	var w: Node = self
	for k in 3:   # 그림 → 봉합 → 시전자 → 전장
		if w.get_parent() != null:
			w = w.get_parent()
	return w
