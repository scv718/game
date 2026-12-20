extends Node

## 수신자 한 명의 군령이다. 군기와 시전자는 지속 시간이나 소비를 소유하지 않는다.
const FX := preload("res://scripts/vfx/skill_iron_standard.gd")
const MELEE := preload("res://scripts/melee_contact_3d.gd")
const ORDER := ^"IronStandardOrder"
const KIND := "iron_standard"
const MIN_ALLIES := 2

var remaining: float
var bonus: float
var _born: int
var _reserved := false
var emblem: MeshInstance3D


static func _able(merc: Variant) -> bool:
	return MELEE.melee(merc) and merc.current_hp > 0 and merc.can_process() and merc.art_lock <= 0.0 \
		and not ElementSkills3D.is_stunned(merc) and not merc.is_in_group(&"summons_3d")


static func _fighting(ally: MercenaryActor3D) -> bool:
	if ally.has_node(ORDER) or ally.velocity.slide(Vector3.UP).length_squared() > 0.0001:
		return false
	if ally.drafted:
		if ally.state != MercenaryActor3D.MercState.DRAFTED:
			return false
		if is_instance_valid(ally._order_target):
			# 새 추격 명령 직후에는 속도가 아직 0이고 직전의 도착 상태가 남을 수 있다.
			return ally._order_target == ally._target and MELEE.ground_enemy(ally._target) \
				and MELEE.in_reach(ally, ally._target)
		return ally._draft_arrived
	return ally.state in [MercenaryActor3D.MercState.ATTACK, MercenaryActor3D.MercState.IDLE, MercenaryActor3D.MercState.ACQUIRE_TARGET]


static func _has_enemy(ally: MercenaryActor3D) -> bool:
	# 신호를 보낼 때는 본래의 사거리를 사용한다. 적을 지정하거나 사거리 유지 상태를 바꾸지 않는다.
	for e in EnemyGrid3D.near(ally.get_tree(), ally.global_position, ally._attack_range()):
		if MELEE.ground_enemy(e) and e.current_hp > 0 and MELEE.in_reach(ally, e):
			return true
	return false


static func _nearer(a: Node3D, b: Node3D, center: Vector3) -> bool:
	var da := WorldCoords3D.distance_xz(a.global_position, center)
	var db := WorldCoords3D.distance_xz(b.global_position, center)
	return da < db if da != db else a.get_instance_id() < b.get_instance_id()


static func recipients(caster: Node3D, def: Dictionary) -> Array[MercenaryActor3D]:
	var result: Array[MercenaryActor3D] = []
	if not _able(caster) or caster.merc_data.merc_class != MercenaryData.MercClass.WARRIOR:
		return result
	var near: Array[MercenaryActor3D] = []
	for ally in caster.get_tree().get_nodes_in_group(&"mercenaries_3d"):
		if ally == caster or not _able(ally) or not _fighting(ally):
			continue
		if WorldCoords3D.distance_xz(caster.global_position, ally.global_position) <= float(def.radius):
			near.append(ally)
	near.sort_custom(_nearer.bind(caster.global_position))
	for ally in near:
		if MELEE.open_path(caster, ally) and _has_enemy(ally):
			result.append(ally)
			if result.size() == int(def.limit):
				break
	return result


## 준비 때 동료를 고정하지 않는다. 더 높은 칸을 건너뛰지 않고, 비어 있으면 다음 기술을 허용한다.
static func usable_slots(caster: MercenaryActor3D, slots: Array) -> Array:
	for slot: Dictionary in slots:
		if slot.def.get("kind", "") == KIND and float(caster._skill_cds.get(slot.id, 0.0)) <= 0.0:
			if recipients(caster, slot.def).size() < MIN_ALLIES:
				return slots.filter(func(s): return s.id != slot.id)
			break
	return slots


## 적을 직접 때릴 수 없는 자리에서도, 다음 공격이 군령이라면 동료를 지원할 수 있다.
static func at_post(caster: MercenaryActor3D, slots: Array) -> Dictionary:
	for i in range(slots.size() - 1, -1, -1):
		var slot: Dictionary = slots[i]
		var kind: String = slot.def.get("kind", "")
		if kind in ["passive", "trigger"] or float(caster._skill_cds.get(slot.id, 0.0)) > 0.0:
			continue
		if kind == KIND and not _has_enemy(caster) and recipients(caster, slot.def).size() >= MIN_ALLIES:
			return slot
		break
	return {}


static func plant(def: Dictionary, caster: Node3D) -> int:
	if not _able(caster):
		return 0
	if caster._model3d != null and caster._model3d.has_strikes() and not caster._model3d.released_now():
		return 0
	var chosen := recipients(caster, def)
	if chosen.size() < MIN_ALLIES:
		return 0
	var origin := caster.global_position
	for ally in chosen:
		var order := new()
		order.name = &"IronStandardOrder"
		order.remaining = float(def.duration)
		order.bonus = float(def.bonus)
		order._born = Engine.get_physics_frames()
		order.process_physics_priority = -5
		ally.add_child(order)
		order.emblem = FX.receive(order, ally)
	FX.plant(caster, origin, chosen)
	return chosen.size()


func reserve_basic(enemy: Node) -> bool:
	var ally := get_parent() as MercenaryActor3D
	if _reserved or remaining <= 0.0 or not _able(ally) or not MELEE.ground_enemy(enemy):
		return false
	if not MELEE.in_reach(ally, enemy, true):
		return false
	_reserved = true
	return true


func finish_basic(enemy: Node3D, damaged: bool) -> void:
	if damaged:
		FX.impact(get_parent(), enemy)
		_retire()
	else:
		_reserved = false


func _retire() -> void:
	_reserved = true
	remaining = 0.0
	if is_instance_valid(emblem):
		emblem.hide()
	name = &"SpentIronOrder"
	queue_free()


func _physics_process(delta: float) -> void:
	if _reserved or _born == Engine.get_physics_frames():
		return
	remaining = maxf(0.0, remaining - delta)
	if remaining <= 0.00001 or not get_parent().alive:
		_retire()


func _process(_delta: float) -> void:
	if remaining > 0.0 and is_instance_valid(emblem):
		FX.track(emblem, get_parent(), remaining)
