extends SceneTree

## 2026-11-24 성능: 적이 많을 때 스크립트별 _physics_process·_process 실제 시간(물리를 끄고 같은 순서로 손으로 불러 잼).
## 사용: godot --path . -s res://tools/perf_script_time.gd -- count=240 [settle=240]

func _initialize() -> void:
	call_deferred("_run")


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _all(node: Node, out: Array) -> void:
	out.append(node)
	for c in node.get_children():
		_all(c, out)


func _run() -> void:
	var count := 240
	var settle := 240
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("count="):
			count = int(arg.get_slice("=", 1))
		if arg.begins_with("settle="):
			settle = int(arg.get_slice("=", 1))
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
	if "atwall" in OS.get_cmdline_user_args():   # 2026-11-24: 성벽 앞 교전 상황(서쪽 성벽 바깥에 몰아 둔다)
		var k := 0
		for e in get_nodes_in_group("enemies_3d"):
			if is_instance_valid(e) and e.alive:
				e.global_position = Vector3(-150.0 + float(k % 12) * 3.0, 0.0, -40.0 + float(k / 12) * 4.0)
				e._calm_left = 0.0
				k += 1
	for i in settle:
		await physics_frame
	var nodes: Array = []
	_all(root, nodes)
	var phys: Array = []
	var proc: Array = []
	for n in nodes:
		if n.get_script() == null:
			continue
		if n.is_physics_processing() and n.has_method("_physics_process"):
			phys.append(n)
			n.set_physics_process(false)
		if n.is_processing() and n.has_method("_process"):
			proc.append(n)
			n.set_process(false)
	var t := {}
	var ticks := 90
	var d := 1.0 / 60.0
	var states := {}
	for i in ticks:
		await physics_frame
		for n in phys:
			if not is_instance_valid(n):
				continue
			var a := Time.get_ticks_usec()
			n._physics_process(d)
			var k: String = "P " + n.get_script().resource_path.get_file()
			t[k] = int(t.get(k, 0)) + Time.get_ticks_usec() - a
		for n in proc:
			if not is_instance_valid(n):
				continue
			var a := Time.get_ticks_usec()
			n._process(d)
			var k: String = "p " + n.get_script().resource_path.get_file()
			t[k] = int(t.get(k, 0)) + Time.get_ticks_usec() - a
	for e in get_nodes_in_group("enemies_3d"):
		var s := str(e.state)
		states[s] = int(states.get(s, 0)) + 1
		if e._calm_left > 0.0:
			states["calm"] = int(states.get("calm", 0)) + 1
		if e.pack != null:
			states["pack"] = int(states.get("pack", 0)) + 1
		if e._climber != null:
			states["climber"] = int(states.get("climber", 0)) + 1
		states["role%d" % e.role] = int(states.get("role%d" % e.role, 0)) + 1
	var keys := t.keys()
	keys.sort_custom(func(x, y): return t[x] > t[y])
	var total := 0
	for k in keys:
		total += t[k]
	print("SCRIPT_TIME enemies=%d states=%s total_ms_per_tick=%.2f" % [get_nodes_in_group("enemies_3d").size(), states, total / 1000.0 / ticks])
	for k in keys.slice(0, 15):
		print("  %-40s %.3f ms/tick" % [k, t[k] / 1000.0 / ticks])
	quit(0)
