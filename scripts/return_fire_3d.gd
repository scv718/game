extends RefCounted

## 맞불 사격. 적 평타가 실제로 체력을 줄인 틱을 보관하고, 조준한 한 건을 발사 때 다시 확인한다.
const Arrow := preload("res://scripts/return_fire_arrow_3d.gd")
const Ground := preload("res://scripts/melee_contact_3d.gd")
const Sight := preload("res://scripts/path_snare_3d.gd")
const REPORTS := &"return_fire_hits_3d"
const EPS := 0.00001


class Report extends Node:
	var shooter: EnemyActor3D
	var defender: MercenaryActor3D
	var zone: int
	var tick: int
	var age := 0.0

	func _physics_process(delta: float) -> void:
		if Engine.get_physics_frames() != tick:
			age += delta
		if age > float(ElementSkills3D.SKILLS.bow_return_fire.window) + EPS or not shooter.alive \
				or not is_instance_valid(defender) or not defender.alive or not defender.is_inside_tree():
			queue_free()


var report: Report
var slot: Dictionary
var target_id: int


static func _defender(unit: MercenaryActor3D) -> bool:
	return is_instance_valid(unit) and unit.alive and unit.is_inside_tree() and not unit.is_queued_for_deletion() \
		and unit.merc_data != null and not unit.on_wall and unit.global_position.y <= 2.0 \
		and unit.is_in_group(&"mercenaries_3d") and unit.get_defense_zone() != MercenaryData.DefenseZone.NONE \
		and not unit.is_in_group(&"summons_3d") and not unit.is_in_group(&"wall_garrison_3d") \
		and (not unit.is_in_group(&"squad_actors_3d") or unit.get_meta(&"squad_leader", false))


static func _shooter(foe: EnemyActor3D) -> bool:
	return Ground.ground_enemy(foe) and foe.role == MonsterRoles3D.Role.RANGED \
		and str(foe.get_meta(&"tier", "common")) == "common" and not foe.is_in_group(&"ghosts_3d")


## 적 일반 원거리의 직접 피해 직후에만 호출된다. 같은 발의 룬 피해는 아직 실행되지 않았다.
static func record(foe: EnemyActor3D, unit: MercenaryActor3D) -> void:
	if not _shooter(foe) or not _defender(unit):
		return
	var hit := Report.new()
	hit.process_mode = Node.PROCESS_MODE_PAUSABLE
	hit.process_physics_priority = -20
	hit.shooter = foe
	hit.defender = unit
	hit.zone = unit.get_defense_zone()
	hit.tick = Engine.get_physics_frames()
	foe.add_child(hit)
	hit.add_to_group(REPORTS)
	# 분리했다가 같은 인스턴스를 다시 붙여도 지난 장면의 기록은 되살아나지 않는다.
	foe.tree_exiting.connect(hit.queue_free, CONNECT_ONE_SHOT)
	unit.tree_exiting.connect(hit.queue_free, CONNECT_ONE_SHOT)


static func _visible(hit: Report, archer: MercenaryActor3D, window: float) -> bool:
	if not is_instance_valid(hit) or hit.is_queued_for_deletion() or not hit.is_inside_tree() \
			or hit.age > window + EPS or hit.zone != archer.get_defense_zone() \
			or not is_instance_valid(hit.defender) or not _defender(hit.defender) or hit.defender.get_defense_zone() != hit.zone:
		return false
	var foe := hit.shooter
	return is_instance_valid(foe) and _shooter(foe) and foe.get_world_3d() == archer.get_world_3d() \
		and hit.defender.get_world_3d() == archer.get_world_3d() \
		and WorldCoords3D.distance_xz(archer.global_position, foe.global_position) <= archer._attack_range(foe) \
		and Sight.path_open(archer, archer.global_position, foe.global_position)


static func begin(archer: MercenaryActor3D, slots: Array) -> RefCounted:
	if not _defender(archer) or archer.merc_data.merc_class != MercenaryData.MercClass.ARCHER \
			or archer.get_tree().paused or not is_instance_valid(archer._target):
		return null
	var skill: Dictionary
	for i in range(slots.size() - 1, -1, -1):
		var s: Dictionary = slots[i]
		if s.def.get("kind") in ["passive", "trigger"] or float(archer._skill_cds.get(s.id, 0.0)) > 0.0:
			continue
		if s.def.get("kind") != "return_fire":
			return null
		skill = s
		break
	if skill.is_empty():
		return null
	var best: Report
	var nearest := INF
	for hit: Report in archer.get_tree().get_nodes_in_group(REPORTS):
		if (best != null and hit.tick < best.tick) or not _visible(hit, archer, skill.def.window):
			continue
		var d := WorldCoords3D.distance_xz(archer.global_position, hit.shooter.global_position)
		if best == null or hit.tick > best.tick or d < nearest - EPS or (absf(d - nearest) <= EPS \
				and hit.shooter.get_instance_id() < best.shooter.get_instance_id()):
			best = hit
			nearest = d
	if best == null:
		return null
	var aim := new()
	aim.slot = skill
	aim.report = best
	aim.target_id = archer._target.get_instance_id()
	return aim


func valid(archer: MercenaryActor3D) -> bool:
	return _defender(archer) and archer.merc_data.merc_class == MercenaryData.MercClass.ARCHER \
		and is_instance_valid(archer._target) and archer._target.get_instance_id() == target_id \
		and float(archer._skill_cds.get(slot.id, 0.0)) <= 0.0 and not archer.get_tree().paused \
		and is_instance_valid(report) and _visible(report, archer, slot.def.window)


func release(archer: MercenaryActor3D, target: Node3D, def: Dictionary, damage: int) -> bool:
	if not valid(archer) or target != report.shooter:
		return false
	if archer._model3d != null and archer._model3d.has_strikes() and not archer._model3d.released_now():
		return false
	return Arrow.shoot(archer, report.shooter, def, damage)
