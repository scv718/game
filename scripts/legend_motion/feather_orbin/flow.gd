extends "res://scripts/legend_carry_3d.gd"
const Gear=preload("res://scripts/legend_motion/feather_orbin/gear.gd")
var gear: Gear
var _hold_map:Dictionary={}
var _stride_foot:=-1
var _settling:=false

func setup(source:MercModel3D,library:AnimationLibrary) -> void:
	super.setup(source,library)
	_stride_foot=skeleton.find_bone(&"R_Foot")

func _rewind(clip:Animation,clock:float) -> void:
	# A mixer can cross the firing mark one tick before the cancelled order is removed.
	# Only the projectile's actual ownership transfer means that an arrow was fired.
	if gear!=null and not gear._empty and clip.has_marker(&"release"):
		clock=minf(clock,clip.get_marker_time(&"release")-.0011)
	super._rewind(clip,clock)

func _hold_at_string(clip:Animation,at:float) -> void:
	if not _hold_map.has(clip):
		var tracks:Dictionary={}
		for i in clip.get_track_count():
			var path:=clip.track_get_path(i)
			if not path.get_subname_count(): continue
			var bone:=skeleton.find_bone(path.get_subname(0))
			if bone>=0: tracks[i]=bone
		_hold_map[clip]=tracks
	var keys:Dictionary=_hold_map[clip]
	for i in keys:
		match clip.track_get_type(i):
			Animation.TYPE_POSITION_3D:
				skeleton.set_bone_pose_position(keys[i],clip.position_track_interpolate(i,at))
			Animation.TYPE_ROTATION_3D:
				skeleton.set_bone_pose_rotation(keys[i],clip.rotation_track_interpolate(i,at))

var _resume_from:=-1.0
var _resume_span:=0.0

func take_over() -> void:
	_resume_from=-1.0
	super.take_over()

func step(moving:bool,delta:float) -> void:
	# A reissued order can catch the same arrow on its way back to the case.
	# Reverse at that hand pose. Do not re-draw the bow or allocate a second shaft.
	# The carry clip has ordinary jogging arms. If an archer arrives with the bow
	# already down in the hand, its arm must not bleed back in while the legs settle.
	if moving:
		_settling=false
	elif active and approaching and phase>=.999 and preview<=.00001 and _return_clock<0.:
		_settling=true
	var arrival:=_arrival() if moving else INF
	var resume:=moving and is_finite(arrival) and arrival<=float(config.lead) and _preview_allowed(arrival)
	if not resume:
		_resume_from=-1.
	elif _return_clock>=0. and _return_start>_return_end and gear!=null and not gear._empty and preview_clip!=null:
		var release:=preview_clip.get_marker_time(&"release")
		_resume_from=clampf(gear.ref_time/release,0.,.985)
		_resume_span=maxf(delta,arrival)
		_return_clock=-1.
		_last_pose=null
		_had_preview=false
		phase=1.
	super.step(moving,delta)
	if _resume_from>=0. and resume and _return_clock<0. and preview_clip!=null:
		var amount:=clampf(1.-maxf(arrival-.45*delta,0.)/_resume_span,0.,1.)
		preview=lerpf(_resume_from,.992,lerpf(amount,smoothstep(0.,1.,amount),.5))
		phase=1.
		active=true
		model._sheath(false)

func _align_upper() -> void:
	super._align_upper()
	if not active or _hip<0:
		return
	# The planted archer stands obliquely. While closing or turning away, leave the
	# lower limb of the bow on the outside of the leading boot until the last step.
	var pelvis:=skeleton.get_bone_global_pose(_hip).basis.orthonormalized()
	var deviation:=wrapf(atan2(-pelvis.x.z,pelvis.x.x)-atan2(-_neutral.x.z,_neutral.x.x),-PI,PI)
	var bias:=clampf(deviation,0.,deg_to_rad(34.))*smoothstep(seated,0.,phase)
	if bias<=.00001:
		return
	var q:=Quaternion((pelvis.transposed()*Vector3.UP).normalized(),bias)
	skeleton.set_bone_pose_rotation(_waist,(q*skeleton.get_bone_pose_rotation(_waist)).normalized())
	skeleton.set_bone_pose_position(_waist,q*skeleton.get_bone_pose_position(_waist))

	_clear_stride(deviation)

