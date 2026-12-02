extends SceneTree

## 2026-11-24: 건물 배치 모드에 들어가면 낮이라도 밤 전장 시점(각도·줌)으로 바뀌고, 나오면 돌아온다.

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
	cam._zoom_target = 2.4        # 사용자가 휠로 바꾼 줌
	_check(is_equal_approx(cam.get_pitch_target(), cam.day_pitch_degrees), "day pitch before build mode")
	placement.emit_signal("mode_changed", true)
	_check(cam.is_build_view(), "build view on")
	_check(is_equal_approx(cam.get_pitch_target(), cam.night_pitch_degrees), "build mode uses battlefield pitch")
	_check(is_equal_approx(cam.get_zoom_target(), cam.night_zoom), "build mode uses battlefield zoom")
	cam._on_phase_changed(0, 2)   # 배치 중 낮 바뀜에도 유지
	_check(is_equal_approx(cam.get_pitch_target(), cam.night_pitch_degrees), "phase change keeps build view")
	placement.emit_signal("mode_changed", false)
	_check(not cam.is_build_view(), "build view off")
	_check(is_equal_approx(cam.get_pitch_target(), cam.day_pitch_degrees), "day pitch restored")
	_check(is_equal_approx(cam.get_zoom_target(), 2.4), "previous zoom restored")
	print("BUILD_VIEW_CAMERA failures=%d" % failures)
	quit(1 if failures > 0 else 0)
