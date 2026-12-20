extends RefCounted

## 로컬 X가 퇴각 방향, Z가 양끝의 단검을 잇는 축. 지면 띠와 발목 흔적을 따로 걷는다.
const Geo := preload("res://scripts/vfx/skill_geometry.gd")
const Plan := preload("res://scripts/retreat_wedge_plan_3d.gd")
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
const O := Vector3.ZERO
const INK := Color("391227")
const WINE := Color("961635")
const RED := Color("ff3142")
const CORAL := Color(1.45, 0.34, 0.21)
const HEAT := Color(1.52, 1.06, 0.72)
const STEEL := Color("fff3da")
static var _spark: ArrayMesh
static var _ankle: ArrayMesh
static var _sounds := {}


static func _knife(g: Geo, p: Vector3, sign: float) -> void:
	var up := Y + Z * sign * 0.31 - X * 0.29
	var cross := (Z + X * sign * 0.48).normalized()
	var guard := p + up * 1.06
	var end := p + up * 1.62
	g.glow(p, X * 1.10, Z * 0.84, Color("c80a30ea"))
	g.shard(p - X * 0.65, p + X * 0.40, Z * 0.26, INK, RED)
	g.shard(p, guard + up * 0.08, cross * 0.30, INK, WINE, 0.72)
	g.shard(p + Y * 0.03, guard, cross * 0.215, Color("d12a3e"), STEEL, 0.71)
	g.shard(p, guard + cross * 0.11, cross * 0.083, CORAL, HEAT, 0.73)
	g.shard(guard - cross * 0.55, guard + cross * 0.55, up * 0.18, INK, Color("ffbc6b"))
	g.shard(guard - cross * 0.49, guard + cross * 0.49, up * 0.11, Color("bd512c"), STEEL)
	g.shard(guard, end + up * 0.08, cross * 0.16, INK, WINE)
	g.shard(end - up * 0.12, end + up * 0.12, cross * 0.19, RED, HEAT)


static func span(parent: Node3D, plan: Plan, preview: bool, clipped := false) -> MeshInstance3D:
	var g := Geo.new()
	var length := plan.extent.y - plan.extent.x
	var left := Z * plan.extent.x
	var right := Z * plan.extent.y
	if preview:
		var n := maxi(2, roundi(length / 0.61))
		for i in n:
			var p := left.lerp(right, (i + 0.5) / n)
			g.shard(p - Z * 0.23, p + Z * 0.23, X * 0.18, WINE, CORAL)
		for s in [-1.0, 1.0]:
			var p: Vector3 = right if s > 0 else left
			for k in [-1.0, 1.0]:
				g.shard(p + X * k * 0.77 + Z * s * 0.22, p, Z * 0.17, RED, HEAT)
	else:
		for i in 2:
			var p := left if i == 0 else right
			g.rail(p - X * 0.39, p + X * 0.39, Color(INK, 0), Color("530e21e6"), Color(INK, 0), i == 0)
		for i in 2:
			var p := left if i == 0 else right
			g.rail(p - X * 0.235, p + X * 0.205, WINE, CORAL, RED, i == 0, 0.67)
		for i in 2:
			var p := (left if i == 0 else right) + Y * 0.045
			g.rail(p - X * 0.042, p + X * 0.050, Color("ff5725"), Color("ffcf87"), RED, i == 0)
		for i in maxi(1, int(length)):
			var p := left.lerp(right, (i + 0.5) / maxi(1, int(length)))
			g.shard(p - X * 0.36, p + X * 0.09, Z * 0.085, INK, Color("ff815a"))
		_knife(g, left, -1.0)
		_knife(g, right, 1.0)
		if not clipped:
			_sound(parent, false)
	var mesh := Geo.make(parent, g.bake(), &"WedgePreview" if preview else &"WedgeLine",
			plan.point + Y * 0.13, Geo.flat(plan.axis))
	return mesh


static func prepare(line: MeshInstance3D, t: float) -> void:
	line.set_instance_shader_parameter(&"opacity", 0.47 + 0.50 * t)


static func hold(line: MeshInstance3D, remaining: float) -> void:
	var pulse := 0.945 + 0.055 * cos(remaining * 15.0)
	line.set_instance_shader_parameter(&"opacity", pulse * (0.56 + 0.44 * smoothstep(0.0, 0.16, remaining)))


