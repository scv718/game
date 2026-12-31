extends "res://tests/legendary_kits_3d_test.gd"

## 스킬 단계(네브·녹시아): 점수·상한·초기화·저장·옛 저장·다른 용병 그대로, 3단계 효과 10개, 장부 창.
const SAVE := preload("res://scripts/save_game_3d.gd")


func _run() -> void:
	clock = root.get_node("GameTime")
	clock.set_auto_advance(false)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 60
	camera.position = HERE + Vector3(34, 34, 0)
	camera.rotation_degrees = Vector3(-45, 90, 0)
	root.add_child(camera)
	await _ticks(3)
	_table()
	_points()
	_saves()
	_registered()
	_others()
	_refund()
	await _neb_third()
	await _noxia_third()
	await _window()
	scene.free()
	camera.free()
	root.get_node("AudioManager").stop_one_shots()
	await _ticks(10)
	await create_timer(0.1, true, false, true).timeout
	_check(checks == 114, "중간에 끊긴 검사 없음", checks)
	print("SKILL_RANKS checks=%d failures=%d" % [checks, failures])
	quit(0 if failures == 0 else 1)


func _hero(who: String, level := 10) -> MercenaryData:
	seq += 1
	var m := MercenaryData.new("rank_%d" % seq, who, CLASS.ROGUE if who == "neb" else CLASS.MAGE)
	m.level = level
	MercSprite3D.assign_look(m.id, "legend_" + who)
	return m


func _spread(m: MercenaryData) -> String:
	return "".join(RANKS.ranks(m).map(str))


func _table() -> void:
	for who in ["neb", "noxia"]:
		_check(RANKS.KITS["legend_" + who] == KITS[who], who + " 다섯 칸이 구성안과 같음")
		_check(RANKS.AUTO["legend_" + who].size() == 10, who + " 자동 배분이 모든 단계를 담음")
		for id in KITS[who]:
			_check(RANKS.def_at(id, 2).merged({"note": ""}, true) == E.SKILLS[id].merged({"note": ""}, true), id + " 2단계 = 현재 수치")
			for rank in 3:
				_check(not RANKS.def_at(id, rank + 1).note.contains("{"), "%s %d단계 설명" % [id, rank + 1], RANKS.def_at(id, rank + 1).note)
			_check(RANKS.next_change(id, 1).contains("→") and RANKS.next_change(id, 2).contains("새 효과") and RANKS.next_change(id, 3) == "", id + " 다음 단계 안내", RANKS.next_change(id, 1))
			_check(RANKS.STEPS[id][3].keys().any(func(k): return not E.SKILLS[id].has(k)), id + " 3단계에 새 효과")


func _points() -> void:
	var m := _hero("neb", 1)
	_check(E.unlocked(m).size() == 5 and E.unlocked(m).all(func(s): return s.rank == 1), "1레벨부터 다섯 기술, 모두 1단계")
	_check(E.casts_on_ground(m) and RANKS.points(m) == 0 and not RANKS.raise(m, 1), "1레벨은 점수가 없어 못 올림")
	m.level = 3
	_check(RANKS.points(m) == 2 and RANKS.raise(m, 1) and RANKS.raise(m, 1), "레벨마다 1점")
	_check(_spread(m) == "13111" and RANKS.points(m) == 0 and not RANKS.raise(m, 0), "점수를 다 쓰면 멈춤", _spread(m))
	m.level = E.MAX_LEVEL
	_check(not RANKS.raise(m, 1) and _spread(m) == "13111", "3단계가 끝")
	_check(not RANKS.raise(m, -1) and not RANKS.raise(m, 5), "없는 칸은 거절")
	RANKS.auto(m)
	_check(RANKS.points(m) == 0 and RANKS.ranks(m)[1] == 3, "자동 배분은 찍은 것을 두고 남은 점수를 다 씀", _spread(m))
	_check(RANKS.ranks(m).count(3) == 4 and RANKS.ranks(m).count(2) == 1, "최고 레벨에도 하나는 끝까지 못 올림", _spread(m))


func _reload(m: MercenaryData) -> MercenaryData:
	var text := JSON.stringify(JSON.from_native(SAVE._data_to_dict(m)))
	return SAVE._dict_to_data(MercenaryData.new(), JSON.to_native(JSON.parse_string(text)))


