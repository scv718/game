extends SceneTree

## 2026-12-23 룬 재기획 첫 버전: 제단에서 합치기·나누기(룬 개수로 칸을 센다, 합성 룬도 재료, 준비 안 된 조합은 아무것도 쓰지 않는다), 도감,
## 부대장 1칸, 망루, 저장, 옛 저장의 룬 바꾸기(보관함·장착·도감·돌아오지 않은 망령). 이미 올린 공방 레벨은 저장에 남는다.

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
	Runes3D.Config.on = false   # 새 기능을 끈 첫 버전의 상태. 켠 상태는 rune_mix_3d_test가 본다.
	root.get_node("GameTime").set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _frames(50)
	var res := root.get_node("VillageResources")
	var roster := root.get_node("MercenaryRoster")
	var smith := Runes3D.find_smith(self)
	smith.set_meta("upgrade_level", 3)
	Smithy3D.find(self).set_meta(Smithy3D.META_LEVEL, 2)
	var m := _merc("rune_chef", MercenaryData.MercClass.ARCHER, "legendary")
	MercSprite3D.assign_look(m.id, "crossbow_ranger")
	m.level = 5
	roster.add_mercenary(m)
	for id in ["gold", "stone", "runebloom", "arcane_dust", "mana_crystal"]:
		res.add(id, 5000 if id == "gold" else 100)
	for id in Runes3D.BASE:
		res.add(Runes3D.res_key(id), 30)
	# ── 합치기 ──
	_check(Runes3D.altar_slots(self) == 2 and Runes3D.upgrade_block(self) != "", "a saved Lv.3 stays, but only two altar slots work for now")
	var i := 0
	for id in Runes3D.live_ids():
		if id in Runes3D.BASE:
			continue
		for again in 2:
			var key := "test_fuse_%d" % i
			i += 1
			var parts := Runes3D.elements_of(id)
			parts.reverse()
			var expect: Dictionary = res._amounts.duplicate()
			for part in parts:
				expect["rune_" + part] -= 1
			expect["rune_" + id] = int(expect.get("rune_" + id, 0)) + 1
			if again == 0:
				expect["rune_known_" + id] = 1
			else:
				for cost in Runes3D.FUSE_COST:
					expect[cost] -= Runes3D.FUSE_COST[cost]
			_check(Runes3D.fuse(self, parts, key) == id and res._amounts == expect, "%s: %s" % [id, "first time is free" if again == 0 else "then it costs materials"])
			Runes3D.fuse(self, parts, key)
			_check(res._amounts == expect, "the same request is not paid twice")
	var snapshot: Dictionary = res._amounts.duplicate()
	for parts in [["fw", "f"], ["ff", "ee"], ["f", "w", "a"], ["f"], []]:
		_check(Runes3D.fuse(self, parts) == "" and Runes3D.fuse_block(self, parts) != "" and res._amounts == snapshot, "%s cannot be fused and spends nothing (%s)" % [parts, Runes3D.fuse_block(self, parts)])
	_check(Runes3D.fuse_block(self, ["fw", "f"]) == Runes3D.NOT_READY, "a fused rune is a valid ingredient whose result is not ready yet")
	res.set_capacity("rune_ff", res.get_amount("rune_ff"))
	_check(Runes3D.fuse(self, ["f", "f"]) == "" and res._amounts == snapshot, "full output stock rolls back all costs")
	res.set_capacity("rune_ff", -1)
	# ── 나누기 ──
	var f: int = res.get_amount("rune_f")
	var gold: int = res.get_amount("gold")
	_check(Runes3D.split(self, "ff", "test_split") and res.get_amount("rune_f") == f + 2 and res.get_amount("rune_ff") == 1 and res.get_amount("gold") == gold - 20, "splitting returns every element")
	Runes3D.split(self, "ff", "test_split")
	_check(res.get_amount("rune_f") == f + 2 and not Runes3D.split(self, "f"), "a split is not repeated, basic runes cannot be split")

	# ── 제단·도감 화면 ──
	res.spend("rune_known_ew", 1)
	var shop: Node = load("res://scripts/shop_interior_ui.gd").open_in(self, "svc_runesmith")
	shop.use_station()
	await _frames(2)
	var ui := func(n: String) -> Node: return shop._panel.find_child(n, true, false)
	_check(ui.call("AltarSlots").get_child_count() == 4 and ui.call("AltarLocked3") != null and ui.call("AltarLocked4").disabled, "two open and two locked altar slots")
	ui.call("AltarAdd_e").pressed.emit()
	ui.call("AltarAdd_w").pressed.emit()
	_check(ui.call("AltarResult") != null and ui.call("AltarResult").find_children("*", "Label", true, false)[0].text == "???" and ui.call("AltarAdd_f").disabled, "an unknown mix shows ??? and the altar is full")
	var mud: int = res.get_amount("rune_ew")
	var button: Button = ui.call("RuneFuse")
	button.pressed.emit()
	button.pressed.emit()
	_check(res.get_amount("rune_ew") == mud + 1 and ui.call("AltarMade") != null and shop._altar.is_empty(), "the altar makes it once and shows the new rune")
	ui.call("AltarAdd_ew").pressed.emit()
	ui.call("AltarAdd_f").pressed.emit()
	_check(ui.call("AltarNotReady") != null and ui.call("RuneFuse") == null, "a fused rune can be placed; an unfinished mix offers no fuse button")
	ui.call("AltarRune1").pressed.emit()
	ui.call("RuneSplit").pressed.emit()
	_check(res.get_amount("rune_ew") == mud, "one fused rune on the altar can be split")
	ui.call("OpenRuneCodex").pressed.emit()
	ui.call("CodexPage_even").pressed.emit()
	_check(ui.call("RuneCodexCount").text.begins_with("14 / 14") and ui.call("Codex_fw") != null and ui.call("Codex_ff") == null, "the codex groups runes by their main element")
	ui.call("Codex_ew").pressed.emit()
	ui.call("CodexLoad_ew").pressed.emit()
	_check(shop._altar == ["e", "w"], "the codex puts the needed runes on the altar")
	shop.close()
	await _frames(2)

	var tower: WatchTower3D = WatchTower3D.towers(self)[0]
	Runes3D.equip(self, m, "aa", false)
	_check(tower.station_elite(m.id), "tower station")
	tower.set_physics_process(false)
	var world := get_first_node_in_group("world3d")
	var pos := tower.top_position()
	var foes := []
	for j in 3:
		foes.append(_foe(world, Vector3(pos.x + 3 + j, 0, pos.z)))
	EnemyGrid3D.invalidate()
	_check(tower.fire_elite() == 1 and foes[1].current_hp < 5000 and foes[2].current_hp < 5000, "tower basic pierces the line")
	var skill := ElementSkills3D.try_cast(m, {}, pos, 100, 24, world, null, null, tower)
	await create_timer(1.0).timeout
	_check(skill == "관통 화살" and Runes3D.Combat.state(tower).get("actions", 0) == 2, "tower cast triggers once more " + skill)
	tower.unstation_elite()
	for foe in foes:
		foe.queue_free()
	Runes3D.equip(self, m, "f", false)
	Runes3D.equip(self, m, "ww", false)
	var squads := get_first_node_in_group("squad_roster_3d")
	squads.muster()
	var sid: String = squads.squads[0].id
	_check(squads.assign_elite(sid, m.id) and Runes3D.active(self, m) == ["aa"], "first rune active when promoted")
	_check(Runes3D.select_leader(self, m, 2) and Runes3D.active(self, m) == ["ww"], "choose one active rune")
	squads.clear_elite(sid)
	_check(Runes3D.active(self, m) == ["aa", "f", "ww"], "demotion restores all three")
	squads.assign_elite(sid, m.id)
	var service := get_first_node_in_group("save_game_3d")
	_check(service.save_slot(SLOT), "save three runes with active choice")
	_check(service.load_slot_now(SLOT), "reload")
	await _frames(4)
	_check(Runes3D.smith_level(self) == 3 and Smithy3D.level(self) == 2, "workshop and smithy levels survive save and load (%d, %d)" % [Runes3D.smith_level(self), Smithy3D.level(self)])
	m = roster.get_mercenary("rune_chef")
	_check(Runes3D.active(self, m) == ["ww"] and Runes3D.equipped(m).size() == 3 and Runes3D.is_known(self, "ew") and res.get_amount("rune_ew") == mud, "leader selection, codex and stock persisted")
	var actor: MercenaryActor3D = load("res://scenes/mercenary_3d.tscn").instantiate()
	actor.merc_data = m
	world.add_child(actor)
	actor.set_physics_process(false)
	_check(actor.rune_fx == {"ww": 1.0}, "leader fight uses selected slot only")
	squads.spawn_night()
	await _frames(3)
	var soldiers: Array = squads.get_actors(sid).filter(func(a): return a.is_in_group("squad_actors_3d"))
	_check(not soldiers.is_empty() and soldiers.all(func(a): return a.rune_fx == {"ww": 0.5} and Runes3D.Combat.action(a, true).is_empty()), "spawned soldiers inherit only half the active rune, without skills")
	var detail: Node = load("res://scripts/merc_detail_window_3d.gd").open_in(self, m.id)
	await _frames(2)
	var switch: Button = detail.find_child("RuneActivate1", true, false)
	if switch:
		switch.pressed.emit()
	_check(Runes3D.active(self, m) == ["f"] and soldiers.all(func(a): return a.rune_fx == {"f": 0.5}), "leader UI switches active slot and refreshes soldiers")
	Runes3D.select_leader(self, m, 2)
	detail.close()
	squads._despawn()
	await _frames(2)
	actor.die()
	await _frames(2)
	var rec: DeathRecord = root.get_node("DeathLedger").get_all_records().filter(func(r): return r.source_uid == "rune_chef").back()
	var meta := rec.get_metadata()
	_check(meta.runes == "aa,f,ww" and meta.active_runes == "ww", "death separates equipped and active")
	_check(service.save_slot(SLOT) and service.load_slot_now(SLOT), "reload with pending ghost")
	await _frames(3)
	rec = root.get_node("DeathLedger").get_all_records().filter(func(r): return r.source_uid == "rune_chef").back()
	meta = rec.get_metadata()
	var ghost: GhostActor3D = load("res://scenes/ghost_3d.tscn").instantiate()
	ghost.setup_ghost("new_rune_ghost", "망령", "west", rec.record_id, "rune_chef")
	ghost.apply_runes(meta.runes, meta.active_runes)
	world.add_child(ghost)
	_check(ghost.rune_fx == {"ww": 1.0}, "ghost uses only active rune")
	var stock := Runes3D.stock(self)
	ghost.die()
	ghost.die()
	for id in ["aa", "f", "ww"]:
		_check(res.get_amount("rune_" + id) == stock.get(id, 0) + 1, "recovered once " + id)
	_migration(service)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveGame3D.slot_path(SLOT)))
	print("RUNE_WORKSHOP checks=%d failures=%d" % [checks, failures])
	quit(0 if failures == 0 else 1)


