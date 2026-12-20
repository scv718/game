extends RefCounted

const FX := preload("res://scripts/vfx/skill_pressure_reversal.gd")
const MIN_TRAVEL := 0.005

var slot: Dictionary
var ally: Node3D
var first: EnemyActor3D
var second: EnemyActor3D
var remaining: float
var _cue: MeshInstance3D
var _last_tick := -1
var _spent := false


static func _usable(caster: Node3D) -> bool:
	if not is_instance_valid(caster) or not caster.is_inside_tree() or caster.is_queued_for_deletion():
		return false
	var data := caster.get("merc_data") as MercenaryData
	return data != null and data.merc_class == MercenaryData.MercClass.WARRIOR and caster.alive \
		and not caster.on_wall and caster.global_position.y <= 2.0 and not caster.get_tree().paused


static func _nearer(a: Node3D, b: Node3D, center: Vector3) -> bool:
	var da := WorldCoords3D.distance_xz(a.global_position, center)
	var db := WorldCoords3D.distance_xz(b.global_position, center)
	if da == db:
		return a.get_instance_id() < b.get_instance_id()
	return da < db


static func begin(caster: Node3D, slots: Array, cds: Dictionary):
	var choice: Dictionary
	for i in range(slots.size() - 1, -1, -1):
		var s: Dictionary = slots[i]
		var kind: String = s.def.get("kind", "")
		if kind in ["passive", "trigger"] or float(cds.get(s.id, 0.0)) > 0.0:
			continue
		if kind != "pressure_reversal":
			return null
		choice = s
		break
	if choice.is_empty() or not _usable(caster):
		return null
	var groups := {}
	for enemy in EnemyGrid3D.near(caster.get_tree(), caster.global_position, caster._attack_range()):
		if not enemy is EnemyActor3D:
			continue
		var target: Node3D = enemy.pressure_target()
		if target == null or target == caster:
			continue
		if not groups.has(target):
			groups[target] = []
		groups[target].append(enemy)
	var allies := groups.keys()
	allies.sort_custom(_nearer.bind(caster.global_position))
	for target in allies:
		var pair: Array = groups[target]
		if pair.size() < 2:
			continue
		pair.sort_custom(_nearer.bind(target.global_position))
		var action := new()
		action.slot = choice
		action.ally = target
		action.first = pair[0]
		action.second = pair[1]
		if action._plan(caster).is_empty():
			continue
		action.remaining = float(choice.def.windup)
		action._cue = FX.guard(caster)
		if caster._model3d != null:
			caster._model3d.cancel_windup()
			caster._model3d.play_attack(caster._get_attack_interval())
		return action
	return null


func valid(caster: Node3D) -> bool:
	if _spent or not _usable(caster) or not is_instance_valid(ally) or not is_instance_valid(first) or not is_instance_valid(second):
		return false
	if first.pressure_target() != ally or second.pressure_target() != ally:
		return false
	return WorldCoords3D.distance_xz(caster.global_position, first.global_position) <= caster._attack_range(first) \
		and WorldCoords3D.distance_xz(caster.global_position, second.global_position) <= caster._attack_range(second)


func preparing(caster: Node3D) -> bool:
	var frame := Engine.get_physics_frames()
	if _last_tick >= 0 and _last_tick != frame:
		remaining = maxf(0.0, remaining - caster.get_physics_process_delta_time())
		if remaining < 0.00001:
			remaining = 0.0
	_last_tick = frame
	caster._face_towards(ally.global_position, 1.0)
	if caster._model3d != null:
		caster._model3d.aim_shot(remaining)
	FX.track(_cue, ally, caster.global_position, 1.0 - remaining / float(slot.def.windup))
	return remaining > 0.0


func clear() -> void:
	if is_instance_valid(_cue):
		_cue.hide()
		_cue.queue_free()
		_cue = null


func _plan(caster: Node3D) -> Array:
	# 타격 시점의 전사 → 동료 축으로 좌우를 나눈다. 둘이 같은 편이면 안쪽 적은 제자리에 둔다.
	var side := (ally.global_position - caster.global_position).cross(Vector3.UP).normalized()
	if side.is_zero_approx():
		return []
	var order := (first.global_position - second.global_position).dot(side)
	if order < 0.0 or (is_zero_approx(order) and first.get_instance_id() > second.get_instance_id()):
		side = -side
	var a := _available(first, side)
	var b := _available(second, -side)
	return [side, a, b] if maxf(a, b) >= MIN_TRAVEL else []


