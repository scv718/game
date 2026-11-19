extends SceneTree

## 작전판 캡처(2026-11-19): 낮(배치 결과)·밤(적·아군 점).

const OUT := "D:/game-art/ui_review_20261118"


func _initialize() -> void:
	call_deferred("_run")


func _shot(name: String) -> void:
	for i in 12:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/ops_%s.png" % [OUT, name])


func _run() -> void:
	root.size = Vector2i(1280, 720)
	DisplayServer.window_set_size(root.size)
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 40:
		await process_frame
	var roster := root.get_node("MercenaryRoster")
	for s in [["cap_o1", "궁수 리아", MercenaryData.MercClass.ARCHER, "epic"], ["cap_o2", "검사 카엘", MercenaryData.MercClass.SWORDSMAN, "rare"], ["cap_o3", "마법사 엘", MercenaryData.MercClass.MAGE, "legendary"]]:
		var m := MercenaryData.new(s[0], s[1], s[2])
		m.set_meta("grade", s[3])
		roster.add_mercenary(m)
	var squads: SquadRoster3D = get_first_node_in_group("squad_roster_3d")
	squads.muster()
	for i in 3:
		await process_frame
	var hud := get_first_node_in_group("command_hud_3d")
	# 플레이어가 서문 밖에 지은 목책 두 구간 + 돌 성벽 한 구간(작전판 실시간 반영 확인)
	for spec in [[TownBuilder3D.WALL_STYLE, Vector3(-150, 0, -22)], [TownBuilder3D.WALL_STYLE, Vector3(-150, 0, 22)], [SiegeTarget3D.STONE_STYLE, Vector3(-160, 0, -30)]]:
		var piece := TownWall3D.make_segment(spec[0], FortressLayout3D.BUILDING_SCALE, TownBuilder3D.WALL_LENGTH)
		piece.set_meta(SiegeTarget3D.META_PLAYER_WALL, true)
		main.add_child(piece)
		piece.global_transform = Transform3D(Basis(Vector3.UP, PI / 2.0), spec[1])
	hud.toggle_operations_board()
	var board := OperationsBoard3D.find(self)
	for i in 3:
		await process_frame
	if squads.squads.size() > 0:
		board.assign({"kind": "squad", "id": squads.squads[0].id}, {"type": "zone", "zone": MercenaryData.DefenseZone.WEST})
	board.assign({"kind": "merc", "id": "cap_o2"}, {"type": "zone", "zone": MercenaryData.DefenseZone.WEST})
	board.assign({"kind": "merc", "id": "cap_o1"}, {"type": "tower", "tower": WatchTower3D.towers(self).front()})
	board.select({"kind": "merc", "id": "cap_o3"})
	var workers := root.get_node("WorkerRoster")
	for spec in [["마루", "quarry"], ["보리", "quarry"], ["도담", "lumber"]]:
		var worker := WorkerData.new("site_capture_" + spec[0], spec[0])
		workers.add_worker(worker)
		board._panorama_action(spec[1], {"kind": "worker", "id": worker.id})
	board._panorama_action("quarry", {})
	await _shot("village")
	board.show_field(true)
	await _shot("day")
	board.close_board()
	time.advance(time.get_phase_duration() + 0.1)
	for i in 120:
		await physics_frame
	hud.toggle_operations_board()
	board.show_field(true)
	await _shot("night")
	print("CAPTURE_DONE")
	quit(0)
