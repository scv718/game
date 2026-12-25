extends SceneTree
## 걷기·달리기 다시 굽기: UAL1(CC0)의 Walk/Jog_Fwd를 A자 기본 자세 리그 20종에 옮긴다.
## godot --headless --path . -s res://tools/bake_gait.gd -- <저장 폴더 | apply>
## apply면 게임의 .res를 바로 바꾼다. 출력의 travel은 배율 1에서 한 주기에 가는 거리다(VillageBody3D.STRIDE).
const SOURCE := "res://assets/third_party/quaternius/models/universal-animation-library/UAL1_Standard.glb"
const MERC := "res://assets/production/ai_mercs/models/tripo/"
const FOLK := "res://assets/production/village_people/"
const KEYS := 48
const TURN := Basis(Vector3.UP, PI / 2.0)   # 원본 정면 +Z -> 리그 정면 +X
const MAP := {
	"Pelvis": "pelvis", "Waist": "spine_01", "Spine01": "spine_02", "Spine02": "spine_03", "NeckTwist01": "neck_01", "Head": "Head",
	"L_Thigh": "thigh_l", "L_Calf": "calf_l", "L_Foot": "foot_l", "L_ToeBase": "ball_l",
	"R_Thigh": "thigh_r", "R_Calf": "calf_r", "R_Foot": "foot_r", "R_ToeBase": "ball_r",
	"L_Clavicle": "clavicle_l", "L_Upperarm": "upperarm_l", "L_Forearm": "lowerarm_l",
	"R_Clavicle": "clavicle_r", "R_Upperarm": "upperarm_r", "R_Forearm": "lowerarm_r",
}
const CHAIN := {"_Thigh": ["_Calf", "thigh", "calf"], "_Calf": ["_Foot", "calf", "foot"], "_Upperarm": ["_Forearm", "upperarm", "lowerarm"], "_Forearm": ["_Hand", "lowerarm", "hand"]}
## leg/arm: 흔들림 크기, out: 팔을 몸에서 띄우는 각도, apart: 다리를 벌리는 각도, stoop: 상체 숙임(도)
const BASE := {"leg": 1.0, "arm": 1.0, "out": 10.0, "apart": 2.0, "stoop": 0.0}
const TUNE := {
	"fortress_guardian": {"out": 16.0, "apart": 6.0, "arm": 0.75}, "iron_vanguard": {"out": 13.0, "apart": 4.0}, "m3_knight": {"out": 14.0, "apart": 3.0},
	"battle_medic": {"out": 14.0}, "shortwand_elven_mage": {"out": 14.0}, "temple_healer": {"leg": 0.85, "out": 14.0}, "grove_herbalist": {"leg": 0.85},
	"resident_elder": {"leg": 0.75, "arm": 0.6, "out": 14.0, "stoop": 7.0}, "resident_granny": {"leg": 0.75, "arm": 0.55, "stoop": 8.0},
	"resident_housewife": {"leg": 0.7, "arm": 0.8}, "resident_redhair": {"leg": 0.75, "arm": 0.9}, "resident_porter": {"arm": 0.9, "out": 14.0, "stoop": 3.0},
}
const MERCS := ["m3_knight", "f2_wanderer", "fortress_guardian", "rune_artificer", "iron_vanguard", "night_courier", "shortwand_elven_mage", "dusk_cartographer", "temple_healer", "battle_medic", "dagger_shadow_scout", "grove_herbalist"]
const RESIDENTS := ["resident_farmer", "resident_housewife", "resident_elder", "resident_porter", "resident_redhair", "resident_granny"]
const MILITIA := ["militia_spear", "militia_archer"]

var src: Skeleton3D
var src_player: AnimationPlayer
var out_dir: String


