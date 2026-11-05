extends SceneTree

## 실제 창에서 전체화면 전환과 마우스 가두기 모드를 확인한다(헤드리스 불가).


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var s := root.get_node("GameSettings")
	var old_full: bool = s.fullscreen
	for i in 10:
		await process_frame
	DisplayServer.window_move_to_foreground()
	for i in 10:
		await process_frame
	print("focus=%s mouse_mode=%d (CONFINED=%d)" % [root.has_focus(), Input.mouse_mode, Input.MOUSE_MODE_CONFINED])
	s.set_fullscreen(true)
	for i in 20:
		await process_frame
	print("fullscreen mode=%d (FULLSCREEN=%d) size=%s" % [DisplayServer.window_get_mode(), DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.window_get_size()])
	s.set_fullscreen(false)
	for i in 20:
		await process_frame
	print("windowed mode=%d size=%s" % [DisplayServer.window_get_mode(), DisplayServer.window_get_size()])
	s.set_fullscreen(old_full)
	quit(0)
