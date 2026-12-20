extends Node3D

## 보호 대상 아래의 고정 지면 한 줄이다. 도적은 설치 시점까지만 준비 동작을 소유한다.
const Plan := preload("res://scripts/retreat_wedge_plan_3d.gd")
const FX := preload("res://scripts/vfx/skill_retreat_wedge.gd")
const Body := preload("res://scripts/melee_contact_3d.gd")
const Ground := preload("res://scripts/path_snare_3d.gd")
const State := MercenaryActor3D.MercState
const KIND := "retreat_wedge"
const EPS := 0.00001

var plan: Plan
var planted := false
var remaining: float
var triggered: Array[int] = []
var _slot: Dictionary
var _caster: MercenaryActor3D
var _at_post: bool
var _focus: int
var _last_tick: int
var _previous := {}
var _slowed := {}
var _line: MeshInstance3D
var _released := false


static func _choice(caster: MercenaryActor3D, slots: Array, post: bool) -> Dictionary:
	for i in range(slots.size() - 1, -1, -1):
		var s: Dictionary = slots[i]
		var kind: String = s.def.get("kind", "")
		if kind in ["passive", "trigger"] or float(caster._skill_cds.get(s.id, 0.0)) > EPS:
			continue
		if kind == KIND:
			return s
		# 제자리에는 공격 표적이 없다. 교전 중이면 높은 칸의 공격 기술을 우선한다.
		if not post:
			break
	return {}


static func _able(caster: MercenaryActor3D, post: bool) -> bool:
	if not Body.melee(caster) or caster.current_hp <= 0 or caster.art_lock > 0.0 or caster.get_tree().paused \
			or caster.merc_data.merc_class != MercenaryData.MercClass.ROGUE or ElementSkills3D.is_stunned(caster) \
			or caster._model3d == null or not caster._model3d.has_strikes() or not caster.velocity.is_zero_approx():
		return false
	if post:
		return (caster.state == State.IDLE or (caster.drafted and caster._draft_arrived and caster.state == State.DRAFTED)) \
			and not is_instance_valid(caster._target) and not is_instance_valid(caster._order_target) and not is_instance_valid(caster._focus_target)
	return caster.state in [State.ATTACK, State.DRAFTED] and is_instance_valid(caster._target) \
		and (not caster.drafted or caster._draft_arrived or caster._order_target == caster._target)


static func at_post(caster: MercenaryActor3D, slots: Array) -> Dictionary:
	var chosen := _choice(caster, slots, true)
	if chosen.is_empty() or not _able(caster, true):
		return {}
	var aim: Plan
	if is_instance_valid(caster._wedge):
		aim = caster._wedge.plan
	else:
		aim = Plan.select(caster, chosen.def)
		if aim == null:
			return {}
		for foe in EnemyGrid3D.near(caster.get_tree(), caster.global_position, caster._attack_range()):
			if Body.ground_enemy(foe) and Body.in_reach(caster, foe):
				return {}
	# 유효한 지원 명령만 _attack_step에 보내며 고른 지면을 다시 탐색하지 않는다.
	return chosen.merged({"wedge_plan":aim})


## 제자리 엄호와 교전 중의 지원은 같은 공격 차례와 실제 단검 release 표식을 쓴다.
static func take_turn(caster: MercenaryActor3D, slots: Array, post: bool) -> bool:
	var chosen := _choice(caster, slots, post)
	var line = caster._wedge
	if chosen.is_empty() or not _able(caster, post):
		if is_instance_valid(line):
			line._finish()
		return false
	var focus := 0 if post else caster._target.get_instance_id()
	if not is_instance_valid(line):
		var aim: Plan = chosen.get("wedge_plan") if post else Plan.select(caster, chosen.def)
		if aim == null:
			return false
		line = new()
		line._begin(caster, chosen, aim, post, focus)
	elif line._at_post != post or line._focus != focus or line._slot != chosen or not Plan.backliner(line.plan.ally):
		line._finish()
		return false
	return line._advance(caster)


func _begin(caster: MercenaryActor3D, chosen: Dictionary, aim: Plan, post: bool, focus: int) -> void:
	_slot = chosen
	plan = aim
	_caster = caster
	_at_post = post
	_focus = focus
	_last_tick = Engine.get_physics_frames()
	remaining = chosen.def.windup
	name = &"RetreatWedge"
	top_level = true
	position = plan.point
	process_mode = Node.PROCESS_MODE_PAUSABLE
	process_physics_priority = 12
	plan.ally.add_child(self)
	plan.ally.death_started.connect(_on_death)
	caster._wedge = self
	caster._model3d.cancel_windup()
	caster._model3d.play_attack(caster._get_attack_interval())
	_line = FX.span(self, plan, true)


func _advance(caster: MercenaryActor3D) -> bool:
	var frame := Engine.get_physics_frames()
	if _last_tick != frame:
		remaining = maxf(0.0, remaining - caster.get_physics_process_delta_time())
		_last_tick = frame
	caster._face_towards(plan.point, 1.0)
	if remaining > EPS:
		caster._model3d.aim_shot(remaining)
		FX.prepare(_line, 1.0 - remaining / float(_slot.def.windup))
		return true
	if not plan.ready(caster, _slot.def.radius):
		_finish()
		return false
	caster._model3d.aim_shot(0.0)
	_released = true
	var cast := ElementSkills3D._try_cast_slots([_slot], caster.merc_data, caster._skill_cds, caster.global_position,
			caster._get_attack_damage(), caster._attack_range(), caster.get_parent(), caster)
	if cast.is_empty():
		_finish()
		return false
	caster.last_skill = cast
	caster._attack_cd = caster._get_attack_interval()
	caster.attack_performed.emit(null)
	return true