func _init() -> void:
	await process_frame
	out_dir = OS.get_cmdline_user_args()[0]
	var donor := (load(SOURCE) as PackedScene).instantiate()
	root.add_child(donor)
	src = donor.find_children("*", "Skeleton3D", true, false)[0]
	src_player = donor.find_children("*", "AnimationPlayer", true, false)[0]
	for key in MERCS:
		_bake(key, MERC + key + ".glb", MERC + "motions/" + key + ".res", {&"carry": "Jog_Fwd"}, true, false)
	for key in RESIDENTS:
		_bake(key, FOLK + key + ".glb", FOLK + "motion/" + key + ".res", {&"walk": "Walk"}, false, false)
	for key in MILITIA:
		_bake(key, FOLK + key + ".glb", FOLK + "motion/" + key + ".res", {&"walk": "Walk", &"run": "Jog_Fwd"}, false, true)
	quit()


func _bake(key: String, model_path: String, bank_path: String, clips: Dictionary, merc: bool, keep_arms: bool) -> void:
	var model := (load(model_path) as PackedScene).instantiate() as Node3D
	root.add_child(model)
	var s := model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var height := 0.0
	for mesh in s.find_children("*", "MeshInstance3D", true, false):
		if not String(mesh.name).begins_with("Icosphere"):
			height = maxf(height, mesh.get_aabb().size.y)
	var bank := load(bank_path) as AnimationLibrary
	for clip in clips:
		var old := bank.get_animation(clip)
		var tune: Dictionary = BASE.merged(TUNE.get(key, {}), true)
		if clips[clip] == "Jog_Fwd":   # 게임의 이동 속도는 원본 조깅보다 느리다. 보폭을 줄여 발이 덜 미끄러지게 한다.
			tune.leg *= 0.75
		var made := _retarget(s, old, clips[clip], tune, keep_arms)
		var scale: float = MercModel3D.HEIGHT / WorldCoords3D.ACTOR_SCALE / height
		var travel: float = made.travel * scale
		var length := 1.0
		if merc:   # 재생 배율 = run_speed * 속도 / BASE_SPEED. 발이 미끄러지지 않는 길이로 맞춘다.
			length = clampf(travel * WorldCoords3D.ACTOR_SCALE / MercModel3D.BASE_SPEED * float(MercModel3D._load_rigs()[key].run_speed), 0.62, 0.86)
		bank.remove_animation(clip)
		bank.add_animation(clip, _animation(s, old, made, length))
		print("%-22s %-5s travel=%.3f unit=%.3f length=%.3f (old %.3f)" % [key, clip, travel, travel / scale, length, old.length])
	var to := bank_path if out_dir == "apply" else out_dir.path_join(key + ".res")
	var error := ResourceSaver.save(bank, to, ResourceSaver.FLAG_COMPRESS)
	if error != OK:
		printerr("save ", key, " ", error)
	model.free()


