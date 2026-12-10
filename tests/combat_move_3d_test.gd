extends SceneTree

const MERC := preload("res://scenes/mercenary_3d.tscn")
const ENEMY := preload("res://scenes/enemy_3d.tscn")

var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, message: String) -> void:
	failures += int(not ok)
	print(("PASS: " if ok else "FAIL: ") + message)


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _right_click(point: Vector2) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_RIGHT
		event.pressed = pressed
		event.position = point
		event.global_position = point
		root.push_input(event)


func _minimum_gap(points: Array) -> float:
	var gap := INF
	for i in points.size():
		for j in range(i + 1, points.size()):
			gap = minf(gap, WorldCoords3D.distance_xz(points[i], points[j]))
	return gap


func _run() -> void:
	root.size = Vector2i(1280, 720)
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	root.get_node("ThreatSystem").set_auto_grow(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _frames(30)
	time.advance(time.get_phase_duration() + 0.1)
	var world := get_first_node_in_group("world3d")
	var cmd := get_first_node_in_group("unit_command_3d") as UnitCommand3D
	var camera_controller := get_first_node_in_group("camera_controller_3d")
	var point := Vector3(-40, 0, 160)
	camera_controller.focus_area(point, Vector2(20, 12))
	await _frames(75)
	var screen: Vector2 = camera_controller.get_camera().unproject_position(point)
	var spots := UnitCommand3D.formation(point, Vector3.FORWARD, 8)
	var allies: Array[MercenaryActor3D] = []
	for i in spots.size():
		var ally := MERC.instantiate() as MercenaryActor3D
		var job := MercenaryData.MercClass.ARCHER if i in [2, 7] else MercenaryData.MercClass.SWORDSMAN
		ally.merc_data = MercenaryData.new("move_ally_%d" % i, "Ally %d" % i, job)
		ally.position = spots[i] + Vector3.BACK * 4.4
		world.add_child(ally)
		allies.append(ally)
	var enemies: Array[EnemyActor3D] = []
	for x in [-5.2, 0.0, 5.2]:
		var enemy := ENEMY.instantiate() as EnemyActor3D
		enemy.setup("move_foe_%d" % enemies.size(), "Raider", "west")
		enemy.records_death = false
		enemy.position = point + Vector3(x, 0, 8.2)
		world.add_child(enemy)
		enemy.current_hp = 800
		enemy.max_hp = 800
		enemy.set_physics_process(false)
		enemies.append(enemy)
	var early_attackers := {}
	for ally in allies:
		ally.attack_performed.connect(func(_enemy): early_attackers[ally.merc_data.id] = true)
	cmd.select(allies)
	_check(cmd.active() and cmd.enemy_at(screen) == null, "night right-click lands on ground")
	_right_click(screen)
	_check(allies.all(func(a): return a.drafted and a.get_order_target() == null), "ground click orders the whole group to move")
	await _frames(3)
	_check(early_attackers.size() >= 2, "nearby allies answer enemies beside the ordered formation immediately (%d/8)" % early_attackers.size())
	for enemy in enemies:
		enemy.set_physics_process(true)
	await _frames(180)
	var damage := 0
	for enemy in enemies:
		damage += 800 - enemy.current_hp
		enemy.queue_free()
	_check(damage > 0, "the group deals real damage in combat (%d)" % damage)
	await _frames(180)
	var gap := _minimum_gap(allies.map(func(a): return a.global_position))
	_check(gap >= 2.2 and allies.all(func(a): return a.velocity.length() < 0.2), "allies settle without continuing to push (min gap %.2f)" % gap)

	# A short right-drag still gives each member room to hold the line.
	cmd.order_line(point + Vector3.LEFT * 3.0, point + Vector3.RIGHT * 3.0)
	var slot_gap := _minimum_gap(allies.map(func(a): return a.defense_point))
	_check(slot_gap >= UnitSpacing3D.SAME_GAP - 0.01, "short drag gives all eight distinct, usable slots (%.2f)" % slot_gap)
	await _frames(180)
	gap = _minimum_gap(allies.map(func(a): return a.global_position))
	_check(gap >= 2.2 and allies.all(func(a): return a.velocity.length() < 0.2), "short line settles with spacing (min gap %.2f)" % gap)

	var roster := get_first_node_in_group("mercenary_roster_3d")
	var ids := allies.map(func(a): return a.merc_data.id)
	for i in allies.size():
		roster._actors[ids[i]] = allies[i]
	var sent: int = roster.order_move(ids, point)
	slot_gap = _minimum_gap(allies.map(func(a): return a.defense_point))
	_check(sent == allies.size() and slot_gap >= UnitSpacing3D.SAME_GAP - 0.01, "roster rally spreads all eight around the flag (%.2f)" % slot_gap)
	await _frames(180)
	var rally_gap := _minimum_gap(allies.map(func(a): return a.global_position))
	_check(rally_gap >= 2.2 and allies.all(func(a): return a.state == MercenaryActor3D.MercState.IDLE), "roster rally settles and returns to defense AI (min gap %.2f)" % rally_gap)

	var pursuer := ENEMY.instantiate() as EnemyActor3D
	pursuer.setup("move_pursuer", "Raider", "west")
	pursuer.records_death = false
	pursuer.position = point + Vector3.BACK * 6.0
	world.add_child(pursuer)
	early_attackers.clear()
	roster.set_retreat_point(point + Vector3.FORWARD * 16.0)
	roster.retreat_actors(allies)
	await _frames(180)
	var reached_safety := allies.all(func(a):
		var d := WorldCoords3D.distance_xz(a.global_position, a.get_retreat_point())
		return a.state == MercenaryActor3D.MercState.RETREAT and d <= MercenaryActor3D.REACH_DISTANCE + 0.1)
	_check(early_attackers.is_empty() and reached_safety,
		"retreat reaches the safe positions without attacking a nearby pursuer")

	print("COMBAT_MOVE_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(int(failures > 0))
