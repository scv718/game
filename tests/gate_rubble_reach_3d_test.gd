extends SceneTree

## 알려진 문제(2026-11-07 기록): "아군이 부서진 성문 잔해 너머의 적을 '닿을 수 없음'으로 자주 판정한다."
## 서문을 무너뜨린 뒤 성 안 용병이 성문 밖(잔해 너머) 적에게 가는 길이 있는지, 실제로 쫓아가 싸우는지 본다.
## 재굽기 전(통로 링크만)과 재굽기 뒤 둘 다.

var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
	print(("PASS: " if value else "FAIL: ") + message)


func _boards() -> int:
	return root.find_children("*", "MeshInstance3D", true, false).filter(func(n): return n.mesh != null and n.mesh == ElementSkills3D.MARKS._plank).size()


func _physics(n: int) -> void:
	for i in n:
		await physics_frame


## 성 안 from에서 to까지 길의 끝이 to에 얼마나 가까운가(가까우면 닿을 수 있음).
func _path_gap(from: Vector3, to: Vector3) -> float:
	var map: RID = (get_first_node_in_group("world3d") as Node3D).get_world_3d().navigation_map
	var path := NavigationServer3D.map_get_path(map, from, to, true)
	if path.is_empty():
		return INF
	return WorldCoords3D.distance_xz(path[path.size() - 1], to)


func _run() -> void:
	root.size = Vector2i(1280, 720)
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	root.get_node("ThreatSystem").set_auto_grow(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 40:
		await process_frame
	var mercs := root.get_node("MercenaryRoster")
	var m := MercenaryData.new("gr_sword", "검사 칼")
	m.set_defense_zone(MercenaryData.DefenseZone.WEST)
	mercs.add_mercenary(m)
	main.get_node("MercenaryHireSync3D")._sync()
	var spawner := main.get_node("FirstEncounterSpawner3D")
	spawner.set_count(1)
	spawner.roles_enabled = false
	time.advance(time.get_phase_duration() + 0.1)
	await _physics(10)
	for e in get_nodes_in_group("enemies_3d"):
		e.queue_free()
	var west: Gate3D = null
	for g in get_nodes_in_group("gates_3d"):
		if g.get("passage_size") != null and g.get_direction() == "west":
			west = g
	_check(west != null, "west town gate exists")
	var nav: Node = get_first_node_in_group("navigation_3d")
	# 통행 방향(성문 로컬 across 축)을 월드로: 안쪽 = 광장 쪽(+x), 바깥 = 들판 쪽.
	var size: Vector2 = west.get_footprint_size()
	var across_local := Vector3(0, 0, 1) if size.x >= size.y else Vector3(1, 0, 0)
	var across: Vector3 = (west.global_transform.basis * across_local).normalized()
	if across.x < 0.0:
		across = -across
	var g := WorldCoords3D.flatten(west.global_position)
	var depth: float = float((west.get("passage_size") as Vector2).y)
	print("west gate at %s, passage %s, across %s" % [g, west.get("passage_size"), across])
	var inside := g + across * 12.0
	# 처음 굽기(비동기)가 끝나 성 안 길이 생길 때까지 기다린 뒤 무너뜨린다.
	for i in 30 * 60:
		if _path_gap(inside, inside + Vector3(0, 0, 6)) < 1.0:
			break
		await physics_frame
	_check(_path_gap(inside, inside + Vector3(0, 0, 6)) < 1.0, "initial navmesh ready")
	west.take_damage(99999)
	_check(west.is_breached(), "west gate breached")
	_check(_boards() > 0, "the broken door flies once when the gate falls in battle (%d boards)" % _boards())
	await _physics(3)
	var just_out := g - across * (depth * 0.5 + 2.0)
	var far_out := g - across * 18.0
	var in_gap := g - across * (depth * 0.25)
	var gaps := {}
	for k in [["just outside", just_out], ["in the passage", in_gap], ["far outside", far_out]]:
		gaps[k[0]] = _path_gap(inside, k[1])
	print("right after the breach: %s" % str(gaps))
	for k in gaps:
		_check(float(gaps[k]) < 1.0, "with the link: path from inside reaches %s (end %.2f away)" % [k, gaps[k]])
	# 2026-12-26: 성문은 전체 재굽기 없이 길목 지도만 바뀐다. 다리를 꺼도 지도만으로 닿아야 한다.
	var baked: int = nav.nav_rebuild_count
	await _physics(120)
	west._nav_link.enabled = false
	await _physics(120)
	_check(nav.nav_rebuild_count == baked, "the breach needs no full rebake (%d→%d)" % [baked, nav.nav_rebuild_count])
	gaps.clear()
	for k in [["just outside", just_out], ["in the passage", in_gap], ["far outside", far_out]]:
		gaps[k[0]] = _path_gap(inside, k[1])
	print("passage map only: %s" % str(gaps))
	for k in gaps:
		_check(float(gaps[k]) < 1.0, "passage map only: path from inside reaches %s (end %.2f away)" % [k, gaps[k]])

	# 실제 추격: 성 안 용병, 성문 바로 밖 적(맞아도 안 죽게 체력 크게, 움직이지 않게).
	var roster: Node = get_first_node_in_group("mercenary_roster_3d")
	var sword: MercenaryActor3D = roster.get_actor("gr_sword")
	for spot in [["just outside", just_out], ["in the passage", in_gap]]:
		var enemy: EnemyActor3D = load("res://scenes/enemy_3d.tscn").instantiate()
		enemy.setup("gr_enemy_%s" % spot[0], "Raider", "west")
		enemy.siege_enabled = false
		enemy.move_speed = 0.0
		enemy.attack_damage = 0
		get_first_node_in_group("world3d").add_child(enemy)
		enemy.max_hp = 100000
		enemy.current_hp = 100000
		enemy.global_position = spot[1]
		sword.global_position = inside
		sword.defense_point = inside
		await _physics(2)
		var hit := false
		var unreachable := 0
		var start_hp := enemy.current_hp
		for i in 10 * 60:
			await physics_frame
			if sword._unreachable_target == enemy and sword._unreachable_cooldown > 0.0:
				unreachable += 1
			if enemy.current_hp < start_hp:
				hit = true
				break
		_check(hit, "merc inside fights the raider %s the broken gate (unreachable frames %d, merc %.1f from it)" % [spot[0], unreachable, WorldCoords3D.distance_xz(sword.global_position, enemy.global_position)])
		enemy.queue_free()
		await _physics(2)

	# 문짝이 부서지는 그림은 싸우다 뚫린 순간에만. 여닫기와 저장 불러오기(_breach 직접 호출)에는 없다.
	await _physics(150)
	_check(_boards() == 0, "the door boards are cleaned up")
	for gate in get_nodes_in_group("gates_3d"):
		if gate.get("passage_size") != null and gate.get_direction() == "east":
			gate.set_open(true)
			gate.set_open(false)
			gate._breach()
			_check(gate.is_breached() and _boards() == 0, "opening, closing and loading a broken gate show no boards")
	west.take_damage(99999)
	_check(_boards() == 0, "hitting a broken gate again shows no boards")
	print("GATE_RUBBLE checks=%d failures=%d" % [checks, failures])
	quit(1 if failures > 0 else 0)
