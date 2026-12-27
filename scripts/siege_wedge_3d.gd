extends Node3D

const Art := preload("res://scripts/vfx/skill_siege_wedge.gd")
const Sight := preload("res://scripts/path_snare_3d.gd")
const Contact := preload("res://scripts/vfx/skill_contact.gd")
const KIND := "siege_wedge"
const ID := "bow_siege_wedge"
const MARK := &"siege_wedge_mark_3d"
const EPS := 0.00001

var foe: EnemyActor3D
var facility: Node3D
var origin: Vector3
var muzzle: Vector3
var elevated: bool
var travel: float
var age := 0.0
var _born: int
var _damage: int
var _def: Dictionary


static func objective(enemy: EnemyActor3D) -> Node3D:
	if not is_instance_valid(enemy) or not enemy.is_inside_tree() or enemy.is_queued_for_deletion() \
			or not enemy.alive or not enemy.siege_enabled or enemy.role != MonsterRoles3D.Role.SIEGE:
		return null
	var target: Node3D
	match enemy.state:
		EnemyActor3D.EnemyState.GATE_ATTACK:
			target = enemy.get_gate_target() as Gate3D
			if not is_instance_valid(target) or not target.is_inside_tree() or not target.is_closed() or target.current_hp <= 0 \
					or WorldCoords3D.distance_xz(enemy.global_position, target.global_position) > enemy.GATE_ATTACK_RANGE * 1.5:
				return null
		EnemyActor3D.EnemyState.STRUCTURE_ATTACK:
			target = enemy.get_structure_target()
			if not is_instance_valid(target) or target.is_queued_for_deletion() or not SiegeTarget3D.is_target(target) \
					or SiegeTarget3D.current_hp(target) <= 0:
				return null
			var reach := SiegeTarget3D.distance(target, enemy.global_position)
			if reach > enemy.ATTACK_RANGE and (reach > enemy.ATTACK_RANGE * 2.0 or enemy.velocity.length_squared() >= 0.0001):
				return null
		_:
			return null
	if not target.is_inside_tree() or target.is_queued_for_deletion() or target.get_world_3d() != enemy.get_world_3d():
		return null
	return target


static func _chest(enemy: EnemyActor3D) -> Vector3:
	var rig := enemy._monster_model
	return enemy.global_position + Vector3.UP * (rig.display_height * 0.53 if rig != null else 2.8)


static func _line(archer: MercenaryActor3D, enemy: EnemyActor3D, start: Vector3, tip: Vector3, wall: bool) -> bool:
	if wall:
		var end := _chest(enemy)
		if Sight.path_open(archer, tip - Vector3.UP, end - Vector3.UP):
			return true
		# 원래 성벽 사격은 같은 문루 위에서 바로 바깥을 쏜다. 통로 양옆의
		# 고정 탑은 하나의 지상 이동용 상자 묶음이다. 다른 건물·문은 다시 검사한다.
		var gate := enemy.get_gate_target() as Gate3D
		var segment := archer._wall_segment
		if not is_instance_valid(gate) or objective(enemy) != gate or not is_instance_valid(segment) \
				or not gate.get_parent() is TownWall3D or gate.get_parent() != segment.get_parent() \
				or not archer._wall_target_ok(enemy):
			return false
		var ring := gate.get_parent() as TownWall3D
		var ray := PhysicsRayQueryParameters3D.create(tip, end, CollisionLayers3D.MASK_ACTOR_SOLID, [ring._body.get_rid()])
		ray.hit_from_inside = true
		return archer.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()
	var foot := Vector3(tip.x, start.y, tip.z)
	return Sight.path_open(archer, start, enemy.global_position) and (foot == start \
		or (Sight.path_open(archer, start, foot) and Sight.path_open(archer, foot, enemy.global_position)))


static func _usable(archer: MercenaryActor3D) -> bool:
	return archer.alive and archer.is_inside_tree() and not archer.is_queued_for_deletion() and not archer.get_tree().paused \
		and archer.merc_data != null and archer.merc_data.merc_class == MercenaryData.MercClass.ARCHER \
		and archer._vfx_look == "crossbow_ranger" and archer._model3d != null and archer._model3d.has_strikes()


