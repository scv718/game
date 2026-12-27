extends "res://scripts/merc_carry_3d.gd"

## 네브의 양손 발도와 취소 자세만 보정한다. 피해 시점은 본편의 release 표식을 따른다.
var posed_phase := 1.0
var posed_peek := 0.0
var posed_return := -1.0
var _last_pose: Animation
var _last_time := -1.0
var _had_preview := false
var _compact := 1.0
var _sprint := false
var _hip := -1
var _neutral := Basis.IDENTITY
var _hip_tracks := {}
var _linger := 0.0
var _reach_origin := {}
var _old_seated := false
var _short_span := 0
var _short_index := 0
var _short_position := 0.0

func take_over() -> void:
	super.take_over()
	_compact = 1.0
	_sprint = false
	_last_time = -1.0
	_last_pose = null
	_had_preview = false
	_reach_origin.clear()
	_old_seated = false
	_short_span = 0
	_short_position = 0.0

func _rewind(clip: Animation, clock: float) -> void:
	preview_clip = clip
	_return_start = clampf(clock, 0.0, clip.length)
	var contact := clip.get_marker_time(&"release")
	var spent := _return_start >= contact - 0.001
	_return_end = clip.length if spent else 0.0
	var range_seconds := absf(_return_end - _return_start)
	if range_seconds < 0.016:
		return
	var returning: Dictionary = config.get("recover", {})
	var base_seconds := float(returning.get("after" if spent else "before", 0.29))
	_return_duration = clampf(range_seconds * 0.88, 0.070, base_seconds)
	_return_clock = 0.0
	if not _lead_clips.has(clip):
		_lead_clips[clip] = _index(clip)

func begin_return() -> void:
	if active or _return_clock >= 0.0:
		return
	if _last_pose != null and _last_time > 0.0:
		_rewind(_last_pose, _last_time)
	else:
		super.begin_return()

func step(moving: bool, delta: float) -> void:
	# A cancelled windup clears _attack_left before the walking branch. Preserve the visible wrist path.
	if _return_clock < 0.0 and _last_pose != null and _last_time > 0.0:
		if (moving and not active) or (_had_preview and (not moving or not is_finite(_arrival()))):
			_rewind(_last_pose, _last_time)
		elif not moving and not active and _last_time < _last_pose.get_marker_time(&"release") - 0.001:
			_rewind(_last_pose, _last_time)
	_last_pose = null
	_last_time = -1.0
	_had_preview = false
	var arrival := _arrival() if moving else INF
	var lead := float(config.get("lead", 0.18))
	var left := (1.0 - phase) * float(config.draw) + lead
	if not moving or not is_finite(arrival):
		_short_span = 0
		_sprint = false
		_compact = 1.0
	elif not _sprint and phase < 0.995 and arrival < left - 0.09 and _preview_allowed(arrival):
		# A late target order may leave just a few movement frames. Use the remaining distance proportionally.
		_sprint = true
		_compact = clampf(arrival / left,0.022,1.0)
		var available := _movement_beats(arrival,delta)
		if available <= int(config.get("quick_draw_ticks",0)) and phase <= seated+0.001:
			_short_span = available+1
			_short_index = 0
			_short_position = seated
	if moving:
		_linger = 0.18
	else:
		_linger = maxf(_linger - delta,0.0)
	if config.has("direct_reach"):
		if phase <= seated + 0.0001 and not moving and _old_seated:
			_reach_origin.clear()
			for j in _rotation_tracks:
				_reach_origin[j]=skeleton.get_bone_pose_rotation(j)
		elif moving or phase>=0.0:
			_reach_origin.clear()
		_old_seated=phase<=seated+0.0001
	super.step(moving, delta)
	if approaching and _sprint and _return_clock < 0.0 and _short_span > 0 and _preview_allowed(arrival):
		_quick_draw(arrival,delta)
		return
	if approaching and _sprint and _return_clock < 0.0:
		var remaining := maxf(0.0,arrival-delta*0.85)/_compact
		phase = maxf(phase, minf(1.0, 1.0 - (remaining - lead)/float(config.draw)))
		active = true
		model._sheath(phase < 0.0)
		if phase >= 1.0 and _preview_allowed(arrival):
			preview = clampf(1.0 - remaining / lead,0.0,0.986)
			preview_clip = model._player.get_animation(model._motions[model._motion_turn % model._motions.size()])
			if not _lead_clips.has(preview_clip):
				_lead_clips[preview_clip] = _index(preview_clip)
	if preview > 0.0:
		preview = minf(0.992, preview + 0.35 * preview * preview * (1.0-preview))
		if _sprint:
			preview = lerpf(preview, 1.0 - pow(1.0-preview,1.68), 1.0 - smoothstep(0.19,0.55,_compact))
	# A physics step can request a draw a frame before its pose is evaluated.
	# The rendered sockets must follow the last evaluated wrists on that frame.
	if active:
		model._sheath(posed_phase < 0.0)

