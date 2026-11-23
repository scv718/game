extends SceneTree

## 시간 따라 빛 바뀌기 확인 캡처(2026-11-23): 새벽·아침·한낮·오후·해질녘·저녁·밤 같은 자리를 찍는다.

const OUT := "D:/game-art/time_of_day_20261123"
const TIMES := [["_warmup", 0.0], ["0_dawn", 0.0], ["1_morning", 0.09], ["2_noon", 0.22], ["3_afternoon", 0.375], ["4_dusk", 0.47], ["5_evening", 0.52], ["6_night", 0.7]]


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	root.size = Vector2i(1280, 720)
	DisplayServer.window_set_size(root.size)
	root.get_node("GameTime").set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 60:
		await process_frame
	var env: Node = get_first_node_in_group("environment_3d")
	env.follow_time_of_day = false
	main.get_node("CameraController3D").focus_area(Vector3(-60, 0, 10), Vector2(110, 62))
	for i in 40:
		await process_frame
	for t in TIMES:
		env.apply_time_of_day(t[1])
		for i in 20:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/%s.png" % [OUT, t[0]])
	print("CAPTURE_DONE")
	quit(0)
