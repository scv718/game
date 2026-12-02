extends SceneTree

## 2026-12-01 속성 스킬: 등급별 3칸·Lv1/5/10 열림·땅에서 시전·경직/둔화/화상·아침 레벨업.

var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
	print(("PASS: " if condition else "FAIL: ") + message)


func _enemy(main: Node, pos: Vector3) -> Node:
	var e: Node = (load("res://scenes/enemy_3d.tscn") as PackedScene).instantiate()
	main.add_child(e)
	e.global_position = pos
	e.set_physics_process(false)
	e.max_hp = 5000
	e.current_hp = 5000
	return e


func _run() -> void:
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 40:
		await process_frame
	var E := ElementSkills3D
	# 칸 구성
	_check(E.slot_ids("fire", "common") == ["f_lance", "f_fireball", "f_ignite"], "common gets three basics")
	_check(E.slot_ids("lightning", "epic") == ["l_bolt", "l_chain", "l_storm"], "epic gets basic/mid/high")
	_check(E.slot_ids("water", "unique") == ["w_bolt", "w_geyser", "w_wave"], "unique fills two different mids")
	for el in E.ELEMENT_NAMES:
		for g in E.SLOT_TIERS:
			_check(E.slot_ids(el, g).size() == 3, "%s %s has three slots" % [el, g])
	# 열림
	var m := MercenaryData.new("t_witch", "모라", MercenaryData.MercClass.MAGE)
	m.set_meta("grade", "epic")
	MercSprite3D.assign_look(m.id, "s2_tempest_witch")
	var look_ok := MercSprite3D.look_for(m.id) == "s2_tempest_witch"
	if look_ok:
		m.level = 1
		_check(E.unlocked(m).size() == 1, "Lv1 opens one slot")
		m.level = 5
		_check(E.unlocked(m).size() == 2, "Lv5 opens two slots")
		m.level = 10
		_check(E.unlocked(m).size() == 3, "Lv10 opens all three")
	var legacy := MercenaryData.new("t_old", "옛", MercenaryData.MercClass.ARCHER)
	legacy.set_meta("grade", "rare")
	MercSprite3D.assign_look(legacy.id, "rustcloak_swordsman")
	_check(E.slots_for(legacy).size() == 1 and E.slots_for(legacy)[0].id == "legacy", "characters without an element keep the old skill")
	# 효과
	var origin := Vector3(-40, 0, 40)
	var a := _enemy(main, origin + Vector3(5, 0, 0))
	var b := _enemy(main, origin + Vector3(6, 0, 1))
	var far := _enemy(main, origin + Vector3(40, 0, 0))
	await process_frame
	_check(E.cast(E.SKILLS.l_shock, origin, 100, 15.0, main) == 1 and E.is_stunned(a), "shock stuns its target")
	_check(a.current_hp < 5000, "shock deals damage")
	var hp_b: int = b.current_hp
	_check(E.cast(E.SKILLS.l_discharge, origin + Vector3(5.5, 0, 0), 100, 15.0, main) >= 2 and b.current_hp < hp_b, "discharge hits around the caster")
	var spiked := E.cast(E.SKILLS.i_spikes, origin, 100, 15.0, main)
	_check(float(a.get_meta("slow_factor", 1.0)) >= 1.0, "ice spikes wait until they land")
	await create_timer(0.6).timeout
	_check(spiked >= 1 and float(a.get_meta("slow_factor", 1.0)) < 1.0, "ice spikes slow once they land")
	var hp_a: int = a.current_hp
	E.cast(E.SKILLS.f_ignite, origin, 100, 15.0, main)
	var after_hit: int = a.current_hp
	for i in 150:
		await process_frame
	await create_timer(1.2).timeout
	_check(after_hit < hp_a and a.current_hp < after_hit, "ignite burns over time")
	_check(far.current_hp == 5000, "enemies out of reach are untouched")
	var cds := {}
	if look_ok:
		m.level = 10
		var name := E.try_cast(m, cds, origin, 100, 15.0, main)
		_check(name == "보라 낙뢰" and cds.has("l_storm"), "highest open slot is cast first and goes on cooldown")
		_check(E.try_cast(m, cds, origin, 100, 15.0, main) == "라이트닝 체인", "next ready slot is used while the first cools down")
	# 아침 레벨업
	var roster3d := get_first_node_in_group("mercenary_roster_3d")
	m.level = 3
	root.get_node("MercenaryRoster").add_mercenary(m)
	var hired: Array = root.get_node("MercenaryRoster").get_mercenaries().filter(func(x): return x.has_meta("grade"))
	if roster3d != null and roster3d.has_method("level_up_survivors") and not hired.is_empty():
		var before: int = hired[0].level
		roster3d.level_up_survivors()
		_check(hired[0].level == mini(10, before + 1), "surviving elites level up in the morning")
	else:
		_check(false, "level-up check could not run")
	print("ELEMENT_SKILLS_ASSERTIONS=%d/%d" % [checks - failures, checks])
	print("ELEMENT_SKILLS_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
