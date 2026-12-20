extends Node3D
class_name MonsterModel3D

const DIR := "res://assets/production/ai_monsters/models/"
const RIGS := preload("res://assets/production/ai_monsters/models/rigs.gd")
const ATTACK_CLIPS := {
	"corrupted_slime": &"Compress", "dead_kobold": &"ChipWall", "wallbreaker": &"Ram",
	"the_watcher": &"Fixate", "ragged_flesh_golem": &"Heave",
}
const MOVE_CLIPS := {"wandering_wraith": &"Drift", "crawling_flesh_mass": &"Haul"}
const GAIT_STEP := 1.0 / 24.0

static var _scenes: Dictionary[String, PackedScene] = {}

var display_height: float
var _look: String
var _body: Node3D
var _skeleton: Skeleton3D
var _player: AnimationPlayer
var _pose: StringName
var _motion_clip: StringName
var _strike_clip: StringName
var _strike_bone := -1
var _flame: Node3D
var _gait: Dictionary[int, Vector2] = {}
var _bone_rotations: Dictionary[int, Quaternion] = {}
var _bone_axes: Dictionary[int, Vector3] = {}
var _ready_bones: Array[Transform3D] = []
var _materials: Array[StandardMaterial3D] = []
var _material_colors: Array[Color] = []
var _tint := Color.WHITE
var _visible_tint := Color.WHITE
var _flashing := false
var _phase := 0.0
var _gait_elapsed := 0.0
var _queued_motion_time := 0.0
var _queued_speed := 0.0
var _queued_climb := 0.0
var _moving := false
var _action: StringName
var _action_left := 0.0
var _action_duration := 0.0


func _ready() -> void:
	set_process(false)


static func attach(visual: Node3D, placeholder: MeshInstance3D, look: String) -> MonsterModel3D:
	if visual == null or not RIGS.LOOKS.has(look):
		return null
	var rig: Array = RIGS.LOOKS[look]
	var folder := DIR + look + "/"
	var scene := _load_scene(folder + look + ".glb")
	if scene == null:
		return null
	var model := MonsterModel3D.new()
	model.name = "MonsterModel3D"
	model._look = look
	model.display_height = float(rig[1])
	model.scale = Vector3.ONE * float(rig[0])
	# The review GLBs face +Z. EnemyActor3D faces -Z.
	model.rotation.y = PI
	visual.add_child(model)
	if not model._build(scene.instantiate() as Node3D, folder, rig[2], rig[3]):
		model.free()
		return null
	if placeholder != null:
		placeholder.hide()
	return model


static func _load_scene(path: String) -> PackedScene:
	if not _scenes.has(path) and ResourceLoader.exists(path, "PackedScene"):
		var scene := load(path) as PackedScene
		if scene != null:
			_scenes[path] = scene
	return _scenes.get(path)


func _build(body: Node3D, folder: String, pose: StringName, props: Dictionary) -> bool:
	if body == null:
		return false
	_body = body
	add_child(body)
	var skeletons := body.find_children("*", "Skeleton3D", true, false)
	if skeletons.is_empty():
		return false
	_skeleton = skeletons[0] as Skeleton3D
	_player = body.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _player == null or not _player.has_animation(pose):
		return false
	_pose = pose
	_motion_clip = MOVE_CLIPS.get(_look, &"")
	_strike_clip = ATTACK_CLIPS.get(_look, &"")
	_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_set_pose(_pose)
	_skeleton.force_update_all_bone_transforms()
	if _strike_clip != &"" or _motion_clip != &"" or _player.has_animation(&"Enrage"):
		for bone in _skeleton.get_bone_count():
			_ready_bones.append(_skeleton.get_bone_pose(bone))
	for socket in props:
		var bone := _skeleton.find_bone(socket)
		var prop := _load_scene(folder + String(props[socket]) + ".glb")
		if bone < 0 or prop == null:
			return false
		var mount := BoneAttachment3D.new()
		mount.name = socket
		mount.bone_name = socket
		_skeleton.add_child(mount)
		mount.add_child(prop.instantiate())
		if socket == "FlameSocket_R":
			_flame = mount
			_flame.hide()
		elif socket == "FearAura":
			# The review prop has a fixed radius. The combat aura comes from the actor.
			mount.hide()
		elif _strike_bone == -1 and (socket.ends_with("_L") or socket.ends_with("_R")):
			_strike_bone = _remember_bone("UpperArm." + socket.right(1), Vector3.RIGHT)
	if _strike_bone == -1:
		_strike_bone = _remember_bone("UpperArm.R", Vector3.RIGHT)
	# Two-handed weapons keep both hand positions relative to each other.
	if _look in ["lizardman_spearman", "funeral_bellkeeper", "goblin_archer"]:
		_strike_bone = _remember_bone("Chest", Vector3.RIGHT)
	_setup_gait()
	_prepare_materials()
	return true


