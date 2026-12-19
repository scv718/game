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
	await click(ui.repairs.get_global_rect().get_center())
	check(ui.context_panel.visible and ui.selected_building == tower, phase + " report selects the damaged tower")
	ui.close_context()


func run() -> void:
	root.content_scale_size = Vector2i.ZERO
	root.size = Vector2i(1280, 720)
	root.get_node("GameSettings").show_minimap = true
	var clock = root.get_node("GameTime")
	clock.set_auto_advance(false)
	main = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	cam = main.get_node("CameraController3D")
	cam.edge_scroll_enabled = false
	await frames(30)
	ui = get_first_node_in_group("command_hud_3d")
	var origin = cam.position
	var pos = ui.map.get_global_rect().get_center() + Vector2(9, 8)
	await click(pos)
	check((origin - cam.position).length() > 2, "minimap click pans world")
	var start = Vector2(576, 410)
	var delta = Vector2(51, 23)
	var p = cam.position
	await move(start, Vector2.ZERO, 0)
	await mouse(start, MOUSE_BUTTON_MIDDLE, true)
	await move(start + delta, delta, MOUSE_BUTTON_MASK_MIDDLE)
	await mouse(start + delta, MOUSE_BUTTON_MIDDLE, false)
	check((cam.position - p).length() > 0.5, "middle mouse world pan")
	await click(ui.fold.get_global_rect().get_center())
	check(ui.folded and not ui.report.visible, "click folds report")
	await click(ui.fold.get_global_rect().get_center())
	var parent = ui.dock.get_child(0)
	await click(parent.get_child(1).get_global_rect().get_center())
	check(ui.open_menu != null and ui.open_menu.visible, "village menu")
	if ui.open_menu != null:
		await click(ui.find_child("Dock_production", true, false).get_global_rect().get_center())
		var supply = get_first_node_in_group("village_supply_ui")
		check(supply.visible, "production window from dropdown")
		supply.close()
	await frames(4)
	await click(parent.get_child(2).get_global_rect().get_center())
	if ui.open_menu != null:
		await click(ui.find_child("Dock_squad", true, false).get_global_rect().get_center())
	check(ui.squad_window.visible, "army dropdown opens squad screen")
	if ui.squad_window.visible:
		var head = ui.squad_window.get_child(0).get_child(0)
		var point = head.get_global_rect().get_center()
		var old = ui.squad_window.position
		await move(point, Vector2.ZERO, 0)
		await mouse(point, MOUSE_BUTTON_LEFT, true)
		await move(point + Vector2(34, 1), Vector2(34, 1), MOUSE_BUTTON_MASK_LEFT)
		await mouse(point + Vector2(34, 1), MOUSE_BUTTON_LEFT, false)
		check(ui.squad_window.position.x > old.x + 20, "floating window drag")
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
