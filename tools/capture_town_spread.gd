extends SceneTree

## 마을 넓이 2배(2026-11-29) 확인 캡처: 마을 전체, 서문, 광장.
const OUT := "D:/game-art/town_westwall_20261129"


func _initialize() -> void:
	call_deferred("_run")


func _shot(name: String) -> void:
	for i in 30:
		await process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(OUT)
	root.get_texture().get_image().save_png("%s/%s.png" % [OUT, name])


func _run() -> void:
	root.size = Vector2i(1280, 720)
	DisplayServer.window_set_size(root.size)
	root.get_node("GameTime").set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 60:
		await process_frame
	var cam := main.get_node("CameraController3D")
	cam.focus_area(Vector3(0, 0, 0), Vector2(320, 180))
	await _shot("whole")
	cam.focus_area(Vector3(FortressLayout3D.TOWN_GATES[0].x, 0, FortressLayout3D.TOWN_GATES[0].y), Vector2(110, 62))
	await _shot("west_gate")
	cam.focus_area(Vector3(FortressLayout3D.PLAZA.x, 0, FortressLayout3D.PLAZA.y), Vector2(110, 62))
	await _shot("plaza")
	cam.focus_area(Vector3(FortressLayout3D.POST_POINTS.manor.x, 0, FortressLayout3D.POST_POINTS.manor.y), Vector2(110, 62))
	await _shot("keep")
	var fill := main.find_child("TownFill3D", true, false)
	print("TOWNFILL placed=", fill.get_placed_count() if fill != null else -1, " skipped=", fill._skipped if fill != null else -1)
	quit(0)
