extends SceneTree

## 주점 정예 용병 후보: 매일 여러 명(2 + 주점 레벨), 등급·외형·골드 비용, 고용 시 서쪽 방어로 바로 출전.

var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
	print(("PASS: " if condition else "FAIL: ") + message)


func _run() -> void:
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	var res := root.get_node("VillageResources")
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 40:
		await process_frame
	var healer := MercenaryData.MercClass.HEALER
	_check(not MercCandidates.CLASS_WEIGHTS.has(healer) and MercCandidates.looks_for_class(healer).is_empty(), "healers are unavailable for new hires and starters")
	for look in ["grove_herbalist", "field_alchemist"]:
		_check(MercCandidates.class_of_look(look) == healer, "%s retains the legacy healer class" % look)
		_check(not MercCandidates.CLASS_WEIGHTS.keys().any(func(c): return look in MercCandidates.looks_for_class(c)), "%s is absent from every hiring pool including swordsmen" % look)
	var today := MercCandidates.today(self)
	_check(today.size() == 3, "tavern Lv.1 offers three candidates")
	_check(today.all(func(c): return c.look in MercSprite3D.LOOKS and c.grade in MercCandidates.GRADES and int(c.cost) > 0), "candidates have looks, grades and gold cost")
	_check(MercCandidates.today(self).map(func(c): return c.id) == today.map(func(c): return c.id), "candidates stay the same within a day")
	var ui := get_first_node_in_group("recruitment_ui")
	ui.open()
	for i in 3:
		await process_frame
	_check(ui._merc_box.get_child_count() == 3, "recruitment board lists today's candidates")
	res.spend("gold", res.get_amount("gold"))
	_check(not ui.hire_candidate(today[0].id), "hiring needs gold")
	res.add("gold", 500)
	var gold: int = res.get_amount("gold")
	_check(ui.hire_candidate(today[0].id), "candidate hired")
	var merc: MercenaryData = root.get_node("MercenaryRoster").get_mercenary(today[0].id)
	_check(merc != null and res.get_amount("gold") == gold - int(today[0].cost), "hire costs the candidate's gold")
	_check(merc.max_hp == int(today[0].max_hp) and MercSprite3D.look_for(merc.id) == today[0].look, "hired mercenary keeps grade stats and look")
	_check(merc.defense_zone == MercenaryData.DefenseZone.WEST, "hired mercenary defends the west by default")
	_check(not ui.hire_candidate(today[0].id), "same candidate cannot be hired twice")
	# 2026-11-19 고정 이름·중복 캐릭터 없음·게임마다 다른 후보
	_check(today.all(func(c): return c.name == MercCandidates.name_of_look(c.look)), "each character has a fixed name")
	_check(MercSprite3D.LOOKS.all(func(l): return MercCandidates.LOOK_NAMES.has(l)) and MercCandidates.LOOK_NAMES.values().size() == MercCandidates.LOOK_NAMES.size(), "every look has its own name")
	var names_seen := {}
	for l in MercCandidates.LOOK_NAMES:
		names_seen[MercCandidates.LOOK_NAMES[l]] = true
	_check(names_seen.size() == MercCandidates.LOOK_NAMES.size(), "no two characters share a name")
	_check(MercCandidates.today(self).map(func(c): return c.id) == today.map(func(c): return c.id), "hiring today's candidate keeps today's list")
	var looks_today := {}
	for c in today:
		looks_today[c.look] = true
	_check(looks_today.size() == today.size(), "no duplicate characters among today's candidates")
	# 2026-12-01: 캐릭터별 고정 등급(Mercs Dev Roster에서 사용자가 분류)
	var wrong := []
	var seen_new := {}
	for d in range(1, 120):
		time._day_number = d
		for c in MercCandidates.today(self):
			if MercCandidates.LOOK_GRADES.has(c.look) and c.grade != MercCandidates.LOOK_GRADES[c.look]:
				wrong.append("%s=%s" % [c.look, c.grade])
			if c.look in ["m1_bastard", "m2_veteran", "m3_knight", "f2_wanderer", "w2_spark_girl", "s2_tempest_witch", "f1_tsundere", "m1_lighter"]:
				seen_new[c.look] = true
	time._day_number = 1
	_check(wrong.is_empty(), "characters with a fixed grade always come with that grade %s" % [wrong.slice(0, 5)])
	# 주점 Lv.1은 에픽이 1%라 새 에픽 4명(은발 기사·후드 검사·츤데레·폭풍 마녀)은 거의 안 나온다. 레어·일반 4명은 나와야 한다.
	var low_new := ["m1_bastard", "m2_veteran", "w2_spark_girl", "m1_lighter"]
	_check(low_new.all(func(l): return seen_new.has(l)), "new rare/common characters show up at tavern Lv.1 (%s)" % [seen_new.keys()])
	_check(MercCandidates.class_of_look("s2_tempest_witch") == MercenaryData.MercClass.MAGE and MercCandidates.class_of_look("m3_knight") == MercenaryData.MercClass.SWORDSMAN, "new mages are mages, new swordsmen are swordsmen")
	var hired_look := String(today[0].look)
	var found_dupe := false
	for d in range(2, 40):
		time._day_number = d
		if MercCandidates.today(self).any(func(c): return c.look == hired_look):
			found_dupe = true
	time._day_number = 1
	_check(not found_dupe, "a hired character never shows up again as a candidate")
	# 죽은 캐릭터: 일반·레어는 다시 나올 수 있고, 유니크 이상은 다시 안 나온다(2026-11-20)
	merc.alive = false
	root.get_node("MercenaryRoster").remove_mercenary(merc)
	MercCandidates.hired_grades[merc.id] = "epic"
	_check(MercCandidates.owned_looks(self).has(hired_look), "a dead epic character never returns")
	MercCandidates.hired_grades[merc.id] = "unique"
	_check(MercCandidates.owned_looks(self).has(hired_look), "a dead unique character never returns")
	MercCandidates.hired_grades[merc.id] = "rare"
	_check(not MercCandidates.owned_looks(self).has(hired_look), "a dead rare character can return")
	MercCandidates.hired_grades[merc.id] = "common"
	var returned := false
	for d in range(2, 60):
		time._day_number = d
		if MercCandidates.today(self).any(func(c): return c.look == hired_look):
			returned = true
	time._day_number = 1
	_check(returned, "a dead common character shows up again later")
	var base_ids := MercCandidates.today(self).map(func(c): return c.look)
	var changed := false
	for seed in [11, 222, 3333, 44444]:
		MercCandidates.game_seed = seed
		if MercCandidates.today(self).map(func(c): return c.look) != base_ids:
			changed = true
	MercCandidates.game_seed = 0
	_check(changed, "a different game rolls different candidates")
	ui.close()
	time.advance(time.get_phase_duration() + 0.1)
	for i in 3:
		await process_frame
	time.advance(time.get_phase_duration() + 0.1)
	for i in 3:
		await process_frame
	_check(MercCandidates.today(self)[0].id != today[0].id, "candidates change the next morning")
	print("TAVERN_CANDIDATES_ASSERTIONS=%d/%d" % [checks - failures, checks])
	print("TAVERN_CANDIDATES_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
