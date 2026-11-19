extends SceneTree

## 북쪽 땅 캡처(2026-11-19): 북쪽 포탈을 없앤 뒤 북쪽 관문 일대가 보통 들판·숲인지, 서쪽 포탈은 그대로인지.

const OUT := "D:/game-art/ui_review_20261118"


func _initialize() -> void:
	call_deferred("_run")


func _shot(name: String) -> void:
	for i in 30:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/north_%s.png" % [OUT, name])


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
	camera.focus_area(Vector3(-18, 0, -640), Vector2(260, 146))
	await _shot("frontier")
	camera.focus_area(Vector3(-1000, 0, 18), Vector2(320, 180))
	await _shot("west_portal")
	print("CAPTURE_DONE")
	quit(0)
