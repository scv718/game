extends SceneTree

## 낮 마을을 걸어 다니는 일반병(VillagerLife3D) 캡처(2026-11-17). 결과: D:/game-art/mercs_ai/pixellab/townsfolk_day.png

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	root.size = Vector2i(1600, 900)
	DisplayServer.window_set_size(root.size)
	root.get_node("GameTime").set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	var life = null
	for i in 2000:
		await process_frame
		life = get_first_node_in_group("villager_life_3d")
		if life != null and life.villagers.size() > 0 and life.villagers.size() == life.target_count():
			break
	for i in 400:
		await process_frame
	print("TOWNSFOLK ", life.villagers.size())
	var cam := get_first_node_in_group("camera_controller_3d")
	cam.focus_area(Vector3(FortressLayout3D.PLAZA.x, 0, FortressLayout3D.PLAZA.y), Vector2(40, 22))
	for i in 90:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("D:/game-art/mercs_ai/pixellab/townsfolk_day.png")
	print("CAPTURE_DONE")
	quit(0)
