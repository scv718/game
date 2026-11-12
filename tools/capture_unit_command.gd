extends SceneTree

## 유닛 지휘 캡처: 드래그 상자 선택 중 / 징집 후 대형 이동(금빛 고리) + 선택 패널.

const OUT := "D:/game-art/ui_review_20261104"


func _initialize() -> void:
	call_deferred("_run")


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [OUT, name])


func _run() -> void:
	root.size = Vector2i(1280, 720)
	DisplayServer.window_set_size(root.size)
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	root.get_node("ThreatSystem").set_auto_grow(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 40:
		await process_frame
	var mercs := root.get_node("MercenaryRoster")
	for s in [["cap_sword", "검사 칼", MercenaryData.MercClass.SWORDSMAN, "iron_vanguard"], ["cap_archer", "궁수 리아", MercenaryData.MercClass.ARCHER, "beastkin_archer"], ["cap_mage", "마법사 엘", MercenaryData.MercClass.MAGE, "greatstaff_mage"]]:
		var m := MercenaryData.new(s[0], s[1], s[2])
		m.set_defense_zone(MercenaryData.DefenseZone.WEST)
		MercSprite3D.assign_look(s[0], s[3])
		mercs.add_mercenary(m)
	root.get_node("VillageResources").add("gold", 200)
	var squads: Node = get_first_node_in_group("squad_roster_3d")
	squads.hire_leader()
	main.get_node("MercenaryHireSync3D")._sync()
	time.advance(time.get_phase_duration() + 0.1)
	for i in 10:
		await process_frame
	for e in get_nodes_in_group("enemies_3d"):
		e.queue_free()
	var roster: Node = get_first_node_in_group("mercenary_roster_3d")
	var cmd: UnitCommand3D = get_first_node_in_group("unit_command_3d")
	var base := Vector3(-60, 0, 20)
	var elites := ["cap_sword", "cap_archer", "cap_mage"].map(func(id): return roster.get_actor(id))
	for i in elites.size():
		elites[i].global_position = base + Vector3(i * 3.0, 0, 0)
		elites[i].defense_point = elites[i].global_position
	var sq: Array = squads.get_actors(squads.squads[0].id)
	for i in sq.size():
		sq[i].global_position = base + Vector3(-9 + (i % 3) * 2.0, 0, 5 + (i / 3) * 2.0)
		sq[i].defense_point = sq[i].global_position
	var cam_ctl := get_first_node_in_group("camera_controller_3d")
	cam_ctl.focus_area(base + Vector3(-1, 0, 0), Vector2(20, 11))
	for i in 120:
		await process_frame
	# 드래그 상자(놓기 전)
	var a: Vector2 = cmd.screen_pos(elites[0]) + Vector2(-40, -50)
	var b: Vector2 = cmd.screen_pos(elites[2]) + Vector2(40, 40)
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = a
	root.push_input(press)
	await process_frame
	var motion := InputEventMouseMotion.new()
	motion.position = b
	root.push_input(motion)
	for i in 3:
		await process_frame
	await _shot("unit_select_box")
	var release := press.duplicate()
	release.pressed = false
	release.position = b
	root.push_input(release)
	await process_frame
	cmd.select(sq, true)
	# 우클릭 이동: 전원 징집, 대형으로 앞으로
	cmd.order_move(base + Vector3(2, 0, 10))
	for i in 180:
		await physics_frame
	await _shot("unit_drafted_move")
	print("CAPTURE_DONE selected=", cmd.selected.size())
	quit(0)
