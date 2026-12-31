extends SceneTree

## 감시탑 주둔: 훈련장 정원 공유·원거리 정예·밤 사격·자동 시전·건설·저장.

const SLOT := "test_watch_tower"

var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
	print(("PASS: " if condition else "FAIL: ") + message)


func _boot() -> Node:
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 30:
		await process_frame
	var service: Node = get_first_node_in_group("save_game_3d")
	while service == null or not service.is_ready():
		await process_frame
		service = get_first_node_in_group("save_game_3d")
	return main


func _enemy_near(pos: Vector3, hp: int) -> Node3D:
	var enemy: Node3D = (load("res://scenes/enemy_3d.tscn") as PackedScene).instantiate()
	enemy.setup("tower_test_enemy_%d" % randi(), "Raider", "west")
	get_first_node_in_group("world3d").add_child(enemy)
	enemy.global_position = pos
	enemy.max_hp = hp
	enemy.current_hp = hp
	enemy.set_physics_process(false)
	return enemy


func _tower_text(tower: WatchTower3D) -> String:
	var hud := get_first_node_in_group("command_hud_3d")
	hud.selected_id = ""
	hud.selected_building = tower
	hud._refresh()
	return "\n".join(hud.context.find_children("*", "Label", true, false).map(func(l): return l.text))


func _hire_seo() -> MercenaryData:
	var board := get_first_node_in_group("recruitment_ui")
	var time := root.get_node("GameTime")
	var day: int = time._day_number
	for d in range(1, 101):
		time._day_number = d
		for candidate in MercCandidates.today(self):
			if candidate.look == "crossbow_ranger" and board.hire_candidate(candidate.id):
				time._day_number = day
				return root.get_node("MercenaryRoster").get_mercenary(candidate.id)
	time._day_number = day
	return null


func _test_seo(tower: WatchTower3D, seo: MercenaryData) -> void:
	var time := root.get_node("GameTime")
	_check(seo.level == 1 and seo.get_meta("grade") == "rare" and MercSprite3D.look_for(seo.id) == "crossbow_ranger", "tavern hire is rare Lv.1 Seo")
	_check(tower.station_elite(seo.id), "hired archer takes the tower")
	var pos := tower.top_position()
	var first := _enemy_near(Vector3(pos.x + 6, 0, pos.z), 500)
	var second := _enemy_near(Vector3(pos.x + 8, 0, pos.z), 500)
	var far := _enemy_near(Vector3(pos.x + 40, 0, pos.z), 500)
	EnemyGrid3D.invalidate()
	tower.set_physics_process(false)
	time._phase = time.Phase.NIGHT
	var text := _tower_text(tower)
	_check(text.contains("해금된 자동 스킬 없음") and text.contains("조준 사격 · 잠김 · Lv.3") and not text.contains("관통 사격"), "Lv.1 panel shows locked archery and basic attack")
	tower._physics_process(0.016)
	_check(tower.last_skill == "" and first.current_hp == 500 - seo.attack_damage and second.current_hp == 500, "Lv.1 fires only a basic shot")
	seo.level = 3
	text = _tower_text(tower)
	tower._physics_process(0.016)
	_check(tower.last_skill == "조준 사격" and text.contains("탑에서 자동 사용 · 조준 사격") and text.contains("관통 화살 · 잠김 · Lv.5"), "Lv.3 panel tracks actual aimed shot while open")
	await create_timer(0.9).timeout
	var before: int = first.current_hp
	_check(before < 500 - seo.attack_damage and second.current_hp == 500, "aimed shot lands on one target")
	seo.level = 5
	text = _tower_text(tower)
	tower._physics_process(0.016)
	_check(tower.last_skill == "관통 화살" and text.contains("탑에서 자동 사용 · 관통 화살") and second.current_hp == 500, "Lv.5 pierce is shown and waits for impact")
	await create_timer(0.9).timeout
	_check(first.current_hp < before and second.current_hp < 500 and far.current_hp == 500, "hired archer pierces only targets in range (%d, %d, %d)" % [first.current_hp, second.current_hp, far.current_hp])
	time._phase = time.Phase.DAY
	tower.set_physics_process(true)
	tower.unstation_elite()
	for enemy in [first, second, far]:
		enemy.queue_free()
	await process_frame


