extends SceneTree

## 감시탑 주둔: 일반병(민가 상한 공유)·원거리 정예·밤 사격·등급 스킬 자동 시전·건설·저장.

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

	# ── 일반병: 민가 상한 공유, 탑 하나에 한 명 ──
	var cap := SquadCapacity.soldier_cap(self)
	res.add("gold", 400)
	var squads: Node = get_first_node_in_group("squad_roster_3d")
	squads.muster()
	_check(squads.total_soldiers() == 12 and cap == 12, "squads muster all 12 house slots (2026-11-17: no leader hire)")
	_check(a.add_soldier() and a.soldiers == 1, "a soldier climbs the tower")
	_check(not a.add_soldier() and a.soldiers == WatchTower3D.MAX_SOLDIERS and a.soldier_block_reason().contains("한 명"), "a tower holds only one person")
	_check(a.spare_soldiers() == 11, "tower soldier uses the shared house cap (%d)" % a.spare_soldiers())
	squads.muster()
	_check(squads.total_soldiers() == 11, "squads give one soldier to the tower")
	_check(b.add_soldier() and b.soldiers == 1, "a second tower takes another soldier")
	squads.muster()
	_check(squads.total_soldiers() == 10, "muster fills squads with what the towers leave")
	b.remove_soldier()
	a.remove_soldier()

	# ── 원거리 정예 ──
	var archer := MercenaryData.new("tower_archer", "궁수 리아", MercenaryData.MercClass.ARCHER)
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
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveGame3D.slot_path(SLOT)))

	print("WATCH_TOWER checks=%d failures=%d" % [checks, failures])
	print("WATCH_TOWER_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(1 if failures > 0 else 0)
