extends SceneTree

## 퇴각 지점(2026-11-06): 지정 모드 → 땅 클릭 → 깃발, 퇴각 명령이 그 지점으로, 겹치지 않게 벌려 서기,
## 우클릭 취소, 저장/불러오기, 웨이브 규모 20마리.

var checks := 0
var failures := 0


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


func _mouse(pos: Vector2, button: int) -> void:
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = button
		e.pressed = pressed
		e.position = pos
		e.global_position = pos
		root.push_input(e)
		await process_frame


func _key(code: int) -> void:
	for pressed in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = pressed
		root.push_input(e)
		await process_frame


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
	for s in [["rp_a", "검사 A"], ["rp_b", "검사 B"]]:
		var m := MercenaryData.new(s[0], s[1])
		m.set_defense_zone(MercenaryData.DefenseZone.WEST)
		mercs.add_mercenary(m)
	root.get_node("VillageResources").add("gold", 200)
	var squads: Node = get_first_node_in_group("squad_roster_3d")
	squads.muster()   # 2026-11-17: 부대장 고용 없음, 민가 일반병이 부대로 모인다
	main.get_node("MercenaryHireSync3D")._sync()
	var roster: Node = get_first_node_in_group("mercenary_roster_3d")
	var hud: Node = get_first_node_in_group("command_hud_3d")
	var cam_ctl: Node = get_first_node_in_group("camera_controller_3d")
	var world: Node = get_first_node_in_group("world3d")
	var default_rally: Vector3 = roster.get_safe_rally()
	_check(not roster.has_retreat_point(), "no retreat point at start")

	# ── 낮에 T로 지정 ──
	var spot := Vector3(-40, 0, 30)
	cam_ctl.focus_area(spot, Vector2(20, 11))
	await _frames(120)
	await _key(KEY_T)
	_check(roster.retreat_pick_active, "T starts retreat point picking in the day")
	await _mouse(cam_ctl.get_camera().unproject_position(spot), MOUSE_BUTTON_LEFT)
	_check(not roster.retreat_pick_active, "click ends picking")
	_check(roster.has_retreat_point() and WorldCoords3D.distance_xz(roster.retreat_point, spot) < 1.0, "clicked ground becomes the retreat point (%s)" % roster.retreat_point)
	var flag := world.get_node_or_null("RetreatFlag") as Node3D
	_check(flag != null and WorldCoords3D.distance_xz(flag.global_position, spot) < 1.0, "a flag stands on the retreat point")
	_check(WorldCoords3D.distance_xz(roster.get_safe_rally(), spot) < 1.0, "safe rally now uses the retreat point")

	# 우클릭 취소는 지점을 바꾸지 않는다.
	roster.begin_retreat_pick()
	await _mouse(cam_ctl.get_camera().unproject_position(spot + Vector3(8, 0, 0)), MOUSE_BUTTON_RIGHT)
	_check(not roster.retreat_pick_active and WorldCoords3D.distance_xz(roster.retreat_point, spot) < 1.0, "right-click cancels without moving the point")

	# ── 밤: 패널 퇴각 → 선택 유닛이 깃발로 ──
	time.advance(time.get_phase_duration() + 0.1)
	await _frames(10)
	for e in get_nodes_in_group("enemies_3d"):
		e.queue_free()
	var a: MercenaryActor3D = roster.get_actor("rp_a")
	var b: MercenaryActor3D = roster.get_actor("rp_b")
	var cmd: UnitCommand3D = get_first_node_in_group("unit_command_3d")
	cmd.select([a, b])
	await _frames(2)
	var back: Button = null
	for btn in hud.unit_panel.find_children("*", "Button", true, false):
		if btn.text == "퇴각":
			back = btn
	_check(back != null, "unit panel has a retreat button")
	_check(hud.unit_panel.find_children("*", "Button", true, false).any(func(x): return x.text.begins_with("퇴각 지점")), "unit panel has a retreat point button")
	# 2026-11-30: 기본은 자동 전투, 버튼은 '자리 고정' 하나(이름 고정·켜짐은 눌린 모양). '멈춤'은 같은 일이라 뺐다.
	var hold_btns: Array = hud.unit_panel.find_children("*", "Button", true, false).filter(func(x): return x.text == "자리 고정")
	var names: Array = hud.unit_panel.find_children("*", "Button", true, false).map(func(x): return x.text)
	_check(hold_btns.size() == 1 and not hold_btns[0].button_pressed and not names.has("멈춤") and not names.has("자동 전투로"), "unit panel has one fixed '자리 고정' toggle, off by default (%s)" % [names])
	hold_btns[0].pressed.emit()
	await _frames(2)
	var hold_on: Array = hud.unit_panel.find_children("*", "Button", true, false).filter(func(x): return x.text == "자리 고정")
	_check(a.drafted and b.drafted and hold_on.size() == 1 and hold_on[0].button_pressed, "pressing it fixes both units and the button stays lit with the same name")
	hold_on[0].pressed.emit()
	await _frames(2)
	_check(not a.drafted and not b.drafted, "pressing it again returns them to auto battle")
	for btn in hud.unit_panel.find_children("*", "Button", true, false):
		if btn.text == "퇴각":
			back = btn   # 토글하면 패널을 새로 그려서 다시 찾는다
	back.pressed.emit()
	_check(a.state == MercenaryActor3D.MercState.RETREAT and b.state == MercenaryActor3D.MercState.RETREAT, "selected units retreat")
	_check(WorldCoords3D.distance_xz(a.get_retreat_point(), spot) < 3.0 and WorldCoords3D.distance_xz(b.get_retreat_point(), spot) < 3.0, "they head for the flag")
	_check(a.get_retreat_point().distance_to(b.get_retreat_point()) > 1.0, "retreat spots are spread out")

	# 전체 퇴각(왼쪽 버튼)도 같은 곳, 부대 병사까지 서로 다른 자리.
	hud._global_command(TacticalCommandUI.Command.RETREAT)
	var all: Array = [a, b] + squads.get_actors(squads.squads[0].id)
	var points: Array = all.map(func(u): return u.get_retreat_point())
	_check(points.all(func(p): return WorldCoords3D.distance_xz(p, spot) < 6.0), "army retreat goes to the flag")
	var unique := {}
	for p in points:
		unique[Vector2i(roundi(p.x * 2), roundi(p.z * 2))] = true
	_check(unique.size() == points.size(), "elites and squad soldiers get separate spots (%d/%d)" % [unique.size(), points.size()])

	# ── 저장/불러오기 ──
	time.advance(time.get_phase_duration() + 0.1)
	await _frames(5)
	var save := get_first_node_in_group("save_game_3d")
	if save != null:
		var data: Dictionary = save.capture()
		_check(data.has("retreat_point"), "save keeps the retreat point")
		roster.clear_retreat_point()
		await _frames(2)
		_check(world.get_node_or_null("RetreatFlag") == null or world.get_node("RetreatFlag").is_queued_for_deletion(), "clearing removes the flag")
		save.apply(data)
		await _frames(2)
		_check(roster.has_retreat_point() and WorldCoords3D.distance_xz(roster.retreat_point, spot) < 1.0, "load restores the retreat point")
	else:
		_check(false, "SaveGame3D autoload exists")
	roster.clear_retreat_point()
	_check(roster.get_safe_rally().distance_to(default_rally) < 0.1, "clearing falls back to the plaza")

	# ── 웨이브 규모 ──
	var spawner: Node = main.get_node("FirstEncounterSpawner3D")
	spawner.force_wave_scaling = true
	_check(spawner.wave_plan(1).size() >= 40, "wave 1 brings at least 40 monsters (%d)" % spawner.wave_plan(1).size())
	_check(spawner.wave_plan(2).size() > spawner.wave_plan(1).size(), "waves grow")
	_check(spawner.wave_plan(99).size() == spawner.WAVE_MAX, "wave size caps at %d" % spawner.WAVE_MAX)

	print("RETREAT_POINT checks=%d failures=%d" % [checks, failures])
	print("RETREAT_POINT_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(1 if failures > 0 else 0)
