extends SceneTree

## 2026-11-24 성능: 실제 교전(성벽·마을 안)에서 적의 상태·역할별 _physics_process 시간.
## 사용: godot --headless --path . -s res://tools/perf_enemy_states.gd -- count=240 settle=4200

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var count := 240
	var settle := 4200
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("count="):
			count = int(arg.get_slice("=", 1))
		if arg.begins_with("settle="):
			settle = int(arg.get_slice("=", 1))
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 60:
		await process_frame
	var spawner := main.find_child("FirstEncounterSpawner3D", true, false)
	spawner.wave_scaling = false
	spawner.count = count
	time.advance(time.get_phase_duration() + 0.1)
	for i in 10:
		await process_frame
	for k in spawner._surge_wait.keys():
		spawner._release_surge(k)
	for i in settle:
		await physics_frame
	var enemies: Array = get_nodes_in_group("enemies_3d")
	var why := {}
	for e in enemies:
		if e.state != 0:
			continue
		var k := "calm" if e._calm_left > 0.0 else "notcalm"
		k += " room>0" if e._fast_room > 0.0 else " room<=0"
		k += " bump" if e._bumping else ""
		k += " hit" if e._hit_recent > 0.0 else ""
		k += " pack" if e.pack != null else ""
		k += " climb" if e._climber != null else ""
		why[k] = int(why.get(k, 0)) + 1
	print("WHY ", why)
	var rooms: Array = enemies.filter(func(e): return e.state == 0).map(func(e): return snappedf(e._fast_room, 0.1))
	rooms.sort()
	print("ROOMS ", rooms.slice(0, 40))
	for e in enemies:
		e.set_physics_process(false)
	var t := {}
	var n := {}
	var ticks := 120
	for i in ticks:
		await physics_frame
		for e in enemies:
			if not is_instance_valid(e) or not e.alive:
				continue
			var k := "st%d %s r%d" % [e.state, "calm" if e._calm_left > 0.0 else "busy", e.role]
			var a := Time.get_ticks_usec()
			e._physics_process(1.0 / 60.0)
			k += " SKIP" if e._slice_debt > 0.0 else " full"
			t[k] = int(t.get(k, 0)) + Time.get_ticks_usec() - a
			n[k] = int(n.get(k, 0)) + 1
	var keys := t.keys()
	keys.sort_custom(func(x, y): return t[x] > t[y])
	for k in keys:
		print("  %-22s %.3f ms/tick  n=%.0f  %.1f us each" % [k, t[k] / 1000.0 / ticks, float(n[k]) / ticks, float(t[k]) / n[k]])
	quit(0)
