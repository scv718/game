extends SceneTree

var checks := 0
var failures := 0
var main: Node
var ui: Control
var capture := false
const OUTPUT := "D:/game-art/ui_review_20261104"

func _initialize() -> void:
	capture = "--capture" in OS.get_cmdline_user_args()
	call_deferred("_run")

func _check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
	print(("PASS: " if value else "FAIL: ") + message)

func _frames(count: int) -> void:
	for i in count:
		await process_frame

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(OUTPUT)
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	main = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _frames(30)
	ui = get_first_node_in_group("command_hud_3d")
	_check(ui != null, "redesigned HUD loads in actual main scene")
	if ui == null:
		quit(1)
		return
	_check(ui.cards.size() == 5, "five elite quick slots")
	_check(main.find_child("MiniMap3D", true, false) == null, "no minimap in the game HUD")
	_check(not main.get_node("HUD/StatusPanel").visible, "old overlapping status panel hidden")
	_check(not main.get_node("HUD/TacticalCommandUI3D/TacticalPanel").visible, "old tactical visuals replaced while controller retained")
	var resources := root.get_node("VillageResources")
	resources.add("gold", 17)
	_check(str(resources.get_amount("gold")) in main.get_node("HUD").get_node("%GoldLabel").text, "resource updates reach visible original label")
	var roster := main.get_node("MercenaryRoster3D")
	resources.add("wood", 50)
	root.get_node("InnCapacity").upgrade()
	for i in 5:
		var merc := MercenaryData.new()
		merc.id = "ui_review_%d" % i
		merc.display_name = ["카엘", "엘린", "브론", "세라", "로웬"][i]
		merc.set_defense_zone(MercenaryData.DefenseZone.WEST)
		root.get_node("MercenaryRoster").add_mercenary(merc)
	await _frames(5)
	ui._refresh()
	_check(ui.cards[0].id == roster.get_mercenaries()[0].id, "cards use real roster identities")
	_check(not ui.cards[4].id.is_empty(), "five actual hired mercenaries displayed after inn capacity upgrade")
	ui._select_slot(0)
	_check(ui.selected_id == ui.cards[0].id, "card selection updates context")
	_check(ui.context_panel.visible and ui.context_title.text == "카엘", "selection opens a separate window titled with the mercenary")
	ui._defend(MercenaryData.DefenseZone.NORTH)
	ui._refresh()
	_check(roster.get_mercenary(ui.selected_id).defense_zone == MercenaryData.DefenseZone.NORTH, "compass changes the actual defense zone")
	ui._defend(MercenaryData.DefenseZone.WEST)
	ui.close_context()
	_check(not ui.context_panel.visible and ui.selected_id.is_empty(), "window close button clears the selection")
	ui._select_slot(0)
	var hotkey := InputEventKey.new()
	hotkey.keycode = KEY_3
	hotkey.alt_pressed = true
	hotkey.pressed = true
	Input.parse_input_event(hotkey)
	await _frames(2)
	_check(ui.selected_id == ui.cards[2].id, "Alt+3 selects the actual third mercenary")
	hotkey = hotkey.duplicate()
	hotkey.pressed = false
	Input.parse_input_event(hotkey)
	ui._select_slot(0)
	for resolution in [Vector2i(1920, 1080), Vector2i(1600, 900), Vector2i(1280, 720)]:
		root.content_scale_size = Vector2i.ZERO
		root.size = resolution
		if capture:
			DisplayServer.window_set_size(resolution)
		await _frames(8)
		ui._layout()
		await _frames(3)
		_check_layout(resolution)
		if capture:
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(OUTPUT + "/day_%dx%d.png" % [resolution.x, resolution.y])
	_check(not ui.elite_panel.visible, "day hides the mercenary portrait column")
	ui.toggle_elites()
	ui._layout()
	_check(ui.elites_visible() and ui._field.visible, "deployment view keeps the edge portraits by day")
	ui.toggle_elites()
	ui._layout()
	_check(not ui.elite_panel.visible and not ui.gate_summary.visible, "town hides combat controls")
	_check(ui._field.visible and ui._field.watch.clock.get_global_rect().position.y < 40 and ui._field.nav.bar[4].get_global_rect().end.x > root.size.x - 60, "clock hangs from the top and commands sit in the bottom right corner")
	_check(ui.resource_labels.gold.text == str(resources.get_amount("gold")), "PC resource strip reads the live balance")
	_check(ui._field.board.day.is_visible_in_tree() and ui._field.board._rows.any(func(r): return r[0] == "report" and String(r[2]).begins_with("오늘 밤")), "day checklist carries the raid forecast")
	var fold_key := InputEventKey.new()
	fold_key.keycode = KEY_V
	fold_key.pressed = true
	Input.parse_input_event(fold_key)
	await _frames(3)
	_check(not ui._field.board.day.is_visible_in_tree() and ui._field.watch.clock.is_visible_in_tree(), "V collapses the checklist without hiding its toggle")
	fold_key = fold_key.duplicate()
	fold_key.pressed = false
	Input.parse_input_event(fold_key)
	ui._field.watch.clock.pressed.emit()
	await _frames(2)
	_check(ui._field.board.day.is_visible_in_tree(), "checklist expands from the clock")
	_check(ui.time_label.tooltip_text.begins_with("오늘 밤"), "day clock tooltip retains the raid forecast")
	_check(not ui.has_node("BattleBanner"), "central raid banner is absent")
	_check(ui.cycle_progress() < 0.5, "clock hand stays in the day half")
	var options := main.get_node("OptionsMenu")
	options.speed_buttons[0].pressed.emit()
	_check(time.get_time_scale() == 0.0, "pause uses actual GameTime")
	options.speed_buttons[2].pressed.emit()
	_check(time.get_time_scale() == 2.0, "speed uses actual GameTime")
	var space := InputEventKey.new()
	space.keycode = KEY_SPACE
	space.pressed = true
	Input.parse_input_event(space)
	await _frames(2)
	_check(time.get_time_scale() == 0.0, "Space pauses the game")
	space = space.duplicate()
	space.pressed = false
	Input.parse_input_event(space)
	time.set_time_scale(1.0)
	options.open()
	await _frames(3)
	var pointer := InputEventMouseButton.new()
	pointer.position = options.speed_buttons[0].get_global_rect().get_center()
	pointer.button_index = MOUSE_BUTTON_LEFT
	pointer.pressed = true
	Input.parse_input_event(pointer)
	await _frames(2)
	pointer = pointer.duplicate()
	pointer.pressed = false
	Input.parse_input_event(pointer)
	await _frames(2)
	_check(time.get_time_scale() == 0.0, "real pointer click reaches pause control in the ESC menu")
	options.close()
	_check(paused, "closing the menu keeps the chosen pause")
	time.set_time_scale(1.0)
	time.advance(time.get_phase_duration() + 0.1)
	await _frames(15)
	ui._refresh()
	_check(time.get_phase() == time.Phase.NIGHT, "actual day to night transition")
	_check(ui.cycle_progress() >= 0.5 and ui._field.watch.gate_plate.is_visible_in_tree() and ui._field.watch.gate_plate.help != "", "night clock and corner defense status are visible")
	_check(ui.gate_summary.tooltip_text.begins_with("남은 적"), "night defense tooltip lists remaining enemies")
	ui._field.watch.gate_plate.pressed.emit()
	_check(ui.gate_panel.visible, "night defense status opens the gate controls")
	ui._field.watch.gate_plate.pressed.emit()
	ui._layout()
	_check(ui._field.line.heroes[0].is_visible_in_tree() and not ui.tags.marks.visible, "night portraits without field numbers")
	_check(ui.management_buttons[0].disabled, "day facility commands disabled at night")
	var actor: Node = roster.get_actor(ui.selected_id)
	_check(is_instance_valid(actor), "selected roster mercenary has actual night actor")
	if is_instance_valid(actor):
		actor.take_damage(9)
		ui._refresh()
		_check(int(ui.cards[0].hp.value) == actor.current_hp, "HP bar responds to actual damage")
		ui.unit_command.select([actor])
		ui.unit_panel.find_child("SelectedRetreat", true, false).pressed.emit()
		_check(actor.get_state() == MercenaryActor3D.MercState.RETREAT, "individual retreat changes selected actor AI")
		# 2026-11-05: 집결은 지점 고르기 모드를 켜고, 클릭한 곳으로 보낸다.
		ui.unit_panel.find_child("SelectedRally", true, false).pressed.emit()
		_check(roster.is_move_order_active() and roster.move_order_ids == [ui.selected_id], "individual rally waits for a ground click")
		var point: Vector3 = actor.global_position + Vector3(6, 0, 3)
		roster.cancel_move_order()
		_check(roster.order_move([ui.selected_id], point) == 1, "rally order sent to the clicked point")
		_check(actor.get_state() == MercenaryActor3D.MercState.REGROUP and absf(actor.defense_point.x - point.x) < 0.01 and absf(actor.defense_point.z - point.z) < 0.01, "selected elite heads to the clicked point and holds there")
		_check(not ui.elite_commands.visible, "individual selection hides global commands")
	ui._cycle_gate()
	ui._refresh()
	_check(ui.selected_building is Gate3D, "gate selection context")
	if ui.selected_building is Gate3D:
		var old: bool = ui.selected_building.is_open()
		ui._toggle_gate()
		_check(ui.selected_building.is_open() != old, "gate command applies to actual gate")
	var raid_notices: Array = ui.event_items.filter(func(entry): return entry.text.contains("습격"))
	_check(raid_notices.size() == 1 and raid_notices[0].text == "야간 습격이 시작됐습니다", "night raid shows one unnumbered notice")
	ui._select_slot(0)
	ui._refresh()
	for resolution in [Vector2i(1920, 1080), Vector2i(1280, 720)]:
		root.size = resolution
		if capture:
			DisplayServer.window_set_size(resolution)
		await _frames(60)
		ui._layout()
		await _frames(3)
		_check_layout(resolution)
		if capture:
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(OUTPUT + "/night_%dx%d.png" % [resolution.x, resolution.y])
	var paused_before_report := paused
	time.advance(time.get_phase_duration() + 0.1)
	await _frames(5)
	ui._refresh()
	_check(time.get_phase() == time.Phase.DAY, "return to actual day")
	var report := ui.get_node("DayReport")
	_check(report.visible and paused, "morning report holds simulation")
	for pressed in [true, false]:
		var escape := InputEventKey.new()
		escape.keycode = KEY_ESCAPE
		escape.pressed = pressed
		root.push_input(escape, true)
		await process_frame
	await _frames(3)
	print("REPORT ESC ", paused_before_report, " -> ", paused, " visible ", report.visible, " options ", options.visible)
	_check(not report.visible and paused == paused_before_report and not options.visible, "one Escape closes just the report and restores prior pause")
	_check(not ui.management_buttons[0].disabled, "day management restored")
	# 2026-12-11: 아침에 적이 남아 있으면 지휘 패널은 그대로, 다 물리치면 숨는다.
	var spawner := get_first_node_in_group("first_encounter_spawner_3d")
	if spawner.has_lingering():
		_check(ui._field.line.heroes[0].is_visible_in_tree() and ui._field.board.raid.is_visible_in_tree(), "lingering dawn keeps the command panel")
		for e in spawner.get_enemies():
			if is_instance_valid(e) and e.alive and e.is_in_group("enemies_3d"):
				e.take_damage(99999)
		await _frames(5)
		ui._refresh()
	_check(not ui.elite_panel.visible and main.find_child("MiniMap3D", true, false) == null, "day does not restore a minimap")
	ui._open_management("inn_roster_ui")
	await _frames(4)
	var inn := get_first_node_in_group("inn_roster_ui")
	_check(inn.visible, "management navigation opens existing inn window")
	_check(not main.get_node("WorldSelection3D").can_handle_world_click(), "existing modal prevents world click through")
	if capture:
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(OUTPUT + "/inn_1280x720.png")
	inn.close()
	ui._open_management("recruitment_ui")
	await _frames(4)
	var recruitment := get_first_node_in_group("recruitment_ui")
	_check(recruitment.visible, "recruitment board opens")
	if capture:
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(OUTPUT + "/recruitment_1280x720.png")
	var workers := root.get_node("WorkerRoster")
	var workers_before: int = workers.get_count()
	recruitment._hire_buttons["lumberjack_A"].pressed.emit()
	recruitment._hire_buttons["lumberjack_A"].pressed.emit()
	_check(workers.get_count() == workers_before + 1, "recruitment card hires worker exactly once")
	_check(recruitment._hire_buttons["lumberjack_A"].disabled, "hired candidate visibly disabled")
	recruitment.close()
	ui._open_management("village_supply_ui")
	await _frames(4)
	var supply := get_first_node_in_group("village_supply_ui")
	_check(supply.visible, "production window opens")
	var recipe_id: String = CookingRecipes.get_all_recipe_ids()[0]
	var recipe := CookingRecipes.get_recipe(recipe_id)
	for ingredient in recipe.inputs:
		resources.add(ingredient, recipe.inputs[ingredient])
	var output_before: int = resources.get_amount(recipe.output)
	supply._recipe_rows[recipe_id].button.pressed.emit()
	_check(resources.get_amount(recipe.output) == output_before + recipe.output_amount, "production card crafts through actual stock transaction")
	if capture:
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(OUTPUT + "/production_1280x720.png")
	supply.close()
	var placement := main.get_node("BuildingPlacement3D")
	ui.build_button.pressed.emit()
	await _frames(3)
	_check(ui.tray.visible and ui.tray.find_child("Build_lumberyard", true, false) != null, "build button opens the construction board")
	ui.toggle_build()
	placement._set_building_type("lumberyard")
	var found := false
	var site := Vector3.ZERO
	for x in range(-100, 100, 12):
		for z in range(-100, 100, 12):
			var candidate: Vector3 = placement._snap_cell_center(Vector3(x, 0, z))
			if placement._is_valid_position(candidate):
				site = candidate
				found = true
				break
		if found:
			break
	_check(found, "valid construction site in real main world")
	if found:
		resources.add("wood", 50)
		var before := get_nodes_in_group("lumberyards_3d").size()
		var wood_before: int = resources.get_amount("wood")
		placement._try_place_at(site)
		await _frames(3)
		_check(get_nodes_in_group("lumberyards_3d").size() == before + 1, "main world construction creates actual lumberyard")
		_check(resources.get_amount("wood") == wood_before - 10, "main construction charges actual inventory once")
	var farm := (load("res://scenes/farm_3d.tscn") as PackedScene).instantiate() as Farm3D
	farm.position = Vector3(65, 0, 85)
	main.get_node("World3D").add_child(farm)
	var farmer := WorkerData.new("hud_farm_resident", "대기 농부", WorkerData.Job.FARMER)
	_check(workers.add_worker(farmer), "a hired farmer can wait on the worker roster")
	ui._building_selected(farm.get_node("Interact"))
	var picker := ui.context.find_child("WorkSiteCandidates", true, false) as OptionButton
	_check(picker != null and picker.item_count == 1 and picker.get_selected_metadata() == farmer.id, "farm shows only compatible waiting farmers")
	if picker != null:
		ui.context.find_child("WorkSiteAssign", true, false).pressed.emit()
	_check(farmer.get_workplace() == farm and farm.get_filled_slots() == 1, "assigning in the farm panel starts the actual farmer")
	var crops := ui.context.find_child("FarmCropSelect", true, false) as OptionButton
	if crops != null:
		for i in crops.item_count:
			if crops.get_item_metadata(i) == "carrot":
				crops.item_selected.emit(i)
				break
	_check(farm.crop_definition.id == "carrot" and farm.get_crops().size() == 3, "crop control replants the farm with carrots")
	var release := ui.context.find_child("WorkSiteRelease_" + farmer.id, true, false) as Button
	if release != null:
		release.pressed.emit()
	_check(not farmer.is_assigned() and workers.get_worker(farmer.id) == farmer, "release leaves the farmer available for later work")
	print("COMMAND_HUD_ASSERTIONS=%d/%d" % [checks - failures, checks])
	print("COMMAND_HUD_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)

func _check_layout(resolution: Vector2i) -> void:
	var bounds := Rect2(Vector2.ZERO, Vector2(resolution))
	var field: Control = ui._field
	var shown: Array = [field.watch, field.board, field.line, field.nav].reduce(func(all, part): return all + part.get_children(), [])
	shown = (shown + [ui.context_panel, ui.tray, ui.shelf]).filter(func(panel): return panel.is_visible_in_tree())
	_check(shown.size() > 12, "HUD controls are on screen at %s" % resolution)
	for panel in shown:
		_check(bounds.encloses(panel.get_global_rect()), "panel inside %s: %s" % [resolution, panel.name])
	for a in shown.size():
		for b in range(a + 1, shown.size()):
			_check(not shown[a].get_global_rect().intersects(shown[b].get_global_rect()), "%s and %s do not overlap at %s" % [shown[a].name, shown[b].name, resolution])
