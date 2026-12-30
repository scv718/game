extends Node
class_name CookingProduction

const Meals := preload("res://scripts/meal_catalog.gd")

## TASK-020-2 최소 Cooking Production Path.
##
## 확정된 Kitchen building identity(장면/슬롯/배치 지점)는 GAME_DESIGN.md에 최소
## 형태(주방/식당 = 생재료를 음식으로 가공하고 요리사를 배치)만 존재할 뿐 구체 설계가
## 없으므로, 이 태스크에서는 건물/worker actor를 임의로 발명하지 않는다. 대신 순수
## production driver로 완료조건(재료 소비/meal 생성/중복 생산 없음/음수 재료 없음)을
## 만족시킨다. 실제 Kitchen workplace/building는 설계 확정 이후 별도 태스크에서 연결한다.
##
## 생산 규약(worker production pattern 재사용):
##   - craft_recipe(recipe_id): recipe 1건을 결정적으로 1회 수행. 재료가 충분할 때만
##     VillageResources에서 소비하고 출력 meal을 추가한다(중복/음수 방지).
##   - _process timed driver: production_interval 마다 설정된 recipe 전체를 순회해
##     한 주기당 각 recipe 1회만 생산한다(miner production_interval 패턴).
##   - can_craft가 재료 부족을 차단하므로 재료가 음수가 되는 경로가 없다.

signal meal_produced(recipe_id: String, output: String, amount: int)
signal craft_failed(recipe_id: String, reason: String)

@export var production_interval: float = 2.0

var _timer := 0.0
var _enabled := true
## recipe_id 목록. data-driven: CookingRecipes 레지스트리를 참조한다(문자열 하드코딩 최소).
var _recipe_ids: Array = []

var _resources: Node = null


func _ready() -> void:
	if _recipe_ids.is_empty():
		_recipe_ids = CookingRecipes.get_all_recipe_ids()
	_resources = get_tree().root.get_node_or_null("VillageResources")


## 배치될 recipe id 목록을 설정한다(기본은 레지스트리 전체). 사본으로 저장한다.
func set_recipe_ids(ids: Array) -> void:
	_recipe_ids = ids.duplicate()


func get_recipe_ids() -> Array:
	return _recipe_ids.duplicate()


func set_enabled(value: bool) -> void:
	_enabled = value


func is_enabled() -> bool:
	return _enabled


## 현재 자원 원장(테스트에서 VillageResources 대신 대체물 주입용).
func set_resource_source(source: Node) -> void:
	_resources = source


func get_resource_source() -> Node:
	return _resources


func combo_preview(first: String, second: String, bowls: int) -> Dictionary:
	var id := Meals.combo(first, second)
	if id.is_empty() or bowls < 1 or bowls > 10 or not is_instance_valid(_resources):
		return {}
	var limit := 10
	var single := Meals.cost(id, 1)
	for ingredient in single:
		limit = mini(limit, int(_resources.get_amount(ingredient)) / int(single[ingredient]))
	var stock: int = _resources.get_amount(id)
	var capacity: int = _resources.get_capacity(id)
	limit = mini(limit, maxi(0, (int(_resources.MAX_AMOUNT) if capacity < 0 else capacity) - stock))
	return {"id": id, "cost": Meals.cost(id, bowls), "bowls": bowls, "limit": limit, "stock": stock}


func craft_combo(first: String, second: String, bowls: int) -> Dictionary:
	var preview := combo_preview(first, second, bowls)
	if preview.is_empty() or bowls > int(preview.limit):
		return {"success": false, "reason": "insufficient_stock_or_capacity"}
	var id: String = preview.id
	var result: Dictionary = _resources.apply_transaction(preview.cost, {id: bowls}, "", _resources.remember_meal.bind(id))
	if result.ok:
		meal_produced.emit(id, id, bowls)
	return {"success": result.ok, "output": id, "amount": bowls if result.ok else 0, "reason": result.code}


func _process(delta: float) -> void:
	if not _enabled:
		return
	if _resources == null or not is_instance_valid(_resources):
		return
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = production_interval
	for recipe_id in _recipe_ids:
		craft_recipe(str(recipe_id))


## recipe 1건을 결정적으로 1회 생산한다.
## 반환: {"success": bool, "recipe_id": String, "output": String, "amount": int,
##        "reason": String} (CookingRecipes.craft 결과에 meal 추가까지 반영).
## 재료 부족 시 성공 없이 실패하고 원장을 건드리지 않는다(음수 재료 방지).
func craft_recipe(recipe_id: String) -> Dictionary:
	if _resources == null or not is_instance_valid(_resources):
		return {"success": false, "recipe_id": recipe_id, "output": "", "amount": 0, "reason": "no_source"}
	var recipe := CookingRecipes.get_recipe(recipe_id)
	if recipe == null or not recipe.is_valid():
		craft_failed.emit(recipe_id, "invalid_recipe")
		return {"success": false, "recipe_id": recipe_id, "output": "", "amount": 0, "reason": "invalid_recipe"}
	if not CookingRecipes.can_craft(recipe, _resources):
		craft_failed.emit(recipe_id, "insufficient_ingredient")
		return {"success": false, "recipe_id": recipe_id, "output": "", "amount": 0, "reason": "insufficient_ingredient"}
	if not _resources.has_method("apply_transaction"):
		craft_failed.emit(recipe_id, "unsupported_source")
		return {"success": false, "recipe_id": recipe_id, "output": "", "amount": 0, "reason": "unsupported_source"}
	var result: Dictionary = _resources.apply_transaction(recipe.inputs, {recipe.output: recipe.output_amount})
	if not result["ok"]:
		craft_failed.emit(recipe_id, str(result["code"]))
		return {"success": false, "recipe_id": recipe_id, "output": "", "amount": 0, "reason": str(result["code"])}
	meal_produced.emit(recipe.recipe_id, recipe.output, recipe.output_amount)
	return {
		"success": true,
		"recipe_id": recipe.recipe_id,
		"output": recipe.output,
		"amount": recipe.output_amount,
		"reason": "",
	}
