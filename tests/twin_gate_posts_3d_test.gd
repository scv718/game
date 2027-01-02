extends SceneTree

## 두 앞문(2027-01-02): 부대의 처음 배치가 두 문으로 나뉘고 플레이어가 바꾼 자리는 그대로 남는다.
## 밤에는 두 문의 상태가 함께 보이고, 첫날 안내는 두 문의 수비 인원을 더하며, 주민은 온 도시에 흩어진다.

var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	checks += 1
	failures += 0 if ok else 1
	print(("PASS: " if ok else "FAIL: ") + message)


func _posts(squads: Node) -> Array:
	return squads.squads.map(func(s): return DefensePosts3D.post_of_squad(s))


func _run() -> void:
	seed(3)
	var w := "west_gate"
	var s := "small_gate"
	var plan := func(n: int) -> Array: return range(n).map(func(i): return SquadRoster3D.default_post(i, n))
	_check(plan.call(5) == [w, w, w, s, s] and plan.call(1) == [w] and plan.call(2) == [w, s] and plan.call(3) == [w, s, w], "default posts split the squads between both front gates")
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	root.size = Vector2i(1920, 1080)
	root.content_scale_size = root.size
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 60: await process_frame
	var squads := get_first_node_in_group("squad_roster_3d")
	var hud := get_first_node_in_group("command_hud_3d")
	_check(_posts(squads) == plan.call(squads.squads.size()) and squads.squads.size() >= 2, "a new game posts squads at both gates (%s)" % [_posts(squads)])
	var people: int = squads.total_soldiers() + squads.elite_list().size()
	var rows: Array = hud._day_slats().filter(func(r): return r[0] == "report")
	_check(rows.size() == 1 and str(rows[0][3]) == "두 성문 %d명" % people, "day guide counts both gates (%s)" % [rows.map(func(r): return r[3])])
	var res := root.get_node("VillageResources")
	for k in ["gold", "wood", "stone", "food"]: res.add(k, 5000)
	for i in 4: TrainingGround3D.upgrade(TrainingGround3D.find(self))
	squads.muster()
	_check(_posts(squads) == [w, w, w, s, s], "five squads stand three and two (%s)" % [_posts(squads)])
	squads.set_post(squads.squads[0].id, "square")
	squads.set_zone(squads.squads[4].id, MercenaryData.DefenseZone.WEST)
	squads.muster()
	_check(_posts(squads) == ["square", w, w, s, w], "posts chosen by the player survive a new muster (%s)" % [_posts(squads)])
	# 배치 화면: 이름판과 두 길의 적 표시는 줌과 자리가 바뀌어도 서로 겹치지 않는다
	hud._set_view(true)
	for i in 60: await process_frame
	var tags: Control = hud.find_child("BoardTags", true, false)
	tags.refresh()
	var cam: Node3D = main.get_node("CameraController3D")
	var home := cam.position
	var clashes := 0
	var flags_seen := 999
	var omens_seen := 999
	for size in [290.0, 230.0, 180.0, 130.0]:
		for shift in [Vector3.ZERO, Vector3(-30, 0, 20)]:
			for i in 30:
				cam.position = home + shift
				cam._target_size = size
				cam._camera.size = size
				await process_frame
			var flags: Array = tags.flags.values().filter(func(b): return b.visible).map(func(b): return b.get_rect())
			var omens: Array = tags.omens.values().filter(func(o): return o.visible).map(func(o): return Rect2(o.position + Vector2(-17, -2) * tags.k, Vector2(34, 97) * tags.k))
			if size == 290.0 and shift == Vector3.ZERO:
				flags_seen = flags.size()
				omens_seen = omens.size()
			var all := flags + omens
			for i in all.size():
				for j in i:
					clashes += int(all[i].intersects(all[j]))
	_check(flags_seen == 6 and omens_seen == 2, "every main post and both roads are marked (%d, %d)" % [flags_seen, omens_seen])
	_check(clashes == 0, "deployment tags never overlap (%d)" % clashes)
	hud._set_view(false)
	# 주민: 50초 동안 걷게 한 뒤 가장 붐비는 반경 12 안의 사람 수
	var life: VillagerLife3D = get_first_node_in_group("villager_life_3d")
	var wait := 0
	while life.villagers.size() < life.target_count() and wait < 1500:
		await process_frame
		wait += 1
	var worst := 0
	for k in 6:
		for i in 500: await process_frame
		for v in life.villagers:
			worst = maxi(worst, life.villagers.filter(func(o): return o.node.global_position.distance_to(v.node.global_position) < 12.0).size())
	_check(life.villagers.size() >= 25 and worst <= 8, "townsfolk spread over the town (%d people, %d in the busiest spot)" % [life.villagers.size(), worst])
	main.get_node("FirstEncounterSpawner3D").set_count(0)
	time.advance(time.get_phase_duration() + 0.1)
	for i in 10: await process_frame
	hud._refresh()
	var watch: Node = main.find_child("Watch", true, false)
	_check(watch.gate_plate.is_visible_in_tree() and watch.gate_plate.accessibility_name == "정문 100%", "main gate plate (%s)" % watch.gate_plate.accessibility_name)
	_check(watch.small_plate.is_visible_in_tree() and watch.small_plate.accessibility_name == "작은 문 100%", "small gate plate (%s)" % watch.small_plate.accessibility_name)
	_check(not watch.alert_plate.visible, "no alert plate while the manor is whole")
	var parties: Array = hud._field.line.parties
	_check(not parties.any(func(b): return b.get_rect().intersects(watch.small_plate.get_rect())), "squad badges stay clear of the gate plates")
	# 예고한 수 = 실제로 두 길로 갈린 수(고비를 나눈 실제 웨이브)
	var spawner: Node = main.get_node("FirstEncounterSpawner3D")
	spawner.force_wave_scaling = true
	for wave in [1, 7]:
		root.get_node("WaveManager")._wave_index = wave
		spawner._night_active = false
		spawner._enemies.clear()
		spawner.spawn_encounter()
		var went := {"west": 0, "small": 0}
		for foe in spawner._enemies:
			went[str(foe.get_meta("route_gate"))] += 1
		_check(went == spawner.gate_forecast(wave) and went.west > went.small, "wave %d splits as forecast (%s, %s)" % [wave, went, spawner.gate_forecast(wave)])
	print("TWIN_GATE_POSTS=%d/%d" % [checks - failures, checks])
	quit(0 if failures == 0 else 1)
