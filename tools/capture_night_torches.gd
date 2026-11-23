extends SceneTree

## 횃불대·밤 어둠 확인 캡처(2026-11-23): 서쪽 성벽 밖에 횃불대를 세우고 적을 세워 밤 화면을 찍는다.

const OUT := "D:/game-art/time_of_day_20261123"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	root.size = Vector2i(1280, 720)
	DisplayServer.window_set_size(root.size)
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 60:
		await process_frame
	var world := get_first_node_in_group("world3d")
	for z in [-28.0, 0.0, 28.0]:
		var t = load("res://scripts/torch_post_3d.gd").new()
		world.add_child(t)
		t.global_position = Vector3(-112, 0, z)
	var i := 0
	for x in [-106.0, -116.0, -128.0, -140.0]:
		for z in [-34.0, -14.0, 6.0, 24.0]:
			var e: Node = load("res://scenes/enemy_3d.tscn").instantiate()
			e.sprite_look = ["goblin_warrior", "skeleton_warrior", "orc_shieldbearer", "wolf"][i % 4]
			e.setup("cap_%d" % i, "cap", "west")
			e.records_death = false
			world.add_child(e)
			e.global_position = Vector3(x, 0, z + randf_range(-3, 3))
			i += 1
	time.advance(time.get_phase_duration() + 0.1)
	main.get_node("CameraController3D").focus_area(Vector3(-115, 0, 0), Vector2(70, 40))
	for k in 90:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/night_torches.png" % OUT)
	print("CAPTURE_DONE")
	quit(0)
