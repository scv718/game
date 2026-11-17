extends SceneTree

## 포탈에서 넘어오기 캡처(2026-11-16): 밤 시작 직후 서쪽 균열과 북쪽 균열에서 적이 나오는 순간.
## 사용: godot --path . -s res://tools/capture_portal_emerge.gd -- <tag>   결과: D:/game-art/portal_emerge_review/

const OUT := "D:/game-art/portal_emerge_review"


func _initialize() -> void:
	call_deferred("_run")


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [OUT, name])


func _run() -> void:
	var tag: String = OS.get_cmdline_user_args()[0] if not OS.get_cmdline_user_args().is_empty() else "now"
	root.size = Vector2i(1600, 900)
	DisplayServer.window_set_size(root.size)
	DirAccess.make_dir_recursive_absolute(OUT)
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _frames(40)
	var spawner := main.find_child("FirstEncounterSpawner3D", true, false)
	spawner.force_wave_scaling = true
	var wm := root.get_node("WaveManager")
	wm._wave_index = 4   # 5웨이브: 북쪽에서도 온다
	wm._nights_until_wave = 1
	var cam := get_first_node_in_group("camera_controller_3d")
	var west := WorldCoords3D.to_world_xz(MapLayout3D.outer_spawn_candidates()["west"])
	cam.focus_area(west + Vector3(-150, 0, 0), Vector2(200, 112))
	await _frames(200)
	time.advance(time.get_phase_duration() + 0.1)
	await _frames(4)
	await _shot("%s_west_0s" % tag)
	await _frames(20)
	await _shot("%s_west_03s" % tag)
	await _frames(70)
	await _shot("%s_west_15s" % tag)
	var xs: Array = []
	for e in get_nodes_in_group("enemies_3d"):
		if str(e.direction) == "west":
			xs.append(int(e.global_position.x))
	print("EMERGE west n=%d spawn_x=%d xs=%s" % [xs.size(), int(west.x), str(xs.slice(0, 12))])
	var north := WorldCoords3D.to_world_xz(MapLayout3D.outer_spawn_candidates()["north"])
	cam.focus_area(north + Vector3(0, 0, 40), Vector2(260, 146))
	await _frames(200)
	await _shot("%s_north" % tag)
	print("CAPTURE_DONE")
	quit(0)
