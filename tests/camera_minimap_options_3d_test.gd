extends SceneTree

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1280, 720)
	var settings: Node = root.get_node("GameSettings")
	var original_locale: String = settings.locale
	var original_speed: float = settings.camera_speed_multiplier
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await process_frame
	await process_frame
	var camera: Node = main.get_node("CameraController3D")
	_check(is_equal_approx(camera._ortho_size_for_zoom(camera.min_zoom), 290.0), "world zoom out stops at 290")
	_check(camera.edge_scroll_direction_for_position(Vector2(1, 360), Vector2(1280, 720)) == Vector2.LEFT,
		"left screen edge pans west only")
	_check(camera.edge_scroll_direction_for_position(Vector2(1279, 360), Vector2(1280, 720)) == Vector2.RIGHT,
		"right screen edge pans east")
	_check(camera.edge_scroll_direction_for_position(Vector2(640, 1), Vector2(1280, 720)) == Vector2.UP,
		"top edge pans north")
	_check(camera.edge_scroll_direction_for_position(Vector2(1279, 719), Vector2(1280, 720)).is_equal_approx(Vector2(1, 1).normalized()),
		"corner edge pan is normalized diagonally")
	_check(main.find_child("MiniMap3D", true, false) == null, "day has no minimap")
	var map: Node = main.get_node("WorldMapOverlay/Control")
	map.open()
	await process_frame
	var west: Vector2 = map.world_to_map(Vector2(-WorldCoords3D.WORLD_HALF_UNITS, 0))
	var east: Vector2 = map.world_to_map(Vector2(WorldCoords3D.WORLD_HALF_UNITS, 0))
	_check(west.x >= 0.0 and east.x <= map.size.x and east.x > west.x,
		"expanded 3D world fits inside full map")
	map.close()
	var options: CanvasLayer = main.get_node("OptionsMenu")
	options.open()
	_check(options.is_open() and paused, "ESC options menu can pause gameplay")
	var panel := options.get_node("Backdrop/Panel") as Control
	for size in [Vector2i(960, 540), Vector2i(1280, 720), Vector2i(1920, 1080)]:
		root.size = size
		for page in ["Game", "Display", "Audio"]:
			var tab := options.find_child("Options_" + page, true, false) as Button
			if tab == null and page == "Audio" and options.mute_check == null:
				continue
			_check(is_instance_valid(tab) and tab.is_visible_in_tree(), "options has %s tab at %s" % [page, size])
			if tab == null:
				continue
			tab.pressed.emit()
			for frame in 5:
				await process_frame
			_check(root.get_visible_rect().encloses(panel.get_global_rect()) and panel.get_global_rect().encloses(options.resume_button.get_global_rect()), "options panel and resume fit on %s at %s" % [page, size])
			_check(options.confine_check.visible == (page == "Display") and options.save_button.is_visible_in_tree() == (page == "Game"), "only active page settings are shown")
	root.size = Vector2i(1280, 720)
	var detail := options.find_child("ToggleBattleDetail", true, false) as CheckBox
	options.find_child("Options_Display", true, false).pressed.emit()
	_check(detail != null and not detail.is_visible_in_tree(), "battle-only detail leaves the day settings uncluttered")
	settings.set_camera_speed(1.7)
	_check(is_equal_approx(settings.camera_speed_multiplier, 1.7), "camera speed setting applies")
	settings.set_language("ko")
	_check(options.get_node("Backdrop/Panel/Margin/Column/TitleLabel").text == "옵션",
		"Korean option labels apply immediately")
	_check(main.get_node("HUD/StatusPanel/WoodLabel").text.begins_with("목재"),
		"HUD switches to Korean")
	settings.set_language("en")
	_check(options.get_node("Backdrop/Panel/Margin/Column/TitleLabel").text == "Options",
		"English option labels apply immediately")
	_check(main.get_node("HUD/TacticalCommandUI3D/TacticalPanel/Title").text == "Tactical Command (NIGHT)",
		"English selection translates other gameplay panels")
	options.close()
	_check(not paused, "closing options resumes gameplay")
	var minimap_option := options.find_child("ShowMinimap", true, false) as CheckBox
	_check(minimap_option == null, "options cannot restore the removed minimap")
	time.advance(time.get_phase_duration() + 0.1)
	await create_timer(0.3).timeout
	_check(time.get_phase() == time.Phase.NIGHT and main.find_child("MiniMap3D", true, false) == null, "no minimap at night")
	options.open()
	options.find_child("Options_Display", true, false).pressed.emit()
	_check(detail != null and detail.is_visible_in_tree(), "battle detail is under Display during combat")
	if detail != null:
		detail.button_pressed = true
		_check(main.get_node("VillageOverview3D").is_battle_detailed(), "setting switches on detailed combat terrain")
		detail.button_pressed = false
		_check(not main.get_node("VillageOverview3D").is_battle_detailed(), "turning it off restores the terrain")
	options.close()
	time.advance(time.get_phase_duration() + 0.1)
	await create_timer(0.3).timeout
	_check(time.get_phase() == time.Phase.DAY and main.find_child("MiniMap3D", true, false) == null, "no minimap at dawn")
	settings.set_camera_speed(original_speed)
	settings.set_language(original_locale)
	print("CAMERA_MINIMAP_OPTIONS_3D_RESULT=", "PASS" if failures == 0 else "FAIL")
	main.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)


func _check(ok: bool, label: String) -> void:
	print("PASS: " if ok else "FAIL: ", label)
	if not ok:
		failures += 1
