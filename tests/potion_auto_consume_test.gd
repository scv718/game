extends SceneTree

## 포션 자동 사용: 조건 충족 -> 공유 재고 1 차감 성공 -> 효과 1회 + slot count 1 감소.
## - 서비스: 조건 미충족/재고 없음/spend 실패 시 효과·slot 변화 없음, 성공 시 정확히 1회.
## - 실제 MercenaryActor3D: 저HP에서 물리 tick으로 1회 자동 사용, 이후 같은 전투에서 재사용 없음.
## spend 실패는 재고 원장이 거래 중 차감을 거절하는 상황을 테스트 double로 재현한다.
## FAIL/TIMEOUT은 종료 코드 1.

const POTION := "healing_potion"
const KEY := "potion:healing_potion"
const MAX_FRAMES := 120


## has()는 통과하지만 spend()를 거절하는 재고 원장 double.
class RefusingLedger extends Node:
	func has(_id: String, _amount: int) -> bool:
		return true

	func spend(_id: String, _amount: int) -> bool:
		return false


var _frame := 0
var _failures := 0
var _checks := 0
var _vr: Node = null
var _actor: Node = null
var _actor_merc: MercenaryData = null
var _stock_before_actor := 0
var _actor_checked := false


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if cond:
		print("PASS: " + msg)
	else:
		print("FAIL: " + msg)
		_failures += 1


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame > MAX_FRAMES:
		_finish("TIMEOUT")
		return true
	if _frame == 3:
		_service_checks()
		_spawn_actor()
	elif _frame == 12:
		_check(_actor_merc.has_potion_slot() and _vr.get_amount(KEY) == _stock_before_actor and _actor.current_hp == int(_actor_merc.max_hp * 0.1), "day does not consume a village potion")
		_next_phase()
	elif _frame == 20:
		_check_actor_first_use()
	elif _frame == 40:
		_check_actor_no_repeat()
		_next_phase()
	elif _frame == 50:
		_check(_actor_merc.has_potion_slot() and _vr.get_amount(KEY) == _stock_before_actor, "day after battle keeps the re-equipped slot")
		_next_phase()
	elif _frame == 66:
		_check(_vr.get_amount(KEY) == _stock_before_actor - 1 and not _actor_merc.has_potion_slot() and _actor.current_hp == int(_actor_merc.max_hp * 0.1) + 30, "next night allows one new potion")
		_actor.current_hp = 10
		_actor_merc.equip_potion(POTION, 1)
		_vr.add(KEY, 1)
		_actor.expedition_potion_use = func(hp, _maximum): return {"ok": true, "new_hp": hp + 2}
		_actor._potion_consumed = false
	elif _frame == 80:
		_check(_actor.current_hp == 12 and _actor_merc.has_potion_slot() and _vr.get_amount(KEY) == _stock_before_actor, "expedition uses its own callback and latch")
		_finish("")
		return true
	return false


func _next_phase() -> void:
	var time := root.get_node("GameTime")
	time.advance(time.get_phase_duration() - time.get_phase_elapsed() + 0.01)


func _merc(id: String, count: int) -> MercenaryData:
	var m := MercenaryData.new(id, id, MercenaryData.MercClass.SWORDSMAN)
	m.equip_potion(POTION, count)
	return m


func _service_checks() -> void:
	_vr = root.get_node("VillageResources")
	var service := MercenaryPotionService.new(_vr)
	var m := _merc("pot_m1", 2)
	var low := int(m.max_hp * 0.2)

	_check(_vr.get_amount(KEY) == 0, "fixture: no potion stock")
	var r: Dictionary = service.auto_consume(m, low, false)
	_check(not r["ok"] and m.potion_slot_count == 2 and r["new_hp"] == low, \
		"no stock: no effect, slot unchanged")

	_vr.add(KEY, 2)
	r = service.auto_consume(m, m.max_hp, false)
	_check(not r["ok"] and _vr.get_amount(KEY) == 2, "HP above trigger: nothing consumed")

	r = service.auto_consume(m, low, false)
	_check(r["ok"] and r["consumed"] and r["new_hp"] == mini(m.max_hp, low + 30), \
		"condition met: heal applied once")
	_check(_vr.get_amount(KEY) == 1 and m.potion_slot_count == 1, \
		"condition met: stock -1 and slot -1")

	r = service.auto_consume(m, low, true)
	_check(not r["ok"] and _vr.get_amount(KEY) == 1 and m.potion_slot_count == 1, \
		"already consumed this battle: no second use")

	var dead := _merc("pot_dead", 1)
	dead.alive = false
	r = service.auto_consume(dead, 1, false)
	_check(not r["ok"] and _vr.get_amount(KEY) == 1, "dead mercenary does not consume")

	var refusing := RefusingLedger.new()
	root.add_child(refusing)
	var m2 := _merc("pot_m2", 1)
	r = MercenaryPotionService.new(refusing).auto_consume(m2, low, false)
	_check(not r["ok"] and r["new_hp"] == low and m2.potion_slot_count == 1 \
		and r["consumed"] == false, "spend refused: no heal, slot unchanged, not marked consumed")
	refusing.queue_free()


func _spawn_actor() -> void:
	_actor_merc = _merc("pot_actor", 1)
	_actor = (load("res://scenes/mercenary_3d.tscn") as PackedScene).instantiate()
	_actor.merc_data = _actor_merc
	root.add_child(_actor)
	_actor.current_hp = int(_actor_merc.max_hp * 0.1)
	_stock_before_actor = _vr.get_amount(KEY)


func _check_actor_first_use() -> void:
	var low := int(_actor_merc.max_hp * 0.1)
	_check(_actor.current_hp == mini(_actor_merc.max_hp, low + 30), \
		"actor auto-used the potion once at low HP (hp %d)" % _actor.current_hp)
	_check(_vr.get_amount(KEY) == _stock_before_actor - 1 and _actor_merc.potion_slot_count == 0, \
		"actor use deducted shared stock once and emptied the slot")
	_vr.add(KEY, 1)
	_actor.current_hp = low
	_actor_merc.equip_potion(POTION, 1)


func _check_actor_no_repeat() -> void:
	_check(_actor.current_hp == int(_actor_merc.max_hp * 0.1), \
		"no second automatic use in the same battle")
	_check(_vr.get_amount(KEY) == _stock_before_actor, "stock untouched after the first use")
	_actor_checked = true


func _finish(reason: String) -> void:
	_check(reason == "" and _actor_checked, "all checks executed")
	print("POTION_AUTO_ASSERTIONS=%d/%d" % [_checks - _failures, _checks])
	print("POTION_AUTO_RESULT=" + ("PASS" if _failures == 0 else "FAIL"))
	quit(0 if _failures == 0 else 1)