func _movement_beats(arrival: float,delta: float) -> int:
	var ticks := arrival/maxf(delta,0.0001)
	# Near the boundary, a small positive remainder can still cost an extra closing step.
	return maxi(1,ceili(ticks-0.00001) if ticks<5.0 else roundi(ticks))

func _quick_draw(arrival: float,delta: float) -> void:
	# Compress a late order along the two actual blade arcs. Always visit the belt before switching sockets.
	var left := _movement_beats(arrival,delta)
	_short_index = mini(_short_index+1,_short_span-1)
	var elapsed := clampi(_short_span-left,_short_index,_short_span-1)
	var grasp := clampi(roundi(_short_span*0.275),1,_short_span-1)
	var at := 0.0
	if elapsed <= grasp:
		at = lerpf(seated,0.0,float(elapsed)/grasp)
	else:
		var p := float(elapsed-grasp)/float(_short_span-grasp)
		var marks: Array = config.quick_draw
		match _short_span-grasp:
			2: marks=[0.0,0.482,2.0]
			3: marks=[0.0,0.248,0.822,2.0]
			4: marks=[0.0,0.194,0.47,1.85,2.0]
			5: marks=[0.0,0.181,0.336,0.84,1.878,2.0]
			6: marks=[0.0,0.171,0.30,0.68,1.81,1.91,2.0]
			7: marks=[0.0,0.168,0.273,0.51,1.09,1.808,1.902,2.0]
		var index := p*float(marks.size()-1)
		var ix := mini(floori(index),marks.size()-2)
		at=lerpf(float(marks[ix]),float(marks[ix+1]),index-ix)
	_short_position=maxf(_short_position,at)
	phase=minf(1.0,_short_position)
	active=true
	preview=maxf(0.0,_short_position-1.0)
	if preview > 0.0:
		preview_clip = model._player.get_animation(model._motions[model._motion_turn % model._motions.size()])
		if not _lead_clips.has(preview_clip):
			_lead_clips[preview_clip]=_index(preview_clip)
	# Evaluate the grip before showing the held weapons. Playback time remains untouched.
	model._player.advance(0.0)
	if _short_span==2 and phase==0.0:
		# A single drawable frame before contact. Keep one moving silhouette between hip and strike.
		phase = float(config.get("single_beat",0.47))
		model._player.advance(0.0)

func _reach_rotation(bone: int, base: Quaternion, phase_value: float) -> Quaternion:
	if phase_value >= 0.0 or not config.has("blend_reach"):
		return super._reach_rotation(bone,base,phase_value)
	# Follow the shoulder already in motion until the hands clear the guard.
	var progress := clampf((phase_value-seated)/(-seated),0.0,1.0)
	var target := maxf(progress,float(config.get("direct_reach",0.0)))
	var curve := super._reach_rotation(bone,base,lerpf(seated,0.0,target))
	var amount := smoothstep(0.0,float(config.blend_reach),progress)
	var source: Quaternion = _reach_origin.get(bone,skeleton.get_bone_pose_rotation(bone))
	return source.slerp(curve,amount).normalized()

