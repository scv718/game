extends RefCounted

## 지휘관 돌격에만 반응한다. 조준은 공격 대상과 명령을 바꾸지 않으며 무기 표식에서만 확정한다.
const KIND := "weight_break"
const Body := preload("res://scripts/melee_contact_3d.gd")
const Ground := preload("res://scripts/path_snare_3d.gd")
const Pressure := preload("res://scripts/pressure_reversal_3d.gd")
const Pose := preload("res://scripts/vfx/brace_strike_pose.gd")
const FX := preload("res://scripts/vfx/skill_weight_break.gd")
const Role := MonsterRoles3D.Role
const Y := Vector3.UP
const FRONT_RANGE := 5.0
const FRONT_DEPTH := 2.0
const MIN_FORWARD := 0.82
const LANE := 1.55
const EPS := 0.00001
const MIN_SHIFT := 0.035
const MISSED := -1
const PREVIEW := 0.24

var foe: EnemyActor3D
var _turn_target: int
var _fired := -1
var _preview := false
var _last_lead := 0.0
var _cue: Node3D


static func _ready_slot(caster: MercenaryActor3D, slots: Array, lead: float) -> bool:
	for i in range(slots.size() - 1, -1, -1):
		var s: Dictionary = slots[i]
		var kind: String = s.def.get("kind", "")
		if kind in ["passive", "trigger"] or float(caster._skill_cds.get(s.id, 0.0)) > lead + EPS:
			continue
		return kind == KIND
	return false


static func _warrior(caster: MercenaryActor3D, approach := false) -> bool:
	return Body.melee(caster) and caster.current_hp > 0 and caster.merc_data.merc_class == MercenaryData.MercClass.WARRIOR \
		and (caster.state in [MercenaryActor3D.MercState.ATTACK, MercenaryActor3D.MercState.DRAFTED] \
			or (approach and caster.state == MercenaryActor3D.MercState.MOVE_TO_TARGET)) \
		and not caster.get_tree().paused and caster.art_lock <= 0.0 and is_instance_valid(caster._target) \
		and caster._model3d != null and caster._model3d.has_strikes()


static func _axis(enemy: EnemyActor3D) -> Vector3:
	if not Body.ground_enemy(enemy) or not enemy.is_charging() or enemy.current_hp <= 0 \
			or enemy.state not in [EnemyActor3D.EnemyState.MOVE, EnemyActor3D.EnemyState.ATTACK] \
			or enemy.role not in [Role.CHARGER, Role.ASSASSIN, Role.BERSERKER, Role.GUARD, Role.DISRUPTOR] \
			or enemy.attack_range <= 0.0 or enemy.attack_range > EnemyActor3D.ATTACK_RANGE \
			or enemy.get_meta(&"tier", "common") != "common" or enemy.is_in_group(&"ghosts_3d") \
			or (enemy._climber != null and enemy._climber.phase == WallClimber3D.Phase.TOP) \
			or enemy._eclipse_rate <= 0.0 or ElementSkills3D.is_stunned(enemy) \
			or is_instance_valid(enemy._pressure_shift) or is_instance_valid(enemy._weight_shift):
		return Vector3.ZERO
	var motion := enemy.velocity.slide(Y)
	if motion.length_squared() <= 0.01:
		return Vector3.ZERO
	if enemy.get_slide_collision_count() > 0:
		motion = enemy.get_real_velocity().slide(Y)
		if motion.length_squared() <= 0.01:
			return Vector3.ZERO
	return motion.normalized()


static func _front(caster: MercenaryActor3D, axis: Vector3) -> Array[Vector3]:
	var line: Array[Vector3] = [caster.global_position]
	for ally in caster.get_tree().get_nodes_in_group(&"mercenaries_3d"):
		if not ally is MercenaryActor3D or ally == caster or not ally.alive or ally.current_hp <= 0 \
				or ally.is_queued_for_deletion() or ally.on_wall or ally.merc_data == null \
				or ally.state == MercenaryActor3D.MercState.RETREAT or ally.get_defense_zone() != caster.get_defense_zone() \
				or ally.get_world_3d() != caster.get_world_3d():
			continue
		var pos: Vector3 = ally.global_position
		var offset := pos - caster.global_position
		if absf(offset.y) <= Body.HEIGHT_EPSILON and absf(offset.dot(axis)) <= FRONT_DEPTH \
				and offset.slide(Y).length_squared() <= FRONT_RANGE * FRONT_RANGE and Ground.path_open(caster, caster.global_position, pos):
			line.append(pos)
	return line


