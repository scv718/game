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
	squads.muster()   # 2026-11-17: 부대장 고용 없음, 민가 일반병이 부대로 모인다
	# 1부대에만 부대장을 넣고 2부대는 비워 둔다.
	var lead := MercenaryData.new("uc_lead", "부대장 단")
	lead.set_defense_zone(MercenaryData.DefenseZone.WEST)
	mercs.add_mercenary(lead)
	squads.assign_elite(squads.squads[0].id, lead.id)
	if squads.squads.size() > 1:
		squads.clear_elite(squads.squads[1].id)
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
	var out := get_nodes_in_group("mercenaries_3d").filter(func(u): return not u.is_in_group(WallGarrison3D.GROUP))
	var closest := INF
	for i in out.size():
		for j in i:
			closest = minf(closest, WorldCoords3D.distance_xz(out[i].defense_point, out[j].defense_point))
	_check(out.size() > squad_actors.size() and closest >= UnitSpacing3D.SAME_GAP, "squads and elites at one post each get their own place (%d units, closest %.2f)" % [out.size(), closest])
	# 한 화면에 모은다. 남문 안쪽 빈 땅(왕도 개편 뒤 예전 자리에는 취사장이 섰다).
	var base := Vector3(0, 0, 86)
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

	# ── 2026-11-18: 우클릭 이동·공격은 다시 쓴다. R/F/H 징집 단축키는 계속 끈다 ──
	var dest := base + Vector3(0, 0, -6)
	var before: Vector3 = a_sword.defense_point
	await _click(_ground(dest), MOUSE_BUTTON_RIGHT)
	_check(a_sword.defense_point != before and WorldCoords3D.distance_xz(a_sword.defense_point, dest) < 6.0, "right-click on ground moves the selection (%s)" % a_sword.defense_point)
	var drafted_now: bool = a_sword.drafted
	await _key(KEY_R)
	await _key(KEY_H)
	_check(a_sword.drafted == drafted_now, "R and H stay off")
	await _key(KEY_F)
	_check(a_archer.fire_at_will, "F stays off")
	# ── 우클릭 적: 공격 명령 ──
	var enemy: EnemyActor3D = load("res://scenes/enemy_3d.tscn").instantiate()
	enemy.setup("uc_enemy", "Raider", "west")
	get_first_node_in_group("world3d").add_child(enemy)
	enemy.global_position = a_sword.global_position + Vector3(-14, 0, -6)
	enemy.max_hp = 400
	enemy.current_hp = 400
	enemy.set_physics_process(false)
	var d0 := WorldCoords3D.distance_xz(a_sword.global_position, enemy.global_position)
	await _click(cmd.screen_pos(enemy), MOUSE_BUTTON_RIGHT)
	_check(a_sword.get_order_target() == enemy and a_archer.get_order_target() == enemy, "right-click on an enemy orders an attack")
	await _physics(60)
	_check(WorldCoords3D.distance_xz(a_sword.global_position, enemy.global_position) < d0 - 1.0, "swordsman closes in on the ordered target")

	# ── 둘레에 들어온 적은 명령 없이도 스스로 공격하러 간다 ──
	for a in [a_sword, a_archer]:
		a.set_drafted(false)
	a_sword.global_position = enemy.global_position + Vector3(14, 0, 6)
	a_sword.defense_point = a_sword.global_position
	d0 = WorldCoords3D.distance_xz(a_sword.global_position, enemy.global_position)
	await _physics(120)
	_check(WorldCoords3D.distance_xz(a_sword.global_position, enemy.global_position) < d0 - 1.0, "swordsman walks to a nearby enemy on its own")
	for i in 6:
		if enemy.current_hp < 400:
			break
		await _physics(60)
	_check(enemy.current_hp < 400, "nearby enemy is attacked without an order (%d, dist %.1f, state %d)" % [enemy.current_hp, WorldCoords3D.distance_xz(a_sword.global_position, enemy.global_position), a_sword.state])
	enemy.queue_free()
	await _physics(5)

	# ── 우클릭 드래그: 한 줄 ──
	cmd.select(squad_actors)
	var la := base + Vector3(-10, 0, -2)
	var lb := base + Vector3(-2, 0, -2)
	await _drag(_ground(la), _ground(lb), MOUSE_BUTTON_RIGHT)
	var zs: Array = squad_actors.map(func(a): return a.defense_point.z)
	var xs: Array = squad_actors.map(func(a): return a.defense_point.x)
	_check(zs.all(func(z): return absf(z - la.z) < 0.6) and xs.max() - xs.min() > 5.0, "right-drag lines the squad up along the drag (z %s x %s)" % [zs, xs])
	cmd.select([a_sword, a_archer])

	# ── 부대 번호 ──
	await _key(KEY_1, true)
	await _key(KEY_ESCAPE)
	_check(cmd.selected.is_empty() and not main.get_node("OptionsMenu").visible, "Esc clears the selection without opening the menu")
	await _key(KEY_1)
	_check(cmd.selected.size() == 2 and a_sword in cmd.selected, "1 recalls the group saved with Ctrl+1")

	# ── 더블클릭: 같은 종류 ──
	await _mouse(cmd.screen_pos(squad_actors[squad_actors.size() - 1]), MOUSE_BUTTON_LEFT, true, false, true)
	await _mouse(cmd.screen_pos(squad_actors[squad_actors.size() - 1]), MOUSE_BUTTON_LEFT, false)
	_check(squad_actors.all(func(a): return a in cmd.selected) and not a_archer in cmd.selected, "double-click selects every squad unit on screen")

	# ── 부대장 없는 부대도 선택하고 직접 지휘한다 ──
	var free_actors: Array = squads.get_actors(squads.squads[1].id) if squads.squads.size() > 1 else []
	_check(not free_actors.is_empty() and squads.get_squad(squads.squads[1].id).elite_id == "", "the second squad is out without a leader (%d)" % free_actors.size())
	for i in free_actors.size():
		free_actors[i].global_position = base + Vector3(8 + (i % 3) * 2.0, 0, 6 + (i / 3) * 2.0)
		free_actors[i].defense_point = free_actors[i].global_position
	await _physics(2)
	await _click(cmd.screen_pos(free_actors[0]))
	_check(free_actors.all(func(a): return a in cmd.selected), "click selects the whole leaderless squad")
	await _drag(cmd.screen_pos(free_actors[0]) + Vector2(-30, -30), cmd.screen_pos(free_actors[free_actors.size() - 1]) + Vector2(30, 30))
	_check(free_actors.all(func(a): return a in cmd.selected), "box selection includes the leaderless squad")
	var free_before: Vector3 = free_actors[0].defense_point
	await _click(_ground(base + Vector3(5, 0, -5)), MOUSE_BUTTON_RIGHT)
	_check(free_actors.all(func(a): return a.drafted) and free_actors[0].defense_point != free_before, "right-click moves the leaderless squad")
	cmd.select(free_actors)
	_check(not hud.elite_commands.visible and hud.unit_panel.visible, "selected orders occupy one panel")
	var rally_button := hud.unit_panel.find_child("SelectedRally", true, false) as Button
	var attack_button := hud.unit_panel.find_child("SelectedAttack", true, false) as Button
	_check(rally_button != null and attack_button != null, "the leaderless squad has rally and attack controls")
	if rally_button != null and attack_button != null:
		var rally_point := base + Vector3(5, 0, -9)
		rally_button.pressed.emit()
		await _click(_ground(rally_point))
		_check(free_actors.all(func(a): return WorldCoords3D.distance_xz(a.defense_point, rally_point) < 12.0), "rally button sends the selected squad to the clicked ground")
		attack_button = hud.unit_panel.find_child("SelectedAttack", true, false)
		attack_button.pressed.emit()
		await _click(_ground(base + Vector3(3, 0, -12)))
		_check(free_actors.all(func(a): return a.attack_moving) and not a_archer.attack_moving, "attack button orders only the selected squad to advance")
	squads.command_squad(squads.squads[1].id, false)
	_check(free_actors[0].state == MercenaryActor3D.MercState.REGROUP, "per-squad rally includes a leaderless squad")
	var attack_point := base + Vector3(2, 0, -3)
	hud.selected_id = ""
	roster.attack_order_ids = []
	roster.toggle_focus_mode()
	await _click(_ground(attack_point))
	_check(free_actors[0].attack_moving and free_actors[0].defense_point != free_before, "the global attack button sends a leaderless squad too")
	# 부대장이 죽어도 병사들은 받은 명령과 선택을 유지한다.
	var led_id: String = squads.squads[0].id
	cmd.select(squads.get_actors(led_id))
	_check(not cmd.selected.is_empty(), "a led squad is selectable")
	cmd.order_move(base + Vector3(-5, 0, -7))
	var led_soldiers: Array = squads.get_actors(led_id).filter(func(a): return not a.get_meta("squad_leader", false))
	var lead_actor: Node = roster.get_actor("uc_lead")
	if lead_actor != null:
		lead_actor.take_damage(99999)
		await _frames(3)
	_check(squads.is_commandable(led_id) and led_soldiers.all(func(a): return a in cmd.alive_selected() and a.drafted), "losing the leader keeps soldiers selected and their orders active")

	# ── 낮이 되면 선택이 풀린다 ──
	time.advance(time.get_phase_duration() + 0.1)
	await _frames(5)
	_check(cmd.selected.is_empty() and not hud.unit_panel.visible, "selection clears at dawn")

	print("UNIT_COMMAND checks=%d failures=%d" % [checks, failures])
	print("UNIT_COMMAND_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(1 if failures > 0 else 0)
