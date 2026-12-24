extends SceneTree

const ResourcesScript := preload("res://scripts/village_resources.gd")
const EconomyScript := preload("res://scripts/village_economy.gd")
const EXPECTED_CHECKS := 49

var _checks := 0
var _failures := 0
var _started := Time.get_ticks_msec()
var _resources: Node
var _economy: RefCounted
var _roster: Node
var _capture_registration := false
var _capture_changes := false
var _nested_hire: Dictionary = {}
var _nested_reward: Dictionary = {}
var _raw_spend_accepted := false
var _events: Array = []


func _init() -> void:
	call_deferred("_run")


func _process(_delta: float) -> bool:
	if Time.get_ticks_msec() - _started > 30000:
		print("VILLAGE_ECONOMY_RESULT=TIMEOUT")
		quit(1)
	return false


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("PASS: " + label)
	else:
		_failures += 1
		print("FAIL: " + label)


func _run() -> void:
	root.get_node("GameTime").set_auto_advance(false)
	_resources = ResourcesScript.new()
	root.add_child(_resources)
	_economy = EconomyScript.new(_resources)
	_roster = root.get_node("MercenaryRoster")
	_roster.mercenaries_changed.connect(_on_roster_changed)
	_resources.changed.connect(_on_stock_changed)
	_check(_resources.get_amount("gold") == 0, "gold starts at zero without a second wallet")
	_check(not _resources.has("gold", -1), "negative stock checks are rejected")
	_check(not _resources.spend("gold", -10) and _resources.get_amount("gold") == 0, "negative spending cannot create gold")
	_resources.add("gold", 100)
	_check(_resources.spend("gold", 0) and _resources.get_amount("gold") == 100, "zero spending is a no-op")
	_resources.set_capacity("gold", 50)
	_resources.add("gold", 10)
	_check(_resources.get_amount("gold") == 100, "adding above a lowered cap does not destroy existing stock")
	_resources.set_capacity("gold", -1)
	var merc := MercenaryData.new("economy_A", "Economy A")
	_capture_registration = true
	var result: Dictionary = _economy.hire_mercenary("hire:A", merc, 20, _roster)
	_capture_registration = false
	_check(result.ok and result.applied and result.code == "committed", "paid hire commits")
	_check(_resources.get_amount("gold") == 80 and _roster.get_mercenary(merc.id) == merc, "hire charges exactly once and registers real roster data")
	_check(_nested_hire.get("code") == "busy", "roster signal cannot reenter another hire")
	_check(not _raw_spend_accepted and _resources.get_amount("wood") == 0, "raw ledger writes are blocked during registration")
	_check(_resources.get_capacity("gold") == -1, "reentrant capacity edits are blocked")
	var second_service := EconomyScript.new(_resources)
	result = second_service.hire_mercenary("hire:A", merc, 20, _roster)
	_check(result.ok and not result.applied and result.code == "already_committed" and _resources.get_amount("gold") == 80, "hire deduplication survives service recreation")
	merc.alive = false
	result = second_service.hire_mercenary("hire:A", merc, 20, _roster)
	_check(result.ok and not result.applied, "a completed hire remains idempotent after the mercenary later dies")
	merc.alive = true
	result = _economy.hire_mercenary("hire:A", merc, 21, _roster)
	_check(not result.ok and result.code == "request_conflict", "changed cost under the same request is rejected")
	result = _economy.hire_mercenary("hire:A:duplicate", merc, 20, _roster)
	_check(not result.ok and result.code == "registration_failed" and _resources.get_amount("gold") == 80, "a new request cannot charge for an existing mercenary")
	var candidate := MercenaryData.new("economy_B", "Economy B")
	result = _economy.hire_mercenary("hire:poor", candidate, 81, _roster)
	_check(not result.ok and result.code == "insufficient_stock" and _roster.get_mercenary(candidate.id) == null, "insufficient gold does not register a mercenary")
	result = _economy.hire_mercenary("hire:negative", candidate, -1, _roster)
	_check(not result.ok and result.code == "invalid_request" and _resources.get_amount("gold") == 80, "negative hire cost is rejected")
	candidate.alive = false
	result = _economy.hire_mercenary("hire:dead", candidate, 20, _roster)
	_check(not result.ok and _resources.get_amount("gold") == 80 and _roster.get_mercenary(candidate.id) == null, "a dead candidate cannot be newly hired")
	candidate.alive = true
	result = _economy.hire_mercenary("", candidate, 0, _roster)
	_check(not result.ok and result.code == "invalid_request", "empty hire request is rejected")
	for index in range(root.get_node("InnCapacity").get_mercenary_capacity() - _roster.get_count()):
		_roster.add_mercenary(MercenaryData.new("filler_%d" % index, "Filler"))
	_resources.set_capacity("gold", 10)
	result = _economy.hire_mercenary("hire:full", candidate, 20, _roster)
	_check(not result.ok and result.code == "registration_failed" and _resources.get_amount("gold") == 80, "failed registration restores exact gold even above its capacity")
	_check(_roster.get_mercenary(candidate.id) == null, "full roster remains unchanged")
	_resources.set_capacity("gold", -1)
	_roster.remove_mercenary(_roster.get_mercenary("filler_0"))
	result = _economy.hire_mercenary("hire:full", candidate, 20, _roster)
	_check(result.ok and result.applied and _resources.get_amount("gold") == 60, "failed hire can retry after roster capacity becomes available")
	_roster.remove_mercenary(candidate)
	result = _economy.hire_mercenary("hire:free", candidate, 0, _roster)
	_check(result.ok and _resources.get_amount("gold") == 60, "free hire works without inventing a price")
	var table: DungeonRewardTable = root.get_node("DungeonManager").get_reward_table("ne_ruins_clear")
	var entries := table.get_entries()
	_capture_changes = true
	result = _economy.grant_dungeon_rewards("run:ne_ruins:1", entries)
	_capture_changes = false
	_check(result.ok and result.applied, "prototype dungeon reward table settles")
	_check(_resources.get_amount("arcane_dust") == 3 and _resources.get_amount("ghost_essence") == 1 \
		and _resources.get_amount("mooncap") == 1, "reward quantities match the existing table")
	_check(_events.size() == 3 and _events.all(func(event: Array) -> bool: return event == [3, 1, 1]), "all balances are final before every change notification")
	_check(_nested_reward.get("code") == "busy" and not _raw_spend_accepted, "change notifications cannot mutate an in-flight settlement")
	result = second_service.grant_dungeon_rewards("run:ne_ruins:1", entries)
	_check(result.ok and not result.applied and _resources.get_amount("arcane_dust") == 3, "duplicate settlement cannot pay again through a new service")
	result = _economy.grant_dungeon_rewards("run:ne_ruins:2", entries)
	_check(result.ok and _resources.get_amount("arcane_dust") == 6 and _resources.get_amount("ghost_essence") == 2, "a second distinct run pays again")
	var changed_entries := entries.duplicate(true)
	changed_entries[0]["amount"] = 4
	result = _economy.grant_dungeon_rewards("run:ne_ruins:2", changed_entries)
	_check(not result.ok and result.code == "request_conflict" and _resources.get_amount("arcane_dust") == 6, "same run cannot change its reward payload")
	_resources.set_capacity("ghost_essence", 2)
	result = _economy.grant_dungeon_rewards("run:ne_ruins:3", entries)
	_check(not result.ok and result.code == "capacity_exceeded" and _resources.get_amount("arcane_dust") == 6, "capacity failure does not partially grant another material")
	_resources.set_capacity("ghost_essence", -1)
	result = _economy.grant_dungeon_rewards("run:ne_ruins:3", entries)
	_check(result.ok and _resources.get_amount("arcane_dust") == 9 and _resources.get_amount("ghost_essence") == 3, "failed settlement retries once without losing or duplicating stock")
	result = _economy.grant_dungeon_rewards("run:invalid", entries + [{"type": "equipment", "id": "unknown", "amount": 1}])
	_check(not result.ok and result.code == "invalid_request" and _resources.get_amount("arcane_dust") == 9, "mixed unsupported rewards cannot partially settle")
	result = _economy.grant_dungeon_rewards("run:negative", [{"type": "material", "id": "gold", "amount": -1}])
	_check(not result.ok and _resources.get_amount("gold") == 60, "negative rewards do not spend gold")
	result = _economy.grant_dungeon_rewards("run:fractional", [{"type": "material", "id": "gold", "amount": 1.5}])
	_check(not result.ok and result.code == "invalid_request", "fractional rewards are not truncated to valid grants")
	result = _economy.grant_dungeon_rewards("run:zero", [{"type": "material", "id": "gold", "amount": 0}])
	_check(not result.ok, "zero reward entries are rejected")
	result = _economy.grant_dungeon_rewards("run:empty_id", [{"type": "material", "id": " ", "amount": 1}])
	_check(not result.ok and result.code == "invalid_request", "blank material identifiers are rejected")
	result = _economy.grant_dungeon_rewards("run:empty", [])
	_check(result.ok and result.applied, "an explicit empty reward table can settle")
	result = second_service.grant_dungeon_rewards("run:empty", [])
	_check(result.ok and not result.applied, "empty table completion is also idempotent")
	result = _economy.grant_dungeon_rewards("", entries)
	_check(not result.ok and result.code == "invalid_request", "missing run identity is rejected")
	result = _economy.grant_dungeon_rewards("hire:A", entries)
	_check(not result.ok and result.code == "request_conflict", "hire and reward identifiers cannot collide silently")
	_resources.add("overflow", _resources.MAX_AMOUNT)
	result = _economy.grant_dungeon_rewards("run:overflow", [{"type": "material", "id": "overflow", "amount": 1}])
	_check(not result.ok and _resources.get_amount("overflow") == _resources.MAX_AMOUNT, "integer overflow is rejected without wrapping stock")
	result = _economy.grant_dungeon_rewards("run:sum_overflow", [{"type": "material", "id": "gold", "amount": _resources.MAX_AMOUNT}, {"type": "material", "id": "gold", "amount": 1}])
	_check(not result.ok and _resources.get_amount("gold") == 60, "duplicate reward ids cannot overflow their accumulated grant")
	result = _resources.apply_transaction({"gold": 10}, {"test_output": 1}, "reject:action", func() -> bool: return false)
	_check(not result.ok and _resources.get_amount("gold") == 60 and _resources.get_amount("test_output") == 0, "rejected commit action rolls back both sides of an exchange")
	result = _resources.apply_transaction({"gold": -1}, {})
	_check(not result.ok and result.code == "invalid_request", "negative batch spending is rejected")
	_resources.free()
	result = _economy.grant_dungeon_rewards("run:freed", entries)
	_check(not result.ok and result.code == "invalid_request", "freed resource owner fails safely")
	_roster.mercenaries_changed.disconnect(_on_roster_changed)
	_check_market_purse()
	print("VILLAGE_ECONOMY_ASSERTIONS=%d/%d" % [_checks, EXPECTED_CHECKS])
	var passed := _failures == 0 and _checks == EXPECTED_CHECKS
	print("VILLAGE_ECONOMY_RESULT=" + ("PASS" if passed else "FAIL"))
	quit(0 if passed else 1)