static func _approaching(caster: MercenaryActor3D, enemy: EnemyActor3D, preview := false) -> bool:
	var dir := _axis(enemy)
	if dir.is_zero_approx() or not Ground.path_open(caster, caster.global_position, enemy.global_position):
		return false
	if not (Body.open_path(caster, enemy) if preview else Body.in_reach(caster, enemy)):
		return false
	for pos in _front(caster, dir):
		var gap := (pos - enemy.global_position).slide(Y)
		if dir.dot(gap.normalized()) < MIN_FORWARD or absf(gap.dot(dir.cross(Y))) > LANE:
			continue
		if pos == caster.global_position or Ground.path_open(enemy, enemy.global_position, pos):
			return true
	return false


static func _choose(caster: MercenaryActor3D) -> EnemyActor3D:
	var best: EnemyActor3D
	var distance := INF
	var origin := caster.global_position
	for unit in EnemyGrid3D.near(caster.get_tree(), origin, caster._attack_range() + 1.0):
		if not unit is EnemyActor3D or not _approaching(caster, unit):
			continue
		var d: float = (unit.global_position - origin).slide(Y).length_squared()
		if d < distance - EPS or (absf(d - distance) <= EPS and unit.get_instance_id() < best.get_instance_id()):
			best = unit
			distance = d
	return best


func stale(caster: MercenaryActor3D) -> bool:
	if not _warrior(caster, _preview) or caster._target.get_instance_id() != _turn_target:
		return true
	var model := caster._model3d
	return not _preview and model._windup_target != _turn_target and not model.released_now()


func cancel(caster: MercenaryActor3D) -> void:
	caster._weight_aim = null
	if not _preview:
		Pose.select(caster._model3d, false)
	_clear_cue()


func _clear_cue() -> void:
	if is_instance_valid(_cue):
		_cue.hide()
		_cue.queue_free()
		_cue = null


## 대기가 이미 끝난 리그는 사거리에 들어오는 첫 틱에 친다. 접근 중에는 기존 표적에
## 짧은 빛만 비춘다. 실제 무기 차례에는 격자에서 가장 가까운 적을 새로 고른다.
static func anticipate(caster: MercenaryActor3D) -> void:
	var aim = caster._weight_aim
	if aim != null:
		if aim.stale(caster):
			aim.cancel(caster)
			aim = null
		elif not aim._preview:
			return
	var enemy := caster._target as EnemyActor3D if is_instance_valid(caster._target) else null
	var lead := INF
	if is_instance_valid(enemy) and enemy.is_charging() and _warrior(caster, true) \
			and caster._model3d._rig.get("instant_on_ready", false) and caster._attack_cd <= PREVIEW \
			and _ready_slot(caster, caster._ground_skill_slots(), PREVIEW):
		var distance := WorldCoords3D.distance_xz(enemy.global_position, caster.global_position)
		var speed := enemy.velocity.slide(Y).length()
		if speed > 0.1:
			lead = (distance - caster._attack_range(enemy)) / speed
	if lead <= 0.0 or lead > PREVIEW or not _approaching(caster, enemy, true):
		if aim != null:
			aim.cancel(caster)
		return
	if aim == null:
		aim = new()
		aim._preview = true
		aim._turn_target = enemy.get_instance_id()
		aim.foe = enemy
		aim._cue = FX.prepare(caster)
		caster._weight_aim = aim
	FX.aim(aim._cue, caster, enemy, _axis(enemy), lead)


static func blocked_fallback(caster: MercenaryActor3D, slots: Array) -> bool:
	return _ready_slot(caster, slots, 0.0) and caster._target is EnemyActor3D \
		and not Ground.path_open(caster, caster.global_position, caster._target.global_position)


