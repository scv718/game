extends SceneTree

## 2026-11-16 사용자 요청 3건:
##  1) 적이 일자로 한 줄로 오지 않고 넓은 무리로 온다(레인·깊이 분산).
##  2) 서문을 2~3칸짜리 큰 성문으로(폭 2.5배, 문짝은 바깥으로 열림).
##  3) 밤 전장은 부대 카드만 남기고 미니맵과 병력 위 번호를 표시하지 않는다.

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


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	# 레인 경로 계산(정적)
	var wps: Array = [Vector3(100, 0, 0), Vector3(200, 0, 0), Vector3(200, 0, 100)]
	var spawner_script: GDScript = load("res://scripts/first_encounter_spawner_3d.gd")
	var shifted: Array = spawner_script.lane_route(wps, Vector3.ZERO, 10.0)
	_check(shifted.size() == 3, "lane route keeps every waypoint")
	_check(absf(shifted[0].z - 10.0) < 0.01 and absf(shifted[1].z - 10.0) < 0.01, "eastward legs shift sideways by the lane")
	_check(absf(shifted[2].x - 190.0) < 0.01, "southward leg shifts to the other side axis")

	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _frames(40)

	# 성문
	var west: Node = null
	var others: Array = []
	for g in get_nodes_in_group("gates_3d"):
		if g.get("passage_size") == null:
			continue
		if g.get_direction() == "west":
			west = g
		else:
			others.append(g)
	_check(west != null and not others.is_empty(), "west town gate and other town gates exist")
	var normal_w: float = others[0].passage_size.x
	_check(is_equal_approx(west.passage_size.x, normal_w * 2.5), "west gate passage is 2.5x wider (%.1f vs %.1f)" % [west.passage_size.x, normal_w])
	_check(absf(TownWall3D.gate_half_open(FortressLayout3D.RINGS[0], FortressLayout3D.TOWN_GATES[0]) * 2.0 - west.passage_size.x) < 0.01, "layout half-open matches the west gate")
	_check(west.doors_outward and not others[0].doors_outward, "only the wide gate swings its doors outward")
	var a_open: Array = west.door_angles(true)
	_check(is_equal_approx(a_open[0], PI / 2.0) and is_equal_approx(a_open[1], PI / 2.0), "outward door angles (+90 / 180-90)")
	var shape := west.get_node("PassageBody/PassageShape").shape as BoxShape3D if west.has_node("PassageBody/PassageShape") else null
	if shape != null:
		_check(is_equal_approx(shape.size.x, west.passage_size.x), "closed passage collision spans the wide gate")

	var hud := get_first_node_in_group("command_hud_3d")
	time.advance(time.get_phase_duration() + 0.1)
	await _frames(7)
	_check(time.get_phase() == time.Phase.NIGHT and main.find_child("MiniMap3D", true, false) == null, "night has no HUD minimap")
	_check(not hud.tags.marks.visible, "no field numbers during night")
	_check(hud._field.line.parties[0].is_visible_in_tree(), "squad cards remain visible")
	_check(main.find_child("ShowMinimap", true, false) == null, "no obsolete display toggle")

	# 무리 행군: 서쪽 적이 옆으로 넓게 퍼져 출현한다
	await _frames(5)
	var west_enemies: Array = get_nodes_in_group("enemies_3d").filter(func(e): return str(e.direction) == "west" and e.has_meta("tier"))
	_check(west_enemies.size() >= 3, "west wave spawned (%d)" % west_enemies.size())
	if west_enemies.size() >= 3:
		var minz := INF
		var maxz := -INF
		for e in west_enemies:
			minz = minf(minz, e.global_position.z)
			maxz = maxf(maxz, e.global_position.z)
		_check(maxz - minz >= 12.0, "spawned mob is wide sideways (%.1f units)" % (maxz - minz))
		var lanes := {}
		for e in west_enemies:
			if not e._waypoints.is_empty():
				lanes[snappedf(e._waypoints[0].z, 0.5)] = true
		_check(lanes.size() >= mini(4, west_enemies.size()), "enemies follow different lanes (%d distinct)" % lanes.size())
		var speeds := {}
		for e in west_enemies:
			speeds[snappedf(e.move_speed, 0.01)] = true
		_check(speeds.size() > 1, "enemy speeds vary a little")

	var outlined: Array[StandardMaterial3D] = []
	for e in west_enemies:
		var model = e._monster_model
		if model != null:
			for mat in model._materials:
				if mat.stencil_mode == BaseMaterial3D.STENCIL_MODE_OUTLINE:
					outlined.append(mat)
	_check(not outlined.is_empty() and outlined.all(func(m): return not m.no_depth_test and m.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED), "wave outlines use opaque depth-tested surfaces")
	if not outlined.is_empty():
		var camera := root.get_camera_3d()
		var spawner := get_first_node_in_group("first_encounter_spawner_3d")
		var original_size := camera.size
		camera.size = 84.0
		spawner._sync_wave_outline()
		var preview := outlined[0].stencil_outline_thickness
		camera.size = 210.0
		spawner._sync_wave_outline()
		_check(is_equal_approx(outlined[0].stencil_outline_thickness, preview * 2.5), "outline keeps its screen width at preview and gameplay zoom")
		camera.size = original_size
		spawner._sync_wave_outline()
	time.advance(time.get_phase_duration())
	_check(time.get_phase() == time.Phase.DAY and outlined.all(func(m): return m.stencil_mode == BaseMaterial3D.STENCIL_MODE_DISABLED), "survivors lose outlines at dawn")
	time.advance(time.get_phase_duration())
	_check(time.get_phase() == time.Phase.NIGHT and outlined.all(func(m): return m.stencil_mode == BaseMaterial3D.STENCIL_MODE_OUTLINE), "survivors regain outlines at night")

	print("WAVE_MOB_GATE_MINIMAP checks=%d failures=%d" % [checks, failures])
	quit(1 if failures > 0 else 0)
