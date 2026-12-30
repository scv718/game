extends Node

const Meals := preload("res://scripts/meal_catalog.gd")

## TASK-018-1: Food Data / Village Resource Integration.
## Keep the existing resource (wood/stone) structure and add a Food resource layer.
## raw edible ingredients can be consumed directly but with low efficiency,
## and cooked meals are structured as a minimal future extension point
## (Cooking Feature / TASK-020). Uses FOOD_DEFS data-driven metadata instead of
## string branches. No persistent Save/Load is added, matching the existing policy.

enum FoodCategory {
	RAW_EDIBLE,
	COOKED_MEAL,
}

## Food item definitions (id -> metadata).
## efficiency: satiety/usefulness gained when consumed. raw is low, cooked higher.
## Exact values are balance tuning and can be split out into config/data (DESIGN_TUNING).
## TASK-018-2: "stew"는 Food 우선 소비/raw fallback 검증을 위한 최소 cooked meal
## 정의다. 세부 요리 시스템(cooked food 다양화)은 TASK-020 Cooking Feature가 맡는다.
const FOOD_DEFS := {
	"berry": {"category": FoodCategory.RAW_EDIBLE, "efficiency": 1},
	"apple": {"category": FoodCategory.RAW_EDIBLE, "efficiency": 1},
	"carrot": {"category": FoodCategory.RAW_EDIBLE, "efficiency": 1},
	"stew": {"category": FoodCategory.COOKED_MEAL, "efficiency": 3},
	"crop": {"category": FoodCategory.RAW_EDIBLE, "efficiency": 1},
	"meat": {"category": FoodCategory.RAW_EDIBLE, "efficiency": 2},
	"meal_cooked_meat": {"category": FoodCategory.COOKED_MEAL, "efficiency": 6},
	"meal_hearty_stew": {"category": FoodCategory.COOKED_MEAL, "efficiency": 10},
	"meal_carrot_soup": {"category": FoodCategory.COOKED_MEAL, "efficiency": 7},
	"meal_apple_pie": {"category": FoodCategory.COOKED_MEAL, "efficiency": 8},
	"meal_mooncap_stew": {"category": FoodCategory.COOKED_MEAL, "efficiency": 12},
}

var _amounts: Dictionary = {"wood": 0, "stone": 0}
## Capacity tracking for resources. Key is resource_id, value is capacity (int)
var _capacities: Dictionary = {}
var _completed_transactions: Dictionary = {}
var _transaction_busy := false
var _known_meals: Array[String] = []

const MAX_AMOUNT := 9223372036854775807

signal changed(resource_id: String, amount: int)
signal capacity_changed(resource_id: String, capacity: int)


func add(resource_id: String, amount: int) -> void:
	if _transaction_busy or resource_id.is_empty() or amount <= 0:
		return
	var current := get_amount(resource_id)
	var available := MAX_AMOUNT - current
	var capacity := get_capacity(resource_id)
	if capacity >= 0:
		available = mini(available, maxi(capacity - current, 0))
	var accepted := mini(amount, available)
	if accepted <= 0:
		return
	_amounts[resource_id] = current + accepted
	changed.emit(resource_id, _amounts[resource_id])


func get_amount(resource_id: String) -> int:
	return int(_amounts.get(resource_id, 0))


func get_resource_amount(resource_id: String) -> int:
	return int(_amounts.get(resource_id, 0))


func get_capacity(resource_id: String) -> int:
	return int(_capacities.get(resource_id, -1))


func set_capacity(resource_id: String, capacity: int) -> void:
	if _transaction_busy or resource_id.is_empty():
		return
	var previous := get_capacity(resource_id)
	if capacity < 0:
		_capacities.erase(resource_id)
	else:
		_capacities[resource_id] = capacity
	if previous != get_capacity(resource_id):
		capacity_changed.emit(resource_id, get_capacity(resource_id))


func has(resource_id: String, amount: int) -> bool:
	return not resource_id.is_empty() and amount >= 0 and get_amount(resource_id) >= amount


func spend(resource_id: String, amount: int) -> bool:
	if _transaction_busy or not has(resource_id, amount) or Meals.is_meal(resource_id) and amount > get_food_count(resource_id):
		return false
	if amount == 0:
		return true
	var current: int = get_amount(resource_id)
	_consume_alternative(_amounts, resource_id, amount)
	_amounts[resource_id] = current - amount
	changed.emit(resource_id, _amounts[resource_id])
	return true


