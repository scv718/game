extends SceneTree

## 바리스타 캡처(2026-11-29): 서문 둘레 돌 성벽 구간 3곳에 바리스타를 올리고 밤에 쏘는 모습을 찍는다.

const OUT := "D:/game-art/walls/review"


func _initialize() -> void:
	call_deferred("_run")


func _shot(name: String) -> void:
	for i in 20:
		await process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(OUT)
	root.get_texture().get_image().save_png("%s/ballista_%s.png" % [OUT, name])


func _run() -> void:
	root.size = Vector2i(1280, 720)
	DisplayServer.window_set_size(root.size)
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 40:
		await process_frame
	var gate := WallRampart3D.anchor(self)
	var segs := get_nodes_in_group("town_wall_segments_3d").filter(func(s): return WallRampart3D.can_climb(s))
	segs.sort_custom(func(a, b): return WorldCoords3D.distance_xz(a.global_position, gate) < WorldCoords3D.distance_xz(b.global_position, gate))
	segs = segs.filter(func(s): return WorldCoords3D.distance_xz(s.global_position, gate) > 14.0)
	for s in segs.slice(0, 3):
		Ballista3D.mount(s)
	var camera := main.get_node("CameraController3D")
	var focus: Vector3 = segs[0].global_position if segs.size() > 0 else gate
	camera.focus_area(focus, Vector2(48, 27))
	await _shot("day")
	time.advance(time.get_phase_duration() + 0.1)
	# 성벽 바깥에 적 몇 마리를 세워 두고 쏘는 순간을 찍는다
	var world := get_first_node_in_group("world3d")
	var out := -(segs[0] as Node3D).global_transform.basis.z
	out.y = 0.0
	for i in 6:
		var e: EnemyActor3D = load("res://scenes/enemy_3d.tscn").instantiate()
		e.setup("cap_e%d" % i, "cap_e%d" % i, "west")
		e.records_death = false
		e.max_hp = 5000
		e.current_hp = 5000
		world.add_child(e)
		e.global_position = focus + out.normalized() * (12.0 + i * 3.0) + Vector3(randf_range(-4, 4), 0, randf_range(-4, 4))
		e.set_physics_process(false)
	for i in 230:
		await physics_frame
	camera.focus_area(focus, Vector2(48, 27))
	for b in Ballista3D.all(self):
		b._cd = 0.0
	for i in 2:
		await physics_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(OUT)
	root.get_texture().get_image().save_png("%s/ballista_night.png" % OUT)
	var shots := 0
	for b in Ballista3D.all(self):
		shots += b.shots
	print("BALLISTAS ", Ballista3D.all(self).size(), " SHOTS ", shots)
	quit(0)
