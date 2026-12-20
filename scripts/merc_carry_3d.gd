extends RefCounted

## 달리기는 하체와 골반을 계속 움직인다. 무기를 꺼내는 동안만 상체와 장착점을 덮어쓴다.
## 공격 준비 시간, 타격 신호, 피해 예약은 이 스크립트에서 바꾸지 않는다.
var model: MercModel3D
var skeleton: Skeleton3D
var draw: Animation
var config: Dictionary
var phase := 1.0
var seated := -0.4
var active := false
var approaching := false
var preview := 0.0
var preview_clip: Animation
var shield_rotation := Quaternion.IDENTITY
var _pelvis := -1
var _waist := -1
var _pelvis_ref := Quaternion.IDENTITY
var _waist_position := Vector3.ZERO
var _rotation_tracks := {}
var _position_tracks := {}
var _slots := {}
var _initial := {}
var _slot_rot := {}
var _slot_pos := {}
var _lead_clips := {}
var _actor: MercenaryActor3D
var _active_before := false
var _return_clock := -1.0
var _return_start := 0.0
var _return_duration := 0.0
var _return_end := 0.0
var _lower_tracks := {}
var _lead_positions := {}
var _cover: Node3D
var _pages: AnimationPlayer
var _folding := false
var _guide_r := -1
var _guide_l := -1
var _guide_shoulder := -1
var _guide_palm := Vector3.ZERO
var _guide_axis := Vector3.ZERO
var _root_bone := -1
var _soles := {}

func setup(source: MercModel3D, library: AnimationLibrary) -> void:
	model = source
	skeleton = model._skel
	config = model._rig.transfer
	seated = -float(config.reach) / float(config.draw)
	draw = library.get_animation(&"draw")
	_root_bone = skeleton.find_bone(&"BoneRoot")
	for bone in config.get("soles", {}):
		var index := skeleton.find_bone(bone)
		if index < 0:
			continue
		var points := PackedVector3Array()
		for p in config.soles[bone]:
			points.append(Vector3(p[0], p[1], p[2]))
		_soles[index] = points
	_pelvis = skeleton.find_bone(&"Pelvis")
	_waist = skeleton.find_bone(&"Waist")
	_waist_position = skeleton.get_bone_rest(_waist).origin
	_slots = {"Primary": model.weapon_hand, "Secondary": model.offhand_hand, "Shield": model.shield_hand, "Sheath": model.sheath_back}
	for key in _slots:
		if _slots[key] != null:
			_initial[key] = _slots[key].transform
	for i in draw.get_track_count():
		var path := draw.track_get_path(i)
		var is_pos := draw.track_get_type(i) == Animation.TYPE_POSITION_3D
		if path.get_subname_count() == 0:
			var slot := str(path.get_name(path.get_name_count() - 2))
			if is_pos:
				_slot_pos[slot] = i
			else:
				_slot_rot[slot] = i
			continue
		var bone := skeleton.find_bone(path.get_subname(0))
		if bone < 0:
			continue
		if bone == _pelvis:
			_pelvis_ref = draw.rotation_track_interpolate(i, 0.0)
		elif is_pos:
			_position_tracks[bone] = i
		else:
			_rotation_tracks[bone] = i
	if config.has("guide") and config.get("land_stride", false):
		_guide_r = skeleton.find_bone("R_Hand")
		_guide_l = skeleton.find_bone("L_Hand")
		_guide_shoulder = skeleton.find_bone("L_Clavicle")
		var p: Array = model._rig.palm_l
		_guide_palm = Vector3(p[0], p[1], p[2])
		if model._rig.has("offhand_local"):
			var o: Array = model._rig.offhand_local
			_guide_axis = Vector3(o[0], o[1], o[2])
		else:
			var grip: Vector3 = model.weapon_hand.get_meta("axis_up")
			_guide_axis = -grip * float(model._rig.grip_gap) / model.weapon_hand.basis.y.length()
	_cover = model.weapon_hand.get_node_or_null("Hinge") as Node3D
	if _cover != null:
		var tracks := _cover.find_children("*", "AnimationPlayer", true, false)
		if not tracks.is_empty():
			_pages = tracks[0] as AnimationPlayer
			_pages.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	model._player.mixer_applied.connect(_apply)

# 수납 모델과 펼침 모델 사이에서만 표지 두 장을 왼손 장착점에 맞춰 여닫는다.
func _book(at: float) -> void:
	if _pages == null:
		return
	var playing := at >= 0.0 and at < 1.0
	_cover.visible = playing
	model.weapon_hand.get_child(0).visible = not playing
	if playing:
		var clip: StringName = &"close" if _folding else &"open"
		if _pages.assigned_animation != clip:
			_pages.play(clip, 0.0)
		_pages.seek((1.0 - at if _folding else at) * _pages.get_animation(clip).length, true)

