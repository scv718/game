extends SceneTree

## 웨이브 규모 성능 측정(2026-11-16): 웨이브 번호를 강제로 맞춰 밤을 열고, 적이 행군·교전하는 동안
## 프레임 시간(평균·최악 1%)과 물리 처리 시간을 잰다. 실제 창(렌더링 포함)으로 돌린다.
## 사용: godot --path . -s res://tools/perf_wave_size.gd -- <wave_index>

var _m := {}
var _pf0 := 0
func _acc(k: String, v: float) -> void:
	_m[k] = float(_m.get(k, 0.0)) + v


func _initialize() -> void:
	call_deferred("_run")


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	var wave := int(OS.get_cmdline_user_args()[0]) if not OS.get_cmdline_user_args().is_empty() else 1
	root.size = Vector2i(1600, 900)
	DisplayServer.window_set_size(root.size)
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _frames(60)
	var spawner := main.find_child("FirstEncounterSpawner3D", true, false)
	spawner.force_wave_scaling = true
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("count="):   # 웨이브 상한(WAVE_MAX)과 무관하게 마릿수를 직접 지정
			spawner.force_wave_scaling = false
			spawner.wave_scaling = false
			spawner.count = int(arg.get_slice("=", 1))
	var wm := root.get_node("WaveManager")
	wm._wave_index = wave - 1
	wm._nights_until_wave = 1
	time.advance(time.get_phase_duration() + 0.1)
	await _frames(10)
	if "allsurge" in OS.get_cmdline_user_args():   # 2026-11-24: 고비로 숨겨 둔 적까지 한꺼번에 내보내 동시 마릿수를 잰다
		for k in spawner._surge_wait.keys():
			spawner._release_surge(k)
		await _frames(5)
	if "atwall" in OS.get_cmdline_user_args():   # 2026-11-24: 성벽 앞 교전 상황(서쪽 성벽 바깥에 몰아 둔다)
		var k := 0
		for e in get_nodes_in_group("enemies_3d"):
			if is_instance_valid(e) and e.alive:
				e.global_position = Vector3(-150.0 + float(k % 12) * 3.0, 0.0, -40.0 + float(k / 12) * 4.0)
				e._calm_left = 0.0
				k += 1
	var enemies := get_nodes_in_group("enemies_3d").size()
	if "nosiege" in OS.get_cmdline_user_args():
		for e in get_nodes_in_group("enemies_3d"):
			e.siege_enabled = false
	if "nomerc" in OS.get_cmdline_user_args():
		for m in get_nodes_in_group("mercenaries_3d"):
			m.set_physics_process(false)
			m.set_process(false)
	if "nominimap" in OS.get_cmdline_user_args():
		for n in root.find_children("MiniMap3D", "", true, false):
			n.set_process(false)
			n.visible = false
	if "nosound" in OS.get_cmdline_user_args():
		var se := get_first_node_in_group("sound_events_3d")
		if se != null:
			se.set_process(false)
	if "noground" in OS.get_cmdline_user_args():   # 2026-11-24 실험: 적이 땅(GROUND)과 충돌하지 않게
		for e in get_nodes_in_group("enemies_3d"):
			e.collision_mask &= ~1
	if "noslide" in OS.get_cmdline_user_args():
		for e in get_nodes_in_group("enemies_3d"):
			e.collision_mask = 0
	if "nohud" in OS.get_cmdline_user_args():
		var hud := get_first_node_in_group("command_hud_3d")
		if hud != null:
			hud.set_process(false)
	if "nophys" in OS.get_cmdline_user_args():
		for e in get_nodes_in_group("enemies_3d"):
			e.set_physics_process(false)
	var cam := get_first_node_in_group("camera_controller_3d")
	if "atwall" in OS.get_cmdline_user_args():
		cam.focus_area(Vector3(-120, 0, 0), Vector2(90, 50))
		await _frames(60)
	else:
		cam.focus_area(Vector3(-600, 0, 40), Vector2(500, 280))
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("wait="):   # 2026-11-24: N초 기다렸다가(성벽에 닿아 교전할 때) 잰다
			cam.focus_area(Vector3(-120, 0, 0), Vector2(90, 50))
			var t_wait := Time.get_ticks_msec()
			while Time.get_ticks_msec() - t_wait < int(arg.get_slice("=", 1)) * 1000:
				await process_frame
			enemies = get_nodes_in_group("enemies_3d").size()
	# 행군 구간(약 20초)을 잰다
	var samples: Array[float] = []
	var phys: Array[float] = []
	_pf0 = Engine.get_physics_frames()
	var t0 := Time.get_ticks_usec()
	while Time.get_ticks_usec() - t0 < 20_000_000:
		var a := Time.get_ticks_usec()
		await process_frame
		samples.append((Time.get_ticks_usec() - a) / 1000.0)
		phys.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
		_acc("process", Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
		_acc("navigation", Performance.get_monitor(Performance.TIME_NAVIGATION_PROCESS) * 1000.0)
		_acc("physics", Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
	print("MON active_3d=%d pairs_3d=%d islands_3d=%d nav_regions=%d nav_agents=%d nav_polys=%d" % [Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS), Performance.get_monitor(Performance.PHYSICS_3D_COLLISION_PAIRS), Performance.get_monitor(Performance.PHYSICS_3D_ISLAND_COUNT), Performance.get_monitor(Performance.NAVIGATION_REGION_COUNT), Performance.get_monitor(Performance.NAVIGATION_AGENT_COUNT), Performance.get_monitor(Performance.NAVIGATION_POLYGON_COUNT)])
	var census := {}
	var stack: Array = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		var key: String = n.get_class() + ("(" + n.get_script().resource_path.get_file() + ")" if n.get_script() != null else "")
		census[key] = int(census.get(key, 0)) + 1
		stack.append_array(n.get_children())
	var ck := census.keys()
	ck.sort_custom(func(a, b): return census[a] > census[b])
	print("NODECOUNT total=%d objects=%d" % [Performance.get_monitor(Performance.OBJECT_NODE_COUNT), Performance.get_monitor(Performance.OBJECT_COUNT)])
	for k in ck.slice(0, 15):
		print("  NODE %-50s %d" % [k, census[k]])
	for k in _m:
		print("MON %-12s %.2f ms avg" % [k, _m[k] / samples.size()])
	print("MON physics_frames_per_frame %.2f" % (float(Engine.get_physics_frames() - _pf0) / samples.size()))
	samples.sort()
	phys.sort()
	var avg := 0.0
	for s in samples:
		avg += s
	avg /= samples.size()
	var p99 := samples[int(samples.size() * 0.99)]
	var pavg := 0.0
	for s in phys:
		pavg += s
	pavg /= phys.size()
	var st := {}
	for e in get_nodes_in_group("enemies_3d"):
		if is_instance_valid(e):
			var k := "calm" if e._calm_left > 0.0 else "s%d" % e.state
			st[k] = int(st.get(k, 0)) + 1
			if e.global_position.x > -200.0:
				st["near_wall"] = int(st.get("near_wall", 0)) + 1
	var xs: Array = get_nodes_in_group("enemies_3d").map(func(e): return e.global_position.x)
	xs.sort()
	if not xs.is_empty():
		print("XS min=%.0f median=%.0f max=%.0f" % [xs[0], xs[xs.size() / 2], xs[-1]])
	print("STATES ", st, " mercs=", get_nodes_in_group("mercenaries_3d").size())
	print("PERF wave=%d enemies=%d frames=%d avg_ms=%.2f (%.0f fps) p99_ms=%.2f worst_ms=%.2f physics_avg_ms=%.2f physics_p99_ms=%.2f" % [
		wave, enemies, samples.size(), avg, 1000.0 / avg, p99, samples[-1], pavg, phys[int(phys.size() * 0.99)]])
	quit(0)
