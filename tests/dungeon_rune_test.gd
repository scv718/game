extends SceneTree

## 2026-12-09 룬 ↔ 던전: 던전에서 얻은 룬 → 보관함 → 용병에게 장착 → 다음 원정 패널 전투에서 효과가 작동한다.
## 패널 전투(DungeonPanelBattle)의 룬 효과: 바람=공격 간격, 대지=받는 피해, 불=화상, 물=둔화, 수증기=빗나감, 모래폭풍=곁 적에게 튐.

var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
	print(("PASS: " if condition else "FAIL: ") + message)


func _unit(runes: Array, dmg := 10, interval := 1.0) -> Dictionary:
	return {"merc_id": "m", "name": "용병", "hp": 1000, "max_hp": 1000, "dmg": dmg, "interval": interval,
		"ranged": false, "healer": false, "front": true, "potions": [], "runes": runes}


func _foe(hp := 1000, dmg := 10) -> Dictionary:
	return {"name": "해골", "hp": hp, "dmg": dmg, "interval": 1.0, "ranged": false}


func _finish_node(ex: Node) -> void:
	for i in 240:
		if ex.state != ex.State.IN_NODE:
			break
		ex.step(0.5)


func _enter_boss(ex: Node) -> bool:
	for i in DungeonNodeMap.LAYERS:
		if ex.state == ex.State.NODE_DONE and not ex.continue_on():
			return false
		var choices: Array = ex.choices()
		if choices.is_empty() or not ex.enter_node(choices[0]):
			return false
		if ex.map.node_type(ex.current_node) == DungeonNodeMap.BOSS:
			return ex.battle != null
		_finish_node(ex)
	return false