func _clear_stride(deviation:float) -> void:
	# Open the left elbow only under the closing step. At the string the original grip is restored.
	if phase<.52 or gear==null:
		return
	var pulling:=preview
	if _return_clock>=0.:
		pulling=lerpf(_return_start,_return_end,_return_clock/maxf(.001,_return_duration))/preview_clip.get_marker_time(&"release")
	var exposure:=smoothstep(.52,.91,phase)*(1.-smoothstep(.415,.62,pulling))
	var opening:=smoothstep(.004,.31,deviation)
	if exposure>.0001:
		var shoulder:=skeleton.find_bone(&"L_Upperarm")
		var parent:=skeleton.get_bone_global_pose(skeleton.get_bone_parent(shoulder)).basis.orthonormalized()
		var lift:=deg_to_rad(11.)*exposure*opening
		var sweep:=deg_to_rad(5.)*exposure*(1.-smoothstep(.12,.29,deviation))
		if _settling and phase>=.999:
			# As the planted boot turns out, arc the lower limb past its toe.
			var cross:=smoothstep(.005,.15,deviation)*(1.-smoothstep(.28,.485,deviation))
			lift+=deg_to_rad(6.)*cross
			sweep*=smoothstep(.005,.12,deviation)
		var outward:=Quaternion((parent.transposed()*Vector3.RIGHT).normalized(),lift)
		var reach:=Quaternion((parent.transposed()*Vector3.BACK).normalized(),sweep)
		skeleton.set_bone_pose_rotation(shoulder,(reach*outward*skeleton.get_bone_pose_rotation(shoulder)).normalized())
	# The string stays seated. Bring both hands up as a unit when the knee passes beneath them.
	var raise:=smoothstep(.363,.497,pulling)*(1.-smoothstep(1.10,1.30,pulling))
	if raise>.00001:
		var frame:=skeleton.get_bone_global_pose(_hip).basis.orthonormalized()
		var angle:=deg_to_rad(17.8)*raise*opening
		var arc:=Quaternion((frame.transposed()*Vector3.BACK).normalized(),angle)
		var forward:=skeleton.get_bone_global_pose(_stride_foot).origin.x
		var roll:=deg_to_rad(-9.)*raise*opening*smoothstep(.04,.132,forward)
		var sway:=Quaternion((frame.transposed()*Vector3.RIGHT).normalized(),roll)
		skeleton.set_bone_pose_rotation(_waist,(sway*arc*skeleton.get_bone_pose_rotation(_waist)).normalized())

func _landing() -> void:
	# The upper action starts before the last step. Keep the ordinary jog under the arrow pickup.
	if not active or preview<=.806 or preview_clip==null or not _lower_tracks.has(preview_clip):
		return
	var land:=smoothstep(.806,.998,preview)
	var moment:=preview_clip.get_marker_time(&"release")*preview
	var lower:Dictionary=_lower_tracks[preview_clip]
	for key in lower:
		var b:int=lower[key]
		match preview_clip.track_get_type(key):
			Animation.TYPE_POSITION_3D:
				var v:=preview_clip.position_track_interpolate(key,moment)
				skeleton.set_bone_pose_position(b,skeleton.get_bone_pose_position(b).lerp(v,land))
			Animation.TYPE_ROTATION_3D:
				var q:=preview_clip.rotation_track_interpolate(key,moment)
				skeleton.set_bone_pose_rotation(b,skeleton.get_bone_pose_rotation(b).slerp(q,land).normalized())

func _settle_upper() -> void:
	if not _settling or active or phase<.999 or _linger<=0.:
		return
	var p:=model._player
	if p.current_animation!=&"stance/guard" and p.current_animation!=&"stance/longbow":
		return
	var t:=p.current_animation_position
	if t>.134:
		_settling=false
		return
	var a:=p.get_animation(p.current_animation)
	if not _lead_clips.has(a):
		_lead_clips[a]=_index(a)
	for j in _rotation_tracks:
		if _lead_clips[a].has(j):
			skeleton.set_bone_pose_rotation(j,a.rotation_track_interpolate(_lead_clips[a][j],t))
	for j in _position_tracks:
		if _lead_positions[a].has(j):
			skeleton.set_bone_pose_position(j,a.position_track_interpolate(_lead_positions[a][j],t))
	active=true
	_align_upper()
	active=false

func _apply() -> void:
	_landing()
	super._apply()
	_settle_upper()
	if gear==null or not model.is_visible_in_tree():
		return
	var clock:=-1.0
	var reverse:=false
	if _return_clock>=0.0:
		var u:=clampf(_return_clock/maxf(.001,_return_duration),0.0,1.0)
		clock=lerpf(_return_start,_return_end,lerpf(u,smoothstep(0.0,1.0,u),.62))
		reverse=_return_start>_return_end
	elif preview>0.0 and preview_clip!=null:
		clock=preview_clip.get_marker_time(&"release")*preview
	elif not active and model._player.current_animation==&"stance/longbow":
		clock=model._player.current_animation_position
		var clip:=model._player.get_animation(&"stance/longbow")
		var release:=clip.get_marker_time(&"release")
		if not gear._empty and clock>release and not model.released_now():
			clock=release
			_hold_at_string(clip,release)
	gear.pose(clock,reverse)
