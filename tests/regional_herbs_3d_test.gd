extends SceneTree

const Data := preload("res://scripts/world_roads_data.gd")
const Herbs := preload("res://scripts/regional_herbs_data.gd")
const Art := preload("res://scripts/herbal_art.gd")
const Icons := preload("res://scripts/item_icons.gd")
const Roads := preload("res://scripts/world_roads.gd")
const SLOT := "test_regional_herbs"
const WATER := "herb_water_mugwort"
const HONEY := "herb_honeywort"
const SAND := "herb_sandroot"

var checks := 0
var failures := 0
var world: Node
var time: Node
var stock: Node
var roads: Node
var saves: Node


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
	print(("PASS: " if ok else "FAIL: ") + message)


func _turn(phase: int, day: int) -> void:
	time._phase = phase
	time._day_number = day
	roads._on_phase_changed(phase, day)


func _fund(wood: int, stone: int, gold: int) -> void:
	for id in ["wood", "stone", "gold"]:
		stock.spend(id, stock.get_amount(id))
	stock.add("wood", wood)
	stock.add("stone", stone)
	stock.add("gold", gold)


func _inputs() -> Array:
	return [stock.get_amount("wood"), stock.get_amount("stone"), stock.get_amount("gold")]


func _bundle_in_storage() -> Array:
	return [stock.get_amount(WATER), stock.get_amount(HONEY), stock.get_amount(SAND)]


func _run() -> void:
	time = root.get_node("GameTime")
	stock = root.get_node("VillageResources")
	MercCandidates.game_seed = 77
	world = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	for _i in range(35):
		await process_frame
	saves = get_first_node_in_group("save_game_3d")
	roads = Roads.service(self)
	_check(Herbs.SITES.size() == 14 and Herbs.NAMES.size() == 18, "14 real sites, 18 resource IDs")
	_check(Art.model_for(WATER) != null and Icons.texture_for(WATER) != null and Icons.texture_for("herb_fallback_sample") != null, "exported art is available and unfinished herbs get the existing icon")
	var valid := true
	for id in Herbs.SITES:
		var e: Dictionary = Herbs.SITES[id]
		valid = valid and Data.SITES.has(id) and e.stock.keys().all(func(name): return Herbs.NAMES.has(name) and Herbs.USES.has(name))
	_check(valid, "every herb has a real site and recipes")
	_check(_bundle_in_storage() == [0, 0, 0] and roads.plan(Data.HOME, true).is_empty(), "new game has no remote herbs and home cannot send a road party")
	_check(roads.plan("river_store", true).cost == {"wood": 75, "stone": 35, "gold": 27}, "river trip collects transport and real new-road costs")
	_check(not roads.send_party("river_store", [], true), "unfunded reservation fails")
	_check(roads.harvest_status("river_store").party == 0 and roads.parties.is_empty(), "unfunded reservation creates no party")
	await _map_and_real_return()
	_check(saves.save_slot(SLOT), "save reaped cooler state")
	var before: Dictionary = roads.to_snapshot()
	roads.from_snapshot({})
	_check(saves.load_slot_now(SLOT) and roads.to_snapshot() == before, "save restores regrowth and linked road")
	_check(_bundle_in_storage() == [3, 3, 1], "save restores resource amount exactly")
	_check(not roads.send_party("river_store", [], true), "reservation is blocked until regeneration")
	var regrow_day: int = roads.harvest_status("river_store").ready
	_turn(time.Phase.DAY, regrow_day)
	_fund(500, 500, 500)
	var route: Dictionary = roads.plan("river_store", true)
	_check(route.cost == {"gold": 2} and route.new.is_empty() and route.nights == 1, "repeat dispatch pays only transport")
	var shade: Dictionary = roads.plan("river_store", true, "river_store")
	_check(is_equal_approx(float(shade.risk), snappedf(float(route.risk) - float(route.risk_segments.river_store) * 0.25, 0.0001)), "shadeleaf reduces the one selected leg")
	_check(shade.cost.get(Roads.SHADELEAF_STOCK) == 1, "shadeleaf is a transaction debit")
	_check(not roads.send_party("river_store", [], true, "river_store"), "selected shadeleaf is blocked when out of stock")
	var missing: String = roads.party_block("river_store", [], true, "river_store")
	_check(missing.contains("그늘잎 물약"), "empty dose has its own explanation")
	stock.add(Roads.SHADELEAF_STOCK, 1)
	var funded: String = roads.party_block("river_store", [], true, "river_store")
	var sent: bool = roads.send_party("river_store", [], true, "river_store")
	_check(sent, "funded linked trip can reserve with shadeleaf: %s %s %d" % [funded, _inputs(), stock.get_amount(Roads.SHADELEAF_STOCK)])
	if not sent:
		quit(1)
		return
	var party_id: int = roads.parties[0].id
	_check(stock.get_amount(Roads.SHADELEAF_STOCK) == 0 and not roads.send_party("river_store", [], true), "one dose debited and second reservation rejected")
	_check(roads.send_party("old_beacon", [], true) and not roads.send_party("herb_pass", [], true), "different site reserves, shared two-party cap enforced")
	_check(roads.cancel_party(party_id) and stock.get_amount(Roads.SHADELEAF_STOCK) == 1, "cancellation refunds the dose and releases the node")
	_check(roads.cancel_party(roads.parties[0].id), "other reservation cancels")
	_check(roads.send_party("river_store", [], true), "can reserve the released site immediately")
	var party: Dictionary = roads.parties[0]
	var go: int = time.get_day_number()
	_turn(time.Phase.NIGHT, go)
	party.hit = 0
	party.ask_on = 0
	_check(not roads.cancel_party(party.id), "committed costs cannot be cancelled")
	stock.set_capacity(HONEY, 3)
	_turn(time.Phase.DAY, go + 1)
	_check(roads.parties.size() == 1 and party.get("waiting_for_storage") and _bundle_in_storage() == [3, 3, 1], "one blocked item defers the whole bundle")
	_check(saves.save_slot(SLOT + "_pending"), "save pending warehouse import")
	roads.from_snapshot({})
	_check(saves.load_slot_now(SLOT + "_pending") and roads.parties.size() == 1, "pending delivery restores with reservation")
	stock.set_capacity(HONEY, -1)
	_turn(time.Phase.DAY, go + 2)
	_check(_bundle_in_storage() == [6, 6, 2] and roads.parties.is_empty(), "warehouse retry delivers every item exactly once")
	roads._walk(party)
	_turn(time.Phase.DAY, go + 2)
	_check(_bundle_in_storage() == [6, 6, 2] and roads.harvest_status("river_store").ready == go + 4, "stale callbacks cannot duplicate delivery; cooldown starts on success")
	roads.from_snapshot({"linked": ["home", "old_beacon", "river_store"]})
	_check(roads.harvest_status("river_store").days == 0 and roads.plan("river_store", true).risk == 0.0, "older save gets no stray reservations and retains safe first trip")
	_check(not roads.plan("river_store", true, "river_store").cost.has(Roads.SHADELEAF_STOCK), "no shadeleaf is consumed when the first trip has zero risk")
	print("REGIONAL HERBS %d/%d" % [checks - failures, checks])
	quit(0 if failures == 0 else 1)


