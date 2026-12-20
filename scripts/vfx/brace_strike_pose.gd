extends RefCounted

## 현재 3D 모델의 타격 클립을 인스턴스별로 복사한다. 발 위치·무기 부착점·release·재생 속도는 그대로다.
## 자루가 먼저 향하도록 오른팔을 굽히고 바깥으로 돌리며, 등은 낮추고 머리는 목표를 본다.
const LIB := &"brace"
const PREFIX := "brace/"
const BONES := [&"Spine01", &"Spine02", &"Head", &"R_Forearm", &"R_Hand"]


## 발목의 위치와 각도는 원본과 같게 두고 엉덩이만 내려 양쪽 무릎을 굽힌다.
## 동일 시각에 키가 있는 Tripo 자세 라이브러리에만 적용한다.
static func _lower(clip: Animation, result: Animation, skel: Skeleton3D, contact: float) -> void:
	var tracks := {}
	var root := -1
	var hip_root := false
	for i in clip.get_track_count():
		var path := clip.track_get_path(i)
		if path.get_subname_count() != 1:
			continue
		var bone := path.get_subname(0)
		if bone in [&"BoneRoot", &"Hip"] and clip.track_get_type(i) == Animation.TYPE_POSITION_3D:
			if root < 0 or clip.track_get_key_count(i) > clip.track_get_key_count(root):
				root = i
				hip_root = bone == &"Hip"
		elif clip.track_get_type(i) == Animation.TYPE_ROTATION_3D:
			tracks[bone] = i
	if root < 0 or not tracks.has_all([&"BoneRoot", &"Hip", &"Pelvis"]):
		return
	var legs := []
	for side in ["R_", "L_"]:
		var keys := PackedInt32Array()
		for part in ["Thigh", "Calf", "Foot"]:
			var bone := StringName(side + part)
			if not tracks.has(bone) or skel.find_bone(bone) < 0 \
					or clip.track_get_key_count(tracks[bone]) != clip.track_get_key_count(root):
				return
			keys.append(tracks[bone])
		legs.append([keys, skel.get_bone_pose_position(skel.find_bone(side + "Calf")),
			skel.get_bone_pose_position(skel.find_bone(side + "Foot"))])
	for j in clip.track_get_key_count(root):
		var time := clip.track_get_key_time(root, j)
		var t := time - contact
		var drop := Vector3.UP * 0.054 * smoothstep(-0.21, -0.035, t) * (1.0 - smoothstep(0.105, 0.34, t))
		if drop.is_zero_approx():
			continue
		var base := clip.rotation_track_interpolate(tracks[&"BoneRoot"], time)
		var pelvis := base
		for b in [&"Hip", &"Pelvis"]:
			pelvis *= clip.rotation_track_interpolate(tracks[b], time)
		var local_drop := base.inverse() * drop if hip_root else drop
		result.track_set_key_value(root, j, Vector3(clip.track_get_key_value(root, j)) - local_drop)
		for leg: Array in legs:
			var keys: PackedInt32Array = leg[0]
			var thigh: Quaternion = pelvis * clip.track_get_key_value(keys[0], j)
			var calf: Quaternion = thigh * clip.track_get_key_value(keys[1], j)
			var foot: Quaternion = calf * clip.track_get_key_value(keys[2], j)
			var u: Vector3 = thigh * leg[1]
			var v: Vector3 = calf * leg[2]
			var ankle := u + v + drop
			var axis := ankle.normalized()
			var reach := (u.length_squared() - v.length_squared() + ankle.length_squared()) / (2.0 * ankle.length())
			var knee := axis * reach + u.slide(axis).normalized() * sqrt(maxf(0.0, u.length_squared() - reach * reach))
			thigh = Quaternion(u.normalized(), knee.normalized()) * thigh
			calf = Quaternion(v.normalized(), (ankle - knee).normalized()) * calf
			result.track_set_key_value(keys[0], j, (pelvis.inverse() * thigh).normalized())
			result.track_set_key_value(keys[1], j, (thigh.inverse() * calf).normalized())
			result.track_set_key_value(keys[2], j, (calf.inverse() * foot).normalized())


static func _variant(clip: Animation, grip: Node3D, skel: Skeleton3D, axe: bool) -> Animation:
	var result := clip.duplicate() as Animation
	var contact := clip.get_marker_time(&"release")
	_lower(clip, result, skel, contact)
	var axis := (grip.basis * Vector3(grip.get_meta("axis_up"))).normalized()
	var wrist := Quaternion(axis, Vector3(-0.72, 0.45, 0.57).normalized())
	var recovery_end := minf(clip.length - contact, 0.56)
	var recovery_start := minf(0.05, recovery_end * 0.25)
	for i in result.get_track_count():
		if result.track_get_type(i) != Animation.TYPE_ROTATION_3D:
			continue
		var path := result.track_get_path(i)
		if path.get_subname_count() == 0:
			continue
		var bone := path.get_subname(0)
		# 도끼날의 긴 후속 베기 대신 타격 자세에서 어깨와 팔을 함께 거둔다.
		var shoulder := axe and bone in [&"R_Upperarm", &"R_Clavicle"]
		if bone not in BONES and not shoulder:
			continue
		var gripping := shoulder or bone in [&"R_Forearm", &"R_Hand"]
		for j in result.track_get_key_count(i):
			var t := result.track_get_key_time(i, j) - contact
			var returning := t > 0.0 and gripping
			var fade := smoothstep(recovery_start, recovery_end, t) if returning else smoothstep(0.115, 0.35, t)
			var weight := smoothstep(-0.21, -0.024, t) * (1.0 - fade)
			if weight <= 0.0 and not returning:
				continue
			var pose: Quaternion = clip.track_get_key_value(i, j)
			if returning:
				# 접점에서 자루를 잠시 세워 둔 뒤 곧장 대기 자세로 돌린다.
				var rest: Quaternion = clip.track_get_key_value(i, clip.track_get_key_count(i) - 1)
				pose = clip.rotation_track_interpolate(i, contact).slerp(rest, fade)
			var delta := Quaternion.IDENTITY
			match bone:
				&"Spine01", &"Spine02": delta = Quaternion(Vector3.BACK, -0.094)
				&"Head": delta = Quaternion(Vector3.BACK, 0.12)
				&"R_Forearm": delta = Quaternion(Vector3.UP, -0.46)
				&"R_Hand": delta = wrist
			result.track_set_key_value(i, j, (pose * Quaternion.IDENTITY.slerp(delta, weight)).normalized())
	return result


static func select(model: MercModel3D, brace: bool) -> void:
	if model == null or model.weapon_hand == null or not model.has_strikes() \
			or model._rig.get("kind", "") not in ["shield", "broad", "light", "axe"]:
		return
	var player := model._player
	var motion := model.current_motion
	if not player.has_animation(motion):
		return
	var name := StringName(String(motion).get_file())
	var key := StringName(PREFIX + String(name))
	if player.current_animation != (motion if brace else key):
		return
	var clip := player.get_animation(motion)
	if not clip.has_marker(&"release"):
		return
	if brace and not player.has_animation(key):
		if not player.has_animation_library(LIB):
			player.add_animation_library(LIB, AnimationLibrary.new())
		player.get_animation_library(LIB).add_animation(name, _variant(clip, model.weapon_hand, model._skel, model._rig.kind == "axe"))
	var position := player.current_animation_position
	player.play(key if brace else motion, 0.0)
	player.seek(position, true)
	model._skel.force_update_all_bone_transforms()
	model._upright()
