extends RefCounted

const Geo := preload("res://scripts/vfx/skill_geometry.gd")
const Brace := preload("res://scripts/vfx/skill_brace_strike.gd")
const Contact := preload("res://scripts/vfx/skill_contact.gd")
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
const O := Vector3.ZERO
const AMBER := Color("ff8a32")
const HEAT := Color(1.35, 0.94, 0.47)
const EDGE := Color(0.69, 1.24, 1.15)
const STEEL := Color("309688")
const INK := Color("243c46")
static var _cache := {}
static var _sound: AudioStreamWAV


static func _mesh(id: StringName) -> ArrayMesh:
	if _cache.has(id):
		return _cache[id]
	var g := Geo.new()
	match id:
		&"guard":
			for sign: int in [-1, 1]:
				var end := Y * sign * 0.97 - X * 0.29
				g.shard(X * 0.18, end - X * 0.13, X * 0.24, INK, STEEL)
				g.shard(X * 0.18, end, X * 0.12, STEEL, EDGE)
			g.glow(O, X * 0.68, Y * 1.0, Color(STEEL, 0.49))
		&"rush":
			for sign: int in [-1, 1]:
				var p := Y * sign * 0.55
				g.shard(p - X * 3.5, p - X * 0.2, Y * 0.11, Color("e66724a5"), HEAT, 0.82)
				g.shard(p - X * 1.5, -X * 0.51, X * 0.34, AMBER, HEAT, 0.65)
				g.glow(p - X * 1.63, X * 2.07, Y * 0.36, Color(AMBER, 0.36))
		&"split", &"stop":
			var cut := id == &"split"
			g.glow(O, X * 1.38, Y * 1.75, Color(EDGE, 0.74))
			g.shard(-X * 0.24 - Y * 1.46, Y * 1.46 + X * 0.24, X * 0.26, STEEL, EDGE)
			g.shard(-X * 0.2 - Y * 1.2, Y * 1.20 + X * 0.2, X * 0.10, EDGE, Color.WHITE)
			for sign: int in [-1, 1]:
				var offset := Y * sign * 0.47
				g.motion(0.0, 0.76, Y * sign * (1.30 if cut else 0.50) - X * 0.58)
				g.shard(offset - X * (3.44 if cut else 1.25), offset - X * 0.38, Y * 0.15, AMBER, HEAT, 0.9)
				g.shard(offset - X * 0.82, Y * sign * 0.1, X * 0.20, Color("eb5427"), HEAT)
				g.glow(offset - X * 0.66, X * 1.2, Y * 0.5, Color(AMBER, 0.63))
			for i in (7 if cut else 3):
				var u := i * 2.4 + 0.64
				var d := Vector3(cos(u), sin(u), 0)
				var speed := 0.85 + 0.4 * (i % 4) if cut else 0.61
				g.motion(0.02 * (i % 3), 0.76 + 0.075 * (i % 3), d * speed, 0.51)
				g.shard(d * 0.14, d * (0.36 + speed * 0.22), Vector3(-d.y, d.x, 0) * 0.12, AMBER, HEAT)
		&"scrape":
			for i in 6:
				var s := -1.0 if i % 2 == 0 else 1.0
				var side := Z * s * (0.22 + 0.14 * i)
				var scatter := Y * (0.5 + i * 0.094) + side * 0.83 - X * 0.18
				var p := side + Y * 0.14
				g.motion(0.013 * i, 0.87, scatter, 0.61)
				g.glow(p, X * 0.56, Y * (0.60 + 0.05 * i), Color("e7b987c3"))
				g.glow(p, X * 0.49, Z * 0.48, Color("f2ca8c74"))
				g.shard(p, p - X * 0.31 + Y * 0.23, Z * 0.17, Color("754d35"), Color("ffdc9e"))
	_cache[id] = g.bake()
	return _cache[id]


