extends SceneTree

## 방·장부 창(2026-12-23): 부대장 끌어 놓기, 점원만 있는 가게, 책 이름표, 스킬 칸 그림.

const Mark := preload("res://scripts/skill_mark.gd")
var checks := 0
var failures := 0


func _init() -> void:
	call_deferred("_run")


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
	print(("PASS: " if ok else "FAIL: ") + message)


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _run() -> void:
	root.size = Vector2i(1280, 720)
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _frames(40)
	# 스킬 칸
	var line: Array = Mark.cells({"kind": "line", "count": 9, "width": 1.0})
	_check(not line.is_empty() and line.all(func(c): return c.x == Mark.CASTER.x or absi(c.x - Mark.CASTER.x) <= 1), "a line skill marks a column in front of the caster")
	_check(Mark.is_centered({"kind": "self_aoe"}) and not Mark.is_centered({"kind": "line"}), "around-self skills put the caster in the middle")
	# 훈련장: 끌어 놓기
	var hud: Node = get_first_node_in_group("command_hud_3d")
	var squads: Node = get_first_node_in_group("squad_roster_3d")
	var merc := MercenaryData.new("yard_test", "훈련 검사")
	root.get_node("MercenaryRoster").add_mercenary(merc)
	hud.toggle_squad_window()
	await _frames(3)
	var yard: Control = hud.squad_window
	_check(yard.get_rect().size == Vector2(root.size), "the training yard fills the screen")
	var data: Dictionary = yard._last[0]
	_check(yard._can_change(data), "leaders can change by day")
	yard.set_leader(squads, str(squads.squads[1].id), merc.id)
	await _frames(2)
	_check(squads.squads[1].elite_id == merc.id and yard.chosen == str(squads.squads[1].id), "dropping a mercenary on a lane makes them its leader")
	var lanes: Array = yard.list.get_children().filter(func(n): return n.has_meta("plate"))
	_check(lanes.size() == squads.squads.size() and lanes.all(func(n): return n.position.x >= 0 and n.get_rect().end.x <= yard._detail_board.position.x and n.get_rect().end.y <= yard.size.y), "all squads stand clear of the boards")
	_check(not yard._detail_board.get_global_rect().intersects(yard._side_board.get_global_rect()) and yard._side_board.get_global_rect().end.y <= root.size.y, "the two boards do not overlap or leave the screen")
	hud.toggle_squad_window()
	# 주방: 들어가면 판이 펴지고, 판을 닫으면 가게도 닫히며 시간이 다시 흐른다
	var supply: Control = get_first_node_in_group("village_supply_ui")
	var shop: Control = load("res://scripts/shop_interior_ui.gd").open_in(self, "svc_kitchen")
	await _frames(3)
	_check(supply.visible and supply.get_section() == "cooking" and is_zero_approx(time.get_time_scale()), "entering the kitchen opens the cooking boards and stops time")
	_check(supply._counter.get_global_rect().end.y <= root.size.y and supply._menu.get_global_rect().end.y <= root.size.y, "both kitchen boards stay on the screen")
	supply.close()
	_check(not shop.visible and is_equal_approx(time.get_time_scale(), 1.0), "closing the cooking boards leaves the kitchen and resumes time")
	# 장부: 이름표로 쪽을 넘긴다
	var map: Control = get_first_node_in_group("world_map_overlay")
	map.open()
	map._book_tabs.get_node("Tab_merc").pressed.emit()
	await _frames(2)
	var book: Control = get_first_node_in_group("merc_detail_window")
	_check(not map.visible and book.visible, "the mercenary tab turns the map page to the mercenary page")
	book._tabs.get_node("Tab_letters").pressed.emit()
	await _frames(3)
	var letters: Node = get_first_node_in_group("kingdom_letters_ui")
	_check(not book.visible and letters.is_open(), "the letters tab opens the letters page")
	_check(letters._window.get_global_rect().end.y <= root.size.y, "the letters page fits a 720p screen")
	letters.close()
	print("WINDOW_ROOMS_RESULT=" + ("PASS" if failures == 0 else "FAIL"), " checks=", checks)
	quit(0 if failures == 0 else 1)
