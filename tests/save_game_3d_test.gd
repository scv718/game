extends SceneTree

## 저장/불러오기 왕복: 진행을 만들고 저장 → 월드를 버리고 새로 띄운 뒤 불러오기 → 같은 상태인지 확인.

const SLOT := "test_roundtrip"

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


func _keep() -> Node:
	for core in get_nodes_in_group("core_buildings_3d"):
		if core.get_core_type() == "keep":
			return core
	return null


func _run() -> void:
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	var res := root.get_node("VillageResources")
	var mercs := root.get_node("MercenaryRoster")
	var workers := root.get_node("WorkerRoster")
	var ledger := root.get_node("DeathLedger")
	var dungeons := root.get_node("DungeonManager")
	var inn := root.get_node("InnCapacity")

	var main_a: Node = await _boot()
	var service: Node = get_first_node_in_group("save_game_3d")
	_check(service != null and service.is_ready(), "save service ready in the 3D game")
	var world: Node = get_first_node_in_group("world3d")

	# ── 진행 만들기 ──
	time._day_number = 4
	time._elapsed = 30.0
	res.add("wood", 500)
	res.add("stone", 200)
	res.add("gold", 200)
	inn.upgrade()
	var elite := MercenaryData.new("save_elite", "검사 레온")
	elite.max_hp = 165
	elite.set_meta("grade", "unique")
	elite.set_defense_zone(MercenaryData.DefenseZone.NORTH)
	mercs.add_mercenary(elite)
	res.add("rune_f", 1)
	res.add("rune_w", 1)
	res.add("rune_a", 2)
	Runes3D.equip(self, elite, "f", false)
	Runes3D.equip(self, elite, "w", false)
	var fallen := MercenaryData.new("save_fallen", "창병 오드")
	mercs.add_mercenary(fallen)
	fallen.alive = false
	ledger.record_death({"source_uid": "save_fallen", "category": "MERCENARY", "display_name": "창병 오드"})
	MercSprite3D.assign_look("save_elite", "iron_vanguard")
	var look: String = MercSprite3D.look_for("save_elite")

	var yard: Node3D = (load("res://scenes/lumberyard_3d.tscn") as PackedScene).instantiate()
	world.add_child(yard)
	yard.global_position = Vector3(-30, 0, 40)
	var lumberjack := WorkerData.new("save_worker", "벌목꾼 한", WorkerData.Job.LUMBERJACK)
	workers.add_worker(lumberjack)
	_check(workers.assign(lumberjack, yard), "worker assigned to a built lumberyard")
	var fill: Node = world.find_child("TownFill3D", true, false)
	var house: Node3D = fill.build_house_at("stonehouse", Vector3(10, 0, 60), 0.5)
	var wall := TownWall3D.make_segment(TownBuilder3D.WALL_STYLE, FortressLayout3D.BUILDING_SCALE, TownBuilder3D.WALL_LENGTH)
	world.find_child("TownWall3D", true, false).add_child(wall)
	wall.global_transform = Transform3D(Basis(Vector3.UP, 1.2), Vector3(-20, 0, -30))
	var ground: Node = world.find_child("GroundTiles3D", true, false)
	ground.add_road(Vector2(0, 50), Vector2(20, 50), 2.1, true)
	var keep: Node3D = _keep()
	res.add("wood", 100)
	CoreUpgrades.upgrade(keep)
	keep.current_hp = 333
	keep.global_position += Vector3(0, 0, 6)
	var keep_xf := keep.global_transform
	var houses: Array = get_nodes_in_group("houses_3d")
	var broken: Node3D = houses[0]
	SiegeTarget3D.damage(broken, 9999)
	var broken_pos := broken.global_position
	dungeons.create_dungeon("ne_ruins")
	var prep_mgr := root.get_node("DungeonPreparationManager")
	prep_mgr.create_preparation("ne_ruins")
	prep_mgr.add_member("ne_ruins", "save_elite")
	var squads: Node = get_first_node_in_group("squad_roster_3d")
	squads.muster()   # 2026-11-17: 부대장 고용 없음, 민가 일반병이 부대로 모인다
	squads.set_zone(squads.squads[0].id, MercenaryData.DefenseZone.NORTH)
	root.get_node("ThreatSystem").from_snapshot({"current": 42.0})

	var night: Node = load("res://scripts/night_prep_3d.gd").service(self)
	night._roll()   # 위에서 날짜를 신호 없이 4일로 바꿨으니 아침이 온 것으로 친다
	_check(night.choose("trap") and get_first_node_in_group("village_services").take_sale(120), "traps laid and 120 gold sold today")

	var expect := {
		"gold": res.get_amount("gold"), "wood": res.get_amount("wood"), "stone": res.get_amount("stone"),
		"inn": inn.get_level(), "mercs": mercs.get_count(), "houses": get_nodes_in_group("houses_3d").size(),
		"segments": get_nodes_in_group("town_wall_segments_3d").size(), "roads": ground.get_road_count(),
		"records": ledger.get_all_records().size(), "squad_soldiers": squads.squads[0].soldiers,
	}

	_check(service.save_slot(SLOT), "saving during the day works")
	_check(SaveGame3D.has_slot(SLOT) and SaveGame3D.slot_info(SLOT).day == 4, "slot file written with day 4")
	time._phase = time.Phase.NIGHT
	_check(not service.save_slot(SLOT) and service.last_error.contains("낮"), "saving at night is refused")
	time._phase = time.Phase.DAY

	# ── 진행을 더럽힌 뒤 월드를 버리고 새로 띄운다 ──
	res.spend("gold", res.get_amount("gold"))
	mercs.add_mercenary(MercenaryData.new("save_extra", "추가 용병"))
	time._day_number = 9
	main_a.queue_free()
	await process_frame
	await process_frame
	var main_b: Node = await _boot()
	service = get_first_node_in_group("save_game_3d")
	_check(service.load_slot_now(SLOT), "slot loads into a fresh world")
	for i in 10:
		await process_frame
	world = get_first_node_in_group("world3d")

	_check(time.get_day_number() == 4 and time.get_phase() == time.Phase.DAY, "day restored")
	_check(res.get_amount("gold") == expect.gold and res.get_amount("wood") == expect.wood and res.get_amount("stone") == expect.stone, "resources restored")
	night = load("res://scripts/night_prep_3d.gd").service(self)
	_check(night.current_pick() == "trap" and night._field.traps_left() > 0 and get_first_node_in_group("village_services").market_left() == get_first_node_in_group("village_services").market_total() - 120, "tonight's traps and today's market money restored in a fresh world")
	_check(inn.get_level() == expect.inn, "inn level restored")
	_check(mercs.get_count() == expect.mercs and mercs.get_mercenary("save_extra") == null, "mercenary roster replaced by the save")
	var elite_b: MercenaryData = mercs.get_mercenary("save_elite")
	_check(elite_b != null and elite_b.max_hp == 165 and elite_b.get_meta("grade", "") == "unique" and elite_b.defense_zone == MercenaryData.DefenseZone.NORTH, "elite stats, grade and zone restored")
	_check(Runes3D.equipped(elite_b) == ["f", "w"] and Runes3D.stock(self).get("a", 0) == 2, "equipped runes and stock restored")
	_check(Runes3D.equipped(mercs.get_mercenary("save_fallen")).is_empty(), "a mercenary saved without rune metadata loads without runes")
	_check(mercs.get_mercenary("save_fallen") != null and not mercs.get_mercenary("save_fallen").alive, "dead mercenary stays dead")
	_check(MercSprite3D.look_for("save_elite") == look, "mercenary look restored")
	var roster3d: Node = get_first_node_in_group("mercenary_roster_3d")
	_check(roster3d.get_mercenary("save_elite") == elite_b, "3D roster shares the loaded data")
	_check(ledger.get_all_records().size() == expect.records, "death ledger restored (ghost return kept)")
	_check(get_nodes_in_group("houses_3d").size() == expect.houses, "player-built house rebuilt")
	_check(get_nodes_in_group("town_wall_segments_3d").size() == expect.segments, "player-built wall segment rebuilt")
	var ground_b: Node = world.find_child("GroundTiles3D", true, false)
	_check(ground_b.get_road_count() == expect.roads, "player roads restored")
	# 2026-11-15: 맵의 벌목장 작업장(work_site)은 지은 건물이 아니므로 뺀다
	var yards: Array = get_nodes_in_group("lumberyards_3d").filter(func(y): return not y.has_meta("work_site"))
	_check(yards.size() == 1 and yards[0].global_position.distance_to(Vector3(-30, 0, 40)) < 0.01, "built lumberyard restored in place")
	var worker_b: WorkerData = workers.get_worker("save_worker")
	_check(worker_b != null and worker_b.get_workplace() == yards[0], "worker re-assigned to the rebuilt lumberyard")
	var keep_b: Node3D = _keep()
	_check(keep_b.global_transform.origin.distance_to(keep_xf.origin) < 0.01, "moved castle stays where it was moved")
	_check(CoreUpgrades.level_of(keep_b) == 2 and keep_b.current_hp == 333 and keep_b.max_hp == 600, "castle level and damage restored (%d/%d)" % [keep_b.current_hp, keep_b.max_hp])
	var broken_b: Node3D = null
	for h in get_nodes_in_group("houses_3d"):
		if h.global_position.distance_to(broken_pos) < 0.01:
			broken_b = h
	_check(broken_b != null and SiegeTarget3D.is_destroyed(broken_b), "destroyed house stays destroyed")
	_check(dungeons.get_dungeon("ne_ruins") != null and prep_mgr.get_preparation("ne_ruins").has_member("save_elite"), "dungeon and expedition party restored")
	var squads_b: Node = get_first_node_in_group("squad_roster_3d")
	_check(not squads_b.squads.is_empty() and squads_b.squads[0].zone == MercenaryData.DefenseZone.NORTH, "squad restored with its zone")
	_check(int(root.get_node("ThreatSystem").to_snapshot().current) == 42, "threat restored")

	# ── 다시 띄울 때 읽는 경로(불러오기 → 재시작): pending 파일이 있으면 새 월드가 스스로 불러온다 ──
	var pending := FileAccess.open(SaveGame3D.PENDING_PATH, FileAccess.WRITE)
	pending.store_string(SLOT)
	pending.close()
	time._day_number = 11
	res.spend("gold", res.get_amount("gold"))
	main_b.queue_free()
	await process_frame
	await process_frame
	await _boot()
	for i in 5:
		await process_frame
	_check(time.get_day_number() == 4 and res.get_amount("gold") == expect.gold, "pending load applied automatically on startup (day %d, gold %d/%d)" % [time.get_day_number(), res.get_amount("gold"), expect.gold])
	_check(not SaveGame3D.has_pending_load(), "pending load consumed once")

	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveGame3D.slot_path(SLOT)))
	print("SAVE_GAME checks=%d failures=%d" % [checks, failures])
	print("SAVE_GAME_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(1 if failures > 0 else 0)
