extends SceneTree
func _initialize():
	call_deferred("run")
func run():
	root.size = Vector2i(1600,900)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	var site := main.get_node("World3D/WorldContent3D/MedievalQuarrySite") as Node3D
	var controller := main.get_node("CameraController3D")
	var camera: Camera3D = controller.get_camera()
	controller.set_process(false)
	controller.set_physics_process(false)
	controller.set_process_unhandled_input(false)
	controller.position = site.position + Vector3(0,0,2)
	camera.size = 58.0
	camera.position = camera.basis * Vector3(0,0,170.0)
	for i in 130:
		await process_frame
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	var result := frame.save_png("D:/game-art/quarry_redesign_20261108/../quarry_pit/ingame_day.png")
	print("QUARRY_CAPTURE=", result)
	controller.pitch_degrees = controller.night_pitch_degrees
	controller._apply_fixed_orientation()
	camera.size = 60.0
	camera.position = camera.basis * Vector3(0,0,170.0)
	for i in 60:
		await process_frame
	await RenderingServer.frame_post_draw
	var tactical := root.get_texture().get_image().save_png("D:/game-art/quarry_redesign_20261108/../quarry_pit/ingame_tactical.png")
	print("QUARRY_TACTICAL_CAPTURE=", tactical)
	quit(maxi(result, tactical))
