extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	root.size = Vector2i(1600, 900)
	DisplayServer.window_set_size(root.size)
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	var camera := main.get_node("CameraController3D")
	camera.focus_area(Vector3(-460, 0, 0), Vector2(620, 330))
	for i in 60:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("D:/game-art/ui_review_20261104/expanded_plains_day_1600x900.png")
	time.advance(time.get_phase_duration() + .1)
	for i in 20:
		await process_frame
	camera.focus_area(Vector3(-460, 0, 0), Vector2(620, 330))
	for i in 60:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("D:/game-art/ui_review_20261104/expanded_plains_night_1600x900.png")
	print("EXPANDED_PLAINS_CAPTURE=COMPLETE")
	quit()
