extends SceneTree

## 잔적이 남은 낮에는 지상에서 싸우는 정예만 탑·원정에서 제외한다.
const SLOT := "test_lingering_assignment"
const A := "field_archer_a"
const B := "field_archer_b"
const C := "new_archer_c"
var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
	print(("PASS: " if ok else "FAIL: ") + label)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _boot() -> Node:
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _frames(35)
	var service := get_first_node_in_group("save_game_3d")
	while not service.is_ready():
		await process_frame
	return service


func _add(id: String) -> void:
	var m := MercenaryData.new(id, id, MercenaryData.MercClass.ARCHER)
	m.set_meta("grade", "rare")
	m.set_defense_zone(MercenaryData.DefenseZone.WEST)
	MercSprite3D.assign_look(id, "crossbow_ranger")
	root.get_node("MercenaryRoster").add_mercenary(m)


func _prepare(ex: Node) -> void:
	root.get_node("ExplorationManager").register_discovered_ruins()
	var dm := root.get_node("DungeonManager")
	if not dm.has_dungeon("ne_ruins"):
		dm.create_dungeon("ne_ruins")
	ex.begin_draft("ne_ruins")
	ex.draft_remove(B)


func _ground_count(id: String) -> int:
	return get_nodes_in_group("mercenaries_3d").filter(func(a): return a.merc_data.id == id and a.alive).size()


func _blocked(tower: WatchTower3D, ex: Node) -> void:
	_check(_ground_count(A) == 1 and _ground_count(B) == 1, "both defenders are on the ground exactly once")
	_check(not tower.eligible_elites().any(func(m): return m.id == A), "field defender excluded from tower candidates")
	_check(not tower.station_elite(A) and tower.elite_id == "", "tower rejects field defender")
	_check(not ex.idle_mercenaries().any(func(m): return m.id == B), "field defender excluded from idle list")
	_check(ex.draft_add(B) != "" and not ex.draft_has(B) and not ex.away_ids().has(B), "expedition rejects field defender")


func _run() -> void:
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	var service := await _boot()
	var ex := root.get_node("DungeonExpedition")
	var tower: WatchTower3D = WatchTower3D.towers(self)[0]
	_add(A)
	_add(B)
	_prepare(ex)
	_check(ex.draft_add(B) == "", "daytime draft accepted before fighting")
	time.advance(time.get_phase_duration() + 0.1)
	await _frames(4)
	time.advance(time.get_phase_duration() + 0.1)
	await _frames(3)
	_check(get_first_node_in_group("first_encounter_spawner_3d").has_lingering(), "daytime battle persists")
	_check(ex.draft_has(B) and ex.depart() == ex.merc_block_reason(B) and not ex.away_ids().has(B), "departure rechecks an older draft")
	ex.draft_remove(B)
	_blocked(tower, ex)
	_add(C)
	_check(tower.station_elite(C) and tower.unstation_elite(), "new reserve can enter and leave tower")
	_check(ex.draft_add(C) == "", "reserve can join expedition")
	ex.draft_remove(C)
	_check(tower.add_soldier() and tower.remove_soldier(), "ordinary soldier changes remain available")
	_check(service.save_slot(SLOT), "save during lingering fight")
	current_scene.queue_free()
	await _frames(2)
	service = await _boot()
	_check(service.load_slot_now(SLOT), "load fight in a fresh world")
	await _frames(3)
	tower = WatchTower3D.towers(self)[0]
	_prepare(ex)
	_blocked(tower, ex)
	var spawner := get_first_node_in_group("first_encounter_spawner_3d")
	for e in spawner.get_enemies().duplicate():
		if e.alive and e.is_in_group("enemies_3d"):
			e.take_damage(99999)
	await _frames(5)
	_check(not spawner.has_lingering() and _ground_count(A) + _ground_count(B) == 0, "defenders released after cleanup")
	_check(tower.station_elite(A) and tower.unstation_elite() and tower.station_elite(A), "normal garrison, removal and reassignment")
	_check(ex.draft_add(A) != "", "tower defender excluded from expedition")
	_check(ex.draft_add(B) == "" and ex.depart() == "" and ex.away_ids().has(B), "normal departure")
	_check(not service.save_slot(SLOT), "save blocked during expedition")
	ex.step(1.0)
	_check(ex.return_home(), "outbound party can turn back")
	ex.step(2.0)
	_check(not ex.away_ids().has(B) and _ground_count(B) == 0, "daytime return releases defender without ground duplicate")
	_check(service.save_slot(SLOT) and service.load_slot_now(SLOT), "save and reload after return")
	await _frames(3)
	_check(WatchTower3D.garrisoned_ids(self).has(A) and not ex.away_ids().has(B), "reload retains only the garrison")
	_prepare(ex)
	_check(ex.draft_add(B) == "" and ex.depart() == "", "depart again before dusk")
	time.advance(time.get_phase_duration() + 0.1)
	await _frames(4)
	_check(ex.away_ids().has(B) and _ground_count(A) + _ground_count(B) == 0, "next night excludes both garrison and late party")
	ex.step(ex.LATE_DELAY + 0.2)
	await _frames(3)
	_check(not ex.away_ids().has(B) and _ground_count(B) == 1 and _ground_count(A) == 0, "late return deploys only the returning defender once")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveGame3D.slot_path(SLOT)))
	print("LINGERING_ASSIGNMENT checks=%d failures=%d" % [checks, failures])
	print("LINGERING_ASSIGNMENT_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
