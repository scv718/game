extends SceneTree

## 실제 뷰포트에 입력을 보내 명패, 나가기, 시설별 공간과 Esc 처리 순서를 확인한다.

var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	checks += 1
	failures += int(not ok)
	print(("PASS " if ok else "FAIL ") + message)


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _click(at: Vector2) -> void:
	var hover := InputEventMouseMotion.new()
	hover.position = at
	hover.global_position = at
	root.push_input(hover, true)
	for down in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.position = at
		click.global_position = at
		click.pressed = down
		root.push_input(click, true)
	await _frames(3)


func _esc() -> void:
	for down in [true, false]:
		var key := InputEventKey.new()
		key.keycode = KEY_ESCAPE
		key.physical_keycode = KEY_ESCAPE
		key.pressed = down
		root.push_input(key, true)
	await _frames(3)


func _start() -> void:
	root.size = Vector2i(1280, 720)
	root.get_node("GameTime").set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _frames(40)


func _run() -> void:
	await _start()
	var supply: Control = get_first_node_in_group("village_supply_ui")
	var options := current_scene.get_node("OptionsMenu")
	var clock := root.get_node("GameTime")
	var speed: float = clock.get_time_scale()
	var interior: Script = load("res://scripts/shop_interior_ui.gd")
	for kind in ["svc_trading", "svc_kitchen", "grocery"]:
		var shop: Control = interior.open_in(self, kind)
		await _frames(5)
		_check(supply.visible and shop.visible, kind + " opens the counter")
		_check(not shop._purse.visible and supply._close_button.is_visible_in_tree() and supply._close_button.tooltip_text.contains("마을로"), kind + " has a single visible exit")
		await _click(supply._close_button.get_global_rect().get_center())
		_check(not supply.visible and not shop.visible and shop._stage.room == null, kind + " leaves via the top button")
		_check(is_equal_approx(clock.get_time_scale(), speed), kind + " restores time")
		shop.close()

	for kind in ["svc_smithy", "svc_runesmith", "svc_alchemy"]:
		var shop: Control = interior.open_in(self, kind)
		var stage: Control = shop._stage
		await _frames(5)
		stage._process(1.0)
		var bench: Control = stage.notice
		var at: Vector2 = bench.global_position + Vector2(bench.size.x * 0.5, -23 * bench.factor)
		await _click(at)
		_check(stage._chosen == stage.BOARD and (supply.visible or shop._panel.visible), kind + " opens from the station label")
		await _esc()
		stage._process(1.0)
		_check(shop.visible and stage._chosen == "" and bench.visible and not options.visible, kind + " returns to the room")
		if kind == "svc_alchemy":
			var clerk: Node3D = stage.actors[stage.KEEP]
			await _click(stage.project(clerk.global_position + 1.3 * Vector3.UP))
			_check(supply.visible and stage._chosen == stage.KEEP, "keeper is clickable immediately after brewing")
			await _click(supply._close_button.get_global_rect().get_center())
			stage._process(1.0)
			_check(not supply.visible and bench.visible and stage._chosen == "", "closing the guild desk restores the flask")
		shop.close()

	for group in ["care_ui", "expedition_ui", "inn_roster_ui", "death_ledger_view"]:
		var modal := get_first_node_in_group(group)
		modal.open()
		await _frames(4)
		var studio: Control = modal._room if group == "death_ledger_view" else modal._studio
		_check(studio.room != null and studio.camera != null and studio.world.own_world_3d, group + " opens its own space")
		if group == "care_ui":
			var ward: Node = studio.room
			for b in modal.find_children("*", "Button", true, false):
				if b.get_meta("tab", "") == "bath":
					await _click(b.get_global_rect().get_center())
					break
			_check(modal.section() == "bath" and not is_instance_valid(ward) and studio.room != null, "bath replaces the infirmary")
		await _esc()
		var open: bool = modal.is_open() if modal.has_method("is_open") else modal.visible
		_check(not open and not options.visible, group + " closes before settings")
		_check(studio.room == null and studio.world.render_target_update_mode == SubViewport.UPDATE_DISABLED, group + " releases meshes and stops rendering")
		modal.close()
		if options.visible:
			options.close()
	var hud := get_first_node_in_group("command_hud_3d")
	hud.toggle_squad_window()
	await _frames(7)
	var yard: Control = hud.squad_window
	var lane: Control = yard.list.get_child(1)
	await _click(lane.global_position + lane.size * Vector2(0.5, 0.3))
	var mark: MeshInstance3D = yard._stage.room.get_node_or_null("SquadMark")
	_check(mark != null and mark.visible and mark.position.distance_to(yard._stage.room.SQUADS[1]) < 0.05, "selection is on the ground under the second squad")
	await _esc()
	_check(yard._stage.room == null and not options.visible, "squad yard released")
	for site in get_nodes_in_group("service_buildings_3d"):
		var kind: String = site.get_meta("service_type", "")
		if kind in ["svc_training", "svc_engineer"]:
			hud._building_selected(site.get_node("Interact"))
			await _frames(3)
			_check(hud.context_panel.visible, kind + " shows its building panel")
			await _esc()
			_check(not hud.context_panel.visible and not options.visible, kind + " closes without also opening settings")
			if options.visible:
				options.close()
	var keep: Node = null
	for building in get_nodes_in_group("core_buildings_3d"):
		if building.get_core_type() == "keep":
			keep = building
			break
	_check(keep != null, "the keep is available")
	if keep != null:
		hud.select_structure(keep)
		await _frames(3)
		var mail_button := hud.context_panel.find_child("KingdomLettersButton", true, false) as Button
		_check(mail_button != null and mail_button.is_visible_in_tree(), "the keep shows the kingdom letters button")
		if mail_button != null:
			mail_button.pressed.emit()
			await _frames(3)
			var letters := get_first_node_in_group("kingdom_letters_ui")
			_check(letters != null and letters.is_open() and hud.context_panel.visible, "letter book overlaps the selected keep")
			await _esc()
			_check(letters != null and not letters.is_open() and not options.visible, "Esc closes the letter book before settings")
		hud.close_context()
	await _esc()
	_check(options.visible, "one more Esc opens settings")
	await _esc()
	_check(not options.visible, "Esc closes settings")
	print("VILLAGE_ROOM_INPUT_ASSERTIONS=%d/%d" % [checks - failures, checks])
	quit(int(failures > 0))
