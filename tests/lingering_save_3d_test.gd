extends SceneTree

## 남은 적 저장/불러오기(2026-11-24 "남은 적은 아침에도 남는다"의 저장 누락 보완).
## 밤 1이 끝난 아침: 맵 위 적 + 포탈 안 대기 적을 저장 → 새 월드에 불러오기 → 같은 적·체력·위치·역할, 용병 출전·성문 닫힘.
## 다시 불러와도 두 배가 되지 않고, 낮에 다 잡으면 해산, 다음 밤에 대기 적이 한 번만 나온다. 옛 저장(키 없음)은 적 없음.

const SLOT := "test_lingering"
const SLOT_OLD := "test_lingering_old"

var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
	print(("PASS: " if ok else "FAIL: ") + label)


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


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


func _in(main: Node, group: String) -> Array:
	return get_nodes_in_group(group).filter(func(n): return is_instance_valid(n) and not n.is_queued_for_deletion() and main.is_ancestor_of(n))


func _closed_gates(main: Node) -> int:
	return _in(main, "gates_3d").filter(func(g): return g.has_method("is_closed") and g.is_closed()).size()


func _town_gate(main: Node, dir: String) -> Node:
	for g in _in(main, "gates_3d"):
		if g.get("passage_size") != null and g.get_direction() == dir:
			return g
	return null


func _sig(e: Node) -> Dictionary:
	return {"hp": e.current_hp, "max": e.max_hp, "look": e.sprite_look, "role": e.role, "tier": str(e.get_meta("tier", "")),
		"dmg": e.attack_damage, "climb": e.can_climb, "pos": Vector2(e.global_position.x, e.global_position.z)}


func _same(a: Dictionary, b: Dictionary) -> bool:
	return a.hp == b.hp and a.max == b.max and a.look == b.look and a.role == b.role and a.tier == b.tier \
		and a.dmg == b.dmg and a.climb == b.climb and (a.pos as Vector2).distance_to(b.pos) < 0.5


