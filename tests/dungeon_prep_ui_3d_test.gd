extends SceneTree

## 원정 준비 창: 입력칸 대신 용병 카드·식량·물약 버튼으로 편성하고, 한국어 사유와 출발 버튼이 동작한다.

const DUNGEON_ID := "ne_ruins"

var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
	print(("PASS: " if condition else "FAIL: ") + message)


func _find_all(node: Node, type: String, out: Array) -> Array:
	if node.is_class(type):
		out.append(node)
	for child in node.get_children():
		_find_all(child, type, out)
	return out


func _run() -> void:
	root.get_node("GameTime").set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 40:
		await process_frame
	var ui: Control = get_first_node_in_group("dungeon_preparation_ui")
	_check(ui != null and not ui.visible, "expedition window exists and starts hidden")
	_check(_find_all(ui, "LineEdit", []).is_empty(), "no developer id text fields remain")
	_check(_find_all(ui, "OptionButton", []).is_empty(), "no id dropdown remains")

	ui.open()
	_check(ui.is_open() and ui._dungeon_info_label.text.contains("발견한 던전이 없습니다"), "no-dungeon state explained in Korean")
	_check(ui._depart_button.disabled, "cannot depart without a dungeon")
	var dungeons := root.get_node("DungeonManager")
	var exploration := root.get_node("ExplorationManager")
	_check(ui._scout_button.visible and not ui._scout_button.disabled, "fresh game can scout the ruins from expedition UI")
	ui._scout_button.pressed.emit()
	_check(exploration.is_exploring("ne_dungeon") and ui._scout_button.disabled, "scouting starts once")
	exploration.advance(46.0)
	_check(dungeons.get_dungeon(DUNGEON_ID) != null and ui.get_dungeon_id() == DUNGEON_ID, "scouting unlocks the ruins in the open preparation window")
	ui.close()

	var roster := root.get_node("MercenaryRoster")
	var res := root.get_node("VillageResources")
	var manager := root.get_node("DungeonPreparationManager")
	var inn := root.get_node_or_null("InnCapacity")
	if inn != null:
		res.add("wood", 1000)
		res.add("stone", 1000)
		res.add("gold", 1000)
		for i in 5:
			if inn.can_upgrade():
				inn.upgrade()
	for n in ["a", "b", "c"]:
		var m := MercenaryData.new("prep_" + n, "용병 " + n.to_upper(), MercenaryData.MercClass.SWORDSMAN)
		roster.add_mercenary(m)
	res.add_food("stew", 2)
	res.add("potion:healing_potion", 5)

	ui.open_dungeon(DUNGEON_ID)
	await process_frame
	_check(ui.visible and ui._dungeon_title_label.text.contains("원정 준비"), "window opens for the dungeon")
	_check(ui._risk_label.text.contains("★"), "risk shown as stars")
	_check(ui._reward_label.text.contains("비전 가루"), "rewards shown with Korean names")
	var cards: Array = ui._party_list.get_children().filter(func(c): return c is Button)
	_check(cards.size() >= 3, "every living mercenary appears as a card (%d)" % cards.size())
	_check(ui._depart_button.disabled and ui._status_label.text.contains("최소 2명"), "empty party reason in Korean: %s" % ui._status_label.text)

	_check(ui.toggle_member("prep_a").get("ok", false), "clicking a card adds the mercenary")
	_check(manager.get_preparation(DUNGEON_ID).has_member("prep_a"), "preparation records the member")
	_check(ui._party_header.text.begins_with("파티 1"), "party counter updates")
	_check(ui._depart_button.disabled, "one member is still too few")
	ui.toggle_member("prep_a")
	_check(not manager.get_preparation(DUNGEON_ID).has_member("prep_a"), "clicking again removes the mercenary")
	ui.toggle_member("prep_a")
	ui.toggle_member("prep_b")
	_check(not ui._depart_button.disabled and ui._status_label.text.contains("준비 완료"), "two members make the party ready")

	var food_buttons: Array = ui._food_row.get_children().filter(func(c): return c is Button)
	_check(food_buttons.any(func(b): return b.text.contains("스튜")), "stocked food appears as a button")
	ui.select_food("stew")
	_check(manager.get_preparation(DUNGEON_ID).get_food_slot() == "stew", "food chosen by button")
	ui.select_food("stew")
	_check(manager.get_preparation(DUNGEON_ID).get_food_slot() == "", "pressing the chosen food again clears it")
	ui.select_food("stew")

	for i in 5:
		ui._change_potions(1)
	_check(ui._potion_count() == ui.MAX_POTIONS, "potions capped at %d" % ui.MAX_POTIONS)
	ui._change_potions(-1)
	_check(manager.get_preparation(DUNGEON_ID).get_potion_slots().size() == ui.MAX_POTIONS - 1, "potion stepper updates slots")

	var stew_before: int = res.get_food_count("stew")
	ui._on_depart_pressed()
	_check(dungeons.get_dungeon_state(DUNGEON_ID) == DungeonDefinition.DungeonState.IN_PROGRESS, "depart starts the run")
	_check(ui._depart_button.text == "출발함" and ui._depart_button.disabled, "button shows departed")
	_check(res.get_food_count("stew") == stew_before - 1, "selected food consumed on departure")

	print("DUNGEON_PREP_UI checks=%d failures=%d" % [checks, failures])
	print("DUNGEON_PREP_UI_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(1 if failures > 0 else 0)
