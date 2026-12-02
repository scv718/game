extends SceneTree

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
	var world: Node3D = load("res://scenes/world3d.tscn").instantiate()
	root.add_child(world)
	var half := WorldCoords3D.WORLD_HALF_UNITS
	var shape: BoxShape3D = world.get_node("Ground/GroundShape").shape
	_check(shape.size == Vector3(2304, 1, 2304), "physical ground expands to 2304 square units")
	_check(world.get_bounds_aabb().size.x == shape.size.x, "physical ground and public bounds agree")
	for direction in ["North", "South", "West", "East"]:
		var wall: CollisionShape3D = world.get_node("Ground/Boundary" + direction)
		_check(is_equal_approx(maxf(absf(wall.position.x), absf(wall.position.z)), half), "boundary matches world size: " + direction)
	var spawn := WorldCoords3D.to_world_xz(MapLayout3D.outer_spawn_candidates()["west"])
	_check(spawn.x < -900 and WorldCoords3D.is_in_bounds_xz(spawn), "distant west spawn remains inside playable ground")
	_check(MapLayout3D.DEFENSE_PLAINS.size.x >= 1000, "broad defensive plain is at least 1000 units wide")
	var dungeon_script = load("res://scripts/dungeon_runtime.gd")
	_check(dungeon_script.ARENA_ORIGIN.z > half + 300, "dungeon arena remains outside expanded village")
	var time := root.get_node("GameTime")
	var travel_seconds := absf(spawn.x - FortressLayout3D.TOWN_GATES[0].x) / (90 * WorldCoords3D.PX_TO_UNIT)
	_check(time.night_duration > travel_seconds + 60, "default night includes natural march and combat margin")
	_check(time.day_duration >= 180, "management phase no longer uses 60 second test window")
	var camera: Node3D = load("res://scenes/camera_controller_3d.tscn").instantiate()
	root.add_child(camera)
	camera.focus_area(Vector3(-460, 0, 0), Vector2(620, 330))
	camera._process(1.0)
	var viewport_size := root.get_visible_rect().size
	for corner in [Vector2.ZERO, Vector2(viewport_size.x, 0), viewport_size, Vector2(0, viewport_size.y)]:
		_check(camera.ground_point_from_screen(corner).is_finite(), "far zoom keeps all viewport corners aimed at ground")
	var middle: Vector3 = camera.ground_point_from_screen(viewport_size / 2)
	_check(WorldCoords3D.distance_xz(middle, camera.global_position) < .1, "far zoom preserves center picking coordinates")
	print("EXPANDED_WORLD_ASSERTIONS=%d/%d" % [checks - failures, checks])
	print("EXPANDED_WORLD_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
