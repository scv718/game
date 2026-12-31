extends SceneTree

var main
var ui
var cam
var failed := 0


func _initialize() -> void:
	run.call_deferred()


func frames(count) -> void:
	for i in count:
		await process_frame


func check(ok, label) -> void:
	if not ok:
		failed += 1
	print("PASS " if ok else "FAIL ", label)


func mouse(pos, button, down) -> void:
	var e = InputEventMouseButton.new()
	e.position = pos
	e.global_position = pos
	e.pressed = down
	e.button_index = button
	Input.parse_input_event(e)
	await frames(2)


func move(pos, delta, mask) -> void:
	var e = InputEventMouseMotion.new()
	e.position = pos
	e.relative = delta
	e.global_position = pos
	e.button_mask = mask
	Input.parse_input_event(e)
	await frames(2)


func click(pos) -> void:
	await move(pos, Vector2.ZERO, 0)
	await mouse(pos, MOUSE_BUTTON_LEFT, true)
	await mouse(pos, MOUSE_BUTTON_LEFT, false)


func inspect_damage(tower: Node3D, phase: String) -> void:
	var hp := SiegeTarget3D.hp_of(tower)
	var maximum := SiegeTarget3D.max_of(tower)
	var damage := int(maximum / 5.0)
	SiegeTarget3D.damage(tower, damage)
	ui._refresh()
	await frames(4)
	var percent := roundi(100.0 * (hp - damage) / maximum)
	check(SiegeTarget3D.hp_of(tower) == hp - damage, phase + " tower receives siege damage")
	check(ui.danger_target == tower and str(percent) + "%" in ui.repairs.text, phase + " report reflects tower HP")
	var notices: Array = ui._field.board.tasks + [ui._field.board.alarm]
	var shown := notices.filter(func(b): return b.is_visible_in_tree() and str(percent) + "%" in str(b.data.title))
	check(shown.size() == 1, phase + " HUD shows the damaged tower")
	if not shown.is_empty():
		await click(shown[0].get_global_rect().get_center())
	check(ui.context_panel.visible and ui.selected_building == tower, phase + " report selects the damaged tower")
	ui.close_context()


func run() -> void:
	root.content_scale_size = Vector2i.ZERO
	root.size = Vector2i(1280, 720)
	var clock = root.get_node("GameTime")
	clock.set_auto_advance(false)
	main = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	cam = main.get_node("CameraController3D")
	cam.edge_scroll_enabled = false
	await frames(30)
	ui = get_first_node_in_group("command_hud_3d")
	check(main.find_child("MiniMap3D", true, false) == null, "HUD leaves the former minimap area free")
	var start = Vector2(576, 410)
	var delta = Vector2(51, 23)
	var p = cam.position
	await move(start, Vector2.ZERO, 0)
	await mouse(start, MOUSE_BUTTON_MIDDLE, true)
	await move(start + delta, delta, MOUSE_BUTTON_MASK_MIDDLE)
	await mouse(start + delta, MOUSE_BUTTON_MIDDLE, false)
	check((cam.position - p).length() > 0.5, "middle mouse world pan")
	var today = ui._field.board.day
	await click(today.global_position + Vector2(40, 20) * ui._field.scale)
	check(ui.folded and not today.is_visible_in_tree(), "click folds report")
	await click(ui._field.watch.clock.global_position + Vector2(60, 40) * ui._field.scale)
	check(today.is_visible_in_tree(), "clicking the clock opens the report again")
	await click(ui._field.nav.bar[0].get_global_rect().get_center())
	check(ui.open_menu != null and ui.open_menu.visible, "army menu")
	if ui.open_menu != null:
		await click(ui.find_child("Dock_squad", true, false).get_global_rect().get_center())
	check(ui.squad_window.visible, "army dropdown opens squad screen")
	if ui.squad_window.visible:
		for i in 3:
			await process_frame
		var second = ui.squad_list.get_child(1)
		await click(second.get_global_rect().position + Vector2(14, 90) * ui.squad_window.k)
		check(second.name == "SquadCard_" + ui.squad_window.chosen, "clicking a lane in the training yard chooses that squad")
		ui.toggle_squad_window()
	var towers := WatchTower3D.towers(self)
	check(not towers.is_empty(), "actual scene contains watch towers")
	if towers.is_empty():
		quit(1)
		return
	await inspect_damage(towers[0], "day")
	clock.advance(clock.get_phase_duration() + 2)
	await frames(20)
	await inspect_damage(towers[0], "night")
	var e = InputEventKey.new()
	e.keycode = KEY_1
	e.pressed = true
	Input.parse_input_event(e)
	await frames(4)
	check(ui.unit_command.alive_selected().size() > 0 and ui.unit_panel.visible, "1 selects real deployed squad")
	e = e.duplicate()
	e.pressed = false
	Input.parse_input_event(e)
	print("PC_HUD_RESULT=", "PASS" if not failed else "FAIL", " failures=", failed)
	quit(1 if failed else 0)