func apply_transaction(debits: Dictionary, credits: Dictionary, request_id: String = "", commit_action: Callable = Callable(), context: Dictionary = {}) -> Dictionary:
	if _transaction_busy:
		return _transaction_result(false, "busy", request_id)
	if not _valid_transaction_amounts(debits) or not _valid_transaction_amounts(credits):
		return _transaction_result(false, "invalid_request", request_id)
	var signature := {"debits": debits.duplicate(true), "credits": credits.duplicate(true), "context": context.duplicate(true)}
	if not request_id.is_empty() and _completed_transactions.has(request_id):
		if _completed_transactions[request_id] != signature:
			return _transaction_result(false, "request_conflict", request_id)
		return _transaction_result(true, "already_committed", request_id)
	var next_amounts := _amounts.duplicate()
	for resource_id in debits:
		var amount: int = debits[resource_id]
		var current := get_amount(resource_id)
		var available := get_food_count(resource_id) if Meals.is_meal(resource_id) else current
		if amount > available:
			return _transaction_result(false, "insufficient_stock", request_id)
		next_amounts[resource_id] = current - amount
		if not context.get("potion_sale", false):
			_consume_alternative(next_amounts, resource_id, amount)
	for resource_id in credits:
		var amount: int = credits[resource_id]
		var current: int = int(next_amounts.get(resource_id, 0))
		if amount > MAX_AMOUNT - current:
			return _transaction_result(false, "invalid_request", request_id)
		var capacity := get_capacity(resource_id)
		if amount > 0 and capacity >= 0 and current + amount > capacity:
			return _transaction_result(false, "capacity_exceeded", request_id)
		next_amounts[resource_id] = current + amount
	if context.get("kind") == "market_buy" and context.get("resource_id") in PotionData.MARKET_HERBS:
		var left := PotionCraftService.market_remaining(self)
		if int(context.amount) > left:
			return _transaction_result(false, "herb_limit", request_id)
		next_amounts["_herb_day"] = get_node("/root/GameTime").get_day_number() if is_inside_tree() else 1
		next_amounts["_herb_bought"] = 4 - left + int(context.amount)
	var before := _amounts
	_transaction_busy = true
	_amounts = next_amounts
	if commit_action.is_valid():
		var accepted: Variant = commit_action.call()
		if typeof(accepted) != TYPE_BOOL or accepted != true:
			_amounts = before
			_transaction_busy = false
			return _transaction_result(false, "registration_failed", request_id)
	if not request_id.is_empty():
		_completed_transactions[request_id] = signature
	for resource_id in next_amounts:
		if int(before.get(resource_id, 0)) != int(next_amounts[resource_id]):
			changed.emit(resource_id, int(next_amounts[resource_id]))
	_transaction_busy = false
	return _transaction_result(true, "committed", request_id)


func _valid_transaction_amounts(amounts: Dictionary) -> bool:
	for resource_id in amounts:
		if typeof(resource_id) != TYPE_STRING or String(resource_id).strip_edges().is_empty():
			return false
		if typeof(amounts[resource_id]) != TYPE_INT or int(amounts[resource_id]) < 0:
			return false
	return true


func _transaction_result(ok: bool, code: String, request_id: String) -> Dictionary:
	return {"ok": ok, "code": code, "request_id": request_id, "applied": ok and code == "committed"}


## ---- TASK-018-1 Food layer ----

## True if food_id is a defined Food item in FOOD_DEFS.
func is_food(food_id: String) -> bool:
	return FOOD_DEFS.has(food_id) or Meals.is_meal(food_id)


func food_ids() -> Array:
	return FOOD_DEFS.keys() + Meals.combo_ids()


func remember_meal(id: String) -> bool:
	if Meals.pair(id).is_empty():
		return false
	if id not in _known_meals:
		_known_meals.append(id)
	return true


func known_meals() -> Array[String]:
	return _known_meals.duplicate()


func restore_meal_history(ids: Array) -> void:
	_known_meals.clear()
	for id in ids:
		if id is String:
			remember_meal(id)


## Food stock query. Unknown food_id returns 0.
func get_food(food_id: String) -> int:
	return get_amount(food_id)


## Returns current count of a given food item.
func get_food_count(food_id: String) -> int:
	var count := get_food(food_id)
	if count == 0 or not Meals.is_meal(food_id) or not is_inside_tree():
		return count
	var prep := get_tree().get_first_node_in_group("night_prep")
	return maxi(0, count - int(prep.reserved_food_count(food_id))) if prep != null else count


## Adds to the food stock. Only defined foods are allowed; non-positive amounts are ignored.
func add_food(food_id: String, amount: int) -> bool:
	if not is_food(food_id):
		return false
	add(food_id, amount)
	return true


## Consumes/removes from the food stock. Only defined foods are allowed; if the
## stock is insufficient it returns false and never goes negative (no negative stock).
func remove_food(food_id: String, amount: int) -> bool:
	if not is_food(food_id):
		return false
	return spend(food_id, amount)


