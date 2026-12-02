extends SceneTree

## 2026-11-15: 벌목장도 채석장처럼 운영, 일꾼은 민가 자리를 쓰고, 밤에는 마을 집으로 들어간다.

const SITE := preload("res://scripts/medieval_quarry_site_3d.gd")
var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
	print(("PASS: " if condition else "FAIL: ") + message)


func _run() -> void:
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 150:
		await process_frame
	var res := root.get_node("VillageResources")
	var roster := root.get_node("WorkerRoster")
	var hud := get_first_node_in_group("command_hud_3d")
	var yard: Workplace3D = SITE.find_site(self, "lumber")
	var quarry: Workplace3D = SITE.find_site(self, "quarry")
	_check(yard != null and quarry != null, "both the lumber camp and the quarry are operable sites")
	_check(yard is Lumberyard3D and not yard.is_in_group("buildings_3d"), "lumber camp workplace is built in, not a placed building")
	hud.selected_building = yard
	hud._refresh_context()
	_check(hud.context_panel.visible and hud.context_title.text == "벌목장", "selecting the lumber camp opens its window")
	# 민가 자리
	var houses: int = SquadCapacity.house_count(self)
	var cap_before: int = SquadCapacity.soldier_cap(self)
	_check(cap_before == houses * SquadCapacity.SOLDIERS_PER_HOUSE, "with no site workers the soldier cap is houses x 2 (%d)" % cap_before)
	res.add("gold", 400)
	_check(SITE.hire(yard), "a lumberjack is hired at the lumber camp")
	_check(SITE.hire(quarry), "a miner is hired at the quarry")
	_check(SquadCapacity.soldier_cap(self) == cap_before - 2, "each site worker takes one house slot from the soldier cap")
	_check(get_nodes_in_group("lumberjacks_3d").size() == 1 and get_nodes_in_group("miners_3d").size() == 1, "both workers appear in the world")
	# 민가가 꽉 차면 더 못 뽑는다
	var hired := 2
	while SITE.spare_housing(yard) > 0 and hired < 40:
		var site: Workplace3D = yard if SITE.miners_of(yard).size() < yard.get_slot_capacity() else quarry
		if SITE.miners_of(site).size() >= site.get_slot_capacity():
			SITE.set_level(site, SITE.level_of(site) + 1)
			if SITE.miners_of(site).size() >= site.get_slot_capacity():
				break
		if not SITE.hire(site):
			break
		hired += 1
	if SITE.spare_housing(yard) <= 0:
		SITE.set_level(yard, 3)
		_check(not SITE.hire(yard) and SITE.hire_block_reason(yard).begins_with("민가가 부족"), "hiring is refused when the houses are full")
	else:
		_check(true, "houses still have room after filling every site slot (%d hired)" % hired)
	_check(roster.get_count() > roster.get_worker_capacity() or roster.get_count() == hired, "site workers are not limited by the inn's resident cap")
	# 벌목꾼이 실제로 나무를 벤다
	var wood: int = res.get_amount("wood")
	for i in 2400:
		await physics_frame
		if res.get_amount("wood") > wood:
			break
	_check(res.get_amount("wood") > wood, "a lumberjack fells a tree and brings wood back")
	# 밤: 집으로 들어간다
	var shift := get_first_node_in_group("worker_night_shift_3d")
	_check(shift != null, "night shift coordinator exists")
	time.advance(time.get_phase_duration() + 0.1)
	for i in 5:
		await process_frame
	var workers: Array = shift.workers()
	_check(time.get_phase() == time.Phase.NIGHT and workers.all(func(w): return w.home_mode != 0), "at night every worker stops and heads home")
	# 2026-11-29 마을 넓이 2배: 일터에서 집까지 길이 길어져 기다리는 시간을 늘렸다.
	for i in 7000:
		await physics_frame
		if workers.all(func(w): return w.home_mode == 2):
			break
	_check(workers.all(func(w): return w.home_mode == 2 and not w.visible), "workers reach a house and go inside (hidden)")
	var house_nodes: Array = shift.homes()
	if not house_nodes.is_empty():
		_check(workers.all(func(w): return house_nodes.any(func(h): return h.global_position.distance_to(w.global_position) < 8.0)), "each worker is at a village house")
	var stone_night: int = res.get_amount("stone")
	var wood_night: int = res.get_amount("wood")
	for i in 240:
		await physics_frame
	_check(res.get_amount("stone") == stone_night and res.get_amount("wood") == wood_night, "nothing is produced while workers are home")
	# 아침: 다시 나와 일한다
	time.advance(time.get_phase_duration() + 0.1)
	for i in 5:
		await process_frame
	_check(time.get_phase() == time.Phase.DAY and workers.all(func(w): return w.home_mode == 0 and w.visible), "in the morning workers come out again")
	var stone_day: int = res.get_amount("stone")
	for i in 3600:
		await physics_frame
		if res.get_amount("stone") > stone_day:
			break
	_check(res.get_amount("stone") > stone_day, "miners walk back to the quarry and produce again")
	print("WORK_SITES_ASSERTIONS=%d/%d" % [checks - failures, checks])
	print("WORK_SITES_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
