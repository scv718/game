extends RefCounted
class_name PotionCraftService

## TASK-021-2 Potion crafting service.
## ingredient validation + potion create를 담당하는 data/service 계층이다.
##
## - 재료는 VillageResources 스톡(resource_id 계약)에서 소비하고, 제작 결과는
##   같은 VillageResources에 포션 전용 키(prefix "potion:")로 추가한다.
## - 모든 재료를 사전 검증 후 일괄 소비하므로 중간 소비로 인한 부분 제작이 없고,
##   실패 시 재료/스톡이 전혀 변하지 않는다(완료조건: stock negative 없음).
## - crafting workplace(연금술 공방)가 건물로 확정되기 전까지는 이 서비스를
##   호출부(테스트 / 후속 TASK-021-3/038)에서 직접 생성해 사용한다. 임의 건물은
##   추가하지 않는다.
## - effect 적용/자동 소비는 TASK-021-3(Mercenary Potion Slot / Auto Consume)이
##   PotionData만 읽고 수행하므로 여기서는 생성까지로 한정한다.

const STOCK_PREFIX := "potion:"

## 재료 소비 대상 자원 싱글톤(VillageResources). 없으면 can_craft=false로 동작.
var resources: Node = null


func _init(p_resources: Node = null) -> void:
	resources = p_resources


## 제작 가능 여부: 정의 존재 + 모든 재료가 스톡에 충분.
func can_craft(potion_id: String, alternative := false) -> bool:
	var data := _recipe(potion_id, alternative)
	if data == null:
		return false
	if _guild_block(potion_id) != "":
		return false
	return _has_all_ingredients(data)


## 연금술 길드 레벨 조건(2026-11-17). 자원 노드가 장면 안에 있을 때만 확인한다.
func _guild_block(potion_id: String) -> String:
	if resources == null or not is_instance_valid(resources) or not resources.is_inside_tree():
		return ""
	return AlchemyGuild3D.potion_block(resources.get_tree(), potion_id)


## 제작 실행. 성공/실패 사유를 Dictionary로 반환한다.
##   성공: {"ok": true, "potion_id": ..., "count": 1}
##   실패: {"ok": false, "reason": "unknown_potion" | "insufficient_ingredients"
##          | "no_resources", "potion_id": ..., "count": 0}
func craft(potion_id: String, alternative := false) -> Dictionary:
	var data := _recipe(potion_id, alternative)
	if data == null:
		return {"ok": false, "reason": "unknown_potion", "potion_id": potion_id, "count": 0}
	if resources == null or not is_instance_valid(resources):
		return {"ok": false, "reason": "no_resources", "potion_id": potion_id, "count": 0}
	if _guild_block(potion_id) != "":
		return {"ok": false, "reason": "guild_locked", "potion_id": potion_id, "count": 0}
	if not _has_all_ingredients(data):
		return {"ok": false, "reason": "insufficient_ingredients", "potion_id": potion_id, "count": 0}
	if not resources.has_method("apply_transaction"):
		return {"ok": false, "reason": "unsupported_source", "potion_id": potion_id, "count": 0}
	var credits := {stock_key(potion_id): 1}
	if alternative and potion_id in ["strength_draught", "iron_skin_tonic"]:
		credits["unsellable:" + potion_id] = 1
	var result: Dictionary = resources.apply_transaction(data.ingredients, credits)
	if not result["ok"]:
		return {"ok": false, "reason": result["code"], "potion_id": potion_id, "count": 0}
	return {"ok": true, "reason": "", "potion_id": potion_id, "count": 1}


## 포션 스톡 키. raw 자원(herb/wood/stone)과 분리해 같은 VillageResources에 둔다.
func stock_key(potion_id: String) -> String:
	return STOCK_PREFIX + potion_id


func get_stock(potion_id: String) -> int:
	if resources == null or not is_instance_valid(resources):
		return 0
	return int(resources.get_amount(stock_key(potion_id)))


func _has_all_ingredients(data: PotionData) -> bool:
	if resources == null or not is_instance_valid(resources):
		return false
	for resource_id in data.ingredients:
		if not resources.has(resource_id, int(data.ingredients[resource_id])):
			return false
	return true


static func _recipe(id: String, alternative: bool) -> PotionData:
	var data := PotionData.get_definition(id)
	if data and alternative:
		data.ingredients = PotionData.alternate(id)
		if data.ingredients.is_empty():
			return null
	return data


static func shadeleaf_debit(selected: bool, segment_risk: float) -> Dictionary:
	return {STOCK_PREFIX + PotionData.TRAVEL: 1} if selected and segment_risk > 0.0 else {}


static func market_remaining(res: Node) -> int:
	var day := 1
	if res.is_inside_tree():
		day = res.get_node("/root/GameTime").get_day_number()
	return 4 if res.get_amount("_herb_day") != day else maxi(0, 4 - res.get_amount("_herb_bought"))


## 출발 시 대체식 재고가 먼저 빠진다. 남은 정규 제조분 한도를 넘어선 귀환품은 판매할 수 없다.
static func packed_regular(res: Node, costs: Dictionary) -> Dictionary:
	var regular := {}
	for id in ["strength_draught", "iron_skin_tonic"]:
		var count := int(costs.get(STOCK_PREFIX + id, costs.get(id, 0)))
		if count > 0:
			regular[id] = maxi(0, count - res.get_amount("unsellable:" + id))
	return regular


static func add_returns(credit: Dictionary, bottles: Array, regular: Dictionary) -> void:
	var returned := {}
	for id in bottles:
		returned[id] = int(returned.get(id, 0)) + 1
	for id in returned:
		var key := STOCK_PREFIX + str(id)
		credit[key] = int(credit.get(key, 0)) + int(returned[id])
		var restricted := int(returned[id]) - int(regular.get(id, returned[id]))
		if restricted > 0:
			credit["unsellable:" + id] = restricted
