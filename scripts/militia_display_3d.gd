extends VillageBody3D
class_name MilitiaDisplay3D

## 일반병 전용 시각 표현. 공격 가능 여부와 표적, 피해 시각은 MercenaryActor3D가 결정한다.
const Finish := preload("res://scripts/field_finish.gd")
const Contact := preload("res://scripts/vfx/skill_contact.gd")
const Mount := preload("res://scripts/militia_mounts_3d.gd")
const SPEAR := "militia_spear"
const ARCHER := "militia_archer"
const BOW_RELEASE := 70.0 / 96.0
const SPEAR_CONTACT := 44.0 / 96.0
const NOCK_TIME := 46.0 / 96.0
const TAKE_TIME := 15.0 / 96.0

var archer := false
var weapon: Node3D
var shield: Node3D
var quiver: Node3D
var arrow: Node3D
var draw := 0.0
var _shape: MeshInstance3D
var _socket: Node3D
var _right: int
var _left: int
var _back: int
var _motion: StringName
var _cue: float
var _clock := -1.0
var _recovering := false
var _cycle := 1.0
var _target_yaw := 0.0
var _distance := 4.0
var _aim_point: Vector3
var _chest: int
var _upper_left: int
var _arrow_scene: PackedScene
var _flash: StandardMaterial3D
var _run: Animation
var _feet: Dictionary[int, int] = {}
var _hip: int
var _shoes: PackedInt32Array
var _hip_track: int
var _phase := 0.0
var _moving := 0.0
var _post_yaw := INF


static func attach(visual: Node3D, placeholder: MeshInstance3D, key: String) -> MilitiaDisplay3D:
	if key not in [SPEAR, ARCHER] or not has_model(key):
		return null
	var gear := ["bow", "quiver", "arrow"] if key == ARCHER else ["pole", "shield"]
	for part in gear:
		if not ResourceLoader.exists(DIR + key + "_" + part + ".glb"):
			return null
	var unit_model := MilitiaDisplay3D.new()
	unit_model.name = "MilitiaDisplay"
	visual.add_child(unit_model)
	var track := "Nock" if key == ARCHER else "Slide"
	unit_model._motion = &"shoot" if key == ARCHER else &"thrust"
	if not unit_model.setup(key, 0.0, track) or not unit_model._equip():
		unit_model.free()
		return null
	Finish.dress(unit_model.body)
	if placeholder != null:
		placeholder.hide()
	return unit_model


func _piece(part: String) -> Node3D:
	var model := load(DIR + look + "_" + part + ".glb") as PackedScene
	var piece := model.instantiate() as Node3D
	piece.name = part
	add_child(piece)
	Finish.dress(piece)
	return piece


func _equip() -> bool:
	archer = look == ARCHER
	_socket = body.get_node("Nock" if archer else "Slide")
	_run = player.get_animation(&"run")
	if _run == null:
		return false
	for part in [&"L_Thigh", &"L_Calf", &"L_Foot", &"L_ToeBase", &"R_Thigh", &"R_Calf", &"R_Foot", &"R_ToeBase"]:
		var track := _run.find_track(NodePath("Armature/Skeleton3D:" + part), Animation.TYPE_ROTATION_3D)
		if track < 0:
			return false
		_feet[skeleton.find_bone(part)] = track
	_hip = skeleton.find_bone(&"Hip")
	_shoes = PackedInt32Array([skeleton.find_bone(&"L_Foot"), skeleton.find_bone(&"R_Foot")])
	_hip_track = _run.find_track(^"Armature/Skeleton3D:Hip", Animation.TYPE_POSITION_3D)
	if _hip_track < 0 or _hip < 0:
		return false
	_cue = BOW_RELEASE if archer else SPEAR_CONTACT
	_right = skeleton.find_bone(&"R_Hand")
	_left = skeleton.find_bone(&"L_Hand")
	_back = skeleton.find_bone(&"Spine02")
	_chest = skeleton.find_bone(&"Spine01")
	_upper_left = skeleton.find_bone(&"L_Upperarm")
	if _chest < 0 or _upper_left < 0 or not player.has_animation(_motion) or mini(_right, mini(_left, _back)) < 0:
		return false

	if archer:
		weapon = _piece("bow")
		_shape = weapon.get_node_or_null("Grip/militia_archer_bow") as MeshInstance3D
		if _shape == null or _shape.get_blend_shape_count() != 12:
			return false
		quiver = _piece("quiver")
		_arrow_scene = load(DIR + look + "_arrow.glb") as PackedScene
	else:
		weapon = _piece("pole")
		shield = _piece("shield")
	face(_heading(), 0.0)
	_equip_pose()
	return true


