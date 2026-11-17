extends SceneTree

## 일반병(창병·궁병) 부대 밤 출전 캡처(2026-11-17). 결과: D:/game-art/mercs_ai/pixellab/militia_ingame_<tag>.png

func _initialize() -> void:
	call_deferred("_run")


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	root.size = Vector2i(1600, 900)
	DisplayServer.window_set_size(root.size)
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _frames(60)
	var spawner := main.find_child("FirstEncounterSpawner3D", true, false)
	spawner.set_count(0)
	time.advance(time.get_phase_duration() + 0.1)
	await _frames(20)
	var squads := get_first_node_in_group("squad_roster_3d")
	var actors: Array = []
	for sq in squads.squads:
		actors += squads.get_actors(sq.id)
	print("MILITIA soldiers=", actors.size(), " archers=", actors.filter(func(a): return a.merc_data.is_ranged()).size())
	var c := Vector3.ZERO
	for a in actors:
		c += a.global_position
	c /= maxf(1.0, actors.size())
	var cam := get_first_node_in_group("camera_controller_3d")
	cam.focus_area(c, Vector2(16, 9))
	await _frames(90)
	await RenderingServer.frame_post_draw
	var tag: String = OS.get_cmdline_user_args()[0] if not OS.get_cmdline_user_args().is_empty() else "a"
	root.get_texture().get_image().save_png("D:/game-art/mercs_ai/pixellab/militia_ingame_%s.png" % tag)
	print("CAPTURE_DONE")
	quit(0)
