extends SceneTree

const EXPECTED_CHECKS := 24

var _checks := 0
var _failures := 0
var _started := Time.get_ticks_msec()
var _main: Node
var _raid_enemy: EnemyActor3D
var _west_gate: Gate3D
var _crossed_west := false


func _initialize() -> void:
	call_deferred("_run")


func _process(_delta: float) -> bool:
	if Time.get_ticks_msec() - _started > 240000:
		print("TOWN_DEFENSE_RESULT=TIMEOUT")
		quit(1)
	return false


func _physics_process(_delta: float) -> bool:
	if is_instance_valid(_raid_enemy) and is_instance_valid(_west_gate) and _west_gate.is_breached():
		var relative := _raid_enemy.global_position - _west_gate.global_position
		if absf(relative.x) < 2.0 and absf(relative.z) < _west_gate.get("passage_size").x * 0.5:
			_crossed_west = true
	return false


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
	print(("PASS: " if condition else "FAIL: ") + label)


func _wait_navigation(nav: Node) -> void:
	var started := Time.get_ticks_msec()
	var frame := 0
	while Time.get_ticks_msec() - started < 45000:
		await physics_frame
		frame += 1
		if frame > 20 and not nav.get("_async_bake_active") and not nav.get("_rebuild_pending") and not nav.get("_async_bake_respin"):
			await physics_frame
			await physics_frame
			return
	_check(false, "navigation updates finish")


