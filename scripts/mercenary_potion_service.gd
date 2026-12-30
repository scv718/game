extends RefCounted
class_name MercenaryPotionService

## TASK-021-3 Mercenary Potion Slot / Auto Consume service.
## MercenaryData의 별도 Potion slot에 장착된 포션을 combat condition(trigger) 만족 시
## 자동으로 1회 소비해 effect를 적용한다. TASK-021-2 PotionData의 data-driven
## trigger/effect만 읽어 코드 분기 없이 동작한다(첫 slice: HP_BELOW_RATIO -> HEAL).
##
## 계약:
## - battle start 전에 장착한 slot(MercenaryData.equip_potion)을 사용한다.
## - condition false -> 사용하지 않는다(can_auto_consume=false).
## - condition true -> 1회 사용한다. caller가 전달하는 `consumed` flag로 동일 조건에서
##   multi-consume을 방지하고(전투/밤 단위로 소비 후 true 유지), 호출부는 반환된
##   consumed를 다시 상태에 반영한다.
## - dead mercenary -> consume하지 않는다(merc.alive false면 거부).
## - pause/2x 등 시간 배율과 무관하게 상태(trigger/effect)만으로 결정해 deterministic.
##   무작위/경과시간 기반 분기 없음.
## - effect 적용은 HP 회복(HEAL)뿐이며 Player combat 경로(그룹 추가/공격/데미지 대상
##   생성)를 만들지 않는다.
## - potion stock은 VillageResources의 PotionCraftService.STOCK_PREFIX("potion:") 키에서
##   소비해 stock에 반영한다. stock 부족 시 effect는 적용하지 않고 소비하지 않는다.
## - service는 stateless다(multi-consume 방지 상태는 caller가 consumed로 보관).

const BASIC := "healing_potion"
var resources: Node = null


## 장착은 개인 슬롯에 지정만 한다. 판매와 원정 사용 뒤에는 부족분도 표시한다.
static func village_balance(tree: SceneTree, id := BASIC) -> int:
	var left: int = tree.root.get_node("VillageResources").get_amount(PotionCraftService.STOCK_PREFIX + id)
	for m in tree.root.get_node("MercenaryRoster").get_alive():
		if m.potion_slot_id == id:
			left -= m.potion_slot_count
	return left


func _init(p_resources: Node = null) -> void:
	resources = p_resources


## 자동 소비 가능 여부. alive + 아직 소비 안 함 + slot에 포션 + 재고 충분 +
## trigger(HP_BELOW_RATIO) 만족일 때 true.
func can_auto_consume(merc: MercenaryData, current_hp: int, consumed: bool) -> bool:
	if merc == null or not merc.alive:
		return false
	if consumed:
		return false
	if not merc.has_potion_slot():
		return false
	return _can_consume_slot(merc.potion_slot_id, current_hp, merc.max_hp)


func _can_consume_slot(potion_id: String, current_hp: int, max_hp: int) -> bool:
	var data := PotionData.get_definition(potion_id)
	if data == null:
		return false
	if data.trigger_type != PotionData.TriggerType.HP_BELOW_RATIO:
		return false
	if max_hp <= 0:
		return false
	if not _has_stock(potion_id):
		return false
	return float(current_hp) / float(max_hp) <= data.trigger_value


## 자동 소비 실행. condition 미충족/소비 불가면 {"ok": false, ...}를 반환하고 아무
## 것도 바꾸지 않는다. condition 만족 시 effect 적용 + potion stock 차감 + slot count
## 감소를 한 번에 수행하고 {"ok": true, "new_hp": ..., "consumed": true}를 반환한다.
## caller는 반환된 consumed를 상태에 반영해 multi-consume을 방지한다.
func auto_consume(merc: MercenaryData, current_hp: int, consumed: bool) -> Dictionary:
	if not can_auto_consume(merc, current_hp, consumed):
		return {"ok": false, "reason": "condition_not_met", "new_hp": current_hp, "consumed": consumed}
	var result := auto_consume_slot(merc.potion_slot_id, current_hp, merc.max_hp)
	if result.get("ok", false):
		merc.potion_slot_count = maxi(0, merc.potion_slot_count - 1)
	return result


func auto_consume_slot(potion_id: String, current_hp: int, max_hp: int) -> Dictionary:
	if current_hp <= 0 or not _can_consume_slot(potion_id, current_hp, max_hp):
		return {"ok": false, "reason": "condition_not_met", "new_hp": current_hp, "consumed": false}
	# 재고 차감이 실제로 성공한 경우에만 effect와 slot count 감소를 적용한다.
	if not _spend_stock(potion_id):
		return {"ok": false, "reason": "stock_spend_failed", "new_hp": current_hp, "consumed": false}
	var data := PotionData.get_definition(potion_id)
	var new_hp := _apply_effect(data, current_hp, max_hp)
	return {"ok": true, "reason": "", "new_hp": new_hp, "consumed": true}


## effect 적용. HEAL이면 max_hp를 넘지 않게 회복한다. 그 외 effect는 현재 HP 유지.
## Player combat 경로를 만들지 않는 순수 HP 수정만 수행한다.
func _apply_effect(data: PotionData, current_hp: int, max_hp: int) -> int:
	var hp := current_hp
	if data.effect_type == PotionData.EffectType.HEAL:
		hp = mini(max_hp, hp + effect_amount(data))
	return hp


## 길드 레벨 배율을 곱한 효과량(2026-11-17 연금술 길드).
func effect_amount(data: PotionData) -> int:
	var mult := 1.0
	if resources != null and is_instance_valid(resources) and resources.is_inside_tree():
		mult = AlchemyGuild3D.effect_mult(resources.get_tree())
	return roundi(data.effect_amount * mult)


## 원정 전투 시작 시 쓰는 버프 물약 한 병을 소비하고 효과를 돌려준다. 재고가 없으면 빈 사전.
func consume_battle_start(potion_id: String) -> Dictionary:
	var data := PotionData.get_definition(potion_id)
	if data == null or data.trigger_type != PotionData.TriggerType.BATTLE_START:
		return {}
	if not _has_stock(potion_id) or not _spend_stock(potion_id):
		return {}
	return {"effect_type": data.effect_type, "amount": effect_amount(data)}


func _has_stock(potion_id: String) -> bool:
	if resources == null or not is_instance_valid(resources):
		return false
	return resources.has(PotionCraftService.STOCK_PREFIX + potion_id, 1)


func _spend_stock(potion_id: String) -> bool:
	if resources == null or not is_instance_valid(resources):
		return false
	return resources.spend(PotionCraftService.STOCK_PREFIX + potion_id, 1) == true
