extends RefCounted
class_name VillageEconomy

var resources: Node = null
var _trade_prices: Dictionary = {}


func _init(p_resources: Node = null) -> void:
	resources = p_resources


func hire_mercenary(request_id: String, mercenary: MercenaryData, gold_cost: int, roster: Node) -> Dictionary:
	if not _valid_source() or request_id.strip_edges().is_empty() or mercenary == null \
			or mercenary.id.strip_edges().is_empty() or gold_cost < 0:
		return _invalid(request_id)
	if not is_instance_valid(roster) or not roster.has_method("get_mercenary") or not roster.has_method("add_mercenary"):
		return _invalid(request_id)
	var context := {"kind": "hire_mercenary", "mercenary_id": mercenary.id, "roster_id": roster.get_instance_id()}
	var register := func() -> bool:
		if not mercenary.alive or roster.get_mercenary(mercenary.id) != null:
			return false
		return roster.add_mercenary(mercenary)
	return resources.apply_transaction({"gold": gold_cost}, {}, request_id, register, context)


func grant_dungeon_rewards(run_id: String, entries: Array) -> Dictionary:
	if not _valid_source() or run_id.strip_edges().is_empty():
		return _invalid(run_id)
	var credits := {}
	for entry in entries:
		if typeof(entry) != TYPE_DICTIONARY:
			return _invalid(run_id)
		if entry.get("type") not in ["material", "potion_material"]:
			return _invalid(run_id)
		if typeof(entry.get("id")) != TYPE_STRING or String(entry["id"]).strip_edges().is_empty():
			return _invalid(run_id)
		if typeof(entry.get("amount")) != TYPE_INT or int(entry["amount"]) <= 0:
			return _invalid(run_id)
		var resource_id: String = entry["id"]
		var amount: int = entry["amount"]
		var accumulated: int = int(credits.get(resource_id, 0))
		if amount > resources.MAX_AMOUNT - accumulated:
			return _invalid(run_id)
		credits[resource_id] = accumulated + amount
	return resources.apply_transaction({}, credits, run_id, Callable(), {"kind": "dungeon_rewards", "entries": entries.duplicate(true)})


func set_trade_prices(prices: Dictionary) -> bool:
	for resource_id in prices:
		if typeof(resource_id) != TYPE_STRING or String(resource_id).strip_edges().is_empty() \
				or resource_id == "gold" or String(resource_id).begins_with("equipment:"):
			return false
		var quote: Variant = prices[resource_id]
		if typeof(quote) != TYPE_DICTIONARY or quote.is_empty():
			return false
		for direction in quote:
			if direction not in ["buy", "sell"] or typeof(quote[direction]) != TYPE_INT or int(quote[direction]) <= 0:
				return false
		if quote.has("buy") and quote.has("sell") and int(quote.sell) > int(quote.buy):
			return false
	_trade_prices = prices.duplicate(true)
	return true


func get_trade_prices() -> Dictionary:
	return _trade_prices.duplicate(true)


func get_resource_price(resource_id: String, direction: String = "buy") -> int:
	if direction not in ["buy", "sell"]:
		return -1
	return int(_trade_prices.get(resource_id, {}).get(direction, -1))


func buy_resource(request_id: String, resource_id: String, amount: int) -> Dictionary:
	return _trade(request_id, resource_id, amount, "buy")


func sell_resource(request_id: String, resource_id: String, amount: int) -> Dictionary:
	return _trade(request_id, resource_id, amount, "sell")


func _trade(request_id: String, resource_id: String, amount: int, direction: String) -> Dictionary:
	if not _valid_source() or request_id.strip_edges().is_empty() or amount <= 0:
		return _invalid(request_id)
	var price := get_resource_price(resource_id, direction)
	if price <= 0:
		return {"ok": false, "code": "unpriced_resource", "request_id": request_id, "applied": false}
	var maximum: int = int(resources.MAX_AMOUNT)
	if amount > maximum / price:
		return _invalid(request_id)
	var total := price * amount
	var commit := Callable()
	if direction == "sell":
		var market := _market()
		if market != null:
			commit = market.take_sale.bind(total)   # 확정되는 순간에만 하루 총액에서 뺀다. 같은 요청이 다시 와도 두 번 빼지 않는다
	var debits := {"gold": total} if direction == "buy" else {resource_id: amount}
	var credits := {resource_id: amount} if direction == "buy" else {"gold": total}
	var result: Dictionary = resources.apply_transaction(debits, credits, request_id, commit,
		{"kind": "market_" + direction, "resource_id": resource_id, "amount": amount, "unit_price": price})
	if result.code == "registration_failed":
		result.code = "market_closed"
	return result


## 오늘 더 살 수 있는 돈을 세는 곳(VillageServices3D). 없는 장면(2D, 단위 시험)에는 한도가 없다.
func _market() -> Node:
	return resources.get_tree().get_first_node_in_group("village_services") if resources.is_inside_tree() else null


func _valid_source() -> bool:
	return is_instance_valid(resources) and resources.has_method("apply_transaction")


func _invalid(request_id: String) -> Dictionary:
	return {"ok": false, "code": "invalid_request", "request_id": request_id, "applied": false}