func _run() -> void:
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	root.get_node("ThreatSystem").set_auto_grow(false)
	_main = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(_main)
	current_scene = _main
	var nav := get_first_node_in_group("navigation_3d")
	await _wait_navigation(nav)
	var gates := get_nodes_in_group("gates_3d")
	_check(gates.size() == FortressLayout3D.GATES.size(), "three town gates join the existing combat system")
	var west: Gate3D
	var directions := {}
	for gate in gates:
		directions[gate.get_direction()] = true
		_check(gate.is_open() and gate.get_node_or_null("CollisionShape3D") == null,
			"town gate starts open with a clear passage: " + gate.get_direction())
		if gate.get_direction() == "west":
			west = gate
	_check(directions.size() == FortressLayout3D.GATES.size(), "town gates have distinct names")
	if west == null:
		_check(false, "west gate exists")
		quit(1)
		return
	west.get_node("Interact").interact(null)
	_check(west.is_closed() and west.get_node_or_null("CollisionShape3D") != null,
		"gate interaction closes the real passage")
	var shape := west.get_node("CollisionShape3D").shape as BoxShape3D
	_check(is_equal_approx(shape.size.x, west.get("passage_size").x), "gate collision fits the city arch")
	_check(_doors_closed(west), "closed gate shows its door")
	west.get_node("Interact").interact(null)
	_check(west.is_open() and not _doors_closed(west),
		"opening the gate withdraws the door")

	var placement := get_first_node_in_group("building_placement_3d")
	placement._set_building_type("farm")
	var farm: Node
	var stock := root.get_node("VillageResources")
	var wood_before: int = stock.get_amount("wood")
	for z in [150.0, 180.0, 210.0]:
		for x in [-30.0, 0.0, 30.0]:
			var pos := Vector3(x, 0, z)
			if placement._is_valid_position(pos):
				placement._try_place_at(pos)
				farm = get_first_node_in_group("farms_3d")
				break
		if farm != null:
			break
	_check(farm != null and stock.get_amount("wood") == wood_before - 10,
		"main scene construction spends ten starting wood on a farm")
	if farm != null:
		for crop in farm.get_crops():
			crop.growth_time = 0.1
			crop.regrow_time = 0.1
		var tavern := get_first_node_in_group("recruitment_ui")
		tavern.get("_hire_buttons")["farmer_A"].pressed.emit()
		var roster := root.get_node("WorkerRoster")
		var farmer: WorkerData = roster.get_worker("farmer_A")
		_check(farmer != null and roster.get_actor_count() == 0, "hiring registers a resident without spawning an actor")
		var inn := get_first_node_in_group("inn_roster_ui")
		inn._on_assign_pressed(farmer)
		var actor: Node = roster.get_actor(farmer)
		_check(actor != null and farmer.get_workplace() == farm, "inn assignment spawns a farmer at the built farm")
		if actor != null:
			actor.harvest_interval = 0.05
			actor.carry_capacity = 2
		await _wait_navigation(nav)
		for frame in range(2700):
			if stock.get_amount("crop") > 0:
				break
			await physics_frame
		_check(stock.get_amount("crop") > 0, "farmer harvests and deposits crops in the actual main scene")
		if stock.get_amount("crop") == 0 and actor != null:
			print("TOWN_DEFENSE_FARMER=", actor.get_state_name(), " pos=", actor.global_position, " farm=", farm.global_position)
			var target: Vector3 = farm.get_work_point_for(actor).global_position
			print("TOWN_DEFENSE_FARM_PATH=", NavigationServer3D.map_get_path(nav.get_navigation_map(), actor.global_position, target, true), " target=", target)
			print("TOWN_DEFENSE_AGENT_PATH=", actor.get_nav_agent().get_current_navigation_path(), " target=", actor.get_nav_agent().target_position, " finished=", actor.get_nav_agent().is_navigation_finished(), " same_map=", actor.get_nav_agent().get_navigation_map() == nav.get_navigation_map())
			print("TOWN_DEFENSE_DEPOSIT_PATH=", NavigationServer3D.map_get_path(nav.get_navigation_map(), actor.global_position, actor.get_nav_agent().target_position, true), " carry=", actor.carried_amount)
	placement._set_active(false)

	var tactical := get_first_node_in_group("tactical_command_ui_3d")
	for gate in gates:
		tactical._emit_command(TacticalCommandUI.Command.GATE_CLOSE, gate)
	_check(gates.all(func(gate): return gate.is_closed()), "existing tactical commands close every town gate")
	await _wait_navigation(nav)
	var spawner := _main.get_node("FirstEncounterSpawner3D")
	spawner.set_count(1)
	# 성문 돌파 흐름 검증용: 역할 AI 없이 기본 근접 침입자로 고정(역할 행동은 monster_roles_3d_test).
	spawner.roles_enabled = false
	# 성문 돌파 흐름만 본다: 민가 일반병 부대(2026-11-17)가 침입자를 먼저 잡지 않게 비운다.
	var squad_roster := get_first_node_in_group("squad_roster_3d")
	if squad_roster != null:
		squad_roster.set_process(false)
		squad_roster.squads.clear()
	time.advance(time.get_phase_duration() - time.get_phase_elapsed() + 0.5)
	spawner.spawn_encounter()
	time.set_auto_advance(true)
	await process_frame
	await process_frame
	_check(tactical.get_node("%GateList").get_child_count() == gates.size(), "night command panel lists every town gate")
	_check(tactical.get_node("TacticalPanel/GateScroll").get_global_rect().end.y < tactical.get_node("TacticalPanel/TimeHint").get_global_rect().position.y,
		"gate list stays above the tactical time controls")
	var enemies: Array = spawner.get_enemies()
	_check(enemies.size() == 1, "night starts the real raid spawner")
	if not enemies.is_empty():
		var enemy: EnemyActor3D = enemies[0]
		# 2026-11-06 웨이브 20마리로 늘며 일반 몬스터 공격이 3으로 줄었다. 이 테스트는 한 마리로
		# 성문 돌파 흐름만 보므로 예전 공격력(8)으로 맞춘다(실전에선 무리가 함께 친다).
		enemy.attack_damage = 8
		_raid_enemy = enemy
		_west_gate = west
		var initial_waypoints := enemy._waypoints.size()
		var approach_frames := int(ceil(enemy.global_position.distance_to(west.global_position) / enemy.move_speed + 30)) * Engine.physics_ticks_per_second
		for frame in range(approach_frames):
			if west.current_hp < west.max_hp:
				break
			await physics_frame
		_check(enemy._waypoints.size() < initial_waypoints, "raider advances beyond its first road waypoint")
		print("TOWN_DEFENSE_GATE_APPROACH=", enemy.global_position, " state=", enemy.state, " next=", enemy._current_dest(), " gate=", west.global_position, " hp=", west.current_hp)
		_check(west.current_hp < west.max_hp, "raider reaches and naturally damages the closed west gate")
		_check(time.get_phase() == time.Phase.NIGHT, "automatic night lasts through the full outer approach")
		for frame in range(3600):
			if west.is_breached():
				break
			await physics_frame
		_check(west.is_breached() and west.current_hp == 0, "normal enemy attacks breach the gate")
		_check(west.get_node_or_null("CollisionShape3D") == null, "breach removes the passage blocker")
		tactical._emit_command(TacticalCommandUI.Command.GATE_CLOSE, west)
		_check(west.is_breached() and west.is_open(), "a breached town gate cannot be closed again")
		await _wait_navigation(nav)
		for frame in range(2400):
			if _crossed_west and Geometry2D.is_point_in_polygon(Vector2(enemy.global_position.x, enemy.global_position.z), FortressLayout3D.TOWN_WALL):
				break
			await physics_frame
		_check(_crossed_west and Geometry2D.is_point_in_polygon(Vector2(enemy.global_position.x, enemy.global_position.z), FortressLayout3D.TOWN_WALL),
			"raider resumes after navigation update and enters the town")
		print("TOWN_DEFENSE_ENEMY_POSITION=", enemy.global_position)
	var passed := _failures == 0 and _checks == EXPECTED_CHECKS
	print("TOWN_DEFENSE_ASSERTIONS=%d/%d" % [_checks - _failures, EXPECTED_CHECKS])
	print("TOWN_DEFENSE_RESULT=%s" % ("PASS" if passed else "FAIL"))
	_main.queue_free()
	await process_frame
	quit(0 if passed else 1)


## 성문 v2(2026-11-08): 문짝 경첩 각도로 닫힘을 본다(목표 각도. 0.4초 회전 애니메이션과 무관).
func _doors_closed(gate: Node) -> bool:
	if not gate.has_method("door_angles"):
		return gate.get_node("Visual/BodyMesh").visible
	return gate.is_closed() and not gate.get_door_pivots().is_empty()
