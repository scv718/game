extends SceneTree

## UI 점검 캡처: 지도(M), 사망 기록부(L), 원정 준비(P), ESC 메뉴, 부대 창(U).

const OUT := "D:/game-art/ui_review_20261104"


func _initialize() -> void:
	call_deferred("_run")


func _shot(name: String) -> void:
	for i in 20:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/win_%s.png" % [OUT, name])


func _action(action: String) -> void:
	for pressed in [true, false]:
		var ev := InputEventAction.new()
		ev.action = action
		ev.pressed = pressed
		Input.parse_input_event(ev)
		await process_frame


func _run() -> void:
	root.size = Vector2i(1280, 720)
	DisplayServer.window_set_size(root.size)
	root.get_node("GameTime").set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 40:
		await process_frame
	for entry in [["world_map", "map"], ["death_ledger", "ledger"], ["dungeon_prep", "dungeon"]]:
		await _action(entry[0])
		await _shot(entry[1])
		await _action(entry[0])
		await _action("ui_cancel")
		for i in 5:
			await process_frame
	main.get_node("OptionsMenu").open()
	await _shot("options")
	main.get_node("OptionsMenu").close()
	root.get_node("VillageResources").add("gold", 60)
	var hud := get_first_node_in_group("command_hud_3d")
	get_first_node_in_group("squad_roster_3d").hire_leader()
	hud.toggle_squad_window()
	await _shot("squads")
	print("CAPTURE_DONE")
	quit(0)
