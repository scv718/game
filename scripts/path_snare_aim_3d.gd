extends RefCounted

## 길목 멈춤살은 조준하는 동안에만 선두를 추적한다. 탄두와 덫은 발사 후 같은 월드 좌표를 쓴다.
const GROUND := preload("res://scripts/eclipse_approach_3d.gd")
const FIELD := preload("res://scripts/path_snare_3d.gd")
const ART := preload("res://scripts/vfx/skill_path_snare.gd")
const UP := Vector3.UP
const EPS := 0.00001

var slot: Dictionary
var foe: EnemyActor3D
var point: Vector3
var left: float
var last_tick := -1
var _guide: MeshInstance3D


static func fallback_target(caster: MercenaryActor3D) -> Node3D:
	var current := caster._target as Node3D
	if is_instance_valid(current) and not current.is_queued_for_deletion() \
			and FIELD.path_open(caster, caster.global_position, current.global_position):
		return current
	if is_instance_valid(caster._focus_target) or is_instance_valid(caster._order_target):
		return null
	var origin := caster.global_position
	for enemy in RangedSkills3D.enemies_in_range(caster.get_tree(), origin, caster._attack_range()):
		if WorldCoords3D.distance_xz(origin, enemy.global_position) <= caster._attack_range(enemy) \
				and FIELD.path_open(caster, origin, enemy.global_position):
			return enemy
	return null


static func begin(caster: MercenaryActor3D, slots: Array) -> RefCounted:
	var chosen: Dictionary
	for i in range(slots.size() - 1, -1, -1):
		var candidate: Dictionary = slots[i]
		if candidate.def.get("kind", "") in ["passive", "trigger"] or float(caster._skill_cds.get(candidate.id, 0.0)) > 0.0:
			continue
		if candidate.def.get("kind", "") != "path_snare":
			return null
		chosen = candidate
		break
	if chosen.is_empty() or not FIELD.available(caster):
		return null
	var aim := new()
	aim.slot = chosen
	aim.left = chosen.def.windup
	var best := INF
	var allies := caster.get_tree().get_nodes_in_group(&"mercenaries_3d")
	for e in EnemyGrid3D.near(caster.get_tree(), caster.global_position, caster._attack_range()):
		if not e is EnemyActor3D:
			continue
		var time: float = aim._candidate(caster, e, allies)
		if is_inf(time):
			continue
		if time < best - EPS or (absf(time - best) <= EPS and e.get_instance_id() < aim.foe.get_instance_id()):
			aim.foe = e
			best = time
	if aim.foe == null:
		return null
	aim.point = aim._predicted(aim.foe)
	if caster._model3d != null:
		caster._model3d.cancel_windup()
		caster._model3d.play_attack(caster._get_attack_interval())
	aim._guide = ART.guide(caster, aim.point, chosen.def.radius)
	return aim


## 사선에 스쳐 지나가는 적을 고르지 않는다. 현재 속도로 계속 가면 근접 사거리 안에 닿아야 한다.
func _arrival(e: EnemyActor3D, dest: Vector3) -> float:
	var offset := (dest - e.global_position).slide(UP)
	var motion := e.velocity.slide(UP)
	var axis := motion.normalized()
	var along := offset.dot(axis)
	var reach := float(e.attack_range)
	if along <= 0.0 or along < 0.8 * offset.length() or offset.length_squared() <= reach * reach:
		return INF
	var miss := offset.length_squared() - along * along
	if miss > reach * reach:
		return INF
	var seconds := (along - sqrt(maxf(0.0, reach * reach - miss))) / motion.length()
	# 근접 거리에서 멈춰도 줄을 밟기 전에 멈추는 경우는 제외한다.
	if seconds + EPS < left + float(slot.def.lead) - float(slot.def.radius) / motion.length():
		return INF
	return seconds


func _predicted(e: EnemyActor3D) -> Vector3:
	return WorldCoords3D.flatten(e.global_position + e.velocity * (left + float(slot.def.lead)))


func _candidate(caster: MercenaryActor3D, e: EnemyActor3D, allies: Array) -> float:
	if not GROUND.eligible(e, caster.global_position.y) or e.get_world_3d() != caster.get_world_3d():
		return INF
	if e.state not in [EnemyActor3D.EnemyState.MOVE, EnemyActor3D.EnemyState.ATTACK] or e.is_fleeing() \
			or is_instance_valid(e._shadow_decoy) or ElementSkills3D.is_stunned(e) or e.velocity.slide(UP).length_squared() < 0.01:
		return INF
	var reach := caster._attack_range(e)
	if WorldCoords3D.distance_xz(caster.global_position, e.global_position) > reach:
		return INF
	var predicted := _predicted(e)
	if WorldCoords3D.distance_xz(caster.global_position, predicted) > reach:
		return INF
	var time := _arrival(e, caster.defense_point)
	if not is_inf(time) and not FIELD.path_open(caster, e.global_position, caster.defense_point):
		time = INF
	for ally in allies:
		if not ally is MercenaryActor3D or not ally.alive or ally.is_queued_for_deletion() or ally.on_wall \
				or ally.merc_data == null or not ally.merc_data.is_ranged() or ally.get_world_3d() != caster.get_world_3d() \
				or absf(ally.global_position.y - e.global_position.y) > 0.1:
			continue
		if e.state == EnemyActor3D.EnemyState.ATTACK and e._target != ally:
			continue
		var approach := _arrival(e, ally.global_position)
		if approach < time and FIELD.path_open(caster, e.global_position, ally.global_position):
			time = approach
	if is_inf(time) or not FIELD.path_open(caster, caster.global_position, e.global_position) \
			or not FIELD.path_open(caster, e.global_position, predicted) or not FIELD.path_open(caster, caster.global_position, predicted):
		return INF
	if not FIELD.floor_clear(caster, predicted, true, slot.def.radius):
		return INF
	return time


func valid(caster: MercenaryActor3D) -> bool:
	return FIELD.available(caster) and is_instance_valid(foe) and float(caster._skill_cds.get(slot.id, 0.0)) <= 0.0 \
		and not is_inf(_candidate(caster, foe, caster.get_tree().get_nodes_in_group(&"mercenaries_3d")))


func advance(caster: MercenaryActor3D) -> bool:
	var frame := Engine.get_physics_frames()
	if last_tick >= 0 and last_tick != frame:
		left = maxf(0.0, left - caster.get_physics_process_delta_time())
		if left < EPS:
			left = 0.0
	last_tick = frame
	if not valid(caster):
		return false
	point = _predicted(foe)
	caster._face_towards(point, 1.0)
	if caster._model3d != null:
		caster._model3d.aim_shot(left)
	ART.sight(_guide, caster.global_position, point, slot.def.radius, 1.0 - left / float(slot.def.windup))
	return true


func release(caster: MercenaryActor3D, def: Dictionary, power: int) -> bool:
	if slot.def != def or left > 0.0 or last_tick != Engine.get_physics_frames():
		return false
	if caster._model3d != null and not caster._model3d.released_now():
		return false
	return FIELD.launch(caster, point, def, power)


func clear() -> void:
	if is_instance_valid(_guide):
		_guide.hide()
		_guide.queue_free()
