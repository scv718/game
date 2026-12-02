extends SceneTree

## 2026-11-24 성능: 적 _physics_process 안의 단계별 시간을 잰다(적 물리를 끄고 같은 순서를 손으로 부르며 잼).
## 사용: godot --path . -s res://tools/perf_enemy_breakdown.gd -- count=240

var _t := {}


func _initialize() -> void:
	call_deferred("_run")


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _time(k: String, a: int) -> void:
	_t[k] = int(_t.get(k, 0)) + Time.get_ticks_usec() - a


func _run() -> void:
	var count := 240
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("count="):
			count = int(arg.get_slice("=", 1))
	root.size = Vector2i(1600, 900)
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _frames(60)
	var spawner := main.find_child("FirstEncounterSpawner3D", true, false)
	spawner.wave_scaling = false
	spawner.count = count
	time.advance(time.get_phase_duration() + 0.1)
	await _frames(10)
	for k in spawner._surge_wait.keys():
		spawner._release_surge(k)
	var settle := 240
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("settle="):
			settle = int(arg.get_slice("=", 1))
	for i in settle:
		await physics_frame   # 행군·교전이 자리 잡을 때까지
	var enemies: Array = get_nodes_in_group("enemies_3d").filter(func(e): return e.alive)
	var repaths := [0]
	for e in enemies:
		e._nav_agent.path_changed.connect(func(): repaths[0] += 1)
	var nav_map: RID = get_first_node_in_group("world3d").get_world_3d().navigation_map
	var it0: int = NavigationServer3D.map_get_iteration_id(nav_map)
	for i in 120:
		await physics_frame
	print("REPATHS in 120 ticks: %d (enemies %d)  nav map iterations: %d" % [repaths[0], enemies.size(), NavigationServer3D.map_get_iteration_id(nav_map) - it0])
	for e in enemies:
		e.set_physics_process(false)
	var ticks := 0
	var t_all := Time.get_ticks_usec()
	while ticks < 120:
		await physics_frame
		var d := 1.0 / 60.0
		for e in enemies:
			if not is_instance_valid(e) or not e.alive:
				continue
			var a := Time.get_ticks_usec()
			e._tick_hit_flash(d); _time("hit_flash", a); a = Time.get_ticks_usec()
			e._tick_role(d); _time("role", a); a = Time.get_ticks_usec()
			e._tick_light(d); _time("light", a); a = Time.get_ticks_usec()
			var done := false
			if e._climber != null:
				done = e._climber.tick(d)
			_time("climber", a); a = Time.get_ticks_usec()
			if not done:
				done = e._tick_pack(d)
			_time("pack", a); a = Time.get_ticks_usec()
			if not done:
				match e.state:
					0: e._tick_move(d)
					_: e._physics_process(0.0)   # 다른 상태는 통째로(물리 꺼진 상태라 1번만)
			_time("state_%d" % e.state, a); a = Time.get_ticks_usec()
			e._update_visual_motion(); _time("visual", a)
		ticks += 1
	var total := Time.get_ticks_usec() - t_all
	# 2단계: 이동 단계 안의 부품을 하나씩 잰다
	var parts := {}
	for i in 60:
		await physics_frame
		for e in enemies:
			if not is_instance_valid(e) or not e.alive or e.state != 0:
				continue
			var a := Time.get_ticks_usec()
			e._is_calm(); parts["is_calm"] = int(parts.get("is_calm", 0)) + Time.get_ticks_usec() - a; a = Time.get_ticks_usec()
			e._find_siege_target(1.0 / 60.0); parts["siege_target"] = int(parts.get("siege_target", 0)) + Time.get_ticks_usec() - a; a = Time.get_ticks_usec()
			e._find_route_gate(e._current_dest()); parts["route_gate"] = int(parts.get("route_gate", 0)) + Time.get_ticks_usec() - a; a = Time.get_ticks_usec()
			e._breach_check(e._current_dest(), 1.0 / 60.0); parts["breach"] = int(parts.get("breach", 0)) + Time.get_ticks_usec() - a; a = Time.get_ticks_usec()
			e._nav_agent.get_next_path_position(); parts["nav_next"] = int(parts.get("nav_next", 0)) + Time.get_ticks_usec() - a; a = Time.get_ticks_usec()
			e.move_and_slide(); parts["move_and_slide"] = int(parts.get("move_and_slide", 0)) + Time.get_ticks_usec() - a; a = Time.get_ticks_usec()
			e._update_visual_motion(); parts["visual"] = int(parts.get("visual", 0)) + Time.get_ticks_usec() - a; a = Time.get_ticks_usec()
			e._tick_role(1.0 / 60.0); parts["role"] = int(parts.get("role", 0)) + Time.get_ticks_usec() - a; a = Time.get_ticks_usec()
			e._tick_light(1.0 / 60.0); parts["light"] = int(parts.get("light", 0)) + Time.get_ticks_usec() - a; a = Time.get_ticks_usec()
			NavigationPolicy3D.judge_path_status(e._nav_agent, e.global_position, e._current_dest()); parts["judge"] = int(parts.get("judge", 0)) + Time.get_ticks_usec() - a; a = Time.get_ticks_usec()
			e._overflow_target(1.0 / 60.0); parts["overflow"] = int(parts.get("overflow", 0)) + Time.get_ticks_usec() - a; a = Time.get_ticks_usec()
			e._find_closed_gate(); parts["closed_gate"] = int(parts.get("closed_gate", 0)) + Time.get_ticks_usec() - a; a = Time.get_ticks_usec()
			e._pick_merc_target(); parts["pick_merc"] = int(parts.get("pick_merc", 0)) + Time.get_ticks_usec() - a; a = Time.get_ticks_usec()
			e._nav_agent.is_navigation_finished(); parts["nav_finished"] = int(parts.get("nav_finished", 0)) + Time.get_ticks_usec() - a; a = Time.get_ticks_usec()
			e._nav_agent.is_target_reachable(); parts["reachable"] = int(parts.get("reachable", 0)) + Time.get_ticks_usec() - a; a = Time.get_ticks_usec()
			e._current_dest(); parts["cur_dest"] = int(parts.get("cur_dest", 0)) + Time.get_ticks_usec() - a; a = Time.get_ticks_usec()
			parts["_n"] = int(parts.get("_n", 0)) + 1
	var nn := float(parts.get("_n", 1))
	for k in parts:
		if k != "_n":
			print("  part %-14s %.1f us/call" % [k, parts[k] / nn])
	print("BREAKDOWN enemies=%d ticks=%d wall_ms_per_tick=%.2f" % [enemies.size(), ticks, total / 1000.0 / ticks])
	var keys := _t.keys()
	keys.sort_custom(func(x, y): return _t[x] > _t[y])
	for k in keys:
		print("  %-12s %.3f ms/tick" % [k, _t[k] / 1000.0 / ticks])
	quit(0)