func _restore() -> void:
	_book(1.0)
	for key in _initial:
		if key != "Shield":
			_slots[key].transform = _initial[key]
	for index in _position_tracks:
		skeleton.set_bone_pose_position(index, skeleton.get_bone_rest(index).origin)
	skeleton.set_bone_pose_position(_waist, _waist_position)

func begin_return() -> void:
	var p := model._player
	if active or p.current_animation != model.current_motion or not p.has_animation(model.current_motion):
		return
	preview_clip = p.get_animation(model.current_motion)
	if not preview_clip.has_marker(&"release"):
		return
	_return_start = p.current_animation_position
	_return_end = preview_clip.length if _return_start >= preview_clip.get_marker_time(&"release") - 0.002 else 0.0
	_return_duration = minf(0.148, absf(_return_start - _return_end))
	if _return_duration > 0.02:
		_return_clock = 0.0
		if not _lead_clips.has(preview_clip):
			_lead_clips[preview_clip] = _index(preview_clip)

func take_over() -> void:
	_return_clock = -1.0
	if active or _active_before:
		_restore()
	active = false
	_active_before = false
	phase = 1.0
	preview = 0.0
	approaching = false
	model._draw_left = 0.0
	model._sheath(false)

## 명령 대상과의 거리가 실제로 줄 때만, 사거리 밖에서 손부터 장비에 뻗는다.
func _arrival() -> float:
	if not is_instance_valid(_actor):
		_actor = model.get_parent().get_parent() as MercenaryActor3D
	if _actor == null or not _actor.alive or _actor.merc_data == null:
		return INF
	var target := _actor._target as Node3D if is_instance_valid(_actor._target) else null
	if not is_instance_valid(target):
		target = _actor.get_order_target() as Node3D
	if target == null or target.get("alive") == false:
		return INF
	var delta := target.global_position - _actor.global_position
	delta.y = 0.0
	var gap := delta.length() - _actor._attack_range(target)
	var closing := _actor.velocity.dot(delta.normalized())
	if gap <= 0.0 and closing >= 0.0:
		return 0.0
	if closing < 0.2:
		return INF
	return maxf(0.0, gap / closing)

func _preview_allowed(lead: float) -> bool:
	if not model._rig.get("instant_on_ready", false) or _actor._attack_cd > lead + model._tick_seconds:
		return false
	if not model._rig.has("art_clips"):
		return true
	for skill in ElementSkills3D.unlocked(_actor.merc_data):
		if skill.def.get("kind", "") in ["passive", "trigger"]:
			continue
		if float(_actor._skill_cds.get(skill.id, 0.0)) <= lead and float(skill.def.get("delay", 0.0)) > 0.0:
			return false
	return true

func step(moving: bool, delta: float) -> void:
	var arrival := _arrival() if moving else INF
	var lead := float(config.get("lead", 0.18))
	var early := arrival <= float(config.draw) + float(config.reach) + lead
	approaching = moving and early
	var draw_now := not moving or approaching
	_folding = not draw_now
	preview = 0.0
	if _return_clock >= 0.0:
		_return_clock += delta
		if _return_clock < _return_duration:
			active = true
			_active_before = true
			phase = 1.0
			model._sheath(false)
			return
		_return_clock = -1.0
	if draw_now:
		var required := minf(1.0, 1.0 - maxf(0.0, arrival - lead) / float(config.draw)) if early else seated
		phase = move_toward(phase, 1.0, delta / float(config.draw))
		if early and phase < required:
			phase = minf(required, phase + 1.15 * delta / float(config.draw))
	else:
		phase = move_toward(phase, seated, delta / float(config.stow))
	active = phase > seated and (phase < 1.0 or approaching)
	if approaching and phase >= 1.0 and arrival < lead and _preview_allowed(arrival):
		preview = clampf(1.0 - arrival / lead, 0.0, 0.983)
		preview_clip = model._player.get_animation(model._motions[model._motion_turn % model._motions.size()])
		if not _lead_clips.has(preview_clip):
			_lead_clips[preview_clip] = _index(preview_clip)
	if _active_before and not active:
		_restore()
	_active_before = active
	model._draw_left = 0.0
	model._sheath(phase < 0.0)

func _index(anim: Animation) -> Dictionary:
	var tracks := {}
	var lower := {}
	var positions := {}
	for j in anim.get_track_count():
		var path := anim.track_get_path(j)
		if path.get_subname_count() > 0:
			var b := skeleton.find_bone(path.get_subname(0))
			if b >= 0 and _rotation_tracks.has(b) and anim.track_get_type(j) == Animation.TYPE_ROTATION_3D:
				tracks[b] = j
			elif b >= 0 and _position_tracks.has(b) and anim.track_get_type(j) == Animation.TYPE_POSITION_3D:
				positions[b] = j
			elif b >= 0 and not _position_tracks.has(b) and (b != _root_bone or config.get("land_stride", false)):
				lower[j] = b
		elif path.get_name_count() >= 2 and anim.track_get_type(j) == Animation.TYPE_ROTATION_3D:
			tracks[str(path.get_name(path.get_name_count() - 2))] = j
	_lower_tracks[anim] = lower
	_lead_positions[anim] = positions
	return tracks

