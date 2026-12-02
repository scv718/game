extends SceneTree

## 정예 5명 + 나머지 용병은 부대장(2026-11-17 사용자 결정). 일반병은 부대장 없이 6명씩 부대로 모여 싸우고,
## 정예 5명을 넘는 용병은 부대장이 되어 병사를 강화한다(낮은 등급 용병이 버려지지 않게). 부대장이 죽어도 부대는 남는다.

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
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	var mercs := root.get_node("MercenaryRoster")
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _frames(60)
	var squads: SquadRoster3D = get_first_node_in_group("squad_roster_3d")
	var cap := squads.available_soldiers()
	_check(cap > 0, "the starting village has house room for soldiers (%d)" % cap)
	_check(squads.total_soldiers() == cap and squads.squads.size() == ceili(cap / 6.0), "soldiers form squads of six without any leader")
	_check(squads.squads.all(func(s): return s.elite_id == ""), "no squad has a leader at first")
	_check(not "hire_leader" in squads, "there is no separate leader hire any more")

	var elite := MercenaryData.new("lead_elite", "정예 검사")
	elite.set_defense_zone(MercenaryData.DefenseZone.WEST)
	mercs.add_mercenary(elite)
	var first: Dictionary = squads.squads[0]
	_check(squads.available_elites().any(func(m): return m.id == elite.id), "a free elite can be picked as a leader")
	_check(squads.assign_elite(first.id, elite.id), "the elite becomes leader of the first squad")
	_check(not squads.available_elites().any(func(m): return m.id == elite.id), "an assigned elite is no longer free")
	squads.set_zone(first.id, MercenaryData.DefenseZone.NORTH)
	_check(elite.defense_zone == MercenaryData.DefenseZone.NORTH, "the elite leader follows the squad's defense zone")
	squads.muster()
	_check(get_first_node_in_group("squad_roster_3d").get_squad(first.id).elite_id == elite.id, "muster keeps the leader")

	# 정예 5명을 넘는 용병은 부대장 없는 부대로 들어간다(등급 높은 순), 남으면 대기
	squads.clear_elite(first.id)
	# 여관 한도(1채 Lv.1 = 용병 4명)를 넉넉히: Lv.3 = 12명
	root.get_node("VillageResources").add("wood", 500)
	root.get_node("InnCapacity").upgrade()
	root.get_node("InnCapacity").upgrade()
	_check(root.get_node("InnCapacity").get_mercenary_capacity() >= 8, "inn holds enough mercenaries (%d)" % root.get_node("InnCapacity").get_mercenary_capacity())
	var grades := ["legendary", "epic", "unique", "rare", "rare", "common", "common"]
	for i in grades.size():
		var m := MercenaryData.new("hire_%d" % i, "용병 %d" % i)
		m.set_meta("grade", grades[i])
		m.set_defense_zone(MercenaryData.DefenseZone.WEST)
		mercs.add_mercenary(m)
	var leaders := squads.squads.filter(func(q): return q.elite_id != "")
	_check(squads.elite_list().size() == SquadRoster3D.ELITE_SLOTS, "only five mercenaries are elites")
	_check(leaders.size() == mini(squads.squads.size(), mercs.get_alive().size() - SquadRoster3D.ELITE_SLOTS), "mercenaries beyond five lead squads automatically (%d leaders)" % leaders.size())
	_check(squads.elite_list().all(func(m): return str(m.get_meta("grade", "common")) != "common" or m.id == "lead_elite"), "the highest grades stay elites")
	var bench := squads.bench_list()
	_check(bench.all(func(m): return not SquadRoster3D.deploys(self, m.id)), "benched mercenaries do not deploy")
	var top: MercenaryData = squads.elite_list()[0]
	_check(squads.assign_elite(first.id, top.id) and squads.role_of(top.id) == "leader" and squads.elite_list().size() == SquadRoster3D.ELITE_SLOTS, "putting an elite in a squad lets the next mercenary take the elite slot")
	elite = top
	squads.set_zone(first.id, MercenaryData.DefenseZone.NORTH)

	time.advance(time.get_phase_duration() + 0.1)
	await _frames(10)
	var members := squads.get_actors(first.id)
	var leader_actor: Node = null
	for a in members:
		if a.get_meta("squad_leader", false):
			leader_actor = a
	_check(leader_actor != null and leader_actor.merc_data.id == elite.id, "at night the elite actor is linked to the squad")
	var soldier: Node = members.filter(func(a): return not a.get_meta("squad_leader", false)).front()
	var base: Dictionary = squads.soldier_stats()
	_check(soldier.merc_data.attack_damage > int(base.attack_damage), "squad soldiers carry the leader bonus")
	_check(members.any(func(a): return not a.get_meta("squad_leader", false) and a.merc_data.merc_class == MercenaryData.MercClass.ARCHER), "every third soldier is an archer")
	leader_actor.take_damage(99999)
	await _frames(5)
	var after := squads.get_squad(first.id)
	_check(not after.is_empty() and after.elite_id == "", "the squad stays when its elite leader dies")

	# 2026-11-24: 남은 적이 있으면 부대가 낮에도 계속 싸우므로, 귀환을 보려면 먼저 적을 정리한다.
	for e in get_nodes_in_group("enemies_3d"):
		if is_instance_valid(e) and e.get("alive") != false and e.has_method("take_damage"):
			e.take_damage(999999)
	time.advance(time.get_phase_duration() + 0.1)
	await _frames(10)
	_check(get_nodes_in_group("squad_actors_3d").is_empty(), "soldiers go home by day")
	_check(squads.total_soldiers() == squads.available_soldiers(), "morning muster refills the squads")
	print("SQUAD_ELITE_LEADER checks=%d failures=%d" % [checks, failures])
	quit(0 if failures == 0 else 1)
