extends SceneTree

## 밤 유닛 지휘(2026-11-06): 실제 마우스·키 입력으로 선택·징집·이동·공격·대형·부대 번호를 확인한다.

var checks := 0
var failures := 0
var cmd: UnitCommand3D
var cam_ctl: Node


func _initialize() -> void:
	call_deferred("_run")


func _check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
	print(("PASS: " if value else "FAIL: ") + message)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _physics(n: int) -> void:
	for i in n:
		await physics_frame


func _mouse(pos: Vector2, button: int, pressed: bool, shift := false, double := false) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.pressed = pressed
	e.position = pos
	e.global_position = pos
	e.shift_pressed = shift
	e.double_click = double
	root.push_input(e)
	await process_frame


func _click(pos: Vector2, button := MOUSE_BUTTON_LEFT, shift := false) -> void:
	await _mouse(pos, button, true, shift)
	await _mouse(pos, button, false, shift)


func _drag(a: Vector2, b: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	await _mouse(a, button, true)
	var m := InputEventMouseMotion.new()
	m.position = b
	m.global_position = b
	root.push_input(m)
	await process_frame
	await _mouse(b, button, false)


func _key(code: int, ctrl := false) -> void:
	for pressed in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = pressed
		e.ctrl_pressed = ctrl
		root.push_input(e)
		await process_frame


func _ground(p: Vector3) -> Vector2:
	return cam_ctl.get_camera().unproject_position(p)


func _run() -> void:
	root.size = Vector2i(1280, 720)
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	root.get_node("ThreatSystem").set_auto_grow(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _frames(30)
	var mercs := root.get_node("MercenaryRoster")
	var sword := MercenaryData.new("uc_sword", "검사 칼")
	var archer := MercenaryData.new("uc_archer", "궁수 리아", MercenaryData.MercClass.ARCHER)
	for m in [sword, archer]:
		m.set_defense_zone(MercenaryData.DefenseZone.WEST)
		mercs.add_mercenary(m)
	root.get_node("VillageResources").add("gold", 200)
	var squads: Node = get_first_node_in_group("squad_roster_3d")
	squads.hire_leader()
	main.get_node("MercenaryHireSync3D")._sync()
	time.advance(time.get_phase_duration() + 0.1)
	await _frames(10)
	for e in get_nodes_in_group("enemies_3d"):
		e.queue_free()
	cmd = get_first_node_in_group("unit_command_3d")
	_check(cmd != null, "HUD creates the unit command layer")
	var roster: Node = get_first_node_in_group("mercenary_roster_3d")
	var hud: Node = get_first_node_in_group("command_hud_3d")
	var a_sword: MercenaryActor3D = roster.get_actor("uc_sword")
	var a_archer: MercenaryActor3D = roster.get_actor("uc_archer")
	var squad_actors: Array = squads.get_actors(squads.squads[0].id)
	_check(squad_actors.size() >= 2, "a squad is out (%d)" % squad_actors.size())
	# 한 화면에 모은다.
	var base := Vector3(-60, 0, 20)
	a_sword.global_position = base
	a_archer.global_position = base + Vector3(5, 0, 0)
	for i in squad_actors.size():
		squad_actors[i].global_position = base + Vector3(-8 + (i % 3) * 2.0, 0, 6 + (i / 3) * 2.0)
	for a in [a_sword, a_archer] + squad_actors:
		a.defense_point = a.global_position
	cam_ctl = get_first_node_in_group("camera_controller_3d")
	cam_ctl.focus_area(base + Vector3(0, 0, 3), Vector2(22, 13))
	await _frames(120)
	var view := root.get_visible_rect()
	_check([a_sword, a_archer, squad_actors[0]].all(func(a): return view.has_point(cmd.screen_pos(a))), "units are on screen (%s in %s)" % [cmd.screen_pos(a_sword), view.size])

	# ── 선택 ──
	await _click(cmd.screen_pos(a_archer))
	_check(cmd.selected == [a_archer], "click selects one elite")
	_check(a_archer.get_node_or_null("SelectRing") != null, "selected unit gets a ring")
	_check(hud.unit_panel.visible and hud.selected_id == "uc_archer", "selection panel shows, elite window opens")
	await _click(cmd.screen_pos(squad_actors[1]))
	_check(cmd.selected.size() == squad_actors.size() and squad_actors.all(func(a): return a in cmd.selected), "clicking a soldier selects the whole squad")
	await _click(cmd.screen_pos(a_sword), MOUSE_BUTTON_LEFT, true)
	_check(a_sword in cmd.selected and cmd.selected.size() == squad_actors.size() + 1, "shift-click adds a unit")
	await _click(cmd.screen_pos(a_sword), MOUSE_BUTTON_LEFT, true)
	_check(not a_sword in cmd.selected, "shift-click again removes it")
	await _click(_ground(base + Vector3(0, 0, -9)))
	_check(cmd.selected.is_empty() and not hud.unit_panel.visible, "clicking empty ground clears the selection")
	var p1 := cmd.screen_pos(a_sword) + Vector2(-25, -25)
	var p2 := cmd.screen_pos(a_archer) + Vector2(25, 25)
	await _drag(p1, p2)
	_check(cmd.selected.size() == 2 and a_sword in cmd.selected and a_archer in cmd.selected, "drag box selects both elites")

	# ── 우클릭 이동: 징집 + 대형 ──
	var dest := base + Vector3(0, 0, -6)
	await _click(_ground(dest), MOUSE_BUTTON_RIGHT)
	_check(a_sword.drafted and a_archer.drafted, "right-click drafts the selection")
	_check(a_sword.defense_point.distance_to(a_archer.defense_point) > 1.5, "units get separate formation spots")
	_check(Vector2(a_sword.defense_point.x, a_sword.defense_point.z).distance_to(Vector2(dest.x, dest.z)) < 3.0, "formation is around the clicked point")
	await _physics(120)
	_check(WorldCoords3D.distance_xz(a_sword.global_position, a_sword.defense_point) < 0.6 and WorldCoords3D.distance_xz(a_archer.global_position, a_archer.defense_point) < 0.6, "both walk to their spots (%.2f, %.2f; drafted %s %s; state %d)" % [WorldCoords3D.distance_xz(a_sword.global_position, a_sword.defense_point), WorldCoords3D.distance_xz(a_archer.global_position, a_archer.defense_point), a_sword.drafted, a_archer.drafted, a_sword.state])
	_check((a_sword.get_node("SelectRing").material_override as StandardMaterial3D).albedo_color == UnitCommand3D.RING_GOLD, "drafted ring turns gold")

	# ── 징집: 지키기 + 자유 사격 ──
	var enemy: EnemyActor3D = load("res://scenes/enemy_3d.tscn").instantiate()
	enemy.setup("uc_enemy", "Raider", "west")
	get_first_node_in_group("world3d").add_child(enemy)
	enemy.global_position = a_archer.global_position + Vector3(-7, 0, -1)
	enemy.max_hp = 400
	enemy.current_hp = 400
	enemy.set_physics_process(false)
	var sword_spot: Vector3 = a_sword.global_position
	await _physics(120)
	_check(enemy.current_hp < 400, "drafted archer fires at will at an enemy in range (%d)" % enemy.current_hp)
	_check(WorldCoords3D.distance_xz(a_sword.global_position, sword_spot) < 0.5, "drafted swordsman holds instead of chasing")
	await _key(KEY_F)
	_check(not a_archer.fire_at_will, "F turns fire-at-will off")
	var shots := [0]
	a_archer.attack_performed.connect(func(_t): shots[0] += 1)
	await _physics(120)
	_check(shots[0] == 0, "archer holds fire (%d shots)" % shots[0])
	await _key(KEY_F)

	# ── 우클릭 적: 공격 명령 ──
	var d0 := WorldCoords3D.distance_xz(a_sword.global_position, enemy.global_position)
	await _click(cmd.screen_pos(enemy), MOUSE_BUTTON_RIGHT)
	_check(a_sword.get_order_target() == enemy, "right-click on an enemy orders an attack")
	await _physics(60)
	_check(WorldCoords3D.distance_xz(a_sword.global_position, enemy.global_position) < d0 - 1.0, "swordsman closes in on the ordered target")

	# ── 부대 번호 ──
	await _key(KEY_1, true)
	await _key(KEY_ESCAPE)
	_check(cmd.selected.is_empty() and not main.get_node("OptionsMenu").visible, "Esc clears the selection without opening the menu")
	await _key(KEY_1)
	_check(cmd.selected.size() == 2 and a_sword in cmd.selected, "1 recalls the group saved with Ctrl+1")

	# ── 징집 해제 ──
	await _key(KEY_R)
	_check(not a_sword.drafted and not a_archer.drafted, "R undrafts when everyone is drafted")
	_check(a_archer.state != MercenaryActor3D.MercState.DRAFTED, "undrafted units return to zone defense AI")

	# ── 우클릭 드래그: 한 줄 ──
	cmd.select(squad_actors)
	var la := base + Vector3(-10, 0, -2)
	var lb := base + Vector3(-2, 0, -2)
	await _drag(_ground(la), _ground(lb), MOUSE_BUTTON_RIGHT)
	var zs: Array = squad_actors.map(func(a): return a.defense_point.z)
	var xs: Array = squad_actors.map(func(a): return a.defense_point.x)
	_check(zs.all(func(z): return absf(z - la.z) < 0.6) and xs.max() - xs.min() > 5.0, "right-drag lines the squad up along the drag (z %s x %s sel %d)" % [zs, xs, cmd.selected.size()])

	# ── 더블클릭: 같은 종류 ──
	await _mouse(cmd.screen_pos(squad_actors[0]), MOUSE_BUTTON_LEFT, true, false, true)
	await _mouse(cmd.screen_pos(squad_actors[0]), MOUSE_BUTTON_LEFT, false)
	_check(squad_actors.all(func(a): return a in cmd.selected) and not a_archer in cmd.selected, "double-click selects every squad unit on screen")

	# ── 낮이 되면 선택이 풀린다 ──
	time.advance(time.get_phase_duration() + 0.1)
	await _frames(5)
	_check(cmd.selected.is_empty() and not hud.unit_panel.visible, "selection clears at dawn")

	print("UNIT_COMMAND checks=%d failures=%d" % [checks, failures])
	print("UNIT_COMMAND_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(1 if failures > 0 else 0)
