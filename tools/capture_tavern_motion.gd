extends SceneTree

## 실제 주점 진입 → 손님 선택 → 전체 화면 복귀를 녹화한다.
## Godot --path . --fixed-fps 30 --script res://tools/capture_tavern_motion.gd -- <출력 폴더>
const FPS := 30


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var folder := args[0] if not args.is_empty() else "user://tavern-motion"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	root.size = Vector2i(1280, 720)
	root.get_node("GameTime").set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	main.get_node("CameraController3D").edge_scroll_enabled = false
	for i in 35:
		await process_frame
	var ui := TavernInteriorUI.open_in(self)
	for i in 11 * FPS:
		if i == 5 * FPS and not ui._chars.is_empty():
			ui.select(ui._chars.keys()[0])
		elif i == 9 * FPS:
			ui.select("")
		await RenderingServer.frame_post_draw
		var result := root.get_texture().get_image().save_jpg(folder.path_join("f_%04d.jpg" % i), 0.95)
		if result != OK:
			push_error("주점 프레임 저장 실패: %s" % error_string(result))
			quit(1)
			return
	ui.close()
	await process_frame
	print("CAPTURE_DONE ", ProjectSettings.globalize_path(folder))
	quit(0)
