extends SceneTree

## 2026-11-23 던전 재개발: 노드 지도 원정(DungeonExpedition) 검증.
## - 지도: 7층, 마지막 층 보스, 모든 노드에 들어오는 길, 다음 한 칸까지만 종류가 보임.
## - 편성: 앞줄·뒷줄, 음식·포션 칸, 출발 때 창고에서 빠짐.
## - 진행: 가는 길 → 갈림길 → 노드(패널 전투) → 계속/귀환, 철수 규칙.
## - 귀환: 전리품 지급, 밤 패널티(체력 이어짐·피로), 다음 아침 해제.
## - 늦은 귀환: 해 질 녘에 던전이면 전리품 절반 잃고 30초 뒤 도착 후 밤 방어 투입.
## - 전멸: 전리품 모두 잃음, 영구 사망 + 사망 기록부. 보스 처치: 던전 정복·묘실 열림.

var checks := 0
var failures := 0
var time: Node
var ex: Node
var res: Node
var roster: Node


class FakeRoster3D extends Node:
	var spawn_calls := 0
	func _ready() -> void:
		add_to_group("mercenary_roster_3d")
	func spawn_night_actors() -> int:
		spawn_calls += 1
		return 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
	print(("PASS: " if condition else "FAIL: ") + message)


func _merc(id: String, cls: int, hp: int, dmg: int) -> MercenaryData:
	var m := MercenaryData.new(id, id.capitalize(), cls)
	m.max_hp = hp
	m.attack_damage = dmg
	roster.add_mercenary(m)
	return m


func _day() -> void:
	time._phase = time.Phase.DAY
	time._elapsed = 0.0


## 노드 하나를 끝까지 진행한다(최대 120초).
func _resolve_node() -> void:
	for i in 240:
		if ex.state != ex.State.IN_NODE:
			return
		ex.step(0.5)


