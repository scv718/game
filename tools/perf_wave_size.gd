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
	cam.focus_area(Vector3(-600, 0, 40), Vector2(500, 280))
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
	print("PERF wave=%d enemies=%d frames=%d avg_ms=%.2f (%.0f fps) p99_ms=%.2f worst_ms=%.2f physics_avg_ms=%.2f physics_p99_ms=%.2f" % [
		wave, enemies, samples.size(), avg, 1000.0 / avg, p99, samples[-1], pavg, phys[int(phys.size() * 0.99)]])
	quit(0)
