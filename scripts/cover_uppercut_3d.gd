extends Node

const KIND := "cover_uppercut"
const CONTACT := preload("res://scripts/melee_contact_3d.gd")
const PATH := preload("res://scripts/path_snare_3d.gd")
const FX := preload("res://scripts/vfx/skill_cover_uppercut.gd")

var warrior: MercenaryActor3D
var ally: MercenaryActor3D
var remaining: float
var _born: int
var _absorbers: float
var _hurt := false


static func _warrior(actor: Variant) -> bool:
	return CONTACT.melee(actor) and actor.current_hp > 0 and actor.merc_data.merc_class == MercenaryData.MercClass.WARRIOR \
		and actor.state != MercenaryActor3D.MercState.RETREAT and not ElementSkills3D.is_stunned(actor) \
		and actor._model3d != null and actor._model3d.has_strikes() and actor._model3d._rig.get("kind") == "axe"


static func _clear(a: Node3D, b: Node3D, reach: float) -> bool:
	var offset := b.global_position - a.global_position
	var d2 := offset.slide(Vector3.UP).length_squared()
	return d2 > 0.000001 and d2 <= reach * reach and absf(offset.y) <= CONTACT.HEIGHT_EPSILON \
		and a.get_world_3d() == b.get_world_3d() and PATH.path_open(a, a.global_position, b.global_position)


static func _line(actor: MercenaryActor3D, enemy: EnemyActor3D, friend: MercenaryActor3D) -> bool:
	if not CONTACT.ground_enemy(enemy) or enemy.current_hp <= 0 or enemy.state != EnemyActor3D.EnemyState.ATTACK \
			or enemy._is_ranged() or enemy.role == MonsterRoles3D.Role.SIEGE or enemy.is_charging() \
			or enemy.attack_range <= 0.0 or enemy.attack_range > EnemyActor3D.ATTACK_RANGE \
			or is_instance_valid(enemy._shadow_decoy) or enemy._panic_left > 0.0 or ElementSkills3D.is_stunned(enemy) \
			or (enemy._specials != null and not enemy._specials.active.is_empty()):
		return false
	if not is_instance_valid(friend) or friend != enemy._target or friend == actor or not friend.is_inside_tree() \
			or friend.is_queued_for_deletion() or not friend.is_in_group(&"mercenaries_3d") or friend.merc_data == null \
			or not friend.alive or friend.current_hp <= 0 or friend.on_wall or friend.global_position.y > 2.0 \
			or friend.get_defense_zone() != actor.get_defense_zone() or not enemy._can_hit(friend) or not enemy._can_hit(actor):
		return false
	return _clear(actor, enemy, minf(actor._attack_range(enemy), enemy.attack_range)) \
		and _clear(enemy, friend, enemy.attack_range) and _clear(actor, friend, EnemyActor3D.ATTACK_RANGE)


static func _candidate(actor: MercenaryActor3D, enemy: EnemyActor3D) -> MercenaryActor3D:
	if not is_instance_valid(enemy) or enemy._uppercut != null or not is_instance_valid(enemy._target):
		return null
	if (is_instance_valid(actor._order_target) and actor._order_target != enemy) \
			or (is_instance_valid(actor._focus_target) and actor._focus_target != enemy):
		return null
	var friend := enemy._target as MercenaryActor3D
	if friend == null or friend.merc_data == null or friend.current_hp * actor.merc_data.max_hp >= actor.current_hp * friend.merc_data.max_hp:
		return null
	return friend if _line(actor, enemy, friend) else null


static func choose(actor: MercenaryActor3D) -> EnemyActor3D:
	if not _warrior(actor) or actor.get_tree().paused or actor.art_lock > 0.0 \
			or actor.state not in [MercenaryActor3D.MercState.ATTACK, MercenaryActor3D.MercState.DRAFTED]:
		return null
	var best: EnemyActor3D
	var fraction := INF
	for unit in EnemyGrid3D.near(actor.get_tree(), actor.global_position, EnemyActor3D.ATTACK_RANGE):
		var enemy := unit as EnemyActor3D
		var friend := _candidate(actor, enemy)
		if friend == null:
			continue
		var hp := float(friend.current_hp) / friend.merc_data.max_hp
		if hp < fraction or (hp == fraction and enemy._attack_cd < best._attack_cd):
			fraction = hp
			best = enemy
	return best


