extends SceneTree
## TEMP 2026-11-25: 서쪽 성벽에 둔 부대가 밤이 되면 내려오는지 오래 지켜본다.
func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 40:
		await physics_frame
	var squads: SquadRoster3D = get_first_node_in_group("squad_roster_3d")
	print("squads ", squads.squads.size())
	for sq in squads.squads:
		squads.set_post(sq.id, WallRampart3D.POST)
	var spawner := main.find_child("FirstEncounterSpawner3D", true, false)
	spawner.force_wave_scaling = true
	var wm := root.get_node("WaveManager")
	wm._wave_index = 2
	wm._nights_until_wave = 1
	time.set_auto_advance(true)
	time.advance(time.get_phase_duration() - time.get_phase_elapsed() + 0.1)
	for sec in 150:
		for k in 60:
			await physics_frame
		var on := 0
		var total := 0
		var low := 0
		var drift := 0.0
		for sq in squads.squads:
			for a in squads.get_actors(sq.id):
				if is_instance_valid(a) and a.alive:
					total += 1
					if a.on_wall:
						on += 1
						drift = maxf(drift, WorldCoords3D.distance_xz(a.global_position, a._wall_slot))
					if a.global_position.y < 3.0:
						low += 1
		if sec % 5 == 0 or on < total or low > 0:
			print("t=%d phase=%s on_wall %d/%d low=%d drift=%.1f enemies=%d" % [sec, time.get_phase_name(), on, total, low, drift, get_nodes_in_group("enemies_3d").size()])
	quit()