static func plant(caster: Node3D, def: Dictionary) -> int:
	if not caster is MercenaryActor3D or not is_instance_valid(caster._wedge):
		return 0
	var line = caster._wedge
	if not line._released or line._slot.def != def or not caster._model3d.released_now():
		return 0
	caster._wedge = null
	line._plant()
	return 1


func _plant() -> void:
	planted = true
	_caster = null
	remaining = _slot.def.duration
	_drop_line()
	_line = FX.span(self, plan, false)
	_sample(0.0, false)


func _physics_process(delta: float) -> void:
	if is_queued_for_deletion():
		return
	if not Plan.backliner(plan.ally):
		_finish()
		return
	if not planted:
		# 이동·퇴각 명령으로 이번 차례가 취소되면 다음 공격까지 예고를 붙들지 않는다.
		if _last_tick != Engine.get_physics_frames() or not _able(_caster, _at_post):
			_finish()
		return
	var step := 0.0 if _last_tick == Engine.get_physics_frames() else delta
	_last_tick = Engine.get_physics_frames()
	for id in _slowed.keys():
		var slow: Dictionary = _slowed[id]
		slow.left -= step
		if slow.left <= EPS or not Body.ground_enemy(slow.enemy):
			_release(id)
		else:
			FX.follow(slow.mark, slow.enemy, plan.axis, slow.left)
	if remaining > EPS:
		var ends := plan.extent
		if not Ground.path_open(self, plan.point + plan.side * ends.x, plan.point + plan.side * ends.y):
			if not plan.trim():
				remaining = 0.0
			elif plan.extent != ends:
				_drop_line()
				_line = FX.span(self, plan, false, true)
		if remaining > EPS:
			_sample(step, true)
		remaining = maxf(0.0, remaining - step)
		if remaining <= EPS or triggered.size() >= int(_slot.def.limit):
			remaining = 0.0
			_drop_line()
			_previous.clear()
		else:
			FX.hold(_line, remaining)
	if remaining <= EPS and _slowed.is_empty():
		_finish()


## 매 틱의 시작·끝을 잇는다. 반경 안의 거리나 격자 순서 대신 선분 교차 시각을 정렬한다.
func _sample(delta: float, armed: bool) -> void:
	var current := {}
	var arrivals: Array[Dictionary] = []
	for enemy in EnemyGrid3D.near(get_tree(), plan.point, MonsterRoles3D.HUNT_GIVE_UP + float(_slot.def.width)):
		if not plan.follows(enemy):
			continue
		var id: int = enemy.get_instance_id()
		if triggered.has(id):
			continue
		var now: Vector3 = enemy.global_position
		current[id] = now
		if not armed or not _previous.has(id) or not plan.forward(enemy):
			continue
		var before: Vector3 = _previous[id]
		var distance := (plan.point - before).dot(plan.axis)
		var advance := (now - before).dot(plan.axis)
		if distance <= 0.0 or advance < distance:
			continue
		var t := distance / advance
		var cut := before.lerp(now, t)
		if delta * t > remaining + EPS or not plan.on_strip(cut) or not Ground.path_open(self, before, now) \
				or not Ground.path_open(self, cut, plan.ally.global_position) or not Ground.path_open(self, plan.point, cut):
			continue
		arrivals.append({"enemy":enemy, "id":id, "t":t, "cut":cut})
	_previous = current
	arrivals.sort_custom(func(a, b): return a.id < b.id if a.t == b.t else a.t < b.t)
	for entry in arrivals:
		_catch(entry.enemy, entry.cut)
		if triggered.size() >= int(_slot.def.limit):
			break


func _catch(enemy: EnemyActor3D, at: Vector3) -> void:
	var id := enemy.get_instance_id()
	triggered.append(id)
	enemy.set_eclipse_rate(get_instance_id(), _slot.def.factor)
	var mark := FX.catch_at(self, at, enemy, plan.axis)
	_slowed[id] = {"enemy":enemy, "mark":mark, "left":float(_slot.def.slow)}
	enemy.tree_exiting.connect(_release.bind(id))


func _release(id: int) -> void:
	if not _slowed.has(id):
		return
	var slow: Dictionary = _slowed[id]
	_slowed.erase(id)
	var enemy := slow.enemy as EnemyActor3D
	if is_instance_valid(enemy):
		enemy.set_eclipse_rate(get_instance_id(), 1.0)
		if enemy.tree_exiting.is_connected(_release.bind(id)):
			enemy.tree_exiting.disconnect(_release.bind(id))
	if is_instance_valid(slow.mark):
		slow.mark.hide()
		slow.mark.queue_free()


func _on_death(_unit: Node) -> void:
	_finish()


func _drop_line() -> void:
	if is_instance_valid(_line):
		_line.hide()
		_line.queue_free()
		_line = null


func _clear() -> void:
	if is_instance_valid(_caster) and _caster._wedge == self:
		_caster._wedge = null
		if is_instance_valid(_caster._model3d):
			_caster._model3d.cancel_aim_shot()
	for id in _slowed.keys():
		_release(id)


func _finish() -> void:
	_clear()
	hide()
	queue_free()


func _exit_tree() -> void:
	_clear()
