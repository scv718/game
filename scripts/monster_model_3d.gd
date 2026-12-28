extends Node3D
class_name MonsterModel3D

const DIR := "res://assets/production/ai_monsters/models/"
const RIGS := preload("res://assets/production/ai_monsters/models/rigs.gd")
const SPECIALS := preload("res://scripts/monster_skills_3d.gd")
const SPECIAL_TIMING := preload("res://assets/production/ai_monsters/models/special_timing.gd")
const ATTACK_CLIPS := {
	"corrupted_slime": &"Compress", "dead_kobold": &"ChipWall", "the_watcher": &"Fixate",
}
const MOVE_CLIPS := {"wandering_wraith": &"Drift", "crawling_flesh_mass": &"Haul"}
const GAIT_STEP := 1.0 / 24.0
const BASE_MOTIONS := {
	"giant_troll": {"stride": Vector2(0.72, 0.88), "idle": Vector2(0.025, 2.7), "body": Vector3(0.22, -0.17, 0.08), "swing": {"UpperArm.L": -0.59, "Forearm.L": 0.21}},
	"rotten_minotaur": {"stride": Vector2(0.88, 1.14), "idle": Vector2(0.043, 3.6), "body": Vector3(0.28, -0.04, 0.10), "swing": {"Chest": -0.52}},
	"wallbreaker": {"stride": Vector2(0.67, 0.73), "idle": Vector2(0.018, 2.2), "body": Vector3(0.11, 0.14, 0.08), "swing": {"UpperArm.L": -0.66, "Forearm.L": 0.16}},
	"headless_knight": {"stride": Vector2(0.77, 0.76), "idle": Vector2(0.015, 1.9), "body": Vector3(0.09, 0.16, 0.06), "swing": {"UpperArm.R": -0.52, "Forearm.R": -0.14}},
	"lizardman_warlord": {"stride": Vector2(0.93, 0.91), "idle": Vector2(0.029, 2.8), "body": Vector3(0.13, -0.18, 0.09), "swing": {"UpperArm.L": -0.44, "Forearm.L": -0.18}},
	"rift_gargoyle": {"stride": Vector2(0.82, 0.81), "idle": Vector2(0.022, 2.3), "body": Vector3(0.24, 0.05, 0.06), "swing": {"UpperArm.R": -0.37, "UpperArm.L": -0.33}},
	"funeral_bellkeeper": {"stride": Vector2(0.69, 0.69), "idle": Vector2(0.018, 1.8), "body": Vector3(0.12, 0.18, 0.05), "swing": {"Chest": -0.34}},
	"ragged_flesh_golem": {"stride": Vector2(0.62, 0.94), "idle": Vector2(0.031, 2.1), "body": Vector3(0.25, 0.21, 0.08), "swing": {"UpperArm.R": -0.62, "Forearm.R": 0.25}},
	"statue_sentinel": {"stride": Vector2(0.80, 0.80), "idle": Vector2(0.016, 1.7), "body": Vector3(0.12, 0.16, 0.08), "swing": {"UpperArm.R": -0.62, "Forearm.R": -0.20}},
	"sun_shieldbearer": {"stride": Vector2(0.70, 0.70), "idle": Vector2(0.014, 1.6), "body": Vector3(0.10, 0.14, 0.08), "swing": {"UpperArm.R": -0.66, "Forearm.R": -0.18}},
	"light_eye": {"stride": Vector2(0.70, 1.0), "idle": Vector2(0.060, 1.5), "body": Vector3(-0.10, 0.0, -0.06), "swing": {"Chest": 0.16}},
	"masked_priest": {"stride": Vector2(0.70, 1.0), "idle": Vector2(0.035, 1.4), "body": Vector3(0.08, 0.10, 0.05), "swing": {"UpperArm.R": -0.45, "UpperArm.L": -0.30}},
	"lion_executioner": {"stride": Vector2(0.77, 0.80), "idle": Vector2(0.026, 2.0), "body": Vector3(0.16, 0.20, 0.08), "swing": {"UpperArm.R": -0.70, "Forearm.R": -0.18}},
	"sun_colossus": {"stride": Vector2(0.62, 0.72), "idle": Vector2(0.018, 1.3), "body": Vector3(0.18, 0.12, 0.09), "swing": {"UpperArm.R": -0.70, "UpperArm.L": -0.55}},
	"bell_high_priest": {"stride": Vector2(0.60, 0.45), "idle": Vector2(0.022, 1.3), "body": Vector3(0.10, 0.12, 0.05), "swing": {"UpperArm.R": -0.42, "UpperArm.L": -0.30}},
	"crawling_flesh_mass": {"stride": Vector2(0.69, 1.0), "idle": Vector2(0.048, 2.6), "body": Vector3(0.00, 0.04, 0.03), "swing": {"Brachium_Outer.R": -0.31, "Breast": 0.12}},
}

