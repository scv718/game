extends SceneTree

## 2026-11-18 부대장 직업별 부대 전술: 검사 = 돌격, 궁수 = 일제 사격, 마법사 = 보호막.
## 밤에 부대장 곁으로 적이 오면 부대가 전술을 쓴다. 부대 창에 전술 설명이 나온다.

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


func _merc(id: String, name: String, cls: int, grade: String) -> MercenaryData:
	var m := MercenaryData.new(id, name, cls)
	m.set_meta("grade", grade)
	m.max_hp = 200
	m.attack_damage = 20
	return m


func _run() -> void:
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _frames(60)
	var squads: SquadRoster3D = get_first_node_in_group("squad_roster_3d")
	var fill := main.find_child("TownFill3D", true, false)
	for i in 4:
		fill.build_house_at("house", Vector3(-230.0 + i * 14.0, 0, 120.0), 0.0)
	await _frames(2)
	# 정예 5명(강함) + 부대장 3명(검사·궁수·마법사)
	# 여관을 올려 용병 자리를 넉넉히(Lv.3 = 12명)
	var res := root.get_node("VillageResources")
	for id in ["wood", "stone", "gold"]:
		res.add(id, 500)
	for b in get_nodes_in_group("core_buildings_3d"):
		if b.get_core_type() == "inn":
			CoreUpgrades.upgrade(b)
			CoreUpgrades.upgrade(b)
	var roster := root.get_node("MercenaryRoster")
	for k in 5:
		roster.add_mercenary(_merc("tac_elite_%d" % k, "정예 %d" % k, MercenaryData.MercClass.SWORDSMAN, "legendary"))
	var classes := [MercenaryData.MercClass.SWORDSMAN, MercenaryData.MercClass.ARCHER, MercenaryData.MercClass.MAGE]
	for k in 3:
		roster.add_mercenary(_merc("tac_leader_%d" % k, "대장 %d" % k, classes[k], "common"))
	squads.muster()
	await _frames(2)
	# 2027-01-02: 부대가 두 성문에 나뉘어 선다. 일제 사격 피해는 부대가 한곳에 모인 상태로 재므로 모두 정문에 둔다.
	for s in squads.squads:
		squads.set_post(s.id, "west_gate")
	_check(squads.squads.size() >= 3, "at least three squads (%d)" % squads.squads.size())
	for k in 3:
		squads.assign_elite(squads.squads[k].id, "tac_leader_%d" % k)
	var led := squads.squads.filter(func(s): return str(s.elite_id).begins_with("tac_leader_"))
	_check(led.size() == 3, "three squads get the three leaders (%d)" % led.size())

	# 부대 창: 전술 설명
	var hud := get_first_node_in_group("command_hud_3d")
	hud.toggle_squad_window()
	hud._refresh()
	var text := ""
	for n in hud.squad_list.find_children("*", "Label", true, false):
		text += (n as Label).text + "\n"
	_check(text.contains("부대 전술: 돌격") and text.contains("부대 전술: 일제 사격") and text.contains("부대 전술: 보호막"), "the squad window explains each leader's tactic")
	hud.toggle_squad_window()

	# 밤: 적을 부대장 곁에 둔다
	var spawner := main.find_child("FirstEncounterSpawner3D", true, false)
	spawner.set_count(0)
	time.advance(time.get_phase_duration() + 0.1)
	await _frames(10)
	var world := get_first_node_in_group("world3d")
	var foes := {}
	for s in led:
		var leaders: Array = squads.get_actors(s.id).filter(func(a): return a.get_meta("squad_leader", false))
		_check(not leaders.is_empty(), "%s leader is out at night" % s.name)
		if leaders.is_empty():
			continue
		var leader: Node3D = leaders.front()
		for a in squads.get_actors(s.id):
			a.global_position = leader.global_position + (a.global_position - leader.global_position).limit_length(3.0)
			a.set_physics_process(false)
		var e: EnemyActor3D = load("res://scenes/enemy_3d.tscn").instantiate()
		e.setup("tac_foe_%s" % s.id, "허수아비 적", "west")
		e.records_death = false
		e.max_hp = 5000
		world.add_child(e)
		e.global_position = leader.global_position + Vector3(4, 0, 0)
		e.current_hp = 5000
		e.set_physics_process(false)
		foes[s.id] = e
	var hp_before := {}
	for id in foes:
		hp_before[id] = foes[id].current_hp
	await _frames(60)
	for s in led:
		var leader_data: MercenaryData = squads._elite_data(s.elite_id)
		var used: String = squads.last_tactic.get(s.id, "")
		var members: Array = squads.get_actors(s.id).filter(func(a): return not a.get_meta("squad_leader", false))
		match leader_data.merc_class:
			MercenaryData.MercClass.SWORDSMAN:
				_check(used == "charge" and members.all(func(m): return m.tactic_speed_multiplier > 1.0 and m.tactic_buff_left > 0.0), "swordsman leader: the squad charges (faster, stronger)")
				var base_attack: int = members.front().merc_data.attack_damage
				_check(members.front()._get_attack_damage() > base_attack, "charging soldiers hit harder (%d > %d)" % [members.front()._get_attack_damage(), base_attack])
			MercenaryData.MercClass.ARCHER:
				_check(used == "volley", "archer leader: the squad fires a volley")
				# 부대들이 같은 방향에 모여 있으면 가장 가까운 적이 옆 부대 앞의 적일 수 있다 → 적 전체 피해로 본다.
				var lost := 0
				for id in foes:
					lost += int(hp_before[id]) - int(foes[id].current_hp)
				_check(lost >= 40, "the volley hits an enemy hard (total %d damage)" % lost)
			MercenaryData.MercClass.MAGE:
				_check(used == "shield" and members.all(func(m): return m.tactic_shield > 0), "mage leader: the squad gets shields")
				var m: MercenaryActor3D = members.front()
				var hp0: int = m.current_hp
				m.take_damage(m.tactic_shield - 1)
				_check(m.current_hp == hp0, "a shield absorbs damage (hp stays %d)" % m.current_hp)
	# 쿨타임: 바로 다시 쓰지 않는다
	var first := squads.last_tactic.duplicate()
	squads.last_tactic.clear()
	await _frames(30)
	_check(squads.last_tactic.is_empty(), "tactics wait for their cooldown")
	# 부대장 없는 부대는 전술이 없다
	var free_squads := squads.squads.filter(func(s): return s.elite_id == "")
	_check(free_squads.all(func(s): return not first.has(s.id)), "squads without a leader have no tactic")
	print("SQUAD_TACTICS_ASSERTIONS=%d/%d" % [checks - failures, checks])
	print("SQUAD_TACTICS_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
