extends SceneTree

## 낮 마을 주민 = 일반병(VillagerLife3D): 낮에 소집된 일반병 수만큼 주민 차림으로 걸어 다니고, 밤이면 집으로 돌아가 사라진다.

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


func _run() -> void:
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _frames(60)
	var life: VillagerLife3D = get_first_node_in_group("villager_life_3d")
	_check(life != null, "villager life is part of the main scene")
	var wait := 0
	while life.villagers.size() < life.target_count() and wait < 1500:
		await process_frame
		wait += 1
	var want := life.target_count()
	var roster: SquadRoster3D = get_first_node_in_group("squad_roster_3d")
	_check(want > 0 and want == roster.total_soldiers(), "townsfolk count equals the mustered soldiers (%d)" % want)
	_check(life.villagers.size() == want, "residents walk the town by day (%d/%d)" % [life.villagers.size(), want])
	_check(life.villagers.all(func(v): return v.model != null and v.sprite == null and v.model.skeleton.get_bone_count() == 78), "every resident has one rig and no duplicate sprite")
	_check(life.villagers.all(func(v): return v.model.player.current_animation in ["idle", "walk"]), "each resident is playing a day clip")
	for i in VillagerLife3D.RESIDENT_LOOKS.size():
		var look: String = VillagerLife3D.RESIDENT_LOOKS[i]
		var bank := load(VillageBody3D.DIR + "motion/" + look + ".res") as AnimationLibrary
		_check(VillagerLife3D.resident_look(i) == look and bank != null and bank.get_animation("idle").track_get_key_count(0) == 97 and bank.get_animation("walk").track_get_key_count(0) == 49, look + " preserves both original 48 fps cycles")
	_check(VillagerLife3D.resident_look(0).begins_with("resident_") and VillagerLife3D.resident_look(5) != VillagerLife3D.resident_look(0), "townsfolk wear the resident looks, not soldier armor")
	var start := {}
	for v in life.villagers:
		start[v] = v.node.global_position
	await _frames(1200)
	var moved := life.villagers.filter(func(v): return start.has(v) and v.node.global_position.distance_to(start[v]) > 2.0).size()
	_check(moved >= want / 2, "villagers walk around the town (%d moved)" % moved)
	_check(life.villagers.all(func(v): return absf(v.node.global_position.y - WorldCoords3D.GROUND_Y) < 0.01), "villagers stay on the ground")
	_check(get_nodes_in_group("villagers_3d").all(func(n): return n.find_children("*", "CollisionObject3D", true, false).is_empty()), "villagers have no collision (do not block clicks or units)")
	time.advance(time.get_phase_duration() + 0.1)
	await _frames(5)
	_check(life.villagers.all(func(v): return v.going_home), "at night every villager heads home")
	var spawner := main.find_child("FirstEncounterSpawner3D", true, false)
	if spawner != null:
		spawner.set_count(0)
	var waited := 0
	while not life.villagers.is_empty() and waited < 3000:
		await process_frame
		waited += 1
	await _frames(2)
	_check(life.villagers.is_empty() and get_nodes_in_group("villagers_3d").is_empty(), "villagers are gone during the night")
	time.advance(time.get_phase_duration() + 0.1)
	await _frames(120)
	_check(life.villagers.size() == life.target_count(), "villagers come back out the next morning")
	print("VILLAGER_LIFE_ASSERTIONS=%d/%d" % [checks - failures, checks])
	print("VILLAGER_LIFE_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
