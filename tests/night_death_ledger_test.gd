extends SceneTree

var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
	print(("PASS: " if condition else "FAIL: ") + message)


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _kill(nodes: Array) -> void:
	for node in nodes:
		if is_instance_valid(node):
			node.take_damage(999999)


func _spawn_ally(world: Node, id: String, cls: int, rune: String) -> MercenaryActor3D:
	var ally: MercenaryActor3D = load("res://scenes/mercenary_3d.tscn").instantiate()
	ally.merc_data = MercenaryData.new(id, "Same name", cls)
	if not rune.is_empty():
		ally.merc_data.set_meta("runes", rune)
	world.add_child(ally)
	ally.set_physics_process(false)
	return ally


func _run() -> void:
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	root.get_node("ThreatSystem").set_auto_grow(false)
	var ledger := root.get_node("DeathLedger")
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _frames(30)
	var world := get_first_node_in_group("world3d")
	var spawner := main.find_child("FirstEncounterSpawner3D", true, false)
	spawner.wave_scaling = false
	spawner.count = 4
	_check(ledger.get_all_records().is_empty(), "death ledger starts empty")

	time.advance(time.get_phase_duration() + 0.1)
	await _frames(3)
	var wave: Array = spawner.get_enemies()
	_check(wave.size() == 4 and get_nodes_in_group("ghosts_3d").is_empty(), "night 1 starts with four portal monsters")
	_kill(wave)
	_check(ledger.get_all_records().is_empty(), "portal monsters leave no records when killed")
	var archer := _spawn_ally(world, "fallen_archer", MercenaryData.MercClass.ARCHER, "a")
	var fighter := _spawn_ally(world, "fallen_fighter", MercenaryData.MercClass.SWORDSMAN, "")
	_kill([archer, fighter])
	_kill([archer, fighter])
	var fallen: Array = ledger.get_pending_records()
	var correct_fallen := fallen.all(func(r):
		return r.source_kind == DeathRecord.SourceKind.MERCENARY and r.death_day == 1 and r.death_phase == DeathRecord.DeathPhase.NIGHT and r.eligible_day == 2)
	_check(fallen.size() == 2 and correct_fallen,
		"two fallen allies with the same name each leave one pending record for the next night")
	_check(get_nodes_in_group("ghosts_3d").is_empty(), "the fallen do not return during the night they died")
	await _frames(2)
	time.advance(time.get_phase_duration() + 0.1)
	await _frames(2)

	var hero := MercenaryData.new("ledger_delver", "Delver", MercenaryData.MercClass.SWORDSMAN)
	hero.max_hp = 5000
	hero.attack_damage = 500
	root.get_node("MercenaryRoster").add_mercenary(hero)
	root.get_node("DungeonManager").create_dungeon("ne_ruins")
	var ex := root.get_node("DungeonExpedition")
	ex.set_auto_explore(false)
	ex.set_process(false)
	ex.begin_draft("ne_ruins")
	ex.draft_add(hero.id)
	var departure: String = ex.depart()
	_check(departure.is_empty(), "the expedition departs during day 2")
	ex.step(20.5)
	var choices: Array = ex.choices()
	if choices.is_empty() or not ex.enter_node(choices[0]) or ex.battle == null:
		_check(false, "the expedition enters its real first combat node")
		_finish()
		return
	_check(ledger.get_all_records().size() == 2, "the battle duration preview leaves no death records")
	for i in 60:
		if ex.state != ex.State.IN_NODE:
			break
		ex.step(0.5)
	var dungeon_records: Array = ledger.get_pending_records().filter(func(r): return r.source_kind == DeathRecord.SourceKind.ENEMY)
	var correct_dungeon_records := dungeon_records.all(func(r):
		return r.death_day == 2 and r.death_phase == DeathRecord.DeathPhase.DAY and r.source_uid.begins_with("dungeon:ne_ruins:") and r.max_hp > 0 and r.attack_damage > 0)
	_check(dungeon_records.size() == 2 and correct_dungeon_records,
		"each slain dungeon monster leaves a separate pending record with its combat stats")
	_check(ex.return_home(), "the expedition can head home after the fight")
	ex.step(21.0)
	var save := get_first_node_in_group("save_game_3d")
	_check(save != null, "the main world has a save service")
	if save != null:
		var snapshot: Dictionary = save.capture()
		var stored: Dictionary = JSON.to_native(JSON.parse_string(JSON.stringify(JSON.from_native(snapshot.ledger))))
		save._apply_ledger(stored)
		_check(ledger.get_pending_records().size() == 4 and ledger.get_pending_records().any(func(r): return r.get_metadata().get("runes") == "a"),
			"the existing save format restores pending records, including runes")

	time.advance(time.get_phase_duration() + 0.1)
	await _frames(3)
	var ghosts := get_nodes_in_group("ghosts_3d")
	_check(ghosts.size() == 3 and spawner.get_enemies().size() == 1,
		"night 2 returns both allies and one dungeon monster, each replacing a regular wave slot")
	var active: Array = ledger.get_active_records()
	var active_sources := ghosts.map(func(g): return g.source_uid)
	_check(active.size() == 3 and "fallen_archer" in active_sources and "fallen_fighter" in active_sources,
		"both ally identities and one capped monster record become active")
	var archer_ghost: Node = null
	for ghost in ghosts:
		if ghost.source_uid == "fallen_archer":
			archer_ghost = ghost
			break
	_check(archer_ghost != null and archer_ghost.merc_look != "" and archer_ghost.role == MonsterRoles3D.Role.RANGED
		and archer_ghost.rune_fx == {"a": 1.0}
		and is_equal_approx(archer_ghost.attack_interval, archer_ghost.get_source_record().attack_interval)
		and is_equal_approx(archer_ghost.move_speed, archer_ghost.get_source_record().move_speed * WorldCoords3D.PX_TO_UNIT),
		"the archer ghost keeps its look, ranged attack, and wind rune")
	_kill(ghosts)
	_kill(spawner.get_enemies())
	_check(ledger.get_all_records().size() == 4 and ledger.get_resolved_records().size() == 3
		and ledger.get_resolved_records().all(func(r): return r.resolved_day == 2),
		"killing ghosts resolves the source records without creating any new entries")
	_check(root.get_node("VillageResources").get_amount("rune_a") == 1, "the slain archer ghost returns its rune")
	await _frames(2)

	time.advance(time.get_phase_duration() + 0.1)
	await _frames(2)
	time.advance(time.get_phase_duration() + 0.1)
	await _frames(3)
	ghosts = get_nodes_in_group("ghosts_3d")
	_check(ghosts.size() == 1 and ghosts.all(func(g): return g.source_uid not in active_sources and g.get_source_record().source_kind == DeathRecord.SourceKind.ENEMY),
		"night 3 returns only the remaining dungeon monster, never a resolved ghost")
	var records: Array = ledger.get_all_records()
	var source_ids := records.map(func(r): return r.source_uid)
	var record_ids := records.map(func(r): return r.record_id)
	_check(records.size() == 4 and source_ids.all(func(id): return source_ids.count(id) == 1)
		and record_ids.all(func(id): return record_ids.count(id) == 1), "all source and record IDs are distinct")
	_finish()


func _finish() -> void:
	print("NIGHT_LEDGER_ASSERTIONS=%d/%d" % [checks - failures, checks])
	print("NIGHT_LEDGER_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
