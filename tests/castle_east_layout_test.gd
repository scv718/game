extends SceneTree

## 2026-11-04 성 이동: 성(거점)이 포탈(서쪽) 반대편 마을 동쪽 끝에 있고, 옮긴 시설이 모두 놓였으며,
## 서문에서 성까지 실제 길찾기 경로가 이어지는지 확인한다.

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
	root.get_node("GameTime").set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 40:
		await process_frame
	var keep: Node3D = main.get_node("World3D/Keep")
	_check(keep.global_position.x > 60.0, "castle stands at the east end (x=%.1f)" % keep.global_position.x)
	_check(FortressLayout3D.inside_estate(Vector2(keep.global_position.x, keep.global_position.z)), "castle sits inside its estate wall")
	var bounds: AABB = keep.get_defense_bounds()
	_check(bounds.end.x < FortressLayout3D.TOWN_GATES[1].x - 4.0, "castle clears the east town wall")
	var services := get_nodes_in_group("service_buildings_3d").map(func(n): return String(n.get_meta("service_type")))
	for kind in ["svc_warehouse", "svc_trading", "svc_smithy", "svc_engineer", "svc_alchemy", "svc_expedition", "svc_kitchen", "svc_infirmary"]:
		_check(services.has(kind), "facility placed after the move: " + kind)
	for node in get_nodes_in_group("service_buildings_3d"):
		var p: Vector3 = node.global_position
		_check(not FortressLayout3D.inside_estate(Vector2(p.x, p.z)), "no facility inside the castle estate: " + String(node.get_meta("service_type")))
	# 서문(FortressLayout3D.TOWN_GATES[0]) 바깥에서 성 공격 지점까지 실제 내비 경로
	var map_rid: RID = main.get_node("World3D").get_world_3d().navigation_map
	for i in 120:
		if NavigationServer3D.map_get_iteration_id(map_rid) > 0:
			break
		await physics_frame
	var start := Vector3(-110.0, 0.0, 0.0)
	var goal: Vector3 = keep.get_defense_attack_point(start)
	# 내비 맵은 비동기로 갱신된다(첫 반영 전 빈 맵 iteration이 있을 수 있음). 경로가 잡힐 때까지 기다린다.
	var path := NavigationServer3D.map_get_path(map_rid, start, goal, true)
	for i in 600:
		if path.size() > 1:
			break
		await physics_frame
		path = NavigationServer3D.map_get_path(map_rid, start, goal, true)
	var length := 0.0
	for i in range(1, path.size()):
		length += path[i - 1].distance_to(path[i])
	_check(path.size() > 1 and path[path.size() - 1].distance_to(goal) < 3.0, "west gate connects to the castle by road (end gap %.1f)" % (path[path.size() - 1].distance_to(goal) if path.size() > 0 else -1.0))
	_check(length > 150.0, "raiders cross the whole town to reach the castle (%.0f units)" % length)
	print("CASTLE_EAST_ASSERTIONS=%d/%d" % [checks - failures, checks])
	print("CASTLE_EAST_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
