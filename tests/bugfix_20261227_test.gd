extends SceneTree

## 2026-12-27 버그 잡기: 고친 것이 다시 생기지 않는지 본다. 항목마다 이름 앞에 [짧은 이름]을 붙인다.

const SLOT := "test_bugfix"

var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
	print(("PASS: " if condition else "FAIL: ") + message)


func _boot() -> Node:
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	var service: Node = null
	while service == null or not service.is_ready():
		await process_frame
		service = get_first_node_in_group("save_game_3d")
	for i in 10:
		await process_frame
	return main


func _lights(node: Node) -> Array:
	return node.find_children("*", "OmniLight3D", true, false)


## 먹을 수 있는 것 전부. 화면의 식재료 숫자(hud._food_total)는 네 가지를 두 번 세므로 쓰지 않는다.
func _food(res: Node) -> int:
	var total := 0
	for id in res.FOOD_DEFS:
		total += res.get_amount(id)
	return total


func _run() -> void:
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	var res := root.get_node("VillageResources")
	var threat := root.get_node("ThreatSystem")
	var main: Node = await _boot()

	# ── 왕실 서신 ──
	var letters := KingdomLetters.service(self)
	letters.send("새로 서쪽 최전선을 하사받은 기사 아스달이오", KingdomLetters.INTRO)
	letters.deliver_due(99)
	res.add("gold", 50)
	var before: int = _food(res)
	letters.send("", "FOOD_SUPPLY", 50)
	letters.deliver_due(99)
	_check(_food(res) == before + 50, "[왕실 식량] 받은 식량 50이 마을 식량에 들어온다 (%d → %d)" % [before, _food(res)])
	res.add("crop", 400)
	letters._last_grant.clear()   # 방금 받아서 거절하는 것과 섞이지 않게
	_check(letters.decide({"request_type": "FOOD_SUPPLY", "requested_amount": 10}).decision == "COUNTER_DEMAND", "[왕실 식량] 식량이 넉넉하면 지원하지 않는다")
	before = _food(res)
	letters._apply({"actions": [{"type": "LEVY_FOOD", "amount": 20}]})
	_check(_food(res) == before - 20, "[왕실 식량] 공출 20은 마을 식량에서 나간다 (%d → %d)" % [before, _food(res)])

	# ── 무너진 집 ──
	# 처음부터 있던 집과 지은 집은 저장하는 길이 다르다. 불빛은 지은 집에 늘 있다.
	var old_house: Node3D = get_nodes_in_group("houses_3d")[0]
	var old_spot := old_house.global_position
	var house: Node3D = main.find_child("TownFill3D", true, false).build_house_at("house", Vector3(60, 0, 60), 0.0)
	var spot := house.global_position
	var tall := house.scale.y
	var old_tall := old_house.scale.y
	SiegeTarget3D.damage(old_house, 99999)
	var lamps := _lights(house)
	time.advance(time.get_phase_duration() + 0.1)
	await process_frame
	_check(not lamps.is_empty() and lamps.all(func(l): return l.visible), "[창문 불빛] 서 있는 집은 밤에 불이 켜진다")
	var panes := _glowing(house)
	SiegeTarget3D.damage(house, 99999)
	_check(panes > 0 and _glowing(house) == 0, "[창문 불빛] 무너지면 창문 그림도 어두워진다 (빛나는 면 %d → %d)" % [panes, _glowing(house)])
	_check(lamps.all(func(l): return not l.visible), "[창문 불빛] 무너지면 바로 꺼진다")
	time.advance(time.get_phase_duration() + 0.1)
	time.advance(time.get_phase_duration() + 0.1)
	await process_frame
	_check(lamps.all(func(l): return not l.visible), "[창문 불빛] 다음 밤에도 무너진 집은 켜지지 않는다")
	for e in get_nodes_in_group("enemies_3d"):
		e.queue_free()
	time.advance(time.get_phase_duration() + 0.1)
	await process_frame

	# ── 감시탑과 성문 ──
	var tower: Node3D = WatchTower3D.towers(self)[0]
	SiegeTarget3D.damage(tower, 99999)
	var gate: Gate3D = get_nodes_in_group("gates_3d")[0]
	var facing := gate.get_direction()
	gate.set_closed()
	gate.take_damage(99999)

	# ── 성벽 겹쳐 짓기 ──
	var builder: Node = get_first_node_in_group("town_builder_3d")
	res.add("wood", 100)
	builder.begin("town_wall")
	await physics_frame
	var at := Vector3(-120, 0, 60)
	builder.update_preview(at)
	_check(builder.click_at(at), "목책을 짓는다")
	await physics_frame
	await physics_frame
	var wood: int = res.get_amount("wood")
	builder.update_preview(at)
	_check(not builder.click_at(at) and res.get_amount("wood") == wood, "[성벽] 같은 자리를 또 눌러도 겹쳐 짓지 않고 목재도 안 든다 (%d → %d)" % [wood, res.get_amount("wood")])
	builder.cancel()

	res.add("gold", 5)
	letters.send("안부를 전하오", "OTHER")
	var trust: int = letters.trust
	var letter_count: int = letters.letters.size()

	# ── 저장하고 새 월드에 불러오기(두 번) ──
	time._elapsed = 100.0
	threat._process(0.0)
	threat.from_snapshot({"current": 30.0})
	var save: Node = get_first_node_in_group("save_game_3d")
	_check(save.save_slot(SLOT), "저장됨 " + save.last_error)
	for turn in 2:
		time._elapsed = 0.0
		threat._process(0.0)
		main.queue_free()
		await process_frame
		await process_frame
		main = await _boot()
		save = get_first_node_in_group("save_game_3d")
		var calls := [0]
		gate = get_nodes_in_group("gates_3d").filter(func(g): return g.get_direction() == facing)[0]
		gate.breached.connect(func(_g): calls[0] += 1)
		_check(save.load_slot_now(SLOT), "불러옴 %d번째" % (turn + 1))
		await process_frame
		await process_frame
		_check(absf(threat.get_current() - 30.0) < 0.5, "[위협도] 불러와도 30 그대로 (%.1f)" % threat.get_current())
		_check(gate.is_breached() and calls[0] == 0, "[성문] 뚫린 채 돌아오고, 방금 뚫린 것처럼 알리지 않는다 (신호 %d번)" % calls[0])
		_check(SiegeTarget3D.is_destroyed(WatchTower3D.towers(self)[0]), "[감시탑] 부서진 탑은 불러와도 부서져 있다")
		_check(save.save_slot(SLOT) and not FileAccess.file_exists(SaveGame3D.slot_path(SLOT) + ".tmp"), "[저장 파일] 있던 슬롯에 덮어쓰고 임시 파일을 남기지 않는다")
	letters = KingdomLetters.service(self)
	_check(letters.trust == trust and letters.has_profile() and letters.letters.size() == letter_count, "[왕실 서신] 신뢰·신원·서신이 남는다 (신뢰 %d/%d, 서신 %d/%d)" % [letters.trust, trust, letters.letters.size(), letter_count])
	_check(not letters.in_transit().is_empty(), "[왕실 서신] 가던 전령도 이어진다")
	house = get_nodes_in_group("houses_3d").filter(func(h): return h.global_position.distance_to(spot) < 0.1).front()
	_check(house != null and SiegeTarget3D.is_destroyed(house), "무너진 집이 무너진 채 돌아온다")
	res.add("wood", 100)
	res.add("stone", 100)
	_check(SiegeTarget3D.repair(house), "집을 고친다")
	_check(absf(house.scale.y - tall) < 0.01, "[납작한 집] 불러온 뒤 고치면 원래 높이 (%.3f, 원래 %.3f)" % [house.scale.y, tall])
	old_house = get_nodes_in_group("houses_3d").filter(func(h): return h.global_position.distance_to(old_spot) < 0.1).front()
	_check(SiegeTarget3D.repair(old_house) and absf(old_house.scale.y - old_tall) < 0.01, "[납작한 집] 처음부터 있던 집도 원래 높이 (%.3f, 원래 %.3f)" % [old_house.scale.y, old_tall])
	time.advance(time.get_phase_duration() + 0.1)
	await process_frame
	_check(not _lights(house).is_empty() and _lights(house).all(func(l): return l.visible), "[창문 불빛] 고친 집은 다시 켜진다")
	_check(_glowing(house) == panes, "[창문 불빛] 고친 집은 창문 그림도 돌아온다 (%d, 원래 %d)" % [_glowing(house), panes])

	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveGame3D.slot_path(SLOT)))
	print("BUGFIX_ASSERTIONS=%d/%d" % [checks - failures, checks])
	print("BUGFIX_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)


## 어둠 속에서도 스스로 빛나는 면(창문, 등불 번짐)의 수
func _glowing(node: Node) -> int:
	var n := 0
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		# 새 도시 모델(2027-01-02)은 창문도 한 재질 안에 있다. 어두운 재질이면 꺼진 것이다.
		if mi.material_override == CityArt3D.material("surface"):
			n += 1
			continue
		for s in mi.mesh.get_surface_count():
			var mat: Material = mi.get_active_material(s)
			if mat is BaseMaterial3D and mat.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
				n += 1
			elif mat is ShaderMaterial and mat == preload("res://shaders/lantern_spill.tres"):
				n += 1
	return n
