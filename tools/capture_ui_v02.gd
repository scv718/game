extends SceneTree

## UI v0.2 검수 캡처(2026-12-03). 실제 main_3d 장면에서 HUD와 창을 띄워 PNG로 저장한다.
## 사용: Godot --audio-driver Dummy --path . -s res://tools/capture_ui_v02.gd -- [장면 이름 ...]
## 장면 이름을 주지 않으면 전부 찍는다. 창 모드(헤드리스 아님)로 실행해야 그림이 나온다.

const OUTPUT := "D:/game-art/ui_v02_pc_20261203"
var main: Node
var ui: Control
var only: PackedStringArray


func _initialize() -> void:
	only = PackedStringArray(OS.get_cmdline_user_args())
	call_deferred("_run")


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _shot(name: String, size: Vector2i) -> void:
	root.content_scale_size = Vector2i.ZERO
	root.size = size
	DisplayServer.window_set_size(size)
	await _frames(20)
	if ui != null:
		ui._refresh()
		ui._layout()
	await _frames(4)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s_%dx%d.png" % [OUTPUT, name, size.x, size.y])
	print("CAPTURED ", name, " ", size)


func _want(name: String) -> bool:
	return only.is_empty() or name in only


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(OUTPUT)
	if _want("title"):
		var title: Node = load("res://scenes/title_screen.tscn").instantiate()
		root.add_child(title)
		await _shot("title", Vector2i(1600, 900))
		title.get_node("%LoadGame").pressed.emit()
		await _shot("title_load", Vector2i(1600, 900))
		title.queue_free()
		paused = false
		await _frames(2)
		if only.size() == 1:
			quit(0)
			return
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	main = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _frames(30)
	ui = get_first_node_in_group("command_hud_3d")
	var resources := root.get_node("VillageResources")
	resources.add("gold", 500)
	resources.add("wood", 240)
	resources.add("stone", 120)
	root.get_node("InnCapacity").upgrade()
	var looks := ["ui_review_0", "ui_review_1", "ui_review_2", "ui_review_3", "ui_review_4"]
	for i in 5:
		var merc := MercenaryData.new()
		merc.id = looks[i]
		merc.display_name = ["미렐", "아린", "세오", "유나", "노엘"][i]
		merc.level = [6, 4, 5, 2, 3][i]
		merc.set_defense_zone(MercenaryData.DefenseZone.WEST)
		root.get_node("MercenaryRoster").add_mercenary(merc)
	await _frames(5)
	ui._refresh()
	if _want("day"):
		await _shot("day", Vector2i(1920, 1080))
		await _shot("day", Vector2i(1600, 900))
		await _shot("day", Vector2i(1280, 720))
	if _want("day_select"):
		ui.toggle_elites()
		ui._select_slot(0)
		await _shot("day_select", Vector2i(1600, 900))
		await _shot("day_select", Vector2i(1920, 1080))
		ui.close_context()
		ui.toggle_elites()
	for window in ["inn_roster_ui", "village_supply_ui", "recruitment_ui"]:
		if _want(window):
			ui._open_management(window)
			await _shot(window, Vector2i(1600, 900))
			var node := get_first_node_in_group(window)
			if node != null and node.has_method("close"):
				node.close()
	if _want("merc_detail"):
		var window = load("res://scripts/merc_detail_window_3d.gd").open_in(self, "ui_review_0")
		await _shot("merc_detail", Vector2i(1600, 900))
		await _shot("merc_detail", Vector2i(1280, 720))
		window.close()
	for entry in [["ledger", "death_ledger_view", ""], ["worldmap", "world_map_overlay", ""], ["expedition", "expedition_ui", ""], ["care", "care_ui", "infirmary"], ["bath", "care_ui", "bath"]]:
		if not _want(entry[0]):
			continue
		var node := get_first_node_in_group(entry[1])
		if node == null:
			print("MISSING ", entry[1])
			continue
		if entry[2] != "" and node.has_method("open_section"):
			node.open_section(entry[2])
		else:
			node.open()
		await _shot(entry[0], Vector2i(1600, 900))
		node.close()
	if _want("squad"):
		ui.toggle_squad_window()
		await _shot("squad", Vector2i(1600, 900))
		ui.toggle_squad_window()
	if _want("operations"):
		ui.toggle_operations_board()
		await _shot("operations", Vector2i(1600, 900))
		ui.toggle_operations_board()
	if _want("build"):
		var placement := main.get_node("BuildingPlacement3D")
		placement._toggle_catalog()
		await _shot("build", Vector2i(1600, 900))
		placement._toggle_catalog()
	if _want("tavern"):
		load("res://scripts/tavern_interior_ui.gd").open_in(self)
		await _shot("tavern", Vector2i(1600, 900))
		var tavern := get_first_node_in_group("tavern_interior_ui")
		if tavern != null and tavern.has_method("close"):
			tavern.close()
	if _want("letters"):
		load("res://scripts/kingdom_letters_ui_3d.gd").open_in(self)
		await _shot("letters", Vector2i(1600, 900))
		var letters := get_first_node_in_group("kingdom_letters_ui")
		if letters != null and letters.has_method("close"):
			letters.close()
	if _want("options"):
		var options := main.get_node("OptionsMenu")
		options.open()
		await _shot("options", Vector2i(1600, 900))
		options.close()
	if _want("night"):
		time.advance(time.get_phase_duration() + 0.1)
		await _frames(30)
		ui._select_slot(0)
		await _shot("night", Vector2i(1920, 1080))
		await _shot("night", Vector2i(1600, 900))
		await _shot("night", Vector2i(1280, 720))
		ui.gates_open = true
		ui._layout()
		await _shot("night_gates", Vector2i(1920, 1080))
		ui.gates_open = false
	print("CAPTURE_DONE")
	quit(0)
