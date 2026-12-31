extends SceneTree

## 시간판 HUD(2026-12-22) 실제 입력 검사: 건물 직접 누르기, 일꾼·초상·휘장 끌어 놓기, 깃발 누르기, 건설판, 화면 전환.

var ui: Control
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _check(ok: bool, message: String) -> void:
	failures += int(not ok)
	print("PASS: " if ok else "FAIL: ", message)


func _button(at: Vector2, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.position = at
	e.global_position = at
	e.button_index = MOUSE_BUTTON_LEFT
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	e.pressed = down
	Input.parse_input_event(e)
	await _frames(2)


func _move(at: Vector2, by: Vector2, held: bool) -> void:
	var e := InputEventMouseMotion.new()
	e.position = at
	e.global_position = at
	e.relative = by
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
	Input.parse_input_event(e)
	await _frames(2)


func _click(node: Control) -> void:
	var at := node.get_global_rect().get_center()
	await _move(at, Vector2.ZERO, false)
	await _button(at, true)
	await _button(at, false)


func _drag(from: Control, to: Control) -> void:
	var a := from.get_global_rect().get_center()
	var b := to.get_global_rect().get_center()
	await _move(a, Vector2.ZERO, false)
	await _button(a, true)
	for i in 4:
		await _move(a.lerp(b, (i + 1) / 4.0), (b - a) / 4.0, true)
	await _button(b, false)
	await _frames(3)


func _key(code: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		Input.parse_input_event(e)
	await _frames(4)


func _run() -> void:
	root.content_scale_size = Vector2i.ZERO
	root.size = Vector2i(1600, 900)
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	main.get_node("CameraController3D").edge_scroll_enabled = false
	root.add_child(main)
	current_scene = main
	await _frames(30)
	ui = get_first_node_in_group("command_hud_3d")
	root.get_node("VillageResources").add("gold", 300)
	root.get_node("VillageResources").add("wood", 100)
	var merc := MercenaryData.new("board_elite", "검수 정예")
	merc.set_defense_zone(MercenaryData.DefenseZone.WEST)
	root.get_node("MercenaryRoster").add_mercenary(merc)
	ui._refresh()
	await _frames(4)
	# 마을 화면
	_check(not ui.shelf.visible and not ui.tray.visible and ui._field.nav.build.is_visible_in_tree() and not ui.elites_visible(), "town opens without permanent worker cards")
	_check(main.find_child("OpenVillageOverview", true, false) == null and main.find_child("VillageOverviewControls", true, false) == null, "no village preview controls")
	_check(not ui.graves.visible and ui._field.watch.worker.is_visible_in_tree(), "empty record count hidden, workforce available")
	await _click(ui._field.watch.speeds[2])
	await _key(KEY_SPACE)
	_check(time.get_time_scale() == 0, "pause at double speed")
	await _key(KEY_SPACE)
	_check(time.get_time_scale() == 2, "double speed restored")
	await _click(ui._field.watch.speeds[1])
	await _click(ui._field.watch.worker)
	_check(ui.shelf.is_visible_in_tree(), "worker count opens staffing")
	var workers := root.get_node("WorkerRoster")
	await _click(ui.shelf.find_child("EmptySlot", true, false))
	_check(workers.get_count() == 1, "clicking an empty slot hires a worker")
	if workers.get_count() == 1:
		var worker: WorkerData = workers.get_workers()[0]
		var sites: Array = ui.Shelf.sites(self)
		await _drag(ui.shelf.find_child("Worker_" + worker.id, true, false), ui.shelf.find_child("Site_%d" % sites[1].get_instance_id(), true, false))
		_check(worker.get_workplace() == sites[1], "dragging a worker moves them to the other site")
		await _drag(ui.shelf.find_child("Worker_" + worker.id, true, false), ui.shelf.find_child("Rest", true, false))
		_check(not worker.is_assigned(), "dragging a worker to the rest plate frees them")
	await _key(KEY_ESCAPE)
	_check(not ui.shelf.visible and not main.get_node("OptionsMenu").visible, "escape closes only the worker list")
	await _inn_staffing(workers)
	_check(ui.tags.find_children("Sign_*", "", true, false).is_empty(), "no floating building or workplace controls")
	var tavern: Node3D = get_nodes_in_group("core_buildings_3d").filter(func(n): return n.get_core_type() == "tavern").front()
	var at := root.get_camera_3d().unproject_position(tavern.global_position + Vector3.UP * 3.0)
	await _move(at, Vector2.ZERO, false)
	_check(root.gui_get_hovered_control() == null, "tavern body is clear of controls")
	await _button(at, true)
	await _button(at, false)
	var room := get_first_node_in_group("tavern_interior_ui")
	_check(room != null and room.visible, "tavern building opens the tavern")
	if room != null:
		room.close()
	await _frames(4)
	var placement := main.get_node("BuildingPlacement3D")
	await _build_board(main, placement)
	await _click(ui.tray.find_child("Build_farm", true, false))
	_check(placement.is_active(), "farm tile starts placing a farm")
	ui._refresh()
	_check(not ui.tray.is_visible_in_tree(), "the tray steps aside while placing")
	await _key(KEY_ESCAPE)
	ui._refresh()
	_check(not placement.is_active() and ui.tray.visible, "escape stops placing and returns to the build board")
	await _key(KEY_ESCAPE)
	_check(not ui.tray.visible and not main.get_node("OptionsMenu").visible, "escape closes the build board before the options menu")
	var shortcut: Button = ui._field.board.tasks.filter(func(b): return b.is_visible_in_tree() and b.data.id == "farm").front()
	await _click(shortcut)
	_check(placement.is_active() and placement._building_type == "farm" and not ui.build_open, "the farm to-do starts placing without opening the build board")
	placement._set_active(false)
	await _frames(4)
	ui._refresh()
	# 배치 화면
	await _click(ui._field.nav.post)
	await _frames(60)
	_check(ui.elites_visible() and ui._field.line.heroes[0].is_visible_in_tree() and ui._field.line.parties[0].is_visible_in_tree() and not ui.shelf.visible, "post view shows portraits and banners")
	_check(ui.tags.marks.is_visible_in_tree() and ui.preview.visible and ui.preview.marks.size() == ui._squads().squads.size(), "post view previews every squad at its post")
	var front: Button = ui.tags.flags["front"]
	_check(front.is_visible_in_tree() and ui.tags.flags["square"].is_visible_in_tree(), "all posts from the front to the square are on screen")
	await _drag(ui._field.line.heroes.filter(func(b): return b.data.id == merc.id).front(), front)
	_check(DefensePosts3D.post_of_merc(merc) == "front", "dropping a portrait on a flag stations that mercenary")
	var squad: Dictionary = ui._squads().squads[0]
	var banner: Button = ui._field.line.parties.filter(func(b): return b.data.id == squad.id).front()
	await _drag(banner, front)
	_check(DefensePosts3D.post_of_squad(squad) == "front", "dropping a banner on a flag stations that squad")
	await _click(banner)
	_check(ui.selected_squad == squad.id and ui.context_panel.visible, "clicking a banner opens that squad")
	await _click(ui.tags.flags["camp"])
	_check(DefensePosts3D.post_of_squad(squad) == "camp", "clicking a flag stations the picked squad")
	ui.close_context()
	await _key(KEY_U)
	_check(ui.squad_window.visible and not ui.squad_summary.visible, "training opens on the selected unit, without duplicate totals")
	await _click(ui.squad_window.find_child("SquadDetails", true, false))
	_check(ui.squad_summary.is_visible_in_tree() and ui.squad_summary.text.contains("감시탑"), "expanded staffing includes tower assignments")
	await _click(ui.squad_window.find_child("SquadDetails", true, false))
	await _key(KEY_ESCAPE)
	_check(not ui.squad_window.visible, "closing the training view returns to the field")
	# 밤에는 전투 화면으로 바뀌고 아침에 돌아온다
	await _click(ui._field.nav.post)
	time.advance(time.get_phase_duration() + 0.1)
	await _frames(10)
	_check(ui._field.board.raid.is_visible_in_tree() and ui._field.line.heroes[0].is_visible_in_tree() and not ui._field.nav.build.visible and not ui.tray.visible and not ui.shelf.visible, "night switches to the battle view")
	root.size = Vector2i(960, 540)
	await _frames(8)
	_check(not ui.tags.marks.visible and ui._field.line.parties[0].is_visible_in_tree(), "night hides field numbers but keeps squad cards at 960x540")
	_check(ui.find_child("MiniMap3D", true, false) == null, "no minimap after resize")
	await _key(KEY_B)
	_check(not ui.build_open and not ui._field.nav.build.visible and not placement.is_catalog_open(), "B builds nothing during battle")
	_check(not ui._field.nav.post.visible and not ui.preview.visible, "the town view and the preview are closed during battle")
	print("BOARD_HUD_RESULT=", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(1 if failures else 0)


## 건설판: B와 단추로 여닫기, 목록이 빠짐없는지, 못 짓는 이유, 다른 창·글자 입력 중의 B, 민가 한 채 짓기.
func _inn_staffing(workers: Node) -> void:
	var previous := root.size
	root.size = Vector2i(960, 540)
	var resident := WorkerData.new("test_lumber", "Lumberjack A", WorkerData.Job.LUMBERJACK)
	workers.add_worker(resident)
	await _frames(6)
	var inn := get_first_node_in_group("inn_roster_ui")
	inn.open()
	inn._tabs.current_tab = 1
	await _frames(6)
	var assign: Button = inn._assign_buttons[resident.id]
	_check(inn._manage_workers.is_visible_in_tree() and assign.text.contains("벌목장"), "residents have a named site and a link to hiring")
	await _click(assign)
	_check(resident.is_assigned() and resident.get_workplace().has_meta("work_site"), "the inn receives the placement click")
	if resident.is_assigned():
		await _click(inn._unassign_buttons[resident.id])
		_check(not resident.is_assigned(), "the inn can return that resident to rest")
	await _click(inn._manage_workers)
	_check(not inn.visible and ui.shelf.is_visible_in_tree(), "the inn opens village worker management")
	if inn.visible:
		inn.close()
	if ui.shelf.visible:
		await _key(KEY_ESCAPE)
	inn._tabs.current_tab = 0
	workers.remove_worker(resident)
	root.size = previous
	await _frames(10)


func _build_board(main: Node, placement: Node) -> void:
	await _key(KEY_B)
	_check(ui.tray.is_visible_in_tree() and not placement.is_catalog_open(), "B opens the build board, not the old list")
	var catalog: Array = placement.get_building_catalog().map(func(e): return e.asset_name)
	for id in catalog:
		var tile := ui.tray.find_child("Dock_move" if id == "move" else "Build_" + id, true, false) as Button
		var picture: Texture2D = tile.get_meta("art").texture if tile else null
		var valid := picture != null and picture.get_width() > 0 and picture.get_height() > 0
		if id != "move":
			valid = valid and picture.resource_path == "res://ui/build/%s.png" % id
		_check(valid, "catalog tile draws its picture: %s" % id)
	for size in [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(1152, 648), Vector2i(1024, 768), Vector2i(960, 540), Vector2i(2560, 1080), Vector2i(1600, 900)]:
		root.size = size
		await _frames(4)
		ui._refresh()
		await _frames(2)
		var board: Rect2 = ui.tray.get_global_rect()
		_check(Rect2(Vector2.ZERO, size).encloses(board) and not ui._field.covers(board), "build board clears active controls at %s" % size)
		_check(not ui.shelf.visible and not ui.tags.visible, "building replaces jobs and tags at %s" % size)
		for page in 2:
			ui.tray._turn(page)
			await _frames(2)
			for tile in ui.tray._pages[page].find_children("Build_*", "Button", true, false):
				_check(board.encloses(tile.get_global_rect()) and tile.size.y >= 34 and tile.is_visible_in_tree(), "%s is inside the board at %s" % [tile.name, size])
		ui.tray._turn(0)
	await _key(KEY_B)
	_check(not ui.tray.visible, "B closes the build board")
	await _click(ui._field.nav.build)
	_check(ui.tray.visible, "the build button opens the board")
	await _click(ui.tray.tabs.get_child(1))
	await _click(ui.tray.find_child("Build_stone_wall", true, false))
	_check(ui.build_reason("stone_wall") != "" and not ui._building() and ui.tray.visible, "a locked building does not start placing")
	await _click(ui.tray.tabs.get_child(0))
	var resources := root.get_node("VillageResources")
	var wood: int = resources.get_amount("wood")
	resources.spend("wood", wood)
	ui._refresh()
	await _frames(2)
	await _click(ui.tray.find_child("Build_house", true, false))
	_check(ui.build_reason("house") == "목재 20 부족" and not ui._building(), "a building that costs too much says what is missing")
	resources.add("wood", wood)
	ui._refresh()
	await _frames(2)
	await _click(ui.tray.find_child("Build_house", true, false))
	var builder := get_first_node_in_group("town_builder_3d")
	_check(builder.mode == "house", "the house tile starts placing a house")
	await _frames(40)   # 건설 시점으로 카메라가 옮겨 간다
	var spot := Vector2.INF
	for x in range(420, 1200, 24):
		for y in range(120, 620, 24):
			if spot == Vector2.INF and not ui.covered(Rect2(Vector2(x, y), Vector2.ONE)):
				builder.update_preview(builder.ground_point(Vector2(x, y)))
				if builder._valid:
					spot = Vector2(x, y)
	var houses := SquadCapacity.house_count(self)
	await _move(spot, Vector2.ZERO, false)
	await _button(spot, true)
	await _button(spot, false)
	_check(SquadCapacity.house_count(self) == houses + 1 and resources.get_amount("wood") == wood - 20, "clicking the ground builds the house and pays for it once")
	await _key(KEY_B)
	_check(not ui._building() and ui.tray.visible, "B while placing returns to the build board")
	await _key(KEY_B)
	var typing := LineEdit.new()
	ui.add_child(typing)
	typing.grab_focus()
	typing.edit()
	await _key(KEY_B)
	_check(not ui.build_open, "B while typing does not open the build board")
	typing.queue_free()
	await _frames(2)
	for window in [get_first_node_in_group("recruitment_ui"), get_first_node_in_group("world_map_overlay"), main.get_node("OptionsMenu")]:
		window.open()
		await _frames(2)
		await _key(KEY_B)
		_check(not ui.build_open and not placement.is_catalog_open(), "B does nothing behind %s" % window.name)
		window.close()
		await _frames(2)
	TavernInteriorUI.open_in(self)
	await _frames(4)
	await _key(KEY_B)
	_check(not ui.build_open, "B in the tavern stays with the tavern")
	get_first_node_in_group("tavern_interior_ui").close()
	await _frames(4)
	await _key(KEY_B)
	_check(ui.tray.visible, "B opens the board again afterwards")
