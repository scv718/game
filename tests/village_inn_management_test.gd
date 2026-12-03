extends SceneTree

const EXPECTED_CHECKS := 32

var _checks := 0
var _failures := 0
var _started := Time.get_ticks_msec()
var _world: Node3D
var _roster: Node
var _resources: Node
var _inn: Node
var _ui: Control
var _levels: Array = []
var _nested_upgrade := true


func _init() -> void:
	call_deferred("_run")


func _process(_delta: float) -> bool:
	if Time.get_ticks_msec() - _started > 45000:
		print("VILLAGE_INN_RESULT=TIMEOUT")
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
	_roster = root.get_node("WorkerRoster")
	_resources = root.get_node("VillageResources")
	_inn = root.get_node("InnCapacity")
	_world = Node3D.new()
	root.add_child(_world)
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = CollisionLayers3D.GROUND
	floor_body.collision_mask = 0
	var floor_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(60, 1, 50)
	floor_shape.shape = box
	floor_shape.position.y = -0.5
	floor_body.add_child(floor_shape)
	_world.add_child(floor_body)
	var farm: Node3D = load("res://scenes/farm_3d.tscn").instantiate()
	farm.name = "TestFarm"
	_world.add_child(farm)
	for crop in farm.get_crops():
		crop.growth_time = 10000.0
	var nav := NavigationManager3D.new()
	nav.set_parse_root(_world)
	_world.add_child(nav)
	for frame in range(5):
		await physics_frame
	var farmer_a := WorkerData.new("farmer_ui_A", "Farmer A", WorkerData.Job.FARMER)
	var farmer_b := WorkerData.new("farmer_ui_B", "Farmer B", WorkerData.Job.FARMER)
	var farmer_c := WorkerData.new("farmer_ui_C", "Farmer C", WorkerData.Job.FARMER)
	var miner := WorkerData.new("miner_ui", "Miner", WorkerData.Job.MINER)
	for worker in [farmer_a, farmer_b, farmer_c, miner]:
		_roster.add_worker(worker)
	_ui = load("res://ui/inn_roster_ui.tscn").instantiate()
	root.add_child(_ui)
	_ui.open()
	_check(_ui.visible and _ui._facility_capacity.has(farm), "inn discovers a real farm and opens")
	_check(not _ui._assign_buttons[farmer_a.id].disabled, "farmer assignment button is available")
	_check(_ui._assign_buttons[miner.id].disabled, "miner cannot be assigned to a farm")
	var detached: Node = load("res://scenes/farm_3d.tscn").instantiate()
	_check(not _roster.assign(farmer_a, detached) and not farmer_a.is_assigned() and _roster.get_actor_count() == 0, "failed actor spawn rolls back roster assignment")
	detached.free()
	_ui._assign_buttons[farmer_a.id].pressed.emit()
	_check(farmer_a.get_workplace() == farm and _roster.get_actor(farmer_a) != null, "inn button assigns farmer and spawns its real actor")
	_check(_ui._status_text(farmer_a).begins_with("Farm"), "farmer status names the farm rather than a quarry")
	_ui._assign_buttons[farmer_b.id].pressed.emit()
	_check(farm.get_filled_slots() == 2 and _ui._assign_buttons[farmer_c.id].disabled, "two farm slots disable a third assignment")
	_ui._unassign_buttons[farmer_a.id].pressed.emit()
	_check(not farmer_a.is_assigned() and farm.get_filled_slots() == 1, "returning actor immediately releases its work slot")
	_check(_ui._assign_buttons[farmer_a.id].disabled and not _ui._assign_buttons[farmer_c.id].disabled, "returning farmer waits while another resident can take the released slot")
	_ui._assign_buttons[farmer_c.id].pressed.emit()
	_check(farmer_c.get_workplace() == farm and _roster.get_actor(farmer_c).get_workplace() == farm, "replacement farmer acquires the actual facility slot")
	var second_farm: Node3D = load("res://scenes/farm_3d.tscn").instantiate()
	second_farm.position.x = 14
	_world.add_child(second_farm)
	_ui.open()
	_check(_ui._assign_buttons[farmer_a.id].disabled, "a second free farm does not bypass pending actor cleanup")
	for frame in range(500):
		if _roster.get_actor(farmer_a) == null:
			break
		await physics_frame
	_check(_roster.get_actor(farmer_a) == null and _roster.get_actor_count() == 2, "returning farmer despawns without orphaning its replacement")
	_check(not _ui._assign_buttons[farmer_a.id].disabled, "completed return automatically enables reassignment without reopening the inn")
	_ui._assign_buttons[farmer_a.id].pressed.emit()
	_check(farmer_a.get_workplace() == second_farm, "inn skips a full farm and selects the next farm")
	_check(_ui.get_node("%FacilityList").get_parent() is ScrollContainer and _ui.get_node("%WorkerList").get_parent() is ScrollContainer, "resident lists scroll inside their existing reserved areas")
	# 2026-12-03 UI v0.2: 용병 목록은 '용병 명단' 탭의 스크롤 안으로 옮겼다.
	_check(_ui.get_node("%MercenaryList").get_parent() is ScrollContainer and _ui.get_node("%MercenaryList").get_parent().get_parent().name == "InnTabs", "mercenary list scrolls inside the roster tab")
	farm.free()
	_roster.cleanup_freed_workplaces()
	await process_frame
	_ui.open()
	_check(not farmer_b.is_assigned() and not farmer_c.is_assigned() and not _ui._facility_capacity.has(farm), "destroyed farm releases residents and disappears from the UI")
	var button: Button = _ui.get_node("%UpgradeButton")
	_check(button.disabled and _ui.get_node("%UpgradeReasonLabel").text == "목재 부족", "unfunded upgrade explains why it is disabled")
	var first_cost: int = _inn.get_upgrade_cost()
	_resources.add("wood", first_cost - 1)
	_check(button.disabled and not _inn.can_afford_upgrade(), "partial funding does not enable the upgrade")
	button.pressed.emit()
	_check(_inn.get_level() == 1 and _resources.get_amount("wood") == first_cost - 1, "forced unaffordable click neither upgrades nor spends")
	var second_cost: int = int(_inn.get_level_config(3).cost)
	_resources.add("wood", second_cost + 1)
	_check(not button.disabled and _inn.can_afford_upgrade(), "resource notification enables a funded upgrade")
	_inn.level_changed.connect(_on_level_changed)
	button.pressed.emit()
	_check(_inn.get_level() == 2 and _resources.get_amount("wood") == second_cost, "upgrade consumes the existing level-two wood cost exactly once")
	_check(not _nested_upgrade and _levels.size() == 1, "level-change signal cannot reenter and buy another upgrade")
	_check(_inn.get_worker_capacity() == 12 and _inn.get_mercenary_capacity() == 8, "paid upgrade preserves existing worker and mercenary capacity values")
	_check(_ui.get_node("%InnLevelLabel").text.contains("Lv.2") and not button.disabled, "UI refreshes level and next upgrade affordability")
	button.pressed.emit()
	_check(_inn.get_level() == 3 and _resources.get_amount("wood") == 0, "second paid upgrade spends the existing maximum-level cost")
	_check(_levels.size() == 2 and _inn.get_worker_capacity() == 16 and _inn.get_mercenary_capacity() == 12, "maximum capacity and exactly two successful level signals are preserved")
	_check(button.disabled and not _inn.can_upgrade() and not _inn.can_afford_upgrade(), "maximum-level upgrades are disabled")
	button.pressed.emit()
	_check(_inn.get_level() == 3 and _resources.get_amount("wood") == 0 and _levels.size() == 2, "repeated maximum-level click cannot spend or emit again")
	var config: Dictionary = _inn.get_level_config(2)
	config.cost = 1
	_check(int(_inn.get_level_config(2).cost) == first_cost, "returned configuration cannot rewrite upgrade pricing")
	_check(_ui.get_node("%UpgradeCostLabel").text == "비용: -" and not _ui.get_node("%UpgradeReasonLabel").text.is_empty(), "maximum-level UI shows its terminal cost and reason")
	_inn.level_changed.disconnect(_on_level_changed)
	_ui.free()
	_world.free()
	_roster.cleanup_freed_workplaces()
	_check(_roster.get_actor_count() == 0, "management teardown leaves no live worker actors")
	for worker in _roster.get_workers():
		_roster.remove_worker(worker)
	print("VILLAGE_INN_ASSERTIONS=%d/%d" % [_checks, EXPECTED_CHECKS])
	var passed := _failures == 0 and _checks == EXPECTED_CHECKS
	print("VILLAGE_INN_RESULT=" + ("PASS" if passed else "FAIL"))
	quit(0 if passed else 1)


func _on_level_changed(level: int, workers: int, mercenaries: int) -> void:
	_levels.append([level, workers, mercenaries])
	if level == 2:
		_nested_upgrade = _inn.upgrade()