static func aim(archer: MercenaryActor3D, slots: Array, lead := 0.0) -> EnemyActor3D:
	if not _usable(archer) or not is_instance_valid(archer._target) or archer._aim_interrupted:
		return null
	var ready := false
	for i in range(slots.size() - 1, -1, -1):
		var slot: Dictionary = slots[i]
		if slot.def.get("kind") in ["passive", "trigger"] or float(archer._skill_cds.get(slot.id, 0.0)) > lead + EPS:
			continue
		ready = slot.id == ID
		break
	if not ready:
		return null
	var start := archer.global_position
	var point := start + Vector3.UP * 3.0 if archer.on_wall else start
	for enemy in RangedSkills3D.enemies_in_range(archer.get_tree(), start, archer._attack_range()):
		if not enemy is EnemyActor3D or objective(enemy) == null or enemy.has_meta(MARK) \
				or enemy.get_world_3d() != archer.get_world_3d() \
				or WorldCoords3D.distance_xz(start, enemy.global_position) > archer._attack_range(enemy):
			continue
		if _line(archer, enemy, start, point, archer.on_wall):
			archer._face_towards(enemy.global_position, 1.0)
			return enemy
	return null


static func take_turn(archer: MercenaryActor3D, slots: Array) -> bool:
	var enemy := aim(archer, slots)
	if enemy == null:
		return false
	var interval := archer._get_attack_interval()
	if not archer._model3d.ready_to_strike(archer._target, archer._attack_cd, interval):
		return true
	archer._model3d._upright()
	if is_zero_approx(float(archer._skill_cds.get(ID, 0.0))):
		archer._skill_cds.erase(ID)
	var damage := maxi(1, roundi(archer._get_attack_damage() * (1.0 - float(archer.get_meta("rune_state", {}).get("weaken", 0)))))
	var cast := ElementSkills3D._try_cast_slots(slots.filter(func(s): return s.id == ID), archer.merc_data,
			archer._skill_cds, archer.global_position, damage, archer._attack_range(enemy), archer.get_parent(), archer, enemy)
	if cast.is_empty():
		return false
	archer.last_skill = cast
	archer._attack_cd = Runes3D.Combat.next_wait(archer, interval)
	archer.attack_performed.emit(enemy)
	return true


static func fire(caster: Node3D, enemy: Node3D, def: Dictionary, damage: int) -> int:
	if not caster is MercenaryActor3D or not _usable(caster) or not caster._model3d.released_now() \
			or not enemy is EnemyActor3D or objective(enemy) == null or enemy.has_meta(MARK) \
			or enemy.get_world_3d() != caster.get_world_3d() or WorldCoords3D.distance_xz(caster.global_position, enemy.global_position) > caster._attack_range(enemy):
		return 0
	var start := caster.global_position
	var end := _chest(enemy)
	var tip := Contact.source(caster, start + Vector3.UP * 1.2, (end - start).normalized())
	if not _line(caster, enemy, start, tip, caster.on_wall):
		return 0
	var bolt := new()
	bolt.name = &"SiegeWedgeBolt"
	bolt.top_level = true
	bolt.process_mode = Node.PROCESS_MODE_PAUSABLE
	bolt.process_physics_priority = 10
	bolt.foe = enemy
	bolt.facility = objective(enemy)
	bolt.elevated = caster.on_wall
	bolt.origin = start
	bolt.muzzle = tip
	bolt.travel = RangedSkills3D.flight_time(tip, end, false)
	bolt._damage = maxi(1, roundi(damage * float(def.shot_power)))
	bolt._def = def
	bolt._born = Engine.get_physics_frames()
	bolt.transform = Transform3D(Art.Geo.along(end - tip, Art.Geo.view(caster)), tip)
	caster.add_child(bolt)
	caster.tree_exiting.connect(bolt.queue_free, CONNECT_ONE_SHOT)
	enemy.tree_exiting.connect(bolt.queue_free, CONNECT_ONE_SHOT)
	bolt.facility.tree_exiting.connect(bolt.queue_free, CONNECT_ONE_SHOT)
	if bolt.facility is Gate3D:
		bolt.facility.gate_state_changed.connect(bolt.queue_free.unbind(2), CONNECT_ONE_SHOT)
	Art.launch(bolt)
	return 1