static var _scenes: Dictionary[String, PackedScene] = {}

var display_height: float
var phase_two := false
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
var _outline_materials: Dictionary[StandardMaterial3D, float] = {}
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
var _special: StringName
var _special_time := 0.0
var _special_frames: Array = []
var _special_curve: Array = []
var _special_length := 0.0
var _special_pose_pending := false
var _base_motion: Dictionary
var _swing_bones: Dictionary[int, float] = {}
var _idle_bone := -1
var _idle_phase := 0.0
var _idling := false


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
	model.display_height = float(rig[1]) * WorldCoords3D.ACTOR_SCALE
	model.scale = Vector3.ONE * float(rig[0]) * WorldCoords3D.ACTOR_SCALE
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
	if _strike_clip != &"" or _motion_clip != &"" or _player.has_animation(&"Enrage") or SPECIALS.LOOKS.has(_look):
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
	_base_motion = BASE_MOTIONS.get(_look, {})
	if not _base_motion.is_empty():
		_idle_bone = _remember_bone("Breast" if _look == "crawling_flesh_mass" else "Chest", Vector3.RIGHT)
		for name in _base_motion.swing:
			var bone := _remember_bone(name, Vector3.RIGHT)
			if bone >= 0:
				_swing_bones[bone] = _base_motion.swing[name]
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
		# 숨겨 둔 화염·오라와 투명 표면은 외곽선에서 제외한다.
		var visible_part := instance.is_visible_in_tree()
		var unit_scale := maxf(instance.global_basis.get_scale().length() / sqrt(3.0), 0.001) if visible_part else 0.0
		for surface in instance.get_surface_override_material_count():
			var material := instance.get_active_material(surface) as StandardMaterial3D
			if material == null:
				continue
			var local := material.duplicate() as StandardMaterial3D
			instance.set_surface_override_material(surface, local)
			_materials.append(local)
			_material_colors.append(local.albedo_color)
			if visible_part and local.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and not local.no_depth_test:
				_outline_materials[local] = unit_scale


## 웨이브에만 연결한다. 본체와 장비의 개별 재질을 써서 피격 색과 원본 리소스를 보존한다.
func set_wave_outline(world_width: float) -> void:
	var enabled := world_width > 0.0
	for mat in _outline_materials:
		if enabled:
			mat.stencil_outline_thickness = clampf(world_width / _outline_materials[mat], 0.001, 0.45)
			mat.stencil_color = Color("232027")
		mat.stencil_mode = BaseMaterial3D.STENCIL_MODE_OUTLINE if enabled else BaseMaterial3D.STENCIL_MODE_DISABLED


func set_tint(tint: Color) -> void:
	_tint = tint
	_update_tint()


## 빛나는 부분(눈·균열)의 색만 바꾼다. 몸 재질도 약한 자체 발광을 쓰지만 텍스처가 있어 구분된다.
func set_glow(color: Color) -> void:
	for i in _materials.size():
		if _materials[i].emission_enabled and _materials[i].emission_texture == null:
			_materials[i].albedo_texture = null
			_materials[i].albedo_color = color
			_materials[i].emission = color
			_material_colors[i] = color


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
	if clip == &"ChipWall" and not siege_target:
		clip = &""
	_play_action(clip, interval)
	if _flame != null:
		_flame.show()


func play_enrage(interval: float) -> void:
	if _player.has_animation(&"Enrage"):
		_play_action(&"Enrage", interval)


func _play_action(clip: StringName, interval: float) -> void:
	_clear_motion()
	_clear_idle()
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
	if _base_motion.is_empty() and not _moving and _action_left <= 0.0 and not is_processing() and speed <= 0.1 and climb == 0.0:
		return
	_queued_motion_time += delta
	_queued_speed = speed
	_queued_climb = climb
	set_process(true)


func _process(_delta: float) -> void:
	if _special != &"":
		if _special_pose_pending:
			_sample_special()
			_special_pose_pending = false
		return
	if _queued_motion_time > 0.0:
		update_motion(_queued_motion_time, _queued_speed, _queued_climb)
		_queued_motion_time = 0.0
	if _base_motion.is_empty() and not _moving and _action_left <= 0.0:
		set_process(false)