func _saves() -> void:
	var m := _hero("noxia", 6)
	for slot in [1, 1, 3]:
		RANKS.raise(m, slot)
	var back := _reload(m)
	_check(_spread(back) == "13121" and RANKS.points(back) == 2, "저장과 불러오기 뒤에도 단계와 점수가 같음", _spread(back))
	var old := _hero("noxia", 6)
	_check(not SAVE._data_to_dict(old).__meta.has("skill_ranks"), "찍지 않으면 저장에 새 값이 없음")
	back = _reload(old)
	_check(_spread(back) == "11111" and RANKS.points(back) == 5, "옛 저장은 전부 1단계, 점수는 그대로", _spread(back))
	for broken in ["", "9", "11911", "ab111", "33333", "3333333"]:
		back.set_meta(RANKS.META, broken)
		_check(_spread(back) == "11111", "깨진 값 '%s'은 1단계로 읽음" % broken, _spread(back))


func _registered() -> void:
	for who in ["neb", "noxia"]:
		var look := "shadow_neb" if who == "neb" else "eclipse_noxia"
		var original := _hero(who, 5)
		var m := MercCandidates.to_mercenary({"id": "guest_" + who, "name": who,
			"merc_class": original.merc_class, "look": look, "grade": "legendary",
			"max_hp": 100, "attack_damage": 10})
		_check(E.casts_on_ground(m) and E.unlocked(m).map(func(s): return s.id) == KITS[who], look + " 고용 전 미리보기와 1레벨 지상 기술")
		m.level = original.level
		RANKS.auto(m)
		RANKS.auto(original)
		_check(_spread(m) == _spread(original) and RANKS.points(m) == 0, look + " 기존 자동 배분 순서")
		var back := _reload(m)
		_check(MercSprite3D.look_for(back.id) == look and E.slots_for(back) == E.slots_for(original), look + " 저장 후 외형과 단계 보존")


func _others() -> void:
	var seen := 0
	for look in MercCandidates.LOOK_GRADES.keys() + E.ARCHER_SKILLS.keys():
		if look in ["shadow_neb", "eclipse_noxia"]:
			continue
		var role: int = CLASS.ARCHER if E.ARCHER_SKILLS.has(look) else MercCandidates.class_of_look(look)
		for level in [1, 4, 10]:
			var m := MercenaryData.new("other_%s_%d" % [look, level], look, role)
			m.level = level
			m.set_meta("grade", MercCandidates.LOOK_GRADES.get(look, "common"))
			MercSprite3D.assign_look(m.id, look)
			var before := E.slots_for(m)
			m.set_meta(RANKS.META, "33333")
			var same := E.slots_for(m) == before and before.all(func(s): return not s.has("rank") and (s.id == "legacy" or s.def == E.SKILLS[s.id]))
			var ladder := before.all(func(s): return s.id == "legacy" or s.unlock in E.UNLOCK_LEVELS) and E.unlocked(m).size() == before.filter(func(s): return s.unlock <= level).size()
			if same and ladder and not RANKS.raise(m, 0):
				seen += 1
			else:
				_check(false, "%s 레벨 %d 그대로" % [look, level], before)
	_check(seen >= 60, "다른 용병은 레벨 해금과 수치가 그대로(%d건)" % seen, seen)


func _refund() -> void:
	var bank := root.get_node("VillageResources")
	bank.spend("gold", bank.get_amount("gold"))
	var m := _hero("neb", 5)
	_check(RANKS.reset_block(self, m) != "", "쓴 점수가 없으면 초기화 없음")
	RANKS.auto(m)
	var spent := _spread(m)
	_check(RANKS.reset_block(self, m).contains("훈련장") and not RANKS.reset(self, m), "훈련장이 없으면 거절")
	var yard := Node3D.new()
	yard.set_meta("service_type", "svc_training")
	yard.add_to_group("service_buildings_3d")
	root.add_child(yard)
	_check(RANKS.reset_block(self, m).contains("골드") and not RANKS.reset(self, m) and _spread(m) == spent, "골드가 모자라면 단계 그대로", RANKS.reset_block(self, m))
	bank.add("gold", 25)
	_check(RANKS.reset_cost(m) == 20 and RANKS.reset(self, m), "4점에 20골드", RANKS.reset_cost(m))
	_check(bank.get_amount("gold") == 5 and _spread(m) == "11111" and RANKS.points(m) == 4, "점수가 모두 돌아옴", _spread(m))
	yard.free()