## 장착점의 변환은 뼈와 같은 프레임에서 갱신한다. 이동 클립에는 고정되지 않은 팔과 다리만 맡긴다.
## 서로 다른 보폭의 하체를 섞는 중 실제 밑창이 바닥 밑으로 갈 때만 시각 루트를 든다.
## 달리기 중 발이 뜨는 구간과 배우의 물리 좌표는 그대로 둔다.
func _floor_boots() -> void:
	if _root_bone < 0 or _soles.is_empty():
		return
	var low := 0.0
	for bone in _soles:
		var foot := skeleton.get_bone_global_pose(bone)
		var points: PackedVector3Array = _soles[bone]
		var vertical := foot.basis.transposed().y
		for point in points:
			low = minf(low, foot.origin.y + vertical.dot(point))
	if low < -0.000001:
		var pos := skeleton.get_bone_pose_position(_root_bone)
		pos.y -= low
		skeleton.set_bone_pose_position(_root_bone, pos)


# 두 손이 모두 닫힌 뒤 회전 보간 때문에 생긴 작은 틈만 보정한다.
func _support() -> void:
	if _guide_shoulder < 0 or not model.weapon_hand.visible or phase < float(config.guide):
		return
	var grip := skeleton.get_bone_global_pose(_guide_r) * (model.weapon_hand.transform * _guide_axis)
	var palm := skeleton.get_bone_global_pose(_guide_l) * _guide_palm
	var offset := grip - palm
	if offset.length_squared() < 0.0000000001 or offset.length_squared() > 0.0001:
		return
	var parent := skeleton.get_bone_parent(_guide_shoulder)
	var change := skeleton.get_bone_global_pose(parent).basis.inverse() * offset
	skeleton.set_bone_pose_position(_guide_shoulder, skeleton.get_bone_pose_position(_guide_shoulder) + change)


func _reach_rotation(bone: int, base: Quaternion, phase_value: float) -> Quaternion:
	if not config.has("arm_reach") or phase_value >= 0.0:
		return base
	var track: Dictionary = config.arm_reach
	var name := skeleton.get_bone_name(bone)
	if not track.rot.has(name):
		return base
	var times: Array = track.times
	var keys: Array = track.rot[name]
	var at := clampf((phase_value - seated) / -seated, 0.0, 1.0)
	var pose := skeleton.get_bone_pose_rotation(bone)
	var low := 0.0
	for i in times.size():
		var value: Array = keys[i]
		var next := Quaternion(value[0], value[1], value[2], value[3]).normalized()
		var stop: float = times[i]
		if at <= stop:
			var blend := inverse_lerp(low, stop, at)
			return pose.slerp(next, smoothstep(0.0, 1.0, blend) if i == 0 else blend)
		pose = next
		low = stop
	return pose