func _run() -> void:
	time = root.get_node("GameTime")
	time.set_auto_advance(false)
	ex = root.get_node("DungeonExpedition")
	ex.set_auto_explore(false)
	res = root.get_node("VillageResources")
	roster = root.get_node("MercenaryRoster")
	var dm: Node = root.get_node("DungeonManager")
	var ledger: Node = root.get_node("DeathLedger")
	var fake := FakeRoster3D.new()
	root.add_child(fake)
	_day()

	# ── 지도 ──
	var map := DungeonNodeMap.generate(12345)
	var layers := {}
	for n in map.nodes:
		layers[int(n.layer)] = true
	_check(layers.size() == DungeonNodeMap.LAYERS, "map has 7 layers")
	var last: Array = map.layer_nodes(DungeonNodeMap.LAYERS - 1)
	_check(last.size() == 1 and map.node_type(last[0]) == DungeonNodeMap.BOSS, "last layer is a single boss")
	_check(map.layer_nodes(0).all(func(id): return map.node_type(id) == DungeonNodeMap.BATTLE), "first layer is battle")
	var reachable := true
	for n in map.nodes:
		if int(n.layer) == 0:
			continue
		if not map.nodes.any(func(o): return int(n.id) in o.links):
			reachable = false
	_check(reachable, "every node past the first layer has an incoming path")
	_check(map.layer_nodes(3).any(func(id): return map.node_type(id) == DungeonNodeMap.REST), "middle layer has a rest node")
	var l1: int = map.layer_nodes(1)[0]
	var l3: int = map.layer_nodes(3)[0]
	_check(map.is_revealed(l1, 0) and not map.is_revealed(l3, 0), "only the next layer's types are revealed")
	_check(map.is_revealed(last[0], -1), "boss is always visible")
	_check(DungeonNodeMap.generate(12345).nodes.map(func(n): return n.type) == map.nodes.map(func(n): return n.type), "same seed, same map")
	var legacy := DungeonNodeMap.from_snapshot({"seed": 12345})
	_check(legacy.nodes == map.nodes, "old seed-only maps keep their original layout")
	var ruins := DungeonNodeMap.generate(12345, true)
	var fork := ruins.layer_nodes(DungeonNodeMap.RUINS_FORK_LAYER)
	_check(fork.map(func(id): return ruins.node_type(id)) == [DungeonNodeMap.REST, DungeonNodeMap.ELITE], "the ruins fork offers a rest and an elite")
	_check(ruins.layer_nodes(DungeonNodeMap.RUINS_FORK_LAYER - 1).all(func(id): return ruins.next_of(id) == fork), "both routes are reachable from every previous node")
	_check(DungeonNodeMap.from_snapshot(ruins.to_snapshot()).nodes == ruins.nodes, "the ruins fork survives snapshot restore")

	# ── 편성 ──
	dm.create_dungeon("ne_ruins")
	var tank := _merc("exp_tank", MercenaryData.MercClass.SWORDSMAN, 4000, 400)
	var bow := _merc("exp_bow", MercenaryData.MercClass.ARCHER, 3000, 400)
	res.add_food("meal_cooked_meat", 2)
	res.add("potion:healing_potion", 3)
	ex.begin_draft("ne_ruins")
	_check(ex.draft_add("exp_tank") == "" and ex.draft_add("exp_bow") == "", "two mercs drafted")
	_check(ex.draft_add("exp_tank") != "", "duplicate draft refused")
	var members: Array = ex.draft_members()
	_check(members[0].front and not members[1].front, "melee goes front, archer goes back")
	ex.draft_toggle_row("exp_bow")
	_check(ex.draft_members()[1].front, "row toggle moves archer to front")
	ex.draft_toggle_row("exp_bow")
	ex.draft_cycle_food("exp_tank")
	_check(str(ex.draft_members()[0].food) == "meal_cooked_meat", "food slot cycles to stocked meal")
	ex.draft_cycle_potion("exp_tank", 0)
	ex.draft_cycle_potion("exp_bow", 1)
	_check(str(ex.draft_members()[0].potions[0]) == "healing_potion", "potion slot cycles to stocked potion")
	ex.set_retreat_ratio(0.0)
	_check(ex.depart_block_reason() == "", "can depart by day: " + ex.depart_block_reason())
	# 출정 버튼은 마우스를 누르고 뗄 때까지 같은 인스턴스여야 한다.
	root.size = Vector2i(960, 540)
	var prep_view: CanvasLayer = load("res://scripts/expedition_ui_3d.gd").new()
	root.add_child(prep_view)
	prep_view.open()
	for frame in 5:
		await process_frame
	var depart_button: Button = prep_view.find_child("Depart", true, false)
	for frame in 3:
		await process_frame
	_check(is_instance_valid(depart_button) and depart_button == prep_view.find_child("Depart", true, false), "idle draft keeps the button alive across press and release")
	_check(is_instance_valid(depart_button) and not depart_button.disabled and root.get_visible_rect().encloses(depart_button.get_global_rect()), "departure fits at 960x540 with food and potions")
	_check(ex.draft_members().size() == 2 and ex.draft_members()[0].food == "meal_cooked_meat", "opening preparation preserves the draft")
	prep_view.close()
	prep_view.queue_free()
	await process_frame
	var food_before: int = res.get_food_count("meal_cooked_meat")
	var pot_before: int = res.get_amount("potion:healing_potion")
	_check(ex.depart() == "", "departed")
	_check(res.get_food_count("meal_cooked_meat") == food_before - 1, "food spent on departure")
	_check(res.get_amount("potion:healing_potion") == pot_before - 2, "two potions spent on departure")
	_check(ex.state == ex.State.OUTBOUND, "outbound after departure")
	_check(ex.away_ids().has("exp_tank"), "party is away from the village")
	_check(root.get_node("DungeonPreparationManager").get_unavailable_member_ids().has("exp_bow"), "away party is unavailable for towers/squads")

	# ── 진행 ──
	ex.step(10.0)
	_check(ex.state == ex.State.OUTBOUND, "still travelling after 10s")
	_check(is_equal_approx(ex.projected_return_seconds(), 10.0), "outbound return estimate uses distance already travelled")
	ex.step(10.5)
	_check(ex.state == ex.State.CHOOSING, "reaches the first fork after 20s")
	_check(ex.choices() == ex.map.layer_nodes(0), "first choices are the first layer")
	_check(not ex.enter_node(ex.map.layer_nodes(2)[0]), "cannot jump ahead to a far node")
	_check(ex.enter_node(ex.choices()[0]), "entered first node")
	_check(ex.battle != null and ex.state == ex.State.IN_NODE, "first node is a panel battle")
	_resolve_node()
	_check(ex.state == ex.State.NODE_DONE, "node done after battle")
	_check(ex.nodes_cleared == 1 and int(ex.loot.get("gold", 0)) > 0, "battle gives carried gold")
	_check(ex.can_continue() and ex.can_return(), "player chooses continue or return")
	# 보스까지 계속 간다.
	var guard := 0
	while ex.state == ex.State.NODE_DONE and ex.can_continue() and guard < 10:
		guard += 1
		ex.continue_on()
		if ex.current_layer() == DungeonNodeMap.RUINS_FORK_LAYER - 1:
			var routes: Array = ex.choices()
			var rest_eta: float = ex.projected_return_seconds(routes[0])
			var elite_eta: float = ex.projected_return_seconds(routes[1])
			var previous_elapsed: float = time._elapsed
			time._elapsed = time.get_phase_duration() - 35.0
			_check(rest_eta == ex.EVENT_TIME + ex.TRAVEL and rest_eta < ex.time_to_sunset(), "rest and return fit into the remaining daylight")
			_check(elite_eta == ex.NODE_TIME * 1.25 + ex.TRAVEL and elite_eta > ex.time_to_sunset(), "elite and return can run past sunset")
			_check(ex.projected_return_seconds(ex.map.layer_nodes(DungeonNodeMap.LAYERS - 1)[0]) < 0.0, "unreachable nodes have no return forecast")
			var ui: CanvasLayer = load("res://scripts/expedition_ui_3d.gd").new()
			root.add_child(ui)
			ui.open()
			ui._update_live()
			var forecast: String = ui._live["step"].text
			_check(forecast.contains("쉼터 · 약 28초 (해 지기 전)") and forecast.contains("정예 · 약 43초 (늦음 예상)"), "the map compares both routes at the same decision point")
			_check(ui._live["home"].text.contains("20초 (해 지기 전)"), "the map also shows the immediate return option")
			ui.free()
			time._elapsed = previous_elapsed
		ex.enter_node(ex.choices()[0])
		_resolve_node()
	_check(ex.boss_cleared, "boss cleared on the last layer")
	_check(ex.state == ex.State.RETURNING, "auto return after the boss")
	var carried: Dictionary = ex.loot.duplicate()
	var gold_before: int = res.get_amount("gold")
	var nodes: int = ex.nodes_cleared
	var returning_hp := int(ex.party[0].hp)  # 완치되면 부상 메타를 제거한다.
	ex.step(21.0)
	_check(ex.state == ex.State.IDLE, "home after 20s of travel")
	_check(res.get_amount("gold") == gold_before + int(carried.get("gold", 0)), "carried loot granted on return")
	_check(dm.get_completion_count("ne_ruins") == 1 and dm.get_dungeon("ne_crypt") != null, "boss clear completes the ruins and opens the crypt")
	_check(dm.cleared_today("ne_ruins"), "ruins marked cleared today")
	_check(returning_hp > 0 and returning_hp <= tank.max_hp and MercCare3D.hp(tank) == returning_hp and tank.has_meta(ex.NIGHT_HP) == (returning_hp < tank.max_hp), "night HP stored from the dungeon")
	_check(is_equal_approx(float(tank.get_meta(ex.FATIGUE, 1.0)), 1.0 - 0.05 * (nodes - 3)), "fatigue 5%% per node beyond 3 (%d nodes)" % nodes)
	_check(is_equal_approx(DungeonExpedition_fatigue(3), 1.0) and is_equal_approx(DungeonExpedition_fatigue(5), 0.9), "fatigue free up to 3 nodes")

	# 실제 용병 Actor에 패널티가 걸린다.
	tank.set_meta(ex.NIGHT_HP, 1234)
	var actor: MercenaryActor3D = load("res://scenes/mercenary_3d.tscn").instantiate()
	actor.merc_data = tank
	root.add_child(actor)
	_check(actor.current_hp == 1234, "night actor starts with carried HP")
	_check(is_equal_approx(actor._get_attack_interval(), tank.attack_interval / float(tank.get_meta(ex.FATIGUE))), "fatigue slows attacks")
	actor.queue_free()

	# 아침: 피로는 풀리고, 다친 체력은 이어지며 30%만 저절로 낫는다(2026-11-24 치료소 결정).
	time._phase = time.Phase.DAY
	time.phase_changed.emit(time.Phase.DAY, 2)
	await process_frame
	_check(not tank.has_meta(ex.FATIGUE), "fatigue cleared next morning")
	_check(MercCare3D.hp(tank) == mini(tank.max_hp, 1234 + ceili(tank.max_hp * 0.3)), "wound carries over, +30%% morning recovery (%d)" % MercCare3D.hp(tank))
	MercCare3D.set_hp(tank, tank.max_hp)

	# ── 철수 규칙 ──
	ex.begin_draft("ne_crypt")
	ex.draft_add("exp_tank")
	ex.set_retreat_ratio(0.5)
	tank.max_hp = 4000
	_check(ex.depart() == "", "crypt departure")
	ex.step(20.5)
	ex.enter_node(ex.choices()[0])
	_resolve_node()
	# 체력 합 기준 50%: 체력을 깎아 두고 다음 노드 뒤 확인한다.
	if ex.state == ex.State.NODE_DONE:
		ex.party[0].hp = 100
		ex.continue_on()
		var next: int = ex.choices()[0]
		ex.enter_node(next)
		ex.party[0].hp = 100
		if ex.battle != null:
			for u in ex.battle.party:
				u.hp = 100
		_resolve_node()
	var hp_on_retreat := int(ex.party[0].hp) if not ex.party.is_empty() else -1
	_check(ex.state == ex.State.RETURNING and ex.auto_returned, "auto retreat when party HP falls under the rule")
	ex.step(21.0)
	_check(ex.state == ex.State.IDLE, "auto-retreated party home")
	_check(hp_on_retreat > 0 and MercCare3D.hp(tank) == hp_on_retreat, "retreat preserves remaining HP including any trap damage")

	# ── 늦은 귀환 ──
	_day()
	time.phase_changed.emit(time.Phase.DAY, 3)
	dm.get_dungeon("ne_ruins").metadata["last_clear_day"] = -1
	ex.begin_draft("ne_ruins")
	ex.draft_add("exp_bow")
	ex.set_retreat_ratio(0.0)
	_check(ex.depart() == "", "late-test departure")
	ex.step(20.5)
	for layer in DungeonNodeMap.RUINS_FORK_LAYER:
		_check(ex.enter_node(ex.choices()[0]), "advances towards the ruins fork")
		_resolve_node()
		ex.continue_on()
	time._elapsed = time.get_phase_duration() - 35.0
	var elite: int = ex.choices()[1]
	_check(ex.enter_node(elite) and ex.battle != null, "the risky branch starts a real elite battle")
	_resolve_node()
	_check(int(ex.node_loot.get("arcane_dust", 0)) == 2, "the elite grants its extra loot")
	var late_loot: Dictionary = ex.loot.duplicate()
	var late_gold := int(late_loot.get("gold", 0))
	time.advance(ex.NODE_TIME * 1.25)
	_check(ex.return_home(), "the party starts returning after taking the elite route")
	ex.step(12.5)
	time.advance(12.5)
	_check(ex.state == ex.State.LATE, "sunset while away -> late retreat")
	_check(int(ex.loot.get("gold", 0)) == late_gold - (late_gold + 1) / 2, "half the carried loot is lost")
	var late_runes: Array = late_loot.keys().filter(func(id): return str(id).begins_with("rune_"))
	_check(not late_runes.is_empty() and late_runes.all(func(id): return ex.loot.get(id) == late_loot[id]), "runes are never lost on a late return")
	_check(ex.away_ids().has("exp_bow"), "late party still away at night start")
	var calls := fake.spawn_calls
	var g0: int = res.get_amount("gold")
	ex.step(29.0)
	_check(ex.state == ex.State.LATE, "still on the road at 29s")
	ex.step(1.5)
	_check(ex.state == ex.State.IDLE and ex.last_summary.get("late", false), "arrives 30s into the night")
	_check(fake.spawn_calls == calls + 1, "late arrivals join the night defense")
	_check(res.get_amount("gold") == g0 + late_gold - (late_gold + 1) / 2, "kept half granted")

	# ── 전멸 ──
	_day()
	time.phase_changed.emit(time.Phase.DAY, 4)
	dm.get_dungeon("ne_ruins").metadata["last_clear_day"] = -1
	var weak := _merc("exp_weak", MercenaryData.MercClass.SWORDSMAN, 5, 1)
	ex.begin_draft("ne_ruins")
	ex.draft_add("exp_weak")
	_check(ex.depart() == "", "doomed departure")
	ex.step(20.5)
	var gw: int = res.get_amount("gold")
	ex.enter_node(ex.choices()[0])
	_resolve_node()
	_check(ex.state == ex.State.IDLE and ex.last_summary.get("wiped", false), "party wiped")
	_check(not weak.alive, "dungeon death is permanent")
	_check(ledger.has_record_for_source("exp_weak"), "death recorded in the ledger (ghost)")
	_check(res.get_amount("gold") == gw, "wipe grants no loot")
	_check(not ex.idle_mercenaries().has(weak), "dead merc not offered again")

	# ── 저장 막힘 / 밤 출발 막힘 ──
	time._phase = time.Phase.NIGHT
	ex.begin_draft("ne_ruins")
	ex.draft_add("exp_tank")
	_check(ex.depart_block_reason() != "", "cannot depart at night")

	# ── 자동 원정과 관전 중 명령 ──
	_day()
	# 앞선 철수 검사에서 보물방 함정을 밟으면 체력이 1까지 떨어진다. 관전과 자동 진행은 온전한 체력에서 시작한다.
	MercCare3D.set_hp(tank, tank.max_hp)
	dm.get_dungeon("ne_ruins").metadata["last_clear_day"] = -1
	ex.begin_draft("ne_ruins")
	ex.draft_add("exp_tank")
	ex.set_retreat_ratio(0.0)
	ex.set_auto_explore(true)
	var spectator: CanvasLayer = load("res://scripts/expedition_ui_3d.gd").new()
	root.add_child(spectator)
	_check(ex.depart() == "", "automatic expedition departs")
	ex.step(ex.TRAVEL)
	ex.step(ex.AUTO_DECISION_TIME)
	_check(not spectator.is_open() and ex.battle != null, "unwatched expedition selects a node and starts the battle")
	var watched_battle: DungeonPanelBattle = ex.battle
	var elapsed := watched_battle.elapsed
	await process_frame
	await process_frame
	_check(watched_battle.elapsed > elapsed, "game processing advances a hidden battle")
	spectator.open()
	var stage := spectator.find_child("BattleStage", true, false)
	_check(stage != null and stage._battle == watched_battle, "reopening mounts a stage for the same live battle")
	_check(stage._actors.party.size() == watched_battle.party.size() and stage._actors.enemy.size() == watched_battle.enemies.size(), "the stage represents both formations")
	spectator._auto_button.pressed.emit()
	_check(not ex.auto_explore and ex.battle == watched_battle, "switching to manual routes keeps combat running")
	spectator._auto_button.pressed.emit()
	var target: Button = spectator.find_child("FocusTarget1", true, false)
	target.pressed.emit()
	_check(watched_battle.focus_target == 1 and stage._battle == watched_battle, "an on-screen command marks the real combat target")
	spectator.find_child("ViewRoute", true, false).pressed.emit()
	var back: Button = spectator.find_child("BackToBattle", true, false)
	_check(back != null and spectator.find_child("BattleStage", true, false) == null, "route view offers a return to the current fight")
	if back != null:
		back.pressed.emit()
	var restored := spectator.find_child("BattleStage", true, false)
	_check(restored != null and restored._battle == watched_battle and watched_battle.focus_target == 1, "returning from the route preserves combat and its ordered target")
	watched_battle.enemies[0].hp = 50000
	watched_battle.enemies[1].hp = 50000
	var second_before: int = watched_battle.enemies[1].hp
	watched_battle.party[0].cd = 0.0
	watched_battle.step(0.05)
	_check(watched_battle.enemies[0].hp == 50000 and watched_battle.enemies[1].hp < second_before, "AI attacks the ordered target")
	var escape: Button = spectator.find_child("BattleRetreat", true, false)
	escape.pressed.emit()
	_check(ex.state == ex.State.RETURNING and ex.nodes_cleared == 0 and ex.loot.is_empty(), "battle retreat gives no victory loot and starts the trip home")
	spectator.close()
	_check(spectator.find_child("BattleStage", true, false) == null, "closing the window releases the battle viewport")
	ex.step(ex.TRAVEL)
	_check(ex.state == ex.State.IDLE, "a retreat finishes even after closing the view")

	ex.begin_draft("ne_ruins")
	ex.draft_add("exp_tank")
	_check(ex.depart() == "", "second unattended expedition departs")
	ex.step(ex.TRAVEL)
	ex.step(ex.AUTO_DECISION_TIME)
	_resolve_node()
	_check(ex.nodes_cleared == 1 and ex.state == ex.State.NODE_DONE and not ex.loot.is_empty(), "unwatched battle finishes and carries its loot")
	ex.step(ex.AUTO_DECISION_TIME)
	_check(ex.state == ex.State.IN_NODE and ex.visited.size() == 2, "unwatched expedition continues to the next node")
	_resolve_node()
	time._elapsed = time.get_phase_duration() - ex.TRAVEL - 2.0
	ex.step(0.1)
	_check(ex.state == ex.State.RETURNING, "automation returns without waiting out the decision timer near sunset")
	ex.step(ex.TRAVEL)
	_check(ex.state == ex.State.IDLE and ex.last_summary.get("returned", false), "unwatched expedition arrives and settles")
	spectator.free()

	print("dungeon_expedition_test: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)


func DungeonExpedition_fatigue(n: int) -> float:
	return ex.fatigue_factor(n)
