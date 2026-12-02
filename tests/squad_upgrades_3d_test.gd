extends SceneTree

## 부대(일반병 자동 편성·정예 부대장)와 핵심 건물 업그레이드 실제 동작.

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
	# 2026-11-17: 부대장은 따로 고용하지 않는다. 일반병이 6명씩 부대로 모이고 정예를 부대장으로 넣는다.
	squads.muster()
	_check(squads.total_soldiers() == 12 and squads.squads.size() == 2, "12 soldiers muster into two squads without leaders")
	var first: Dictionary = squads.squads[0]
	_check(int(first.soldiers) == 6 and first.elite_id == "", "a squad has six soldiers and no leader at first")
	var elite := MercenaryData.new("squad_test_elite", "정예 가")
	elite.set_defense_zone(MercenaryData.DefenseZone.WEST)
	_check(root.get_node("MercenaryRoster").add_mercenary(elite), "an elite is hired")
	var base_hp: int = squads.soldier_stats_for(first).max_hp
	_check(squads.assign_elite(first.id, elite.id) and first.elite_id == elite.id, "an elite becomes the squad leader")
	_check(squads.soldier_stats_for(first).max_hp > base_hp and squads.soldier_stats_for(first).attack_damage == 9, "a common-grade leader buffs the squad (Lv.1: +10% HP, +1 attack)")
	_check(not squads.assign_elite(squads.squads[1].id, elite.id), "one elite leads only one squad")

	# 주점 업그레이드 → 부대장 효과 강화
	res.add("wood", 500)
	res.add("stone", 200)
	res.add("gold", 200)
	var tavern := _core(self, "tavern")
	var lv1: Dictionary = squads.leader_bonus(first)
	_check(CoreUpgrades.upgrade(tavern) and CoreUpgrades.level_of(tavern) == 2, "tavern upgrades to Lv.2")
	var lv2: Dictionary = squads.leader_bonus(first)
	_check(float(lv2.hp_mult) > float(lv1.hp_mult) and int(lv2.attack) > int(lv1.attack), "tavern Lv.2 strengthens the leader bonus")
	squads.clear_elite(first.id)
	_check(squads.leader_bonus(first).attack == 0, "removing the leader removes the bonus")
	squads.assign_elite(first.id, elite.id)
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
	_check(squads.squads.size() == ceili((12.0 + built * 2) / 6.0), "extra soldiers form a new squad")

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
	_check(hud.squad_window.visible and hud.squad_list.get_child_count() >= 2, "squad window lists the squads")
	_check(hud.squad_list.find_child("LeaderPick", true, false) != null, "each squad card has a leader picker by day")
	hud._building_selected(tavern.get_node_or_null("Interactable3D") if tavern.get_node_or_null("Interactable3D") else tavern.get_child(0))
	hud.selected_building = tavern
	hud._refresh_context()
	_check(hud.context_panel.visible and hud.context_title.text.length() > 0, "selecting the tavern opens its upgrade window")
	hud.toggle_squad_window()

	# 밤 출전
	squads.set_zone(first.id, MercenaryData.DefenseZone.WEST)
	var expected := 0
	for s in squads.squads:
		expected += int(s.soldiers)
	time.advance(time.get_phase_duration() + 0.1)
	await _frames(5)
	var actors := get_nodes_in_group("squad_actors_3d")
	_check(actors.size() == expected, "every soldier deploys at night (%d/%d)" % [actors.size(), expected])
	_check(actors.all(func(a): return a.is_in_group("mercenaries_3d")), "squad units are real combat actors")
	var soldier: Node = actors.filter(func(a): return a.get_meta("squad_id") == first.id).front()
	_check(soldier.merc_data.attack_damage == 10 + 3 and soldier.merc_data.max_hp == roundi(95 * 1.3), "night soldiers use upgraded stats plus the Lv.3 common leader bonus (%d/%d)" % [soldier.merc_data.attack_damage, soldier.merc_data.max_hp])
	var leader_actor: Node = squads.get_actors(first.id).filter(func(a): return a.get_meta("squad_leader", false)).front() if not squads.get_actors(first.id).is_empty() else null
	_check(leader_actor != null and leader_actor.merc_data.id == elite.id, "the elite leader actor belongs to the squad at night")
	var deaths: int = ledger.get_death_count()
	soldier.take_damage(9999)
	await _frames(2)
	_check(int(squads.get_squad(first.id).soldiers) == 5, "a fallen soldier leaves the squad")
	_check(ledger.get_death_count() == deaths + 1, "soldier death is recorded in the death ledger")
	if leader_actor != null:
		leader_actor.take_damage(99999)
		await _frames(2)
	_check(not squads.get_squad(first.id).is_empty() and squads.get_squad(first.id).elite_id == "", "the squad stays when its elite leader dies; only the leader slot empties")

	# 아침 소집
	# 2026-11-24: 남은 적이 있으면 부대가 낮에도 계속 싸우므로, 귀환을 보려면 먼저 적을 정리한다.
	for e in get_nodes_in_group("enemies_3d"):
		if is_instance_valid(e) and e.get("alive") != false and e.has_method("take_damage"):
			e.take_damage(999999)
	time.advance(time.get_phase_duration() + 0.1)
	await _frames(5)
	_check(get_nodes_in_group("squad_actors_3d").is_empty(), "squads return home by day")
	_check(squads.total_soldiers() == squads.available_soldiers(), "morning muster refills squads up to the house cap")
	print("SQUAD_UPGRADES_ASSERTIONS=%d/%d" % [checks - failures, checks])
	print("SQUAD_UPGRADES_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
