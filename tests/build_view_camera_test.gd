extends SceneTree

## 건물 배치에서도 정서향을 유지하고 종료 시 이전 줌을 복원한다.

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + label)
	if not ok:
		failures += 1


func _run() -> void:
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	var placement := Node.new()
	placement.add_user_signal("mode_changed", [{"name": "active", "type": TYPE_BOOL}])
	placement.add_to_group("building_placement_3d")
	root.add_child(placement)
	var cam: Node3D = load("res://scenes/camera_controller_3d.tscn").instantiate()
	root.add_child(cam)
	await process_frame
	await process_frame
	cam._on_phase_changed(0, 1)   # 낮
	var forward: Vector3 = -cam.get_camera().basis.z
	_check(forward.x < 0.0 and is_zero_approx(forward.z), "camera faces due west")
	_check(is_equal_approx(cam.pitch_degrees, -45.0), "camera starts at 45-degree elevation")
	var start: Vector3 = cam.position
	Input.action_press("move_up")
	cam._physics_process(1.0 / 60.0)
	Input.action_release("move_up")
	_check(cam.position.x < start.x and is_equal_approx(cam.position.z, start.z), "move up pans toward screen top")
	start = cam.position
	Input.action_press("move_right")
	cam._physics_process(1.0 / 60.0)
	Input.action_release("move_right")
	_check(cam.position.z < start.z and is_equal_approx(cam.position.x, start.x), "move right pans toward screen right")
	cam._adjust_zoom_target(cam.wheel_zoom_step)
	var previous: float = cam.get_zoom_target()
	_check(is_equal_approx(cam.get_pitch_target(), cam.day_pitch_degrees), "day pitch before build mode")
	placement.emit_signal("mode_changed", true)
	_check(cam.is_build_view(), "build view on")
	_check(is_equal_approx(cam.get_pitch_target(), -45.0), "build mode keeps 45-degree elevation")
	_check(is_equal_approx(cam.get_zoom_target(), cam.night_zoom), "build mode uses battlefield zoom")
	cam._on_phase_changed(0, 2)   # 배치 중 낮 바뀜에도 유지
	_check(is_equal_approx(cam.get_pitch_target(), cam.night_pitch_degrees), "phase change keeps build view")
	placement.emit_signal("mode_changed", false)
	_check(not cam.is_build_view(), "build view off")
	_check(is_equal_approx(cam.get_pitch_target(), cam.day_pitch_degrees), "day pitch restored")
	_check(is_equal_approx(cam.get_zoom_target(), previous), "previous zoom restored")
	cam.edge_scroll_enabled = false
	root.content_scale_size = Vector2i.ZERO
	cam.show_world_view(false, false, true)
	for wh in [Vector2i(1920, 1080), Vector2i(1280, 720), Vector2i(960, 540)]:
		root.size = wh
		await process_frame
		cam._process(1.0)
		_check(is_equal_approx(cam.get_camera().size, 195.0), "day size survives resize %s" % wh)
		var mouse := InputEventMouseMotion.new()
		mouse.position = Vector2(wh) * Vector2(0.65, 0.4)
		root.push_input(mouse, true)
		var point: Vector3 = cam.ground_point_from_screen(mouse.position)
		placement.emit_signal("mode_changed", true)
		for i in 12:
			cam._process(1.0 / 30)
		_check(point.distance_to(cam.ground_point_from_screen(mouse.position)) < 0.01, "build cursor stable %s" % wh)
		cam._process(1.0)
		_check(is_equal_approx(cam.get_camera().size, 210.0), "build size %s" % wh)
		placement.emit_signal("mode_changed", false)
		cam._process(1.0)
		_check(point.distance_to(cam.ground_point_from_screen(mouse.position)) < 0.01, "cancel cursor stable %s" % wh)
		for direction in [1, -1]:
			for i in 32:
				cam._adjust_zoom_target(direction * cam.wheel_zoom_step)
			cam._process(1.0)
			var limit := 84.0 if direction == 1 else 270.0
			_check(is_equal_approx(cam.get_camera().size, limit), "wheel limit %s at %s" % [limit, wh])
		cam._on_phase_changed(1, 2)
		cam._process(1.0)
		_check(is_equal_approx(cam.get_camera().size, 210.0), "night size %s" % wh)
		cam._on_phase_changed(0, 3)
	print("BUILD_VIEW_CAMERA failures=%d" % failures)
	quit(1 if failures > 0 else 0)