## 옛 저장(2026-12-23 전)의 룬이 하나도 사라지지 않고 새 이름표로 바뀐다.
func _migration(service: Node) -> void:
	var res := root.get_node("VillageResources")
	var ledger := root.get_node("DeathLedger")
	var roster := root.get_node("MercenaryRoster")
	for id in ["old_a", "old_b"]:
		if roster.get_mercenary(id) == null:
			roster.add_mercenary(_merc(id, MercenaryData.MercClass.SWORDSMAN, "legendary"))
	ledger.record_death({"source_uid": "old_ghost", "category": "MERCENARY", "display_name": "옛 망령"})
	var data: Dictionary = service.capture()
	for key in data.resources.keys():
		if str(key).begins_with("rune_"):
			data.resources.erase(key)
	for id in Runes3D.LEGACY:
		data.resources["rune_" + id] = 2
	for id in ["steam", "tempest"]:
		data.resources["rune_known_" + id] = 1
	for entry in data.mercs:
		if entry.id == "old_a":
			entry.__meta["runes"] = "tempest,lava,fire"
			entry.__meta["leader_rune"] = 2
		elif entry.id == "old_b":
			entry.__meta["runes"] = "wind,obsidian"
	for record in data.ledger.records:
		if record.source_uid == "old_ghost":
			record.metadata["runes"] = "steam,ash"
			record.metadata["active_runes"] = "steam,ash"
	var letters := func(d: Dictionary) -> Dictionary:   # 저장 전체에 든 원소 수
		var lists: Array = []
		for key in d.resources:
			var id := str(key).trim_prefix("rune_")
			if str(key).begins_with("rune_") and not id.begins_with("known_"):
				for n in int(d.resources[key]):
					lists.append(id)
		for entry in d.mercs:
			lists.append_array(Array(str(entry.get("__meta", {}).get("runes", "")).split(",", false)))
		for record in d.ledger.records:
			lists.append_array(Array(str(record.get("metadata", {}).get("runes", "")).split(",", false)))
		var out := {"f": 0, "w": 0, "a": 0, "e": 0}
		for id in lists:
			for letter in str(Runes3D.LEGACY.get(id, id)):
				out[letter] += 1
		return out
	var before: Dictionary = letters.call(data)
	service.apply(data.duplicate(true))
	var a := roster.get_mercenary("old_a") as MercenaryData
	var b := roster.get_mercenary("old_b") as MercenaryData
	_check(Runes3D.equipped(a) == ["ef", "f"] and int(a.get_meta("leader_rune")) == 1, "equipped runes keep their place and the leader choice (%s)" % [Runes3D.equipped(a)])
	_check(Runes3D.equipped(b) == ["a"], "a rune without a new form leaves the slot for the stock")
	_check(Runes3D.is_known(self, "fw") and not Runes3D.is_known(self, "ff") and not res._amounts.keys().any(func(k): return Runes3D.LEGACY.has(str(k).trim_prefix("rune_known_"))), "the codex is carried over")
	var ghost_meta: Dictionary = ledger.get_all_records().filter(func(r): return r.source_uid == "old_ghost").back().get_metadata()
	_check(ghost_meta.runes == "fw,a,e,f,f" and ghost_meta.active_runes == "fw,a,e", "a waiting ghost keeps every element (%s)" % ghost_meta.runes)
	var after: Dictionary = service.capture()
	_check(letters.call(after) == before, "no element is lost (%s → %s)" % [before, letters.call(after)])
	var hud := get_first_node_in_group("command_hud_3d")
	_check(hud.event_items.any(func(e): return str(e.text).contains("새 규칙")), "the player is told once that runes changed")
	_check(not Runes3D.migrate_save(after.duplicate(true)).changed, "a converted save is left alone the next time")