func _map_and_real_return() -> void:
	var overlay: Control = world.get_node("WorldMapOverlay/Control")
	overlay.open()
	overlay.show_continent(true)
	var view: Control = overlay._continent
	view.select("river_store")
	for _frame in range(4):
		await process_frame
	_check(view._info.has_node("HerbUses") and view._info.has_node("LinkButton"), "world map shows herbs and keeps link-only route")
	var model: Control = view._info.get_node("HerbDetails/HerbalModelPreview")
	_check(model.visible and model.get_child(0).get_child(0).get_child_count() == 1, "world map shows the selected herb GLB")
	var uses: OptionButton = view._info.get_node("HerbUses")
	_check(uses.item_count == 3 and uses.get_item_text(0).contains("3/3"), "map shows current/max for the mixed bundle")
	uses.select(1)
	uses.item_selected.emit(1)
	_check(view._info.get_node("HerbDetails/HerbPotionUses").text.contains("지혈"), "selecting the second herb shows its potion uses")
	_check(model.visible == (Art.model_for(HONEY) != null), "changing the selected herb shows its model when available")
	var mode: CheckButton = view._info.get_node("HarvestMode")
	mode.button_pressed = true
	await process_frame
	var send: Button = view._info.get_node("HarvestButton")
	_check(send.disabled, "map disables dispatch with insufficient materials")
	# Keep the actual first trip and real game clock; provide only the exact missing road materials.
	_fund(75, 35, 27)
	await process_frame
	_check(not send.disabled and view._plan.nights == 1, "map button unlocks and estimates next morning")
	root.size = Vector2i(960, 540)
	for _frame in range(6):
		await process_frame
	send = view._info.get_node("HarvestButton")
	view._info_scroll.ensure_control_visible(send)
	await process_frame
	_check(view.get_global_rect().grow(1).encloses(send.get_global_rect()), "map dispatch is reachable at 960x540")
	await _capture("harvest-map")
	send.pressed.emit()
	await process_frame
	_check(roads.parties.size() == 1 and _inputs() == [0, 0, 0], "map reserves and charges the trip")
	_check(view._info.has_node("CancelButton"), "pending trip is shown in the same map panel")
	view._info.get_node("CancelButton").pressed.emit()
	await process_frame
	_check(roads.parties.is_empty() and _inputs() == [75, 35, 27], "map cancellation refunds exact resources")
	view._info.get_node("HarvestButton").pressed.emit()
	await process_frame
	_check(_bundle_in_storage() == [0, 0, 0], "remote herbs only arrive on return")
	overlay.close()
	time.advance(time.get_phase_duration() - time.get_phase_elapsed() + 0.1)
	await process_frame
	_check(time.get_phase() == time.Phase.NIGHT and roads.parties[0].trip > 0, "normal dusk commits gathering trip")
	for enemy in get_first_node_in_group("first_encounter_spawner_3d").get_enemies():
		enemy.queue_free()
	await process_frame
	time.advance(time.get_phase_duration() - time.get_phase_elapsed() + 0.1)
	await process_frame
	_check(time.get_phase() == time.Phase.DAY and roads.is_linked("river_store"), "normal dawn links the roads")
	_check(_bundle_in_storage() == [3, 3, 1] and roads.parties.is_empty(), "normal dawn credits the complete mixed harvest once")
	stock.add("gold", 12)
	var panel: Control = get_first_node_in_group("village_supply_ui")
	panel.open_section("alchemy")
	await process_frame
	var preview: Control = panel._herbal_preview
	_check(preview.visible and preview.get_child(0).get_child(0).get_child_count() == 1, "the actual guild shelf shows its potion model")
	await _capture("guild-potion-model")
	panel.close()


func _capture(name: String) -> void:
	var folder := OS.get_environment("HERB_REGION_SCREENSHOTS")
	if folder.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var screen := root.get_texture().get_image()
	if screen != null and not screen.is_empty():
		screen.save_png(folder.path_join(name + ".png"))
