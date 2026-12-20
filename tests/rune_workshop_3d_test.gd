extends SceneTree

## 2026-11-18 룬 시스템: 상반 룬 반응(불+물=수증기, 바람+대지=모래폭풍), 장착 반응 → 도감, 룬 공방(새기기·합성·상위 합성),
## 슬롯(정예 2/3, 부대장 1), 전투 효과(화상·둔화·바람·대지·안개), 오오라, 부대장 룬이 부대원에게 절반, 망령이 룬을 가져오고 떨군다, 저장.

var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
	print(("PASS: " if condition else "FAIL: ") + message)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _merc(id: String, cls: int, grade: String) -> MercenaryData:
	var m := MercenaryData.new(id, "룬 " + id, cls)
	m.set_meta("grade", grade)
	m.max_hp = 300
	m.attack_damage = 40
	return m


func _btn(hud: Node, name: String) -> Button:
	return hud.context.find_child(name, true, false) as Button


func _foe(world: Node, pos: Vector3, hp := 5000) -> EnemyActor3D:
	var e: EnemyActor3D = load("res://scenes/enemy_3d.tscn").instantiate()
	e.setup("rune_foe_%d" % randi(), "허수아비 적", "west")
	e.records_death = false
	e.max_hp = hp
	world.add_child(e)
	e.global_position = pos
	e.current_hp = hp
	e.set_physics_process(false)
	return e


const SLOT := "test_rune_workshop_v2"


