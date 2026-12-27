extends SceneTree

const ResourcesScript := preload("res://scripts/village_resources.gd")
const EXPECTED_CHECKS := 35

class InputProbe extends Node:
	var clicks := 0
	func _unhandled_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed:
			clicks += 1

var _checks := 0
var _failures := 0
var _started := Time.get_ticks_msec()
var _panel: Control
var _actions: Array = []
var _reenter := false


func _init() -> void:
	call_deferred("_run")


func _process(_delta: float) -> bool:
	if Time.get_ticks_msec() - _started > 30000:
		print("VILLAGE_SUPPLY_UI_RESULT=TIMEOUT")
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
	root.size = Vector2i(960, 640)
	var resources: Node = ResourcesScript.new()
	root.add_child(resources)
	var probe := InputProbe.new()
	root.add_child(probe)
	_panel = load("res://ui/village_supply_ui.tscn").instantiate()
	_check(_panel.configure(resources, {"wood": {"buy": 4, "sell": 2}}), "supply panel accepts an explicit ledger and price catalog")
	root.add_child(_panel)
	_panel.action_completed.connect(_on_action_completed)
	_check(not _panel.visible and not _panel._cooking.is_enabled(), "panel starts closed with background cooking disabled")
	_panel.open()
	for frame in range(3):
		await process_frame
	_check(_panel.visible and _panel._stock_label.text.contains("골드 0"), "opening shows real stock without granting starting resources")
	_check(_panel._recipe_rows["cooked_meat"].button.disabled and _panel._potion_rows["healing_potion"].button.disabled, "missing ingredients disable cooking and potion actions")
	_check(_panel._trade_rows.wood.buy.disabled and _panel._trade_rows.wood.sell.disabled, "unfunded trade actions start disabled")
	var mouse := InputEventMouseButton.new()
	mouse.position = Vector2(8, 8)
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.pressed = true
	root.push_input(mouse)
	_check(probe.clicks == 0, "full-screen panel consumes clicks outside its content")
	_resources_snapshot_check(resources)
	resources.add("meat", 2)
	_check(not _panel._recipe_rows["cooked_meat"].button.disabled and _panel._recipe_rows["cooked_meat"].label.text.contains("2/2"), "stock notification updates ingredient counts and recipe availability")
	resources.set_capacity("meal_cooked_meat", 0)
	_check(_panel._recipe_rows["cooked_meat"].button.disabled, "capacity notification disables cooking without reopening")
	_panel._recipe_rows["cooked_meat"].button.pressed.emit()
	_check(resources.get_amount("meat") == 2 and resources.get_amount("meal_cooked_meat") == 0 and _panel._feedback_label.text.contains("공간"), "forced full-storage action explains failure and preserves ingredients")
	resources.set_capacity("meal_cooked_meat", 1)
	_panel._recipe_rows["cooked_meat"].button.pressed.emit()
	_check(resources.get_amount("meat") == 0 and resources.get_amount("meal_cooked_meat") == 1 and _panel._recipe_rows["cooked_meat"].button.disabled, "real cooking button spends ingredients and updates its own availability")
	resources.add("herb", 2)
	_check(not _panel._potion_rows["healing_potion"].button.disabled, "herb delivery enables potion crafting")
	_panel._potion_rows["healing_potion"].button.pressed.emit()
	_check(resources.get_amount("herb") == 0 and resources.get_amount("potion:healing_potion") == 1 and _panel._potion_rows["healing_potion"].label.text.contains("보유 1"), "real potion button creates one shared-stock potion")
	_panel._potion_rows["healing_potion"].button.pressed.emit()
	_check(resources.get_amount("potion:healing_potion") == 1 and _panel._feedback_label.text.contains("재료"), "repeated unfunded potion action cannot create another potion")
	resources.add("gold", 20)
	_panel._trade_rows.wood.quantity.value = 2
	_check(not _panel._trade_rows.wood.buy.disabled and _panel._trade_rows.wood.buy.text.contains("8"), "quantity selection updates total purchase price")
	_reenter = true
	var before_actions := _actions.size()
	_panel._trade_rows.wood.buy.pressed.emit()
	_check(resources.get_amount("wood") == 2 and resources.get_amount("gold") == 12 and _actions.size() == before_actions + 1, "purchase button executes once even when completion observer presses it again")
	_check(_panel._feedback_label.text.contains("목재 2개"), "feedback names the traded product and quantity")
	_panel._trade_rows.wood.quantity.value = 999
	_check(_panel._feedback_label.text.is_empty(), "editing quantity clears the previous receipt")
	_check(_panel._trade_rows.wood.buy.disabled and _panel._trade_rows.wood.buy.tooltip_text.contains("골드") and _panel._trade_rows.wood.sell.tooltip_text.contains("재고"), "both unavailable directions explain the shortfall")
	_panel._trade_rows.wood.quantity.value = 1
	_panel._trade_rows.wood.sell.pressed.emit()
	_check(resources.get_amount("wood") == 1 and resources.get_amount("gold") == 14 and _panel._stock_label.text.contains("골드 14"), "sale button pays the quoted gold and refreshes stock")
	resources.set_capacity("wood", 1)
	_check(_panel._trade_rows.wood.buy.disabled and not _panel._trade_rows.wood.sell.disabled, "capacity changes distinguish buying from selling")
	_check(_panel._trade_rows.wood.buy.tooltip_text.contains("공간") and _panel._trade_rows.wood.sell.tooltip_text.contains("개당"), "storage and available trades have distinct tips")
	resources.set_capacity("gold", 14)
	_panel._trade_rows.wood.sell.pressed.emit()
	_check(_panel._trade_rows.wood.sell.disabled and resources.get_amount("wood") == 1 and resources.get_amount("gold") == 14, "gold capacity prevents a forced sale from deleting goods")
	var replacement: Node = ResourcesScript.new()
	root.add_child(replacement)
	_check(_panel.configure(replacement, {"herb": {"buy": 1}}) and not _panel._trade_rows.has("wood") and _panel._trade_rows.has("herb"), "reconfiguration replaces the ledger and visible product rows")
	resources.add("gold", 50)
	_check(_panel._stock_label.text.contains("골드 0"), "old ledger notifications no longer drive the panel")
	replacement.add("gold", 5)
	_check(_panel._stock_label.text.contains("골드 5") and not _panel._trade_rows.herb.buy.disabled, "new ledger notifications update current actions")
	_check(not _panel.configure(replacement, {"gold": {"buy": 1}}) and _panel._trade_rows.has("herb"), "invalid reconfiguration preserves the current view and catalog")
	resources.free()
	replacement.free()
	_check(_panel._recipe_rows["cooked_meat"].button.disabled and _panel._trade_rows.herb.buy.disabled and _panel._feedback_label.text.contains("불러올 수 없습니다"), "freed source disables actions and explains unavailable stock")
	_check(_panel._close_button.get_global_rect().end.x <= _panel.size.x and _panel._feedback_label.get_global_rect().end.y <= _panel.size.y, "panel actions and feedback fit the default viewport")
	root.size = Vector2i(480, 360)
	for frame in range(3):
		await process_frame
	_check(_panel._close_button.get_global_rect().end.x <= _panel.size.x and _panel._feedback_label.get_global_rect().end.y <= _panel.size.y, "container layout remains within a smaller viewport")
	var cancel := InputEventAction.new()
	cancel.action = "ui_cancel"
	cancel.pressed = true
	root.push_input(cancel)
	_check(not _panel.visible, "cancel action closes the modal panel")
	root.push_input(mouse)
	_check(probe.clicks == 1, "closing restores world input instead of leaving an invisible blocker")
	_panel.free()
	probe.free()
	var staged_source: Node = ResourcesScript.new()
	root.add_child(staged_source)
	var staged_panel: Control = load("res://ui/village_supply_ui.tscn").instantiate()
	staged_panel.configure(staged_source)
	staged_source.free()
	root.add_child(staged_panel)
	staged_panel.open()
	_check(staged_panel._recipe_rows["cooked_meat"].button.disabled and staged_panel._feedback_label.text.contains("불러올 수 없습니다"), "source freed before panel readiness is handled without invalid references")
	staged_panel.free()
	var market := Market.new()
	market.left = 5
	market.add_to_group("village_services")
	root.add_child(market)
	var stock: Node = ResourcesScript.new()
	root.add_child(stock)
	stock.add("wood", 10)
	var capped: Control = load("res://ui/village_supply_ui.tscn").instantiate()
	capped.configure(stock, {"wood": {"buy": 4, "sell": 2}})
	root.add_child(capped)
	capped.open()
	capped._trade_rows.wood.quantity.value = 3
	_check(capped._purse_label.visible and capped._purse_label.text.contains("5 / 200") and capped._trade_rows.wood.sell.disabled and capped._trade_rows.wood.limit.visible and capped._trade_rows.wood.limit.text.contains("2개"), "the panel shows the market's money and how many still sell")
	capped._trade_rows.wood.quantity.value = 2
	capped._trade_rows.wood.sell.pressed.emit()
	_check(stock.get_amount("gold") == 4 and market.left == 1 and capped._purse_label.text.contains("1 / 200"), "selling within the money refreshes what is left")
	capped.free()
	stock.free()
	market.free()
	print("VILLAGE_SUPPLY_UI_ASSERTIONS=%d/%d" % [_checks, EXPECTED_CHECKS])
	var passed := _failures == 0 and _checks == EXPECTED_CHECKS
	print("VILLAGE_SUPPLY_UI_RESULT=" + ("PASS" if passed else "FAIL"))
	quit(0 if passed else 1)


func _resources_snapshot_check(resources: Node) -> void:
	_check(resources.get_amount("gold") == 0 and resources.get_amount("meal_cooked_meat") == 0 and resources.get_amount("potion:healing_potion") == 0, "idle panel neither trades nor produces automatically")


func _on_action_completed(kind: String, result: Dictionary) -> void:
	_actions.append([kind, result])
	if _reenter and kind == "buy":
		_reenter = false
		_panel._trade_rows.wood.buy.pressed.emit()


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