func _retarget(s: Skeleton3D, old: Animation, clip: String, tune: Dictionary, keep_arms: bool) -> Dictionary:
	var frame := (s.get_parent_node_3d().transform * s.transform).basis.orthonormalized()   # 뼈대 좌표 -> 모델 좌표(+X 정면)
	var base: Dictionary[String, Basis] = {}      # 원본 기본 자세에 맞춘 이쪽 기본 자세(모델 좌표)
	var source_rest: Dictionary[String, Basis] = {}
	for bone: String in MAP:
		var rest := frame * s.get_bone_global_rest(s.find_bone(bone)).basis.orthonormalized()
		var tail := "_" + bone.get_slice("_", 1) if bone[1] == "_" else ""
		if CHAIN.has(tail):
			var side: String = bone[0]
			var low := "_" + side.to_lower()
			var mine := frame * (s.get_bone_global_rest(s.find_bone(side + CHAIN[tail][0])).origin - s.get_bone_global_rest(s.find_bone(bone)).origin)
			var theirs := TURN * (_rest(CHAIN[tail][2] + low).origin - _rest(CHAIN[tail][1] + low).origin)
			rest = Basis(Quaternion(mine.normalized(), theirs.normalized())) * rest
		base[bone] = rest
		source_rest[bone] = TURN * _rest(MAP[bone]).basis.orthonormalized()
	var ratio := _reach(s, "L_Thigh", "L_Calf", "L_Foot") / _reach(src, "thigh_l", "calf_l", "foot_l")
	var anim := src_player.get_animation(clip)
	src_player.play(clip, 0.0)
	var rotations := {}
	var hips := PackedVector3Array()
	for i in s.get_bone_count():
		rotations[i] = []
	var soles := {"L": [], "R": []}
	var hip_rest := s.get_bone_global_rest(s.find_bone("Hip")).origin
	var mean := Vector3.ZERO
	for k in KEYS:
		src_player.seek(anim.length * k / KEYS, true)
		mean += (src.global_transform * src.get_bone_global_pose(src.find_bone("pelvis"))).origin / KEYS
	for k in KEYS + 1:
		src_player.seek(anim.length * (k % KEYS) / KEYS, true)
		s.reset_bone_poses()
		for i in s.get_bone_count():   # 손가락과 보조 뼈는 지금 동작 값을 그대로 쓴다
			var track := old.find_track(NodePath("Armature/Skeleton3D:" + s.get_bone_name(i)), Animation.TYPE_ROTATION_3D)
			if s.get_bone_name(i).ends_with("_Hand") and not keep_arms:   # 손목은 기본 자세(힘을 뺀 채 팔뚝을 따라간다)
				continue
			if track >= 0:
				s.set_bone_pose_rotation(i, old.rotation_track_interpolate(track, old.length * (k % KEYS) / KEYS if keep_arms else 0.0))
		for bone in ["BoneRoot", "Hip"]:
			s.reset_bone_pose(s.find_bone(bone))
		var shift := (src.global_transform * src.get_bone_global_pose(src.find_bone("pelvis"))).origin - mean
		var hip := hip_rest + frame.inverse() * (TURN * shift * ratio * float(tune.leg))
		var index := s.find_bone("Hip")
		var parent := s.get_bone_global_pose(s.get_bone_parent(index))
		s.set_bone_pose_position(index, parent.affine_inverse() * hip)
		for i in s.get_bone_count():
			var bone := s.get_bone_name(i)
			if not MAP.has(bone) or (keep_arms and (bone.contains("arm") or bone.contains("Clavicle"))):
				continue
			var now := TURN * (src.global_transform * src.get_bone_global_pose(src.find_bone(MAP[bone]))).basis.orthonormalized()
			var move := (now * source_rest[bone].inverse()).get_rotation_quaternion()
			var side := -1.0 if bone.begins_with("L_") else 1.0   # 왼쪽 = -Z
			var goal := Basis(_scaled(bone, move, tune)) * base[bone]
			if bone.contains("arm"):
				goal = Basis(Vector3.RIGHT, -side * deg_to_rad(float(tune.out) + (6.0 if not bone.contains("Upper") else 0.0))) * goal
			elif bone.contains("Thigh") or bone.contains("Calf"):
				goal = Basis(Vector3.RIGHT, -side * deg_to_rad(float(tune.apart))) * goal
			elif bone in ["Waist", "Spine01", "Spine02"]:
				goal = Basis(Vector3.BACK, -deg_to_rad(float(tune.stoop))) * goal
			var up := s.get_bone_global_pose(s.get_bone_parent(i)).basis.orthonormalized()
			s.set_bone_pose_rotation(i, (up.inverse() * frame.inverse() * goal).get_rotation_quaternion())
		for i in s.get_bone_count():
			var q := s.get_bone_pose_rotation(i)
			if not rotations[i].is_empty() and (rotations[i][-1] as Quaternion).dot(q) < 0.0:
				q = -q
			rotations[i].append(q)
		hips.append(s.get_bone_pose_position(index))
		for side in soles:
			soles[side].append([frame * s.get_bone_global_pose(s.find_bone(side + "_Foot")).origin, frame * s.get_bone_global_pose(s.find_bone(side + "_ToeBase")).origin])
	# 가장 낮은 발이 기본 자세와 같은 높이에 닿게 골반을 내린다. 디딘 발이 뒤로 간 거리 = 한 주기 이동 거리.
	var low := INF
	var toe_rest := (frame * s.get_bone_global_rest(s.find_bone("L_ToeBase")).origin).y
	var foot_rest := (frame * s.get_bone_global_rest(s.find_bone("L_Foot")).origin).y
	var travel := 0.0
	var lows: Array[Vector2] = []   # (가장 낮은 발의 높이, 그 발이 한 칸에 뒤로 간 거리)
	for k in KEYS:
		var best := Vector2(INF, 0.0)
		for side in soles:
			var h := minf(soles[side][k][0].y - foot_rest, soles[side][k][1].y - toe_rest)
			if h < best.x:
				best = Vector2(h, soles[side][k][1].x - soles[side][k + 1][1].x)
		lows.append(best)
	lows.sort()   # 낮은 순. 땅에 닿은 아래쪽 절반만 이동 거리로 센다(달리기의 뜬 구간 제외)
	low = lows[0].x
	for k in KEYS / 2:
		travel += lows[k].y * 2.0
	var hip_parent := s.get_bone_global_rest(s.get_bone_parent(s.find_bone("Hip"))).basis
	var down := hip_parent.inverse() * frame.inverse() * Vector3(0.0, -low, 0.0)
	for k in hips.size():
		hips[k] += down
	return {"rotations": rotations, "hips": hips, "travel": travel}


