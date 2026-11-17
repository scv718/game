extends SceneTree

## 2026-11-17 공병소 업그레이드 → 돌 성벽 해금. 돌 성벽은 바로 짓거나 목책을 올려서 얻는다.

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


func _build(builder: TownBuilder3D, mode: String) -> Node3D:
	builder.begin(mode)
	var made: Node3D = null
	for p in [Vector3(-150, 0, 20), Vector3(-160, 0, -20), Vector3(-130, 0, -40), Vector3(-150, 0, 90), Vector3(-170, 0, 50)]:
		builder.update_preview(p)
		var before := get_nodes_in_group(SiegeTarget3D.WALL_SEGMENT_GROUP).size()
		if builder.click_at(p) and get_nodes_in_group(SiegeTarget3D.WALL_SEGMENT_GROUP).size() > before:
			made = get_nodes_in_group(SiegeTarget3D.WALL_SEGMENT_GROUP).back()
			break
	builder.cancel()
	return made


func _run() -> void:
	root.get_node("GameTime").set_auto_advance(false)
	var res := root.get_node("VillageResources")
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _frames(60)
	res.add("wood", 600)
	res.add("stone", 600)
	var works := EngineerWorks3D.find(self)
	_check(works != null and EngineerWorks3D.level_of(works) == 1, "the town has a builders' guild at Lv.1")
	_check(works.find_child("Interact", true, false) is ServiceInteractable3D, "the guild can be clicked")
	_check(EngineerWorks3D.stone_block(self) == "건축 길드 Lv.3 필요", "stone walls start locked (Lv.3)")
	_check("stone_wall" in TownBuilder3D.MODES, "stone wall is a build option")

	var builder: TownBuilder3D = get_first_node_in_group("town_builder_3d")
	_check(_build(builder, "stone_wall") == null, "a stone wall cannot be built while locked")
	var palisade := _build(builder, "town_wall")
	_check(palisade != null and SiegeTarget3D.max_hp(palisade) == SiegeTarget3D.PLAYER_WALL_HP, "a palisade can be built from the start (HP %d)" % (SiegeTarget3D.max_hp(palisade) if palisade else -1))
	_check(SiegeTarget3D.reinforce_block(palisade) == "건축 길드 Lv.2 필요", "reinforcing needs guild Lv.2")

	# Lv.2: 강화 목책
	var hud := get_first_node_in_group("command_hud_3d")
	hud._building_selected(works.find_child("Interact", true, false))
	var up: Button = hud.context.find_child("EngineerUpgradeButton", true, false)
	_check(up != null and up.text.begins_with("Lv.2로") and not up.disabled, "the guild window offers Lv.2 (%s)" % (up.text if up else "none"))
	up.pressed.emit()
	_check(EngineerWorks3D.level_of(works) == 2, "guild Lv.2")
	SiegeTarget3D.damage(palisade, 20)
	_check(SiegeTarget3D.reinforce_wall(palisade) and SiegeTarget3D.max_hp(palisade) == SiegeTarget3D.REINFORCED_WALL_HP and SiegeTarget3D.current_hp(palisade) == SiegeTarget3D.REINFORCED_WALL_HP - 20, "a palisade is reinforced to 300 HP (damage kept)")
	_check(EngineerWorks3D.stone_block(self) == "건축 길드 Lv.3 필요", "stone walls still locked at Lv.2")

	# Lv.3: 석공 기술 + 채석장 광부
	up = hud.context.find_child("EngineerUpgradeButton", true, false)
	_check(up != null and up.text.begins_with("Lv.3로") and not up.disabled, "the guild window offers Lv.3 (%s)" % (up.text if up else "none"))
	up.pressed.emit()
	_check(EngineerWorks3D.level_of(works) == 3, "guild Lv.3")
	var quarry: Workplace3D = get_nodes_in_group("site_quarry_3d").front()
	for m in EngineerWorks3D.QUARRY_SITE.miners_of(quarry):
		root.get_node("WorkerRoster").remove_worker(m)
	_check(EngineerWorks3D.stone_block(self) == "채석장에 광부가 있어야 합니다", "stone walls need a working quarry")
	res.add("gold", 100)
	_check(EngineerWorks3D.QUARRY_SITE.hire(quarry), "hire a miner (%s)" % EngineerWorks3D.QUARRY_SITE.hire_block_reason(quarry))
	_check(EngineerWorks3D.stone_unlocked(self), "stone walls are unlocked")
	up = hud.context.find_child("EngineerUpgradeButton", true, false)
	_check(up != null and up.disabled and up.text == "최고 레벨", "Lv.3 is the top level")

	var stone := _build(builder, "stone_wall")
	_check(stone != null and str(stone.get_meta("wall_style")) == "fortress" and SiegeTarget3D.max_hp(stone) == SiegeTarget3D.WALL_SEGMENT_HP, "a stone wall can now be built directly (HP %d)" % (SiegeTarget3D.max_hp(stone) if stone else -1))
	_check(SiegeTarget3D.upgrade_wall(palisade) and SiegeTarget3D.max_hp(palisade) == SiegeTarget3D.WALL_SEGMENT_HP, "the reinforced palisade can be upgraded to stone")

	# 상위 호환이 아님: 같은 손상 비율이면 돌 성벽 수리·재건이 훨씬 비싸다(석재)
	var cheap := _build(builder, "town_wall")
	SiegeTarget3D.damage(cheap, SiegeTarget3D.max_hp(cheap) / 2)
	SiegeTarget3D.damage(stone, SiegeTarget3D.max_hp(stone) / 2)
	var c_cost := SiegeTarget3D.repair_cost(cheap)
	var s_cost := SiegeTarget3D.repair_cost(stone)
	_check(not c_cost.has("stone") and int(s_cost.get("stone", 0)) >= 10, "repairs: palisade %s vs stone wall %s" % [c_cost, s_cost])
	SiegeTarget3D.damage(cheap, 9999)
	SiegeTarget3D.damage(stone, 9999)
	_check(not SiegeTarget3D.rebuild_cost(cheap).has("stone") and int(SiegeTarget3D.rebuild_cost(stone).get("stone", 0)) >= 20, "rebuilding a palisade is cheap, a stone wall costly")
	SiegeTarget3D.repair(cheap)
	SiegeTarget3D.repair(stone)

	# 길드가 무너져도 해금은 영구, 기본 건설도 그대로. 멈추는 건 길드 업그레이드뿐.
	SiegeTarget3D.damage(works, 99999)
	_check(SiegeTarget3D.is_destroyed(works) and EngineerWorks3D.stone_unlocked(self), "a destroyed guild keeps stone walls unlocked (permanent)")
	_check(builder.begin("house"), "houses are always buildable (not tied to the guild)")
	builder.cancel()
	_check(builder.begin("town_wall") and builder.begin("watchtower"), "palisades and watchtowers are basic builds")
	builder.cancel()
	works.set_meta(EngineerWorks3D.META_LEVEL, 2)
	_check(EngineerWorks3D.upgrade_block(works) == "먼저 고치세요", "a destroyed guild cannot be upgraded until repaired")
	SiegeTarget3D.repair(works)
	_check(EngineerWorks3D.upgrade_block(works) == "", "after repair the guild can be upgraded again")
	works.set_meta(EngineerWorks3D.META_LEVEL, 3)

	# 저장·불러오기: 공병소 레벨과 돌 성벽
	var saver := get_first_node_in_group("save_game_3d")
	_check(saver != null and saver.save_slot("engineer_test"), "save")
	main.queue_free()
	await _frames(2)
	var main_b: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main_b)
	current_scene = main_b
	await _frames(60)
	_check(EngineerWorks3D.level_of(EngineerWorks3D.find(self)) == 1, "a fresh world starts with a Lv.1 guild")
	saver = get_first_node_in_group("save_game_3d")
	_check(saver.load_slot_now("engineer_test"), "load")
	await _frames(20)
	var works2 := EngineerWorks3D.find(self)
	_check(works2 != null and EngineerWorks3D.level_of(works2) == 3, "the guild level survives save/load")
	var stones := get_nodes_in_group(SiegeTarget3D.WALL_SEGMENT_GROUP).filter(func(n): return n.get_meta(SiegeTarget3D.META_PLAYER_WALL, false) and str(n.get_meta("wall_style", "")) == "fortress")
	_check(stones.size() >= 2, "player stone walls survive save/load as stone (%d)" % stones.size())
	print("ENGINEER_STONE_ASSERTIONS=%d/%d" % [checks - failures, checks])
	print("ENGINEER_STONE_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
