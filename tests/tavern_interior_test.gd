extends SceneTree

## 주점 3D 실내 · 실제 건물 진입/화면 좌표/고용/시간 복원 회귀 검사.

var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
	print(("PASS: " if condition else "FAIL: ") + message)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	root.size = Vector2i(1280, 720)
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _frames(40)
	MercCandidates.game_seed = 74
	var tavern: Node = null
	for b in get_nodes_in_group("core_buildings_3d"):
		if b.get_core_type() == "tavern":
			tavern = b
	_check(tavern != null, "the village has a tavern")
	tavern.get_node("Interact").interact(null)
	await _frames(3)
	var ui: TavernInteriorUI = TavernInteriorUI.find(self)
	_check(ui != null and ui.visible, "entering the tavern opens the interior")
	_check(is_zero_approx(time.get_time_scale()), "time stops inside the tavern by day")
	var today := MercCandidates.today(self)
	_check(ui._chars.size() == today.size() and today.size() > 0, "every candidate is in the room (%d/%d)" % [ui._chars.size(), today.size()])
	var r := ui.bg_rect()
	var seats_ok := ui._chars.values().all(func(n): return r.grow(4).has_point(n.position + Vector2(n.size.x * 0.5, n.size.y * 0.8)))
	_check(seats_ok, "characters stand inside the tavern picture")
	var used := {}
	for n in ui._chars.values():
		used[n.get_meta("seat").name] = true
	_check(used.size() == ui._chars.size(), "each character has its own seat")
	_check(ui._chars.values().any(func(n): return n.get_meta("seat").kind == "bar") and ui._chars.values().any(func(n): return n.get_meta("seat").kind == "table"), "some sit at the bar and some at tables")
	_check(ui.seat_plan(today) == ui.seat_plan(today), "seats stay the same within a day")
	var stage := ui._stage
	_check(stage.world.own_world_3d and stage.world.world_3d != root.world_3d, "tavern owns an independent 3D world")
	_check(stage.world.get_camera_3d() == stage.camera and stage.camera != root.get_camera_3d(), "tavern camera does not replace village camera")
	_check(stage.actors.size() == today.size() + 1 and stage.actors.has(stage.KEEP), "3D barkeeper and guests are present")
	var c: Dictionary = today[0]
	var id := str(c.id)
	var actor = stage.actors[id]
	var frame: float = actor.player.current_animation_position
	await _frames(8)
	_check(actor.player.is_playing() and not is_equal_approx(frame, actor.player.current_animation_position), "guests move during tactical pause")
	_check(stage.actors[stage.KEEP].find_child("TavernTankard", true, false) != null, "keeper has a tankard")
	_check(actor.motion._rig == actor.player.get_parent().find_children("*", "Skeleton3D", true, false)[0], "gesture runs on the guest's own rig")
	stage._process(1.0)
	var home := stage.camera.transform
	var chest := stage.project(actor.global_position + Vector3.UP)
	_check(ui._chars[id].get_global_rect().has_point(chest), "projected actor is inside its click target")
	_click(chest)
	await _frames(2)
	stage._process(1.0)
	_check(not stage.camera.transform.is_equal_approx(home), "camera moves in for a conversation")
	_check(actor.motion._engaged, "selected guest faces the player and greets them")
	var face := stage.project(actor.global_position + Vector3.UP * 1.33)
	_check(face.x > 0 and face.x < ui._panel.get_global_rect().position.x, "detail panel leaves the selected guest visible")
	_check(ui._panel.visible and ui._title.text == str(c.name), "clicking a character opens its info")
	var text := ui.info_text(c)
	_check(text.contains("체력  %d" % int(c.max_hp)) and text.contains("공격력  %d" % int(c.attack_damage)) and text.contains("골드 %d" % int(c.cost)), "info shows hp, attack and cost")
	var mage := {"id": "t_m", "name": "테스트", "grade": "legendary", "merc_class": MercenaryData.MercClass.MAGE, "look": "", "max_hp": 200, "attack_damage": 26, "cost": 160}
	_check(ui.info_text(mage).contains("유성우") and ui.info_text(mage).contains("감시탑"), "an unassigned legacy mage shows Meteor Shower")
	var fire := {"id": "t_f", "name": "레나", "grade": "unique", "merc_class": MercenaryData.MercClass.MAGE, "look": "f1_tsundere", "max_hp": 200, "attack_damage": 26, "cost": 160}
	_check(ui.info_text(fire).contains("불 속성") and ui.info_text(fire).contains("Lv5 화염 봉쇄"), "Lena's hiring preview shows her actual fire kit")
	var sword := {"id": "t_s", "name": "테스트", "grade": "rare", "merc_class": MercenaryData.MercClass.SWORDSMAN, "look": "rustcloak_swordsman", "max_hp": 130, "attack_damage": 13, "cost": 40}
	_check(ui.info_text(sword).contains("근접") and ui.info_text(sword).contains("Lv3 빠른 베기"), "a melee swordsman's skills appear before hire")
	var archer := sword.duplicate()
	archer.merc_class = MercenaryData.MercClass.ARCHER
	archer.look = "crossbow_ranger"
	_check(ui.info_text(archer).contains("사거리 %.0f" % RangedSkills3D.TOWER_ARCHER_RANGE), "preview shows the archer's tower range")
	# 고용
	var res := root.get_node("VillageResources")
	res.spend("gold", res.get_amount("gold"))
	_check(ui._hire.disabled and ui._hire.text.contains("골드"), "hiring needs gold")
	res.add("gold", 500)
	_check(not ui._hire.disabled, "with gold the hire button is ready")
	var before: int = res.get_amount("gold")
	var other := str(today[1].id)
	var stable: Node3D = stage.actors[other]
	_check(ui.hire(str(c.id)) and root.get_node("MercenaryRoster").get_mercenary(str(c.id)) != null, "hiring from the info panel adds the mercenary")
	await _frames(2)
	_check(not ui._chars.has(str(c.id)) and not ui._panel.visible, "the hired mercenary leaves the room")
	_check(not ui.hire(id) and res.get_amount("gold") == before - int(c.cost), "double click cannot charge twice")
	_check(stage.actors[other] == stable, "other guests keep their seats after hiring")
	# 고용 게시판 버튼 · 나가기
	(ui.find_child("BoardButton", true, false) as Button).pressed.emit()
	await _frames(2)
	var board := get_first_node_in_group("recruitment_ui") as Control
	_check(board.visible and ui.visible and board.get_node("RecruitmentLayer").visible, "board opens above the active room")
	_check(is_zero_approx(time.get_time_scale()), "the board keeps the room paused")
	board._inspect(other)
	_check(not board.visible and ui._selected == other, "board can focus another guest")
	_press(KEY_ESCAPE)
	_check(ui.visible and not ui._panel.visible, "Esc leaves a conversation first")
	_press(KEY_ESCAPE)
	_check(not ui.visible and stage.world.render_target_update_mode == SubViewport.UPDATE_DISABLED, "Esc leaves the room and stops rendering")
	_check(stage.world.get_child_count() == 0, "room resources detached on exit")
	TavernInteriorUI.open_in(self)
	await _frames(2)
	ui.close()
	_check(not ui.visible and is_equal_approx(time.get_time_scale(), 1.0), "leaving the tavern resumes time")
	for saved in [0.0, 2.0]:
		time.set_time_scale(saved)
		TavernInteriorUI.open_in(self)
		TavernInteriorUI.open_in(self)
		ui.close()
		_check(is_equal_approx(time.get_time_scale(), saved), "re-entry restores speed %s" % saved)
	time.set_time_scale(1.0)
	# 최고 레벨의 주점 · 재방문 · 정원과 자금 신호
	tavern.set_meta("upgrade_level", 3)
	res.add("gold", 1000)
	TavernInteriorUI.open_in(self)
	await _frames(3)
	_check(ui._chars.size() == 4 and not ui._chars.has(id), "level 3 offers five seats excluding the previously hired id")
	for dims in [Vector2i(1024, 768), Vector2i(1920, 1080), Vector2i(1920, 810)]:
		root.size = dims
		await _frames(3)
		stage._process(1.0)
		var framed := true
		for key in ui._chars:
			var point := stage.project(stage.actors[key].global_position + Vector3.UP)
			framed = framed and ui.bg_rect().has_point(point) and ui._chars[key].get_global_rect().has_point(point)
		_check(framed, "projected targets survive resize %s" % dims)
		var point_on_board := stage.notice.get_global_rect().get_center()
		_click(point_on_board)
		_check(board.visible and board._in_room, "wooden notice board opens from the room at %s" % dims)
		_press(KEY_ESCAPE)
	_click(stage.targets[stage.KEEP].get_global_rect().get_center())
	_check(board.visible, "keeper can show the recruitment list")
	_press(KEY_ESCAPE)
	_press(KEY_B)
	var quick := str(ui._chars.keys()[0])
	board._mercenary_hire_buttons[quick].pressed.emit()
	await _frames(3)
	_check(not ui._chars.has(quick) and board.visible, "quick hire removes an actor behind the open board")
	_press(KEY_ESCAPE)
	_check(ui.visible and not board.visible, "closing the board returns to the room")
	for i in 2:
		_press(KEY_1)
		_press(KEY_ENTER)
		await _frames(2)
	_check(ui._chars.size() == 1, "keyboard selection and hiring fill the inn")
	_press(KEY_1)
	var last := ui._selected
	var balance: int = res.get_amount("gold")
	_check(ui._hire.disabled and ui._hire.text.contains("정원") and not ui.hire(last) and res.get_amount("gold") == balance, "capacity cap prevents spending")
	res.add("wood", 100)
	var inn := root.get_node("InnCapacity")
	_check(inn.upgrade() and not ui._hire.disabled, "inn expansion enables hiring without reopening")
	_check(ui.hire(last) and ui._chars.is_empty() and stage.actors.size() == 1, "last hire leaves just the keeper")
	_press(KEY_LEFT)
	_press(KEY_ENTER)
	_check(ui._selected.is_empty() and not ui._panel.visible, "empty-room navigation is safe")
	ui.close()
	await _frames(3)
	print("TAVERN_INTERIOR_ASSERTIONS=%d/%d" % [checks - failures, checks])
	print("TAVERN_INTERIOR_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)


func _press(keycode: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = keycode
	event.pressed = true
	root.push_input(event, true)
	event.pressed = false
	root.push_input(event, true)


func _click(point: Vector2) -> void:
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.position = point
	press.global_position = point
	press.pressed = true
	root.push_input(press, true)
	press.pressed = false
	root.push_input(press, true)
