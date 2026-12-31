extends Node

## 주점 안에서만 시선과 상체를 조정한다. 캐릭터 정면 +X, 오른쪽 +Z, 키 1 기준.
## 하체와 체중 이동은 손님 인스턴스의 idle에서 가져온다.
const RIM := Vector3(-0.053, 0.064, 0.0)
const GRIP := Vector3(-0.029, 0.0, 0.085)
const PALM_FORWARD := Basis(Vector3.UP, Vector3.RIGHT, Vector3.FORWARD)
# 배열 순서는 주인(-1), 바(0·1), 식탁(2·3·4).
const PERIODS := [8.8, 9.7, 11.3, 9.3, 10.6, 13.9]
const OFFSETS := [2.4, -0.65, -4.6, 2.2, 6.8, -7.7]

# 머리 관절 기준 입 앞쪽 거리와 높이. 수염과 목도리, 가면이 있는 외형도 포함한다.
const LIPS := {
	"battle_medic": Vector2(0.143, 0.032), "crimson_berserker": Vector2(0.133, 0.034),
	"crossbow_ranger": Vector2(0.139, 0.041), "dagger_shadow_scout": Vector2(0.143, 0.035),
	"dusk_cartographer": Vector2(0.143, 0.033), "f1_tsundere": Vector2(0.128, 0.039),
	"f2_wanderer": Vector2(0.136, 0.032), "fortress_guardian": Vector2(0.132, 0.036),
	"greatstaff_mage": Vector2(0.134, 0.028), "grove_herbalist": Vector2(0.142, 0.034),
	"immortal_knight": Vector2(0.181, 0.017), "iron_vanguard": Vector2(0.135, 0.036),
	"kardin_blade": Vector2(0.136, 0.036), "m1_bastard": Vector2(0.141, 0.031),
	"m1_lighter": Vector2(0.14, 0.035), "m2_veteran": Vector2(0.155, 0.037),
	"m3_knight": Vector2(0.152, 0.039), "moon_selene": Vector2(0.124, 0.037),
	"mothbound_scholar": Vector2(0.145, 0.043), "mountain_warder": Vector2(0.14, 0.032),
	"navy_musketeer": Vector2(0.131, 0.03), "night_courier": Vector2(0.138, 0.036),
	"polearm_lancer": Vector2(0.12, 0.039), "rose_sash_duelist": Vector2(0.139, 0.038),
	"rune_artificer": Vector2(0.134, 0.035), "rustcloak_swordsman": Vector2(0.138, 0.041),
	"s2_tempest_witch": Vector2(0.128, 0.038), "shield_bulwark": Vector2(0.155, 0.047),
	"shortwand_elven_mage": Vector2(0.14, 0.034), "temple_healer": Vector2(0.144, 0.034),
	"w2_spark_girl": Vector2(0.118, 0.031), "resident_redhair": Vector2(0.113, 0.036),
}

class Arm:
	var side: float
	var collar: int
	var upper: int
	var elbow: int
	var hand: int
	var upper_dir: Vector3
	var lower_dir: Vector3
	var palm: Basis
	var grip: Vector3
	var joints: Array[int] = []
	var open_fingers: Array[Quaternion] = []
	var closed_fingers: Array[Quaternion] = []
	var relaxed: Basis
	var talking: Basis
	var greeting: Basis
	var to_front: Quaternion


var _rig: Skeleton3D
var _player: AnimationPlayer
var _rest: Array[Transform3D] = []
var _right: Arm
var _left: Arm
var _waist: int
var _chest: int
var _back: int
var _neck: int
var _nape: int
var _head: int
var _mouth: Vector3
var _mug: MeshInstance3D
var _seat: int
var _keeper_can_wave := true
var _closed_helm: bool
var _heavy: bool
var _grip_point := GRIP
var _grip_yaw := -0.16
var _time := 0.0
var _period := 10.0
var _phase := 0.0
var _engaged := false
var _attention := 0.0
var _hello := 4.0
var _lift := 0.0
var _tip := 0.0
var _return_lift := 0.0
var _return_tip := 0.0
var _rest_until := -INF


