extends SceneTree

## 2026-12-10 남쪽 숲·던전 접근로(MapZones3D DungeonApproachTrail·SouthernWoodlandTrail·DungeonFoothill).
## 던전 뒤 바위 언덕은 충돌·건설 금지·길찾기 제외, 입구 계단 앞은 열림, 다리 동쪽→던전 계단·남문→남쪽 풀밭·북쪽 접근은 길이 이어짐,
## 던전 클릭은 원정 창을 연다. 원본 검사 D:/game-art/south_dungeon_20261210/check.gd.

var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	root.get_node("GameTime").set_auto_advance(false)
	var main := (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	root.add_child(main)
	current_scene = main
	var nature := get_first_node_in_group("natural_world_3d")
	var zones := nature.get_node("MapZones3D")
	var nav := get_first_node_in_group("navigation_3d")
	for i in 15:
		await physics_frame
	var nav_map: RID = nav.get_navigation_map()
	for i in 300:
		if NavigationServer3D.map_get_closest_point(nav_map, Vector3(-18, 0, -310)).distance_to(Vector3(-18, 0, -310)) < 1.0:
			break
		await create_timer(0.1).timeout
	var space := (main as Node3D).get_world_3d().direct_space_state
	var footprint := zones.get_node("DungeonFoothillFootprint")
	var cover := Vector3(482, 0, -635)
	_check(_ray(space, cover, CollisionLayers3D.BUILDING).get("collider") == footprint, "rear rock has physical collision")
	var placement := main.get_node("BuildingPlacement3D")
	placement._building_type = "cuteskull/House_1_1"
	_check(not placement._is_valid_position(cover), "rock rejects construction")
	_check(NavigationServer3D.map_get_closest_point(nav_map, cover).distance_to(cover) > 2.0, "rock excluded from movement")
	var entry := Vector3(501, 0, -599)
	_check(_ray(space, entry, CollisionLayers3D.BUILDING).is_empty(), "entry steps approach stays open")
	var bridge := Vector3(398, 0, 8)
	print("nav bridge=", NavigationServer3D.map_get_closest_point(nav_map, bridge), " entry=", NavigationServer3D.map_get_closest_point(nav_map, entry))
	_check(nav.is_target_reachable(bridge, entry), "east side of bridge reaches dungeon steps")
	var south_a := Vector3(0, 0, 305)
	var south_b := Vector3(102, 0, 684)
	_check(nav.is_target_reachable(south_a, south_b), "south gate road reaches the meadow")
	var entrance := zones.get_node("DungeonEntranceInteract") as Node3D
	var cam := main.get_node("CameraController3D")
	cam.focus_area(Vector3(501, 0, -600), Vector2(68, 38))
	for i in 10:
		await process_frame
	var screen: Vector2 = cam.get_camera().unproject_position(entrance.global_position)
	main.get_node("OptionsMenu").hide()
	var selection := get_first_node_in_group("world_selection_3d")
	_check(selection.select_at_screen_position(screen) == entrance, "world click selects dungeon")
	var ui := get_first_node_in_group("expedition_ui")
	_check(ui != null and ui.is_visible(), "dungeon click opens expedition UI")
	_check(nav.is_target_reachable(Vector3(-18, 0, -310), Vector3(-18, 0, -1147)), "north approach still reaches the playable edge")
	for path in ["DungeonApproachTrail", "SouthernWoodlandTrail"]:
		var node := zones.get_node(path) as MeshInstance3D
		print(path, " bounds ", node.get_aabb())
		_check(node.get_aabb().size.z > 100, path + " mesh spans the route")
	print("SOUTH_DUNGEON_RESULT ", "PASS" if failed == 0 else "FAIL", " failures=", failed)
	quit(int(failed > 0))

func _ray(space: PhysicsDirectSpaceState3D, point: Vector3, mask: int) -> Dictionary:
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(point + Vector3.UP * 24.0, point, mask))

func _check(ok: bool, message: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + message)
	failed += int(not ok)