func _test_orbin(tower: WatchTower3D) -> void:
	var time := root.get_node("GameTime")
	var orbin := MercenaryData.new("tower_orbin", "오르빈", MercenaryData.MercClass.ARCHER)
	orbin.set_meta("grade", "legendary")
	orbin.attack_damage = 20
	MercSprite3D.assign_look(orbin.id, "feather_orbin")
	root.get_node("MercenaryRoster").add_mercenary(orbin)
	_check(tower.station_elite(orbin.id), "Orbin can garrison a tower")
	tower.set_physics_process(false)
	var first := _enemy_near(tower.global_position + Vector3.LEFT * 10.0, 500)
	var second := _enemy_near(tower.global_position + Vector3.LEFT * 10.25 + Vector3.BACK * 2.2, 500)
	EnemyGrid3D.invalidate()
	time._phase = time.Phase.NIGHT
	tower._elite_cd = 5.0  # 평타와 기술 피해를 분리
	tower._physics_process(0.016)
	_check(tower._skill_cds.is_empty(), "no legacy rain at level one")
	orbin.level = 3
	tower._physics_process(0.016)
	await create_timer(0.5).timeout
	_check(tower.last_skill == "발치 꿰기" and first.current_hp == 460 and second.current_hp == 500, "heel clears the tower deck and hits only the first foe")
	orbin.level = 5
	# 예측 위치 반경 3 안으로 들어오는 두 적. 시험 적은 자체 이동이 꺼져 있어 위치도 함께 옮긴다.
	first.global_position = tower.global_position + Vector3.LEFT * 10.0
	second.global_position = first.global_position + Vector3.BACK * 2.1
	EnemyGrid3D.invalidate()
	first.velocity = Vector3.RIGHT
	second.velocity = Vector3.RIGHT
	tower._physics_process(0.016)
	for i in 28:
		await physics_frame
		first.global_position += Vector3.RIGHT / 60.0
		second.global_position = first.global_position + Vector3.BACK * 2.1
		EnemyGrid3D.invalidate()
	_check(tower.last_skill == "길잡이 살" and first.current_hp == 446 and second.current_hp == 486, "guide hits both approaching targets once (%s, %d, %d)" % [tower.last_skill, first.current_hp, second.current_hp])
	time._phase = time.Phase.DAY
	tower.unstation_elite()
	for e in [first, second]:
		e.queue_free()
	tower.set_physics_process(true)


