extends SceneTree

## 건설 미리보기 캡처(2026-11-21): 목책·감시탑·민가를 놓기 전 미리보기가 보이는지.

const OUT := "D:/game-art/ui_review_20261121"


func _initialize() -> void:
	call_deferred("_run")


func _shot(name: String) -> void:
	for i in 10:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/build_%s.png" % [OUT, name])


func _frames_n(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	root.size = Vector2i(1280, 720)
	DisplayServer.window_set_size(root.size)
	root.get_node("GameTime").set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 60:
		await process_frame
	var res := root.get_node_or_null("VillageResources")
	if res != null:
		for k in ["wood", "stone"]:
			res.add(k, 500)
	var camera := main.get_node("CameraController3D")
	var spot := Vector3(-60, 0, 40)
	camera.focus_area(spot, Vector2(70, 40))
	for i in 10:
		await process_frame
	var builder = get_first_node_in_group("town_builder_3d")
	var vp_center := Vector2(root.size) * 0.5
	for m in ["town_wall", "watchtower", "house"]:
		builder.begin(m)
		builder._mouse = vp_center
		builder.update_preview(spot)
		print(m, " ", builder.preview_state())
		await _shot(m)
	# 겹치는 자리(빨강): 기존 건물 위
	builder.begin("house")
	builder.update_preview(Vector3(-16, 0, 4))
	print("blocked ", builder.preview_state())
	camera.focus_area(Vector3(-16, 0, 4), Vector2(70, 40))
	await _shot("blocked")
	# 성벽 자석: 목책 하나를 짓고 그 끝 근처를 가리키면 하늘색으로 딱 붙는다
	builder.begin("town_wall")
	builder.click_at(spot)
	await _frames_n(3)
	var first: Node3D = get_nodes_in_group("town_wall_segments_3d").back()
	var dx := Vector3(first.global_transform.basis.x.x, 0, first.global_transform.basis.x.z).normalized()
	builder._rotation = deg_to_rad(12.0)
	builder.set_process(false)
	builder.update_preview(first.global_position + dx * 13.5 + Vector3(0, 0, 1.5))
	print("snap ", builder.preview_state())
	camera.focus_area(first.global_position + dx * 6.0, Vector2(50, 28))
	await _shot("snap")
	builder.cancel()
	print("CAPTURE_DONE")
	quit(0)