func _avoid_guard() -> void:
	if not active or phase >= 0.0 or not config.has("guard_clear"):
		return
	var u := clampf((phase-seated)/(-seated),0.0,1.0)
	# The raised tine on the right passes the index finger halfway through the reach.
	# Move that arm only around the guard. Both forearms follow the original gait at either boundary.
	var rise := smoothstep(0.08,0.26,u) * (1.0-smoothstep(0.41,0.66,u))
	if rise < 0.0001:
		return
	var shoulder := skeleton.find_bone(&"R_Upperarm")
	var body := skeleton.get_bone_global_pose(_waist).basis
	var parent := skeleton.get_bone_global_pose(skeleton.get_bone_parent(shoulder)).basis
	var outside := (parent.transposed()*body.x).normalized()
	var roll := Quaternion(outside,-deg_to_rad(float(config.guard_clear))*rise)
	skeleton.set_bone_pose_rotation(shoulder,(roll*skeleton.get_bone_pose_rotation(shoulder)).normalized())

func _align_upper() -> void:
	if not config.has("hip_reference") or not active:
		return
	if _hip < 0:
		_hip = skeleton.find_bone(&"Hip")
		var r: Array = config.hip_reference
		_neutral = Basis(Quaternion(r[0],r[1],r[2],r[3]).normalized())
	var target := _neutral
	if preview > 0.0 or _return_clock >= 0.0:
		if not _hip_tracks.has(preview_clip):
			for idx in preview_clip.get_track_count():
				var path := preview_clip.track_get_path(idx)
				if path.get_subname_count() > 0 and path.get_subname(0) == &"Hip" and preview_clip.track_get_type(idx) == Animation.TYPE_ROTATION_3D:
					_hip_tracks[preview_clip] = idx
					break
		if _hip_tracks.has(preview_clip):
			var moment := preview_clip.get_marker_time(&"release")*preview
			if _return_clock >= 0.0:
				moment = lerpf(_return_start,_return_end,_return_clock/_return_duration)
			var rotation := preview_clip.rotation_track_interpolate(_hip_tracks[preview_clip],moment)
			target = skeleton.get_bone_global_pose(skeleton.get_bone_parent(_hip)).basis * Basis(rotation)
	var pelvis := skeleton.get_bone_global_pose(_hip).basis.orthonormalized()
	var offset := (pelvis.transposed()*target).orthonormalized().get_rotation_quaternion()
	var correction := Quaternion.IDENTITY.slerp(offset,smoothstep(seated,0.0,phase))
	skeleton.set_bone_pose_rotation(_waist, (correction*skeleton.get_bone_pose_rotation(_waist)).normalized())
	skeleton.set_bone_pose_position(_waist, correction*_waist_position)

func _apply() -> void:
	var raw_clock := _return_clock
	if raw_clock >= 0.0:
		var u := clampf(raw_clock / maxf(_return_duration, 0.001), 0.0, 1.0)
		_return_clock = _return_duration * lerpf(u, smoothstep(0.0,1.0,u), 0.62)
	if active:
		model._sheath(phase < 0.0)
	super._apply()
	_avoid_guard()
	_align_upper()
	if active or _linger > 0.0:
		_floor_boots()
	_return_clock = raw_clock
	posed_phase = phase
	posed_peek = preview
	posed_return = raw_clock
	var p := model._player
	if not active and p.current_animation == model.current_motion and p.has_animation(p.current_animation):
		var current := p.get_animation(p.current_animation)
		if current.has_marker(&"release"):
			_last_pose = current
			_last_time = p.current_animation_position
	elif preview > 0.0 and preview_clip != null:
		_last_pose = preview_clip
		_last_time = preview * preview_clip.get_marker_time(&"release")
		_had_preview = true
