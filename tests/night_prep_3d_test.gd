extends SceneTree

## 밤 준비(2026-12-24): 넣기, 취소 전부 환불, 하룻밤에 하나, 밤의 효과, 아침에 사라짐, 모자랄 때, 어제처럼, 저절로 채우기, 저장·불러오기, 창, 시장 총액 저장.

const Prep := preload("res://scripts/night_prep_3d.gd")
const Field := preload("res://scripts/night_field_3d.gd")
const SLOT := "test_night_prep"
const GOODS := ["wood", "stone", "herb", "arcane_dust", "meal_hearty_stew", "meal_carrot_soup", "gold"]

var checks := 0
var failures := 0
var time: Node
var res: Node


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
	print(("PASS: " if ok else "FAIL: ") + message)


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _boot() -> Node:
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _frames(30)
	while get_first_node_in_group("save_game_3d") == null or not get_first_node_in_group("save_game_3d").is_ready():
		await process_frame
	return main


func _stock() -> Dictionary:
	var out := {}
	for id in GOODS:
		out[id] = res.get_amount(id)
	return out


func _set_stock(id: String, amount: int) -> void:
	res.spend(id, res.get_amount(id))
	res.add(id, amount)


## 해가 지거나 뜨게 한다. 저절로 온 적은 치워 재는 데 섞이지 않게 한다.
func _turn() -> void:
	time.advance(time.get_phase_duration() - time.get_phase_elapsed() + 0.01)
	for foe in get_nodes_in_group("enemies_3d"):
		foe.queue_free()
	await _frames(2)


func _enemy(pos: Vector3, hp := 5000) -> EnemyActor3D:
	var e: EnemyActor3D = load("res://scenes/enemy_3d.tscn").instantiate()
	e.setup("prep_%d" % randi(), "prep", "west")
	e.records_death = false
	e.max_hp = hp
	e.current_hp = hp
	get_first_node_in_group("world3d").add_child(e)
	e.global_position = pos
	e.set_physics_process(false)
	return e


