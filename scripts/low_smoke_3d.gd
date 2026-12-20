extends Node3D

## 설치 전에는 지면을 다시 읽고, 실제 단검 표식에서 지점을 넘긴 뒤 즉시 준비 동작을 해제한다.
const Field := preload("res://scripts/low_smoke_field_3d.gd")
const Body := preload("res://scripts/melee_contact_3d.gd")
const Sight := preload("res://scripts/path_snare_3d.gd")
const Art := preload("res://scripts/vfx/skill_low_smoke.gd")
const State := MercenaryActor3D.MercState
const KIND := "low_smoke"
const EPS := 0.00001

var ally: MercenaryActor3D
var remaining: float
var _slot: Dictionary
var _post: bool
var _focus: int
var _tick: int
var _released := false
var _toss: MeshInstance3D
var _origin: Vector3


static func _eligible(caster: MercenaryActor3D, post: bool) -> bool:
	if not Field.ground_ally(caster) or caster.merc_data.merc_class != MercenaryData.MercClass.ROGUE \
			or caster.art_lock > 0.0 or caster.get_tree().paused or caster._attack_cd > 0.0 \
			or ElementSkills3D.is_stunned(caster) or not caster.velocity.is_zero_approx() \
			or caster._model3d == null or not caster._model3d.has_strikes() or is_instance_valid(caster._wedge):
		return false
	if post:
		return (caster.state == State.IDLE or (caster.drafted and caster._draft_arrived and caster.state == State.DRAFTED)) \
			and not is_instance_valid(caster._target) and not is_instance_valid(caster._order_target) and not is_instance_valid(caster._focus_target)
	return caster.state in [State.ATTACK, State.DRAFTED] and is_instance_valid(caster._target) \
		and (not caster.drafted or caster._draft_arrived or caster._order_target == caster._target)


static func _choice(caster: MercenaryActor3D, slots: Array, post: bool) -> Dictionary:
	for i in range(slots.size() - 1, -1, -1):
		var s: Dictionary = slots[i]
		if s.def.get("kind") in ["trigger", "passive"] or float(caster._skill_cds.get(s.id, 0.0)) > EPS:
			continue
		if s.def.get("kind") == KIND:
			return s
		if not post:
			break
	return {}


static func _open(caster: MercenaryActor3D, unit: MercenaryActor3D, def: Dictionary) -> bool:
	if not Field.ground_ally(unit) or unit.get_world_3d() != caster.get_world_3d() \
			or unit.get_defense_zone() != caster.get_defense_zone() \
			or absf(unit.global_position.y - caster.global_position.y) > Body.HEIGHT_EPSILON \
			or WorldCoords3D.distance_xz(unit.global_position, caster.global_position) > float(def.reach) + EPS:
		return false
	var hit := unit.get_node_or_null(^"LowSmokeHit") as Field.Hit
	if hit == null or hit.is_queued_for_deletion() or hit.zone != unit.get_defense_zone() or hit.age > float(def.window) + EPS:
		return false
	var point := WorldCoords3D.flatten(unit.global_position)
	return Sight.floor_clear(caster, point, false) and Sight.path_open(caster, caster.global_position, point)


static func _pick(caster: MercenaryActor3D, def: Dictionary) -> MercenaryActor3D:
	var best: MercenaryActor3D
	var recent := -1
	var nearest := INF
	for hit: Field.Hit in caster.get_tree().get_nodes_in_group(Field.HITS):
		if hit.tick < recent or hit.is_queued_for_deletion():
			continue
		var unit := hit.get_parent() as MercenaryActor3D
		if not _open(caster, unit, def):
			continue
		var d := WorldCoords3D.distance_xz(unit.global_position, caster.global_position)
		if hit.tick > recent or d < nearest - EPS or (absf(d - nearest) <= EPS and unit.get_instance_id() < best.get_instance_id()):
			best = unit
			nearest = d
			recent = hit.tick
	return best