func begin_special(id: String) -> void:
	_clear_motion()
	_clear_idle()
	if _action_left > 0.0:
		_restore_after_action()
	_action_left = 0.0
	_queued_motion_time = 0.0
	_body.rotation.x = 0.0
	_special = StringName(id)
	_special_frames = SPECIALS.PATTERNS[id][1]
	_special_length = _player.get_animation(_special).length if _player.has_animation(_special) else 0.0
	_special_curve = SPECIAL_TIMING.CLIPS.get(id, [])
	if _special_length > 0.0:
		_set_pose(_special)
	update_special(id, 0.0)


func update_special(id: String, elapsed: float) -> void:
	if _special != StringName(id):
		return
	_special_time = elapsed
	_special_pose_pending = true
	set_process(true)


func _sample_special() -> void:
	if _special_length > 0.0:
		var seconds := minf(_special_time, _special_length)
		for i in range(1, _special_curve.size()):
			var before: Array = _special_curve[i - 1]
			var after: Array = _special_curve[i]
			seconds = lerpf(before[1], after[1], clampf(inverse_lerp(before[0], after[0], _special_time), 0.0, 1.0))
			if _special_time <= float(after[0]):
				break
		_player.seek(clampf(seconds, 0.0, _special_length), true)
	else:
		var contact := float(_special_frames[0])
		var anticipation := smoothstep(0.0, contact, _special_time) * (1.0 - smoothstep(contact, contact + 0.15, _special_time))
		var follow_through := 1.0 - smoothstep(0.0, 0.55, _special_time - contact) if _special_time >= contact else 0.0
		_body.rotation.x = -0.28 * anticipation + 0.42 * follow_through
		_rotate_bone(_strike_bone, -0.72 * anticipation + 0.53 * follow_through)


func end_special() -> void:
	if _special == &"":
		return
	_special = &""
	_special_pose_pending = false
	_body.position = Vector3.ZERO
	_body.rotation.x = 0.0
	_restore_authored_pose()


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
				var body: Vector3 = _base_motion.get("body", Vector3(0.16, 0, 0.11))
				_body.rotation = Vector3(base_pitch + body.x * pulse, body.y * pulse, 0)
				_body.position.z = body.z * pulse
				_apply_swing(pulse)
			return
		_restore_after_action()
		if _flame != null:
			_flame.hide()
	_body.rotation.x = base_pitch
	var pace := maxf(speed, 3.0 if climb > 0.0 else 0.0)
	if pace <= 0.1:
		_clear_motion()
		if _idle_bone >= 0:
			var idle: Vector2 = _base_motion.idle
			_idle_phase = fposmod(_idle_phase + delta * idle.y * (1.3 if phase_two else 1.0), TAU)
			_rotate_bone(_idle_bone, sin(_idle_phase) * idle.x + (0.055 if phase_two else 0.0))
			_idling = true
		return
	_clear_idle()
	_gait_elapsed += delta
	if _moving and _gait_elapsed < GAIT_STEP:
		return
	var stride: Vector2 = _base_motion.get("stride", Vector2.ONE)
	_phase = fposmod(_phase + _gait_elapsed * stride.x * clampf(pace / display_height * 4.2, 2.0, 13.0), TAU)
	_gait_elapsed = 0.0
	if _motion_clip != &"" and _player.has_animation(_motion_clip):
		if not _moving:
			_set_pose(_motion_clip)
		_player.seek(_phase / TAU * _player.get_animation(_motion_clip).length, true)
	else:
		for bone in _gait:
			var gait := _gait[bone]
			_rotate_bone(bone, sin(_phase + gait.x) * gait.y * stride.y)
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
		_apply_swing(0.0)
	_body.position = Vector3.ZERO
	_body.rotation = Vector3.ZERO
	_action = &""


func _apply_swing(pulse: float) -> void:
	if _swing_bones.is_empty():
		_rotate_bone(_strike_bone, -0.5 * pulse)
	else:
		for bone in _swing_bones:
			_rotate_bone(bone, _swing_bones[bone] * pulse)


func _clear_idle() -> void:
	if _idling:
		_rotate_bone(_idle_bone, 0.0)
		_idling = false


func _restore_authored_pose() -> void:
	_set_pose(_pose)
	# Imported single-pose clips can omit constant tracks.
	for bone in _ready_bones.size():
		_skeleton.set_bone_pose(bone, _ready_bones[bone])
