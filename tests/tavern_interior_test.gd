extends SceneTree

## 주점 내부(2026-11-20): 주점에 들어가면 내부 화면, 오늘 후보가 바·테이블 자리에 서 있고,
## 누르면 정보 창(능력치·스킬·비용), 고용하면 주점을 떠난다. 낮엔 시간이 멈춘다.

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
	# 2026-11-20 자세: 같은 테이블 둘은 서로를 보고, 바의 옆모습은 바텐더나 짝 쪽을 본다
	var plan := {}
	for i in ui._seats.size():
		plan["p%d" % i] = i
	var facing_ok := true
	var poses := {}
	for i in ui._seats.size():
		var look: String = MercSprite3D.LOOKS[i % MercSprite3D.LOOKS.size()]
		var act := ui.act_for({"id": "p%d" % i, "look": look}, i, plan)
		poses[act.pose] = true
		if ui._seats[i].kind == "table" and act.pose in TavernInteriorUI.SIDE_POSES:
			var partner := ui._partner_seat(i)
			var toward_left: bool = float(ui._seats[partner].x) < float(ui._seats[i].x)
			if act.flip != toward_left:
				facing_ok = false
	_check(facing_ok, "people at a table face each other")
	_check(poses.size() >= 3, "the room mixes several poses (%s)" % [poses.keys()])
	_check(ui.act_for({"id": "solo", "look": MercSprite3D.LOOKS[0]}, 0, {"solo": 0}).pose != "talk", "nobody talks to an empty seat")
	# 정보 창
	var c: Dictionary = today[0]
	ui.select(str(c.id))
	await _frames(2)
	_check(ui._panel.visible and ui._title.text == str(c.name), "clicking a character opens its info")
	var text := ui.info_text(c)
	_check(text.contains("체력  %d" % int(c.max_hp)) and text.contains("공격력  %d" % int(c.attack_damage)) and text.contains("골드 %d" % int(c.cost)), "info shows hp, attack and cost")
	var mage := {"id": "t_m", "name": "테스트", "grade": "legendary", "merc_class": MercenaryData.MercClass.MAGE, "look": "", "max_hp": 200, "attack_damage": 26, "cost": 160}
	_check(ui.info_text(mage).contains("유성우") and ui.info_text(mage).contains("감시탑"), "an unassigned legacy mage shows Meteor Shower")
	var fire := {"id": "t_f", "name": "레나", "grade": "unique", "merc_class": MercenaryData.MercClass.MAGE, "look": "f1_tsundere", "max_hp": 200, "attack_damage": 26, "cost": 160}
	_check(ui.info_text(fire).contains("불 속성") and ui.info_text(fire).contains("Lv5 화염 봉쇄"), "Lena's hiring preview shows her actual fire kit")
	var sword := {"id": "t_s", "name": "테스트", "grade": "rare", "merc_class": MercenaryData.MercClass.SWORDSMAN, "look": "rustcloak_swordsman", "max_hp": 130, "attack_damage": 13, "cost": 40}
	_check(ui.info_text(sword).contains("근접") and ui.info_text(sword).contains("Lv3 빠른 베기"), "a melee swordsman's skills appear before hire")
	# 고용
	var res := root.get_node("VillageResources")
	res.spend("gold", res.get_amount("gold"))
	ui._show_info(str(c.id))
	_check(ui._hire.disabled and ui._hire.text.contains("골드"), "hiring needs gold")
	res.add("gold", 500)
	ui._show_info(str(c.id))
	_check(not ui._hire.disabled, "with gold the hire button is ready")
	_check(ui.hire(str(c.id)) and root.get_node("MercenaryRoster").get_mercenary(str(c.id)) != null, "hiring from the info panel adds the mercenary")
	await _frames(2)
	_check(not ui._chars.has(str(c.id)) and not ui._panel.visible, "the hired mercenary leaves the room")
	# 고용 게시판 버튼 · 나가기
	(ui.find_child("BoardButton", true, false) as Button).pressed.emit()
	await _frames(2)
	var board := get_first_node_in_group("recruitment_ui") as Control
	_check(board.visible and not ui.visible, "the board button opens the old recruitment list")
	board.close()
	TavernInteriorUI.open_in(self)
	await _frames(2)
	ui.close()
	_check(not ui.visible and is_equal_approx(time.get_time_scale(), 1.0), "leaving the tavern resumes time")
	print("TAVERN_INTERIOR_ASSERTIONS=%d/%d" % [checks - failures, checks])
	print("TAVERN_INTERIOR_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
