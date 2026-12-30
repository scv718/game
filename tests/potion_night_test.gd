extends SceneTree
const B = preload("res://scripts/potion_reactions.gd")
var count := 0
var failed := 0
var clock
var res


func _initialize():
	run.call_deferred()


func check(ok, label):
	count += 1
	if not ok:
		failed += 1
	print("PASS " if ok else "FAIL ", label)


func spawn(pid, cls = MercenaryData.MercClass.MAGE):
	var a = load("res://scenes/mercenary_3d.tscn").instantiate()
	var m = MercenaryData.new(pid, pid, cls)
	a.merc_data = m
	root.add_child(a)
	a.set_physics_process(false)
	res.add("potion:" + pid, 2)
	check(m.equip_potion(pid, 1), "equip " + pid)
	return a


func run():
	res = root.get_node("VillageResources")
	clock = root.get_node("GameTime")
	clock.set_auto_advance(false)
	var enemy = load("res://scenes/enemy_3d.tscn").instantiate()
	enemy.setup("practice", "practice", "west")
	enemy.max_hp = 600
	root.add_child(enemy)
	enemy.current_hp = 600
	enemy.set_physics_process(false)
	enemy.set_meta("tier", "elite")
	var a = spawn("quench_potion")
	Runes3D.burn(a, 6, 3)
	a._tick_auto_potion()
	check(a.get_node("RuneBurn").left > 0 and a.merc_data.has_potion_slot(), "day")
	clock._phase = clock.Phase.NIGHT
	a.set_meta("squad_leader", false)
	a._tick_auto_potion()
	check(a.merc_data.has_potion_slot(), "soldier")
	a.set_meta("squad_leader", true)
	a._tick_auto_potion()
	check(a.get_node("RuneBurn").left == 0 and res.get_amount("potion:quench_potion") == 1, "night burn")
	a.merc_data.equip_potion("quench_potion", 1)
	Runes3D.burn(a, 6, 3)
	a._tick_auto_potion()
	check(a.get_node("RuneBurn").left > 0 and a.merc_data.has_potion_slot(), "no second use")
	clock._day_number += 1
	a._tick_auto_potion()
	check(a.get_node("RuneBurn").left == 0 and not a.merc_data.has_potion_slot(), "new night")
	a = spawn("vigor_tonic")
	B.engage(a)
	check(not a._potion_consumed, "no fatigue no use")
	a.merc_data.set_meta("night_fatigue", 0.6)
	a._receive_direct(10, enemy, null)
	check(is_equal_approx(a._fatigue(), 0.8), "half penalty restored")
	Runes3D.Combat.tick(a, 12.1)
	check(is_equal_approx(a._fatigue(), 0.6), "fatigue expiry")
	a = spawn("strength_draught")
	var dmg = a._get_attack_damage()
	Runes3D.Combat.direct({}, enemy, 10, null, Callable(), a)
	check(enemy.current_hp == 590 and a._get_attack_damage() == roundi(1.2 * dmg), "strength after first")
	Runes3D.Combat.tick(a, 8.1)
	check(a._get_attack_damage() == dmg, "strength expired")
	a = spawn("focus_draught")
	Runes3D.Combat.direct(Runes3D.Combat.action(a, true), enemy, 20)
	Runes3D.Combat.direct(Runes3D.Combat.action(a, true), enemy, 20)
	check(enemy.current_hp == 545 and a._potion_consumed, "first spell only")
	a = spawn("hunters_essence")
	var ally = spawn("hunters_essence")
	Runes3D.Combat.direct({}, enemy, 10, null, Callable(), a)
	Runes3D.Combat.direct({}, enemy, 10, null, Callable(), ally)
	check(enemy.current_hp == 524 and ally.merc_data.has_potion_slot(), "ally mark no duplicate")
	a.alive = false
	Runes3D.Combat.tick(enemy, 10.1)
	check(not Runes3D.Combat.state(enemy).has("hunter"), "mark expires after source death")
	for pid in ["ward_tonic", "blackglass_tonic", "mistleaf_tonic", "bronze_sap_tonic", "iron_skin_tonic", "stonehide_tonic"]:
		a = spawn(pid)
		var hp = a.current_hp
		var loss = {"ward_tonic":10, "blackglass_tonic":18, "mistleaf_tonic":21, "bronze_sap_tonic":21, "iron_skin_tonic":24, "stonehide_tonic":8}
		a._receive_direct(10 if pid == "stonehide_tonic" else 30, null, enemy, {"spell": true, "area": true})
		check(hp - a.current_hp == loss[pid] and a._potion_consumed, "direct " + pid + " " + str(hp - a.current_hp))
	var runtime = load("res://scripts/dungeon_runtime.gd").new()
	a = spawn("quench_potion")
	a.expedition_potion_use = runtime._use_packed_potion
	runtime._packed_potions.assign(["iron_skin_tonic", "healing_potion"])
	a.expedition_bottles = runtime._packed_potions
	runtime._party_actors["a"] = a
	runtime._apply_battle_start_potions()
	a.current_hp = 5
	a._tick_auto_potion()
	check(a.current_hp == 5 and a._potion_consumed and a.expedition_bottles == ["healing_potion"], "3D packed single use")
	var before = res.get_amount("potion:healing_potion")
	runtime._return_bottles()
	runtime._return_bottles()
	check(res.get_amount("potion:healing_potion") == before + 1 and a.merc_data.has_potion_slot(), "3D refund once")
	runtime.free()
	print("NIGHT %d/%d" % [count-failed,count])
	quit(int(failed > 0))
