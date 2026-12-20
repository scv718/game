extends Node

const FX := preload("res://scripts/vfx/skill_weakness_fracture.gd")
const MARK := ^"WeaknessFracture"
const MELEE := preload("res://scripts/melee_contact_3d.gd")

var source_id: int
var direction: Vector3
var remaining: float
var minimum_dot: float
var multiplier: float
var _duration: float
var _born: int
var _busy := true
var stroke: MeshInstance3D


static func _engaged(ally: MercenaryActor3D) -> bool:
	if ally.velocity.slide(Vector3.UP).length_squared() > 0.0001 or ally.art_lock > 0.0:
		return false
	if ally.drafted:
		if ally.state != MercenaryActor3D.MercState.DRAFTED:
			return false
		if ally._order_target != null:
			return ally._order_target == ally._target
		return ally._draft_arrived and ally._drafted_target_ok(ally._target)
	return ally.state == MercenaryActor3D.MercState.ATTACK


static func partner(caster: Node3D, required: Node3D = null) -> MercenaryActor3D:
	if not MELEE.melee(caster) or caster.merc_data.merc_class != MercenaryData.MercClass.ROGUE or caster.get_tree().paused:
		return null
	var best: MercenaryActor3D
	var nearest := INF
	for ally in caster.get_tree().get_nodes_in_group(&"mercenaries_3d"):
		if ally == caster or not MELEE.melee(ally) or not MELEE.ground_enemy(ally._target) or not _engaged(ally):
			continue
		var enemy: Node = ally._target
		if (required != null and enemy != required) or enemy.has_node(MARK):
			continue
		var gap := WorldCoords3D.distance_xz(ally.global_position, enemy.global_position)
		if best != null:
			if is_equal_approx(gap, nearest):
				if ally.get_instance_id() > best.get_instance_id():
					continue
			elif gap > nearest:
				continue
		if MELEE.in_reach(ally, enemy, true) and MELEE.in_reach(caster, enemy):
			nearest = gap
			best = ally
	return best


static func preferred(caster: Node3D, slots: Array, cds: Dictionary) -> Node3D:
	for i in range(slots.size() - 1, -1, -1):
		var slot: Dictionary = slots[i]
		var kind: String = slot.def.get("kind", "")
		if kind in ["passive", "trigger"] or float(cds.get(slot.id, 0.0)) > 0.0:
			continue
		if kind == "weakness_fracture":
			var ally := partner(caster)
			if ally != null:
				return ally._target
		break
	return null


static func strike(def: Dictionary, caster: Node3D, enemy: Node3D, power: int) -> bool:
	if not MELEE.ground_enemy(enemy) or enemy.has_node(MARK) or not MELEE.melee(caster):
		return false
	if caster._model3d != null and caster._model3d.has_strikes() and not caster._model3d.released_now():
		return false
	var ally := partner(caster, enemy)
	if ally == null:
		return false
	# 동기 피격 신호가 중첩돼도 한 자리만 예약한다. 생존과 체력 감소를 확인한 뒤 활성화한다.
	var mark := new()
	mark.name = &"WeaknessFracture"
	mark.source_id = caster.get_instance_id()
	mark.direction = (ally.global_position - enemy.global_position).slide(Vector3.UP).normalized()
	mark.minimum_dot = cos(deg_to_rad(float(def.half_angle)))
	mark.multiplier = float(def.bonus)
	mark._duration = float(def.duration)
	mark._born = Engine.get_physics_frames()
	mark.process_physics_priority = -5
	enemy.add_child(mark)
	FX.stab(caster, enemy)
	var hp: int = enemy.current_hp
	Runes3D.Combat.direct(def.get("rune_action", {}), enemy, maxi(1, roundi(power * float(def.power))))
	if not is_instance_valid(mark):
		return true
	if not MELEE.ground_enemy(enemy) or enemy.current_hp >= hp or enemy.current_hp <= 0:
		mark._retire()
		return true
	mark.remaining = mark._duration
	mark.stroke = FX.show_mark(mark, enemy, mark.direction)
	mark._busy = false
	return true


## 피해 계산 중 피격 신호가 다시 들어와도 실금이 두 번 터지지 않게 선점한다.
func reserve_basic(attacker: Node3D) -> bool:
	if _busy or remaining <= 0.0 or not MELEE.melee(attacker) or attacker.get_instance_id() == source_id:
		return false
	var enemy := get_parent() as EnemyActor3D
	if not MELEE.ground_enemy(enemy):
		return false
	var incoming := (attacker.global_position - enemy.global_position).slide(Vector3.UP).normalized()
	if incoming.dot(direction) + 0.000001 < minimum_dot or not MELEE.in_reach(attacker, enemy, true):
		return false
	_busy = true
	return true


func finish_basic(damaged: bool) -> void:
	if damaged:
		FX.break_mark(get_parent(), direction)
		_retire()
	else:
		_busy = false


func _retire() -> void:
	_busy = true
	remaining = 0.0
	if is_instance_valid(stroke):
		stroke.hide()
	name = &"SpentWeakness"
	queue_free()


func _physics_process(delta: float) -> void:
	if _busy or Engine.get_physics_frames() == _born:
		return
	remaining = maxf(0.0, remaining - delta)
	if remaining <= 0.00001 or not MELEE.ground_enemy(get_parent()):
		_retire()


func _process(_delta: float) -> void:
	if not _busy and is_instance_valid(stroke):
		FX.track(stroke, get_parent(), direction, _duration - remaining)