func _available(enemy: EnemyActor3D, direction: Vector3) -> float:
	if direction.dot(enemy.global_position - ally.global_position) < -0.00001:
		return 0.0
	return Shift.room(enemy, direction, float(slot.def.push))


func land(caster: Node3D, power: int) -> int:
	if remaining > 0.0 or not valid(caster):
		return 0
	_spent = true
	var plan := _plan(caster)
	if plan.is_empty():
		return 0
	var damage := maxi(1, roundi(power * float(slot.def.power)))
	var side: Vector3 = plan[0]
	FX.strike(caster, ally)
	var action := Runes3D.Combat.action(caster)
	_hit(first, side, plan[1], damage, action)
	_hit(second, -side, plan[2], damage, action)
	return 2


func _hit(enemy: EnemyActor3D, direction: Vector3, distance: float, damage: int, action: Dictionary) -> void:
	if not is_instance_valid(enemy) or not enemy.is_inside_tree() or not enemy.alive or enemy.is_queued_for_deletion():
		return
	FX.hit(enemy, direction, distance < MIN_TRAVEL)
	Runes3D.Combat.direct(action, enemy, damage)
	if distance < MIN_TRAVEL or not is_instance_valid(enemy) or not enemy.alive or enemy.is_queued_for_deletion() or not enemy.is_inside_tree():
		return
	var shift := Shift.new()
	shift.name = "PressureShift"
	shift.direction = direction
	shift.ally = ally
	shift.limit = distance
	shift.duration = float(slot.def.duration)
	shift.blocked = distance < float(slot.def.push) - MIN_TRAVEL
	shift.process_physics_priority = enemy.process_physics_priority - 1
	enemy.velocity = Vector3.ZERO
	enemy._pressure_shift = shift
	enemy.add_child(shift)


class Shift extends Node:
	var ally: Node3D
	var direction: Vector3
	var limit: float
	var duration: float
	var blocked: bool
	var elapsed := 0.0
	var moved := 0.0
	var trail: MeshInstance3D
	var _start: Vector3
	var _dust_at := 0.0

	static func room(enemy: EnemyActor3D, dir: Vector3, length: float) -> float:
		var body := enemy.get_node_or_null("CollisionShape3D") as CollisionShape3D
		if body == null or body.disabled or body.shape == null:
			return 0.0
		var check := PhysicsShapeQueryParameters3D.new()
		check.shape = body.shape
		check.transform = body.global_transform
		check.collision_mask = CollisionLayers3D.MASK_ACTOR_SOLID & ~CollisionLayers3D.GROUND
		var space := enemy.get_world_3d().direct_space_state
		# 이번 틱에 문이 몸 위로 닫혔으면 test_move의 밀어내기 보정으로 반대편에 나가지 않는다.
		if not space.intersect_shape(check, 1).is_empty():
			return 0.0
		var collision := KinematicCollision3D.new()
		if enemy.test_move(enemy.global_transform, dir * length, collision):
			return clampf(collision.get_travel().dot(dir), 0.0, length)
		return length

	func _physics_process(delta: float) -> void:
		var enemy := get_parent() as EnemyActor3D
		if not enemy.alive or enemy.is_queued_for_deletion() or enemy.on_wall or enemy.global_position.y > 2.0:
			_finish(false)
			return
		if is_instance_valid(ally) and ally.is_inside_tree() and direction.dot(enemy.global_position - ally.global_position) < -0.00001:
			_finish(false)
			return
		elapsed = minf(elapsed + delta, duration)
		var next := limit * (1.0 - pow(1.0 - elapsed / duration, 2.0))
		var wanted := maxf(0.0, next - moved)
		var step := room(enemy, direction, wanted) if wanted > 0.00001 else 0.0
		if step > 0.00001:
			if moved == 0.0:
				_start = enemy.global_position
				trail = FX.line(enemy)
			enemy.global_position += direction * step
			moved += step
			EnemyGrid3D.invalidate()
			FX.extend(trail, _start, direction, moved)
			if moved >= _dust_at:
				FX.dust(enemy, direction, moved)
				_dust_at = moved + 0.48
		if step < wanted - 0.00001 or elapsed >= duration:
			_finish(blocked or step < wanted - 0.00001)

	func _finish(contact: bool) -> void:
		if contact:
			FX.stop_at(get_parent(), direction)
		if is_instance_valid(trail):
			FX.fade(trail)
			trail = null
		queue_free()

	func _exit_tree() -> void:
		if is_instance_valid(trail) and not trail.is_queued_for_deletion():
			trail.queue_free()
