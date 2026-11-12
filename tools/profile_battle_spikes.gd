extends SceneTree

## 실제 밤 전투를 그대로 돌리며 프레임 시간 튐(>25ms)을 잡는다. 튄 프레임마다 직전 사건
## (적·용병 사망, 성문 파괴)과 엔진 계측값(스크립트 처리·물리·내비·셰이더 파이프라인 컴파일 수)을 찍는다.
## 사용: godot --path . -s res://tools/profile_battle_spikes.gd [-- --seconds=90]

var seconds := 90.0
var _events: Array = []
var _frame := 0


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seconds="):
			seconds = float(arg.get_slice("=", 1))
	call_deferred("_run")


func _on_event(label: String) -> void:
	_events.append([_frame, label])


func _hook(node: Node) -> void:
	if node is EnemyActor3D and not node.died.is_connected(_on_died):
		node.died.connect(_on_died.bind("enemy"))
	elif node is MercenaryActor3D and not node.died.is_connected(_on_died):
		node.died.connect(_on_died.bind("merc"))


func _on_died(_n: Node, kind: String) -> void:
	_on_event(kind + "_died")


func _pipelines() -> int:
	var total := 0
	for m in [Performance.PIPELINE_COMPILATIONS_CANVAS, Performance.PIPELINE_COMPILATIONS_MESH, Performance.PIPELINE_COMPILATIONS_SURFACE, Performance.PIPELINE_COMPILATIONS_DRAW, Performance.PIPELINE_COMPILATIONS_SPECIALIZATION]:
		total += int(Performance.get_monitor(m))
	return total


func _run() -> void:
	root.size = Vector2i(1600, 900)
	DisplayServer.window_set_size(root.size)
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	root.get_node("ThreatSystem").set_auto_grow(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	node_added.connect(_hook)
	for i in 60:
		await process_frame
	main.get_node("MercenaryHireSync3D").grant_starting_soldiers()
	var squads := get_first_node_in_group("squad_roster_3d")
	root.get_node("VillageResources").add("gold", 200)
	squads.hire_leader()
	var spawner := main.get_node("FirstEncounterSpawner3D")
	spawner.force_wave_scaling = true
	for g in get_nodes_in_group("gates_3d"):
		if g.has_signal("breached"):
			g.breached.connect(func(_g): _on_event("gate_breached"))
	NavigationServer3D.map_changed.connect(func(_m): _on_event("map_changed"))
	get_first_node_in_group("navigation_3d").navigation_baked.connect(func(): _on_event("nav_baked"))
	time.advance(time.get_phase_duration() + 0.1)
	for n in get_nodes_in_group("enemies_3d") + get_nodes_in_group("mercenaries_3d"):
		_hook(n)
	var cam := get_first_node_in_group("camera_controller_3d")
	var west := get_first_node_in_group("world3d").get_node_or_null("Keep") as Node3D
	var last := Time.get_ticks_usec()
	var start := last
	var spikes := 0
	var pipe_prev := _pipelines()
	var frames: Array = []
	while (Time.get_ticks_usec() - start) / 1e6 < seconds:
		await process_frame
		_frame += 1
		# 카메라는 서문 쪽 싸움을 따라간다.
		if _frame % 30 == 0:
			var es := get_nodes_in_group("enemies_3d").filter(func(e): return is_instance_valid(e) and e.alive)
			if not es.is_empty():
				var c := Vector3.ZERO
				for e in es:
					c += e.global_position
				cam.focus_area(c / es.size(), Vector2(48, 27))
		var now := Time.get_ticks_usec()
		var dt := (now - last) / 1000.0
		last = now
		frames.append(dt)
		var pipe := _pipelines()
		if dt > 25.0 and _frame > 5:
			spikes += 1
			var recent := _events.filter(func(ev): return ev[0] >= _frame - 3).map(func(ev): return ev[1])
			print("SPIKE f=%d %.1fms process=%.1f physics=%.1f nav=%.1f pipelines+%d objects=%d events=%s" % [_frame, dt,
				Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
				Performance.get_monitor(Performance.TIME_NAVIGATION_PROCESS) * 1000.0, pipe - pipe_prev,
				Performance.get_monitor(Performance.OBJECT_NODE_COUNT), recent])
		pipe_prev = pipe
	print("EVENTS ", _events.filter(func(ev): return ev[1] != "map_changed" or true).map(func(ev): return "%d:%s" % ev))
	frames.sort()
	var deaths := _events.filter(func(ev): return ev[1].ends_with("_died")).size()
	print("BATTLE frames=%d spikes=%d deaths=%d breaches=%d median=%.1fms p99=%.1fms max=%.1fms" % [frames.size(), spikes, deaths,
		_events.filter(func(ev): return ev[1] == "gate_breached").size(), frames[frames.size() / 2], frames[int(frames.size() * 0.99)], frames[-1]])
	quit(0)
