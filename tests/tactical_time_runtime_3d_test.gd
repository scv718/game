extends SceneTree

class Walker extends CharacterBody3D:
	func _physics_process(_delta: float) -> void:
		velocity = Vector3.RIGHT * 2
		move_and_slide()

var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
	print(("PASS: " if condition else "FAIL: ") + message)

func _run() -> void:
	var time := root.get_node("GameTime")
	time.set_auto_advance(true)
	var world: Node3D = load("res://scenes/world3d.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	var camera: Node = load("res://scenes/camera_controller_3d.tscn").instantiate()
	world.add_child(camera)
	var hud: Node = load("res://ui/hud_3d.tscn").instantiate()
	world.add_child(hud)
	var gate: Node3D = load("res://scenes/gate_3d.tscn").instantiate()
	world.add_child(gate)
	var enemy: Node3D = load("res://scenes/enemy_3d.tscn").instantiate()
	enemy.position = Vector3(0, 0, 4)
	world.add_child(enemy)
	enemy._gate_target = gate
	enemy.state = EnemyActor3D.EnemyState.GATE_ATTACK
	var walker := Walker.new()
	walker.position = Vector3(20, 0, 0)
	world.add_child(walker)
	await create_timer(.2).timeout
	_check(gate.current_hp < gate.max_hp, "actual enemy attacks before pause")
	_check(walker.position.x > 20, "physics actor moves before pause")
	var command_ui := get_first_node_in_group("command_hud_3d")
	# 게임 속도 버튼은 ESC 설정 창으로 옮겼다.
	var options: Node = load("res://ui/options_menu.tscn").instantiate()
	world.add_child(options)
	await process_frame
	options.speed_buttons[0].pressed.emit()
	var hp: int = gate.current_hp
	var position := walker.position
	var elapsed: float = time.get_phase_elapsed()
	await create_timer(1.1, true).timeout
	_check(paused, "tactical pause stops the scene simulation")
	_check(gate.current_hp == hp, "enemy damage stops while paused")
	_check(walker.position.is_equal_approx(position), "actor movement stops while paused")
	_check(is_equal_approx(time.get_phase_elapsed(), elapsed), "day and night clock stops while paused")
	_check(command_ui.can_process(), "command HUD remains interactive while paused")
	_check(camera.can_process(), "tactical camera remains available while paused")
	var camera_before: Vector3 = camera.position
	camera.pan_camera(Vector3(5, 0, 0))
	_check(not camera.position.is_equal_approx(camera_before), "paused camera can pan")
	options.speed_buttons[2].pressed.emit()
	_check(not paused and Engine.time_scale == 2, "HUD resumes simulation at 2x")
	elapsed = time.get_phase_elapsed()
	var started := Time.get_ticks_usec()
	await create_timer(.8, true, false, true).timeout
	var real_elapsed := float(Time.get_ticks_usec() - started) / 1000000
	var clock_elapsed: float = time.get_phase_elapsed() - elapsed
	_check(clock_elapsed > real_elapsed * 1.6 and clock_elapsed < real_elapsed * 2.5, "2x clock is doubled once, not quadrupled")
	_check(walker.position.x > position.x + 2.5, "2x affects actual physics movement")
	_check(gate.current_hp < hp, "enemy attacks resume")
	options.speed_buttons[1].pressed.emit()
	_check(Engine.time_scale == 1, "1x restores engine timing")
	time.set_time_scale(0)
	options.open()
	options.close()
	_check(paused, "closing options preserves tactical pause")
	time.set_time_scale(1)
	options.open()
	elapsed = time.get_phase_elapsed()
	await create_timer(.15, true).timeout
	_check(is_equal_approx(time.get_phase_elapsed(), elapsed), "options menu also freezes the clock")
	options.close()
	_check(not paused, "options closes back to the previous running state")
	time.set_time_scale(2)
	time.advance(time.get_phase_duration())
	if time.get_phase() == time.Phase.NIGHT:
		time.advance(time.get_phase_duration())
	_check(time.get_time_scale() == 1 and Engine.time_scale == 1, "new day restores actual simulation to 1x")
	time.set_time_scale(1)
	paused = false
	print("TACTICAL_TIME_ASSERTIONS=%d/%d" % [checks - failures, checks])
	print("TACTICAL_TIME_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
