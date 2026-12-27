extends "res://scripts/merc_carry_3d.gd"

## Only the test rig installs this adapter. Never send a combat event or alter a timer.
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
var _prop_support := PackedVector3Array()
var _model_origin := Vector3.ZERO
var depth_offset := Vector3.ZERO
var source_floor := 0.0
var source_gear := 0.0
var plant_offset := Vector3.ZERO
var _walk_time := 0.0
var _landing := 0.0
var _last_plant := Vector3.ZERO
var _hair_head := -1
var _hair_offsets := {}
var _fabric := {}

func _floor_setup() -> void:
	_model_origin = model._model.position
	RenderingServer.frame_pre_draw.connect(_visible_floor)
	model.tree_exiting.connect(_release_floor,CONNECT_ONE_SHOT)
	for p in config.get("prop_support", []):
		_prop_support.append(Vector3(p[0],p[1],p[2]))
	for tag in config.get("cloth_support",{}):
		var index := skeleton.find_bone(tag)
		if index < 0:
			continue
		var points := PackedVector3Array()
		for p in config.cloth_support[tag]:
			points.append(Vector3(p[0],p[1],p[2]))
		_fabric[index] = points
	_hair_head = skeleton.find_bone("Head")
	if _hair_head < 0:
		return
	var rest := skeleton.get_bone_global_rest(_hair_head).affine_inverse()
	for tag in ["Braid_L_01","Fall_01","Braid_R_01"]:
		var bone := skeleton.find_bone(tag)
		if bone >= 0:
			_hair_offsets[bone] = rest * skeleton.get_bone_global_rest(bone).origin

func _release_floor() -> void:
	if RenderingServer.frame_pre_draw.is_connected(_visible_floor):
		RenderingServer.frame_pre_draw.disconnect(_visible_floor)

func _visible_floor() -> void:
	if is_instance_valid(model) and model.is_visible_in_tree():
		_protect_depth()
	else:
		if not is_instance_valid(model):
			_release_floor()

func _restore() -> void:
	super._restore()
	# The carry base resets animated translations once more after the last sample.
	_seat_hair(true)

func _seat_hair(final_pose: bool = false) -> void:
	# Upper-body rotations blend from the live stride, but the three strands are
	# parented to the rib cage. Their anchors must follow the evaluated head.
	if _hair_offsets.is_empty() or (not final_pose and (not active or phase >= 0.0)):
		return
	var head := skeleton.get_bone_global_pose(_hair_head)
	for bone in _hair_offsets:
		var parent := skeleton.get_bone_parent(bone)
		var local := skeleton.get_bone_global_pose(parent).affine_inverse() * head
		skeleton.set_bone_pose_position(bone,local * (_hair_offsets[bone] as Vector3))

func _low(transform: Transform3D, hull: PackedVector3Array) -> float:
	var axis := transform.basis.transposed().y
	var value := INF
	for p in hull:
		value = minf(value,axis.dot(p))
	return value+transform.origin.y

func _plant_curve(key: float) -> float:
	# Contact is on keys 2–9 and 26–33 of the 48 intervals. Return between steps.
	var t := fposmod(key + 6.5, 24.0) - 12.0
	if absf(t) <= 3.65:
		return t
	var s := (absf(t)-3.65)/8.35
	return signf(t)*(3.65*(1.0-s*s*(3.0-2.0*s)) + 8.35*s*(1.0-s))

func _stance_offset(camera: Camera3D) -> Vector3:
	var p := model._player
	if not config.has("stride_world"):
		return Vector3.ZERO
	if p.current_animation != model._run or _walk_time <= 0.0:
		return _last_plant * smoothstep(0.0,0.12,_landing)
	var at := p.current_animation_position * 48.0 / maxf(p.current_animation_length,0.001)
	var projected := camera.global_basis.y
	var direction := -camera.global_basis.z.slide(Vector3.UP).normalized()
	var denominator := direction.dot(projected)
	if absf(denominator) < 0.1:
		return Vector3.ZERO
	var face := model.global_basis.x.normalized()
	var upright := Basis(camera.global_basis.x, MercModel3D.TILT) * face
	var leg := (face - upright).dot(projected) / denominator
	var strength := smoothstep(0.0,0.12,_walk_time) * (1.0-smoothstep(0.2,0.78,preview))
	_last_plant = direction * (leg*float(config.stride_world)*_plant_curve(at)*strength/48.0)
	return _last_plant