func _neb_third() -> void:
	_reset()
	await _ticks(3)
	var foe := _foe(HERE - Z * 3.0, 130)
	var side := _foe(HERE - Z * 3.0 + X * 3.0)
	var hero := _merc(HERE, CLASS.ROGUE, "dagger_legend_cross:3")
	var archer := _merc(HERE + X * 12.0, CLASS.ARCHER)
	foe._target = archer
	var struck := foe.hits   # 쓰러진 뒤에도 읽는다
	_act(hero, foe)
	await _ticks(23)
	_check(struck == [120, 10] and side.hits == [120], "엇갈린 칼끝 3단계: 첫 적이 쓰러져도 그림자가 곁의 적을 벰", [struck, side.hits])
	hero.kit = "dagger_legend_cross:3,dagger_legend_footfall:3"
	hero._skill_cds.clear()
	var prey := _foe(HERE - Z * 3.0, 100)
	side.global_position += X * 40.0
	prey._target = archer
	prey.state = EnemyActor3D.EnemyState.ATTACK
	_act(hero, prey)
	await _ticks(3)
	_check(float(hero._skill_cds.get("dagger_legend_cross", 9.0)) <= 0.0, "발소리 듣기 3단계: 후열을 노리던 적이 쓰러지면 칼끝을 다시 씀", hero._skill_cds)

	_reset()
	await _ticks(3)
	foe = _foe(HERE - Z * 3.0)
	hero = _merc(HERE, CLASS.ROGUE, "dagger_legend_ankle:3,dagger_legend_turned:3")
	archer = _merc(HERE + X * 11.0 + Z * 2.0, CLASS.ARCHER)
	var pair := [_foe(HERE + X * 2.0 - Z * 7.0), _foe(HERE + X * 9.0 - Z * 4.0)]
	for e in pair:
		_pursue(e, archer)
	_act(hero, foe)
	await _ticks(12)
	_check(pair.all(func(e): return e.current_hp == 4880 and e.is_eclipse_bound()), "발목 그림자 3단계: 둘을 묶고, 등을 보인 채 1.0배를 20% 더 아프게 맞음", pair.map(func(e): return e.current_hp))
	pair[0].take_damage(100)
	_check(pair[0].current_hp == 4760, "돌아선 등 3단계: 모든 아군의 피해 +20%", pair[0].current_hp)
	pair[0].global_position = HERE - Z * 2.0
	pair[0]._target = hero
	hero.kit = "dagger_legend_cross,dagger_legend_turned:3"
	_act(hero, foe)
	_check(K.marked(pair[0], K.TURNED), "돌아선 등 3단계: 칼끝을 써도 표식이 남음")
	await _ticks(190)
	pair[0].hits.clear()
	pair[0].take_damage(100)
	_check(pair[0].hits == [100], "표식이 끝나면 추가 피해도 끝남", pair[0].hits)

	_reset()
	await _ticks(3)
	var decoy: Node3D = K.DECOY.new()
	hero = _merc(HERE, CLASS.ROGUE)
	decoy._caster = hero
	decoy._def = RANKS.def_at("dagger_legend_decoy", 3)
	scene.add_child(decoy)
	decoy.global_position = HERE - Z * 6.0
	foe = _foe(HERE - Z * 8.0)
	side = _foe(HERE - Z * 12.0)
	decoy._burst()
	_check(foe.hits == [160] and side.hits.is_empty(), "그림자 미끼 3단계: 사라질 때 4유닛 안에 1.6배", [foe.hits, side.hits])
	decoy._def = RANKS.def_at("dagger_legend_decoy", 2)
	decoy._burst()
	_check(foe.hits == [160], "2단계 미끼는 터지지 않음", foe.hits)


