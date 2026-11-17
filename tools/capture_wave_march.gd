extends SceneTree

## 웨이브 행군 모양 캡처(2026-11-16): 밤이 되면 적 무리를 따라가며 두 번 찍고, 무리의 폭·길이를 출력한다.
## 사용: godot --path . -s res://tools/capture_wave_march.gd -- <tag>   결과: D:/game-art/wave_march_review/

const OUT := "D:/game-art/wave_march_review"


func _initialize() -> void:
	call_deferred("_run")


func _frames(n: int) -> void:
	for i in n:
		await process_frame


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
	if spawner != null:
		spawner.force_wave_scaling = true
	time.advance(time.get_phase_duration() + 0.1)
	await _frames(5)
	var cam := get_first_node_in_group("camera_controller_3d")
	Engine.time_scale = 3.0   # 행군을 빨리 보기 위해 3배속
	for shot in [["a", 600], ["b", 900], ["c", 900]]:
		await _frames(int(shot[1]))
		var pts: Array = []
		for e in get_nodes_in_group("enemies_3d"):
			if is_instance_valid(e) and e.alive and str(e.direction) == "west":
				pts.append((e as Node3D).global_position)
		if pts.is_empty():
			print("WAVE_MARCH no west enemies")
			continue
		var c := Vector3.ZERO
		for p in pts:
			c += p
		c /= pts.size()
		var minx := INF
		var maxx := -INF
		var minz := INF
		var maxz := -INF
		for p in pts:
			minx = minf(minx, p.x); maxx = maxf(maxx, p.x)
			minz = minf(minz, p.z); maxz = maxf(maxz, p.z)
		print("WAVE_MARCH %s n=%d center=(%.0f,%.0f) length_x=%.1f width_z=%.1f" % [shot[0], pts.size(), c.x, c.z, maxx - minx, maxz - minz])
		cam.focus_area(Vector3(c.x, 0, c.z), Vector2(maxf(90.0, (maxx - minx) * 1.4), maxf(50.0, (maxx - minx) * 0.8)))
		await _frames(200)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/%s_%s.png" % [OUT, tag, shot[0]])
	print("CAPTURE_DONE")
	quit(0)
