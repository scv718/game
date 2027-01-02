extends SceneTree

## 2026-11-19 작전판: O 키로 열고, 카드를 성문 자리·감시탑에 놓아 배치한다. 낮엔 시간이 멈추고 밤엔 느려진다.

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


func _key(code: int) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.pressed = true
	root.push_input(e)
	await _frames(2)


func _run() -> void:
	root.size = Vector2i(1280, 720)
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _frames(60)
	var roster := root.get_node("MercenaryRoster")
	var archer := MercenaryData.new("ops_archer", "궁수 리아", MercenaryData.MercClass.ARCHER)
	archer.set_meta("grade", "rare")
	roster.add_mercenary(archer)
	var sword := MercenaryData.new("ops_sword", "검사 카엘", MercenaryData.MercClass.SWORDSMAN)
	sword.set_meta("grade", "rare")
	roster.add_mercenary(sword)
	var squads: SquadRoster3D = get_first_node_in_group("squad_roster_3d")
	squads.muster()
	await _frames(3)
	var hud := get_first_node_in_group("command_hud_3d")
	_check(hud.find_child("Dock_ops", true, false) != null, "the dock has an operations button")

	await _key(KEY_O)
	var board := OperationsBoard3D.find(self)
	_check(board != null and board.visible, "O opens the operations board")
	_check(is_zero_approx(time.get_time_scale()), "time stops while planning by day")
	await _frames(3)
	# 2026-11-19 목적별 두 탭: 생산(일꾼만) · 방어(병력 + 방어선 칸)
	_check(board._panorama.is_visible_in_tree(), "O opens the production tab (village staffing panorama)")
	_check(board._cards.get_children().all(func(c): return not str(c.name).begins_with("OpsSquad_") and not str(c.name).begins_with("OpsMerc_")), "the production tab lists workers only")
	board.show_tab("defense")
	await _frames(2)
	_check(board._lanes.is_visible_in_tree() and not board._panorama.is_visible_in_tree() and not board._map.is_visible_in_tree(), "the defense tab opens on the defense-line slots")
	_check(board.find_child("OpsMerc_ops_archer", true, false) != null and board.find_child("OpsMerc_ops_sword", true, false) != null, "elites are listed as cards")
	var squad_cards := board._cards.get_children().filter(func(c): return str(c.name).begins_with("OpsSquad_"))
	_check(squad_cards.size() == squads.squads.size() and squads.squads.size() > 0, "every squad has a card (%d)" % squad_cards.size())
	var lane_names := board._lanes.find_children("Lane_*", "Button", true, false).map(func(b): return str(b.name))
	_check(lane_names.has("Lane_front") and lane_names.has("Lane_camp") and lane_names.has("Lane_west_gate") and lane_names.has("Lane_square") and lane_names.has("Lane_small_gate"), "main posts and reserve gates are slots (%s)" % [lane_names])
	var lane_squad: Dictionary = squads.squads[0]
	board.select({"kind": "squad", "id": lane_squad.id})
	(board._lanes.find_child("Lane_square", true, false) as Button).pressed.emit()
	await _frames(1)
	_check(squads.get_squad(lane_squad.id).get("post") == "square" and board.selected.is_empty(), "pressing a slot sends the selected squad there")
	_check(String((board._lanes.find_child("Lane_square", true, false) as Button).text).contains(str(lane_squad.name)), "the slot lists who stands there")
	board.show_tab("production")
	await _frames(2)
	var site_roster := root.get_node("WorkerRoster")
	var worker := WorkerData.new("site_test_staff", "테스트 일꾼", WorkerData.Job.MINER)
	site_roster.add_worker(worker)
	var payload := {"kind": "worker", "id": worker.id}
	board.select(payload)
	board._panorama.destination.emit("quarry", board.selected)
	var quarry := OperationsBoard3D.Sites.find_site(self, "quarry")
	var lumber := OperationsBoard3D.Sites.find_site(self, "lumber")
	_check(worker.get_workplace() == quarry and quarry.has_worker(site_roster.get_actor(worker)), "assigning from the square starts a real quarry worker")
	board._panorama._drop_data(board._panorama.size * Vector2(0.88,0.5), payload)
	_check(worker.get_workplace() == lumber and lumber.has_worker(site_roster.get_actor(worker)) and worker.job == WorkerData.Job.LUMBERJACK, "dropping onto lumber transfers the worker and job")
	board._panorama.destination.emit("square", payload)
	_check(not worker.is_assigned() and not site_roster.get_workers_for_workplace(lumber).has(worker), "return to the square releases the job")
	var at := (board._panorama._feet("square", 0) - Vector2(0,9)) / board._panorama.LAND.get_size() * board._panorama.size
	_check(board._panorama._get_drag_data(at) == payload, "grab the actual waiting worker in the village scene")
	board._panorama_action("quarry", payload)
	_check(worker.get_workplace() == quarry and quarry.has_worker(site_roster.get_actor(worker)), "redeploy immediately while the previous actor retires")
	var blocked := WorkerData.new("site_block_check", "빈자리 확인", WorkerData.Job.MINER)
	site_roster.add_worker(blocked)
	site_roster.assign(blocked, quarry)
	var third := WorkerData.new("site_capacity_check", "만석 확인", WorkerData.Job.LUMBERJACK)
	site_roster.add_worker(third)
	site_roster.assign(third, lumber)
	board._panorama_action("quarry", {"kind":"worker","id":third.id})
	_check(third.get_workplace() == lumber and board.message.contains("자리"), "a full site keeps the original assignment")
	board._panorama.destination.emit("west_gate", {})
	_check(board._lanes.is_visible_in_tree(), "the west gate in the village scene opens the defense tab")
	board.show_field(true)
	_check(board._map.is_visible_in_tree() and not board._lanes.is_visible_in_tree(), "'map' opens the live field inside the defense tab")
	await _frames(3)
	# 부대 → 북문
	var sq: Dictionary = squads.squads[0]
	board.select({"kind": "squad", "id": sq.id})
	# 2026-11-19 서쪽 단일 전선: 진지(전방 목책·군사 구역·서문·광장 + 예비 북·동·남문)
	var front_pt: Vector2 = board._w(board.post_point("front"))
	_check(board.target_at(front_pt).get("post") == "front", "the front palisade post is a drop target")
	_check(board.assign(board.selected, board.target_at(front_pt)) and squads.get_squad(sq.id).get("post") == "front" and int(squads.get_squad(sq.id).zone) == MercenaryData.DefenseZone.WEST, "a squad placed on the front palisade holds it (west zone)")
	var front_world: Vector3 = DefensePosts3D.point_of(self, "front")
	_check(DefensePosts3D.rally(self, MercenaryData.DefenseZone.WEST, "front").distance_to(front_world) < 0.1 and front_world.x < -150.0, "the front post is out past the west gate (%.0f)" % front_world.x)
	board.select({"kind": "squad", "id": sq.id})
	var camp_button := board._post_buttons.get_children().filter(func(b): return b.text == DefensePosts3D.name_of("camp"))[0] as Button
	_check(not camp_button.disabled and camp_button.text == DefensePosts3D.name_of("camp"), "selecting a unit enables the camp command")
	camp_button.pressed.emit()
	_check(squads.get_squad(sq.id).get("post") == "camp" and camp_button.disabled, "camp command deploys the selected squad and clears selection")
	# 검사 → 광장 (끌어다 놓기 경로)
	board._drop(board._w(board.post_point("square")), {"kind": "merc", "id": "ops_sword"})
	_check(str(sword.get_meta("post", "")) == "square" and sword.defense_zone == MercenaryData.DefenseZone.WEST, "dropping an elite on the square post sets its post (%s / %s / role %s)" % [board.message, board.target_at(board._w(board.post_point("square"))), squads.role_of("ops_sword")])
	board._drop(board._w(board.post_point("east_gate")), {"kind": "merc", "id": "ops_sword"})
	_check(sword.defense_zone == MercenaryData.DefenseZone.EAST, "reserve gates still work (east)")
	# 궁수 → 감시탑, 검사 → 감시탑(거절)
	var tower: WatchTower3D = WatchTower3D.towers(self).front()
	var tower_pt: Vector2 = board._w(tower.global_position)
	_check(board.target_at(tower_pt).get("type") == "tower", "a watch tower is a drop target")
	_check(board.assign({"kind": "merc", "id": "ops_archer"}, board.target_at(tower_pt)) and tower.elite_id == "ops_archer", "an archer card placed on a tower climbs it")
	_check(not board.assign({"kind": "merc", "id": "ops_sword"}, board.target_at(tower_pt)) and board.message.contains("궁수"), "a swordsman cannot climb a tower (%s)" % board.message)
	# 궁수를 탑에서 성문으로
	board.assign({"kind": "merc", "id": "ops_archer"}, board.target_at(board._w(board.post_point("west_gate"))))
	_check(tower.elite_id == "" and archer.defense_zone == MercenaryData.DefenseZone.WEST, "moving the archer to the west gate takes it off the tower")
	# 북쪽 포탈 없음: 웨이브는 모두 서쪽
	var spawner := main.find_child("FirstEncounterSpawner3D", true, false)
	spawner.force_wave_scaling = true
	var plan: Array = spawner.wave_plan(8)
	_check(plan.size() > 0 and plan.all(func(e): return e.dir == "west"), "with the north portal gone every enemy comes from the west (%d)" % plan.size())
	spawner.force_wave_scaling = false
	# 실시간 지도: 마을 성벽이 그려지고, 새로 지은 성벽도 다음 갱신에 반영된다
	_check(board._terrain.find_world_3d() == main.get_viewport().find_world_3d(), "the board renders the gameplay world")
	var piece := TownWall3D.make_segment(TownBuilder3D.WALL_STYLE, FortressLayout3D.BUILDING_SCALE, TownBuilder3D.WALL_LENGTH)
	main.add_child(piece)
	piece.global_position = Vector3(-150, 0, -12)
	var id := piece.get_instance_id()
	_check(board._read_terrain_state().has(id), "building a wall invalidates the terrain")
	var before := board._read_terrain_state()
	piece.global_position.z += 24
	_check(before != board._read_terrain_state(), "moving the wall invalidates the terrain")
	var projected := board._camera.unproject_position(piece.global_position) / Vector2(board._terrain.size) * board._map.size
	_check(projected.distance_to(board._w(piece.global_position)) < 1.5, "ground orders and the terrain camera align")
	piece.queue_free()
	await _frames(2)
	_check(not board._read_terrain_state().has(id), "removing the wall invalidates the terrain")
	# 낮엔 지점 이동 불가
	_check(not board.assign({"kind": "merc", "id": "ops_sword"}, {"type": "point", "pos": Vector3(10, 0, 10)}) and board.message.contains("밤에만"), "free-point moves are night-only")
	await _key(KEY_O)
	_check(not board.visible and is_equal_approx(time.get_time_scale(), 1.0), "O closes the board and time resumes")

	# 밤: 느려지고 지점 이동
	time.advance(time.get_phase_duration() + 0.1)
	await _frames(20)
	hud.toggle_operations_board()
	_check(board.visible and is_equal_approx(Engine.time_scale, OperationsBoard3D.NIGHT_SLOW), "at night the board slows time")
	var actor: Node3D = get_first_node_in_group("mercenary_roster_3d").get_actor("ops_sword")
	if actor != null:
		var dest := actor.global_position + Vector3(12, 0, 0)
		_check(board.assign({"kind": "merc", "id": "ops_sword"}, {"type": "point", "pos": dest}) and actor.defense_point.distance_to(Vector3(dest.x, actor.global_position.y, dest.z)) < 0.1, "at night an elite can be sent to a map point")
	else:
		_check(false, "the swordsman is out at night")
	var free_squad: Dictionary = squads.squads.filter(func(s): return s.elite_id == "").front()
	var free_units: Array = squads.get_actors(free_squad.id)
	var squad_dest: Vector3 = free_units[0].global_position + Vector3(12, 0, 0)
	_check(board.assign({"kind": "squad", "id": free_squad.id}, {"type": "point", "pos": squad_dest}) and free_units.all(func(a): return a.drafted), "a leaderless squad card can order a move at night")
	_check(board.threat_counts() is Dictionary, "threat counts are readable")
	board.close_board()
	_check(is_equal_approx(Engine.time_scale, 1.0), "closing restores normal speed")
	print("OPS_BOARD_ASSERTIONS=%d/%d" % [checks - failures, checks])
	print("OPS_BOARD_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
