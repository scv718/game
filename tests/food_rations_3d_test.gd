extends SceneTree

const Prep := preload("res://scripts/night_prep_3d.gd")
const Board := preload("res://scripts/night_prep_ui.gd")
const Meals := preload("res://scripts/meal_catalog.gd")
const Recipe := preload("res://scripts/cooking_production.gd")
const Benefits := preload("res://scripts/meal_benefits.gd")
const STEW := "meal_combo_crop_meat"
const PORRIDGE := "meal_combo_carrot_crop"
const MUSHROOM := "meal_combo_carrot_mooncap"
const FRONT := "squad_review"
const SEED := 147180

var failures := 0
var checks := 0
var time: Node
var stock: Node
var prep: Node
var world: Node
var squads: Node
var roster: Node
var wave: Node
var save_game: Node


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
	print(("PASS " if condition else "FAIL ") + message)


func _boot() -> void:
	seed(SEED)
	time = root.get_node("GameTime")
	time.set_auto_advance(false)
	time._day_number = 5
	stock = root.get_node("VillageResources")
	wave = root.get_node("WaveManager")
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for index in 120:
		await process_frame
		save_game = get_first_node_in_group("save_game_3d")
		if save_game != null and save_game.is_ready():
			break
	world = get_first_node_in_group("world3d")
	squads = get_first_node_in_group("squad_roster_3d")
	roster = get_first_node_in_group("mercenary_roster_3d")
	prep = Prep.service(self)
	var casters: Array[MercenaryData] = []
	for index in range(4):
		var caster := MercenaryData.new("food_review_%d" % index, "지원 용병 %d" % (index + 1), MercenaryData.MercClass.MAGE)
		caster.set_defense_zone(MercenaryData.DefenseZone.WEST)
		casters.append(caster)
	root.get_node("MercenaryRoster")._mercenaries.assign(casters)
	roster._mercenaries.assign(casters)
	_fixture_squad()
	wave.from_snapshot({"wave_index": 4, "nights_until_wave": 1})
	get_first_node_in_group("first_encounter_spawner_3d").force_wave_scaling = true
	for id in ["crop", "meat", "herb", "apple", "carrot", "mooncap", "wood"]:
		stock.add(id, 30)
	stock.add("wood", 60)


func _fixture_squad() -> void:
	squads.squads = [{"id": FRONT, "name": "성문 전열", "zone": MercenaryData.DefenseZone.WEST,
		"soldiers": 6, "elite_id": "", "post": ""}]
	squads._muster_key = squads._available_key()


func _night() -> void:
	time.advance(time.get_phase_duration() - time.get_phase_elapsed() + 0.01)
	for index in 3:
		await physics_frame


func _plans() -> void:
	prep.set_ration_plan(FRONT, STEW)
	prep.set_ration_plan("wall", PORRIDGE)
	prep.set_ration_plan("zone:4", MUSHROOM)


func _bowls() -> int:
	return stock.get_food(STEW) + stock.get_food(PORRIDGE) + stock.get_food(MUSHROOM)


func _run() -> void:
	await _boot()
	var args := OS.get_cmdline_user_args()
	var variant := ""
	for arg in args:
		if arg.begins_with("variant="):
			variant = arg.trim_prefix("variant=")
	if variant.is_empty():
		await _check_flow(args.has("capture"))
	else:
		await _compare(variant)
	print("FOOD CHECKS %d FAILED %d" % [checks, failures])
	quit(0 if failures == 0 else 1)


