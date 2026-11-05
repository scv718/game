extends SceneTree

## 부대(부대장·일반병)와 핵심 건물 업그레이드 실제 동작.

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


func _core(tree: SceneTree, core_type: String) -> Node:
	for b in tree.get_nodes_in_group("core_buildings_3d"):
		if b.get_core_type() == core_type:
			return b
	return null


func _run() -> void:
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	var res := root.get_node("VillageResources")
	var ledger := root.get_node("DeathLedger")
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _frames(40)
	var squads: SquadRoster3D = get_first_node_in_group("squad_roster_3d")
	_check(squads != null, "squad roster is part of the main scene")
	res.spend("gold", res.get_amount("gold"))
	_check(squads.hire_block_reason() != "" and squads.hire_leader().is_empty(), "hiring a leader needs gold")
	res.add("gold", 200)
	var first: Dictionary = squads.hire_leader()
	_check(not first.is_empty() and res.get_amount("gold") == 170, "leader hired for 30 gold")
	_check(int(first.soldiers) == 6, "a squad musters six soldiers from houses (cap 12)")
	squads.hire_leader()
	_check(squads.total_soldiers() == 12, "two squads share the 12 soldier cap")
	_check(squads.max_leaders() == 2 and squads.hire_block_reason() != "", "tavern Lv.1 allows two leaders")

	# 주점 업그레이드 → 부대장 +1
	res.add("wood", 500)
	res.add("stone", 200)
	var tavern := _core(self, "tavern")
	_check(CoreUpgrades.upgrade(tavern) and CoreUpgrades.level_of(tavern) == 2, "tavern upgrades to Lv.2")
	_check(squads.max_leaders() == 3, "tavern Lv.2 allows three leaders")
	var third: Dictionary = squads.hire_leader()
	_check(int(third.soldiers) == 0, "no soldiers left for the third squad until more houses")
	# 민가를 지으면 다음 소집에 늘어난다
	var builder: TownBuilder3D = get_first_node_in_group("town_builder_3d")
	builder.begin("house")
	var built := 0
	for p in [Vector3(-60, 0, 62), Vector3(-36, 0, 62), Vector3(60, 0, 62)]:
		builder.update_preview(p)
		if builder._valid and builder.click_at(p):
			built += 1
	builder.cancel()
	squads.muster()
	_check(squads.total_soldiers() == 12 + built * 2, "new houses add soldiers at muster (%d houses)" % built)

	# 장비점·잡화점·성·여관 업그레이드
	_check(CoreUpgrades.upgrade(_core(self, "equipment")) and squads.soldier_stats().attack_damage == 10, "equipment shop raises soldier attack")
	_check(CoreUpgrades.upgrade(_core(self, "grocery")) and squads.soldier_stats().max_hp == 95, "grocery raises soldier HP")
	var keep := _core(self, "keep")
	_check(CoreUpgrades.upgrade(keep) and keep.max_hp == 600 and keep.current_hp == 600, "castle upgrade adds 200 durability")
	var inn := _core(self, "inn")
	var inn_level: int = CoreUpgrades.level_of(inn)
	_check(CoreUpgrades.upgrade(inn) and CoreUpgrades.level_of(inn) == inn_level + 1, "inn upgrade uses the existing inn capacity")
	_check(CoreUpgrades.upgrade(tavern) and CoreUpgrades.next_cost(tavern).is_empty() and CoreUpgrades.block_reason(tavern) == "최고 레벨", "tavern stops at Lv.3")

	# HUD
	var hud := get_first_node_in_group("command_hud_3d")
	hud.toggle_squad_window()
	hud._refresh()
	_check(hud.squad_window.visible and hud.squad_list.get_child_count() >= 3, "squad window lists the squads")
	hud._building_selected(tavern.get_node_or_null("Interactable3D") if tavern.get_node_or_null("Interactable3D") else tavern.get_child(0))
	hud.selected_building = tavern
	hud._refresh_context()
	_check(hud.context_panel.visible and hud.context_title.text.length() > 0, "selecting the tavern opens its upgrade window")
	hud.toggle_squad_window()

	# 밤 출전
	squads.set_zone(first.id, MercenaryData.DefenseZone.WEST)
	var expected := 0
	for s in squads.squads:
		expected += 1 + int(s.soldiers)
	time.advance(time.get_phase_duration() + 0.1)
	await _frames(5)
	var actors := get_nodes_in_group("squad_actors_3d")
	_check(actors.size() == expected, "every leader and soldier deploys at night (%d/%d)" % [actors.size(), expected])
	_check(actors.all(func(a): return a.is_in_group("mercenaries_3d")), "squad units are real combat actors")
	var soldier: Node = actors.filter(func(a): return not a.get_meta("squad_leader") and a.get_meta("squad_id") == first.id).front()
	_check(soldier.merc_data.attack_damage == 10 and soldier.merc_data.max_hp == 95, "night soldiers use upgraded stats")
	var deaths: int = ledger.get_death_count()
	soldier.take_damage(9999)
	await _frames(2)
	_check(int(squads.get_squad(first.id).soldiers) == 5, "a fallen soldier leaves the squad")
	_check(ledger.get_death_count() == deaths + 1, "soldier death is recorded in the death ledger")
	var leader: Node = actors.filter(func(a): return is_instance_valid(a) and a.get_meta("squad_leader", false) and a.get_meta("squad_id") == first.id).front()
	leader.take_damage(9999)
	await _frames(2)
	_check(squads.get_squad(first.id).is_empty(), "squad disbands when its leader dies")

	# 아침 소집
	time.advance(time.get_phase_duration() + 0.1)
	await _frames(5)
	_check(get_nodes_in_group("squad_actors_3d").is_empty(), "squads return home by day")
	_check(squads.total_soldiers() == mini(SquadCapacity.soldier_cap(self), squads.squads.size() * 6), "morning muster refills up to the house cap")
	print("SQUAD_UPGRADES_ASSERTIONS=%d/%d" % [checks - failures, checks])
	print("SQUAD_UPGRADES_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
