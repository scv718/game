extends SceneTree

## 건설판 그림(ui/build/<이름>.png, 240x150)을 실제 마을 빈터에 세워 찍는다(2026-12-23). 헤드리스 불가.
## 사용: Godot --audio-driver Dummy --path . --position 10000,10000 -s res://tools/capture_build_icons.gd [-- 폴더]  폴더를 주면 거기에만 저장한다.

## [이름, 찍을 폭(칸), x, z, 위로 올려 볼 칸]. 서문 밖 나무 없는 풀밭.
const SHOTS := [["town_wall", 14.0, -185, 30, 1], ["wall", 9.0, -185, -30, 0], ["torch", 10.0, -205, 30, 3], ["mage_tower", 19.0, -205, -30, 5], ["road_dirt", 14.0, -222, 28, 0], ["road_stone", 14.0, -222, -56, 0]]


func _initialize() -> void:
	_run.call_deferred()


func _wait(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if not args.is_empty() else "res://ui/build"
	root.get_node("GameSettings").fullscreen = false
	root.get_node("GameSettings").apply_display()
	root.content_scale_size = Vector2i.ZERO
	root.size = Vector2i(1280, 800)
	root.position = Vector2i(10000, 10000)
	root.get_node("GameTime").set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _wait(30)
	for layer in root.find_children("*", "CanvasLayer", true, false):
		layer.visible = false
	var env: Node = get_first_node_in_group("environment_3d")
	env.follow_time_of_day = false
	env.apply_time_of_day(0.26)
	for id in ["wood", "stone"]:
		root.get_node("VillageResources").add(id, 500)
	var builder: Node = get_first_node_in_group("town_builder_3d")
	var rig := main.get_node("CameraController3D")
	for shot in SHOTS:
		var id: String = shot[0]
		var spot := Vector3(shot[2], 0, shot[3])
		if id == "wall":
			for i in 7:
				var low: Node3D = load("res://scenes/wall_3d.tscn").instantiate()
				low.position = spot + Vector3(i * 2 - 6, 0, 0)   # 가로(x)로 이어야 한 줄로 보인다
				main.get_node("World3D").add_child(low)
			for low in get_nodes_in_group("walls_3d"):
				low.refresh_visual()
		else:
			builder.begin(id)
			if id == "town_wall":
				builder._rotation = PI / 2
			if id.begins_with("road"):
				builder.click_at(spot + Vector3(0, 0, -11))
				builder.click_at(spot + Vector3(0, 0, 11))
			else:
				print(id, " placed ", builder.click_at(spot))
			builder.cancel()
		await _wait(4)
		rig.focus_area(spot - Vector3(shot[4], 0, 0), Vector2(shot[1], shot[1]))
		await _wait(12)
		rig.set_process(false)   # 줌을 여기서 정한다
		var cam := root.get_viewport().get_camera_3d()
		cam.size = float(shot[1]) / 1.6 if cam.keep_aspect == Camera3D.KEEP_HEIGHT else float(shot[1])
		await _wait(2)
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		image.resize(240, 150, Image.INTERPOLATE_LANCZOS)
		image.save_png("%s/%s.png" % [out, id])
		rig.set_process(true)
		print("ICON ", id, " cam ", cam.size, " ", cam.global_position)
	quit(0)
