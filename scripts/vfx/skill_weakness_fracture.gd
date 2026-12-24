extends RefCounted

const Geo := preload("res://scripts/vfx/skill_geometry.gd")
const Contact := preload("res://scripts/vfx/skill_contact.gd")
const Blade := preload("res://scripts/vfx/skill_blade.gd")
const KITS := preload("res://scripts/vfx/skill_pro_kits.gd")   # 8묶음 새 그림(PRO.legacy면 안 씀)
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
const CUT := [Vector3(0.80, -1.84, 0), Vector3(1.55, -0.8, 0), Vector3(1.30, -0.54, 0),
		Vector3(1.77, 0.12, 0), Vector3(1.48, 0.29, 0), Vector3(1.61, 0.77, 0), Vector3(0.72, 1.8, 0)]
static var _seam: ArrayMesh
static var _split: ArrayMesh
static var _chime: AudioStreamWAV


static func stab(caster: Node3D, enemy: Node3D) -> void:
	var dir := (enemy.global_position - caster.global_position).slide(Y).normalized()
	var sprite := caster.get("_sprite") as AnimatedSprite3D
	if sprite and String(sprite.animation).begins_with("attack_"):
		sprite.set_frame_and_progress(SwordArts3D.THRUST_FRAME, 0.0)
	Blade.trace(caster, 0.21)
	Blade.thrust(enemy.get_parent(), Contact.impact(enemy, 2.65, 1.9), "rose", dir, 0.69)
	if not ElementSkills3D.PRO.legacy:   # 8묶음: 작은 주황 불티 → 붉은 찌르기 + 불티
		KITS.fracture_stab(enemy.get_parent(), caster.global_position, Contact.impact(enemy), dir)


static func _scar(g: Geo, offset: Vector3, width: float, shade: Color, center: Color) -> void:
	for i in CUT.size():
		var p: Vector3 = CUT[i] + offset
		var w := X * (0.01 if i == 0 or i == CUT.size() - 1 else width)
		g.rail(p - w, p + w, shade, center, shade, i == 0)


static func _basis(enemy: Node3D, direction: Vector3) -> Basis:
	var camera := Geo.view(enemy)
	var local := camera.transposed() * direction
	return camera * Basis(Z, atan2(local.y, local.x))


static func _center(enemy: Node3D) -> Vector3:
	# 정사영에서 앞줄 무기에 묻히지 않도록 시선축만 당긴다.
	return Contact.body(enemy, 3.04) + Geo.view(enemy).z * 5.15


static func show_mark(owner: Node, enemy: Node3D, direction: Vector3) -> MeshInstance3D:
	if _seam == null:
		var g := Geo.new()
		g.glow(X * 1.46, X * 1.39, Y * 2.77, Color("d70836b5"))
		_scar(g, Vector3.ZERO, 0.29, Color("4d001a82"), Color("66021a"))
		_scar(g, Z * 0.01, 0.19, Color("ea032a"), Color("ff483b"))
		_scar(g, Z * 0.02, 0.063, Color("ff6b42"), Color("fff7c4"))
		g.shard(CUT[2] - X * 0.82 - Y * 0.28, CUT[2], Y * 0.11, Color("d20c27"), Color("ffceb0"))
		g.shard(CUT[4] - X * 0.56 + Y * 0.62, CUT[4], (X + Y) * 0.07, Color("d90a23"), Color("ffdc96"))
		g.shard(CUT[3] + X * 0.7 + Y * 0.25, CUT[3], Y * 0.09, Color("e91927"), Color("fff3a9"))
		_seam = g.bake()
	var stroke := Geo.make(owner, _seam, &"FractureSeam", _center(enemy), _basis(enemy, direction))
	stroke.top_level = true
	track(stroke, enemy, direction, 0.0)
	return stroke


static func track(stroke: MeshInstance3D, enemy: Node3D, direction: Vector3, age: float) -> void:
	var scale_y := 0.60 + 0.4 * smoothstep(0.0, 0.1, age)
	var axes := _basis(enemy, direction).scaled_local(Vector3(1.0, scale_y, 1.0))
	stroke.global_transform = Transform3D(axes, _center(enemy))
	stroke.set_instance_shader_parameter(&"opacity", 0.94 + 0.06 * cos(age * 10.0))


static func break_mark(enemy: Node3D, direction: Vector3) -> void:
	if _split == null:
		var g := Geo.new()
		g.motion(-0.04, 0.65)
		g.glow(X * 1.61, X * 2.32, Y * 2.7, Color("ff5536"))
		g.shard(X * 0.13 - Y * 0.18, X * 3.39 + Y * 0.28, Y * 0.22, Color("ff654d"), Color("ffffe9"))
		for side: float in [-1.0, 1.0]:
			g.motion(-0.065, 1.03, X * side * 0.85 + Y * 0.09)
			_scar(g, X * side * 0.05, 0.17, Color("f02b2f"), Color("fff6cd"))
			for j in 4:
				var p: Vector3 = CUT[2 + j]
				var dir := (X * side + Y * (j - 1.5) * 1.05).normalized()
				g.motion(-0.045 + 0.017 * j, 0.78 + j * 0.06, dir * (1.54 + (j % 2) * 0.75), 0.46)
				g.shard(p - dir * 0.39, p + dir * 0.54, Z.cross(dir) * 0.103, Color("fd462f"), Color("ffffd4"))
		_split = g.bake()
	Geo.play(enemy.get_parent(), _split, &"FractureSplit", _center(enemy), _basis(enemy, direction), 0.29)
	if not ElementSkills3D.PRO.legacy:   # 8묶음: 실금이 깨질 때 붉은 갈라짐·파편 불티·번쩍임
		KITS.fracture_break(enemy.get_parent(), Contact.impact(enemy))
	var audio := enemy.get_node_or_null("/root/AudioManager")
	if audio != null and not enemy.get_tree().paused:
		audio.play_sfx(chime(), -8.0)


static func chime() -> AudioStreamWAV:
	if _chime != null:
		return _chime
	var rng := RandomNumberGenerator.new()
	rng.seed = 7153
	var rate := 24000
	var data := PackedByteArray()
	data.resize(2 * roundi(0.245 * rate))
	var last := 0.0
	for i in data.size() >> 1:
		var t := float(i) / rate
		var noise := rng.randf_range(-1.0, 1.0)
		var tap := (noise - last) * (0.37 * exp(-t * 175.0) + 0.20 * exp(-absf(t - 0.022) * 238.0))
		last = noise
		var ring := 0.31 * sin(TAU * 1184.0 * t) * exp(-t * 35.0) + 0.28 * sin(TAU * 2677.0 * t) * exp(-t * 22.0)
		var chip := maxf(0.0, t - 0.021)
		ring += (0.21 * sin(TAU * 3911.0 * chip) + 0.18 * sin(TAU * 5444.0 * chip)) * exp(-chip * 30.0)
		var envelope := smoothstep(0.0, 0.0004, t) * (1.0 - smoothstep(0.19, 0.245, t))
		data.encode_s16(i * 2, roundi(32760.0 * tanh(tap + ring) * envelope))
	_chime = AudioStreamWAV.new()
	_chime.format = AudioStreamWAV.FORMAT_16_BITS
	_chime.mix_rate = rate
	_chime.data = data
	return _chime