func setup(model: Node3D, player: AnimationPlayer, model_key: String, seat_index: int, with_mug := true) -> void:
	var skeletons := model.find_children("*", "Skeleton3D", true, false)
	if skeletons.is_empty() or not _rest.is_empty():
		return
	_rig = skeletons[0]
	for i in _rig.get_bone_count():
		_rest.append(_rig.get_bone_global_rest(i))
	_waist = _rig.find_bone("Waist")
	_chest = _rig.find_bone("Spine01")
	_back = _rig.find_bone("Spine02")
	_neck = _rig.find_bone("NeckTwist01")
	_nape = _rig.find_bone("NeckTwist02")
	_head = _rig.find_bone("Head")
	_right = _measure("R_", 1.0)
	_left = _measure("L_", -1.0)
	_seat = clampi(seat_index, -1, 4)
	_closed_helm = model_key == "immortal_knight"
	_heavy = model_key in ["immortal_knight", "fortress_guardian", "shield_bulwark"]
	if model_key in ["m2_veteran", "immortal_knight", "mountain_warder", "fortress_guardian"]:
		_grip_point *= 1.115
	if model_key in ["fortress_guardian", "temple_healer"]:
		# 금속 장갑과 넓은 소맷단을 피해 손가락 쪽으로 잡는다.
		_right.grip.y += 0.012
	if model_key in ["temple_healer", "w2_spark_girl"]:
		_grip_yaw = 0.08
	var lip: Vector2 = LIPS.get(model_key, Vector2(0.145, 0.039))
	_mouth = Vector3(lip.x, lip.y, 0.0)
	_phase = float(model_key.hash() % 47) * 0.071 + (_seat + 1) * 1.5
	_period = PERIODS[_seat + 1] + 0.39 * sin(_phase)
	_time = OFFSETS[_seat + 1]
	if with_mug and _seat in [-1, 0, 1, 4]:
		_mug = MeshInstance3D.new()
		_mug.name = "TavernTankard"
		_mug.mesh = _tankard()
		_rig.add_child(_mug)
	_player = player
	# 한 프레임에 idle을 딱 한 번 평가한 다음, 같은 틱에 손과 잔을 함께 맞춘다.
	_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 4
	_process(0.0)


func set_engaged(active: bool) -> void:
	if active and not _engaged and _hello > 1.6:
		_hello = 0.0
		_return_lift = _lift
		_return_tip = _tip
		_rest_until = _time + 0.9
	_engaged = active


func _measure(prefix: String, side: float) -> Arm:
	var arm := Arm.new()
	arm.side = side
	arm.collar = _rig.find_bone(prefix + "Clavicle")
	arm.upper = _rig.find_bone(prefix + "Upperarm")
	arm.elbow = _rig.find_bone(prefix + "Forearm")
	arm.hand = _rig.find_bone(prefix + "Hand")
	arm.upper_dir = _rest[arm.elbow].origin - _rest[arm.upper].origin
	arm.lower_dir = _rest[arm.hand].origin - _rest[arm.elbow].origin
	var index := _rest[_rig.find_bone(prefix + "Index1")].origin
	var pinky := _rest[_rig.find_bone(prefix + "Pinky1")].origin
	var reach := _rest[_rig.find_bone(prefix + "Mid1")].origin - _rest[arm.hand].origin
	var across := (index - pinky).normalized()
	arm.palm = Basis(across, reach.normalized(), across.cross(reach).normalized()).orthonormalized()
	arm.grip = Vector3(0.0, reach.length() * 0.84, side * 0.017)
	for finger in ["Index", "Mid", "Ring", "Pinky", "Thumb"]:
		for segment in range(1, 4):
			var b := _rig.find_bone(prefix + finger + str(segment))
			arm.joints.append(b)
			var axis := across if finger != "Thumb" else -arm.palm.z
			var local_axis := (_rest[b].basis.inverse() * axis).normalized()
			var angles := [0.15, 0.50, 0.35] if finger == "Thumb" else [1.23, 1.05, 0.72]
			var rest := _rig.get_bone_rest(b).basis.get_rotation_quaternion()
			arm.open_fingers.append(rest)
			arm.closed_fingers.append(rest * Quaternion(local_axis, side * angles[segment - 1]))
	arm.to_front = Quaternion(arm.lower_dir.normalized(), Vector3.RIGHT)
	arm.relaxed = _palm_frame(Vector3(0.22, -1.0, 0.026 * side), Vector3(1.0, 0.27, -0.16 * side))
	arm.talking = _palm_frame(Vector3(0.98, 0.34, 0.24 * side), Vector3(-0.24, 0.62, side * 0.76))
	arm.greeting = _palm_frame(Vector3(0.12, 1.0, 0.0), Vector3(0.1, 0.0, -side))
	return arm


