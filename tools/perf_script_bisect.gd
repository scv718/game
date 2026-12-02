extends SceneTree

## 2026-11-24 성능: 적이 많을 때 스크립트별로 물리·처리 시간을 얼마나 먹는지(그 스크립트 노드들만 잠깐 꺼 보고 줄어든 시간).
## 사용: godot --path . -s res://tools/perf_script_bisect.gd -- count=240

func _initialize() -> void:
	call_deferred("_run")


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _measure(n: int) -> Vector2:
	# 실제 프레임 시간(ms)과 물리 틱 수/프레임
	var t0 := Time.get_ticks_usec()
	var f0 := Engine.get_physics_frames()
	for i in n:
		await process_frame
	return Vector2((Time.get_ticks_usec() - t0) / 1000.0 / n, float(Engine.get_physics_frames() - f0) / n)


func _all(node: Node, out: Array) -> void:
	out.append(node)
	for c in node.get_children():
		_all(c, out)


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
	var settle := 200
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("settle="):
			settle = int(arg.get_slice("=", 1))
	for i in settle:
		await physics_frame
	var nodes: Array = []
	_all(root, nodes)
	var by_script := {}
	for n in nodes:
		var s: Script = n.get_script()
		if s == null:
			continue
		if not (n.is_physics_processing() or n.is_processing()):
			continue
		var key := s.resource_path.get_file()
		if not by_script.has(key):
			by_script[key] = []
		by_script[key].append(n)
	await _frames(120)
	var base := await _measure(60)
	print("BASE enemies=%d frame_ms=%.2f phys_per_frame=%.2f" % [get_nodes_in_group("enemies_3d").size(), base.x, base.y])
	var rows: Array = []
	for key in by_script:
		var list: Array = by_script[key]
		base = await _measure(30)
		var saved := []
		for n in list:
			if is_instance_valid(n):
				saved.append([n, n.is_physics_processing(), n.is_processing()])
				n.set_physics_process(false)
				n.set_process(false)
		var m := await _measure(30)
		for s in saved:
			if is_instance_valid(s[0]):
				s[0].set_physics_process(s[1])
				s[0].set_process(s[2])
		await _frames(5)
		rows.append([key, list.size(), base.x, m.x])
	rows.sort_custom(func(a, b): return (a[2] - a[3]) > (b[2] - b[3]))
	for r in rows.slice(0, 20):
		print("  %-40s n=%-4d frame %.1f -> %.1f ms" % r)
	quit(0)
