extends SceneTree

## 지점 집결(2026-11-05): 정예를 고르고 '집결' → 땅 클릭 → 그 지점으로 걸어가 머문다.
## 실제 마우스 클릭 이벤트(push_input)로 확인한다.

var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
	print(("PASS: " if value else "FAIL: ") + message)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _click(pos: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = button
		e.pressed = pressed
		e.position = pos
		e.global_position = pos
		root.push_input(e)
		await process_frame


func _run() -> void:
	root.size = Vector2i(1280, 720)
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _frames(30)
	var mercs := root.get_node("MercenaryRoster")
	var a := MercenaryData.new("rally_a", "검사 가")
	var b := MercenaryData.new("rally_b", "검사 나")
	for m in [a, b]:
		m.set_defense_zone(MercenaryData.DefenseZone.WEST)
		mercs.add_mercenary(m)
	main.get_node("MercenaryHireSync3D")._sync()
	# 정예 집결 클릭만 본다: 민가 일반병 부대(2026-11-17)가 같은 집결지에 서서 땅 클릭을 가로채지 않게 비운다.
	var squad_roster := get_first_node_in_group("squad_roster_3d")
	if squad_roster != null:
		squad_roster.set_process(false)
		squad_roster.squads.clear()
	time.advance(time.get_phase_duration() + 0.1)
	await _frames(10)
	var roster: Node = get_first_node_in_group("mercenary_roster_3d")
	var hud: Node = get_first_node_in_group("command_hud_3d")
	var actor_a: MercenaryActor3D = roster.get_actor("rally_a")
	_check(actor_a != null and roster.get_actor("rally_b") != null, "both elites are out at night")
	var cam_ctl := get_first_node_in_group("camera_controller_3d")
	cam_ctl.position = Vector3(actor_a.global_position.x, 0, actor_a.global_position.z)
	await _frames(10)
	var camera: Camera3D = cam_ctl.get_camera()
	var target := actor_a.global_position + Vector3(10, 0, 6)

	# 정예 하나 집결 → 클릭 (새 HUD에서 한 명은 우클릭으로 옮기고, 집결 단추는 여럿일 때 나온다)
	roster.begin_move_order(["rally_a"])
	_check(roster.is_move_order_active(), "rally mode waits for a ground click")
	await _click(camera.unproject_position(target))
	_check(not roster.is_move_order_active(), "ground click ends rally mode")
	_check(Vector2(actor_a.defense_point.x, actor_a.defense_point.z).distance_to(Vector2(target.x, target.z)) < 1.0, "elite's hold point is the clicked spot")
	_check(world_has_marker(), "gold ring marks the clicked spot")
	var b_point: Vector3 = roster.get_actor("rally_b").defense_point
	_check(b_point.distance_to(target) > 3.0, "unselected elite keeps its own post")
	for i in 240:
		await physics_frame
	var dist := Vector2(actor_a.global_position.x, actor_a.global_position.z).distance_to(Vector2(target.x, target.z))
	_check(dist < 2.0, "elite walked to the clicked spot (%.1f left)" % dist)

	# 우클릭 취소
	roster.begin_move_order(["rally_a"])
	await _click(camera.unproject_position(target + Vector3(5, 0, 0)), MOUSE_BUTTON_RIGHT)
	_check(not roster.is_move_order_active() and actor_a.defense_point.distance_to(target) < 1.5, "right click cancels without moving")

	# 선택 없이 전체 집결 → 둘 다 클릭 지점 둘레로
	hud.unit_command.clear_selection()
	await _frames(3)
	await _click(hud._field.nav.bar[0].get_global_rect().get_center())
	await _frames(3)
	var global_rally: Button = hud.menus[0].find_children("*", "Button", true, false).filter(func(b): return b.text == "전체 집결").front()
	_check(global_rally.is_visible_in_tree(), "army menu offers the global rally at night")
	await _click(global_rally.get_global_rect().get_center())
	_check(roster.move_order_ids.size() == 2, "global rally without selection takes every elite out")
	var spot := target + Vector3(5, 0, -3)
	await _click(camera.unproject_position(spot))
	for id in ["rally_a", "rally_b"]:
		var p: Vector3 = roster.get_actor(id).defense_point
		_check(Vector2(p.x, p.z).distance_to(Vector2(spot.x, spot.z)) < 2.5, "%s rallies around the clicked spot (%s vs %s, active=%s, screen=%s)" % [id, p, spot, roster.is_move_order_active(), camera.unproject_position(spot)])
	_check(roster.get_actor("rally_a").defense_point.distance_to(roster.get_actor("rally_b").defense_point) > 1.0, "elites spread out instead of stacking")

	# 2026-12-11: 아침에 적이 남아 있으면 집결이 계속 되고, 남은 적이 다 죽으면(퇴근) 안 된다.
	time.advance(time.get_phase_duration() + 0.1)
	await _frames(5)
	var spawner := get_first_node_in_group("first_encounter_spawner_3d")
	if spawner.has_lingering():
		_check(roster.begin_move_order(["rally_a"]), "rally still works at dawn while enemies remain")
		roster.cancel_move_order()
		for e in spawner.get_enemies():
			if is_instance_valid(e) and e.alive and e.is_in_group("enemies_3d"):
				e.take_damage(99999)
		await _frames(5)
	_check(not roster.begin_move_order(["rally_a"]), "rally needs the night or a fight (no enemies left)")
	print("RALLY_POINT checks=%d failures=%d" % [checks, failures])
	print("RALLY_POINT_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(1 if failures > 0 else 0)


func world_has_marker() -> bool:
	var world := get_first_node_in_group("world3d")
	return world != null and world.find_children("MoveMarker*", "", true, false).size() > 0