func _check_flow(capture: bool) -> void:
	_check(Meals.combo_ids().size() == 21 and Meals.combo("meat","crop") == STEW, "21 unordered pairs")
	_check(is_equal_approx(Meals.effects(Meals.combo("crop","herb")).guard, 0.04), "stronger ingredient on same stat")
	_check(not prep.separate_rations() and prep.foes() == 180, "A default and wave five 180 foes")
	var panel := get_first_node_in_group("village_supply_ui")
	panel.open_section("cooking")
	await process_frame
	var workshop := panel.find_child("MealWorkbench", true, false)
	var count: SpinBox = workshop.find_child("MealQuantity", true, false)
	count.value = 10
	var meat_before: int = stock.get_amount("meat")
	panel.find_child("MakeMeal", true, false).pressed.emit()
	_check(stock.get_food(STEW) == 10 and stock.get_amount("meat") == meat_before - 10, "normal kitchen batch click, 10 bowls")
	_check(STEW in stock.known_meals(), "kitchen recorded the combination")
	if capture:
		await _capture("godot-kitchen.png")
		workshop._show_ingredient = workshop._first
		workshop.refresh()
		await _capture("godot-ingredient.png")
		_check(workshop._model_preview.visible, "ingredient GLB renders in the kitchen")
		workshop._show_ingredient = null
		workshop.refresh()
		_check(workshop._model_preview.visible, "dish GLB renders for the selected combo ID")
	panel.close()
	var cooking := Recipe.new()
	cooking.set_enabled(false)
	world.add_child(cooking)
	_check(cooking.craft_combo("crop", "carrot", 2).success, "two porridge bowls")
	_check(cooking.craft_combo("mooncap", "carrot", 1).success, "one mushroom bowl")
	_plans()
	_check(prep.request_rations(true), "activate A rations")
	var before := _bowls()
	squads.squads[0].soldiers = 5
	_check(int(prep.ration_preview().cost.get(STEW, 0)) == 1, "five soldiers reserve one bowl")
	squads.squads[0].soldiers = 6
	_check(int(prep.ration_preview().cost.get(STEW, 0)) == 2, "six soldiers reserve two bowls")
	prep.set_ration_plan("wall", MUSHROOM)
	prep.prioritize_ration("wall")
	var rows: Array = prep.ration_preview().rows
	_check(rows[0].group == "wall" and rows[0].short == 1 and rows[0].paid == 0, "short group holds no partial stock")
	_check(stock.get_food_count(MUSHROOM) == 0 and not stock.remove_food(MUSHROOM, 1), "other consumers can't spend secured bowls")
	_plans()
	_check(prep.request_rations(false) and stock.get_food_count(PORRIDGE) == 2, "cancellation releases all available bowls")
	prep.request_rations(true)
	_check(save_game.save_slot("food_review"), "normal daytime save of food plans and history")
	prep.set_all_ration_plans("")
	stock.restore_meal_history([])
	_check(save_game.load_slot_now("food_review"), "normal load restores the daytime save")
	_fixture_squad()
	_check(STEW in stock.known_meals() and prep.ration_plan(FRONT) == STEW and _bowls() == before, "restore keeps food and reservation intent")
	var board := Board.open_in(self)
	await process_frame
	if capture:
		await _capture("godot-rations.png")
		prep.set_separate_rations(true)
		prep.choose("trap")
		for index in 3:
			await process_frame
		await _capture("godot-rations-b.png")
		prep.cancel("pick")
		prep.set_separate_rations(false)
	board.close()
	var legacy: Dictionary = prep.to_snapshot()
	legacy.pick = "meal"
	legacy.food = "meal_hearty_stew"
	legacy.paid.pick = {"meal_hearty_stew": 3}
	legacy.erase("rations")
	legacy.erase("ration_requested")
	prep.from_snapshot(legacy)
	var legacy_before: int = stock.get_food("meal_hearty_stew")
	_check(prep.cancel("pick") and stock.get_food("meal_hearty_stew") == legacy_before + 3, "legacy prepaid dinner cancels into its old stock ID")
	_plans()
	prep.request_rations(true)
	await _night()
	print("ISSUED " + JSON.stringify(prep._rations.receipt))
	_check(_bowls() == before - 5 and prep._rations.fed.size() == 16, "actual night consumes five bowls and feeds sixteen actors")
	if capture:
		for index in 90:
			await physics_frame
		await _capture("godot-night.png")
	prep._settle_rations(time.get_day_number())
	_check(_bowls() == before - 5, "same night cannot charge twice")
	var fed := _defenders().filter(func(actor): return actor.meal_effects.has("guard"))
	_check(not fed.is_empty(), "guard effect reaches squad and garrison actors")
	if not fed.is_empty():
		var actor: Node = fed.filter(func(a): return a.merc_data.merc_class != MercenaryData.MercClass.ARCHER)[0]
		var effects: Dictionary = actor.meal_effects.duplicate()
		actor.set_meta("squad_id", "another_squad_after_dinner")
		prep.feed(actor)
		_check(actor.meal_effects == effects, "night reassignment keeps the meal paid for the actor")
		actor.merc_data.attack_damage = 100
		actor.apply_potion_buff(PotionData.EffectType.ATTACK_BUFF, 20)
		var empowered: int = actor._get_attack_damage()
		actor.potion_attack_multiplier = 1.0
		var food_only: int = actor._get_attack_damage()
		_check(empowered == 120 and food_only == 105, "3D hit uses +20% or +5%, no double benefit")
		actor.current_hp = 400
		actor.apply_potion_buff(PotionData.EffectType.ARMOR_BUFF, 20)
		actor.take_damage(100)
		_check(actor.current_hp == 320, "3D hit chooses Iron Armor 20% over wheat 4%")
	var caster: Node = roster.get_actor("food_review_0")
	_check(caster != null and is_equal_approx(caster.meal_spell_cooldown(10.0), 9.4), "fed mage snapshots a 6% shorter attack cooldown")
	_check(is_equal_approx(Benefits.fatigue_multiplier(0.6, {"fatigue": 0.2}, 0.5), 0.8), "shared fatigue restores only highest rate")
	await _night()
	_check(_defenders().all(func(actor): return actor.meal_effects.is_empty()), "dawn clears any remaining actors' food")