func _run() -> void:
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	var waves := root.get_node("WaveManager")

	# ── 월드 A: 밤 1 → 아침(적이 남음) ──
	var main_a: Node = await _boot()
	var spawner: Node = main_a.find_child("FirstEncounterSpawner3D", true, false)
	spawner.force_wave_scaling = true
	var elite := MercenaryData.new("ls_sword", "검사 칼")
	elite.set_defense_zone(MercenaryData.DefenseZone.WEST)
	root.get_node("MercenaryRoster").add_mercenary(elite)
	main_a.get_node("MercenaryHireSync3D")._sync()
	time.advance(time.get_phase_duration() + 0.1)
	await _frames(5)
	time.advance(time.get_phase_duration() + 0.1)
	await _frames(3)
	# 2026-12-27: 이 싸움에서 쓰러진 병사는 불러와도 되살아나지 않는다(다음 재편성 때 채운다).
	var squads: SquadRoster3D = get_first_node_in_group("squad_roster_3d")
	for a in squads.soldier_actors().slice(0, 4):
		a.take_damage(999999)
	await _frames(2)
	var alive_a := squads.total_soldiers()
	_check(alive_a > 0 and alive_a < squads.available_soldiers(), "squads are short of soldiers before saving (%d)" % alive_a)
	var field: Array = spawner.get_enemies().filter(func(e): return e.alive and e.is_in_group("enemies_3d"))
	var carried: int = spawner._carry_hold.size()
	_check(time.get_phase() == time.Phase.DAY and field.size() > 0 and carried > 0, "day 2 has enemies on the map (%d) and waiting in the portal (%d)" % [field.size(), carried])
	var hurt: Node = field[0]
	hurt.take_damage(7)
	var hurt_id: String = hurt.enemy_id
	var expect := {}
	for e in field + spawner._carry_hold:
		expect[e.enemy_id] = _sig(e)
	var climbers_a: int = (field + spawner._carry_hold).filter(func(e): return e.can_climb).size()
	var wave_a: Dictionary = waves.to_snapshot()
	# 낮에 플레이어가 습격 때문에 닫힌 동문을 연다 → 불러와도 열려 있어야 한다.
	var east_a: Node = _town_gate(main_a, "east")
	_check(east_a != null and east_a.is_closed(), "raid closed the east gate")
	east_a.set_open(true)
	var closed_a: int = _closed_gates(main_a)
	# 출전 중 다친 용병 체력.
	var deployed: Array = get_first_node_in_group("mercenary_roster_3d")._actors.values().filter(func(a): return is_instance_valid(a) and a.alive)
	_check(not deployed.is_empty(), "an elite merc is deployed in the day fight (%d)" % deployed.size())
	var hurt_merc_id: String = deployed[0].merc_data.id if not deployed.is_empty() else ""
	if not deployed.is_empty():
		deployed[0].current_hp = maxi(1, int(deployed[0].merc_data.max_hp) - 11)
	var hurt_merc_hp: int = deployed[0].current_hp if not deployed.is_empty() else -1
	var service: Node = get_first_node_in_group("save_game_3d")
	_check(service.save_slot(SLOT), "saving with lingering enemies works")
	var saved: Dictionary = SaveGame3D.read_slot(SLOT)
	_check(saved.has("enemies") and (saved.enemies.field as Array).size() == field.size() and (saved.enemies.carried as Array).size() == carried, "save holds field and carried enemies")

	# ── 월드 B: 새로 띄워 불러오기 ──
	main_a.queue_free()
	await process_frame
	await process_frame
	waves.from_snapshot({"wave_index": 9, "nights_until_wave": 3})
	var main_b: Node = await _boot()
	spawner = main_b.find_child("FirstEncounterSpawner3D", true, false)
	service = get_first_node_in_group("save_game_3d")
	_check(service.load_slot_now(SLOT), "slot loads into a fresh world")
	await _frames(2)
	_check(waves.to_snapshot().wave_index == wave_a.wave_index and waves.to_snapshot().nights_until_wave == wave_a.nights_until_wave, "wave state restored")
	_check(spawner.lingering_count() == field.size(), "enemies on the map restored (%d / %d)" % [spawner.lingering_count(), field.size()])
	_check(spawner._carry_hold.size() == carried, "waiting enemies restored (%d / %d)" % [spawner._carry_hold.size(), carried])
	_check(spawner._carry_hold.all(func(e): return not e.visible and not e.is_in_group("enemies_3d") and e.collision_layer == 0), "waiting enemies stay hidden in the portal")
	var mismatch := []
	for e in spawner.get_enemies():
		if not expect.has(e.enemy_id) or not _same(_sig(e), expect[e.enemy_id]):
			mismatch.append(e.enemy_id)
	_check(mismatch.is_empty() and spawner.get_enemies().size() == expect.size(), "hp/position/look/role/tier/damage/climber match (%d mismatched)" % mismatch.size())
	var hurt_b: Array = spawner.get_enemies().filter(func(e): return e.enemy_id == hurt_id)
	_check(hurt_b.size() == 1 and hurt_b[0].current_hp < hurt_b[0].max_hp, "damaged enemy keeps its damage")
	_check(spawner.get_enemies().filter(func(e): return e.can_climb).size() == climbers_a, "wall climbers kept (%d)" % climbers_a)
	_check(spawner.has_lingering(), "restored world reports lingering enemies")
	_check(_in(main_b, "mercenaries_3d").size() > 0, "defenders deploy while enemies remain (%d)" % _in(main_b, "mercenaries_3d").size())
	_check(_closed_gates(main_b) == closed_a and closed_a > 0, "raid-closed gates stay closed (%d / %d)" % [_closed_gates(main_b), closed_a])
	_check(_town_gate(main_b, "east").is_open(), "the gate the player opened during the day stays open")
	var merc_b: Array = get_first_node_in_group("mercenary_roster_3d")._actors.values().filter(func(a): return is_instance_valid(a) and a.merc_data.id == hurt_merc_id)
	_check(merc_b.size() == 1 and int(merc_b[0].current_hp) == hurt_merc_hp, "deployed merc keeps its battle damage (%s / %d)" % [str(merc_b.map(func(a): return a.current_hp)), hurt_merc_hp])

	squads = get_first_node_in_group("squad_roster_3d")
	_check(squads.total_soldiers() == alive_a and squads.soldier_actors().size() == alive_a, "fallen soldiers stay fallen after loading (%d, %d on the field / %d)" % [squads.total_soldiers(), squads.soldier_actors().size(), alive_a])

	# 같은 저장을 다시 불러와도 두 배가 되지 않는다.
	_check(service.load_slot_now(SLOT), "reloading the same slot works")
	await _frames(3)
	_check(spawner.lingering_count() == field.size() and spawner._carry_hold.size() == carried, "reload does not duplicate enemies (%d + %d)" % [spawner.lingering_count(), spawner._carry_hold.size()])
	_check(_in(main_b, "enemies_3d").size() == field.size(), "no stray enemies left in the world (%d)" % _in(main_b, "enemies_3d").size())

	# 낮에 남은 적을 모두 잡으면 해산·성문 열림, 대기 적은 그대로.
	for e in spawner.get_enemies():
		if e.alive and e.is_in_group("enemies_3d"):
			e.take_damage(99999)
	await _frames(5)
	_check(not spawner.has_lingering(), "no lingering enemies after the day fight")
	_check(_in(main_b, "mercenaries_3d").size() == 0, "defenders go home once the last enemy dies")
	_check(spawner._closed_gates.filter(func(g): return is_instance_valid(g) and g.is_closed()).is_empty(), "gates closed for the raid reopen")
	_check(spawner._carry_hold.size() == carried, "waiting enemies still wait")
	_check(_closed_gates(main_b) == 0, "every town gate is open after the day fight")

	# 적이 없는 낮(대기 적만): 플레이어가 닫은 북문은 저장·불러오기 뒤에도 닫혀 있다.
	_town_gate(main_b, "north").set_open(false)
	_check(service.save_slot(SLOT), "saving a quiet day works")
	_check(service.load_slot_now(SLOT), "quiet day reloads")
	await _frames(3)
	_check(_town_gate(main_b, "north").is_closed() and _closed_gates(main_b) == 1, "player-closed north gate stays closed, others open")
	_check(not spawner.has_lingering() and spawner._carry_hold.size() == carried and _in(main_b, "mercenaries_3d").size() == 0, "waiting-only save: no deployment, waiting enemies kept")
	_town_gate(main_b, "north").set_open(true)

	# 다음 밤: 대기 적이 한 번만 나온다.
	time.advance(time.get_phase_duration() + 0.1)
	await _frames(5)
	var ids := {}
	var dup := 0
	for e in spawner.get_enemies():
		if e.alive:
			dup += 1 if ids.has(e.enemy_id) else 0
			ids[e.enemy_id] = true
	_check(spawner._carry_hold.is_empty() and spawner.lingering_count() >= carried, "next night releases the waiting enemies (%d out)" % spawner.lingering_count())
	_check(dup == 0, "no duplicate enemy ids after the night starts")

	# ── 옛 저장(enemies 키 없음): 적 없이 시작, 남아 있던 적은 지운다 ──
	time.advance(time.get_phase_duration() + 0.1)
	await _frames(3)
	var old := saved.duplicate(true)
	old.erase("enemies")
	var f := FileAccess.open(SaveGame3D.slot_path(SLOT_OLD), FileAccess.WRITE)
	f.store_string(JSON.stringify(JSON.from_native(old)))
	f.close()
	_check(service.load_slot_now(SLOT_OLD), "old save without enemies loads")
	await _frames(3)
	_check(spawner.get_enemies().is_empty() and spawner._carry_hold.is_empty() and not spawner.has_lingering(), "old save starts with no enemies")
	_check(_in(main_b, "enemies_3d").size() == 0, "no enemies in the world after loading the old save")

	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveGame3D.slot_path(SLOT)))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveGame3D.slot_path(SLOT_OLD)))
	print("LINGERING_SAVE checks=%d failures=%d" % [checks, failures])
	quit(1 if failures > 0 else 0)
