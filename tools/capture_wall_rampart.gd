extends SceneTree

## 성벽 위 배치 캡처(2026-11-21): 밤에 서문 둘레 성벽 위 궁병·궁수, 성문 안쪽 창병, 그리고 작전판 방어선 칸.

const OUT := "D:/game-art/ui_review_20261121"


func _initialize() -> void:
	call_deferred("_run")


func _shot(name: String) -> void:
	for i in 20:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/rampart_%s.png" % [OUT, name])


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
	for s in [["cap_w1", "궁수 리아", MercenaryData.MercClass.ARCHER, "epic"], ["cap_w2", "마법사 엘", MercenaryData.MercClass.MAGE, "rare"], ["cap_w3", "검사 카엘", MercenaryData.MercClass.SWORDSMAN, "rare"]]:
		var m := MercenaryData.new(s[0], s[1], s[2])
		m.set_meta("grade", s[3])
		roster.add_mercenary(m)
	var squads: SquadRoster3D = get_first_node_in_group("squad_roster_3d")
	squads.muster()
	for i in 3:
		await process_frame
	for s in squads.squads:
		squads.set_post(s.id, WallRampart3D.POST)
	for id in ["cap_w1", "cap_w2", "cap_w3"]:
		DefensePosts3D.assign_merc(self, id, WallRampart3D.POST)
	var hud := get_first_node_in_group("command_hud_3d")
	hud.toggle_operations_board()
	OperationsBoard3D.find(self).show_tab("defense")
	await _shot("board")
	OperationsBoard3D.find(self).close_board()
	time.advance(time.get_phase_duration() + 0.1)
	for i in 200:
		await physics_frame
	var camera := main.get_node("CameraController3D")
	camera.focus_area(WallRampart3D.anchor(self) + Vector3(4, 0, 0), Vector2(110, 62))
	await _shot("night")
	print("ON_WALL ", get_nodes_in_group(WallRampart3D.GROUP).size())
	# 기어오르는 거미가 벽에 붙을 때까지 기다렸다가 찍는다
	var climber: Node3D = null
	var climbers := get_nodes_in_group("enemies_3d").filter(func(e): return e.get("can_climb") == true)
	print("CLIMBERS ", climbers.size())
	Engine.time_scale = 4.0
	for i in 6000:
		await physics_frame
		for e in get_nodes_in_group("enemies_3d"):
			if e.get("_climber") != null and e._climber.phase in [WallClimber3D.Phase.CLIMB, WallClimber3D.Phase.TOP]:
				climber = e
				break
		if climber != null:
			break
	Engine.time_scale = 1.0
	if climber != null:
		for i in 50:
			await physics_frame
		if is_instance_valid(climber):
			camera.focus_area(Vector3(climber.global_position.x, 0, climber.global_position.z), Vector2(56, 32))
		await _shot("climb")
		print("CLIMB_SHOT phase=", climber._climber.phase if is_instance_valid(climber) else -1)
	else:
		print("NO_CLIMBER")
	print("CAPTURE_DONE")
	quit(0)
