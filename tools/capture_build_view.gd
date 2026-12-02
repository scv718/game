extends SceneTree

## 2026-11-24: 건설 모드 시점이 밤 전장 시점과 같은지 캡처(낮 평상시 → 건설 모드).

const OUT := "D:/game-art/ui_review_20261124"


func _initialize() -> void:
	call_deferred("_run")


func _shot(name: String) -> void:
	for i in 90:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/build_view_%s.png" % [OUT, name])
	print("saved ", name)


func _run() -> void:
	root.size = Vector2i(1280, 720)
	DisplayServer.window_set_size(root.size)
	root.get_node("GameTime").set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 60:
		await process_frame
	var camera := main.get_node("CameraController3D")
	# 서쪽 성벽 앞쪽을 화면 가운데에
	var walls := get_nodes_in_group("town_wall_segments_3d")
	var west := Vector3(-30, 0, 0)
	for w in walls:
		if w is Node3D and w.global_position.x < west.x:
			west = w.global_position
	camera.position = Vector3(west.x - 10.0, 0.0, west.z)
	print("camera at ", camera.position)
	await _shot("1_day_normal")
	var builder = get_first_node_in_group("town_builder_3d")
	print("begin ", builder.begin("watchtower"))
	print("build view ", camera.is_build_view(), " pitch ", camera.get_pitch_target())
	await _shot("2_build_mode")
	builder.cancel()
	print("after cancel pitch ", camera.get_pitch_target())
	await _shot("3_after_cancel")
	quit()
