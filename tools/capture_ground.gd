extends SceneTree

## 지면 비교 캡처: godot --path . -s res://tools/capture_ground.gd -- [old|new]
## 마을 광장·흙길, 서쪽 군사 구역, 바깥 풀밭 세 곳을 찍는다.

const OUT := "D:/game-art/ui_review_20261104"


func _initialize() -> void:
	call_deferred("_run")


func _shot(name: String) -> void:
	for i in 20:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/ground_%s.png" % [OUT, name])


func _run() -> void:
	var tag := "new"
	if "old" in OS.get_cmdline_user_args():
		tag = "old"
		GroundTiles3D.use_pixel_textures = false
	root.size = Vector2i(1280, 720)
	DisplayServer.window_set_size(root.size)
	root.get_node("GameTime").set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 40:
		await process_frame
	var camera := main.get_node("CameraController3D")
	var plaza: Vector3 = FortressLayout3D.PLAZA
	camera.focus_area(Vector3(plaza.x, 0, plaza.y), Vector2(60, 34))
	await _shot("%s_village" % tag)
	var mil := FortressLayout3D.MILITARY.get_center()
	camera.focus_area(Vector3(mil.x, 0, mil.y), Vector2(60, 34))
	await _shot("%s_military" % tag)
	camera.focus_area(Vector3(60, 0, -140), Vector2(60, 34))
	await _shot("%s_field" % tag)
	print("CAPTURE_DONE ", tag)
	quit(0)
