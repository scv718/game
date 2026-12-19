extends SceneTree

## 2026-11-17 수리 규칙: 손상 비례 비용, 자원이 모자라면 가진 만큼 부분 수리, 무너진 대상은 다시 세우는 비용 선불.
## 자동 회복 없음. 성문도 수리할 수 있다(뚫린 성문은 다시 세워져 닫힌다).

var checks := 0
var failures := 0
var res: Node


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
	print(("PASS: " if condition else "FAIL: ") + message)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _set_res(wood: int, stone: int) -> void:
	for pair in [["wood", wood], ["stone", stone]]:
		var id: String = pair[0]
		res.spend(id, res.get_amount(id))
		res.add(id, int(pair[1]))


func _run() -> void:
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	res = root.get_node("VillageResources")
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _frames(40)

	var building: Node3D = null
	for n in SiegeTarget3D.candidates(self):
		if not (n is Wall3D):
			building = n
			break
	_check(building != null, "a siege-target building exists")
	var mx := SiegeTarget3D.max_hp(building)

	# 조금 긁힘: 목재 조금, 돌 없음
	SiegeTarget3D.damage(building, int(mx * 0.1))
	var small := SiegeTarget3D.repair_cost(building)
	_check(int(small.get("wood", 0)) <= 2 and not small.has("stone"), "a scratch is nearly free (%s)" % [small])
	_set_res(100, 100)
	_check(SiegeTarget3D.repair(building) and SiegeTarget3D.current_hp(building) == mx, "full repair when resources suffice")
	_check(res.get_amount("wood") == 100 - int(small.wood), "pays only the proportional wood")

	# 크게 깎임: 돌도 든다
	SiegeTarget3D.damage(building, int(mx * 0.8))
	var big := SiegeTarget3D.repair_cost(building)
	_check(int(big.get("wood", 0)) >= 12 and int(big.get("stone", 0)) >= 3, "heavy damage costs wood and stone (%s)" % [big])

	# 자원 부족: 가진 만큼 부분 수리
	var hp_before := SiegeTarget3D.current_hp(building)
	_set_res(int(big.wood) / 2, 100)
	var plan := SiegeTarget3D.repair_plan(building)
	_check(plan.possible and not plan.full, "with half the wood, a partial repair is offered")
	_check(SiegeTarget3D.repair(building), "partial repair runs")
	var hp_after := SiegeTarget3D.current_hp(building)
	_check(hp_after > hp_before and hp_after < mx, "partial repair restores part of the HP (%d -> %d / %d)" % [hp_before, hp_after, mx])
	_check(res.get_amount("wood") >= 0 and res.get_amount("wood") <= 1, "partial repair spends what we had (wood left %d)" % res.get_amount("wood"))
	_set_res(0, 0)
	_check(not SiegeTarget3D.repair_plan(building).possible, "nothing to spend → no repair (no free recovery)")

	# 무너짐: 다시 세우는 비용 선불
	_set_res(100, 100)
	SiegeTarget3D.repair(building)
	SiegeTarget3D.damage(building, mx * 2)
	_check(SiegeTarget3D.is_destroyed(building), "building collapses")
	_set_res(100, 0)
	_check(not SiegeTarget3D.repair_plan(building).possible, "a collapsed building cannot be repaired without the rebuild stone")
	_set_res(100, 100)
	_check(SiegeTarget3D.repair(building) and not SiegeTarget3D.is_destroyed(building), "paying the rebuild cost raises it again")

	# 성문
	var gate: Gate3D = get_nodes_in_group("gates_3d").front()
	gate.set_open(false)
	gate.take_damage(int(gate.max_hp * 0.3))
	_check(SiegeTarget3D.is_damaged(gate), "a damaged gate counts as repairable")
	_set_res(100, 100)
	var gate_cost := SiegeTarget3D.repair_cost(gate)
	_check(SiegeTarget3D.repair(gate) and gate.current_hp == gate.max_hp, "a damaged gate is repaired (%s)" % [gate_cost])
	gate.take_damage(gate.max_hp * 2)
	_check(gate.is_breached() and gate.is_open(), "the gate is breached")
	_set_res(30, 10)
	_check(not SiegeTarget3D.repair_plan(gate).possible, "a breached gate needs its full rebuild cost first (%s)" % [SiegeTarget3D.rebuild_cost(gate)])
	_set_res(200, 200)
	_check(SiegeTarget3D.repair(gate), "rebuilding the breached gate")
	_check(not gate.is_breached() and gate.is_closed() and gate.get_node_or_null("CollisionShape3D") != null, "the rebuilt gate is closed again with collision")

	# HUD: 성문 창에도 수리 버튼
	gate.take_damage(int(gate.max_hp * 0.5))
	_set_res(3, 0)
	var hud := get_first_node_in_group("command_hud_3d")
	hud.select_gate(gate)
	hud._refresh_context()
	var button: Button = hud.context.find_child("RepairButton", true, false)
	_check(button != null and button.text.begins_with("부분 수리") and not button.disabled, "gate window shows a partial repair button (%s)" % (button.text if button else "none"))
	_test_rebuild(WatchTower3D.towers(self)[0], hud)
	print("REPAIR_COST_ASSERTIONS=%d/%d" % [checks - failures, checks])
	print("REPAIR_COST_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)


func _balance() -> Array:
	return [res.get_amount("wood"), res.get_amount("stone")]


func _test_rebuild(tower: WatchTower3D, hud: Node) -> void:
	SiegeTarget3D.damage(tower, 10000)
	hud.selected_id = ""
	hud.selected_building = tower
	for stock in [[9, 5], [10, 4]]:
		_set_res(stock[0], stock[1])
		hud._refresh_context()
		var disabled: Button = hud.context.find_child("RepairButton", true, false)
		_check(disabled != null and disabled.disabled, "insufficient rebuild disabled for %s" % [stock])
		_check(not SiegeTarget3D.repair(tower) and _balance() == stock and SiegeTarget3D.hp_of(tower) == 0, "insufficient resources leave stock and tower intact")
	_set_res(10, 5)
	var exact := SiegeTarget3D.repair_plan(tower)
	_check(exact.possible and exact.hp == 1 and exact.cost == {"wood": 10, "stone": 5}, "base price alone restores one HP")
	var busy: Dictionary = res.apply_transaction({}, {}, "", func(): return SiegeTarget3D.repair(tower))
	_check(not busy.ok and SiegeTarget3D.hp_of(tower) == 0 and _balance() == [10, 5], "failed nested debit cannot restore HP")
	hud._refresh_context()
	var button: Button = hud.context.find_child("RepairButton", true, false)
	_check(button != null and not button.disabled and button.text.contains("체력 1") and button.text.contains(TownBuilder3D.cost_text(exact.cost)), "button shows exact HP and debit")
	if button != null:
		_set_res(25, 11)
		button.pressed.emit()
		_check(_balance() == [25, 11] and SiegeTarget3D.hp_of(tower) == 0, "stale button cannot spend newly available resources")
	_set_res(10, 5)
	hud._refresh_context()
	button = hud.context.find_child("RepairButton", true, false)
	if button != null:
		button.pressed.emit()
	_check(_balance() == [0, 0] and SiegeTarget3D.hp_of(tower) == 1, "retry from HUD debits base price exactly once")
	_check(not SiegeTarget3D.repair(tower) and SiegeTarget3D.hp_of(tower) == 1, "cannot retry without resources")
	for stock in [[20, 5], [10, 11], [15, 7], [25, 11]]:
		SiegeTarget3D.damage(tower, 10000)
		_set_res(stock[0], stock[1])
		var plan := SiegeTarget3D.repair_plan(tower)
		var full: bool = stock == [25, 11]
		var partial: bool = stock == [15, 7]
		var expected := SiegeTarget3D.max_of(tower) if full else (floori(SiegeTarget3D.max_of(tower) / 3.0) if partial else 1)
		var cost: Array = stock if full or partial else [10, 5]
		_check(plan.possible and plan.full == full and plan.hp == expected and [plan.cost.wood, plan.cost.stone] == cost, "plan matches available stock %s" % [stock])
		_check(SiegeTarget3D.repair(tower) and SiegeTarget3D.hp_of(tower) == expected and _balance() == [stock[0] - cost[0], stock[1] - cost[1]], "actual payment and HP match plan for %s" % [stock])
	_set_res(25, 11)
	_check(not SiegeTarget3D.repair(tower) and _balance() == [25, 11], "fully repaired tower cannot be charged twice")