func _pos(bone: int) -> Vector3:
	return _rig.get_bone_global_pose(bone).origin


func _orient(bone: int, delta_basis: Basis) -> void:
	var parent := _rig.get_bone_parent(bone)
	var basis := _rig.get_bone_global_pose(parent).basis.inverse() * delta_basis * _rest[bone].basis
	_rig.set_bone_pose_rotation(bone, basis.get_rotation_quaternion())


func _pulse(t: float, start: float, up: float, down: float, end: float) -> float:
	return smoothstep(start, up, t) * (1.0 - smoothstep(down, end, t))


func _process(delta: float) -> void:
	if not is_instance_valid(_rig) or not is_instance_valid(_player):
		return
	_player.advance(delta)
	_time += delta
	_hello += delta
	_attention = move_toward(_attention, float(_engaged), 2.65 * delta)
	var attention := smoothstep(0.0, 1.0, _attention)
	var salute := _hello - 0.26 * _return_lift
	var wave := _pulse(salute, 0.055, 0.59, 0.82, 1.40)
	var beat := _time * 1.65 + _phase
	var t := fposmod(_time, _period)
	var keep := _seat == -1
	if _mug and not keep:
		# 말을 걸면 한 모금을 끝내고 잔을 내린다. 인사를 마치더라도
		# 중간 자세로 튀지 않도록 다음 한 모금은 새 주기부터 시작한다.
		if _engaged or salute < 1.48:
			_rest_until = maxf(_rest_until, _time + 3.20 - t)
		if _time < _rest_until:
			_lift = _return_lift * (1.0 - smoothstep(0.03, 0.85, _hello))
			_tip = _return_tip * (1.0 - smoothstep(0.01, 0.44, _hello))
		else:
			_lift = _pulse(t, 0.15, 1.16, 2.04, 3.18)
			_tip = _pulse(t, 1.11, 1.60, 1.77, 2.14) * _lift
	var talk := _pulse(t, 3.64, 4.32, 5.45, 6.35) + _pulse(t, 6.63, 7.07, 7.39, 8.14) * 0.6
	var nod := _pulse(t, 5.76, 6.06, 6.1, 6.52) + _pulse(t, 6.48, 6.70, 6.72, 7.02) * 0.52
	if keep:
		# 이미 손을 든 주인은 손님에게 말을 걸 때 같은 인사를 이어 간다.
		if t < 1.26 or t >= 3.05:
			_keeper_can_wave = not _engaged
		if _keeper_can_wave:
			wave = maxf(wave, _pulse(t, 1.26, 1.81, 2.39, 3.05))
	if _seat in [0, 1]:
		talk *= 0.44
	if _seat == 3:
		talk += _pulse(t, 0.8, 1.42, 2.15, 3.30) * 0.73
	var chat := (1.0 - attention) * (1.0 - wave) * (1.0 - _lift)
	talk *= chat
	var side := 1.0 if _seat in [0, 2] else -1.0
	if _seat in [3, -1]:
		side = sin(_time * 0.78 + _phase)
	var turn := side * (0.25 + 0.20 * talk + 0.065 * sin(beat * 0.61)) * chat
	var sway := 0.017 * sin(beat * 0.73)
	var lean := 0.018 + 0.016 * sin(beat) - 0.057 * talk - 0.04 * _lift
	var torso := Basis(Vector3.UP, turn * 0.44) * Basis(Vector3.BACK, lean) * Basis(Vector3.RIGHT, sway)
	_orient(_waist, Basis.IDENTITY.slerp(torso, 0.31))
	_orient(_chest, Basis.IDENTITY.slerp(torso, 0.62))
	_orient(_back, torso)
	var pitch := 0.186 + 0.022 * sin(beat) - 0.119 * nod * chat
	pitch -= 0.018 * attention + 0.128 * _pulse(salute, 0.07, 0.30, 0.32, 0.63)
	pitch = lerpf(pitch, 0.112, _lift) + (0.03 if _closed_helm else 0.112) * _tip
	var look := Basis(Vector3.UP, turn) * Basis(Vector3.BACK, pitch) * Basis(Vector3.RIGHT, sway + 0.055 * side * talk)
	_orient(_neck, torso.slerp(look, 0.38))
	_orient(_nape, torso.slerp(look, 0.7))
	_orient(_head, look)
	if _mug:
		_hold(torso, look, _lift, _tip, wave, beat)
	else:
		_gesture(_right, torso, talk if _seat == 3 else 0.33 * talk, 0.0, beat)
	var greet := 0.0 if _mug else attention * (1.0 - wave) * (0.34 + 0.07 * sin(beat * 0.9))   # 빈손이면 한 손을 들고 이야기한다
	_gesture(_left, torso, maxf(greet, 0.35 * talk if _seat == 3 else talk), wave, beat + 1.9)


