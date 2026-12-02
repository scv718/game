extends SceneTree

## 2026-11-21 성벽을 기어오르는 몬스터(방향 B 2단계).
## 성벽 위가 비면 넘어 들어오고, 성벽 위 원거리는 오르는 동안 쏘고, 성벽 위 근접은 올라온 적을 막는다.
## 땅의 근접은 벽에 붙어 오르는 적에게 닿지 않는다. 성 밖에서 붙은 근접은 오르기 전에 붙잡는다.

var checks := 0
var failures := 0
var world: Node


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
	print(("PASS: " if condition else "FAIL: ") + message)


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _climber(id: String, pos: Vector3, hp := 30) -> EnemyActor3D:
	var e: EnemyActor3D = load("res://scenes/enemy_3d.tscn").instantiate()
	e.setup(id, id, "west")
	e.records_death = false
	var spawner := get_first_node_in_group("first_encounter_spawner_3d")
	if spawner == null:
		spawner = current_scene.find_child("FirstEncounterSpawner3D", true, false)
	spawner.make_climber(e)
	e.max_hp = hp
	e.current_hp = hp
	world.add_child(e)
	e.global_position = pos
	var keep := world.get_node_or_null("Keep")
	if keep != null:
		e.set_core_target(keep)
	return e


func _merc(id: String, cls: int, pos: Vector3) -> MercenaryActor3D:
	var a: MercenaryActor3D = load("res://scenes/mercenary_3d.tscn").instantiate()
	a.merc_data = MercenaryData.new(id, id, cls)
	world.add_child(a)
	a.global_position = pos
	a.defense_point = pos
	return a


func _wait_phase(e: EnemyActor3D, phase: int, frames: int) -> bool:
	for i in frames:
		await physics_frame
		if not is_instance_valid(e) or not e.alive:
			return false
		if e._climber.phase == phase:
			return true
	return false


func _run() -> void:
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _frames(40)
	world = get_first_node_in_group("world3d")
	time.advance(time.get_phase_duration() + 0.1)
	await _frames(10)
	# 2026-11-29 성벽 수비대(WallGarrison3D)가 밤마다 성벽에 서지만, 여기서는 빈 성벽·직접 세운 수비로 벽타기만 본다.
	get_first_node_in_group("squad_roster_3d").garrison.despawn()
	var spawner := main.find_child("FirstEncounterSpawner3D", true, false)
	for e in get_nodes_in_group("enemies_3d"):
		e.queue_free()
	await _frames(2)
	_check(spawner.climber_count(1) == 3 and spawner.climber_count(5) == 7 and spawner.climber_count(30) == spawner.CLIMBER_MAX, "wave 1 brings 3 climbers, +1 per wave (capped)")

	# 1) 성벽 위가 비어 있으면: 기어올라 안쪽으로 넘어온다
	var c1 := _climber("climb_free", FortressLayout3D.spread3(Vector3(-122, 0, 34)))
	_check(c1.can_climb and c1._climber != null, "a climber monster carries the wall-climb behaviour")
	var climbed := await _wait_phase(c1, WallClimber3D.Phase.CLIMB, 900)
	_check(climbed, "it runs to the wall foot and starts climbing")
	var mid_y := c1.global_position.y
	await _frames(60)
	_check(c1.global_position.y > mid_y + 0.5, "it climbs up the wall face (y %.1f)" % c1.global_position.y)
	var on_top := await _wait_phase(c1, WallClimber3D.Phase.TOP, 300)
	_check(on_top and c1.on_wall and c1.global_position.y > 5.5, "it reaches the wall top")
	var inside := await _wait_phase(c1, WallClimber3D.Phase.DONE, 200)
	_check(inside and not c1.on_wall and c1.global_position.y < 0.5 and c1.global_position.x > FortressLayout3D.TOWN_GATES[0].x, "with nobody on the wall it drops inside the town (x %.1f)" % c1.global_position.x)
	c1.queue_free()
	await _frames(2)

	# 2) 땅의 근접은 벽에 붙어 오르는 적에게 닿지 않는다 / 원거리는 쏜다
	var c2 := _climber("climb_shot", FortressLayout3D.spread3(Vector3(-122, 0, 34)), 500)
	await _wait_phase(c2, WallClimber3D.Phase.CLIMB, 900)
	await _frames(70)
	var ground_sword := _merc("g_sword", MercenaryData.MercClass.SWORDSMAN, FortressLayout3D.spread3(Vector3(-100, 0, 34)))
	var ground_bow := _merc("g_bow", MercenaryData.MercClass.ARCHER, FortressLayout3D.spread3(Vector3(-112, 0, 30)))
	_check(not ground_sword._can_reach(c2) and ground_bow._can_reach(c2), "a climbing monster is out of reach for ground melee but not for archers")
	ground_sword.queue_free()
	ground_bow.queue_free()
	c2.queue_free()
	await _frames(2)

	# 3) 성벽 위 근접이 올라온 적을 막는다(넘어오지 못한다)
	var guard := _merc("wall_guard", MercenaryData.MercClass.SWORDSMAN, FortressLayout3D.spread3(Vector3(-80, 0, 34)))
	await _frames(3)
	var slot := WallRampart3D.free_slots(self, Vector3(FortressLayout3D.TOWN_GATES[0].x, 0, 34), 1)
	guard.mount_wall(slot[0].pos, slot[0].segment)
	var c3 := _climber("climb_blocked", FortressLayout3D.spread3(Vector3(-122, 0, 34)), 60)
	var reached_top := await _wait_phase(c3, WallClimber3D.Phase.TOP, 1200)
	var got_in := false
	for i in 420:
		await physics_frame
		if not is_instance_valid(c3) or not c3.alive:
			break
		if c3._climber.phase == WallClimber3D.Phase.DONE:
			got_in = true
	_check(reached_top, "a climber reaches a guarded wall top")
	_check(not got_in and (not is_instance_valid(c3) or not c3.alive), "the wall swordsman kills it on the wall before it can drop inside")
	_check(guard.on_wall and guard.alive, "the guard stays on the wall")
	guard.queue_free()
	await _frames(2)

	# 4) 성 밖에서 붙은 근접은 오르기 전에 붙잡는다
	var c4 := _climber("climb_caught", FortressLayout3D.spread3(Vector3(-122, 0, 34)), 400)
	await _frames(2)
	var catcher := _merc("catcher", MercenaryData.MercClass.SWORDSMAN, FortressLayout3D.spread3(Vector3(-121, 0, 35.5)))
	catcher.order_hold()
	await _frames(240)
	_check(is_instance_valid(c4) and c4.alive and c4._climber.phase != WallClimber3D.Phase.CLIMB and c4._climber.phase != WallClimber3D.Phase.TOP and c4.global_position.y < 0.5,
		"a melee unit blocking it outside keeps it from climbing (phase %d)" % (c4._climber.phase if is_instance_valid(c4) else -1))
	_check(is_instance_valid(c4) and c4.current_hp < 400, "and they fight outside the wall")
	print("WALL_CLIMBER_ASSERTIONS=%d/%d" % [checks - failures, checks])
	print("WALL_CLIMBER_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