static func preferred(caster: MercenaryActor3D, slots: Array, lead: float) -> EnemyActor3D:
	var aim = caster._weight_aim
	if aim != null and aim.stale(caster):
		aim.cancel(caster)
		aim = null
	if not _ready_slot(caster, slots, lead) or not _warrior(caster):
		if aim != null:
			aim.cancel(caster)
		return null
	if aim == null or aim._preview:
		var enemy := _choose(caster)
		if aim != null and aim.foe != enemy:
			aim.cancel(caster)
			aim = null
		if enemy == null:
			return null
		if aim == null:
			aim = new()
		aim._preview = false
		aim.foe = enemy
		aim._turn_target = caster._target.get_instance_id()
		caster._weight_aim = aim
	if not is_instance_valid(aim.foe) or not _approaching(caster, aim.foe):
		# 밀집한 적이 간격을 보정하다 한두 틱 멎어도 준비 동작을 다시 재생하지 않는다.
		# 타격 표식에서는 유예 없이 그 틱의 속도와 통행 여부를 사용한다.
		if lead > 0.0 and is_instance_valid(aim._cue) and aim._last_lead - lead <= 0.05 \
				and Body.ground_enemy(aim.foe) and aim.foe.is_charging() and aim.foe.velocity.is_zero_approx() \
				and Body.in_reach(caster, aim.foe) and Ground.path_open(caster, caster.global_position, aim.foe.global_position):
			return aim.foe
		aim._clear_cue()
		Pose.select(caster._model3d, false)
		if lead <= 0.0:
			caster._weight_aim = null
		return null
	aim._last_lead = lead
	aim._fired = Engine.get_physics_frames() if lead <= 0.0 else -1
	caster._face_towards(aim.foe.global_position, 1.0)
	Pose.select(caster._model3d, true)
	if lead > 0.0:
		if not is_instance_valid(aim._cue):
			aim._cue = FX.prepare(caster)
		FX.aim(aim._cue, caster, aim.foe, _axis(aim.foe), lead)
	return aim.foe


static func strike(def: Dictionary, caster: Node3D, target: Node3D, power: int) -> int:
	if not caster is MercenaryActor3D or not _warrior(caster) or not caster._model3d.released_now():
		return 0
	var aim = caster._weight_aim
	if aim == null or aim._fired != Engine.get_physics_frames() or aim.foe != target:
		return 0
	caster._weight_aim = null
	aim._clear_cue()
	var enemy := target as EnemyActor3D
	if not _approaching(caster, enemy):
		Pose.select(caster._model3d, false)
		return 0
	var axis := _axis(enemy)
	var side := _turn(caster, enemy, axis, float(def.push))
	var contact := FX.contact(enemy)
	var damage := maxi(1, roundi(power * float(def.power)))
	Runes3D.Combat.direct(def.get("rune_action", {}), enemy, damage, null, Callable(), caster)
	if is_instance_valid(enemy) and enemy.get_meta(&"rune_missed", false):
		return MISSED
	var survived := Body.ground_enemy(enemy) and enemy.current_hp > 0
	if survived:
		enemy.end_charge()
	if is_instance_valid(caster) and caster.is_inside_tree() and not caster.is_queued_for_deletion():
		FX.cut(caster, contact, axis, side.is_zero_approx() or not survived)
	if survived and not side.is_zero_approx():
		var move := Slide.new()
		move.name = &"WeightDeflection"
		move.axis = side.normalized()
		move.limit = side.length()
		move.duration = def.duration
		move.process_mode = Node.PROCESS_MODE_PAUSABLE
		move.process_physics_priority = enemy.process_physics_priority - 1
		enemy.velocity = Vector3.ZERO
		enemy._weight_shift = move
		enemy.add_child(move)
	return 1


static func _clearance(line: Array[Vector3], point: Vector3) -> float:
	var nearest := INF
	for ally in line:
		nearest = minf(nearest, (point - ally).slide(Y).length_squared())
	return nearest