func _set_pose(clip: StringName) -> void:
	if _player.assigned_animation != clip:
		_player.play(clip)
		_player.advance(0.0)
	_player.seek(0.0, true)
	_player.pause()


func _remember_bone(name: String, axis: Vector3) -> int:
	var bone := _skeleton.find_bone(name)
	if bone < 0:
		bone = _skeleton.find_bone(name.replace(".", "_"))
	if bone >= 0 and not _bone_rotations.has(bone):
		_bone_rotations[bone] = _skeleton.get_bone_pose_rotation(bone)
		_bone_axes[bone] = (_skeleton.get_bone_global_pose(bone).basis.inverse() * axis).normalized()
	return bone


func _setup_gait() -> void:
	for side in ["R", "L"]:
		var offset := 0.0 if side == "R" else PI
		_add_gait("Thigh." + side, Vector3.RIGHT, offset, 0.34)
		_add_gait("Shin." + side, Vector3.RIGHT, offset + PI * 0.4, 0.19)
		_add_gait("ForeUpper." + side, Vector3.RIGHT, offset, 0.34)
		_add_gait("HindUpper." + side, Vector3.RIGHT, offset + PI, 0.34)
		_add_gait("ForeLower." + side, Vector3.RIGHT, offset + PI * 0.45, 0.20)
		_add_gait("HindLower." + side, Vector3.RIGHT, offset + PI * 1.45, 0.20)
		for leg in range(1, 5):
			_add_gait("Coxa_%02d.%s" % [leg, side], Vector3.UP, offset + PI * leg, 0.23)


func _add_gait(name: String, axis: Vector3, offset: float, amplitude: float) -> void:
	var bone := _remember_bone(name, axis)
	if bone >= 0:
		_gait[bone] = Vector2(offset, amplitude)


func _rotate_bone(bone: int, angle: float) -> void:
	if bone >= 0:
		_skeleton.set_bone_pose_rotation(bone, _bone_rotations[bone] * Quaternion(_bone_axes[bone], angle))


func _prepare_materials() -> void:
	for mesh in find_children("*", "MeshInstance3D", true, false):
		var instance := mesh as MeshInstance3D
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		instance.lod_bias = 0.40
		for surface in instance.get_surface_override_material_count():
			var material := instance.get_active_material(surface) as StandardMaterial3D
			if material == null:
				continue
			var local := material.duplicate() as StandardMaterial3D
			instance.set_surface_override_material(surface, local)
			_materials.append(local)
			_material_colors.append(local.albedo_color)


func set_tint(tint: Color) -> void:
	_tint = tint
	_update_tint()


func set_flash(active: bool) -> void:
	_flashing = active
	_update_tint()


func _update_tint() -> void:
	var tint := Color(1.0, 0.35, 0.3) if _flashing else _tint
	if _visible_tint.is_equal_approx(tint):
		return
	_visible_tint = tint
	for i in _materials.size():
		_materials[i].albedo_color = _material_colors[i] * tint


