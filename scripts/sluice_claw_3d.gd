extends Node3D

## 수로 집게꾼. 패널 전투의 남은 대기 시간으로 준비 자세를 잡고,
## 이미 판정된 acted 신호에만 집게를 닫는다. 별도 피해나 타이머를 만들지 않는다.
const KIND := "sluice_claw"
const ASSET := "res://assets/production/ai_monsters/models/sluice_claw/sluice_claw.glb"
const FPS := 30.0
const CONTACT := 27.0
const FINISH := 50.0

var player: AnimationPlayer
var skeleton: Skeleton3D
var display_height: float
var pose: StringName
var frame := 0.0
var _arrival := 0.0
var _windup := 0.9
var _recovery := 0.0
var _landed := -1.0
var _hurt_at := -1.0
var _offset := Vector3.ZERO
var _dead := false
var _jaw_high: int
var _jaw_low: int


func setup(unit: Dictionary, elapsed: float, size: float) -> void:
	var mesh := (load(ASSET) as PackedScene).instantiate() as Node3D
	add_child(mesh)
	rotation.y = PI
	scale = Vector3.ONE * size
	display_height = 1.92 * size
	player = mesh.find_children("*", "AnimationPlayer", true, false)[0]
	skeleton = mesh.find_children("*", "Skeleton3D", true, false)[0]
	_jaw_high = skeleton.find_bone("BiteHigh.R")
	_jaw_low = skeleton.find_bone("BiteLow.R")
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for part in mesh.find_children("*", "MeshInstance3D", true, false):
		part.extra_cull_margin = 2.0
	if elapsed <= 0.00001:
		_arrival = minf(1.0, float(unit.cd) * 0.4)
		_windup = clampf(float(unit.cd) - _arrival, 0.001, CONTACT / FPS)
	sync(unit, elapsed)


func _sample(clip: StringName, at: float) -> void:
	if pose != clip:
		pose = clip
		player.play(clip, 0.0)
	frame = at
	player.seek(at / FPS, true, true)
	skeleton.force_update_all_bone_transforms()


func pinch_center() -> Vector3:
	return skeleton.global_transform * ((skeleton.get_bone_global_pose(_jaw_high).origin + skeleton.get_bone_global_pose(_jaw_low).origin) * 0.5)


func contact(unit: Dictionary, elapsed: float, spot: Vector3) -> void:
	if _dead:
		return
	_sample(&"ClawSnap", CONTACT)
	position = Vector3.ZERO
	var delta := spot - pinch_center()
	delta.y = 0.0
	_offset = get_parent_node_3d().global_basis.inverse() * delta
	position = _offset
	_landed = elapsed
	_arrival = 0.0
	_hurt_at = -1.0
	_windup = minf(CONTACT / FPS, float(unit.interval) * CONTACT / FINISH)
	_recovery = minf((FINISH - CONTACT) / FPS, float(unit.interval) - _windup)


func sync(unit: Dictionary, elapsed: float, advance := Vector3.ZERO) -> void:
	if _dead:
		return
	if _landed >= 0.0 and elapsed - _landed < _recovery:
		var t := (elapsed - _landed) / _recovery
		position = _offset * (1.0 - smoothstep(0.15, 1.0, t))
		_sample(&"ClawSnap", lerpf(CONTACT, FINISH, t))
		return
	position = Vector3.ZERO
	if elapsed < _arrival:
		# 옆걸음 0.60m와 제동 0.15m를 한 번만 적용한다. 제동 끝은 공격 준비 자세와 같다.
		var step := elapsed / _arrival * 44.0
		if step < 32.0:
			position = basis.x * (-0.75 + 0.60 * step / 32.0)
			_sample(&"SideWalk", step)
		else:
			var left := (44.0 - step) / 12.0
			position = basis.x * (-0.15 * left * left * (1.5 - 0.5 * left))
			_sample(&"BrakeRight", step - 32.0)
	elif float(unit.cd) <= _windup:
		_sample(&"ClawSnap", clampf((1.0 - float(unit.cd) / _windup) * CONTACT, 0.0, CONTACT - 0.001))
		# 판정 전에는 전열 쪽으로만 전진한다. 실제 표적은 전투가 정한다.
		position = get_parent_node_3d().global_basis.inverse() * advance * smoothstep(21.0, CONTACT, frame)
	elif _hurt_at >= 0.0 and elapsed - _hurt_at < 0.7:
		_sample(&"Hit", (elapsed - _hurt_at) * FPS)
	else:
		_sample(&"Idle", fmod(elapsed * FPS, 90.0))


func hurt(elapsed: float) -> void:
	if not _dead:
		_hurt_at = elapsed


func die() -> void:
	_dead = true
	_sample(&"Death", 0.0)


func advance_death(delta: float) -> void:
	if frame < 57.0:
		_sample(&"Death", minf(57.0, frame + delta * FPS))
