extends SceneTree

## 시간판 HUD(2026-12-22) 실제 입력 검사: 간판 누르기, 일꾼·초상·휘장 끌어 놓기, 깃발 누르기, 건설판, 화면 전환.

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
	_check(ui.shelf.is_visible_in_tree() and not ui.tray.visible and ui.build_button.is_visible_in_tree() and not ui.elite_panel.visible, "town view shows workers and a build button; the build board starts closed")
	var workers := root.get_node("WorkerRoster")
	await _click(ui.shelf.find_child("EmptySlot", true, false))
	_check(workers.get_count() == 1, "clicking an empty slot hires a worker")
	if workers.get_count() == 1:
		var worker: WorkerData = workers.get_workers()[0]
		var sites: Array = ui.Shelf.sites(self)
		await _drag(ui.shelf.find_child("Worker_" + worker.id, true, false), ui.shelf.get_child(1).get_child(1))
		_check(worker.get_workplace() == sites[1], "dragging a worker moves them to the other site")
		await _drag(ui.shelf.find_child("Worker_" + worker.id, true, false), ui.shelf.get_child(ui.shelf.get_child_count() - 1).get_child(1))
		_check(not worker.is_assigned(), "dragging a worker to the rest plate frees them")
	var tavern: Button = ui.tags.find_child("Sign_tavern", true, false)
	_check(tavern != null and tavern.is_visible_in_tree(), "tavern sign hangs in the town view")
	await _click(tavern)
	var room := get_first_node_in_group("tavern_interior_ui")
	_check(room != null and room.visible, "tavern sign opens the tavern")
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
	var shortcut: Button = ui.slat_list.find_child("Slat_farm", true, false)
	await _click(shortcut)
	_check(placement.is_active() and placement._building_type == "farm" and not ui.build_open, "the farm to-do starts placing without opening the build board")
	placement._set_active(false)
	await _frames(4)
	ui._refresh()
	# 배치 화면
	await _click(ui.flip_post)
	await _frames(60)
	_check(ui.elite_panel.visible and ui.squad_row.visible and not ui.shelf.visible, "post view shows portraits and banners")
	_check(ui.preview.visible and ui.preview.marks.size() == ui._squads().squads.size(), "post view previews every squad at its post")
	var front: Button = ui.tags.flags["front"]
	_check(front.is_visible_in_tree() and ui.tags.flags["square"].is_visible_in_tree(), "all posts from the front to the square are on screen")
	await _drag(ui.cards[0].button, front)
	_check(DefensePosts3D.post_of_merc(merc) == "front", "dropping a portrait on a flag stations that mercenary")
	var squad: Dictionary = ui._squads().squads[0]
	await _drag(ui.squad_row.find_child("SquadButton_" + squad.id, true, false), front)
	_check(DefensePosts3D.post_of_squad(squad) == "front", "dropping a banner on a flag stations that squad")
	await _click(ui.squad_row.find_child("SquadButton_" + squad.id, true, false))
	_check(ui.selected_squad == squad.id and ui.context_panel.visible, "clicking a banner opens that squad")
	await _click(ui.tags.flags["camp"])
	_check(DefensePosts3D.post_of_squad(squad) == "camp", "clicking a flag stations the picked squad")
	# 밤에는 전투 화면으로 바뀌고 아침에 돌아온다
	await _click(ui.flip_town)
	time.advance(time.get_phase_duration() + 0.1)
	await _frames(10)
	_check(ui.elite_panel.visible and ui.command_tray.visible and not ui.tray.visible and not ui.shelf.visible, "night switches to the battle view")
	await _key(KEY_B)
	_check(not ui.build_open and not ui.build_button.visible and not placement.is_catalog_open(), "B builds nothing during battle")
	_check(ui.flip_town.disabled and not ui.preview.visible, "the town view and the preview are closed during battle")
	print("BOARD_HUD_RESULT=", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(1 if failures else 0)


## 건설판: B와 단추로 여닫기, 목록이 빠짐없는지, 못 짓는 이유, 다른 창·글자 입력 중의 B, 민가 한 채 짓기.
func _build_board(main: Node, placement: Node) -> void:
	await _key(KEY_B)
	_check(ui.tray.is_visible_in_tree() and not placement.is_catalog_open(), "B opens the build board, not the old list")
	var catalog: Array = placement.get_building_catalog().map(func(e): return e.asset_name)
	_check(catalog.all(func(id): return ui.tray.find_child("Dock_move" if id == "move" else "Build_" + id, true, false) != null and (id == "move" or ResourceLoader.exists("res://ui/build/%s.png" % id))), "every catalog entry has a tile and a picture")
	for size in [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(1152, 648), Vector2i(1600, 900)]:
		root.size = size
		await _frames(4)
		ui._refresh()
		await _frames(2)
		var board: Rect2 = ui.tray.get_global_rect()
		_check(Rect2(Vector2.ZERO, size).encloses(board) and [ui.shelf, ui.dock, ui.flip, ui.checklist, ui.build_button].all(func(p): return not p.get_global_rect().intersects(board)), "the build board stays clear of the other panels at %s" % size)
	await _key(KEY_B)
	_check(not ui.tray.visible, "B closes the build board")
	await _click(ui.build_button)
	_check(ui.tray.visible, "the build button opens the board")
	await _click(ui.tray.find_child("Build_stone_wall", true, false))
	_check(ui.build_reason("stone_wall") != "" and not ui._building() and ui.tray.visible, "a locked building does not start placing")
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
