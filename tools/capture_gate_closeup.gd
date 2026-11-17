extends SceneTree

## 성문 근접 캡처: 서문(닫힘·열림·70%·30%·붕괴)과 북문. 결과 D:/game-art/gate_v2/review/
## 사용: godot --path . -s res://tools/capture_gate_closeup.gd [-- tag]

const OUT := "D:/game-art/gate_v2/review"


func _initialize() -> void:
	call_deferred("_run")


func _shot(name: String) -> void:
	for i in 50:
		await process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(OUT)
	root.get_texture().get_image().save_png("%s/%s.png" % [OUT, name])


func _run() -> void:
	var tag: String = OS.get_cmdline_user_args()[0] if not OS.get_cmdline_user_args().is_empty() else "now"
	root.size = Vector2i(1280, 720)
	DisplayServer.window_set_size(root.size)
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 60:
		await process_frame
	var cam := get_first_node_in_group("camera_controller_3d")
	var gates := {}
	for g in get_nodes_in_group("gates_3d"):
		if g.get("passage_size") != null:
			gates[g.get_direction()] = g
	var west: Node3D = gates["west"]
	cam.focus_area(west.global_position, Vector2(26, 14))
	for i in 90:
		await process_frame
	# 2026-11-16: 서문이 2.5배로 커져 근접 화면에 다 안 들어온다. 중간 거리 열림/닫힘을 먼저 찍는다.
	cam.focus_area(west.global_position, Vector2(70, 40))
	for i in 90:
		await process_frame
	west.set_open(false)
	await _shot("%s_west_mid_closed" % tag)
	west.set_open(true)
	await _shot("%s_west_mid_open" % tag)
	cam.focus_area(west.global_position, Vector2(26, 14))
	for i in 90:
		await process_frame
	west.set_open(false)
	await _shot("%s_west_closed" % tag)
	west.set_open(true)
	await _shot("%s_west_open" % tag)
	west.set_open(false)
	west.take_damage(int(west.max_hp * 0.4))
	await _shot("%s_west_70" % tag)
	west.take_damage(int(west.max_hp * 0.35))
	await _shot("%s_west_30" % tag)
	west.take_damage(99999)
	await _shot("%s_west_0" % tag)
	var north: Node3D = gates["north"]
	cam.focus_area(north.global_position, Vector2(26, 14))
	for i in 90:
		await process_frame
	await _shot("%s_north" % tag)
	cam.focus_area(west.global_position + Vector3(40, 0, 0), Vector2(110, 62))
	for i in 90:
		await process_frame
	await _shot("%s_town_wide" % tag)
	print("CAPTURE_DONE")
	quit(0)
