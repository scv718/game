extends SceneTree

## 디버그: 서쪽 마을 성문 바깥(-106, 0, 0)의 고블린 궁수가 안쪽 용병을 쏘는가, 용병이 잡으러 가는가.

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
	var mercs := root.get_node("MercenaryRoster")
	var m := MercenaryData.new("dbg_sword", "검사")
	m.set_defense_zone(MercenaryData.DefenseZone.WEST)
	mercs.add_mercenary(m)
	main.get_node("MercenaryHireSync3D")._sync()
	time.advance(time.get_phase_duration() + 0.1)
	for i in 10:
		await process_frame
	for e in get_nodes_in_group("enemies_3d"):
		e.queue_free()
	for g in get_nodes_in_group("gates_3d"):
		print("GATE ", g.get_direction(), " pos=", g.global_position.round(), " closed=", g.is_closed(), " breached=", g.is_breached(), " layer=", g.collision_layer if "collision_layer" in g else -1)
	var roster: Node = get_first_node_in_group("mercenary_roster_3d")
	var a: Node3D = roster.get_actor("dbg_sword")
	print("MERC defense_point=", a.defense_point.round(), " pos=", a.global_position.round())
	var e: EnemyActor3D = load("res://scenes/enemy_3d.tscn").instantiate()
	e.setup("dbg_archer", "Raider", "west")
	e.sprite_look = "goblin_archer"
	MonsterRoles3D.apply(e, MonsterRoles3D.Role.RANGED)
	get_first_node_in_group("world3d").add_child(e)
	e.global_position = Vector3(-106, 0, 0)
	for b in get_nodes_in_group("core_buildings_3d"):
		if b.get_core_type() == "keep":
			e.set_core_target(b)
	e.state = EnemyActor3D.EnemyState.MOVE
	for t in 120:
		for i in 60:
			await physics_frame
		print("t=%ds archer state=%d pos=%s hp=%d target=%s | merc state=%d pos=%s hp=%d" % [t + 1, e.state, e.global_position.round(), e.current_hp,
			"merc" if e._target == a else str(e._target), a.get_state() if is_instance_valid(a) else -1, a.global_position.round() if is_instance_valid(a) else Vector3.ZERO, a.current_hp if is_instance_valid(a) else 0])
		if false:
			print("  DBG merc unreach=", a._unreachable_target == e, " cd=", a._unreachable_cooldown, " dpt=", a.defense_point, " e_target_is_a=", e.get("_target") == a, " standoff=", e._standoff, " dist_zone=", WorldCoords3D.distance_xz(e.global_position, a.defense_point), " resolve=", a._resolve_priority_target())
		if not e.alive:
			break
	quit(0)