func _physics_process(delta: float) -> void:
	if _born == Engine.get_physics_frames() or is_queued_for_deletion():
		return
	var archer := get_parent() as MercenaryActor3D
	if not archer.alive or archer.is_queued_for_deletion() or not is_instance_valid(facility) or objective(foe) != facility \
			or foe.get_world_3d() != get_world_3d() or not _line(archer, foe, origin, muzzle, elevated):
		queue_free()
		return
	var end := _chest(foe)
	global_basis = Art.Geo.along(end - global_position, Art.Geo.view(self))
	age += delta
	global_position = muzzle.lerp(end, minf(1.0, age / travel))
	if age + EPS >= travel:
		Runes3D.Combat.direct(_def.rune_action, foe, _damage, null, _impact, archer)
		queue_free()


func _impact() -> void:
	Art.contact(get_parent(), global_position, global_basis)
	if not is_instance_valid(facility) or objective(foe) != facility or foe.has_meta(MARK) or is_queued_for_deletion():
		return
	var mark := Mark.new()
	mark.name = &"SiegeWedgeMark"
	mark.top_level = true
	mark.process_mode = Node.PROCESS_MODE_PAUSABLE
	mark.process_physics_priority = -20
	mark.facility = facility
	mark.left = _def.duration
	mark.reduction = _def.reduction
	mark.born = Engine.get_physics_frames()
	foe.add_child(mark)
	foe.set_meta(MARK, mark)
	facility.tree_exiting.connect(mark.clear, CONNECT_ONE_SHOT)
	if facility is Gate3D:
		facility.gate_state_changed.connect(mark.clear.unbind(2), CONNECT_ONE_SHOT)
	Art.pin(mark, foe)


class Mark extends Node3D:
	var facility: Node3D
	var left: float
	var reduction: float
	var born: int

	func _physics_process(delta: float) -> void:
		if born != Engine.get_physics_frames():
			left -= delta
		var enemy := get_parent() as EnemyActor3D
		if left < -EPS or not is_instance_valid(facility) or ElementSkills3D.SIEGE_WEDGE.objective(enemy) != facility:
			clear()
		else:
			Art.follow(self, enemy, float(ElementSkills3D.SKILLS.bow_siege_wedge.duration) - left)

	func clear() -> void:
		_detach()
		hide()
		queue_free()

	func _detach() -> void:
		var enemy := get_parent()
		if enemy != null and enemy.has_meta(MARK) and enemy.get_meta(MARK) == self:
			enemy.remove_meta(MARK)

	func _exit_tree() -> void:
		_detach()
		queue_free()


## 기존 일반 공성 타격의 제출 지점에서만 호출한다. 표식을 먼저 떼어
## 파괴 신호 등으로 재진입해도 한 번만 쓰고 실제 HP가 보존돼야 소리와 금이 난다.
static func submit(enemy: EnemyActor3D, target: Node3D, raw: int) -> bool:
	var mark := enemy.get_meta(MARK) as Mark
	mark.clear()
	var amount := raw
	if raw > 0 and mark.left >= -EPS and mark.facility == target and objective(enemy) == target:
		amount = maxi(1, roundi(raw * (1.0 - mark.reduction)))
	var before := _hp(target) if amount < raw else 0
	var destroyed := false
	if target is Gate3D:
		target.take_damage(amount)
	else:
		destroyed = SiegeTarget3D.damage(target, amount)
	if amount > 0 and before > amount and is_instance_valid(target) and _hp(target) == before - amount:
		Art.brace(enemy, target)
	return destroyed


static func _hp(target: Node3D) -> int:
	return target.current_hp if target is Gate3D else SiegeTarget3D.current_hp(target)
