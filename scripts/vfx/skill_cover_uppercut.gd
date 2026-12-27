extends RefCounted

const Geo := preload("res://scripts/vfx/skill_geometry.gd")
const Feet := preload("res://scripts/vfx/brace_strike_pose.gd")
const X := Vector3.RIGHT
const Y := Vector3.UP
const O := Vector3.ZERO
const PREFIX := "uppercut/"
const EDGE := Color(1.38, 1.24, 0.91)
const AMBER := Color("ff9534")
const IRON := Color("1f344d")
const ICE := Color("63dafa")
static var _meshes := {}
static var _sounds := {}


class Recoil extends SkeletonModifier3D:
	var age := 0.0

	func _physics_process(delta: float) -> void:
		age += delta
		if age >= 0.20:
			queue_free()

	func _process_modification_with_delta(_delta: float) -> void:
		var skeleton := get_skeleton()
		var force := (0.55 + 0.45 * smoothstep(0.0, 0.045, age)) * (1.0 - smoothstep(0.045, 0.20, age))
		if skeleton == null or force <= 0.0:
			return
		for part in [[&"R_Upperarm", -0.12], [&"R_Forearm", 0.36], [&"R_Hand", 0.16]]:
			var joint := skeleton.find_bone(part[0])
			if joint < 0:
				continue
			var parent := skeleton.get_bone_parent(joint)
			var axis := skeleton.get_bone_global_pose(parent).basis.inverse() * Vector3.BACK
			var turn := Quaternion(axis.normalized(), force * float(part[1]))
			skeleton.set_bone_pose_rotation(joint, (turn * skeleton.get_bone_pose_rotation(joint)).normalized())


static func _swing(clip: Animation, skel: Skeleton3D) -> Animation:
	var result := clip.duplicate() as Animation
	var contact := clip.get_marker_time(&"release")
	Feet._lower(clip, result, skel, contact)
	var tracks := {}
	for i in clip.get_track_count():
		var path := clip.track_get_path(i)
		if clip.track_get_type(i) == Animation.TYPE_ROTATION_3D and path.get_subname_count() == 1:
			tracks[path.get_subname(0)] = i
	var parent := Quaternion.IDENTITY
	for bone in [&"BoneRoot", &"Hip", &"Pelvis", &"Waist", &"Spine01", &"Spine02", &"R_Clavicle", &"R_Upperarm", &"R_Forearm", &"R_Hand"]:
		if not tracks.has(bone):
			continue
		var track: int = tracks[bone]
		var neutral := clip.rotation_track_interpolate(track, contact)
		var axis := parent.inverse() * Vector3.BACK
		parent *= neutral
		if bone not in [&"R_Clavicle", &"R_Upperarm", &"R_Forearm", &"R_Hand"]:
			continue
		for j in clip.track_get_key_count(track):
			var t := clip.track_get_key_time(track, j) - contact
			var mix := smoothstep(-0.255, -0.136, t) * (1.0 - smoothstep(0.105, 0.355, t))
			if mix <= 0.0:
				continue
			var lift := smoothstep(-0.115, 0.108, t)
			var angle := 0.0
			match bone:
				&"R_Upperarm": angle = lerpf(-0.43, 0.43, lift)
				&"R_Forearm": angle = lerpf(-0.14, 0.26, lift)
				&"R_Hand": angle = lerpf(-0.04, 0.47, lift)
			var base: Quaternion = clip.track_get_key_value(track, j)
			result.track_set_key_value(track, j, base.slerp(Quaternion(axis.normalized(), angle) * neutral, mix).normalized())
	return result


static func pose(model: MercModel3D, lift_now: bool) -> void:
	if model == null or not model.has_strikes() or model._rig.get("kind") != "axe":
		return
	var player := model._player
	var motion := model.current_motion
	var key := StringName(String(motion).get_file())
	var upper := StringName(PREFIX + String(key))
	if player.current_animation != (motion if lift_now else upper) or not player.has_animation(motion):
		return
	var clip := player.get_animation(motion)
	if not clip.has_marker(&"release"):
		return
	if lift_now and not player.has_animation(upper):
		if not player.has_animation_library(&"uppercut"):
			player.add_animation_library(&"uppercut", AnimationLibrary.new())
		player.get_animation_library(&"uppercut").add_animation(key, _swing(clip, model._skel))
		sound(false)
		sound(true)
		_cut()
		_catch()
	var at := player.current_animation_position
	player.play(upper if lift_now else motion, 0.0)
	player.seek(at, true)
	model._skel.force_update_all_bone_transforms()
	model._upright()


static func _cut() -> ArrayMesh:
	if _meshes.has(&"cut"):
		return _meshes.cut
	var g := Geo.new()
	for band in 3:
		for i in 29:
			var t := float(i) / 28.0
			var a := lerpf(-1.28, 0.99, t)
			var n := Vector3(cos(a), sin(a), 0.0)
			var p := n * (3.17 - band * 0.34) - X * 3.17
			var w: float = sin(PI * t) * [0.49, 0.32, 0.10][band]
			var tint := [Color("67270e"), AMBER, EDGE][band] as Color
			g.motion(maxf(0.0, t - 0.53) * 0.68, 0.59 + t * 0.12, Y * 0.56)
			g.rail(p - n * w, p + n * w, Color(tint, 0.04), tint if band != 1 else EDGE, tint, i == 0, 0.78)
	g.motion(0.0, 0.47, Y * 0.28)
	g.glow(O, X * 1.85, Y * 1.66, Color(AMBER, 0.77))
	g.shard(-Y * 1.5, Y * 1.64, X * 0.28, AMBER, EDGE)
	for i in 8:
		var d := Vector3(0.61 * sin(i * 2.74), 1.0, 0.0).normalized()
		g.motion(0.012 * i, 0.66 + 0.065 * (i % 4), d * (1.48 + 0.38 * (i % 5)), 0.74)
		g.shard(-d * 0.25, d * (0.45 + 0.17 * (i % 3)), X * 0.09, AMBER, EDGE)
	_meshes.cut = g.bake()
	return _meshes.cut


