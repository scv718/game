extends SceneTree

## 일꾼 도트 스프라이트 실제 렌더 확인: 광장 옆에 벌목꾼·광부를 세우고 걷기/작업 모션을 찍는다.

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	root.size = Vector2i(1280, 720)
	DisplayServer.window_set_size(root.size)
	root.get_node("GameTime").set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 40:
		await process_frame
	var world := main.get_node("World3D")
	var specs := [["res://scenes/lumberjack_3d.tscn", Vector3(-6, 0, 22), "work_east"], ["res://scenes/lumberjack_3d.tscn", Vector3(-2, 0, 22), "walk_south"],
		["res://scenes/miner_3d.tscn", Vector3(2, 0, 22), "work_east"], ["res://scenes/miner_3d.tscn", Vector3(6, 0, 22), "walk_south"]]
	for spec in specs:
		var actor: Node3D = load(spec[0]).instantiate()
		actor.position = spec[1]
		world.add_child(actor)
		await process_frame
		actor.set_physics_process(false)
		actor._worker_sprite.play(StringName(spec[2]))
	var camera := main.get_node("CameraController3D")
	camera.focus_area(Vector3(0, 0, 20), Vector2(30, 17))
	for i in 25:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("D:/game-art/ui_review_20261104/workers_ingame.png")
	print("CAPTURE_DONE")
	quit(0)
