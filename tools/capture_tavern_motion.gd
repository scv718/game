extends SceneTree

## 주점 움직임 캡처(2026-11-23): 주점 화면을 0.15초 간격으로 찍어 움직이는 그림(GIF)을 만든다.

const OUT := "D:/game-art/interior_motion_20261123/capture"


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
	DirAccess.make_dir_recursive_absolute(OUT)
	var ui = load("res://scripts/tavern_interior_ui.gd").open_in(self)
	for i in 30:
		await process_frame
	# 확인용: 앉은 손님을 마시기·이야기 자세로 바꿔 움직임 그림을 본다(게임에서는 자리마다 임의로 정해진다)
	var poses := ["drink", "talk", "drink", "talk"]
	var pi := 0
	for id in ui._chars.keys():
		var node: Control = ui._chars[id]
		var c: Dictionary = node.get_meta("candidate")
		var seat: Dictionary = node.get_meta("seat")
		node.get_parent().remove_child(node)
		node.queue_free()
		ui._chars.erase(id)
		ui._add_character(c, seat, {"pose": poses[pi % poses.size()], "flip": false})
		pi += 1
	ui._layout()
	for i in 10:
		await process_frame
	for k in 40:
		await create_timer(0.15).timeout
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/f_%02d.png" % [OUT, k])
	print("CAPTURE_DONE")
	quit(0)