func _run() -> void:
	# ── 패널 전투 효과 ──
	var b := DungeonPanelBattle.new()
	b.setup([_unit(["wind"])], [_foe()], 1)
	_check(is_equal_approx(float(b.party[0].interval), 0.8), "wind rune shortens the attack interval in dungeon battles")
	b = DungeonPanelBattle.new()
	b.setup([_unit(["fire"])], [_foe()], 1)
	_check(b.log_lines.any(func(l): return l.kind == "rune" and str(l.text).contains("불의 룬")), "battle log announces the active runes")
	b._hit(b.party[0], b.enemies[0])
	_check(int(b.enemies[0].hp) == 990 and int(b.enemies[0].burn_dps) == 3, "fire rune hit sets a 25%% burn (%d)" % int(b.enemies[0].get("burn_dps", 0)))
	b.party[0].cd = 100.0
	b.step(3.05)
	_check(float(b.enemies[0].burn_left) <= 0.0 and int(b.enemies[0].burn_dps) == 0 and int(b.enemies[0].hp) == 981, "burn deals exactly three ticks before expiring")
	b = DungeonPanelBattle.new()
	b.setup([_unit(["fire"])], [_foe()], 1)
	b._hit(b.party[0], b.enemies[0])
	b.party[0].cd = 100.0
	b.step(0.03)
	b.step(3.07)
	b._hit(b.party[0], b.enemies[0])
	b.step(0.97)
	_check(int(b.enemies[0].hp) == 971, "a fresh burn waits one full second after the previous burn expires")

	b = DungeonPanelBattle.new()
	b.setup([_unit(["earth"])], [_foe(1000, 100)], 1)
	b._hit(b.enemies[0], b.party[0])
	_check(int(b.party[0].hp) == 920, "earth rune cuts incoming damage by 20%% (%d)" % int(b.party[0].hp))
	var armored := _unit(["earth"])
	armored.potions = ["iron_skin_tonic", "iron_skin_tonic"]
	b = DungeonPanelBattle.new()
	b.setup([armored], [_foe(1000, 100)], 1)
	var rng_before := b._rng.state
	b._hit(b.enemies[0], b.party[0])
	_check(int(b.party[0].hp) == 936 and b.potions_used == 2, "iron skin and earth both reduce damage while duplicate potions keep the same armor bonus")
	_check(b._rng.state == rng_before, "a rune without evasion does not consume a random roll")

	b = DungeonPanelBattle.new()
	b.setup([_unit(["water"])], [_foe()], 1)
	b._hit(b.party[0], b.enemies[0])
	_check(is_equal_approx(float(b.enemies[0].slow), 0.7) and float(b.enemies[0].slow_left) > 0.0, "water rune slows the struck enemy by 30%")
	var cd_before := float(b.enemies[0].cd)
	b._tick(b.enemies[0], 0.1)
	_check(is_equal_approx(cd_before - float(b.enemies[0].cd), 0.07), "a slowed enemy's attack timer runs at 70%")

	b = DungeonPanelBattle.new()
	b.setup([_unit(["wind", "earth"], 100)], [_foe(), _foe(), _foe()], 1)
	_check(is_equal_approx(float(b.party[0].interval), 1.0), "wind + earth react into a sandstorm (no plain wind)")
	b._hit(b.party[0], b.enemies[1])
	_check(int(b.enemies[0].hp) == 965 and int(b.enemies[2].hp) == 965, "sandstorm splashes 35% to the enemies beside the target")

	b = DungeonPanelBattle.new()
	b.setup([_unit(["fire", "water"])], [_foe()], 7)
	var misses := 0
	for i in 200:
		b.party[0].hp = 1000
		b._hit(b.enemies[0], b.party[0])
		if int(b.party[0].hp) == 1000:
			misses += 1
	_check(misses > 25 and misses < 80, "steam rune makes about 25%% of enemy attacks miss (%d/200)" % misses)

	b = DungeonPanelBattle.new()
	b.setup([_unit([])], [_foe()], 1)
	_check(is_equal_approx(float(b.party[0].interval), 1.0) and b.party[0].rune_fx.is_empty(), "a mercenary without runes fights as before")
	b.party[0].cd = 100.0
	b.enemies[0].cd = 100.0
	b.step(DungeonPanelBattle.MAX_TIME + 0.1)
	_check(b.result == DungeonPanelBattle.Result.VICTORY and b.enemies[0].alive, "ordinary enemies can still withdraw at the battle time limit")

	# ── 던전 보상 → 보관 → 장착 → 다음 원정 ──
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	time._phase = time.Phase.DAY
	time._elapsed = 0.0
	var ex: Node = root.get_node("DungeonExpedition")
	ex.set_auto_explore(false)
	ex.set_process(false)
	var main := (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	root.add_child(main)
	current_scene = main
	for i in 40:
		await process_frame
	var save := get_first_node_in_group("save_game_3d")
	var res: Node = root.get_node("VillageResources")
	var roster: Node = root.get_node("MercenaryRoster")
	root.get_node("DungeonManager").create_dungeon("ne_ruins")
	var hero := MercenaryData.new("rune_hero", "룬 용사", MercenaryData.MercClass.SWORDSMAN)
	hero.max_hp = 5000
	hero.attack_damage = 500
	roster.add_mercenary(hero)
	var before := {}
	for id in Runes3D.BASE:
		before[id] = res.get_amount(Runes3D.res_key(id))
	ex.begin_draft("ne_ruins")
	ex.draft_add("rune_hero")
	ex.set_retreat_ratio(0.0)
	_check(ex.depart() == "", "expedition departs")
	var random_state: int = ex._rng.state
	var seen := {}
	for sample in 64:
		ex._rng.seed = sample + 1
		for kind in [DungeonNodeMap.ELITE, DungeonNodeMap.TREASURE, DungeonNodeMap.BATTLE]:
			ex.node_loot.clear()
			ex._roll_loot(kind)
			if kind == DungeonNodeMap.ELITE:
				var rune: bool = ex.node_loot.keys().any(func(id): return str(id).begins_with("rune_"))
				seen[[rune, ex.node_loot.has("mana_crystal")]] = true
			elif kind == DungeonNodeMap.TREASURE:
				seen[int(ex.node_loot.get("runebloom", 0))] = true
			elif ex.node_loot.has("arcane_dust"):
				seen["dust"] = true
	_check(seen.size() == 8, "elite rune/crystal independent rolls, treasure 0/1/2 blooms and battle dust")
	ex.node_loot.clear()
	ex.node_log.clear()
	ex._rng.state = random_state
	_check(save != null and save.save_block_reason().contains("귀환"), "the expedition blocks saving while the party is away")
	ex.step(20.5)
	_check(_enter_boss(ex), "the first expedition reaches the real boss node")
	_finish_node(ex)
	var carried_runes: Array = ex.loot.keys().filter(func(k): return str(k).begins_with("rune_"))
	_check(ex.boss_cleared and not carried_runes.is_empty(), "the boss drops a rune into the carried loot")
	var carried_id := str(carried_runes[0]) if not carried_runes.is_empty() else ""
	_check(ex.loot_name(carried_id).ends_with("룬"), "loot shows the rune's name")
	_check(load("res://scripts/item_icons.gd").texture_for(carried_id) != null, "loot rune has an item icon")
	_check(int(ex.loot.get("mana_crystal", 0)) >= 1 and ex.loot_name("mana_crystal") == "마력 결정", "the boss also drops a mana crystal (rune material)")
	var initial_amount := int(before.get(carried_id.trim_prefix("rune_"), 0))
	var carried_amount := int(ex.loot.get(carried_id, 0))
	_check(res.get_amount(carried_id) == initial_amount, "the carried boss rune is unavailable in village stock until return")
	var stocks: Dictionary = res._amounts.duplicate()
	var cap: int = res.get_capacity(carried_id)
	res.set_capacity(carried_id, initial_amount)
	ex.step(21.0)
	_check(res._amounts == stocks and ex.loot.get(carried_id) == carried_amount and ex.state == ex.State.RETURNING, "no partial credit on full stock, rewards retained for retry")
	res.set_capacity(carried_id, cap)
	ex.step(21.0)
	var settled: Dictionary = res._amounts.duplicate()
	ex._arrive(false)
	_check(res._amounts == settled, "duplicate arrival cannot grant rewards twice")
	_check(carried_amount > 0 and res.get_amount(carried_id) == initial_amount + carried_amount, "return credits each carried rune only once")
	var got := ""
	for id in Runes3D.BASE:
		if res.get_amount(Runes3D.res_key(id)) > int(before[id]):
			got = id
	_check(got != "" and Runes3D.stock(self).has(got), "the rune reaches the village rune stock on return")
	time._phase = time.Phase.DAY
	time.phase_changed.emit(time.Phase.DAY, 2)
	await process_frame
	var result: Dictionary = Runes3D.equip(self, hero, got, false)
	_check(result.get("ok", false) and Runes3D.equipped(hero) == [got], "the dungeon rune is equipped from stock (%s)" % str(result))
	var saved_rune_stock := Runes3D.stock(self)
	var slot := "test_dungeon_rune_%d" % Time.get_ticks_usec()
	if save != null:
		var saved: bool = save.save_slot(slot)
		_check(saved, "the returned expedition and equipped rune can be saved")
		if saved:
			Runes3D.unequip(self, hero, 0)
			_check(save.load_slot_now(slot), "the save loads after changing the equipped rune")
			DirAccess.remove_absolute(ProjectSettings.globalize_path(save.slot_path(slot)))
			hero = roster.get_mercenary("rune_hero")
			_check(Runes3D.equipped(hero) == [got] and Runes3D.stock(self) == saved_rune_stock, "reloading restores the earned rune and village stock without duplication")
	time._phase = time.Phase.DAY
	time._elapsed = 0.0
	# 폐허는 오늘 정복했으니 열린 묘실로 간다.
	ex.begin_draft("ne_crypt")
	ex.draft_add("rune_hero")
	var second := str(ex.depart())
	_check(second == "", "second expedition departs: " + second)
	ex.step(20.5)
	ex.enter_node(ex.choices()[0])
	_check(ex.battle != null and ex.battle.party[0].runes == [got] and not ex.battle.party[0].rune_fx.is_empty(), "the equipped rune is carried into the next dungeon battle")
	_finish_node(ex)
	_check(ex.node_log.any(func(l): return l.kind == "rune"), "the node log shows the rune taking effect")
	if _enter_boss(ex):
		var carried_before: Dictionary = ex.loot.duplicate()
		var nodes_before: int = ex.nodes_cleared
		var boss_battle: DungeonPanelBattle = ex.battle
		for unit in boss_battle.party + boss_battle.enemies:
			unit.cd = 100.0
		ex.step((DungeonPanelBattle.MAX_TIME + 0.1) / boss_battle.pace)
		var boss_alive := boss_battle.enemies.any(func(enemy): return enemy.kind == "warden" and enemy.alive)
		_check(boss_alive and boss_battle.result == DungeonPanelBattle.Result.RETREAT and ex.state == ex.State.RETURNING
			and not ex.boss_cleared and ex.nodes_cleared == nodes_before and ex.loot == carried_before,
			"a living boss at the time limit sends the party home without clearing the boss or granting its rune")
		ex.step(21.0)
		_check(ex.state == ex.State.IDLE and ex.last_summary.get("returned", false) and not ex.last_summary.get("boss", false)
			and ex.last_summary.get("loot", {}) == carried_before, "returning keeps previously earned loot and does not count a boss clear")
	else:
		_check(false, "the second expedition reaches the actual boss for the time-limit test")

	ex.reset()
	main.queue_free()
	await process_frame
	await process_frame
	print("RESULT: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)
