extends SceneTree

## 마을 남쪽 광맥에 광산(Quarry3D)을 짓고 광부가 붙는지 확인한다.

var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
	print(("PASS: " if condition else "FAIL: ") + message)


func _run() -> void:
	root.get_node("GameTime").set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 40:
		await process_frame
	var ore: Node3D = main.find_child("TownOreDeposit", true, false)
	_check(ore != null and ore.is_in_group("stone_deposits_3d"), "a minable ore deposit sits near town")
	_check(ore != null and ore.global_position.distance_to(Vector3(0, 0, 96.6)) < 90.0, "ore deposit is close to the south gate")
	var placement := main.get_node("BuildingPlacement3D")
	_check(placement.get_building_catalog().any(func(e): return e.asset_name == "quarry"), "mine is in the build catalog")
	root.get_node("VillageResources").add("wood", 50)
	var before := get_nodes_in_group("quarries_3d").size()
	placement._set_building_type("quarry")
	placement._set_active(true)
	placement._try_place_quarry_at(ore.global_position)
	for i in 5:
		await process_frame
	_check(get_nodes_in_group("quarries_3d").size() == before + 1, "mine is built on the ore deposit")
	var mine: Node = get_nodes_in_group("quarries_3d").back()
	_check(mine.get_deposit() == ore and ore.is_occupied(), "mine binds the ore deposit")
	_check(mine.get_worker_group() == "miners_3d", "mine employs miners")
	# 공성으로 무너지면 생산 중단, 낮에 수리하면 재가동
	var miner: Node = load("res://scenes/miner_3d.tscn").instantiate()
	main.get_node("World3D").add_child(miner)
	miner.workplace = mine
	_check(not miner.workplace_down(), "standing mine produces")
	SiegeTarget3D.damage(mine, 9999)
	_check(SiegeTarget3D.is_destroyed(mine) and miner.workplace_down(), "destroyed mine stops production")
	var res := root.get_node("VillageResources")
	var stone: int = res.get_amount("stone")
	miner.state = miner.State.MINE
	miner._produce_timer = 0.0
	miner._tick_mine(0.1)
	_check(res.get_amount("stone") == stone, "no stone from a destroyed mine")
	var hud := get_first_node_in_group("command_hud_3d")
	hud.selected_building = mine
	hud._refresh_context()
	_check(hud.context_panel.visible and hud.context_title.text == "광산", "selecting the ruined mine shows its window")
	res.add("wood", 20)
	hud._repair_selected()
	_check(not SiegeTarget3D.is_destroyed(mine) and not miner.workplace_down(), "day repair restores the mine")
	print("TOWN_MINE_ASSERTIONS=%d/%d" % [checks - failures, checks])
	print("TOWN_MINE_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
