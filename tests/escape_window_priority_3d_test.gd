extends SceneTree

var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
	print(("PASS: " if condition else "FAIL: ") + label)

func press_escape() -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_ESCAPE
	event.pressed = true
	root.push_input(event)
	await process_frame

func run() -> void:
	root.size = Vector2i(1280, 720)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	for i in 20:
		await process_frame
	var options: Node = main.get_node("OptionsMenu")
	for group_name in ["world_map_overlay", "dungeon_preparation_ui", "death_ledger_view", "recruitment_ui", "inn_roster_ui", "village_supply_ui"]:
		var window := get_first_node_in_group(group_name)
		check(window != null, group_name + " exists")
		if window == null:
			continue
		window.open()
		await process_frame
		check(window.visible, group_name + " opens")
		await press_escape()
		check(not window.visible and not options.visible, group_name + " closes before options")
	var hud := get_first_node_in_group("command_hud_3d")
	hud.toggle_squad_window()
	await press_escape()
	check(not hud.squad_window.visible and not options.visible, "squad window closes before options")
	var placement := get_first_node_in_group("building_placement_3d")
	placement._toggle_catalog()
	await press_escape()
	check(not placement.is_catalog_open() and not options.visible, "building catalog closes before options")
	var was_paused := paused
	var speed := Engine.time_scale
	var prep := preload("res://scripts/night_prep_ui.gd").open_in(self)
	await process_frame
	check(prep.visible and not options.visible, "night preparation opens alone")
	await press_escape()
	check(not prep.visible and not options.visible, "night preparation closes before options")
	check(paused == was_paused and is_equal_approx(Engine.time_scale, speed), "closing night preparation preserves time")
	await press_escape()
	check(options.visible, "escape opens options when no window is open")
	await press_escape()
	check(not options.visible, "escape closes options")
	print("ESCAPE_WINDOW_ASSERTIONS=%d/%d" % [checks - failures, checks])
	print("ESCAPE_WINDOW_RESULT=%s" % ("PASS" if failures == 0 else "FAIL"))
	main.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)