func _run() -> void:
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	var res := root.get_node("VillageResources")
	var mercs := root.get_node("MercenaryRoster")
	var main_a: Node = await _boot()

	var towers: Array = WatchTower3D.towers(self)
	_check(towers.size() == 2, "the two west watchtowers can be garrisoned (%d)" % towers.size())
	var a: WatchTower3D = towers[0]
	var b: WatchTower3D = towers[1]
	_check(a.get_node("../").is_in_group("movable_3d"), "watchtower is movable in build mode")

	# ── 일반병: 훈련장 정원 공유, 탑 하나에 한 명 ──
	var cap := SquadCapacity.soldier_cap(self)
	res.add("gold", 400)
	var squads: Node = get_first_node_in_group("squad_roster_3d")
	squads.muster()
	_check(TrainingGround3D.level_of(TrainingGround3D.find(self)) == 1 and cap == 10 and squads.total_soldiers() == cap, "level 1 training ground musters ten soldiers")
	_check(a.add_soldier() and a.soldiers == 1, "a soldier climbs the tower")
	_check(not a.add_soldier() and a.soldiers == WatchTower3D.MAX_SOLDIERS and a.soldier_block_reason().contains("한 명"), "a tower holds only one person")
	_check(a.spare_soldiers() == cap - 1, "tower reserves one training slot (%d)" % a.spare_soldiers())
	squads.muster()
	_check(squads.total_soldiers() == cap - 1, "squads give one soldier to the tower")
	_check(b.add_soldier() and b.soldiers == 1, "a second tower takes another soldier")
	squads.muster()
	_check(squads.total_soldiers() == cap - 2 and WatchTower3D.total_soldiers(self) == 2, "muster fills squads with what the towers leave")
	a.remove_soldier()

	# ── 원거리 정예 ──
	var archer := MercenaryData.new("tower_archer", "궁수 리아", MercenaryData.MercClass.ARCHER)
	MercSprite3D.assign_look(archer.id, "rustcloak_swordsman")
	archer.set_meta("grade", "rare")
	archer.attack_damage = 13
	mercs.add_mercenary(archer)
	var sword := MercenaryData.new("tower_sword", "검사 칼")
	mercs.add_mercenary(sword)
	_check(archer.is_ranged() and not sword.is_ranged(), "archer is ranged, swordsman is not")
	_check(a.eligible_elites().has(archer) and not a.eligible_elites().has(sword), "only archers/mages can climb a tower")
	_check(not a.station_elite("tower_sword") and a.station_block_reason("tower_sword").contains("궁수"), "swordsman refused with a reason")
	_check(b.station_elite("tower_archer") and b.get_elite() == archer and b.soldiers == 0, "stationing an elite sends the tower soldier down")
	_check(not b.add_soldier() and b.soldier_block_reason().contains("정예"), "no soldier on a tower with an elite")
	b.unstation_elite()
	_check(a.station_elite("tower_archer") and a.get_elite() == archer, "archer stationed on the tower")
	_check(not b.eligible_elites().has(archer), "a stationed elite cannot be in two towers")
	_check(RangedSkills3D.skill_for(archer).name == "관통 사격", "rare archer gets the pierce skill")
	_check(ElementSkills3D.slots_for(archer)[0].id == "legacy" and _tower_text(a).contains("탑에서 자동 사용 · 관통 사격"), "legacy archer panel names its grade skill")
	_check(RangedSkills3D.skill_of(MercenaryData.MercClass.ARCHER, "unique").name == "연발 다중 사격" and RangedSkills3D.skill_of(MercenaryData.MercClass.ARCHER, "epic").name == "화살비" and RangedSkills3D.skill_of(MercenaryData.MercClass.MAGE, "unique").name == "서리 감옥", "2026-12-06 grade skills shifted down one step")
	var mage := MercenaryData.new("tower_mage", "마법사 엘", MercenaryData.MercClass.MAGE)
	mage.set_meta("grade", "legendary")
	_check(RangedSkills3D.skill_for(mage).name == "유성우" and RangedSkills3D.skill_for(sword).is_empty(), "grade skills: legendary mage meteor, swordsman none")

	# ── 밤: 탑 위에서 사격 + 스킬 자동 ──
	time._phase = time.Phase.NIGHT
	_check(not a.add_soldier() and a.soldier_block_reason().contains("낮"), "garrison changes are day-only")
	var roster3d: Node = get_first_node_in_group("mercenary_roster_3d")
	archer.set_defense_zone(MercenaryData.DefenseZone.WEST)
	sword.set_defense_zone(MercenaryData.DefenseZone.WEST)
	main_a.get_node("MercenaryHireSync3D")._sync()
	roster3d.spawn_night_actors()
	_check(roster3d.get_actor("tower_archer") == null and roster3d.get_actor("tower_sword") != null, "tower elite does not also spawn on the ground")
	roster3d.despawn_night_actors()
	var top := a.top_position()
	var near := _enemy_near(Vector3(top.x + 6.0, 0, top.z), 500)
	var line := _enemy_near(Vector3(top.x + 8.0, 0, top.z), 500)
	var far := _enemy_near(Vector3(top.x + 40.0, 0, top.z), 500)
	a._physics_process(0.016)
	_check(a.last_skill == "관통 사격", "tower elite auto-casts its skill when enemies are in range")
	_check(near.current_hp < 500 and line.current_hp < 500, "pierce hits enemies in a line (%d, %d)" % [near.current_hp, line.current_hp])
	_check(far.current_hp == 500, "enemies beyond tower range are untouched")
	var before: int = near.current_hp
	a._skill_cds = {"legacy": 5.0}
	a._soldier_cd = 0.0
	a._elite_cd = 0.0
	a._physics_process(0.016)
	_check(near.current_hp < before, "elite shoots between skill cooldowns")
	var hp_after: int = near.current_hp
	a._physics_process(0.5)
	_check(near.current_hp == hp_after, "no skill recast while on cooldown")
	time._phase = time.Phase.DAY
	for e in [near, line, far]:
		e.queue_free()
	await process_frame
	var distant := _enemy_near(Vector3(top.x + 30.0, 0, top.z), 500)
	EnemyGrid3D.invalidate()
	_check(a.fire_elite() == 1 and distant.current_hp < 500, "tower archer shoots an enemy 30 units away")
	distant.queue_free()
	await process_frame
	var seo := _hire_seo()
	_check(seo != null, "hire Seo through the tavern recruitment board")
	if seo != null:
		a.set_physics_process(false)
		await _test_seo(b, seo)
		a.set_physics_process(true)

	# ── 땅 위 원거리 ──
	_check(RangedSkills3D.range_for(MercenaryData.MercClass.ARCHER) > 5.0, "archers shoot from range on the ground")
	var candidates := MercCandidates.today(self)
	_check(candidates.all(func(c): return c.has("merc_class")), "tavern candidates carry a class")
	for day in range(1, 8):
		time._day_number = day
		for c in MercCandidates.today(self):
			if int(c.merc_class) != MercenaryData.MercClass.SWORDSMAN and not c.look in MercCandidates.CLASS_LOOKS[int(c.merc_class)]:
				_check(false, "ranged candidate look matches class (%s)" % c.look)
	time._day_number = 1

	# ── 건설 ──
	res.add("wood", 100)
	res.add("stone", 50)
	var builder: Node = get_first_node_in_group("town_builder_3d")
	_check(builder.begin("watchtower"), "watchtower is in the build tool")
	var spot := FortressLayout3D.spread3(Vector3(-60, 0, 120))
	builder.update_preview(spot)
	var stone: int = res.get_amount("stone")
	_check(builder.click_at(spot) and WatchTower3D.towers(self).size() == 3, "built a new watchtower")
	_check(res.get_amount("stone") == stone - 10, "watchtower costs stone")
	builder.cancel()
	var built: WatchTower3D = WatchTower3D.towers(self)[2]
	built.add_soldier()
	b.add_soldier()

	# ── 저장 ──
	var service: Node = get_first_node_in_group("save_game_3d")
	_check(service.save_slot(SLOT), "saved with garrisons")
	main_a.queue_free()
	await process_frame
	await process_frame
	await _boot()
	service = get_first_node_in_group("save_game_3d")
	service.load_slot_now(SLOT)
	await process_frame
	var loaded: Array = WatchTower3D.towers(self)
	_check(loaded.size() == 3, "built watchtower restored")
	_check(loaded[0].soldiers == 0 and loaded[0].elite_id == "tower_archer", "elite garrison restored (%d, %s)" % [loaded[0].soldiers, loaded[0].elite_id])
	_check(loaded[1].soldiers == 1 and loaded[2].soldiers == 1, "other towers' soldiers restored")
	_check(mercs.get_mercenary("tower_archer").merc_class == MercenaryData.MercClass.ARCHER, "mercenary class saved")
	_check(_tower_text(loaded[0]).contains("탑에서 자동 사용 · 관통 사격"), "loaded tower shows the saved archer's active skill")
	if seo != null:
		var restored: MercenaryData = mercs.get_mercenary(seo.id)
		_check(restored != null and restored.level == 5 and loaded[1].station_elite(restored.id) and _tower_text(loaded[1]).contains("탑에서 자동 사용 · 관통 화살"), "loaded Lv.5 archer keeps her kit after replacing a soldier")
	loaded[0].unstation_elite()
	loaded[1].set_physics_process(false)
	loaded[2].set_physics_process(false)
	await _test_orbin(loaded[0])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveGame3D.slot_path(SLOT)))

	print("WATCH_TOWER checks=%d failures=%d" % [checks, failures])
	print("WATCH_TOWER_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(1 if failures > 0 else 0)