## 고정 배치 인물은 시설의 크기와 바라보는 방향을 따로 받는다.
func station(facing: Vector3, size: float, tilt := TILT) -> void:
	_tilt = tilt
	unit *= size / WorldCoords3D.ACTOR_SCALE
	_post_yaw = atan2(-facing.z, facing.x)
	face(_post_yaw, 0.0)


func _heading() -> float:
	if is_finite(_post_yaw):
		return _post_yaw
	return (get_parent() as Node3D).global_rotation.y + PI / 2.0


func _equip_pose() -> void:
	var left := skeleton.get_bone_global_pose(_left)
	var right := skeleton.get_bone_global_pose(_right)
	if not archer:
		weapon.transform = right * Mount.POLE_HAND
		if _clock >= 0.0:
			# 평타 사거리 4를 기준으로 근접하거나 유지 사거리에 걸친 표적에 맞춰 자루를 조절한다.
			var slide := _socket.transform
			slide.origin.y *= 1.0 - clampf((_distance - 3.95) / 5.5, -0.13, 0.23)
			weapon.transform *= slide
		# 가로 손잡이의 회전은 왼손에서 그대로 받는다.
		shield.transform = left * Mount.SHIELD_HAND
		return
	var back := skeleton.get_bone_global_pose(_back)
	weapon.transform = left * Mount.BOW_HAND
	quiver.transform = back * Mount.QUIVER_STOW
	draw = 0.0
	if _clock >= NOCK_TIME and _clock <= BOW_RELEASE:
		var finger := weapon.transform.affine_inverse() * (right * Mount.DRAW_HAND)
		draw = clampf(inverse_lerp(Mount.BOW_NOCK.x, Mount.BOW_FULL_DRAW.x, finger.x), 0.0, 1.0)
	elif _clock > BOW_RELEASE:
		draw = 1.0 - smoothstep(BOW_RELEASE, BOW_RELEASE + 3.0 / 96.0, _clock)
	for k in 6:
		var weight := maxf(0.0, 1.0 - absf(draw * 6.0 - float(k + 1)))
		_shape.set_blend_shape_value(k, weight)
		_shape.set_blend_shape_value(k + 6, weight)
	if _recovering and arrow == null:
		return
	if arrow == null:
		arrow = _arrow_scene.instantiate() as Node3D
		arrow.name = "Arrow"
		add_child(arrow)
		Finish.dress(arrow)
	if _clock <= TAKE_TIME:
		arrow.transform = back * Mount.ARROW_STOW
	elif _clock < NOCK_TIME:
		arrow.transform = _socket.transform
	else:
		arrow.transform = weapon.transform * Transform3D(Basis.IDENTITY, Mount.BOW_NOCK.lerp(Mount.BOW_FULL_DRAW, draw))


func _pose(at: float) -> void:
	_clock = clampf(at, 0.0, 1.0)
	if player.current_animation != _motion:
		player.play(_motion, 0.0)
	player.seek(_clock, true)
	if _moving > 0.0:
		_blend_steps()
	_level_feet()
	_equip_pose()
	# 창이 오른손 바깥으로 비껴 나가거나 화살이 왼쪽으로 치우치는 양만큼 조준한다.
	var aim := weapon.basis.x if archer else weapon.transform * Mount.POLE_TIP
	var offset := atan2(aim.z, aim.x) * smoothstep(_cue - 0.25, _cue, _clock)
	offset *= 1.0 - smoothstep(_cue + 0.04, 1.0, _clock)
	face(_target_yaw + offset, 0.0)
	if archer and _clock >= NOCK_TIME:
		_aim_bow()


## 교전 직전이나 공격 뒤에 이동할 때도 다리는 달리기를 이어간다.
func _blend_steps() -> void:
	var layer := _moving
	if archer:
		var nocking := smoothstep(0.30, 0.43, _clock) * (1.0 - smoothstep(0.79, 0.94, _clock))
		layer *= 1.0 - 0.65 * nocking
	var pos := skeleton.get_bone_pose_position(_hip)
	var delta := (_run.position_track_interpolate(_hip_track, _phase) - pos) * layer

	skeleton.set_bone_pose_position(_hip, pos + delta)
	for bone in _feet:
		var step := _run.rotation_track_interpolate(_feet[bone], _phase)
		var current := skeleton.get_bone_pose_rotation(bone)
		skeleton.set_bone_pose_rotation(bone, current.slerp(step, layer))
	if archer and _clock > TAKE_TIME and _clock < NOCK_TIME:
		_socket.position += delta
	if archer:
		var clear := _moving * (1.0 - smoothstep(0.31, 0.46, _clock) + smoothstep(0.88, 1.0, _clock))
		if clear > 0.0:
			_rotate_arm(_left, Vector3.RIGHT, 0.245 * clear)
			_rotate_arm(_upper_left, Vector3.UP, 0.285 * clear)