static func prepare(caster: MercenaryActor3D) -> Node3D:
	var cue := Node3D.new()
	cue.name = &"WeightRead"
	cue.top_level = true
	caster.add_child(cue)
	Geo.make(cue, _mesh(&"guard"), &"Guard", O, Basis.IDENTITY)
	Geo.make(cue, _mesh(&"rush"), &"Rush", O, Basis.IDENTITY)
	return cue


## 준비 잔광과 끊기는 선은 같은 흉부 지점에 둔다. 시선축으로만 꺼내 겹친 몸 뒤에 숨지 않게 한다.
static func contact(enemy: EnemyActor3D) -> Vector3:
	return Brace._clear_body(enemy, Contact.impact(enemy, 3.1, 3.4))


static func aim(cue: Node3D, caster: MercenaryActor3D, foe: EnemyActor3D, axis: Vector3, lead: float) -> void:
	var view := Geo.view(caster)
	var side := Geo.along(axis.slide(view.z), view)
	var dir := (foe.global_position - caster.global_position).slide(Y)
	var grip := Brace._guard_point(caster, foe)
	var shield := caster._model3d.shield_hand
	if is_instance_valid(shield) and shield.is_visible_in_tree():
		grip = Brace._clear_body(foe, shield.global_position + dir.normalized() * 0.68 + view.z * 3.4)
	var guard := cue.get_child(0) as MeshInstance3D
	guard.global_transform = Transform3D(Geo.along(dir.slide(view.z), view), grip)
	var rush := cue.get_child(1) as MeshInstance3D
	var shoulder := contact(foe)
	rush.global_transform = Transform3D(side, shoulder)
	var opacity := 1.0 - smoothstep(0.07, 0.30, lead)
	guard.set_instance_shader_parameter(&"opacity", opacity)
	rush.set_instance_shader_parameter(&"opacity", opacity * 0.92)


static func cut(caster: MercenaryActor3D, at: Vector3, axis: Vector3, stop: bool) -> void:
	var view := Geo.view(caster)
	var name := &"WeightContact" if stop else &"WeightBreak"
	var mark := Geo.play(caster, _mesh(&"stop" if stop else &"split"), name, at, Geo.along(axis.slide(view.z), view),
			0.15 if stop else 0.24, 0.0, 0.17)
	mark.top_level = true
	var manager := caster.get_node_or_null(^"/root/AudioManager")
	if manager != null:
		manager.play_sfx(sound(), -7.0 if stop else -5.5)


static func dust(enemy: EnemyActor3D, axis: Vector3, moved: float) -> void:
	var p := enemy.global_position + Y * 0.07
	var axes := Geo.flat(axis).scaled_local(Vector3(minf(moved * 3.0, 1.0), 1.0, 1.0))
	Geo.play(enemy, _mesh(&"scrape"), &"WeightDust", p, axes, 0.29, 0.0, 0.30).top_level = true


static func sound() -> AudioStreamWAV:
	if _sound != null:
		return _sound
	var rate := 24000
	var length := 0.23
	var pcm := PackedByteArray()
	pcm.resize(roundi(rate * length) * 2)
	var random := RandomNumberGenerator.new()
	random.seed = 1248
	var last := 0.0
	for i in pcm.size() >> 1:
		var t := float(i) / rate
		var noise := random.randf_range(-1.0, 1.0)
		last = lerpf(last, noise, 0.22)
		var drop := sin(TAU * (108 * t + 0.9 * (1.0 - exp(-160 * t)))) * exp(-25 * t)
		var scrape := (noise - last) * exp(-128 * t) + last * exp(-34 * t) * 1.4
		var ring := (0.5 * sin(464 * TAU * t) + 0.38 * sin(1318 * TAU * t) + 0.17 * sin(2212 * TAU * t)) * exp(-20 * t)
		var envelope := smoothstep(0.0, 0.0015, t) * (1.0 - smoothstep(length - 0.035, length, t))
		pcm.encode_s16(i * 2, roundi(31000 * tanh((drop + scrape + ring) * envelope)))
	_sound = AudioStreamWAV.new()
	_sound.format = AudioStreamWAV.FORMAT_16_BITS
	_sound.mix_rate = rate
	_sound.data = pcm
	return _sound