func _protect_depth() -> void:
	# MercModel3D leans the entire skin 30 degrees toward the camera. Solve depth
	# separately in the orthographic null direction, keeping every screen coordinate
	# and the actor's navigation and damage position unchanged.
	if _prop_support.is_empty():
		return
	var camera := model.get_viewport().get_camera_3d()
	if camera == null or camera.projection != Camera3D.PROJECTION_ORTHOGONAL:
		return
	var ray := camera.global_basis.z.normalized()
	if ray.y <= 0.1:
		return
	model._model.position = _model_origin
	model._upright()
	var base := (model.get_parent() as Node3D).global_position.y
	var floor_y := INF
	var transform := skeleton.global_transform
	for index in _soles:
		var bone := transform*skeleton.get_bone_global_pose(index)
		floor_y=minf(floor_y, _low(bone,_soles[index]))
	for index in _fabric:
		var bone := transform*skeleton.get_bone_global_pose(index)
		floor_y=minf(floor_y, _low(bone,_fabric[index]))
	var anchor := model.weapon_hand if model.weapon_hand.visible else model.weapon_back
	if anchor == null:
		return
	var mesh := anchor.get_child(0) as Node3D
	var gear_y := _low(mesh.global_transform, _prop_support)
	source_floor = floor_y - base
	source_gear = gear_y - base
	var low_y := minf(source_floor,source_gear)
	depth_offset = ray * (maxf(0.0,0.00055-low_y)/ray.y)
	plant_offset = _stance_offset(camera)
	model._model.position = _model_origin + model.global_basis.inverse()*(depth_offset+plant_offset)

func _compact_progress(at: float, track: String) -> float:
	if not config.has(track):
		return at
	var values: Array = config[track]
	var cursor := clampf(at, 0.0, 1.0) * (values.size() - 1)
	var i := mini(int(cursor), values.size() - 2)
	var even := lerpf(values[i], values[i + 1], cursor - i)
	return lerpf(even, at, smoothstep(0.17, 0.67, _compact))

func _reach_rotation(bone: int, base: Quaternion, at: float) -> Quaternion:
	var reach := super._reach_rotation(bone, base, at)
	if at >= 0.0 or not config.has("arm_reach"):
		return reach
	var fraction := inverse_lerp(seated, 0.0, at)
	var live := skeleton.get_bone_pose_rotation(bone)
	return live.slerp(reach, smoothstep(0.0, 0.57, fraction))

func take_over() -> void:
	super.take_over()
	_walk_time = 0.0
	_landing = 0.0
	_last_plant = Vector3.ZERO
	_compact = 1.0
	_sprint = false
	_last_time = -1.0
	_last_pose = null
	_had_preview = false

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
		_sprint = false
		_compact = 1.0
	elif not _sprint and phase < 0.995 and arrival < left - 0.09 and _preview_allowed(arrival):
		# A late target order may leave just a few movement frames. Use the remaining distance proportionally.
		_sprint = true
		_compact = clampf(arrival / left,0.022,1.0)
	if moving:
		_walk_time += delta
		_landing = 0.12
	else:
		_walk_time = 0.0
		_landing = maxf(_landing - delta,0.0)
	super.step(moving, delta)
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
			preview = _compact_progress(preview, "compact_lead")
	# A physics step can request a draw a frame before its pose is evaluated.
	# The rendered sockets must follow the last evaluated wrists on that frame.
	if active:
		model._sheath(posed_phase < 0.0)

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

func needle_blend(at: float, anticipate: float, returning: float) -> float:
	if not config.get("needle_clearance",false) or at <= seated:
		return 0.
	var walking := model._player.current_animation == model._run
	if at >= .99999 and not walking and returning < 0.:
		return 0.
	var value := smoothstep(-.458,-.065,at)*(1.-smoothstep(.58,1.,anticipate))
	return value if walking else value*(1.-smoothstep(.64,1.,at))

