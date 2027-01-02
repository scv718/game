extends SceneTree

## 2026-12-24 나무를 베거나 나무가 다시 자라도 길 그물을 다시 굽지 않는다(tree_3d._set_state).
## - 벤 나무, 다시 자란 나무 옆을 유닛이 걸리지 않고 지나간다. 옛 길 그물(나무 상태가 반대)을 쓰는 두 경우 모두 본다.
## - 건물을 지으면 길 그물을 다시 굽고, 새 길은 건물을 돌아간다. 그루터기 상태에서 구운 길도 맞다.

const SPEED := 12.0

var checks := 0
var failures := 0
var main: Node
var world: Node3D
var nav: Node


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	checks += 1
	print("%s%s  [%.1fs]" % ["PASS: " if ok else "FAIL: ", label, Time.get_ticks_msec() / 1000.0])
	if not ok:
		failures += 1


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


## 굽기가 끝나고 그 길 그물이 지도에 실제로 올라올 때까지 기다린다(굽기 끝 신호보다 몇 초 늦을 수 있다).
func _map_ready() -> void:
	while nav._async_bake_active or nav._rebuild_pending:
		await physics_frame
	var fresh := [false]
	var seen := func(_map): fresh[0] = true
	NavigationServer3D.map_changed.connect(seen)
	var start := Time.get_ticks_msec()
	while not fresh[0] and Time.get_ticks_msec() - start < 6000:
		await physics_frame
	NavigationServer3D.map_changed.disconnect(seen)
	await _frames(5)


func _on_nav(at: Vector3) -> Vector3:
	return WorldCoords3D.flatten(NavigationServer3D.map_get_closest_point(world.get_world_3d().navigation_map, at))


## 유닛과 같은 몸(반지름 1, 같은 충돌 층, 같은 길 따라가기)으로 나무마다 양쪽을 동시에 건너게 한다. 못 간 것과 늦은 것의 수.
func _cross(trees: Array) -> Dictionary:
	var walkers: Array = []
	for tree in trees:
		for way in [Vector3(7, 0, 0.3), Vector3(0.3, 0, 7)]:
			var body := CharacterBody3D.new()
			body.motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
			body.collision_layer = 0
			body.collision_mask = CollisionLayers3D.MASK_ACTOR_SOLID
			var shape := CollisionShape3D.new()
			shape.shape = CylinderShape3D.new()
			shape.shape.radius = 1.0
			shape.shape.height = 2.0
			shape.position.y = 1.0
			body.add_child(shape)
			var agent := NavigationAgent3D.new()
			body.add_child(agent)
			body.position = _on_nav(tree.global_position - way)
			world.add_child(body)
			NavigationPolicy3D.configure_agent(agent)
			var goal := _on_nav(tree.global_position + way)
			agent.target_position = goal
			var path := NavigationServer3D.map_get_path(world.get_world_3d().navigation_map, body.position, goal, true)
			var length := 0.0
			for i in range(1, path.size()):
				length += path[i].distance_to(path[i - 1])
			walkers.append({"body": body, "agent": agent, "goal": goal, "length": length, "ticks": 0, "done": false})
	await _frames(2)
	for tick in 600:
		for w in walkers:
			if w.done:
				continue
			w.ticks += 1
			w.body.velocity = NavigationPolicy3D.path_follow_velocity_xz(w.body.global_position, w.agent, SPEED)
			w.body.move_and_slide()
			w.done = NavigationPolicy3D.reached_xz(w.body.global_position, w.goal, 1.0)
		if walkers.all(func(w): return w.done):
			break
		await physics_frame
	var stuck := 0
	var slow := 0
	var walked := 0.0
	for w in walkers:
		walked += w.length
		stuck += int(not w.done)
		slow += int(w.done and w.ticks > w.length / SPEED * 60.0 * 1.25 + 10)
		if not w.done and stuck <= 6:
			var hit = w.body.get_last_slide_collision()
			print("STUCK at %s goal %s next %s path %d vel %s hit %s" % [w.body.global_position, w.goal, w.agent.get_next_path_position(), w.agent.get_current_navigation_path().size(), w.body.velocity, hit.get_collider().get_path() if hit != null else null])
		w.body.free()
	return {"walks": walkers.size(), "stuck": stuck, "slow": slow, "metres": roundi(walked)}


