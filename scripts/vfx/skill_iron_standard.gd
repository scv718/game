extends RefCounted

const Geo := preload("res://scripts/vfx/skill_geometry.gd")
const Contact := preload("res://scripts/vfx/skill_contact.gd")
const CLOTH := preload("res://shaders/skill_iron_standard.gdshader")
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
const O := Vector3.ZERO
const GOLD := Color("ffad32")
const HOT := Color("fffee3")
const RED := Color("ad3523")
const WINE := Color("421328")
const BAR := 18.55
const HEIGHT := 7.05

static var _pole: ArrayMesh
static var _crossbar: ArrayMesh
static var _cloth: PlaneMesh
static var _signal: ArrayMesh
static var _stamp: ArrayMesh
static var _shock: ArrayMesh
static var _plant_sound: AudioStreamWAV
static var _hit_sound: AudioStreamWAV


static func _axes(parent: Node) -> Basis:
	var right := Geo.view(parent).x.slide(Y).normalized()
	if right.is_zero_approx():
		right = X
	return Basis(right, Y, right.cross(Y))


static func _build() -> void:
	var g := Geo.new()
	for h: float in [0.0, BAR + 0.87]:
		g.rail(Y * h - X * 0.22, Y * h + X * 0.22, WINE, Color("da9650"), WINE, h == 0.0)
	for h: float in [0.45, BAR - 0.44, BAR + 0.42]:
		g.rail(Y * h - X * 0.37, Y * h + X * 0.37, RED, HOT, RED, true)
		g.rail(Y * (h + 0.36) - X * 0.37, Y * (h + 0.36) + X * 0.37, RED, GOLD, RED, false)
	g.shard(Y * BAR, Y * (BAR + 2.63), X * 0.73, RED, HOT, 0.36)
	g.shard(Y * (BAR + 0.5), Y * (BAR + 2.45), X * 0.45, GOLD, HOT, 0.27)
	_pole = g.bake()
	g = Geo.new()
	for side: float in [-1.0, 1.0]:
		var p := X * 3.59 * side
		g.rail(p - Y * 0.24, p + Y * 0.24, WINE, GOLD, WINE, side < 0.0)
	for side: float in [-1.0, 1.0]:
		g.shard(X * 3.12 * side, X * 4.24 * side, Y * 0.43, GOLD, HOT)
	_crossbar = g.bake()
	var material := ShaderMaterial.new()
	material.shader = CLOTH
	_cloth = PlaneMesh.new()
	_cloth.orientation = PlaneMesh.FACE_Z
	_cloth.size = Vector2(6.6, HEIGHT)
	_cloth.subdivide_width = 36
	_cloth.subdivide_depth = 24
	_cloth.material = material


static func plant(caster: Node3D, origin: Vector3, chosen: Array[MercenaryActor3D]) -> void:
	if _pole == null:
		_build()
	var field := caster.get_parent()
	var axes := _axes(caster)
	var root := Node3D.new()
	root.name = &"IronStandard"
	field.add_child(root)
	root.add_to_group(&"skill_vfx_3d")
	root.global_transform = Transform3D(axes, origin)
	Geo.make(root, _pole, &"IronStaff", origin, axes)
	var bar := Geo.make(root, _crossbar, &"WingBar", origin + Y * BAR, axes)
	var cloth := Geo.make(root, _cloth, &"IronPennant", origin + Y * (BAR - HEIGHT * 0.5) + axes.z * 0.5, axes)
	_unfurl(0.0, root, bar, cloth)
	var tw := root.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tw.tween_method(_unfurl.bind(root, bar, cloth), 0.0, 2.0, 2.0)
	tw.tween_callback(root.queue_free)
	for ally in chosen:
		_send(field, origin, ally.global_position)
	_sound(caster, false)


static func _unfurl(age: float, root: Node3D, bar: MeshInstance3D, cloth: MeshInstance3D) -> void:
	var fade := 1.0 - smoothstep(1.81, 2.0, age)
	var settle := 1.0 + 0.047 * sin(age * 29.0) * exp(-age * 10.0)
	root.global_basis = _axes(root).scaled_local(Vector3(1.0, settle * maxf(0.001, fade), 1.0))
	bar.scale.x = lerpf(0.09, 1.0, smoothstep(0.0, 0.19, age))
	cloth.set_instance_shader_parameter(&"command_age", age)


static func _send(field: Node, origin: Vector3, to: Vector3) -> void:
	var line := (to - origin).slide(Y)
	if line.length_squared() < 0.0001:
		return
	if _signal == null:
		var g := Geo.new()
		g.motion(-0.04, 0.86)
		g.rail(O - Z * 0.18, O + Z * 0.18, RED, HOT, RED, true)
		g.rail(X - Z * 0.10, X + Z * 0.10, RED, GOLD, RED, false)
		for j in 5:
			g.motion(-0.03 + 0.082 * j, 0.66, X * 0.11 + Y * 0.28, 0.18)
			var p := X * (0.086 + j * 0.17)
			for k: float in [-1.0, 1.0]:
				g.shard(p + Z * k * 0.84, p + X * 0.10, Z * 0.24 + X * 0.025 * k, GOLD, HOT)
		_signal = g.bake()
	var axes := Geo.flat(line).scaled_local(Vector3(line.length(), 1, 1))
	Geo.play(field, _signal, &"OrderRay", origin + Y * 0.32, axes, 0.47)