func _apply() -> void:
	if not model.is_visible_in_tree():
		return
	if not active:
		_support()
		return
	_book(phase)
	var u := maxf(0.0, phase)
	var w := smoothstep(seated, 0.0, phase)
	var align_pelvis: bool = config.get("align_pelvis", false)
	var alignment := skeleton.get_bone_pose_rotation(_pelvis) * _pelvis_ref.inverse() if align_pelvis else Quaternion.IDENTITY
	var lead_tracks: Dictionary = _lead_clips[preview_clip] if preview > 0.0 or _return_clock >= 0.0 else {}
	var moment := preview_clip.get_marker_time(&"release") * preview if preview > 0.0 else 0.0
	if _return_clock >= 0.0:
		moment = lerpf(_return_start, _return_end, _return_clock / _return_duration)
	# 진입 마지막 반걸음에 골반과 발을 같은 공격 자세로 맞춘다. 이동은 계속 배우가 담당한다.
	if (align_pelvis or config.get("land_stride", false)) and preview > 0.49:
		var land := smoothstep(0.49, 1.0, preview)
		alignment = alignment.slerp(Quaternion.IDENTITY, land)
		var lower: Dictionary = _lower_tracks[preview_clip]
		for key in lower:
			var bone: int = lower[key]
			match preview_clip.track_get_type(key):
				Animation.TYPE_POSITION_3D:
					var v := preview_clip.position_track_interpolate(key, moment)
					skeleton.set_bone_pose_position(bone, skeleton.get_bone_pose_position(bone).lerp(v, land))
				Animation.TYPE_ROTATION_3D:
					var q := preview_clip.rotation_track_interpolate(key, moment)
					skeleton.set_bone_pose_rotation(bone, skeleton.get_bone_pose_rotation(bone).slerp(q, land))
	if align_pelvis:
		_floor_boots()
		var p := skeleton.get_bone_rest(_pelvis).origin
		var v := p + alignment * (_waist_position - p)
		skeleton.set_bone_pose_position(_waist, _waist_position.lerp(v, w))
	for bone in _rotation_tracks:
		var q := draw.rotation_track_interpolate(_rotation_tracks[bone], u)
		if lead_tracks.has(bone):
			q = preview_clip.rotation_track_interpolate(lead_tracks[bone], moment)
		if bone == _waist:
			q = alignment * q
		if w < 1.0:
			q = skeleton.get_bone_pose_rotation(bone).slerp(q, w)
			q = _reach_rotation(bone, q, phase)
		skeleton.set_bone_pose_rotation(bone, q.normalized())
	for bone in _position_tracks:
		var v := draw.position_track_interpolate(_position_tracks[bone], u)
		if not lead_tracks.is_empty() and _lead_positions[preview_clip].has(bone):
			v = preview_clip.position_track_interpolate(_lead_positions[preview_clip][bone], moment)
		if w < 1.0:
			v = skeleton.get_bone_rest(bone).origin.lerp(v, w)
		skeleton.set_bone_pose_position(bone, v)
	if phase < 0.0:
		var lift := sin(PI * w)
		if config.has("tuck"):
			var neck := skeleton.find_bone("NeckTwist01")
			var base := skeleton.get_bone_global_pose(skeleton.get_bone_parent(neck)).basis.orthonormalized()
			var pitch := Quaternion(base.transposed() * Vector3.BACK, deg_to_rad(float(config.tuck)) * lift)
			skeleton.set_bone_pose_rotation(neck, pitch * skeleton.get_bone_pose_rotation(neck))

		for side in ["L", "R"]:
			var angle := deg_to_rad(float(config.get("lift_left" if side == "L" else "lift_right", 0.0)))
			if absf(angle) < 0.0001:
				continue
			var shoulder := skeleton.find_bone(side + "_Upperarm")
			var frame := skeleton.get_bone_global_pose(skeleton.get_bone_parent(shoulder)).basis.orthonormalized()
			var axis := frame.transposed() * Vector3.RIGHT
			skeleton.set_bone_pose_rotation(shoulder, Quaternion(axis, angle * lift) * skeleton.get_bone_pose_rotation(shoulder))
		if _slots.Sheath != null:
			_slots.Sheath.transform = _initial.Sheath
		return
	for key in _slot_rot:
		var q := draw.rotation_track_interpolate(_slot_rot[key], u)
		if lead_tracks.has(key):
			q = preview_clip.rotation_track_interpolate(lead_tracks[key], moment)
		if key == "Shield":
			shield_rotation = q
		elif _slots[key] != null:
			var base: Transform3D = _initial[key]
			_slots[key].basis = Basis(q).scaled(base.basis.get_scale())
	for key in _slot_pos:
		if key != "Shield" and _slots[key] != null:
			var v := draw.position_track_interpolate(_slot_pos[key], u)
			if key == "Primary" and model._rig.get("staff", false) and model._rig.has("source_set"):
				# 이동 중 긴 지팡이는 자루를 따라 손 안에서 미끄러진다. 키 사이에도 손바닥 중심을 통과시킨다.
				var grip: Vector3 = _initial.Primary.origin
				var axis: Vector3 = _slots.Primary.basis.y.normalized()
				v = grip + axis * axis.dot(v - grip)
			elif key == "Primary" and model._rig.has("handle_local"):
				var local: Array = model._rig.handle_local
				var contact := Vector3(local[0], local[1], local[2])
				var seat: Transform3D = _initial.Primary
				v = seat * contact - _slots.Primary.basis * contact
			_slots[key].position = v
	_support()
	if _slots.Sheath != null:
		_slots.Sheath.get_parent().on_skeleton_update()
	if model.shield_hand != null and model.shield_hand.visible:
		# 미리 수직 보정을 계산해 등에서 빠지는 첫 화면에도 현재 손의 변환을 쓴다.
		skeleton.force_update_all_bone_transforms()
		model._upright()

func shield_basis(upright: Basis) -> Basis:
	if not active or phase >= 1.0 or phase < 0.0 or not _slot_rot.has("Shield"):
		return upright
	var hand := skeleton.get_bone_global_pose(skeleton.find_bone(&"L_Hand"))
	var turn := (skeleton.global_basis * hand.basis).orthonormalized() * Basis(shield_rotation)
	return turn.slerp(upright, smoothstep(0.74, 1.0, phase))