func _run() -> void:
	root.get_node("GameTime").set_auto_advance(false)
	main = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _frames(20)
	world = main.get_node("World3D")
	nav = main.get_node("World3D/NavigationManager3D")
	print("bakes at start %d, pending %s" % [nav.nav_rebuild_count, nav._async_bake_active])
	await _map_ready()
	var trees: Array = main.find_children("*", "", true, false).filter(func(n): return n is WorldTree3D)
	_check(trees.size() > 10, "%d trees in the world" % trees.size())
	var count: int = nav.nav_rebuild_count

	# ── 나무가 서 있을 때 구운 길 ──
	var r := await _cross(trees)
	_check(r.stuck == 0 and r.slow == 0 and r.metres > 12 * r.walks, "standing trees: %s" % r)
	for t in trees:
		t.regrow_time = 100000.0
		for i in t.max_amount:
			t.interact(null)
	_check(trees.all(func(t): return t.state == WorldTree3D.State.STUMP), "every tree is cut")
	r = await _cross(trees)
	_check(r.stuck == 0 and r.slow == 0 and r.metres > 12 * r.walks, "cut trees on the old map: %s" % r)
	await _frames(30)
	_check(nav.nav_rebuild_count == count and not nav._async_bake_active and not nav._rebuild_pending, "cutting them all did not rebake")

	# ── 그루터기일 때 건물을 지어 다시 굽는다 ──
	var placement := get_first_node_in_group("building_placement")
	placement._building_type = "lumberyard"
	var spot := Vector3.INF
	for x in range(-60, 61, 6):
		for z in range(-60, 61, 6):
			var at := Vector3(x + 1, 0, z + 1)
			if spot == Vector3.INF and placement._is_valid_position(at) and [Vector3.ZERO, Vector3(-16, 0, 0), Vector3(16, 0, 0), Vector3(-16, 0, 13), Vector3(0, 0, 13), Vector3(16, 0, 13), Vector3(0, 0, -13)].all(func(d): return _on_nav(at + d).distance_to(at + d) < 0.5):
				spot = at
	_check(spot != Vector3.INF, "there is room for a building")
	root.get_node("VillageResources").add("wood", 500)
	var had := get_nodes_in_group("buildings_3d")
	placement._try_place_at(spot)
	var built: Array = get_nodes_in_group("buildings_3d").filter(func(b): return b not in had)
	_check(built.size() == 1, "a building goes up at %s" % spot)
	await _frames(30)
	await _map_ready()
	_check(nav.nav_rebuild_count > count, "building does rebake (%d -> %d)" % [count, nav.nav_rebuild_count])
	var under := NavigationServer3D.map_get_closest_point(world.get_world_3d().navigation_map, spot)
	_check(under.y > 1.0 or WorldCoords3D.distance_xz(under, spot) > 1.5, "no ground way under the building (%s)" % under)
	var a := _on_nav(spot + Vector3(-16, 0, 0))
	var b := _on_nav(spot + Vector3(16, 0, 0))
	var path := NavigationServer3D.map_get_path(world.get_world_3d().navigation_map, a, b, true)
	var space := world.get_world_3d().direct_space_state
	var clear := path.size() > 1 and path[-1].distance_to(b) < 1.5
	for i in range(1, path.size()):
		var ray := PhysicsRayQueryParameters3D.create(path[i - 1] + Vector3.UP, path[i] + Vector3.UP, CollisionLayers3D.MASK_ACTOR_SOLID)
		clear = clear and space.intersect_ray(ray).is_empty()
	_check(clear, "the new way goes around the building %s" % path)

	# ── 그루터기일 때 구운 길로, 다시 자란 나무 사이를 걷는다(가장 빡빡한 경우) ──
	r = await _cross(trees)
	_check(r.stuck == 0 and r.slow == 0 and r.metres > 12 * r.walks, "cut trees on the new map: %s" % r)
	count = nav.nav_rebuild_count
	for t in trees:
		t._regrow()
	_check(trees.all(func(t): return t.state == WorldTree3D.State.MATURE and t.can_interact()), "every tree grew back")
	r = await _cross(trees)
	_check(r.stuck == 0 and r.slow == 0 and r.metres > 12 * r.walks, "grown trees on the map made with stumps: %s" % r)
	await _frames(30)
	_check(nav.nav_rebuild_count == count, "growing back did not rebake")

	print("TREE_WALK checks=%d failures=%d" % [checks, failures])
	print("TREE_WALK_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(1 if failures > 0 else 0)
