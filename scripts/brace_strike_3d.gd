extends Node3D

## 버팀 일격. 한 전사에게 자기 무기로 친 상대 한 명의 다음 근접 체력 피해만 맡는다.
const MELEE := preload("res://scripts/melee_contact_3d.gd")
const FX := preload("res://scripts/vfx/skill_brace_strike.gd")
const POSE := preload("res://scripts/vfx/brace_strike_pose.gd")
const KIND := "brace_strike"

var source: EnemyActor3D
var remaining: float
var _fraction: float
var _born: int
var _indicator: MeshInstance3D


static func _can_strike(caster: Node3D, enemy: Node3D, def: Dictionary) -> bool:
	if not MELEE.melee(caster) or caster.merc_data.merc_class != MercenaryData.MercClass.WARRIOR \
			or caster.get_tree().paused or caster.current_hp <= 0 or caster.art_lock > 0.0 \
			or caster._brace_guard != null or caster._target != enemy:
		return false
	if caster.state not in [MercenaryActor3D.MercState.ATTACK, MercenaryActor3D.MercState.DRAFTED]:
		return false
	if caster.drafted and is_instance_valid(caster._order_target) and caster._order_target != enemy:
		return false
	if WorldCoords3D.distance_xz(caster.global_position, caster.defense_point) > float(def.radius):
		return false
	# 적이 추격 중이거나 사거리 여유만으로 공격 상태를 유지할 때는 자루를 내밀지 않는다.
	return MELEE.ground_enemy(enemy) and enemy.current_hp > 0 and enemy.pressure_target() == caster \
		and MELEE.in_reach(caster, enemy)


## 모션만 미리 고른다. 실제 선별과 자원 사용은 평소 무기 적중 때 다시 결정한다.
static func prepare(caster: MercenaryActor3D, slots: Array, lead: float) -> bool:
	var ready := false
	for i in range(slots.size() - 1, -1, -1):
		var slot: Dictionary = slots[i]
		var kind := str(slot.def.get("kind", ""))
		if kind in ["trigger", "passive"] or float(caster._skill_cds.get(slot.id, 0.0)) > lead + 0.00001:
			continue
		ready = kind == KIND and _can_strike(caster, caster._target, slot.def)
		break
	var model := caster._model3d
	if ready or (model != null and model.has_strikes() and model._player.current_animation.begins_with(POSE.PREFIX)):
		POSE.select(model, ready)
	return ready


static func strike(def: Dictionary, caster: Node3D, enemy: Node3D, power: int) -> int:
	if not _can_strike(caster, enemy, def):
		return 0
	var model: MercModel3D = caster._model3d
	if model != null and model.has_strikes():
		if not model.released_now():
			return 0
		POSE.select(model, true)
	elif caster._attack_cd <= 0.0:
		# 별도 표식이 없는 외형은 공격 차례에서 평타 주기를 시작한 뒤에만 친다.
		return 0
	FX.knock(caster, enemy)
	Runes3D.Combat.direct(def.get("rune_action", {}), enemy, maxi(1, roundi(power * float(def.power))))
	# 처치도 타격 1회다. 죽거나 동기 피격 신호에서 제거된 상대에게는 버팀을 걸지 않는다.
	if not MELEE.ground_enemy(enemy) or enemy.current_hp <= 0 or not MELEE.melee(caster) \
			or caster.state == MercenaryActor3D.MercState.RETREAT:
		return 1
	var guard := new()
	guard.name = &"BraceStrike"
	guard.source = enemy
	guard.remaining = def.duration
	guard._fraction = def.reduction
	guard._born = Engine.get_physics_frames()
	guard.process_mode = Node.PROCESS_MODE_PAUSABLE
	guard.process_physics_priority = -10
	caster._brace_guard = guard
	caster.add_child(guard)
	enemy.tree_exiting.connect(guard.clear, CONNECT_ONE_SHOT)
	enemy.death_started.connect(guard.clear.unbind(1), CONNECT_ONE_SHOT)
	caster.death_started.connect(guard.clear.unbind(1), CONNECT_ONE_SHOT)
	guard._indicator = FX.ready_mark(guard, caster, enemy)
	return 1


func _active() -> bool:
	var caster := get_parent() as MercenaryActor3D
	return remaining > 0.00001 and MELEE.melee(caster) and caster._brace_guard == self \
		and caster.state != MercenaryActor3D.MercState.RETREAT and MELEE.ground_enemy(source) \
		and source.current_hp > 0 and caster.get_world_3d() == source.get_world_3d()


## 물약·룬·전술 방패·갑주가 모두 처리한 뒤, 실제 체력 차감 직전에만 호출한다.
func reduce(attacker: EnemyActor3D, amount: int) -> int:
	if not _active():
		clear()
		return amount
	if attacker != source or attacker._is_ranged() or attacker.role == MonsterRoles3D.Role.SIEGE \
			or attacker.attack_range > EnemyActor3D.ATTACK_RANGE or get_tree().paused:
		return amount
	var caster := get_parent() as MercenaryActor3D
	var reduced := maxi(1, roundi(amount * (1.0 - _fraction)))
	# 최소 1 피해와 반올림, 과잉 피해로 체력 차이가 없으면 막기 성공을 표시하지 않는다.
	if reduced >= mini(amount, caster.current_hp):
		return amount
	clear()  # hit_taken에서 같은 틱에 추가 공격을 받아도 한 번만 쓴다.
	FX.block(caster, attacker)
	return reduced


func _physics_process(delta: float) -> void:
	if Engine.get_physics_frames() != _born:
		remaining -= delta
	if not _active():
		clear()
		return
	FX.follow(_indicator, get_parent(), source, remaining)


func clear() -> void:
	if not is_queued_for_deletion():
		_detach()
		hide()
		queue_free()


func _detach() -> void:
	var caster := get_parent() as MercenaryActor3D
	if caster != null and caster._brace_guard == self:
		caster._brace_guard = null
	remaining = 0.0


func _exit_tree() -> void:
	_detach()