## 달리기와 정지 자세의 보간 중 밑창이 내려간 만큼만 몸체를 들어 올린다.
func _level_feet() -> void:
	var lowest := 0.0
	var sole := 0.06045 if archer else 0.06130
	for bone in _shoes:
		var shoe := skeleton.get_bone_global_pose(bone)
		var bottom := shoe.origin.y - shoe.basis.y.y * sole
		bottom += minf(-0.05 * shoe.basis.x.y, 0.102 * shoe.basis.x.y) - absf(shoe.basis.z.y) * 0.041
		lowest = minf(lowest, bottom)
	if lowest < 0.0:
		skeleton.set_bone_pose_position(_hip, skeleton.get_bone_pose_position(_hip) - Vector3.UP * lowest)
		if archer and _clock > TAKE_TIME and _clock < NOCK_TIME:
			_socket.position.y -= lowest


func _rotate_arm(joint: int, axis: Vector3, angle: float) -> void:
	var parent := skeleton.get_bone_global_pose(skeleton.get_bone_parent(joint)).basis
	var local := parent.transposed() * Basis(axis, angle) * skeleton.get_bone_global_pose(joint).basis
	skeleton.set_bone_pose_rotation(joint, local.orthonormalized().get_rotation_quaternion())


func _aim_bow() -> void:
	var weight := smoothstep(NOCK_TIME, BOW_RELEASE - 0.02, _clock) * (1.0 - smoothstep(BOW_RELEASE + 0.025, 0.96, _clock))
	if weight <= 0.0:
		return
	# 시위와 양손의 상대 위치를 유지하면서 가슴을 축으로 가까운 표적을 내려다본다.
	var chest := skeleton.get_bone_global_pose(_chest)
	var goal := to_local(_aim_point) - chest.origin
	var start := weapon.transform * Mount.BOW_NOCK.lerp(Mount.BOW_FULL_DRAW, draw) - chest.origin
	var axis := weapon.basis.x
	var reach := sqrt(maxf(0.0, goal.length_squared() - start.cross(axis).length_squared())) - start.dot(axis)
	var ray := start + axis * maxf(0.15, reach)
	if goal.length_squared() < 0.001:
		return
	var turn := Quaternion(ray.normalized(), goal.normalized())
	var limit := minf(1.0, deg_to_rad(17.5) / maxf(turn.get_angle(), 0.001))
	var swivel := Basis(Quaternion.IDENTITY.slerp(turn, weight * limit))
	var parent := skeleton.get_bone_global_pose(skeleton.get_bone_parent(_chest))
	# 아래쪽 표적을 쏠 때 활을 바깥으로 기울여 아랫시위와 무릎을 분리한다.
	var cant := minf(weight * 2.0, clampf((-(swivel * axis).y - 0.14) / 0.25, 0.0, 1.0))
	swivel = swivel * Basis(axis.normalized(), deg_to_rad(-6.0) * cant)
	var local := parent.basis.transposed() * swivel * chest.basis
	skeleton.set_bone_pose_rotation(_chest, local.orthonormalized().get_rotation_quaternion())
	_equip_pose()


func advance(speed: float, delta: float, wait: float, period: float, target: Node3D, reach: float) -> void:
	var valid := is_instance_valid(target) and target.is_inside_tree()
	var origin := target.global_position if valid else Vector3.INF
	var aim := Contact.body(target) if valid and archer and wait <= _cue + delta else Vector3.ZERO
	_advance(speed, delta, wait, period, origin, aim, reach)


## 훈련용 허수아비와 과녁에는 충돌체나 가짜 적을 만들지 않는다.
func drill(delta: float, wait: float, point: Vector3) -> void:
	var direction := point - global_position
	_post_yaw = atan2(-direction.z, direction.x)
	_advance(0.0, delta, wait, 1.0, point, point, INF)


