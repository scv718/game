extends SceneTree

const EXPECTED_CHECKS := 33

var _checks := 0
var _failures := 0
var _started := Time.get_ticks_msec()
var _world: Node3D
var _facilities: Node3D
var _farm: Node3D
var _roster: Node
var _resources: Node
var _tavern: Control
var _cooking: Node
var _workers: Array[WorkerData] = []
var _actors: Array[Node] = []


func _init() -> void:
	call_deferred("_run")


func _process(_delta: float) -> bool:
	if Time.get_ticks_msec() - _started > 45000:
		print("VILLAGE_PRODUCTION_RESULT=TIMEOUT")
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
	_world = Node3D.new()
	root.add_child(_world)
	var ground := StaticBody3D.new()
	ground.collision_layer = CollisionLayers3D.GROUND
	ground.collision_mask = 0
	var ground_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(100, 1, 80)
	ground_shape.shape = box
	ground_shape.position.y = -0.5
	ground.add_child(ground_shape)
	_world.add_child(ground)
	_facilities = Node3D.new()
	_facilities.position = Vector3(8, 0, 4)
	_world.add_child(_facilities)
	_farm = load("res://scenes/farm_3d.tscn").instantiate()
	_facilities.add_child(_farm)
	for crop in _farm.get_crops():
		crop.growth_time = 0.1
		crop.regrow_time = 0.1
	var lumberyard: Node3D = load("res://scenes/lumberyard_3d.tscn").instantiate()
	lumberyard.position.x = -20
	_facilities.add_child(lumberyard)
	var quarry: Node3D = load("res://scenes/quarry_3d.tscn").instantiate()
	quarry.position.x = 20
	_facilities.add_child(quarry)
	var tree: Node3D = load("res://scenes/tree_3d.tscn").instantiate()
	tree.position = Vector3(-12, 0, -5)
	tree.max_amount = 100
	tree.current_amount = 100
	_world.add_child(tree)
	var nav := NavigationManager3D.new()
	nav.set_parse_root(_world)
	_world.add_child(nav)
	for frame in range(6):
		await physics_frame
	_tavern = load("res://ui/tavern_recruitment_ui.tscn").instantiate()
	root.add_child(_tavern)
	for worker_id in ["farmer_A", "farmer_B", "lumberjack_A", "miner_A"]:
		_tavern._on_hire_pressed(worker_id)
		_workers.append(_roster.get_worker(worker_id))
	_check(_roster.get_count() == 4, "real tavern recruitment adds four workers")
	_check(_roster.get_actor_count() == 0, "hiring alone creates no world actors")
	_tavern._on_hire_pressed("farmer_A")
	_check(_roster.get_count() == 4, "duplicate recruitment does not add another resident")
	_check(_roster.assign(_workers[0], _farm) and _roster.assign(_workers[1], _farm), "two farmers fill the existing farm slots")
	_check(not _roster.assign(_workers[0], _farm), "duplicate assignment is rejected")
	_check(_roster.assign(_workers[2], lumberyard) and _roster.assign(_workers[3], quarry), "lumberjack and miner join their real facilities")
	_check(_roster.get_actor_count() == 4, "one world actor exists per assigned worker")
	var buildings := [_farm, _farm, lumberyard, quarry]
	var correct_spawns := true
	for index in range(_workers.size()):
		var actor: Node = _roster.get_actor(_workers[index])
		_actors.append(actor)
		correct_spawns = correct_spawns and actor.global_position.is_equal_approx(buildings[index].get_node("SpawnPoint").global_position)
	_check(correct_spawns, "all three facility types spawn correctly under a translated parent")
	for index in [0, 1]:
		_actors[index].carry_capacity = 2
		_actors[index].harvest_interval = 0.05
	_actors[2].gather_interval = 0.05
	_actors[3].production_interval = 0.05
	var crops: Array[Node] = _farm.get_crops()
	for crop in crops:
		crop.set_physics_process(false)
		crop.stage = CropNode3D.GrowthStage.SEED
	crops[0].stage = CropNode3D.GrowthStage.READY
	for index in [0, 1]:
		_actors[index].carry_capacity = crops[0].harvest_amount + 1
	var partial_yield: int = crops[0].harvest_amount
	var initial_crop_stock: int = _resources.get_amount("crop")
	for frame in range(240):
		if _resources.get_amount("crop") > initial_crop_stock:
			break
		await physics_frame
	_check(crops[0].stage == CropNode3D.GrowthStage.HARVESTED, "a farmer harvests the only ripe crop")
	_check(_resources.get_amount("crop") == initial_crop_stock + partial_yield, "a partial load reaches village stock before any more crops ripen")
	for crop in crops:
		crop.set_physics_process(true)
	for index in [0, 1]:
		_actors[index].carry_capacity = 2
	for frame in range(1500):
		if _resources.get_amount("crop") >= 10 and _resources.get_amount("wood") > 0 and _resources.get_amount("stone") > 0:
			break
		await physics_frame
	_check(_resources.get_amount("crop") >= 10, "farmers grow, harvest, carry and deposit real crops")
	if _resources.get_amount("wood") == 0:
		print("LUMBERJACK_DIAGNOSTIC=" + str({"state": _actors[2].get_state_name(), "position": _actors[2].global_position, "carry": _actors[2].carried_amount, "tree": tree.global_position, "target": _actors[2].move_target}))
	_check(_resources.get_amount("wood") > 0, "lumberjack gathering and deposit still produce wood")
	_check(_resources.get_amount("stone") > 0, "quarry worker still produces stone")
	for actor in _actors:
		actor.set_physics_process(false)
	var population: Node = root.get_node("PopulationConsumption")
	population.configure_sources(func() -> int: return 2, func() -> int: return 2, func() -> int: return 0)
	var crop_before: int = _resources.get_amount("crop")
	var consumed: Dictionary = population.consume_tick()
	_check(consumed.consumed_raw == 4 and consumed.shortage == 0, "the real population consumer eats harvested crops")
	_check(_resources.get_amount("crop") == crop_before - 4, "population consumption removes exactly the required crop stock")
	_check(_resources.get_food_category("crop") == _resources.FoodCategory.RAW_EDIBLE, "harvested crops are registered raw food")
	var recipe_metadata_matches := true
	for recipe_id in CookingRecipes.get_all_recipe_ids():
		var recipe := CookingRecipes.get_recipe(recipe_id)
		recipe_metadata_matches = recipe_metadata_matches and _resources.is_cooked(recipe.output) and _resources.get_food_efficiency(recipe.output) == int(recipe.efficiency)
	_check(recipe_metadata_matches, "existing recipe outputs have matching cooked-food metadata")
	_cooking = load("res://scripts/cooking_production.gd").new()
	_cooking.set_enabled(false)
	root.add_child(_cooking)
	_resources.add("meat", 1)
	_resources.set_capacity("meal_hearty_stew", 0)
	crop_before = _resources.get_amount("crop")
	var crafted: Dictionary = _cooking.craft_recipe("hearty_stew")
	_check(not crafted.success and crafted.reason == "capacity_exceeded", "full cooked-food storage rejects production")
	_check(_resources.get_amount("meat") == 1 and _resources.get_amount("crop") == crop_before, "rejected cooking preserves every ingredient")
	_resources.set_capacity("meal_hearty_stew", -1)
	crafted = _cooking.craft_recipe("hearty_stew")
	_check(crafted.success and _resources.get_amount("meal_hearty_stew") == 1, "cooking converts farm crops and meat into the existing stew recipe")
	_check(_resources.get_amount("crop") == crop_before - 2 and _resources.get_amount("meat") == 0, "successful cooking spends the recipe inputs once")
	crop_before = _resources.get_amount("crop")
	consumed = population.consume_tick()
	_check(consumed.consumed_cooked == 1 and consumed.consumed_raw == 0 and consumed.shortage == 0, "population consumes produced meals before raw crops")
	_check(_resources.get_amount("crop") == crop_before, "cooked meal efficiency preserves raw food stock")
	var potion_service := PotionCraftService.new(_resources)
	_resources.add("herb", 2)
	_resources.set_capacity(potion_service.stock_key("healing_potion"), 0)
	var potion: Dictionary = potion_service.craft("healing_potion")
	_check(not potion.ok and potion.reason == "capacity_exceeded" and _resources.get_amount("herb") == 2, "full potion storage preserves herbs")
	_resources.set_capacity(potion_service.stock_key("healing_potion"), -1)
	potion = potion_service.craft("healing_potion")
	_check(potion.ok and potion_service.get_stock("healing_potion") == 1 and _resources.get_amount("herb") == 0, "potion crafting spends two herbs and grants one shared-stock potion")
	potion = potion_service.craft("healing_potion")
	_check(not potion.ok and potion_service.get_stock("healing_potion") == 1, "missing herbs cannot create a second potion")
	for actor in _actors:
		actor.set_physics_process(true)
	_check(_roster.remove_worker(_workers[0]), "removing an assigned resident initiates actor cleanup")
	for frame in range(500):
		if _roster.get_actor(_workers[0]) == null:
			break
		await physics_frame
	_check(_roster.get_actor(_workers[0]) == null and _farm.get_filled_slots() == 1, "removed resident leaves no orphan actor or occupied farm slot")
	_check(_roster.unassign(_workers[1]), "remaining farmer can be unassigned")
	for frame in range(500):
		if _roster.get_actor(_workers[1]) == null:
			break
		await physics_frame
	_check(_roster.get_worker("farmer_B") != null and _roster.get_actor(_workers[1]) == null, "unassignment preserves roster data and despawns only its actor")
	_check(_roster.assign(_workers[1], _farm), "returned farmer can be assigned again")
	_check(_roster.get_actor_count() == 3, "reassignment does not duplicate any worker actor")
	_cooking.free()
	_tavern.free()
	_world.free()
	_roster.cleanup_freed_workplaces()
	for worker in _roster.get_workers():
		_roster.remove_worker(worker)
	_check(_roster.get_count() == 0 and _roster.get_actor_count() == 0 and _roster.get_actor(_workers[1]) == null, "facility teardown clears freed actors without stale-reference errors")
	print("VILLAGE_PRODUCTION_ASSERTIONS=%d/%d" % [_checks, EXPECTED_CHECKS])
	var passed := _failures == 0 and _checks == EXPECTED_CHECKS
	print("VILLAGE_PRODUCTION_RESULT=" + ("PASS" if passed else "FAIL"))
	quit(0 if passed else 1)