func _compare(variant: String) -> void:
	var parts := variant.split("-")
	var separate := parts[0] == "B"
	var facility := parts[1] if parts.size() > 1 else "trap"
	prep.set_separate_rations(separate)
	stock.add_food(STEW, 2)
	stock.add_food(PORRIDGE, 2)
	stock.add_food(MUSHROOM, 1)
	_plans()
	prep.request_rations(true)
	if facility != "meal":
		_check(prep.choose(facility), "selected " + facility)
	_check(prep.rations_active() == (separate or facility == "meal"), "policy selects correct ration state")
	var gate: Node = get_nodes_in_group("gates_3d").filter(func(node): return node.direction == "west")[0]
	var before := _bowls()
	await _night()
	var initial := _defenders()
	var initial_count := initial.size()
	var seen: Dictionary = {}
	var damage := 0
	for actor in initial:
		actor.hit_taken.connect(func(amount): seen.get_or_add(actor.merc_data.id, []).append(amount))
	_check(initial_count == 16, "paired fixture deploys 16 defenders")
	_check(_bowls() == before - (5 if separate or facility == "meal" else 0), "actual matched food debit")
	var timeline: Array[Dictionary] = []
	var t := 0.0
	for frame in range(1, 10801):
		await physics_frame
		if time.get_phase_elapsed() + 1.0 / 60.0 < time.get_phase_duration():
			time.advance(1.0 / 60.0)
		t += 1.0 / 60.0
		if frame in [2700, 5400, 8100, 10800]:
			timeline.append({"seconds": roundi(t), "gate_hp": gate.current_hp, "defenders": _defenders().size(),
				"enemies": get_nodes_in_group("enemies_3d").filter(func(actor): return actor.alive).size()})
	for hits in seen.values():
		for amount in hits:
			damage += int(amount)
	var result := {"variant": variant, "seed": SEED, "gate_max": gate.max_hp, "elapsed": roundi(t),
		"initial": initial_count, "fed": prep._rations.fed.size(), "bowls": before - _bowls(),
		"damage": damage, "checkpoints": timeline}
	print("RESULT " + JSON.stringify(result))


func _defenders() -> Array:
	return get_nodes_in_group("mercenaries_3d").filter(func(actor): return actor.alive and actor.get_parent() == world)


func _capture(file: String) -> void:
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var output := OS.get_environment("FOOD_REVIEW_CAPTURE").path_join(file)
	_check(image.save_png(output) == OK, "captured " + file)