func _advance(speed: float, delta: float, wait: float, period: float, origin: Vector3, aim: Vector3, reach: float) -> void:
	_phase = fposmod(_phase + speed * delta / (RUN_STRIDE * unit), 1.0)
	_moving = move_toward(_moving, smoothstep(2.0, 6.0, speed), delta * 10.0)
	if _recovering:
		var next := _clock + delta / _cycle
		if next < 1.0:
			_pose(next)
			return
		_recovering = false
	if origin.is_finite():
		var offset := origin - global_position
		offset.y = 0.0
		var approach := maxf(0.0, offset.length() - reach) / maxf(0.1, speed)
		var until := maxf(wait - delta, approach)
		_cycle = clampf(period, 0.18, 1.0)
		if until <= _cue * _cycle:
			_aim_point = aim
			_distance = offset.length()
			_target_yaw = atan2(-offset.z, offset.x)
			_pose(_cue - until / _cycle)
			return
	_clock = -1.0
	face(_heading(), delta)
	locomotion(speed, delta)
	_level_feet()
	if player.current_animation == &"run":
		_phase = player.current_animation_position
	_equip_pose()


## 첫 공격에 예고 틱이 없는 경우에도 게임 타이머를 늦추지 않는다.
func strike(target: Node3D, period: float) -> void:
	strike_at(target.global_position, Contact.body(target), period)


func strike_at(origin: Vector3, aim: Vector3, period: float) -> void:
	_aim_point = aim
	var direction := origin - global_position
	_cycle = clampf(period, 0.18, 1.0)
	_distance = Vector2(direction.x, direction.z).length()
	_target_yaw = atan2(-direction.z, direction.x)
	if is_finite(_post_yaw):
		_post_yaw = _target_yaw
	_recovering = false
	_pose(_cue)
	_recovering = true


func spear_impact(target: Node3D) -> Vector3:
	var tip := weapon.global_transform * Mount.POLE_TIP
	var camera := get_viewport().get_camera_3d()
	if camera != null and camera.projection == Camera3D.PROJECTION_ORTHOGONAL and is_instance_valid(target):
		# 창끝과 같은 화면 위치에 불꽃을 놓고, 깊이만 표적의 몸 앞으로 보낸다.
		var z := camera.global_basis.z.normalized()
		tip += z * maxf(0.0, (target.global_position - tip).dot(z) + 3.6)
	return tip


## 뒤홈이 시위에 놓인 바로 그 인스턴스를 비행 루트에 넘긴다.
func release_arrow(world: Node, impact: Vector3, flight: float, target: Node3D = null) -> void:
	if not archer or arrow == null:
		return
	var shot := arrow
	arrow = null
	var start := shot.global_transform
	shot.reparent(world, true)
	shot.name = "MilitiaArrow"
	var offset := impact - target.global_position if target != null else Vector3.ZERO
	var victim: WeakRef = weakref(target) if target != null else null
	var tween := shot.create_tween()
	tween.tween_method(_fly.bind(shot, start, impact, victim, offset), 0.0, 1.0, flight)
	tween.tween_callback(shot.queue_free)


static func _fly(t: float, shot: Node3D, start: Transform3D, goal: Vector3, victim: WeakRef, offset: Vector3) -> void:
	var target := victim.get_ref() as Node3D if victim != null else null
	if is_instance_valid(target) and target.is_inside_tree():
		goal = target.global_position + offset
	var tip := start * Mount.ARROW_TIP
	var direction := goal - tip
	var height := minf(direction.length() * 0.075, 1.7)
	var point := tip.lerp(goal, t) + Vector3.UP * (height * 4.0 * t * (1.0 - t))
	var tangent := goal - start.origin + Vector3.UP * (height * 4.0 * (1.0 - 2.0 * t))
	var axes := start.basis
	if tangent.length_squared() > 0.0001:
		var turn := Quaternion(axes.x.normalized(), tangent.normalized())
		axes = Basis(Quaternion.IDENTITY.slerp(turn, smoothstep(0.0, 0.16, t))) * axes
	shot.global_transform = Transform3D(axes, point - axes * Mount.ARROW_TIP)


func set_flash(on: bool) -> void:
	if on and _flash == null:
		_flash = StandardMaterial3D.new()
		_flash.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_flash.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_flash.albedo_color = Color(0.95, 0.12, 0.08, 0.55)
	var mesh := skeleton.get_node(look) as MeshInstance3D
	mesh.material_overlay = _flash if on else null