func _run() -> void:
	time = root.get_node("GameTime")
	time.set_auto_advance(false)
	res = root.get_node("VillageResources")
	var main: Node = await _boot()
	var world := get_first_node_in_group("world3d")
	var gate := WallRampart3D.anchor(self)
	var segs := get_nodes_in_group("town_wall_segments_3d").filter(func(s): return WallRampart3D.can_climb(s))
	segs.sort_custom(func(a, b): return WorldCoords3D.distance_xz(a.global_position, gate) < WorldCoords3D.distance_xz(b.global_position, gate))
	var far: Ballista3D = Ballista3D.mount(segs[3])
	var near: Ballista3D = Ballista3D.mount(segs[0])
	await _frames(2)
	get_first_node_in_group("first_encounter_spawner_3d").force_wave_scaling = true   # 진짜 게임의 첫날 밤 수
	var prep: Node = Prep.service(self)
	for id in GOODS:
		_set_stock(id, 300)

	# ── 아무것도 안 넣으면 ──
	_check(prep.summary() == "" and not prep.auto and not prep.has_last() and prep.foes() > 0, "a new game starts with nothing prepared and auto off (%d foes tonight)" % prep.foes())
	_check(prep.total_of("ammo") == 2 and prep.total_of("charge") == 0 and prep.fill("charge") == 0, "two ballistas count, no mage tower to charge")

	# ── 모자랄 때는 되는 만큼만 ──
	_set_stock("stone", 30)
	var before := _stock()
	_check(prep.fill("ammo") == 1 and res.get_amount("stone") == 10 and res.get_amount("wood") == 290, "with stone for one, one ballista is filled at the exact price")
	_check(prep.fill("ammo") == 0 and res.get_amount("stone") == 10, "no stone, nothing taken")
	res.add("stone", 100)
	_check(prep.fill("ammo") == 1 and prep.fill("ammo") == 0 and res.get_amount("stone") == 90, "the rest is filled later, never twice")
	_check(prep.cancel("ammo") and not prep.cancel("ammo") and res.get_amount("stone") == before.stone + 100 and res.get_amount("wood") == before.wood, "cancel gives everything back once")

	# ── 하룻밤에 하나, 바꾸면 돌려받는다 ──
	_set_stock("stone", 300)
	before = _stock()
	var traps := ceili(prep.foes() / float(Prep.FOES_PER_TRAP))
	_check(prep.choose("trap") and res.get_amount("wood") == before.wood - traps and not prep.choose("trap"), "%d traps cost one wood each" % traps)
	_check(prep._field.traps_left() == traps, "the traps are already on the ground by day")
	_check(prep._field.find_children("*", "CollisionObject3D", true, false).is_empty(), "traps have no collision")
	_check(prep.choose("oil") and res.get_amount("wood") == before.wood and res.get_amount("herb") == before.herb - 30 and prep._field.traps_left() == 0, "changing to oil returns the wood and clears the traps")
	_check(prep._field.find_children("*", "CollisionObject3D", true, false).all(func(c): return c.collision_layer == 0), "oil barrels do not block the way")
	var bowls: int = ceili(prep.people() / float(Prep.PEOPLE_PER_BOWL))
	_check(prep.choose("meal", "meal_hearty_stew") and res.get_amount("herb") == before.herb and res.get_amount("meal_hearty_stew") == before.meal_hearty_stew - bowls, "a meal for %d people is %d bowls" % [prep.people(), bowls])
	_check(prep.choose("meal", "meal_carrot_soup") and res.get_amount("meal_hearty_stew") == before.meal_hearty_stew, "another dish swaps the bowls")
	_check(prep.cancel("pick") and _stock() == before, "after every change and a cancel nothing is lost or gained")
	_set_stock("herb", 29)
	_check(prep.choose("trap") and not prep.choose("oil") and prep.current_pick() == "trap" and res.get_amount("herb") == 29, "one herb short keeps the old choice")
	_check(not prep.choose("meal", "gold") and not prep.choose("nothing"), "unknown choices are refused")

	# ── 저장·불러오기 ──
	prep.fill("ammo")
	prep.auto = true
	var market := get_first_node_in_group("village_services")
	_check(market.take_sale(150) and market.market_left() == market.market_total() - 150, "150 gold sold today")
	res.add("wood", 100)
	market.get_economy().set_trade_prices({"wood": {"buy": 4, "sell": 2}})
	market.get_economy().sell_resource("prep:sell", "wood", 1)
	var left: int = market.market_left()
	res.add("potion:healing_potion", 1)
	_check(left < market.market_total() - 150 and AlchemyGuild3D.shop_trade(self, AlchemyGuild3D.SHOP[0], "sell") and market.market_left() < left, "the market and the alchemy guild share one purse")
	market.restore_market({"day": time.get_day_number(), "sold": 150})
	before = _stock()
	var saver := get_first_node_in_group("save_game_3d")
	_check(saver.save_slot(SLOT), "saved")
	prep.cancel("ammo")
	prep.cancel("pick")
	for i in 2:   # 두 번 불러와도 같다
		_check(saver.load_slot_now(SLOT), "loaded")
		await _frames(2)
		_check(_stock() == before and prep.summary() == "탄, 함정" and prep.count_of("ammo") == 2 and prep._field.traps_left() == traps and prep.auto, "the load brings back the same stock and the same preparation")
		_check(market.market_left() == market.market_total() - 150, "the market money is not refilled by loading")
	prep.cancel("ammo")
	prep.cancel("pick")
	_check(res.get_amount("wood") == before.wood + 20 + traps and res.get_amount("stone") == before.stone + 40 and not prep.cancel("ammo"), "a cancel after loading refunds exactly once")
	var old: Dictionary = SaveGame3D.read_slot(SLOT)
	old.erase("night_prep")
	old.erase("market")
	saver.apply(old)
	await _frames(2)
	_check(prep.summary() == "" and not prep.auto and prep._field.traps_left() == 0 and _stock() == before and market.market_left() == market.market_total(), "an older save has nothing prepared")
	# 아침 자동 저장이 비우기보다 먼저 돌았을 때: 어제 날짜의 준비가 그대로 들어 있다
	prep.from_snapshot({"day": time.get_day_number() - 1, "ammo": 2, "pick": "trap", "traps": 5, "paid": {"ammo": {"stone": 40}, "pick": {"wood": 5}}})
	_check(prep.summary() == "" and prep.has_last() and not prep.cancel("ammo") and not prep.cancel("pick") and _stock() == before, "yesterday's preparation cannot be refunded today")
	prep.from_snapshot({})

	# ── 창과 "오늘 할 일" ──
	_set_stock("herb", 300)
	var hud := get_nodes_in_group("command_hud_3d")[0]
	var rows: Array = hud._day_slats().filter(func(r): return r[0] == "prep")
	_check(rows.size() == 1 and rows[0][2] == "밤 준비: 아직 안 함" and rows[0].size() == 6, "today's list has the night row")
	rows[0][4].call()
	var ui: Control = get_first_node_in_group("night_prep_ui")
	_check(ui != null and ui.is_open() and hud._modal_open(), "the row opens the window and the window blocks the world")
	ui.find_child("AmmoRow", true, false).find_child("FillButton", true, false).pressed.emit()
	ui.find_child("TrapCard", true, false).find_child("ChooseButton", true, false).pressed.emit()
	_check(prep.summary() == "탄, 함정", "the buttons fill and choose")
	ui.find_child("TrapCard", true, false).find_child("CancelButton", true, false).pressed.emit()
	_check(prep.summary() == "탄" and ui.find_child("OilCard", true, false).find_child("ChooseButton", true, false) != null, "the card can be cancelled and the others stay open")
	ui.find_child("AutoButton", true, false).pressed.emit()
	_check(prep.auto and ui.find_child("AutoButton", true, false).text.contains("켜짐"), "auto starts off and one press turns it on")
	ui.find_child("AutoButton", true, false).pressed.emit()
	_check(not prep.auto, "and off again")
	# 방패를 고르고 요리를 누르면 그 부대에만, "모두"면 전부에. 같은 요리를 다시 누르면 거둔다
	var groups: Array = prep.ration_groups().keys()
	var tap := func(id: String): ui.find_child(id, true, false).pressed.emit()
	tap.call("Ration_" + str(groups[0]).replace(":", "_"))
	tap.call("Dish_meal_carrot_soup")
	_check(prep.ration_plan(groups[0]) == "meal_carrot_soup" and groups.slice(1).all(func(g): return prep.ration_plan(g) == ""), "a dish goes only to the chosen squad")
	tap.call("AllRations")
	tap.call("Dish_meal_hearty_stew")
	_check(groups.all(func(g): return prep.ration_plan(g) == "meal_hearty_stew"), "with everyone chosen the dish goes to all")
	tap.call("MealToggle")
	_check(prep.rations_active() and prep.summary().contains("부대 식사"), "the button reserves the meal")
	tap.call("MealToggle")
	tap.call("Dish_meal_hearty_stew")
	_check(not prep.rations_requested() and groups.all(func(g): return prep.ration_plan(g) == "") and ui.find_child("MealToggle", true, false).disabled, "the same dish again takes it back, and nothing can be reserved without a dish")
	prep.choose("trap")

	# ── 밤: 탄과 함정 ──
	before = _stock()
	await _turn()
	_check(not ui.is_open(), "the window closes at dusk")
	_check(prep.is_loaded(near) and prep.is_loaded(far) and not prep.cancel("ammo") and not prep.choose("oil") and _stock() == before, "at night the preparation is final")
	near._cd = 0.0
	var target := _enemy(near.muzzle() * Vector3(1, 0, 1) + Vector3(-14, 0, 0))
	await _frames(2)
	_check(near.shots > 0 and is_equal_approx(snappedf(near._cd, 0.1), Prep.AMMO_INTERVAL), "a loaded ballista reloads in %.1f s (%.2f)" % [Prep.AMMO_INTERVAL, near._cd])
	target.queue_free()
	near.set_physics_process(false)
	far.set_physics_process(false)
	var spot: Vector3 = prep._field._traps[0]
	var weak := _enemy(spot, 5000)
	await _frames(20)
	_check(weak.current_hp == 5000 - Field.TRAP_DAMAGE and prep._field.traps_left() == traps - 1, "one trap hits one enemy once")
	weak.global_position = prep._field._traps[3]
	await _frames(20)
	_check(weak.current_hp == 5000 - Field.TRAP_DAMAGE and prep._field.traps_left() == traps - 1, "the same enemy does not use up a second trap")
	weak.queue_free()

	# ── 아침: 사라지고 기록만 남는다 ──
	before = _stock()
	await _turn()
	_check(prep.summary() == "" and prep._field.traps_left() == 0 and not prep.is_loaded(near), "in the morning everything is used up")
	_check(res.get_amount("stone") >= before.stone and not prep.is_set("ammo") and not prep.cancel("ammo"), "used goods are not refunded")
	_check(hud._day_slats().filter(func(r): return r[0] == "prep")[0].size() == 7, "the row now offers the same as yesterday")
	before = _stock()
	_check(prep.repeat_last() == "" and prep.summary() == "탄, 함정" and res.get_amount("stone") == before.stone - 40, "one press repeats yesterday")
	_check(prep.repeat_last() == "" and res.get_amount("stone") == before.stone - 40, "a second press takes nothing")
	prep.cancel("ammo")
	prep.cancel("pick")
	_check(_stock() == before, "and it can still be cancelled")
	_set_stock("stone", 20)
	_check(prep.repeat_last().contains("바리스타 1대") and prep.count_of("ammo") == 1, "what could not be filled is told")
	prep.cancel("ammo")
	prep.cancel("pick")
	_check(prep.has_last(), "cancelling keeps yesterday's record")

	# ── 기름 ──
	_set_stock("stone", 300)
	prep.choose("oil")
	await _turn()
	var at: Vector3 = prep._field.center()
	var group := []
	for i in 3:
		group.append(_enemy(at + Vector3(i - 1.0, 0, 0)))
	await _frames(20)
	_check(not prep._field.is_burning(), "three enemies do not light the oil")
	group.append(_enemy(at + Vector3(0, 0, 3)))
	var outside := _enemy(at + Vector3(0, 0, Field.OIL_SIZE.y * 0.5 + 1.0))
	await _frames(20)
	_check(prep._field.is_burning() and group[0].current_hp == 5000 - Field.OIL_DAMAGE and outside.current_hp == 5000, "the fourth lights it, and only those inside burn")
	await _frames(int(Field.OIL_SECONDS * Engine.physics_ticks_per_second))
	_check(not prep._field.is_burning() and group[0].current_hp == 5000 - Field.OIL_DAMAGE * Field.OIL_SECONDS, "it burns %d seconds, then waits for the next surge" % Field.OIL_SECONDS)
	for e in group + [outside]:
		e.queue_free()
	await _turn()

	# ── 식사: 마을에서 싸우는 아군만 ──
	prep.choose("meal", "meal_hearty_stew")
	await _turn()
	var fighters := get_nodes_in_group("mercenaries_3d").filter(func(m): return m.get_parent() == world and "meal_attack_multiplier" in m)
	_check(fighters.size() > 0 and fighters.all(func(m): return is_equal_approx(m.meal_damage_taken_multiplier, Prep.MEAL_DAMAGE_TAKEN) and is_equal_approx(m.meal_attack_multiplier, 1.0 + prep.meal_attack("meal_hearty_stew"))), "%d fighters in the village are fed" % fighters.size())
	var arena := Node3D.new()
	root.add_child(arena)
	var away: Node = load("res://scenes/mercenary_3d.tscn").instantiate()
	away.merc_data = MercenaryData.new("prep_away", "원정")
	arena.add_child(away)
	_check(away.meal_attack_multiplier == 1.0 and away.meal_damage_taken_multiplier == 1.0, "a mercenary outside the village gets no meal")
	arena.queue_free()
	await _turn()
	_check(get_nodes_in_group("mercenaries_3d").filter(func(m): return "meal_attack_multiplier" in m and m.meal_attack_multiplier != 1.0).is_empty(), "the meal ends in the morning")

	# ── 매일 저절로 채우기 ──
	_set_stock("stone", 300)
	_set_stock("wood", 300)
	_check(prep.summary() == "", "off by default: a new day starts empty")
	await _turn()
	_check(prep.summary() == "" and res.get_amount("stone") == 300, "with auto off dusk takes nothing")
	await _turn()
	prep.from_snapshot({"day": time.get_day_number(), "last": {"ammo": true, "charge": true, "pick": "trap", "food": ""}, "auto": true})
	_set_stock("stone", 300)
	await _turn()
	_check(prep.summary() == "탄, 함정" and res.get_amount("stone") == 260 and prep.is_loaded(near), "with auto on dusk repeats the last preparation")
	main.queue_free()
	print("CHECKS %d FAILURES %d" % [checks, failures])
	quit(1 if failures > 0 else 0)