func _scaled(bone: String, q: Quaternion, tune: Dictionary) -> Quaternion:
	if bone.contains("arm") or bone.contains("Clavicle"):
		return q if is_equal_approx(tune.arm, 1.0) else _damp_swing(q, tune.arm)
	if bone in ["Head", "NeckTwist01"]:   # 머리가 커서 원본만큼 흔들면 끄덕이는 것처럼 보인다
		return Quaternion.IDENTITY.slerp(q, 0.4)
	if bone in ["Waist", "Spine01", "Spine02"]:   # 짧은 몸통에서는 원본의 비틀림이 커 보인다
		return Quaternion.IDENTITY.slerp(q, 0.75)
	return Quaternion.IDENTITY.slerp(q, tune.leg) if bone[1] == "_" else q


## 팔을 내린 것은 두고 앞뒤 흔들림(옆 축 회전)만 줄인다.
func _damp_swing(q: Quaternion, amount: float) -> Quaternion:
	var twist := Quaternion(0.0, 0.0, q.z, q.w)
	if twist.length_squared() < 0.0001:
		return q
	twist = twist.normalized()
	return Quaternion.IDENTITY.slerp(twist, amount) * twist.inverse() * q


func _animation(s: Skeleton3D, old: Animation, made: Dictionary, length: float) -> Animation:
	var anim := Animation.new()
	anim.length = length
	anim.loop_mode = Animation.LOOP_LINEAR
	anim.step = length / KEYS
	for t in old.get_track_count():
		var path := old.track_get_path(t)
		var bone := s.find_bone(path.get_concatenated_subnames())
		var kind := old.track_get_type(t)
		if bone < 0:
			old.copy_track(t, anim)   # 장비 고리처럼 뼈가 아닌 길
			continue
		if kind != Animation.TYPE_ROTATION_3D and s.get_bone_name(bone) != "Hip":
			continue
		var track := anim.add_track(kind)
		anim.track_set_path(track, path)
		for k in KEYS + 1:
			if kind == Animation.TYPE_ROTATION_3D:
				anim.rotation_track_insert_key(track, length * k / KEYS, made.rotations[bone][k])
			else:
				anim.position_track_insert_key(track, length * k / KEYS, made.hips[k])
	return anim


func _rest(bone: String) -> Transform3D:
	return src.global_transform * src.get_bone_global_rest(src.find_bone(bone))


func _reach(s: Skeleton3D, a: String, b: String, c: String) -> float:
	var p := []
	for bone in [a, b, c]:
		p.append(s.global_transform * s.get_bone_global_rest(s.find_bone(bone)).origin)
	return p[0].distance_to(p[1]) + p[1].distance_to(p[2])
