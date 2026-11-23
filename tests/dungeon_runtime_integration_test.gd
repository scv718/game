extends SceneTree

const MAIN_SCENE := "res://scenes/main_3d.tscn"


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var failures: Array[String] = []
	if not InputMap.has_action("dungeon_prep"):
		failures.append("dungeon_prep InputMap action is missing")
	else:
		var events := InputMap.action_get_events("dungeon_prep")
		if events.size() != 1:
			failures.append("dungeon_prep must have exactly one binding")
		else:
			var key := events[0] as InputEventKey
			if key == null or key.physical_keycode != KEY_P or key.unicode != 112:
				failures.append("dungeon_prep binding is not physical P / unicode 112")

	var packed := load(MAIN_SCENE) as PackedScene
	if packed == null:
		failures.append("main_3d scene failed to load")
	else:
		var main := packed.instantiate()
		root.add_child(main)
		await process_frame
		var prep_ui := main.get_node_or_null("DungeonPreparationUI/Control")
		if prep_ui == null:
			failures.append("DungeonPreparationUI/Control is not instantiated")
		else:
			var runtime := main.get_node_or_null("DungeonRuntime")
			var preparation_manager := root.get_node_or_null("DungeonPreparationManager")
			if runtime == null:
				failures.append("DungeonRuntime is not instantiated")
			elif preparation_manager == null \
					or not preparation_manager.run_started.is_connected(Callable(runtime, "begin_run")):
				failures.append("DungeonPreparationManager.run_started is not connected to DungeonRuntime.begin_run")
			var press := InputEventKey.new()
			press.physical_keycode = KEY_P
			press.unicode = 112
			press.pressed = true
			Input.parse_input_event(press)
			await process_frame
			# 2026-11-23: P키는 노드 지도 원정 창(ExpeditionUI3D)이 연다. 옛 준비 창은 키로 열리지 않는다.
			var expedition_ui := main.get_node_or_null("ExpeditionUI")
			if expedition_ui == null or not expedition_ui.is_open():
				failures.append("P input did not open ExpeditionUI")
			if prep_ui.is_open():
				failures.append("P input still opens the old DungeonPreparationUI")
			var release := InputEventKey.new()
			release.physical_keycode = KEY_P
			release.unicode = 112
			release.pressed = false
			Input.parse_input_event(release)

		main.queue_free()

	if failures.is_empty():
		print("DUNGEON_RUNTIME_INTEGRATION_RESULT=PASS")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		print("DUNGEON_RUNTIME_INTEGRATION_RESULT=FAIL")
		quit(1)