func _hold(torso: Basis, look: Basis, lift: float, tip: float, wave: float, beat: float) -> void:
	var anchor := _pos(_back)
	var at_rest := Vector3(0.206, -0.034, 0.074)
	if _heavy:
		at_rest.x += 0.041
		at_rest.z += 0.01
	at_rest.y += sin(beat) * 0.008 + 0.043 * wave
	at_rest.z += cos(beat * 0.85) * 0.009
	if _seat == -1:
		at_rest.y += 0.046 + 0.013 * sin(beat * 1.94)
		at_rest.z -= 0.021
	var pitch := 0.19 * lift + (0.015 if _closed_helm else 0.39) * tip
	var mug_basis := Basis(Vector3.UP, torso.get_euler().y * (1.0 - lift)) * Basis(Vector3.BACK, pitch)
	var rim_target := _pos(_head) + look * _mouth
	if _closed_helm:
		# 닫힌 투구는 턱 앞에 잔을 들어 건배한다.
		rim_target += Vector3(0.03, -0.065, 0.033)
	var center := (anchor + torso * at_rest).lerp(rim_target - mug_basis * RIM, lift)
	center.x += 0.039 * sin(PI * lift)
	center.z += 0.016 * sin(PI * lift)
	var palm := mug_basis * Basis(Vector3.UP, _grip_yaw) * PALM_FORWARD
	var handle := center + mug_basis * _grip_point
	var wrist := handle - palm * _right.grip
	_solve(_right, torso, wrist, palm, 1.0, 0.22 + 0.62 * lift)
	_mug.transform = Transform3D(mug_basis, _pos(_right.hand) + palm * _right.grip - mug_basis * _grip_point)


func _gesture(arm: Arm, torso: Basis, talk: float, wave: float, beat: float) -> void:
	var side := arm.side
	var length := arm.upper_dir.length() + arm.lower_dir.length()
	var swing := sin(beat * 3.25)
	if _closed_helm:
		talk *= 0.45
		wave *= 0.31
	var path := Vector3(0.24 + 0.05 * sin(beat), -0.91, side * (0.25 + 0.036 * cos(beat)))
	path = path.lerp(Vector3(0.81, -0.08 + 0.19 * swing, side * (0.30 + 0.21 * cos(beat * 2.31))), talk)
	path = path.lerp(Vector3(0.47, 0.30, side * 0.61), wave)
	var wrist := _pos(_back) + torso * (_rest[arm.upper].origin - _rest[_back].origin + length * path)
	# 정반대 방향을 섞을 때 손바닥이 뒤집히지 않도록 손목을 먼저 앞으로 뻗는다.
	var chat := arm.relaxed.slerp(arm.talking, talk).rotated(Vector3.BACK, 0.12 * swing * talk)
	var lifted := chat
	if wave > 0.0:
		var finish := PALM_FORWARD.slerp(arm.greeting, wave)
		lifted = chat.slerp(PALM_FORWARD, wave).slerp(finish, wave)
	var palm := torso * lifted.rotated(Vector3.RIGHT, side * 0.26 * sin(beat * 5.9) * wave)
	_solve(arm, torso, wrist, palm, 0.24 - 0.16 * maxf(talk, wave), talk * 0.48 + wave * 0.31)


func _palm_frame(forward: Vector3, thumb: Vector3) -> Basis:
	var fingers := forward.normalized()
	var normal := thumb.cross(fingers).normalized()
	return Basis(fingers.cross(normal), fingers, normal)