## Returns the category of food_id, or -1 if the food is not defined.
func get_food_category(food_id: String) -> int:
	if not is_food(food_id):
		return -1
	return int(FOOD_DEFS[food_id].category) if FOOD_DEFS.has(food_id) else FoodCategory.COOKED_MEAL


## True if the food is a raw edible ingredient.
func is_raw_edible(food_id: String) -> bool:
	return get_food_category(food_id) == FoodCategory.RAW_EDIBLE


## True if the food is a cooked meal. Future extension point for the Cooking feature.
func is_cooked(food_id: String) -> bool:
	return get_food_category(food_id) == FoodCategory.COOKED_MEAL


## Consumption efficiency metadata. raw is low, cooked higher. Undefined food returns 0.
func get_food_efficiency(food_id: String) -> int:
	return int(FOOD_DEFS[food_id].efficiency) if FOOD_DEFS.has(food_id) else Meals.nutrition(food_id)


## Returns the ids of all foods defined as raw edible (query of immediately edible items).
func get_raw_edible_food_ids() -> Array[String]:
	var out: Array[String] = []
	for food_id in FOOD_DEFS.keys():
		if is_raw_edible(food_id):
			out.append(food_id)
	return out


## ---- Facility Output Capacity Feature ----
## Output capacity tracking. Key is facility name, value is output capacity (Dictionary)
var _output_capacities: Dictionary = {}

## Sets the output capacity for a specific facility and resource type
func set_facility_output_capacity(facility_name: String, resource_id: String, capacity: int) -> void:
	if not _output_capacities.has(facility_name):
		_output_capacities[facility_name] = {}
	
	if capacity < 0:
		_output_capacities[facility_name].erase(resource_id)
	else:
		_output_capacities[facility_name][resource_id] = capacity

## Gets the output capacity for a specific facility and resource type
func get_facility_output_capacity(facility_name: String, resource_id: String) -> int:
	if not _output_capacities.has(facility_name) or not _output_capacities[facility_name].has(resource_id):
		return -1  # No capacity set
	return int(_output_capacities[facility_name][resource_id])

## Updates facility output tracking. Returns whether the update was successful.
func update_facility_output(facility_name: String, resource_id: String, amount: int) -> bool:
	if _transaction_busy or amount <= 0:
		return false
	if not _output_capacities.has(facility_name) or not _output_capacities[facility_name].has(resource_id):
		return true  # No capacity limits, so always successful
	
	var capacity: int = _output_capacities[facility_name][resource_id]
	var current_amount: int = get_amount(resource_id)
	
	if current_amount + amount > capacity:
		## We can only add up to capacity
		var available_space: int = capacity - current_amount
		if available_space > 0:
			add(resource_id, available_space)
			return false  # Not all requested output was added
		else:
			return false  # No space left
	else:
		add(resource_id, amount)
		return true  # All output was added successfully


## ---- Transport Destination Feature ----
## Transport destination tracking. Key is resource_id, value is transport destination
var _transport_destinations: Dictionary = {}

## Sets the transport destination for a specific resource type
func set_transport_destination(resource_id: String, destination: String) -> void:
	_transport_destinations[resource_id] = destination

## Gets the transport destination for a specific resource type
func get_transport_destination(resource_id: String) -> String:
	return _transport_destinations.get(resource_id, "")

## Handles overflow behavior when capacity is exceeded
func handle_overflow(resource_id: String, amount: int) -> int:
	## Return amount that was not added due to overflow (0 if none)
	var current: int = get_amount(resource_id)
	var capacity: int = get_capacity(resource_id)
	
	if capacity != -1 and (current + amount) > capacity:
		var overflow: int = current + amount - capacity
		return overflow
	return 0

## Task-009: Add resource storage capacity tracking
func add_resource_storage(resource_id: String, capacity: int) -> void:
	set_capacity(resource_id, capacity)

## Task-009: Get the capacity of a resource
func get_resource_capacity(resource_id: String) -> int:
	return int(_capacities.get(resource_id, -1))

## Task-009: Check if a resource is overflowing its capacity
func is_resource_overflowing(resource_id: String) -> bool:
	var current: int = get_amount(resource_id)
	var capacity: int = get_capacity(resource_id)
	
	if capacity == -1:  # No capacity set
		return false
	
	return current > capacity


## 구 저장은 전부 판매 가능하다. 대체식 재고는 실제 사용 시 먼저 소진한다.
func _consume_alternative(ledger: Dictionary, key: String, count: int) -> void:
	if key in ["potion:strength_draught", "potion:iron_skin_tonic"]:
		var field := "unsellable:" + key.trim_prefix("potion:")
		if ledger.has(field):
			ledger[field] = maxi(0, int(ledger[field]) - count)
