extends SceneTree

const ResourcesScript := preload("res://scripts/village_resources.gd")
const EconomyScript := preload("res://scripts/village_economy.gd")
const EXPECTED_CHECKS := 36

var _checks := 0
var _failures := 0
var _resources: Node
var _economy: RefCounted
var _capture := false
var _nested_result: Dictionary = {}
var _observations: Array = []


func _init() -> void:
	call_deferred("_run")


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("PASS: " + label)
	else:
		_failures += 1
		print("FAIL: " + label)


func _run() -> void:
	_resources = ResourcesScript.new()
	root.add_child(_resources)
	_economy = EconomyScript.new(_resources)
	_check(_resources.get_amount("gold") == 0, "market does not invent starting gold")
	_check(_economy.get_resource_price("wood") == -1, "unconfigured goods have no default price")
	var result: Dictionary = _economy.buy_resource("trade:unpriced", "wood", 1)
	_check(not result.ok and result.code == "unpriced_resource", "unpriced purchase is rejected")
	var prices := {"wood": {"buy": 4, "sell": 2}}
	_check(_economy.set_trade_prices(prices), "explicit test price catalog is accepted")
	prices.wood.buy = 99
	_check(_economy.get_resource_price("wood") == 4, "caller cannot mutate the configured price catalog")
	var copy: Dictionary = _economy.get_trade_prices()
	copy.wood.sell = 99
	_check(_economy.get_resource_price("wood", "sell") == 2, "price queries return deep copies")
	_check(not _economy.set_trade_prices({"wood": {"buy": 2, "sell": 3}}) and _economy.get_resource_price("wood") == 4, "invalid arbitrage catalog preserves the previous prices")
	_check(not _economy.set_trade_prices({"wood": {"buy": 0}}), "zero prices do not silently create free goods")
	_check(not _economy.set_trade_prices({"wood": {"buy": -1}}), "negative prices are rejected")
	_check(not _economy.set_trade_prices({"wood": {"buy": 1.5}}), "fractional price data is not truncated")
	_check(not _economy.set_trade_prices({"gold": {"buy": 1}}), "gold cannot be traded against itself")
	_check(not _economy.set_trade_prices({"equipment:1": {"sell": 2}}), "individual equipment cannot enter the quantity market")
	_check(not _economy.set_trade_prices({"herb": {}}), "empty product quotes are rejected")
	result = _economy.buy_resource("trade:buy", "wood", 3)
	_check(not result.ok and result.code == "insufficient_stock" and _resources.get_amount("wood") == 0, "unfunded purchase creates no stock")
	_resources.add("gold", 20)
	result = _economy.buy_resource("trade:buy", "wood", 3)
	_check(result.ok and result.applied and _resources.get_amount("gold") == 8 and _resources.get_amount("wood") == 3, "purchase exchanges exact gold for exact quantity")
	var recreated := EconomyScript.new(_resources)
	recreated.set_trade_prices(_economy.get_trade_prices())
	result = recreated.buy_resource("trade:buy", "wood", 3)
	_check(result.ok and not result.applied and _resources.get_amount("gold") == 8 and _resources.get_amount("wood") == 3, "purchase replay survives service recreation without another charge")
	result = _economy.buy_resource("trade:poor", "wood", 3)
	_check(not result.ok and _resources.get_amount("gold") == 8 and _resources.get_amount("wood") == 3, "insufficient funds preserve both balances")
	result = _economy.sell_resource("trade:sell", "wood", 2)
	_check(result.ok and _resources.get_amount("gold") == 12 and _resources.get_amount("wood") == 1, "sale exchanges exact stock for exact gold")
	result = recreated.sell_resource("trade:sell", "wood", 2)
	_check(result.ok and not result.applied and _resources.get_amount("gold") == 12, "sale replay cannot pay twice")
	result = _economy.sell_resource("trade:oversell", "wood", 2)
	_check(not result.ok and result.code == "insufficient_stock" and _resources.get_amount("wood") == 1, "overselling cannot produce gold or negative stock")
	_resources.set_capacity("wood", 1)
	result = _economy.buy_resource("trade:capped_buy", "wood", 1)
	_check(not result.ok and result.code == "capacity_exceeded" and _resources.get_amount("gold") == 12, "full goods storage does not charge for discarded output")
	_resources.set_capacity("wood", 2)
	result = _economy.buy_resource("trade:capped_buy", "wood", 1)
	_check(result.ok and _resources.get_amount("gold") == 8 and _resources.get_amount("wood") == 2, "failed purchase can retry after storage becomes available")
	_resources.set_capacity("gold", 8)
	result = _economy.sell_resource("trade:capped_sale", "wood", 1)
	_check(not result.ok and result.code == "capacity_exceeded" and _resources.get_amount("wood") == 2, "full gold storage does not consume sold goods")
	_resources.set_capacity("gold", -1)
	result = _economy.sell_resource("trade:capped_sale", "wood", 1)
	_check(result.ok and _resources.get_amount("gold") == 10 and _resources.get_amount("wood") == 1, "failed sale can retry without duplicate payout")
	result = _economy.buy_resource("trade:buy", "wood", 1)
	_check(not result.ok and result.code == "request_conflict", "a purchase identity cannot change its quantity")
	result = _economy.sell_resource("trade:buy", "wood", 1)
	_check(not result.ok and result.code == "request_conflict", "buy and sell cannot reuse one committed identity")
	result = _economy.buy_resource("", "wood", 1)
	_check(not result.ok and result.code == "invalid_request", "empty transaction identity is rejected")
	result = _economy.buy_resource("trade:negative", "wood", -1)
	_check(not result.ok and _resources.get_amount("gold") == 10, "negative quantities cannot reverse a transaction")
	result = _economy.sell_resource("trade:zero", "wood", 0)
	_check(not result.ok, "zero quantity is rejected")
	_economy.set_trade_prices({"herb": {"buy": 5}})
	result = _economy.buy_resource("trade:herb", "herb", 1)
	_check(result.ok and _resources.get_amount("herb") == 1 and _resources.get_amount("gold") == 5, "catalog may offer a product in one direction only")
	result = _economy.sell_resource("trade:herb:sell", "herb", 1)
	_check(not result.ok and result.code == "unpriced_resource" and _resources.get_amount("herb") == 1, "missing sell quote cannot remove stock")
	_economy.set_trade_prices({"wood": {"buy": 3, "sell": 2}})
	result = _economy.buy_resource("trade:buy", "wood", 3)
	_check(not result.ok and result.code == "request_conflict", "revised quote cannot silently reprice a committed request")
	_economy.set_trade_prices({"wood": {"buy": _resources.MAX_AMOUNT}})
	result = _economy.buy_resource("trade:overflow", "wood", 2)
	_check(not result.ok and result.code == "invalid_request" and _resources.get_amount("gold") == 5, "quantity multiplication cannot overflow the ledger")
	result = _economy.buy_resource("trade:largest", "wood", 1)
	_check(not result.ok and result.code == "insufficient_stock", "largest valid integer price is not rounded or overflowed")
	_economy.set_trade_prices({"wood": {"buy": 3, "sell": 2}})
	_resources.changed.connect(_on_changed)
	_capture = true
	result = _economy.buy_resource("trade:observed", "wood", 1)
	_capture = false
	_check(result.ok and _nested_result.get("code") == "busy" and _observations.size() == 2 and _observations.all(func(value: bool) -> bool: return value), "trade notifications expose final balances and block reentrant purchases")
	_resources.free()
	result = _economy.buy_resource("trade:freed", "wood", 1)
	_check(not result.ok and result.code == "invalid_request", "freed resource owner rejects trading safely")
	print("V3011_ASSERTIONS=%d/%d" % [_checks, EXPECTED_CHECKS])
	var passed := _failures == 0 and _checks == EXPECTED_CHECKS
	print("V3011_RESULT=" + ("PASS" if passed else "FAIL"))
	print("RESULT=" + ("PASS" if passed else "FAIL"))
	quit(0 if passed else 1)


func _on_changed(_resource_id: String, _amount: int) -> void:
	if not _capture:
		return
	_observations.append(_resources.get_amount("gold") == 2 and _resources.get_amount("wood") == 2)
	_nested_result = _economy.buy_resource("trade:nested", "wood", 1)
