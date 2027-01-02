extends SceneTree

## 밤 습격 적이 거점보다 먼저 진격로 옆 시설(여관 등)을 부수고, 습격 밤에 마을 성문이 닫히는지 확인한다.

var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
	print(("PASS: " if condition else "FAIL: ") + message)


func _run() -> void:
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 30:
		await process_frame
	var world: Node3D = main.get_node("World3D")
	var keep: Node3D = world.get_node("Keep")
	var inn: Node3D = null
	for node in get_nodes_in_group("core_buildings_3d"):
		if node.get_core_type() == "inn":
			inn = node
	_check(inn != null, "main scene has an inn")
	_check(not SiegeTarget3D.is_target(keep), "keep is left to the core attack path")
	_check(SiegeTarget3D.is_target(inn), "inn is a siege target")
	var town_gates := get_nodes_in_group("gates_3d").filter(func(g): return g.get_script() == preload("res://scripts/town_gate_3d.gd"))
	_check(town_gates.size() == FortressLayout3D.GATES.size() and town_gates.all(func(g): return g.is_open()), "town gates start open in the day")

	# 습격 밤: 성문 폐쇄
	time.advance(time.get_phase_duration() + .1)
	for i in 3:
		await process_frame
	var spawner := main.get_node("FirstEncounterSpawner3D")
	_check(spawner.get_enemy_count() > 0, "raid spawned at night")
	_check(town_gates.all(func(g): return g.is_closed()), "raid night closes the open town gates")
	spawner.despawn_encounter()

	# 여관 옆에 놓인 침공 적은 거점이 아니라 여관부터 공격한다.
	inn.set_meta(SiegeTarget3D.META_MAX, 16)
	var b := SiegeTarget3D.bounds(inn)
	var point := Vector3(b.end.x + 2.0, 0, b.get_center().z)
	var enemy: EnemyActor3D = load("res://scenes/enemy_3d.tscn").instantiate()
	enemy.position = point
	world.add_child(enemy)
	enemy.set_route([], keep.global_position)
	enemy.set_core_target(keep)
	var hits := [0, 0]  # [여관, 거점] — 람다는 지역 int를 값으로 잡으므로 배열에 센다.
	enemy.attack_performed.connect(func(target):
		if target == inn:
			hits[0] += 1
		elif target == keep:
			hits[1] += 1)
	var saw_structure := false
	for i in 240:
		if enemy.state == EnemyActor3D.EnemyState.STRUCTURE_ATTACK and enemy.get_structure_target() == inn:
			saw_structure = true
		if SiegeTarget3D.is_destroyed(inn):
			break
		await physics_frame
	_check(saw_structure, "raider switches to structure attack on the nearby inn")
	_check(hits[0] == 2 and hits[1] == 0, "inn takes two default-damage hits before the keep is touched (inn=%d keep=%d)" % hits)
	_check(SiegeTarget3D.is_destroyed(inn), "inn is destroyed by natural attacks")
	# 2027-01-02: 새 도시 건물은 무너지면 모델 전체가 어두운 재질로 바뀐다.
	_check(inn.find_children("*", "MeshInstance3D", true, false).any(func(m): return m.material_override == CityArt3D.material("dark")), "destroyed inn turns dark")
	for i in 20:
		await physics_frame
	_check(enemy.get_structure_target() != inn, "raider leaves the destroyed inn")
	_check(enemy.state != EnemyActor3D.EnemyState.STRUCTURE_ATTACK or enemy.get_structure_target() != null, "no attack on a dead target")
	enemy.queue_free()

	# 거점 목표가 없는 적(던전 등)은 건물을 공격하지 않는다.
	var stranger: EnemyActor3D = load("res://scenes/enemy_3d.tscn").instantiate()
	var tavern: Node3D = null
	for node in get_nodes_in_group("core_buildings_3d"):
		if node.get_core_type() == "tavern":
			tavern = node
	var tb := SiegeTarget3D.bounds(tavern)
	stranger.position = Vector3(tb.end.x + 2.0, 0, tb.get_center().z)
	world.add_child(stranger)
	stranger.set_route([], stranger.position)
	for i in 30:
		await physics_frame
	_check(stranger.state != EnemyActor3D.EnemyState.STRUCTURE_ATTACK and SiegeTarget3D.current_hp(tavern) == SiegeTarget3D.max_hp(tavern), "enemy without a keep target ignores buildings")
	stranger.queue_free()

	# 낮: 닫았던 성문 재개방
	time.advance(time.get_phase_duration() + .1)
	for i in 3:
		await process_frame
	_check(town_gates.all(func(g): return g.is_open()), "day reopens the gates the raid closed")

	print("SIEGE_ASSERTIONS=%d/%d" % [checks - failures, checks])
	print("SIEGE_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