func _run() -> void:
	root.get_node("GameTime").set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _frames(50)
	var res := root.get_node("VillageResources")
	var roster := root.get_node("MercenaryRoster")
	var smith := Runes3D.find_smith(self)
	smith.set_meta("upgrade_level", 3)
	var m := _merc("rune_chef", MercenaryData.MercClass.ARCHER, "legendary")
	MercSprite3D.assign_look(m.id, "crossbow_ranger")
	m.level = 5
	roster.add_mercenary(m)
	for id in ["gold", "stone", "runebloom", "arcane_dust", "mana_crystal"]:
		res.add(id, 5000 if id == "gold" else 100)
	for id in Runes3D.BASE:
		res.add(Runes3D.res_key(id), 30)
	_check(Runes3D.DEFS.size() == 17 and Runes3D.UPPER.size() == 15 and Runes3D.REACTIONS.size() == 6, "17 types / 21 recipes")
	_check(Runes3D.resolve(["earth", "fire", "wind", "water"]).active == ["steam", "sandstorm"], "four-slot priority")
	_check(Runes3D.effects_for(["fire", "fire"]).fire == 2.0 and Runes3D.effects_for(["steam", "sandstorm"]).size() == 2, "duplicates add strength, advanced fusion never automatic")
	var pairs := {}
	for rx in Runes3D.REACTIONS + Runes3D.UPPER:
		_check(Runes3D.combination(rx[0], rx[1]) == rx[2] and Runes3D.combination(rx[1], rx[0]) == rx[2], "both orders %s" % [rx])
		pairs[rx[0] + rx[1]] = true
		if rx in Runes3D.REACTIONS:
			_check(Runes3D.preview(self, [rx[0]], rx[1]).contains("새 반응"), "hidden before discovery")
			Runes3D.equip(self, m, rx[0], false)
			var result := Runes3D.equip(self, m, rx[1], false)
			_check(result.get("discovered") == rx[2] and Runes3D.preview(self, [rx[0]], rx[1]).contains(Runes3D.name_of(rx[2])), "discover and preview " + rx[2])
			Runes3D.unequip(self, m, 1)
			Runes3D.unequip(self, m, 0)
			_check(Runes3D.fuse(self, rx[2], [rx[1], rx[0]]), "craft " + rx[2])
			res.add(Runes3D.res_key(rx[2]), 12)
	_check(pairs.size() == 21, "unique combinations")
	var upper := {}
	var i := 0
	for rx in Runes3D.UPPER:
		var key := "test_fuse_" + str(i)
		i += 1
		var before: Dictionary = res._amounts.duplicate()
		var expect := before.duplicate()
		var recipe := [rx[1], rx[0]]
		var cost := Runes3D.price(rx[2]).duplicate()
		cost[Runes3D.res_key(rx[0])] = 1
		cost[Runes3D.res_key(rx[1])] = 1
		for id in cost:
			expect[id] -= cost[id]
		for id in ["rune_" + rx[2], "rune_known_" + rx[2]]:
			expect[id] = int(expect.get(id, 0)) + 1
		var ok := Runes3D.fuse(self, rx[2], recipe, key)
		_check(ok and res._amounts == expect, "only selected recipe spent %s" % [rx])
		Runes3D.fuse(self, rx[2], recipe, key)
		_check(res._amounts == expect, "same transaction retried without doubling")
		_check(Runes3D.equip(self, m, rx[2], false).ok and Runes3D.active(self, m) == [rx[2]], "equip " + rx[2])
		Runes3D.unequip(self, m, 0)
		upper[rx[2]] = true
	_check(upper.size() == 7, "seven upper runes crafted")
	var snapshot: Dictionary = res._amounts.duplicate()
	_check(not Runes3D.fuse(self, "tempest", ["lava", "mud"]) and res._amounts == snapshot, "invalid pair changes nothing")
	res.set_capacity("rune_tempest", res.get_amount("rune_tempest"))
	_check(not Runes3D.fuse(self, "tempest") and res._amounts == snapshot, "full output stock rolls back all costs")
	res.set_capacity("rune_tempest", -1)
	var shop: Node = load("res://scripts/shop_interior_ui.gd").open_in(self, "svc_runesmith")
	shop.use_station()
	await _frames(2)
	var button: Button = shop.find_child("Fuse_haze_firestorm_squall", true, false)
	var steam: int = res.get_amount("rune_steam")
	var haze: int = res.get_amount("rune_haze")
	var gold: int = res.get_amount("gold")
	if button:
		button.pressed.emit()
	_check(button != null and res.get_amount("rune_haze") == haze + 1 and res.get_amount("rune_steam") == steam and res.get_amount("gold") == gold - 90, "altar selects alternative three-element formula")
	if is_instance_valid(button):
		button.pressed.emit()
	_check(res.get_amount("rune_haze") == haze + 1 and res.get_amount("gold") == gold - 90, "stale recipe button does not spend twice")
	shop.close()
	await _frames(2)
	var tower: WatchTower3D = WatchTower3D.towers(self)[0]
	Runes3D.equip(self, m, "sandstorm", false)
	_check(tower.station_elite(m.id), "tower station")
	tower.set_physics_process(false)
	var world := get_first_node_in_group("world3d")
	var pos := tower.top_position()
	var foes := []
	for j in 3:
		foes.append(_foe(world, Vector3(pos.x + 3 + j, 0, pos.z)))
	EnemyGrid3D.invalidate()
	_check(tower.fire_elite() == 1 and foes[1].current_hp == 4986, "tower basic splash 35 percent")
	var skill := ElementSkills3D.try_cast(m, {}, pos, 100, 24, world, null, null, tower)
	await create_timer(1.0).timeout
	_check(skill == "관통 화살" and Runes3D.Combat.state(tower).get("actions", 0) == 2 and foes[2].current_hp < 4986, "tower cast with one additional proc " + skill)
	tower.unstation_elite()
	for foe in foes:
		foe.queue_free()
	Runes3D.equip(self, m, "steam", false)
	Runes3D.equip(self, m, "tempest", false)
	var squads := get_first_node_in_group("squad_roster_3d")
	squads.muster()
	var sid: String = squads.squads[0].id
	_check(squads.assign_elite(sid, m.id) and Runes3D.active(self, m) == ["sandstorm"], "first rune active when promoted")
	_check(Runes3D.select_leader(self, m, 2) and Runes3D.active(self, m) == ["tempest"], "choose one active rune")
	squads.clear_elite(sid)
	_check(Runes3D.active(self, m) == ["sandstorm", "steam", "tempest"], "demotion restores all three")
	squads.assign_elite(sid, m.id)
	var service := get_first_node_in_group("save_game_3d")
	_check(service.save_slot(SLOT), "save three legacy rune ids with active choice")
	_check(service.load_slot_now(SLOT), "reload")
	await _frames(4)
	m = roster.get_mercenary("rune_chef")
	_check(Runes3D.active(self, m) == ["tempest"] and Runes3D.equipped(m).size() == 3 and Runes3D.is_known(self, "haze") and res.get_amount("rune_haze") == haze + 1, "leader selection, codex and stock persisted")
	var actor: MercenaryActor3D = load("res://scenes/mercenary_3d.tscn").instantiate()
	actor.merc_data = m
	world.add_child(actor)
	actor.set_physics_process(false)
	_check(actor.rune_fx == {"tempest": 1.0}, "leader fight uses selected slot only")
	squads.spawn_night()
	await _frames(3)
	var soldiers: Array = squads.get_actors(sid).filter(func(a): return a.is_in_group("squad_actors_3d"))
	_check(not soldiers.is_empty() and soldiers.all(func(a): return a.rune_fx == {"tempest": 0.5} and Runes3D.Combat.action(a, true).is_empty()), "spawned soldiers inherit only half the active rune, without skills")
	var detail: Node = load("res://scripts/merc_detail_window_3d.gd").open_in(self, m.id)
	await _frames(2)
	var switch: Button = detail.find_child("RuneActivate1", true, false)
	if switch:
		switch.pressed.emit()
	_check(Runes3D.active(self, m) == ["steam"] and soldiers.all(func(a): return a.rune_fx == {"steam": 0.5}), "leader UI switches active slot and refreshes soldiers")
	Runes3D.select_leader(self, m, 2)
	detail.close()
	squads._despawn()
	await _frames(2)
	actor.die()
	await _frames(2)
	var rec: DeathRecord = root.get_node("DeathLedger").get_all_records().filter(func(r): return r.source_uid == "rune_chef").back()
	var meta := rec.get_metadata()
	_check(meta.runes == "sandstorm,steam,tempest" and meta.active_runes == "tempest", "death separates equipped and active")
	_check(service.save_slot(SLOT) and service.load_slot_now(SLOT), "reload with pending ghost")
	await _frames(3)
	rec = root.get_node("DeathLedger").get_all_records().filter(func(r): return r.source_uid == "rune_chef").back()
	meta = rec.get_metadata()
	var ghost: GhostActor3D = load("res://scenes/ghost_3d.tscn").instantiate()
	ghost.setup_ghost("new_rune_ghost", "망령", "west", rec.record_id, "rune_chef")
	ghost.apply_runes(meta.runes, meta.active_runes)
	world.add_child(ghost)
	_check(ghost.rune_fx == {"tempest": 1.0}, "ghost uses only active rune")
	var stock := Runes3D.stock(self)
	ghost.die()
	ghost.die()
	for id in ["sandstorm", "steam", "tempest"]:
		_check(res.get_amount("rune_" + id) == stock.get(id, 0) + 1, "recovered once " + id)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveGame3D.slot_path(SLOT)))
	print("RUNE_WORKSHOP checks=%d failures=%d" % [checks, failures])
	quit(0 if failures == 0 else 1)
