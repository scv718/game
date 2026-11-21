extends SceneTree

## 옵션 창 소리 항목 캡처(2026-11-21).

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
	main.get_node("OptionsMenu").open()
	for i in 10:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("D:/game-art/ui_review_20261121/options_audio.png")
	print("CAPTURE_DONE")
	quit(0)
