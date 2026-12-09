extends SceneTree

var controller: Node3D
var settings: Node
var time: Node
var coords: Script
var failures := 0
var checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	time = root.get_node("GameTime")
	time.set_auto_advance(false)
	coords = load("res://scripts/world_coords_3d.gd")
	controller = load("res://scenes/camera_controller_3d.tscn").instantiate()
	root.add_child(controller)
	for window_size in [Vector2i(1280, 720), Vector2i(2560, 720), Vector2i(720, 1280), Vector2i(6000, 2160)]:
		root.size = window_size
		root.content_scale_size = Vector2i.ZERO
		await process_frame
		for is_night in [false, true]:
			controller._on_phase_changed(1 if is_night else 0, 1)
			controller._process(1.0)
			for zoom in [2.0, 0.15]:
				controller._zoom_target = zoom
				controller._process(1.0)
				for direction in [Vector3(1, 0, 1), Vector3(-1, 0, -1), Vector3(1, 0, -1), Vector3(-1, 0, 1)]:
					controller.pan_camera(direction * 100000.0)
					_check_visible(true, direction)
		controller._on_phase_changed(0, 1)
		controller._zoom_target = 2.0
		controller._process(1.0)
		controller.pan_camera(Vector3(10000, 0, -10000))
		controller._zoom_target = 0.15
		for step in range(16):
			controller._process(0.05)
			_check_visible(false, Vector3.ZERO)
	controller.pan_camera(-controller.position)
	var before_focus := controller.position
	controller.focus_area(Vector3(3000, 0, 3000), Vector2(40, 50))
	controller.pan_camera(Vector3(1000, 0, 1000))
	_check(controller.position == Vector3(3040, 0, 3050), "dungeon retains local pan bounds")
	controller.clear_focus_area()
	_check(controller.position == before_focus, "leaving dungeon restores prior position")
	print("CAMERA_BOUNDARY checks=", checks, " failures=", failures)
	quit(1 if failures else 0)


func _check_visible(touch_edge: bool, direction: Vector3) -> void:
	var viewport := root.get_visible_rect().size
	var area: AABB = coords.world_bounds_aabb()
	var min_x: float = coords.WEST_VIEW_EDGE_X
	var min_z: float = coords.NORTH_VIEW_EDGE_Z
	var low := Vector3(INF, 0, INF)
	var high := Vector3(-INF, 0, -INF)
	for point in [Vector2.ZERO, Vector2(viewport.x, 0), Vector2(0, viewport.y), viewport]:
		var ground: Vector3 = controller.ground_point_from_screen(point)
		low = low.min(ground)
		high = high.max(ground)
	var valid := low.x >= min_x - 0.02 and high.x <= area.end.x + 0.02 and low.z >= min_z - 0.02 and high.z <= area.end.z + 0.02
	_check(valid, "screen stays within all four edges at %s (%s to %s)" % [viewport, low, high])
	if touch_edge:
		var side_x: float = high.x if direction.x > 0.0 else low.x
		var side_z: float = high.z if direction.z > 0.0 else low.z
		_check(absf(side_x - (area.end.x if direction.x > 0.0 else min_x)) < 0.02,
			"screen reaches the requested east/west edge")
		var north_limit := maxf(min_z, area.position.z - (high.z - low.z) * 0.5)
		_check(absf(side_z - (area.end.z if direction.z > 0.0 else north_limit)) < 0.02,
			"screen reaches the requested north/south limit")
		_check(controller.position.z >= area.position.z - 0.02, "camera pivot remains on playable ground")
		if direction.z < 0.0:
			_check(low.z < area.position.z, "north pan exposes the scenery beyond playable ground")


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL: ", label)