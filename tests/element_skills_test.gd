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


func _check_mage_roster() -> void:
	var expected := {
		"greatstaff_mage": ["common", "water", ["w_bolt", "w_spray", "w_jet"]],
		"w2_spark_girl": ["unique", "water", ["w_bolt", "w_geyser", "w_wave"]],
		"mothbound_scholar": ["rare", "water", ["w_bolt", "w_spray", "w_geyser"]],
		"m1_lighter": ["rare", "fire", ["f_lance", "f_fireball", "f_wall"]],
		"dusk_cartographer": ["common", "wind", ["a_blade", "a_gust", "a_swirl"]],
		"rune_artificer": ["rare", "earth", ["e_bolt", "e_rockfall", "e_spikes"]],
		"temple_healer": ["common", "ice", ["i_lance", "i_bolt", "i_burst"]],
		"battle_medic": ["common", "earth", ["e_bolt", "e_rockfall", "e_slam"]],
		"s2_tempest_witch": ["unique", "lightning", ["l_bolt", "l_chain", "l_shock"]],
		"f1_tsundere": ["unique", "fire", ["f_lance", "f_blockade", "f_ignite"]],
		"moon_selene": ["unique", "lightning", ["l_bolt", "l_chain", "l_shock"]],
	}
	var mage_class := MercenaryData.MercClass.MAGE
	var looks := MercCandidates.looks_for_class(mage_class)
	# 녹시아는 일반 마법사의 레벨별 해금 대신 단계 성장표를 쓴다.
	_check(looks.size() == expected.size() + 1 and "eclipse_noxia" in looks and expected.keys().all(func(look): return look in looks), "all current mage candidates are covered")
	var noxia := MercenaryData.new("mage_test_noxia", "녹시아", mage_class)
	MercSprite3D.assign_look(noxia.id, "eclipse_noxia")
	var skills := ElementSkills3D.unlocked(noxia)
	_check(skills.map(func(s): return s.id) == ["s_moon_needle", "s_tack", "s_knot", "s_dark_seam", "s_eclipse_suture"]
		and skills.all(func(s): return s.rank == 1), "Noxia starts with five rank-one skills")
	for look in expected:
		var entry: Array = expected[look]
		var grade: String = entry[0]
		var element: String = entry[1]
		var actives: Array = entry[2]
		var merc := MercenaryData.new("mage_test_" + look, MercCandidates.name_of_look(look), mage_class)
		MercSprite3D.assign_look(merc.id, look)
		merc.set_meta("grade", "legendary") # 저장 등급이 달라도 현재 외형의 구성으로 시전한다.
		_check(MercCandidates.LOOK_GRADES.get(look) == grade and ElementSkills3D.element_of_look(look) == element, "%s uses its assigned candidate grade and element" % look)
		var slots := ElementSkills3D.slots_for(merc)
		var slot_ids := slots.map(func(s): return s.id)
		_check(slot_ids == ["p_mastery", actives[0], actives[1], "p_focus", actives[2]], "%s has its five gameplay slots" % look)
		_check(slots.map(func(s): return s.unlock) == [1, 3, 5, 7, 10] and merc.get_meta("grade") == "legendary", "%s keeps saved grade metadata and the standard unlock levels" % look)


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
	for el in ["fire", "water", "ice", "lightning", "earth", "wind"]:
		for g in E.SLOT_TIERS:
			_check(E.slot_ids(el, g).size() == 5 and not E.slot_ids(el, g).has(""), "%s %s has five slots" % [el, g])
	_check(E.slot_ids("arcane", "legendary", "navy_musketeer") == ["r_arsenal", "r_sentence", "r_barrage", "r_zone", "r_judgment"], "legendary Ran gets five unique skills")
	_check_mage_roster()
	# 열림
	var m := MercenaryData.new("t_witch", "모라", MercenaryData.MercClass.MAGE)
	m.set_meta("grade", "unique")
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
	await create_timer(0.8).timeout  # 2026-12-23 적중 0.5초에 0.6초 대기는 여유가 부족했다(검토 세션 0.1초 간격 측정)
	_check(spiked >= 1 and float(a.get_meta("slow_factor", 1.0)) < 1.0, "ice spikes slow once they land")
	var hp_a: int = a.current_hp
	E.cast(E.SKILLS.f_ignite, origin, 100, 15.0, main)
	var after_hit: int = a.current_hp
	for i in 150:
		await process_frame
	await create_timer(1.2).timeout
	_check(after_hit < hp_a and a.current_hp < after_hit, "ignite burns over time")
	_check(far.current_hp == 5000, "enemies out of reach are untouched")
	# 2026-12-09 대지: 지면 충격 경직, 어스퀘이크는 땅이 흔들린 뒤 경직
	_check(E.pool("nature", "basic").is_empty() and not E.ELEMENT_NAMES.has("nature"), "nature element is removed")
	_check(E.slot_ids("earth", "epic") == ["p_mastery", "e_bolt", "e_spikes", "p_focus", "e_quake"], "earth epic gets bolt/spikes/quake")
	var hp_q: int = b.current_hp
	_check(E.cast(E.SKILLS.e_quake, origin, 100, 15.0, main) >= 1 and b.current_hp == hp_q, "earthquake waits before damage")
	await create_timer(0.6).timeout
	_check(b.current_hp < hp_q and E.is_stunned(b), "earthquake damages and stuns")
	for id in ["e_bolt", "e_rockfall", "e_slam", "e_spikes"]:
		_check(E.cast(E.SKILLS[id], origin, 100, 15.0, main) >= 1, "%s casts" % id)
	# 2026-12-09 바람 초안: 돌풍은 밀고, 회오리는 띄워(경직) 끌어모은다
	_check(E.slot_ids("wind", "epic") == ["p_mastery", "a_blade", "a_tornado", "p_focus", "a_gale"], "wind epic gets blade/tornado/gale")
	var gx: float = b.global_position.x
	_check(E.cast(E.SKILLS.a_gust, origin, 100, 15.0, main) >= 1, "gust casts")
	await create_timer(0.4).timeout
	_check(b.global_position.x > gx + 1.0, "gust pushes enemies away")
	_check(E.cast(E.SKILLS.a_swirl, b.global_position - Vector3(1.5, 0, 0), 100, 15.0, main) >= 1, "a_swirl casts")
	for id in ["a_blade", "a_tornado", "a_gale"]:
		_check(E.cast(E.SKILLS[id], origin, 100, 15.0, main) >= 1, "%s casts" % id)
	await create_timer(0.5).timeout
	_check(E.is_stunned(b), "tornado/gale stun once they land")
	await create_timer(0.5).timeout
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
	# 공간 마법 캡처 도구에서 직접 호출하는 효과.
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
	sel.level = 10
	_check(not VoidSpace3D.veil_blocks(ally), "Selena's old saved grade does not restore the veil")
	_check(E.try_cast(sel, {}, origin, 100, 15.0, main) == "전기 충격", "Selena opens with the highest unique lightning slot")
	holder.remove_from_group("mercenaries_3d")
	# 룬 연계: 합성 룬은 재료로도 센다. 대지 = 감옥 +50%, 물 = 압축 둔화, 불 = 붕괴 뒤 화염
	sel.set_meta("runes", "fw,e")
	_check(VoidSpace3D.rune_power(sel, "f") == 1.0 and VoidSpace3D.rune_power(sel, "w") == 1.0 and VoidSpace3D.rune_power(sel, "a") == 0.0, "mist counts as fire and water")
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
	# 2026-12-06 발테르(불멸의 기사): 갑주·반격·맹세·불멸·분쇄
	_check(E.slot_ids("void", "legendary", "immortal_knight") == ["k_aegis", "k_counter", "k_smash", "k_oath", "k_undying"], "legendary Valter gets five knight skills")
	var kn: MercenaryActor3D = load("res://scenes/mercenary_3d.tscn").instantiate()
	kn.merc_data = MercenaryData.new("t_valter", "발테르", MercenaryData.MercClass.WARRIOR)
	kn.merc_data.set_meta("grade", "legendary")
	kn.merc_data.level = 10
	kn.merc_data.max_hp = 1000
	MercSprite3D.assign_look(kn.merc_data.id, "immortal_knight")
	var al: MercenaryActor3D = load("res://scenes/mercenary_3d.tscn").instantiate()
	al.merc_data = MercenaryData.new("t_ally", "아군", MercenaryData.MercClass.SWORDSMAN)
	main.add_child(kn)
	main.add_child(al)
	await process_frame
	for x in [kn, al]:
		x.set_physics_process(false)
	kn.global_position = origin
	al.global_position = origin + Vector3(-3, 0, 0)
	kn.current_hp = 1000
	a.global_position = origin + Vector3(2, 0, 0)
	a.current_hp = 4000
	_check(is_equal_approx(ImmortalKnight3D.shield(kn), 300.0), "Valter's aegis is 30% of his max HP")
	kn.take_damage(200)
	_check(kn.current_hp == 1000 and is_equal_approx(ImmortalKnight3D.shield(kn), 100.0), "the aegis takes the hit first")
	kn.take_damage(150)
	_check(kn.current_hp == 950 and a.current_hp < 4000 and float(kn._skill_cds.get("k_counter", 0.0)) > 0.0, "breaking the aegis triggers the ruin counter")
	var al_hp: int = al.current_hp
	var kn_hp: int = kn.current_hp
	al.remove_meta(ImmortalKnight3D.ALLY_UNTIL_META) if al.has_meta(ImmortalKnight3D.ALLY_UNTIL_META) else null   # 맹세만 따로 본다
	al.take_damage(100)
	_check(al_hp - al.current_hp == 70 and kn_hp - kn.current_hp == 30, "the knight's oath takes 30% of an ally's damage")
	# 2026-12-06 갑주 범위 확장: 16 안 아군은 최대 체력 10% 보호막
	for key in [ImmortalKnight3D.SHIELD_META, ImmortalKnight3D.LAST_HIT_META]:
		if al.has_meta(key):
			al.remove_meta(key)
	ImmortalKnight3D.tick(kn, 0.1)
	var ally_cap := roundi(al.merc_data.max_hp * 0.1)
	_check(is_equal_approx(float(al.get_meta(ImmortalKnight3D.SHIELD_META, 0.0)), float(ally_cap)), "allies near Valter get a 10% aegis")
	var al_hp2: int = al.current_hp
	al.take_damage(ally_cap)
	_check(al.current_hp == al_hp2, "the ally aegis takes the hit first")
	al.global_position = origin + Vector3(40, 0, 0)
	ImmortalKnight3D.tick(kn, 0.1)
	await create_timer(1.2).timeout   # 사라지는 기준 0.5초(벽시계)보다 넉넉히
	_check(ImmortalKnight3D.ally_shield_max(al) == 0, "the ally aegis fades outside the range")
	al.global_position = origin + Vector3(-3, 0, 0)
	kn.current_hp = 10
	kn.take_damage(500)
	_check(kn.current_hp == 1 and ImmortalKnight3D.undying_active(kn), "a lethal hit starts the undying state")
	kn.take_damage(500)
	_check(kn.current_hp == 1 and kn.alive, "undying keeps him at 1 HP")
	a.set_meta("stun_until", 0)
	_check(E.try_cast(kn.merc_data, {}, origin, 100, 3.0, main) == "대지 분쇄" and E.is_stunned(a), "earth smash knocks down the enemy in front")
	kn.queue_free()
	al.queue_free()
	# 2026-12-06 카르딘(흑철의 검귀): 처형·살육 본능·흑철참·만인의 참수
	_check(E.slot_ids("void", "legendary", "kardin_blade") == ["c_instinct", "c_wave", "c_execute", "c_afterimage", "c_behead"], "legendary Kardin gets five blade skills")
	var kd: MercenaryActor3D = load("res://scenes/mercenary_3d.tscn").instantiate()
	kd.merc_data = MercenaryData.new("t_kardin", "카르딘", MercenaryData.MercClass.WARRIOR)
	kd.merc_data.set_meta("grade", "legendary")
	kd.merc_data.level = 10
	MercSprite3D.assign_look(kd.merc_data.id, "kardin_blade")
	main.add_child(kd)
	await process_frame
	kd.set_physics_process(false)
	var ko := origin + Vector3(0, 0, 30)
	kd.global_position = ko
	var low := _enemy(main, ko + Vector3(2, 0, 0))
	var boss := _enemy(main, ko + Vector3(2.5, 0, 1))
	boss.set_meta("tier", "boss")
	low.current_hp = 1000   # 20%
	boss.current_hp = 4000  # 80%: 처형 대상은 체력 비율이 가장 낮은 적
	for i in 3:
		await physics_frame
	kd._attack_cd = 2.0
	KardinBlade3D.execute(E.SKILLS.c_execute, ko, 100, 3.0, main, kd)
	_check(not low.alive, "execute kills a weak normal enemy outright")
	_check(kd._attack_cd == 0.0 and KardinBlade3D.basic_damage(kd, 100) == 150 and KardinBlade3D.basic_damage(kd, 100) == 100, "a kill resets the attack and empowers only the next hit")
	boss.current_hp = 1000
	KardinBlade3D.execute(E.SKILLS.c_execute, ko, 100, 3.0, main, kd)
	_check(boss.alive and boss.current_hp == 1000 - 375, "execute only deals bonus damage to a boss")
	var w1 := _enemy(main, ko + Vector3(5, 0, 0))
	var w2 := _enemy(main, ko + Vector3(10, 0, 0.5))
	boss.global_position = ko + Vector3(0, 0, -20)
	for i in 3:   # 새 적이 적 격자(EnemyGrid3D)에 올라갈 때까지
		await physics_frame
	_check(KardinBlade3D.wave(E.SKILLS.c_wave, ko, 100, 3.0, main, kd) == 2, "black iron wave lines up the enemies ahead")
	await create_timer(0.6).timeout
	_check(w1.current_hp < 5000 and w2.current_hp < 5000, "the wave pierces through both")
	var weak := []
	for i in 3:
		var e := _enemy(main, ko + Vector3(-2, 0, i - 1))
		e.current_hp = 10
		weak.append(e)
	for i in 3:
		await physics_frame
	KardinBlade3D.behead(E.SKILLS.c_behead, ko, 100, 3.0, main, kd)
	await create_timer(1.6).timeout
	_check(weak.all(func(e): return not is_instance_valid(e) or not e.alive), "mass beheading cuts down everyone around")
	kd.queue_free()
	var cds := {}
	if look_ok:
		m.level = 10
		var name := E.try_cast(m, cds, origin, 100, 15.0, main)
		_check(name == "전기 충격" and cds.has("l_shock"), "highest open slot is cast first and goes on cooldown")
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
