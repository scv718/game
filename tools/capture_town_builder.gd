extends SceneTree

## 마을 건설 확인 캡처: 시작 마을(민가 6채 + 집터), 건설 목록(마을 분류), 길·성벽 구간을 놓은 뒤.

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
	await _shot("town_start_grass")
	var placement := main.get_node("BuildingPlacement3D")
	placement._toggle_catalog()
	await _shot("town_build_catalog")
	placement._toggle_catalog()
	var builder: TownBuilder3D = get_first_node_in_group("town_builder_3d")
	var resources := root.get_node("VillageResources")
	resources.add("wood", 200)
	resources.add("stone", 50)
	builder.begin("road_stone")
	builder.click_at(Vector3(-20, 0, -38))
	builder.click_at(Vector3(-20, 0, 0))
	builder.cancel()
	builder.begin("house")
	var built := 0
	for p in [Vector3(-60, 0, 62), Vector3(-36, 0, 62), Vector3(60, 0, 62), Vector3(-60, 0, -62), Vector3(40, 0, -40)]:
		builder.update_preview(p)
		if builder._valid and builder.click_at(p):
			built += 1
	print("HOUSES_BUILT=%d" % built)
	builder.cancel()
	builder.begin("move")
	camera.focus_area(Vector3(-30, 0, 10), Vector2(110, 62))
	builder._mouse = Vector2(800, 450)
	await _shot("town_move_mode")
	builder.cancel()
	print("CAPTURE_DONE")
	quit(0)