static func at_post(caster: MercenaryActor3D, slots: Array) -> Dictionary:
	var chosen := _choice(caster, slots, true)
	if chosen.is_empty() or not _eligible(caster, true):
		return {}
	if is_instance_valid(caster._smoke_aim):
		return chosen
	var target := _pick(caster, chosen.def)
	if target == null:
		return {}
	for foe in EnemyGrid3D.near(caster.get_tree(), caster.global_position, caster._attack_range()):
		if Body.ground_enemy(foe) and Body.in_reach(caster, foe):
			return {}
	return chosen.merged({"smoke_target":target})


static func take_turn(caster: MercenaryActor3D, slots: Array, post: bool) -> bool:
	var aim = caster._smoke_aim
	var s := _choice(caster, slots, post)
	if s.is_empty() or not _eligible(caster, post):
		if is_instance_valid(aim):
			aim._cancel()
		return false
	var focus := 0 if post else caster._target.get_instance_id()
	if not is_instance_valid(aim):
		var target: MercenaryActor3D = s.get("smoke_target") if post else _pick(caster, s.def)
		if not is_instance_valid(target):
			return false
		aim = new()
		aim._start(caster, s, target, focus, post)
	elif aim._post != post or focus != aim._focus or aim._slot.id != s.id \
			or not is_instance_valid(aim.ally) or not _open(caster, aim.ally, s.def):
		aim._cancel()
		return false
	return aim._advance(caster)


func _start(caster: MercenaryActor3D, s: Dictionary, target: MercenaryActor3D, focus: int, post: bool) -> void:
	_slot = s
	ally = target
	_post = post
	_focus = focus
	_tick = Engine.get_physics_frames()
	remaining = s.def.windup
	name = &"LowSmokeAim"
	process_mode = Node.PROCESS_MODE_PAUSABLE
	process_physics_priority = 12
	top_level = true
	caster.add_child(self)
	caster._smoke_aim = self
	caster._model3d.cancel_windup()
	caster._model3d.play_attack(caster._get_attack_interval())
	_toss = Art.pouch(self)


func _advance(caster: MercenaryActor3D) -> bool:
	var frame := Engine.get_physics_frames()
	if frame != _tick:
		remaining = maxf(0.0, remaining - caster.get_physics_process_delta_time())
		_tick = frame
	var point := WorldCoords3D.flatten(ally.global_position)
	if caster != ally:
		caster._face_towards(point, 1.0)
	caster._model3d.aim_shot(remaining)
	if remaining > EPS:
		var u := 1.0 - remaining / float(_slot.def.windup)
		if u <= 0.24:
			_origin = caster._model3d.tip_position()
		Art.toss(_toss, _origin, point, u)
		return true
	_released = true
	var used := ElementSkills3D._try_cast_slots([_slot], caster.merc_data, caster._skill_cds, caster.global_position,
			caster._get_attack_damage(), caster._attack_range(), caster.get_parent(), caster)
	if used.is_empty():
		_cancel()
		return false
	caster.last_skill = used
	caster._attack_cd = Runes3D.Combat.next_wait(caster, caster._get_attack_interval())
	caster.attack_performed.emit(null)
	return true


static func plant(caster: Node3D, def: Dictionary) -> int:
	if not caster is MercenaryActor3D or not is_instance_valid(caster._smoke_aim):
		return 0
	var aim = caster._smoke_aim
	if not aim._released or aim._slot.def != def or not caster._model3d.released_now() \
			or not is_instance_valid(aim.ally) or not _open(caster, aim.ally, def):
		return 0
	caster._smoke_aim = null
	aim.hide()
	aim.queue_free()
	Field.place(caster, WorldCoords3D.flatten(aim.ally.global_position), def)
	return 1


func _physics_process(_delta: float) -> void:
	# 이동·후퇴·집결 등으로 차례가 끊어지면 대기와 명령을 그대로 둔다.
	if not is_queued_for_deletion() and _tick != Engine.get_physics_frames():
		_cancel()


func _cancel() -> void:
	_clear()
	hide()
	queue_free()


func _clear() -> void:
	var caster := get_parent() as MercenaryActor3D
	if is_instance_valid(caster) and caster._smoke_aim == self:
		caster._smoke_aim = null
		if is_instance_valid(caster._model3d):
			caster._model3d.cancel_aim_shot()


func _exit_tree() -> void:
	_clear()
