extends SceneTree

## 2026-11-18: 일반병 최대 5개 부대, 훈련장 업그레이드로 부대당 인원 6→8→10,
## 민가가 많아지면 마을 규모 단계가 올라 주점 정예 고등급 확률이 오른다.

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
	root.get_node("GameTime").set_auto_advance(false)
	var res := root.get_node("VillageResources")
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _frames(60)
	var squads: SquadRoster3D = get_first_node_in_group("squad_roster_3d")
	var ground := TrainingGround3D.find(self)
	_check(ground != null and TrainingGround3D.level_of(ground) == 1 and squads.squad_size() == 6, "training ground Lv.1 → 6 per squad")
	_check(TownScale3D.tier(self) == 0 and TownScale3D.tier_name(0) == "촌락", "a new town is a hamlet (%s)" % TownScale3D.describe(self))

	# 민가 20채를 더 지어 병사 상한을 넘긴다
	var fill := get_first_node_in_group("town_fill_3d")
	if fill == null:
		fill = main.find_child("TownFill3D", true, false)
	for i in 20:
		fill.build_house_at("house", Vector3(-230.0 + (i % 5) * 14.0, 0, 120.0 + (i / 5) * 14.0), 0.0)
	await _frames(2)
	squads.muster()
	_check(SquadCapacity.soldier_cap(self) > 30, "houses alone would allow %d soldiers" % SquadCapacity.soldier_cap(self))
	_check(squads.squads.size() == 5 and squads.total_soldiers() == 30, "soldiers stop at 5 squads × 6 = 30 (%d squads, %d soldiers)" % [squads.squads.size(), squads.total_soldiers()])
	_check(TownScale3D.tier(self) == 2 and TownScale3D.tier_name(2) == "읍", "26 houses make a town tier 읍 (%s)" % TownScale3D.describe(self))

	# 훈련장 창 → Lv.2(부대당 8명)
	res.add("gold", 300)
	res.add("wood", 300)
	res.add("stone", 300)
	var hud := get_first_node_in_group("command_hud_3d")
	hud._building_selected(ground.find_child("Interact", true, false))
	var up: Button = hud.context.find_child("TrainingUpgradeButton", true, false)
	_check(up != null and up.text.begins_with("Lv.2로") and not up.disabled, "the training ground window offers Lv.2 (%s)" % (up.text if up else "none"))
	up.pressed.emit()
	_check(TrainingGround3D.level_of(ground) == 2 and squads.squad_size() == 8, "Lv.2 → 8 per squad")
	_check(squads.squads.size() == 5 and squads.total_soldiers() == 40, "the upgrade re-musters to 40 soldiers (%d)" % squads.total_soldiers())
	_check(TrainingGround3D.upgrade(ground) and squads.squad_size() == 10, "Lv.3 → 10 per squad")
	_check(TrainingGround3D.upgrade_block(ground) == "최고 레벨", "Lv.3 is the top level")

	# 부대장이 많아도 5개 부대를 넘지 않는다
	var roster := root.get_node("MercenaryRoster")
	for k in 7:
		var m := MercenaryData.new("cap_leader_%d" % k, "대장 %d" % k)
		roster.add_mercenary(m)
	squads.muster()
	_check(squads.squads.size() <= TrainingGround3D.MAX_SQUADS, "even with many leaders, at most 5 squads (%d)" % squads.squads.size())

	# 부대 창 안내
	hud.toggle_squad_window()
	hud._refresh()
	var text := ""
	for n in hud.squad_list.find_children("*", "Label", true, false):
		text += (n as Label).text + "\n"
	_check(text.contains("부대 5 / 5") and text.contains("마을 규모: 읍"), "the squad window shows the squad cap and town scale")
	hud.toggle_squad_window()

	# 마을 규모 → 정예 등급 가중치
	var base: Array = MercCandidates.WEIGHTS[1]
	var shifted: Array = TownScale3D.shift_weights(base, 2)
	_check(int(shifted[0]) < int(base[0]) and int(shifted[3]) > int(base[3]) and int(shifted[4]) > int(base[4]), "a bigger town shifts tavern odds toward high grades %s → %s" % [base, shifted])
	_check(int(TownScale3D.shift_weights([10, 0, 0, 0, 0], 3)[0]) == 5, "common weight never drops below 5")
	var cands: Array = MercCandidates.today(self)
	_check(not cands.is_empty(), "tavern candidates still generate (%d)" % cands.size())

	# 무너진 민가는 규모에 세지 않는다
	var houses := get_nodes_in_group("houses_3d")
	for i in 10:
		SiegeTarget3D.damage(houses[i], 99999)
	_check(TownScale3D.tier(self) == 1, "destroyed houses lower the town scale (%s)" % TownScale3D.describe(self))

	# 저장·불러오기: 훈련장 레벨
	var saver := get_first_node_in_group("save_game_3d")
	_check(saver.save_slot("squad_cap_test"), "save")
	main.queue_free()
	await _frames(2)
	var main_b: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main_b)
	current_scene = main_b
	await _frames(60)
	saver = get_first_node_in_group("save_game_3d")
	_check(saver.load_slot_now("squad_cap_test"), "load")
	await _frames(20)
	_check(TrainingGround3D.level_of(TrainingGround3D.find(self)) == 3, "the training ground level survives save/load")
	print("SQUAD_CAP_ASSERTIONS=%d/%d" % [checks - failures, checks])
	print("SQUAD_CAP_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