static func _catch() -> ArrayMesh:
	if _meshes.has(&"catch_fx"):
		return _meshes.catch_fx
	var g := Geo.new()
	g.motion(0.0, 0.55, -X * 0.39)
	g.glow(O, X * 1.95, Y * 2.1, Color(ICE, 0.84))
	for sign_y in [-1.0, 1.0]:
		var d := Vector3(-0.72, 1.55 * sign_y, 0)
		g.motion(0.0, 0.95, -X * 0.4)
		g.shard(d, X * 0.34, X * 0.54, IRON, IRON)
		g.shard(d * 0.93, X * 0.29, X * 0.33, ICE, Color(1.21, 1.42, 1.51))
		g.shard(d * 0.92 - X * 0.36, -X * 0.32, X * 0.087, IRON, ICE)
	for i in 11:
		var a := -1.58 + 0.307 * i
		var d := Vector3(cos(a), sin(a), 0)
		g.motion((i % 3) * 0.016, 0.58 + (i % 4) * 0.11, d * (1.26 + (i % 3) * 0.68), 0.56 + (i % 4) * 0.33)
		g.shard(O, d * (0.66 + (i % 4) * 0.21), Vector3(-d.y, d.x, 0) * 0.12, ICE if i % 3 else AMBER, Color.WHITE)
	_meshes.catch_fx = g.bake()
	return _meshes.catch_fx


static func _wide(actor: Node3D) -> float:
	var camera := actor.get_viewport().get_camera_3d()
	if camera == null or camera.projection != Camera3D.PROJECTION_ORTHOGONAL:
		return 0.0
	return clampf((camera.size - 135.0) / 54.0, 0.0, 1.0)


static func _axes(actor: Node3D, point: Vector3, scale_factor: float) -> Basis:
	var view := Geo.view(actor)
	var side := -1.0 if (point - actor.global_position).dot(view.x) < 0.0 else 1.0
	return Basis(view.x * side, view.y, view.z * side).scaled(Vector3.ONE * scale_factor)


static func lift(actor: MercenaryActor3D, point: Vector3) -> void:
	var axes := _axes(actor, point, 1.0 + 0.4 * _wide(actor))
	Geo.play(actor, _cut(), &"UppercutLift", point + Geo.view(actor).z * 2.0, axes, 0.245, 0.0, 0.35).top_level = true
	_play(actor, false)


static func block(actor: MercenaryActor3D, enemy: EnemyActor3D) -> void:
	var grip := actor._model3d.weapon_hand
	var p := actor.global_position + Y * 3.5
	if grip != null and grip.visible:
		p = grip.global_position.lerp(actor._model3d.tip_position(), 0.19)
	if actor.alive:
		var recoil := Recoil.new()
		recoil.name = &"UppercutRecoil"
		actor._model3d._skel.add_child(recoil)
	var wide := _wide(actor)
	var axes := _axes(actor, enemy.global_position, 1.0 + 0.8 * wide)
	p += Geo.view(actor).z * lerpf(3.3, 5.7, wide)
	Geo.play(actor.get_parent(), _catch(), &"UppercutCatch", p, axes, lerpf(0.29, 0.34, wide), 0.0, 0.41).top_level = true
	_play(actor, true)


static func _play(actor: Node, caught: bool) -> void:
	var audio := actor.get_node_or_null(^"/root/AudioManager")
	if audio != null:
		audio.play_sfx(sound(caught), -5.0 if caught else -6.0)


static func sound(caught: bool) -> AudioStreamWAV:
	if _sounds.has(caught):
		return _sounds[caught]
	var rng := RandomNumberGenerator.new()
	rng.seed = 18271 if caught else 18270
	var rate := 32000
	var length := 0.33 if caught else 0.225
	var data := PackedByteArray()
	data.resize(2 * roundi(length * rate))
	var air := 0.0
	for i in data.size() >> 1:
		var t := float(i) / rate
		var grain := rng.randf_range(-1.0, 1.0)
		air += (grain - air) * (0.09 + 0.37 * smoothstep(0.0, 0.11, t))
		var v := grain * exp(-152.0 * t)
		if caught:
			v += (sin(5890.0 * t) * 0.37 + sin(9693.0 * t) * 0.33 + sin(18161.0 * t) * 0.22) * exp(-16.5 * t)
			v += sin(1937.0 * t) * exp(-53.0 * t) + grain * 0.5 * exp(-178.0 * absf(t - 0.028))
		else:
			v += 1.1 * sin(TAU * (91.0 * t + 1.4 * (1.0 - exp(-102.0 * t)))) * exp(-26.0 * t)
			v += (grain - air) * exp(-72.0 * t) + air * 1.24 * exp(-20.0 * absf(t - 0.063))
		var env := smoothstep(0.0, 0.0008, t) * (1.0 - smoothstep(length - 0.042, length, t))
		data.encode_s16(i * 2, roundi(30500.0 * tanh(v) * env))
	var sample := AudioStreamWAV.new()
	sample.format = AudioStreamWAV.FORMAT_16_BITS
	sample.mix_rate = rate
	sample.data = data
	_sounds[caught] = sample
	return sample
