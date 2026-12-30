extends SceneTree

const MEAL := "meal_combo_crop_meat"
const Recipes := preload("res://scripts/meal_catalog.gd")
var errors := 0
var checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, line: String) -> void:
	checks += 1
	if not ok:
		errors += 1
	print(("PASS " if ok else "FAIL ") + line)


func _run() -> void:
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	var expedition := root.get_node("DungeonExpedition")
	expedition.set_auto_explore(false)
	expedition.set_retreat_ratio(0.0)
	var dungeon := root.get_node("DungeonManager")
	dungeon.create_dungeon("ne_ruins")
	var merc := MercenaryData.new("ration_trial", "식사 검수", MercenaryData.MercClass.SWORDSMAN)
	merc.max_hp = 1800
	merc.attack_damage = 100
	root.get_node("MercenaryRoster").add_mercenary(merc)
	var stock := root.get_node("VillageResources")
	stock.add_food(MEAL, 1)
	expedition.begin_draft("ne_ruins")
	expedition.draft_add(merc.id)
	expedition.draft_cycle_food(merc.id)
	_check(expedition.depart() == "" and stock.get_food(MEAL) == 0, "normal expedition departure spends one bowl")
	expedition.step(21.0)
	_check(expedition.return_home(), "expedition can return before combat")
	expedition.step(21.0)
	_check(stock.get_food(MEAL) == 1, "unopened bowl comes back once")
	expedition.step(21.0)
	_check(stock.get_food(MEAL) == 1, "repeated processing leaves one returned bowl")

	stock.add("potion:strength_draught", 1)
	stock.add("potion:iron_skin_tonic", 1)
	expedition.begin_draft("ne_ruins")
	expedition.draft_add(merc.id)
	expedition.draft_cycle_food(merc.id)
	expedition.draft_members()[0].potions = ["strength_draught", "iron_skin_tonic"]
	_check(expedition.depart() == "", "same meal and two potion buffs depart together")
	expedition.step(21.0)
	_check(expedition.enter_node(expedition.choices()[0]), "first real map battle starts")
	var battle: DungeonPanelBattle = expedition.battle
	var unit: Dictionary = battle.party[0]
	_check(unit.meal_effects == Recipes.effects(MEAL), "meal attached only when opening first fight")
	_check(is_equal_approx(battle._direct_attack(unit), 120.0) and int(unit.rune_dmg) == 100, "Strength beats meal and rune base stays 100")
	var enemy: Dictionary = battle.enemies[0]
	var hp := int(unit.hp)
	battle._damage(enemy, unit, 100)
	_check(int(unit.hp) == hp - 96 and unit.potions == ["iron_skin_tonic"], "first node uses strength only and keeps wheat guard")
	for index in range(180):
		if expedition.state != expedition.State.IN_NODE:
			break
		expedition.step(0.5)
	var progressed: bool = expedition.continue_on()
	if progressed:
		var next: int = expedition.choices()[0]
		expedition.map.nodes[next].type = DungeonNodeMap.BATTLE
		progressed = expedition.enter_node(next)
	_check(progressed and expedition.battle != null and expedition.battle.party[0].meal_effects.is_empty(), "next combat has no food effect")
	if expedition.battle != null:
		var second: Dictionary = expedition.battle.party[0]
		hp = int(second.hp)
		expedition.battle._damage(expedition.battle.enemies[0], second, 100)
		_check(int(second.hp) == hp - 80 and second.potions.is_empty(), "second node uses the carried Iron Skin")
		expedition.retreat_from_battle()
	expedition.step(40.0)
	_check(stock.get_food(MEAL) == 0, "fighting consumes the opened bowl permanently")
	print("FOOD EXPEDITION CHECKS %d FAILED %d" % [checks, errors])
	quit(0 if errors == 0 else 1)