func _check_market_purse() -> void:
	var stock: Node = ResourcesScript.new()
	root.add_child(stock)
	stock.add("wood", 100)
	var economy: RefCounted = EconomyScript.new(stock)
	economy.set_trade_prices({"wood": {"buy": 4, "sell": 2}})
	var market := Market.new()
	market.left = 50
	market.add_to_group("village_services")
	root.add_child(market)
	_check(economy.sell_resource("purse:1", "wood", 20).ok and market.left == 10 and stock.get_amount("gold") == 40, "a sale comes out of the market's daily money")
	var refused: Dictionary = economy.sell_resource("purse:2", "wood", 6)
	_check(not refused.ok and refused.code == "market_closed" and stock.get_amount("wood") == 80 and stock.get_amount("gold") == 40 and market.left == 10, "a sale over the daily money changes nothing")
	economy.sell_resource("purse:1", "wood", 20)
	_check(market.left == 10 and stock.get_amount("wood") == 80, "the same request never counts twice")
	_check(economy.buy_resource("purse:3", "wood", 10).ok and market.left == 10, "buying does not use the daily money")
	market.free()
	stock.free()


func _on_roster_changed() -> void:
	if not _capture_registration:
		return
	_nested_hire = _economy.hire_mercenary("hire:nested", MercenaryData.new("nested", "Nested"), 1, _roster)
	_resources.add("wood", 999)
	_raw_spend_accepted = _resources.spend("gold", 1)
	_resources.set_capacity("gold", 0)


func _on_stock_changed(_resource_id: String, _amount: int) -> void:
	if not _capture_changes:
		return
	_events.append([
		_resources.get_amount("arcane_dust"),
		_resources.get_amount("ghost_essence"),
		_resources.get_amount("mooncap"),
	])
	_nested_reward = _economy.grant_dungeon_rewards("run:nested", [{"type": "material", "id": "gold", "amount": 1}])
	_raw_spend_accepted = _resources.spend("arcane_dust", 1)


## 하루에 살 돈이 정해진 시장(VillageServices3D가 하는 일만 흉내 낸다).
class Market extends Node:
	var left := 0
	func market_total() -> int:
		return 200
	func market_left() -> int:
		return left
	func take_sale(gold: int) -> bool:
		if gold > left:
			return false
		left -= gold
		return true
