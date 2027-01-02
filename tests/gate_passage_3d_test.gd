extends SceneTree

## 성문 통로(2026-11-08 사용자 보고 3건):
##  - 성문을 부순 적이 아래로 돌아갔다가 다시 올라옴 → 무너진 성문으로 곧장 들어오는지
##  - 용병이 성문 밖으로 못 나감 → 밤에 성문을 열면 바로 밖으로 나가는지
##  - 성문 여는 기능 → 밤 성문 목록 버튼과 성문 클릭
## 통로 길찾기 링크(Gate3D PassageLink)는 열림·붕괴 즉시 켜져 재굽기(수 초)를 기다리지 않는다.

var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
	print(("PASS: " if value else "FAIL: ") + message)


func _physics(n: int) -> void:
	for i in n:
		await physics_frame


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
	var m := MercenaryData.new("gp_sword", "검사 칼")
	m.set_defense_zone(MercenaryData.DefenseZone.WEST)
	mercs.add_mercenary(m)
	main.get_node("MercenaryHireSync3D")._sync()
	var spawner := main.get_node("FirstEncounterSpawner3D")
	spawner.set_count(3)
	spawner.roles_enabled = false
	time.advance(time.get_phase_duration() + 0.1)
	await _physics(10)
	var gates := {}
	for g in get_nodes_in_group("gates_3d"):
		if g.get("passage_size") != null:
			gates[g.get_direction()] = g
	_check(gates.has("west") and gates.has("small"), "town gates exist (%s)" % str(gates.keys()))
	var west: Gate3D = gates["west"]
	var small: Gate3D = gates["small"]
	_check(west.is_closed() and not west.is_nav_link_enabled(), "night closes the west gate and its passage link is off")

	# ── 밤 성문 목록 ──
	var hud: Node = get_first_node_in_group("command_hud_3d")
	for i in 3:
		await process_frame
	var buttons: Array = hud.gate_list.find_children("*", "Button", true, false)
	# 내부 방향은 저장과 이동에 쓰고, 성문 이름만 전투 화면의 위·오른쪽·아래·왼쪽을 따른다.
	var titles := {"west": "정문", "small": "작은 문", "east": "뒷문"}
	for direction in titles:
		var button := hud.gate_list.find_child("Gate_" + direction, true, false) as Button
		var title: String = titles[direction]
		_check(button != null and button.get_parent().find_children("*", "Label", true, false).any(
			func(l): return l.text == title), "gate control %s displays %s" % [direction, title])
		_check(DefensePosts3D.name_of(direction + "_gate") == title and StructureHealth3D.name_of(gates[direction]) == title,
			"deployment and health agree on %s" % title)
	var west_button = buttons.filter(func(b): return b.name == "Gate_west")  # 2026-12-03 UI v0.2: 이름은 옆 줄, 버튼은 열기/닫기
	_check(not west_button.is_empty() and west_button[0].text.ends_with("열기"), "night gate list offers 정문 열기 (%s)" % str(buttons.map(func(b): return b.text)))
	west_button[0].pressed.emit()
	_check(west.is_open() and west.is_nav_link_enabled(), "pressing it opens the gate and turns the passage link on at once")

	# ── 용병이 열린 성문 밖으로 ──
	var roster: Node = get_first_node_in_group("mercenary_roster_3d")
	var sword: MercenaryActor3D = roster.get_actor("gp_sword")
	for e in get_nodes_in_group("enemies_3d"):
		e.queue_free()
	await _physics(2)
	sword.global_position = west.global_position + Vector3(14, 0, 2)
	# 문루가 깊어(문짝에서 벽 줄까지 약 20) 통로를 다 벗어난 자리
	var outside: Vector3 = west.front() + Vector3(-22, 0, 3)
	sword.order_move(outside)
	var reached := false
	for i in 20 * 60:
		await physics_frame
		if WorldCoords3D.distance_xz(sword.global_position, outside) < 1.5:
			reached = true
			break
	_check(reached, "a merc walks out through the opened west gate (%.1f left)" % WorldCoords3D.distance_xz(sword.global_position, outside))
	var back := west.global_position + Vector3(14, 0, -2)
	sword.order_move(back)
	reached = false
	for i in 20 * 60:
		await physics_frame
		if WorldCoords3D.distance_xz(sword.global_position, back) < 1.5:
			reached = true
			break
	_check(reached, "and back in again")

	# ── 작은 문 붕괴: 적이 곧장 들어온다(돌아가지 않음) ──
	var nav: Node = get_first_node_in_group("navigation_3d")
	var enemy: EnemyActor3D = load("res://scenes/enemy_3d.tscn").instantiate()
	enemy.setup("gp_enemy", "Raider", "west")
	enemy.set_meta("route_gate", "small")
	get_first_node_in_group("world3d").add_child(enemy)
	var keep: Node3D = main.get_node("World3D/Keep")
	enemy.global_position = small.to_global(Vector3(2, 0, -10))
	var empty_route: Array[Vector3] = []
	enemy.set_route(empty_route, WorldCoords3D.flatten(keep.global_position))
	enemy.siege_enabled = false
	await _physics(5)
	var baked_before: int = nav.nav_rebuild_count
	small.take_damage(99999)
	_check(small.is_breached() and small.is_nav_link_enabled(), "breach turns the passage link on")
	await _physics(3)
	var max_detour := 0.0
	var crossed := false
	for i in 6 * 60:
		await physics_frame
		if not is_instance_valid(enemy):
			break
		var lateral := absf(small.to_local(enemy.global_position).x)
		max_detour = maxf(max_detour, lateral)
		if small.to_local(enemy.global_position).z > 3.0:
			crossed = true
			break
	_check(crossed, "the raider goes through the broken small gate within 6s (rebake not needed: %d→%d)" % [baked_before, nav.nav_rebuild_count])
	_check(max_detour < 12.0, "without swinging around the wall first (max sideways %.1f)" % max_detour)

	print("GATE_PASSAGE checks=%d failures=%d" % [checks, failures])
	print("GATE_PASSAGE_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(1 if failures > 0 else 0)
