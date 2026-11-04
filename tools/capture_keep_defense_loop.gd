extends SceneTree

var attacks := 0
var gate_attacks := 0
var failures := 0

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
	for i in 20:
		await process_frame
	var core: Node3D = main.get_node("World3D/Keep")
	core.defense_failed.connect(func(_core): failures += 1)
	for gate in get_nodes_in_group("gates_3d"):
		gate.set_closed()
	time.advance(time.get_phase_duration() + .1)
	time.set_auto_advance(true)
	for enemy in get_nodes_in_group("enemies_3d"):
		enemy.attack_performed.connect(func(target):
			if target == core:
				attacks += 1
			elif target is Gate3D:
				gate_attacks += 1)
	var camera := main.get_node("CameraController3D")
	camera.focus_area(Vector3(-450, 0, 0), Vector2(620, 300))
	for frame in 5400:
		if frame == 150:
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("D:/game-art/ui_review_20261104/keep_loop_approach.png")
		if frame == 1800:
			camera.focus_area(Vector3(-30, 0, -30), Vector2(120, 95))
		if core.current_hp < core.max_hp and attacks == 1:
			camera.focus_area(core.global_position, Vector2(38, 30))
		if not core.alive or time.get_phase() == time.Phase.DAY:
			break
		await process_frame
	for i in 10:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("D:/game-art/ui_review_20261104/keep_loop_result.png")
	print("KEEP_LOOP_HP=%d/%d CORE_ATTACKS=%d GATE_ATTACKS=%d FAILURES=%d NIGHT=%s" % [core.current_hp, core.max_hp, attacks, gate_attacks, failures, time.get_phase() == time.Phase.NIGHT])
	print("KEEP_LOOP_RESULT=" + ("PASS" if core.current_hp == 0 and attacks == 50 and failures == 1 else "FAIL"))
	time.set_time_scale(1)
	paused = false
	quit(0 if core.current_hp == 0 and attacks == 50 and failures == 1 else 1)
