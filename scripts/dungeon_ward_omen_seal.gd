extends RefCounted
## 봉문 인장. 원정 패널의 미배정 시험 슬롯에서만 사용한다.
## 한 번의 예고는 적 본체, 준비 배열, 특수기 정의의 동일성으로 구별한다.
## 적을 다시 공격시키거나 대상의 공통 방어 상태에 배율을 저장하지 않는다.

signal placed(mark: Dictionary)
signal resolved(mark: Dictionary, original: int, taken: int)
signal cancelled(id: int)

const ID := "ward_omen_seal"
const COOLDOWN := 14.0
const REDUCTION := 0.35

var _serial := 0
var _claims := {}  # 적 슬롯 → 이 예고의 유일한 인장. 표적을 잃어도 같은 예고에 다시 씌우지 않는다.


static func skill() -> Dictionary:
	return {"id": ID, "name": "봉문 인장", "kind": "support", "cooldown": COOLDOWN, "cd": 0.0}


static func equipped(unit: Dictionary) -> bool:
	return unit.get("skills", []).any(func(s): return s.get("id", "") == ID)


static func _present(units: Array, unit: Dictionary) -> bool:
	var slot := int(unit.get("slot", -1))
	return slot >= 0 and slot < units.size() and is_same(units[slot], unit) and unit.alive and int(unit.hp) > 0


static func _precedes(a: Dictionary, b: Dictionary) -> bool:
	if b.is_empty():
		return true
	var left := int(a.hp) * int(b.max_hp)
	var right := int(b.hp) * int(a.max_hp)
	return left < right or (left == right and int(a.slot) < int(b.slot))


static func _same_action(mark: Dictionary, enemy: Dictionary) -> bool:
	return is_same(mark.enemy, enemy) and is_same(mark.charge, enemy.charge) and not enemy.charge.is_empty() \
		and is_same(mark.special, enemy.get("special")) and mark.action == enemy.special.get("name", "")


func _choose(battle: RefCounted) -> Dictionary:
	var target := {}
	var source := {}
	for enemy in battle.enemies:
		if not _present(battle.enemies, enemy) or enemy.charge.size() < 2 or enemy.get("special", {}).is_empty():
			continue
		if _claims.has(enemy.slot) and _same_action(_claims[enemy.slot], enemy):
			continue
		var seen := {}
		var lowest := {}
		for ally in enemy.charge:
			if _present(battle.party, ally):
				seen[ally.slot] = true
				if _precedes(ally, lowest):
					lowest = ally
		if seen.size() < 2:
			continue
		# 같은 대원이 여러 예고에 걸리면 먼저 터질 예고, 동률은 원래 적 슬롯 순서.
		if _precedes(lowest, target) or (is_same(target, lowest) and float(enemy.cd) < float(source.cd)):
			target = lowest
			source = enemy
	return {} if target.is_empty() else {"target": target, "enemy": source}


func ready(battle: RefCounted) -> bool:
	return not battle.is_over() and not _choose(battle).is_empty()


func cast(battle: RefCounted, unit: Dictionary, slot: Dictionary) -> bool:
	if battle.is_over() or not _present(battle.party, unit) or float(slot.cd) > 0.00001:
		return false
	refresh(battle)
	var mark := _choose(battle)
	if mark.is_empty():
		return false
	var enemy: Dictionary = mark.enemy
	_serial += 1
	mark.merge({"id": _serial, "caster": unit, "charge": enemy.charge, "special": enemy.special,
		"action": enemy.special.get("name", ""), "closed": false, "tried": false})
	_claims[enemy.slot] = mark
	slot.cd = float(slot.cooldown)
	battle._log("%s 봉문 인장 → %s" % [unit.name, mark.target.name], "skill")
	placed.emit(mark)
	battle.skill_cast.emit(unit, slot, [mark.target])
	return true


func active() -> Array:
	return _claims.values().filter(func(m): return not m.closed)


func refresh(battle: RefCounted) -> void:
	if _claims.is_empty():
		return
	for slot in _claims.keys():
		var m: Dictionary = _claims[slot]
		if battle.is_over() or not _present(battle.enemies, m.enemy) or not _same_action(m, m.enemy):
			_claims.erase(slot)
			close(m)
		elif not m.closed and (not _present(battle.party, m.target) or not m.charge.any(func(t): return is_same(t, m.target))):
			close(m)


func clear() -> void:
	var live := active()
	_claims.clear()
	for mark in live:
		close(mark)


## 예고를 비우기 직전에 떼어 낸다. 이후 이 호출의 직접 타격에만 전달한다.
func release(battle: RefCounted, enemy: Dictionary) -> Dictionary:
	if not _claims.has(enemy.slot):
		return {}
	refresh(battle)
	var mark: Dictionary = _claims.get(enemy.slot, {})
	_claims.erase(enemy.slot)
	return {} if mark.is_empty() or mark.closed else mark


## 명중 검사 전에 한 번만 시도한다. 회피나 흡수도 그 예고와 함께 끝난다.
static func for_strike(mark: Dictionary, target: Dictionary) -> Dictionary:
	if mark.is_empty() or mark.tried or not is_same(mark.target, target):
		return {}
	mark.tried = true
	return mark


static func reduced(amount: int) -> int:
	return roundi(amount * (1.0 - REDUCTION))


func hit(mark: Dictionary, original: int, taken: int) -> void:
	if not mark.closed and original > taken:
		mark.closed = true
		resolved.emit(mark, original, taken)


func close(mark: Dictionary) -> void:
	if not mark.is_empty() and not mark.closed:
		mark.closed = true
		cancelled.emit(mark.id)
