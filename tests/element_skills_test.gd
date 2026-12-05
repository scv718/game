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
	# 2026-12-04 5칸: 패시브 · 액티브 · 액티브 · 패시브 · 액티브(고유 스킬이 없는 캐릭터는 공용)
	_check(E.slot_ids("fire", "common") == ["p_mastery", "f_lance", "f_fireball", "p_focus", "f_ignite"], "common gets passives and three basics")
	_check(E.slot_ids("lightning", "epic") == ["p_mastery", "l_bolt", "l_chain", "p_focus", "l_storm"], "epic gets basic/mid/high actives")
	_check(E.slot_ids("water", "unique") == ["p_mastery", "w_bolt", "w_geyser", "p_focus", "w_wave"], "unique fills two different mids")
	for el in ["fire", "water", "ice", "lightning"]:
		for g in E.SLOT_TIERS:
			_check(E.slot_ids(el, g).size() == 5 and not E.slot_ids(el, g).has(""), "%s %s has five slots" % [el, g])
	_check(E.slot_ids("arcane", "legendary", "navy_musketeer") == ["r_arsenal", "r_sentence", "r_barrage", "r_zone", "r_judgment"], "legendary Ran gets five unique skills")
	# 열림
	var m := MercenaryData.new("t_witch", "모라", MercenaryData.MercClass.MAGE)
	m.set_meta("grade", "epic")
	MercSprite3D.assign_look(m.id, "s2_tempest_witch")
	var look_ok := MercSprite3D.look_for(m.id) == "s2_tempest_witch"
	if look_ok:
		m.level = 1
		_check(E.unlocked(m).size() == 1, "Lv1 opens one slot")
		m.level = 5
		_check(E.unlocked(m).size() == 3, "Lv5 opens three slots")
		m.level = 10
		_check(E.unlocked(m).size() == 5, "Lv10 opens all five")
		_check(is_equal_approx(E.passive_mod(m, "power"), 1.1) and is_equal_approx(E.passive_mod(m, "cooldown"), 0.85), "common passives change power and cooldown")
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
	# 란(마총술사): 무기고 총 수, 평타 대신 무기고, 사형선고 표식
	var ran := MercenaryData.new("t_ran", "란", MercenaryData.MercClass.ARCHER)
	ran.set_meta("grade", "legendary")
	MercSprite3D.assign_look(ran.id, "navy_musketeer")
	if MercSprite3D.look_for(ran.id) == "navy_musketeer":
		ran.level = 1
		_check(Arsenal3D.guns(ran) == 2, "Ran starts with two guns")
		ran.level = 10
		_check(Arsenal3D.guns(ran) == 6, "Ran ends with six guns")
		_check(E.casts_on_ground(ran), "Ran casts on the ground although she is an archer")
		var hp_v: int = b.current_hp
		_check(Arsenal3D.fire(ran, origin, 100, 15.0, main, null), "the arsenal fires instead of a normal shot")
		_check(b.current_hp == hp_v, "arsenal shots wait to land")
		await create_timer(1.3).timeout
		_check(b.current_hp < hp_v and float(b.get_meta("slow_factor", 1.0)) < 1.0, "arsenal shots hit and the fire zone slows")
		_check(Arsenal3D.cast(E.SKILLS.r_sentence, ran, origin, 100, 15.0, main, null) == 1, "death sentence picks one target")
		var marked := [a, b].filter(func(e): return e.has_meta(Arsenal3D.MARK_META))
		_check(marked.size() == 1, "death sentence marks the strongest enemy")
		_check(far.current_hp == 5000, "arsenal ignores enemies out of reach")
	else:
		_check(false, "Ran look could not be assigned")
	# 2026-12-06 셀레나(공간의 지배자): 5칸·절단·감옥·압축·장막
	_check(E.slot_ids("void", "legendary", "moon_selene") == ["s_cut", "s_prison", "s_compress", "s_veil", "s_collapse"], "legendary Selena gets five space skills")
	a.armor = 0.5
	_check(absi(VoidSpace3D.cut_damage(a, 100) - 172) <= 1 and VoidSpace3D.cut_damage(b, 100) == 115, "space cut adds 15% and ignores half of the armor")
	a.armor = 1.0
	a.current_hp = 4900
	b.current_hp = 4000
	a.set_meta("stun_until", 0)
	b.set_meta("stun_until", 0)
	_check(VoidSpace3D.prison(E.SKILLS.s_prison, origin, 100, 15.0, main) == 1 and E.is_stunned(a) and not E.is_stunned(b), "dimension prison locks the strongest enemy only")
	b.global_position = origin + Vector3(2, 0, -6)
	a.global_position = origin + Vector3(10, 0, 5)
	var spread := WorldCoords3D.distance_xz(a.global_position, b.global_position)
	_check(VoidSpace3D.compress(E.SKILLS.s_compress, origin, 100, 15.0, main) >= 2, "space compression catches both enemies")
	await create_timer(0.8).timeout
	_check(WorldCoords3D.distance_xz(a.global_position, b.global_position) < spread * 0.4, "space compression pulls them together")
	var veil_src := GDScript.new()
	veil_src.source_code = "extends Node3D\nvar merc_data: MercenaryData\nvar alive := true\n"
	veil_src.reload()
	var sel := MercenaryData.new("t_selena", "셀레나", MercenaryData.MercClass.MAGE)
	sel.set_meta("grade", "legendary")
	MercSprite3D.assign_look(sel.id, "moon_selene")
	var holder: Node3D = veil_src.new()
	holder.merc_data = sel
	main.add_child(holder)
	holder.add_to_group("mercenaries_3d")
	holder.global_position = origin
	var ally := Node3D.new()
	main.add_child(ally)
	ally.global_position = origin + Vector3(3, 0, 0)
	sel.level = 5
	_check(not VoidSpace3D.veil_blocks(ally), "the veil is closed before its slot opens")
	sel.level = 10
	_check(VoidSpace3D.veil_blocks(ally) and not VoidSpace3D.veil_blocks(ally), "the veil erases one ranged attack, then waits")
	ally.global_position = origin + Vector3(20, 0, 0)
	holder.remove_meta(VoidSpace3D.VEIL_READY_META)
	_check(not VoidSpace3D.veil_blocks(ally), "the veil does not reach far allies")
	_check(E.try_cast(sel, {}, origin, 100, 15.0, main) == "차원 붕괴", "Selena opens with dimension collapse")
	holder.remove_from_group("mercenaries_3d")
	# 룬 연계: 합성 룬은 재료로도 센다. 대지 = 감옥 +50%, 물 = 압축 둔화, 불 = 붕괴 뒤 화염
	sel.set_meta("runes", "steam,earth")
	_check(VoidSpace3D.rune_power(sel, "fire") == 1.0 and VoidSpace3D.rune_power(sel, "water") == 1.0 and VoidSpace3D.rune_power(sel, "wind") == 0.0, "steam counts as fire and water")
	for e in [a, b]:
		e.set_meta("stun_until", 0)
		e.global_position = origin + Vector3(5, 0, 0)
	b.global_position = origin + Vector3(6, 0, 2)
	a.current_hp = 4900
	var t0 := Time.get_ticks_msec()
	VoidSpace3D.prison(E.SKILLS.s_prison, origin, 100, 15.0, main, sel)
	_check(int(a.get_meta("stun_until")) - t0 >= 5800, "earth rune makes the prison last 6 seconds")
	a.set_meta("stun_until", 0)
	var tok := int(b.get_meta("slow_token", 0))
	VoidSpace3D.compress(E.SKILLS.s_compress, origin, 100, 15.0, main, sel)
	await create_timer(0.1).timeout
	_check(int(b.get_meta("slow_token", 0)) > tok and b.has_meta("base_move_speed"), "water rune slows enemies caught by compression")
	VoidSpace3D.collapse(E.SKILLS.s_collapse, origin, 100, 15.0, main, sel)
	await create_timer(1.5).timeout
	_check(b.get_node_or_null("RuneBurn") != null, "fire rune adds a fire burst after the collapse")
	sel.set_meta("runes", "")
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