static func _turn(caster: MercenaryActor3D, enemy: EnemyActor3D, axis: Vector3, length: float) -> Vector3:
	var side := axis.cross(Y).normalized()
	var line := _front(caster, axis)
	var origin := enemy.global_position
	var gap := _clearance(line, origin)
	var shift := Vector3.ZERO
	for direction: Vector3 in [side, -side]:
		var distance := Slide.room(enemy, direction, length)
		if distance < MIN_SHIFT:
			continue
		var space := _clearance(line, origin + direction * distance)
		if space > gap + EPS:
			shift = direction * distance
			gap = space
	return shift


class Slide extends Node:
	var axis: Vector3
	var limit: float
	var duration: float
	var moved := 0.0
	var elapsed := 0.0
	var _dust_at := 0.0

	static func _floor(space: PhysicsDirectSpaceState3D, p: Vector3) -> bool:
		if not WorldCoords3D.is_in_bounds_xz(p):
			return false
		var ground := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Y * 0.2, p - Y * 0.2, CollisionLayers3D.GROUND))
		return not ground.is_empty() and absf(ground.position.y - p.y) <= Body.HEIGHT_EPSILON and ground.normal.y >= 0.95

	static func room(enemy: EnemyActor3D, dir: Vector3, length: float) -> float:
		var safe := Pressure.Shift.room(enemy, dir, length)
		if safe <= EPS:
			return 0.0
		var p := enemy.global_position
		var world := enemy.get_world_3d()
		var hull := enemy.get_node(^"CollisionShape3D") as CollisionShape3D
		var radius: float = hull.shape.radius if hull.shape is SphereShape3D else 0.0
		for gate in enemy.get_tree().get_nodes_in_group(&"gates_3d"):
			if not gate is Gate3D or not gate.is_closed() or gate.get_world_3d() != world:
				continue
			var box := gate.get_node_or_null(^"CollisionShape3D") as CollisionShape3D
			if box == null or not box.shape is BoxShape3D:
				continue
			var size: Vector3 = box.shape.size
			var bounds := AABB(-0.5 * size, size).grow(radius)
			var start := box.to_local(hull.global_position)
			if bounds.has_point(start):
				return 0.0
			var stop: Variant = bounds.intersects_segment(start, box.to_local(hull.global_position + dir * safe))
			if stop != null:
				safe = maxf(0.0, hull.global_position.distance_to(box.to_global(stop)) - 0.002)
		var space := world.direct_space_state
		if not _floor(space, p):
			return 0.0
		var steps := maxi(1, ceili(safe / 0.12))
		var open := 0.0
		for i in range(1, steps + 1):
			var probe := safe * i / steps
			if not _floor(space, p + dir * probe):
				for _j in 7:
					var mid := (open + probe) * 0.5
					if _floor(space, p + dir * mid):
						open = mid
					else:
						probe = mid
				return open
			open = probe
		return safe

	func _physics_process(delta: float) -> void:
		var enemy := get_parent() as EnemyActor3D
		if is_queued_for_deletion() or not Body.ground_enemy(enemy) or enemy.is_charging() \
				or enemy._weight_shift != self or is_instance_valid(enemy._pressure_shift):
			queue_free()
			return
		elapsed = minf(duration, elapsed + delta)
		var next := limit * (1.0 - pow(1.0 - elapsed / duration, 2.0))
		var wanted := maxf(0.0, next - moved)
		var step := room(enemy, axis, wanted) if wanted > EPS else 0.0
		if step > EPS:
			enemy.global_position += axis * step
			moved += step
			EnemyGrid3D.invalidate()
			if moved >= _dust_at:
				FX.dust(enemy, axis, moved)
				_dust_at = moved + 0.38
		if step + EPS < wanted or elapsed >= duration - EPS:
			queue_free()

	func _exit_tree() -> void:
		var enemy := get_parent() as EnemyActor3D
		if is_instance_valid(enemy) and enemy._weight_shift == self:
			enemy._weight_shift = null
		if not is_queued_for_deletion():
			queue_free()