static func receive(owner: Node, ally: Node3D) -> MeshInstance3D:
	if _stamp == null:
		var g := Geo.new()
		for sign_side: float in [-1.0, 1.0]:
			var a := 0.0 if sign_side > 0 else PI
			g.arc(2.08, 0.43, a - 1.08, 2.16, RED, GOLD)
			g.arc(2.07, 0.16, a - 1.05, 2.10, GOLD, HOT)
			for j in 2:
				var wing := Z * (2.46 + j * 0.59)
				var tip := wing - Z * 0.75 + X * sign_side * (1.47 - j * 0.28)
				g.shard(tip, wing + Z * 0.05, Z * 0.43, RED, GOLD, 0.58)
				g.shard(tip, wing, Z * 0.24, GOLD, HOT, 0.70)
		g.shard(Z * 1.01, Z * 3.19, X * 0.44, GOLD, HOT, 0.24)
		_stamp = g.bake()
	var mark := Geo.make(owner, _stamp, &"OrderInsignia", ally.global_position, _axes(ally))
	mark.top_level = true
	track(mark, ally, 2.0)
	return mark


static func track(mark: MeshInstance3D, ally: Node3D, remaining: float) -> void:
	var pulse := 1.0 + 0.16 * smoothstep(1.8, 2.0, remaining)
	mark.global_transform = Transform3D(_axes(ally).scaled_local(Vector3(pulse, 1.0, pulse)), ally.global_position + Y * 0.29)
	mark.set_instance_shader_parameter(&"opacity", 0.94 + 0.06 * cos(remaining * 9.0))


static func impact(ally: Node3D, enemy: Node3D) -> void:
	if _shock == null:
		var g := Geo.new()
		g.motion(-0.06, 0.74)
		g.glow(O, X * 2.79, Y * 2.03, Color("ffb936"))
		g.shard(-X * 3.52, X * 2.7, Y * 0.30, GOLD, HOT)
		for s: float in [-1.0, 1.0]:
			g.motion(-0.026, 0.80, X * 0.93 + Y * s * 0.29)
			g.shard(-X * 2.91 + Y * s * 1.31, X * 1.54 + Y * s * 0.55, Y * 0.15, GOLD, HOT)
			for i in 3:
				var d := X.rotated(Z, (0.37 + 0.51 * i) * s)
				g.motion(-0.02, 0.98, d * (1.42 + 0.47 * i), 0.58)
				g.shard(d * 0.26, d * 1.3, Z.cross(d) * 0.137, GOLD, HOT)
		_shock = g.bake()
	var cb := Geo.view(ally)
	var projected := cb.transposed() * (enemy.global_position - ally.global_position)
	var axes := cb * Basis(Z, atan2(projected.y, projected.x))
	Geo.play(ally.get_parent(), _shock, &"OrderImpact", Contact.body(enemy, 3.0) + cb.z * 5.2, axes, 0.235)
	_sound(ally, true)


static func _sound(actor: Node, strike: bool) -> void:
	var audio := actor.get_node_or_null("/root/AudioManager")
	if audio != null and not actor.get_tree().paused:
		audio.play_sfx(sound(strike), -9.0 if strike else -6.0)


## 설치는 저음과 짧은 금관 화음, 응답은 짧은 쇳소리로 분리한다.
static func sound(strike: bool) -> AudioStreamWAV:
	var cached := _hit_sound if strike else _plant_sound
	if cached != null:
		return cached
	var rng := RandomNumberGenerator.new()
	rng.seed = 11971 if strike else 5113
	var rate := 24000
	var duration := 0.172 if strike else 0.54
	var data := PackedByteArray()
	data.resize(roundi(duration * rate) * 2)
	var last := 0.0
	for i in data.size() >> 1:
		var t := float(i) / rate
		var noise := rng.randf_range(-1.0, 1.0)
		var value := 0.0
		if strike:
			value = (noise - last) * 0.27 * exp(-t * 150.0)
			value += (0.43 * sin(TAU * 1538 * t) + 0.25 * sin(TAU * 2363 * t)) * exp(-30.0 * t)
			value += 0.38 * sin(TAU * 378 * t) * exp(-74.0 * t)
		else:
			value = 0.83 * sin(TAU * (88.0 * t + 2.6 * (1.0 - exp(-t * 69.0)))) * exp(-22.0 * t)
			value += 0.42 * noise * exp(-115.0 * t)
			var brass := sin(TAU * 220.0 * t) + 0.78 * sin(TAU * 330.0 * t) + 0.42 * sin(TAU * 660.0 * t)
			value += 0.25 * brass * smoothstep(0.015, 0.073, t) * exp(-4.6 * t)
			value += 0.08 * (noise - last) * exp(-absf(t - 0.116) * 65.0)
		last = noise
		value *= smoothstep(0.0, 0.0007, t) * (1.0 - smoothstep(duration * 0.73, duration, t))
		data.encode_s16(i * 2, roundi(32760.0 * tanh(value)))
	cached = AudioStreamWAV.new()
	cached.format = AudioStreamWAV.FORMAT_16_BITS
	cached.mix_rate = rate
	cached.data = data
	if strike:
		_hit_sound = cached
	else:
		_plant_sound = cached
	return cached
