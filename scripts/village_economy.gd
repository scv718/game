extends RefCounted
class_name VillageEconomy

var resources: Node = null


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


func _valid_source() -> bool:
	return is_instance_valid(resources) and resources.has_method("apply_transaction")


func _invalid(request_id: String) -> Dictionary:
	return {"ok": false, "code": "invalid_request", "request_id": request_id, "applied": false}