static func preferred(actor: MercenaryActor3D, slots: Array, lead: float) -> EnemyActor3D:
	for i in range(slots.size() - 1, -1, -1):
		var s: Dictionary = slots[i]
		var kind: String = s.def.get("kind", "")
		if kind in ["passive", "trigger"] or float(actor._skill_cds.get(s.id, 0.0)) > lead + 0.00001:
			continue
		if kind == KIND:
			var enemy := choose(actor)
			FX.pose(actor._model3d, enemy != null)
			if enemy != null:
				actor._face_towards(enemy.global_position, 1.0)
			return enemy
		break
	return null


static func strike(def: Dictionary, actor: Node3D, target: Node3D, power: int) -> int:
	if not _warrior(actor) or not actor._model3d.released_now() or actor.get_tree().paused or actor.art_lock > 0.0 \
			or actor.state not in [MercenaryActor3D.MercState.ATTACK, MercenaryActor3D.MercState.DRAFTED]:
		return 0
	var enemy := target as EnemyActor3D
	var friend := _candidate(actor, enemy)
	if friend == null:
		return 0
	FX.pose(actor._model3d, true)
	var point: Vector3 = actor._model3d.tip_position()
	Runes3D.Combat.direct(def.get("rune_action", {}), enemy, maxi(1, roundi(power * float(def.power))), null, Callable(), actor)
	if is_instance_valid(enemy) and enemy.get_meta(&"rune_missed", false):
		return -1
	if not _warrior(actor):
		return 1
	FX.lift(actor, point)
	if not is_instance_valid(enemy) or enemy._uppercut != null or not is_instance_valid(friend) or not _line(actor, enemy, friend):
		return 1
	var guard := new()
	guard.name = &"CoverUppercut"
	guard.warrior = actor
	guard.ally = friend
	guard.remaining = def.duration
	guard._born = Engine.get_physics_frames()
	guard.process_mode = Node.PROCESS_MODE_PAUSABLE
	guard.process_physics_priority = -10
	enemy._uppercut = guard
	enemy.add_child(guard)
	for body in [actor, friend, enemy]:
		body.death_started.connect(guard.clear.unbind(1), CONNECT_ONE_SHOT)
		if body != enemy:
			body.tree_exiting.connect(guard.clear, CONNECT_ONE_SHOT)
	return 1


func _active(enemy: EnemyActor3D) -> bool:
	return remaining > 0.00001 and not is_queued_for_deletion() and _warrior(warrior) \
		and is_instance_valid(ally) and _line(warrior, enemy, ally)


func _physics_process(delta: float) -> void:
	if Engine.get_physics_frames() != _born:
		remaining -= delta
	if not _active(get_parent()):
		clear()


func take(enemy: EnemyActor3D) -> Node:
	var recipient: Node = enemy._target
	if not get_tree().paused and _active(enemy):
		recipient = warrior
		_absorbers = _shields()
		warrior.hit_taken.connect(_received, CONNECT_ONE_SHOT)
		enemy._face_towards(warrior.global_position, 1.0)
	clear()
	return recipient


func _received(_amount: int) -> void:
	_hurt = true


func _shields() -> float:
	var state: Dictionary = warrior.get_meta(&"rune_state", {})
	return warrior.tactic_shield + float(warrior.get_meta(ImmortalKnight3D.SHIELD_META, 0.0)) \
		+ float(state.get("shell", 0)) + float(state.get("glass", 0))


func react(enemy: EnemyActor3D) -> void:
	if not is_instance_valid(warrior) or not warrior.is_inside_tree():
		return
	if warrior.hit_taken.is_connected(_received):
		warrior.hit_taken.disconnect(_received)
	if not warrior.get_meta(&"rune_missed", false) and (_hurt or _shields() < _absorbers):
		FX.block(warrior, enemy)


func clear() -> void:
	_detach()
	queue_free()


func _detach() -> void:
	var enemy := get_parent() as EnemyActor3D
	if enemy != null and enemy._uppercut == self:
		enemy._uppercut = null
	remaining = 0.0


func _exit_tree() -> void:
	_detach()
