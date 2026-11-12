extends SceneTree

## ESC 메뉴 저장 줄 캡처. 사용자 슬롯(manual/auto)은 건드리지 않고 verify_tmp 슬롯만 만든다.

const OUT := "D:/game-art/ui_review_20261104"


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
	var service := get_first_node_in_group("save_game_3d")
	print("SAVE_VERIFY_TMP=", service.save_slot("verify_tmp"))
	main.get_node("OptionsMenu").open()
	for i in 20:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/win_save_menu.png" % OUT)
	print("CAPTURE_DONE")
	quit(0)
