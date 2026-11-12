extends SceneTree

## 성문 돌파 뒤 적 이동 추적(2026-11-08 사용자: "문을 부수고 전부 아래로 갔다가 다시 올라온다").
## 성문을 바로 부수고 30초 동안 적 몇 마리의 위치·상태·목적지·건물 표적을 1초마다 찍는다.

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	root.get_node("ThreatSystem").set_auto_grow(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 40:
		await process_frame
	var spawner := main.get_node("FirstEncounterSpawner3D")
	spawner.force_wave_scaling = true
	time.advance(time.get_phase_duration() + 0.1)
	for i in 10:
		await physics_frame
	var west: Node3D = null
	for g in get_nodes_in_group("gates_3d"):
		if g.get("passage_size") != null and g.get_direction() == "west":
			west = g
	print("TRACE west_gate=", west.global_position.round(), " keep=", main.get_node("World3D/Keep").global_position.round())
	var enemies: Array = get_nodes_in_group("enemies_3d").filter(func(e): return is_instance_valid(e) and e.direction == "west")
	# 성문 앞까지 데려다 놓고 부순다.
	for i in enemies.size():
		enemies[i].global_position = west.global_position + Vector3(-10 - (i % 5) * 1.6, 0, -4 + (i / 5) * 1.6)
		enemies[i]._has_nav_dest = false
		var keep_wp: Array[Vector3] = []
		for w in enemies[i]._waypoints:
			if w.x > west.global_position.x - 12.0:
				keep_wp.append(w)
		enemies[i]._waypoints = keep_wp
	print("TRACE waypoints=", enemies[0]._waypoints.map(func(w): return Vector2(w.x, w.z).round()))
	for i in 30:
		await physics_frame
	west.take_damage(99999)
	print("TRACE breached")
	for sec in 30:
		for i in 60:
			await physics_frame
		var line := "t=%02d" % sec
		for e in enemies.slice(0, 6):
			if not is_instance_valid(e) or not e.alive:
				line += " | dead"
				continue
			var st = e.get_structure_target()
			line += " | %s s%d d%s wp%d %s" % [str(Vector2(e.global_position.x, e.global_position.z).round()), e.state, str(Vector2(e._current_dest().x, e._current_dest().z).round()), e._waypoints.size(), (st.name if st != null else "-")]
		print("TRACE ", line)
	quit(0)