func compact_weight() -> float:
	return 1.-smoothstep(.17,.67,_compact) if _sprint else 0.

func rear_sweep(at: float) -> float:
	# The lower end crosses the outside of the skirt before the grip reaches the shoulder.
	# The same arc runs backwards on draw. Both endpoint sockets stay fixed.
	return smoothstep(.115,.255,at)*(1.-smoothstep(.376,.525,at))

func _turn_global(index: int, turn: Basis) -> void:
	var parent := skeleton.get_bone_global_pose(skeleton.get_bone_parent(index)).basis.orthonormalized()
	var local := (parent.transposed()*turn*parent).orthonormalized().get_rotation_quaternion()
	skeleton.set_bone_pose_rotation(index,(local*skeleton.get_bone_pose_rotation(index)).normalized())

func _needle_reach() -> void:
	# In a jog the leading thigh swings past the heel of the shaft. Move the arm out, then
	# counter-rotate at the wrist. The guard, grip and cast marker remain authored values.
	var blend := needle_blend(phase,preview,_return_clock)
	var skirt := blend*rear_sweep(phase)
	if skirt > .000001:
		_turn_global(skeleton.find_bone("R_Hand"), Basis(Vector3.BACK,deg_to_rad(-11.5*skirt))*Basis(Vector3.RIGHT,deg_to_rad(-5.*skirt)))
	var t := blend*smoothstep(.70,.97,phase)
	if t <= .000001:
		return
	var sweep := deg_to_rad((21.+2.*compact_weight())*t)
	var pitch := deg_to_rad((-5.-compact_weight())*t)
	_turn_global(skeleton.find_bone("R_Upperarm"), Basis(Vector3.UP,-sweep))
	_turn_global(skeleton.find_bone("R_Hand"), Basis(Vector3.RIGHT,pitch)*Basis(Vector3.UP,sweep))

func _apply() -> void:
	var raw_clock := _return_clock
	var raw_phase := phase
	if _sprint and phase > seated and phase < 0.0:
		# In a very short reach, start the hand earlier without shifting pickup or release.
		var u := inverse_lerp(seated,0.0,phase)
		var lead_hand := 0.038 if model._rig.get("staff",false) else 0.118
		u += lead_hand*sin(PI*u)*(1.0-smoothstep(0.17,0.67,_compact))
		phase = lerpf(seated,0.0,u)
	if _sprint and phase > 0.0 and phase < 1.0:
		phase = _compact_progress(phase, "compact_draw")
	if raw_clock >= 0.0:
		var u := clampf(raw_clock / maxf(_return_duration, 0.001), 0.0, 1.0)
		_return_clock = _return_duration * lerpf(u, smoothstep(0.0,1.0,u), 0.62)
	if active:
		model._sheath(phase < 0.0)
	super._apply()
	_align_upper()
	_seat_hair()
	if config.get("needle_clearance",false):
		_needle_reach()
	if active and phase >= 0.0 and model._rig.get("staff",false):
		var palm: Vector3 = _initial.Primary.origin
		var axis: Vector3 = model.weapon_hand.basis.y.normalized()
		model.weapon_hand.position = palm + axis * axis.dot(model.weapon_hand.position-palm)
	# Cross-fading guard into a stationary wind-up can lower the trailing boot as well.
	_floor_boots()
	_protect_depth()
	_return_clock = raw_clock
	posed_phase = phase
	phase = raw_phase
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

static func attach(actor_model: MercModel3D, behavior: Script) -> void:
	var prior = actor_model._carry
	if prior == null:
		return
	actor_model._player.mixer_applied.disconnect(prior._apply)
	var lib := AnimationLibrary.new()
	lib.add_animation(&"draw", prior.draw)
	var refined = behavior.new()
	actor_model._carry = refined
	refined.setup(actor_model, lib)
	refined._floor_setup()