func play_attack(interval: float, siege_target: bool) -> void:
	var clip := _strike_clip
	if clip in [&"ChipWall", &"Ram"] and not siege_target:
		clip = &""
	_play_action(clip, interval)
	if _flame != null:
		_flame.show()


func play_enrage(interval: float) -> void:
	if _player.has_animation(&"Enrage"):
		_play_action(&"Enrage", interval)


func _play_action(clip: StringName, interval: float) -> void:
	_clear_motion()
	if _action_left > 0.0:
		_restore_after_action()
	_action = clip if clip != &"" and _player.has_animation(clip) else &""
	var length := _player.get_animation(_action).length if _action != &"" else 0.45
	_action_duration = clampf(interval, 0.10, length)
	_action_left = _action_duration
	if _action != &"":
		_set_pose(_action)


## Several physics ticks can occur before one frame is drawn. Apply one pose for that frame.
func queue_motion(delta: float, speed: float, climb: float) -> void:
	if not _moving and _action_left <= 0.0 and not is_processing() and speed <= 0.1 and climb == 0.0:
		return
	_queued_motion_time += delta
	_queued_speed = speed
	_queued_climb = climb
	set_process(true)


func _process(_delta: float) -> void:
	if _queued_motion_time > 0.0:
		update_motion(_queued_motion_time, _queued_speed, _queued_climb)
		_queued_motion_time = 0.0
	if not _moving and _action_left <= 0.0:
		set_process(false)


func update_motion(delta: float, speed: float, climb: float) -> void:
	var base_pitch := -PI * 0.5 * climb
	if _action_left > 0.0:
		_action_left = maxf(0.0, _action_left - delta)
		if _action_left > 0.0:
			var progress := 1.0 - _action_left / _action_duration
			if _action != &"":
				_player.seek(progress * _player.get_animation(_action).length, true)
			else:
				var pulse := sin(progress * PI)
				_body.rotation.x = base_pitch + 0.16 * pulse
				_body.position.z = 0.11 * pulse
				_rotate_bone(_strike_bone, -0.5 * pulse)
			return
		_restore_after_action()
		if _flame != null:
			_flame.hide()
	_body.rotation.x = base_pitch
	var pace := maxf(speed, 3.0 if climb > 0.0 else 0.0)
	if pace <= 0.1:
		_clear_motion()
		return
	_gait_elapsed += delta
	if _moving and _gait_elapsed < GAIT_STEP:
		return
	_phase = fposmod(_phase + _gait_elapsed * clampf(pace / display_height * 4.2, 2.0, 13.0), TAU)
	_gait_elapsed = 0.0
	if _motion_clip != &"" and _player.has_animation(_motion_clip):
		if not _moving:
			_set_pose(_motion_clip)
		_player.seek(_phase / TAU * _player.get_animation(_motion_clip).length, true)
	else:
		for bone in _gait:
			var gait := _gait[bone]
			_rotate_bone(bone, sin(_phase + gait.x) * gait.y)
		_body.position.y = absf(sin(_phase)) * (0.035 if _gait.is_empty() else 0.026)
	_moving = true


func _clear_motion() -> void:
	if _moving:
		if _motion_clip != &"":
			_restore_authored_pose()
		else:
			for bone in _gait:
				_rotate_bone(bone, 0.0)
		_body.position = Vector3.ZERO
		_moving = false
		_gait_elapsed = 0.0


func _restore_after_action() -> void:
	if _action != &"":
		_restore_authored_pose()
	else:
		_rotate_bone(_strike_bone, 0.0)
	_body.position = Vector3.ZERO
	_action = &""


func _restore_authored_pose() -> void:
	_set_pose(_pose)
	# Imported single-pose clips can omit constant tracks.
	for bone in _ready_bones.size():
		_skeleton.set_bone_pose(bone, _ready_bones[bone])