func _solve(arm: Arm, torso: Basis, wrist: Vector3, palm: Basis, curl: float, reach: float) -> void:
	# 두 마디의 실제 길이로 팔꿈치를 구한다. 어깨를 모아도 닿지 않으면 잔이 손을 따른다.
	var side := arm.side
	_orient(arm.collar, torso * Basis(Vector3.UP, side * reach * 0.67) * Basis(Vector3.RIGHT, -side * reach * 0.34))
	var shoulder := _pos(arm.upper)
	var ray := wrist - shoulder
	var a := arm.upper_dir.length()
	var b := arm.lower_dir.length()
	var d := clampf(ray.length(), absf(a - b) + 0.001, a + b - 0.0004)
	var axis := ray.normalized()
	var along := (a * a - b * b + d * d) / (2.0 * d)
	var pole := torso * Vector3(-0.64, -1.0, 0.76 * side)
	var bend := pole.slide(axis).normalized()
	var upper := axis * along + bend * sqrt(maxf(0.0, a * a - along * along))
	var lower := axis * d - upper
	_orient(arm.upper, Basis(Quaternion(arm.upper_dir.normalized(), upper.normalized())))
	# 팔의 원래 방향과 정반대를 지날 때도 회전축이 연속되도록 정면을 경유한다.
	_orient(arm.elbow, Basis(Quaternion(Vector3.RIGHT, lower.normalized()) * arm.to_front))
	_orient(arm.hand, palm * arm.palm.transposed())
	for i in arm.joints.size():
		var pose := arm.closed_fingers[i]
		if curl < 1.0:
			pose = arm.open_fingers[i].slerp(pose, curl)
		_rig.set_bone_pose_rotation(arm.joints[i], pose)


# 한 잔당 단일 메시. 주점 퇴장 시 손님과 함께 해제한다.
func _tankard() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var gold := Color("db9e51")
	var edge := Color("facf7f")
	var bronze := Color("99542c")
	var wood := Color("a95b32")
	var inside := Color("49291f")
	var rings := [
		[0.0, -0.064, bronze], [0.047, -0.064, gold], [0.052, -0.059, gold],
		[0.052, -0.051, edge], [0.049, -0.049, wood], [0.052, -0.015, wood],
		[0.052, 0.026, wood], [0.050, 0.046, bronze], [0.054, 0.048, gold],
		[0.054, 0.061, edge], [0.052, 0.064, edge], [0.045, 0.064, bronze],
		[0.043, 0.06, inside], [0.043, 0.036, Color("8a411d")], [0.0, 0.036, inside]
	]
	for i in 16:
		var a := Vector3.RIGHT.rotated(Vector3.UP, -TAU * i / 16.0)
		var b := Vector3.RIGHT.rotated(Vector3.UP, -TAU * (i + 1) / 16.0)
		for j in range(rings.size() - 1):
			var c: Color = rings[j][2]
			if c == wood and i % 2 == 0:
				c = c.darkened(0.18)
			st.set_color(c.srgb_to_linear())
			var p: Vector3 = Vector3.UP * rings[j][1]
			var q: Vector3 = Vector3.UP * rings[j + 1][1]
			var r: float = rings[j][0]
			var s: float = rings[j + 1][0]
			_quad(st, p + a * r, p + b * r, q + b * s, q + a * s)
	var outward := _grip_point.normalized()
	var across := Vector3.UP.cross(outward)
	var rail := [Vector2(0.045, -0.041), Vector2(0.083, -0.041), Vector2(_grip_point.length(), -0.032),
		Vector2(_grip_point.length(), 0.032), Vector2(0.083, 0.041), Vector2(0.045, 0.041)]
	var last: Array[Vector3] = []
	for k in rail.size():
		var here: Vector2 = rail[k]
		var tangent: Vector2 = (rail[mini(k + 1, 5)] - rail[maxi(k - 1, 0)]).normalized()
		var cross_axis := outward * tangent.y - Vector3.UP * tangent.x
		var center := outward * here.x + Vector3.UP * here.y
		var ring: Array[Vector3] = []
		for j in 8:
			var angle := j * TAU / 8.0
			ring.append(center + 0.009 * (across * cos(angle) + cross_axis * sin(angle)))
		if k > 0:
			st.set_color((bronze if k == 3 else gold).srgb_to_linear())
			for j in 8:
				var n := (j + 1) % 8
				_quad(st, last[j], last[n], ring[n], ring[j])
		last = ring
	st.generate_normals()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.63
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(mat)
	return st.commit()


func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	if a != b:
		st.add_vertex(a)
		st.add_vertex(b)
		st.add_vertex(c)
	if c != d:
		st.add_vertex(c)
		st.add_vertex(d)
		st.add_vertex(a)