func _noxia_third() -> void:
	_reset()
	await _ticks(3)
	var hero := _merc(HERE, CLASS.MAGE, "s_moon_needle:3")
	var row := range(4).map(func(i): return _foe(HERE - Z * 9.0 + X * 3.0 * i))
	hero._land_hit(row[0], 100, "", -Z)
	_check(row.map(func(e): return e.hits) == [[100], [40], [40], []], "달그늘 바늘 3단계: 둘을 꿰임", row.map(func(e): return e.hits))
	hero.kit = "s_tack:3"
	_act(hero, row[0])
	var thread := hero.get_node_or_null(^"TackingThread") as F.Tether
	_check(thread != null and thread.ends.size() == 3, "시침질 3단계: 셋을 묶음")
	var ends := thread.ends.duplicate()
	for e in row:
		e.hits.clear()
	ends[0].take_damage(100)
	_check(ends.map(func(e): return e.hits) == [[100], [30], [30]], "셋이 피해를 나누고 되돌아오지 않음", ends.map(func(e): return e.hits))
	ends[1].take_damage(5000)
	await _ticks(3)
	_check(is_instance_valid(thread) and thread.ends.size() == 2, "하나가 쓰러져도 남은 둘은 묶여 있음")
	hero.kit = "s_tack,s_dark_seam:3"
	var spare: TrialFoe = row.filter(func(e): return is_instance_valid(e) and e.alive and not ends.has(e))[0]
	spare.hits.clear()
	spare.global_position = ends[0].global_position + X * 4.0
	EnemyGrid3D.invalidate()
	ends[2].take_damage(5000)
	await _ticks(3)
	_check(thread.ends.has(spare) and spare.hits.back() == 100, "어두운 솔기 3단계: 옮겨 꿰인 적도 1.0배", spare.hits)

	_reset()
	await _ticks(3)
	hero = _merc(HERE, CLASS.MAGE, "s_knot:3")
	var big := _foe(HERE - Z * 8.0, 6000)
	var small := _foe(HERE - Z * 8.0 + X * 6.0, 3000)
	_act(hero, big)
	await _ticks(152)
	var knots := hero.get_children().filter(func(n): return n is F.Knot and not n.is_queued_for_deletion())
	_check(big.hits == [180] and knots.size() == 1 and knots[0].foe == small, "조여드는 매듭 3단계: 곁의 적에게 다시 걸림", big.hits)
	await _ticks(155)
	_check(small.hits == [108] and hero.get_children().all(func(n): return not n is F.Knot), "두 번째는 60% 세기, 세 번째는 없음", small.hits)

	var suture := preload("res://scripts/eclipse_suture_3d.gd").new()
	suture._def = RANKS.def_at("s_eclipse_suture", 3)
	suture._power = 180
	suture.center = small.global_position
	hero.add_child(suture)
	suture.set_physics_process(false)
	suture.marked = {small.get_instance_id(): 1, big.get_instance_id(): 2}
	small.hits.clear()
	big.hits.clear()
	suture._echo()
	_check(small.hits == [108] and big.hits.is_empty(), "월식 봉합 3단계: 자리에 남은 적만 60% 세기로 한 번 더", [small.hits, big.hits])
	suture.free()


func _window() -> void:
	root.size = Vector2i(1280, 720)
	var roster := root.get_node("MercenaryRoster")
	var kept: Array = roster._mercenaries.duplicate()
	roster._mercenaries.clear()
	var m := _hero("neb", 3)
	var plain := MercenaryData.new("rank_plain", "검사")
	MercSprite3D.assign_look(plain.id, "rustcloak_swordsman")
	roster._mercenaries.append(m)
	roster._mercenaries.append(plain)
	var book: Control = load("res://scripts/merc_detail_window_3d.gd").new()
	root.add_child(book)
	book.open(m.id)
	await process_frame
	var up := func(i: int) -> Button: return book.find_child("RankUp%d" % i, true, false)
	_check(up.call(0) != null and not up.call(0).disabled, "장부에 올리기 단추")
	up.call(0).pressed.emit()
	up.call(0).pressed.emit()
	_check(_spread(m) == "31111" and range(5).all(func(i): return up.call(i).disabled), "단추로 올리고, 점수가 없으면 모두 꺼짐", _spread(m))
	_check(book.find_child("RankAuto", true, false).disabled and book.find_child("RankReset", true, false).disabled, "점수·훈련장이 없으면 자동 배분과 초기화도 꺼짐")
	m.level = 4
	await process_frame
	await process_frame
	_check(not up.call(1).disabled, "레벨이 오르면 장부가 바로 바뀜")
	book.select(plain.id)
	_check(up.call(0) == null and book.find_child("RankAuto", true, false) == null, "다른 용병의 장부는 그대로")
	book.free()
	roster._mercenaries.assign(kept)