static func catch_at(parent: Node3D, point: Vector3, enemy: EnemyActor3D, axis: Vector3) -> MeshInstance3D:
	if _spark == null:
		var g := Geo.new()
		g.glow(O, X * 1.50, Y * 1.31, CORAL)
		g.shard(-X * 1.49, X * 1.49, Y * 0.18, RED, HEAT)
		g.shard(-Y * 0.5, Y * 1.35, X * 0.18, CORAL, HEAT, 0.38)
		for i in 6:
			var d := X.rotated(Z, 0.28 + TAU * i / 6.0)
			g.motion(0.0, 0.93, d * (0.54 + (i % 2) * 0.35), 0.24)
			g.shard(d * 0.23, d * 1.12, d.cross(Z) * 0.115, RED, STEEL)
		_spark = g.bake()
		var a := Geo.new()
		for k in [0.0, PI]:
			a.arc(0.92, 0.285, k, 2.42, WINE, CORAL, 0.18, 1.12, 0.0, false, 0.44)
			a.arc(1.08, 0.12, k, 1.51, RED, HEAT, 0.12, 1.17, 0.085)
		for s in [-1.0, 1.0]:
			var p: Vector3 = Z * s * 0.76
			a.shard(p - X * 2.03 - Y * 0.27, p + X * 0.40, Z * 0.19, RED, CORAL, 0.76)
			a.shard(p - X * 1.09 - Y * 0.1, p + X * 0.30, Y * 0.124, RED, HEAT, 0.72)
		_ankle = a.bake()
	var view := Geo.view(parent)
	Geo.play(parent, _spark, StringName("WedgeFlash_%d" % enemy.get_instance_id()), point + Y * 0.38 + view.z * 2.12, view, 0.19, 0, 0.24)
	_sound(parent, true)
	var mark := Geo.make(parent, _ankle, StringName("WedgeAnkle_%d" % enemy.get_instance_id()), enemy.global_position, Geo.flat(axis))
	follow(mark, enemy, axis, 0.9)
	return mark


static func follow(mark: MeshInstance3D, enemy: EnemyActor3D, axis: Vector3, remaining: float) -> void:
	var forward := enemy.velocity.slide(Y)
	var dir := forward if forward.length_squared() > 0.01 else axis
	var at := enemy.global_position + Y * (0.39 + 0.045 * sin(remaining * 21.0))
	mark.global_transform = Transform3D(Geo.flat(dir), at)
	mark.set_instance_shader_parameter(&"opacity", 0.44 + 0.56 * smoothstep(0.0, 0.12, remaining))


## 두 단검이 연달아 꽂히는 낮은 소리와, 줄을 밟을 때의 높은 한 음을 구분한다.
static func _sound(parent: Node3D, caught: bool) -> void:
	var mixer := parent.get_node_or_null(^"/root/AudioManager")
	if mixer == null:
		return
	if not _sounds.has(caught):
		var rate := 24000
		var length := 0.14 if caught else 0.22
		var pcm := PackedByteArray()
		pcm.resize(roundi(rate * length) * 2)
		var random := RandomNumberGenerator.new()
		random.seed = 1139
		for i in pcm.size() >> 1:
			var t := float(i) / rate
			var v := 0.0
			if caught:
				v = (0.57 * sin(TAU * (1570.0 * t - 1530.0 * t * t)) + 0.21 * sin(TAU * 2590.0 * t)) * exp(-36.0 * t)
			else:
				for j in 2:
					var a := t - 0.037 * j
					if a >= 0.0:
						var steel := 0.42 * sin(TAU * (640.0 + 92.0 * j) * a) + 0.27 * sin(TAU * 181.0 * a)
						v += steel * exp(-33.0 * a) + random.randf_range(-0.58, 0.58) * exp(-96.0 * a)
			var edge := smoothstep(0.0, 0.001, t) * (1.0 - smoothstep(length * 0.78, length, t))
			pcm.encode_s16(i * 2, roundi(30000.0 * tanh(v) * edge))
		var wav := AudioStreamWAV.new()
		wav.mix_rate = rate
		wav.format = AudioStreamWAV.FORMAT_16_BITS
		wav.data = pcm
		_sounds[caught] = wav
	mixer.play_sfx(_sounds[caught], -12.0 if caught else -7.0)
