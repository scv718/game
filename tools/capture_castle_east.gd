extends SceneTree

## 성 동쪽 이동 확인 캡처: 마을 전경(서문~성), 성 근접.

const OUT := "D:/game-art/ui_review_20261104"


func _initialize() -> void:
	call_deferred("_run")


func _shot(name: String) -> void:
	for i in 30:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [OUT, name])


func _run() -> void:
	root.size = Vector2i(1600, 900)
	DisplayServer.window_set_size(root.size)
	root.get_node("GameTime").set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 40:
		await process_frame
	var camera := main.get_node("CameraController3D")
	camera.focus_area(Vector3(-5, 0, 0), Vector2(230, 130))
	await _shot("castle_east_overview")
	camera.focus_area(Vector3(68, 0, 0), Vector2(80, 45))
	await _shot("castle_east_close")
	camera.focus_area(Vector3(0, 0, -55), Vector2(80, 45))
	await _shot("castle_east_old_site")
	print("CAPTURE_DONE")
	quit(0)
