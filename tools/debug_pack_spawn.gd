extends SceneTree

## 디버그: 실제 스포너(3웨이브)로 무리를 만들고 행군하는지 본다.

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	root.get_node("ThreatSystem").set_auto_grow(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 30:
		await process_frame
	var spawner := main.get_node("FirstEncounterSpawner3D")
	spawner.force_wave_scaling = true
	root.get_node("WaveManager")._wave_index = 2
	time.advance(time.get_phase_duration() + 0.1)
	for i in 10:
		await process_frame
	print("WAVE ", root.get_node("WaveManager").get_wave_index())
	var enemies: Array = spawner.get_enemies()
	for e in enemies:
		print("E ", e.sprite_look, " role=", e.role, " slot=", e.pack_slot, " pack=", e.pack != null, " pos=", e.global_position.round(), " speed=", e.move_speed, " wps=", e._waypoints.size())
	for i in 600:
		await physics_frame
	enemies[0].take_damage(99999)
	print("LEADER KILLED")
	for t in 8:
		for i in 120:
			await physics_frame
		for e in enemies:
			if is_instance_valid(e) and e.alive:
				print("t=", (t + 1) * 2, " ", e.sprite_look, " st=", e.state, " pos=", e.global_position.round(), " v=", Vector2(e.velocity.x, e.velocity.z).length(), " stage=", e.pack.stage if e.pack != null else -1, " panic=", e._panic_left, " flee=", e._fleeing, " navd=", e._has_nav_dest, " wps=", e._waypoints.size(), " tgt=", e._target, " struct=", e._structure_target)
	quit(0)
