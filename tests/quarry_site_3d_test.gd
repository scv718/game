extends SceneTree

## 채석장 = 누르는 시설(2026-11-13): 광산을 짓지 않고 채석장 창에서 광부 고용·해고·업그레이드를 한다.

const SITE := preload("res://scripts/medieval_quarry_site_3d.gd")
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
	root.get_node("GameTime").set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 150:   # 길찾기 지도가 다 구워질 때까지 기다린다
		await process_frame
	var res := root.get_node("VillageResources")
	var roster := root.get_node("WorkerRoster")
	var q: Quarry3D = get_first_node_in_group("site_quarry_3d")
	_check(q != null, "the map quarry has a built-in workplace")
	_check(main.find_child("TownOreDeposit", true, false) == null, "the second ore deposit near town is gone")
	_check(q.get_deposit() != null and q.get_deposit().is_occupied(), "workplace is bound to the quarry deposit")
	var artwork := q.get_parent().get_node("MedievalQuarrySite")
	_check(artwork.find_child("PaintedCliff", true, false) != null and artwork.find_child("ShedVisual", true, false) != null,
		"the authored cliff and workshop are loaded by the main map")
	_check(artwork.find_child("WestEmptyCart", true, false) != null and artwork.find_child("YardLoadedCart", true, false) != null,
		"the revised quarry yard carts are loaded")
	var bank_guide := artwork.find_child("FlatBankCollisionMain", true, false) as MeshInstance3D
	_check(bank_guide != null and not bank_guide.visible and artwork.has_node("QuarryObstacles/FlatBankCollisionMain"),
		"the cliff collision guide blocks movement without rendering")
	_check(not q.is_in_group("buildings_3d"), "workplace is not a siege target or a built building")
	var placement := main.get_node("BuildingPlacement3D")
	_check(not placement.get_building_catalog().any(func(e): return e.asset_name == "quarry"), "mine is no longer in the build catalog")
	# 클릭: 채석장 한가운데 화면 좌표를 눌러 선택되는지
	var hud := get_first_node_in_group("command_hud_3d")
	var selection := get_first_node_in_group("world_selection_3d")
	var cam := get_first_node_in_group("camera_controller_3d")
	cam.focus_area(q.global_position, Vector2(110, 62))
	for i in 30:
		await process_frame
	var screen: Vector2 = cam.get_camera().unproject_position(q.global_position + Vector3(8, 0, 6))
	var picked: Variant = selection.select_at_screen_position(screen)
	for i in 3:
		await process_frame
	_check(picked != null and hud.selected_building == q, "clicking the quarry selects it")
	_check(hud.context_panel.visible and hud.context_title.text == "채석장", "the quarry window opens")
	_check(hud.context.find_child("WorkSiteCapacity", true, false).text == "0 / 2명", "the selection panel shows occupied quarry slots")
	_check(hud.context.find_child("WorkSiteProduction", true, false).text == "배치 대기", "the empty quarry shows that it is waiting for workers")
	# 고용
	_check(SITE.miners_of(q).is_empty() and q.get_slot_capacity() == 2, "starts at level 1 with 0 of 2 miners")
	res.spend("gold", res.get_amount("gold"))
	_check(SITE.hire_block_reason(q) != "" and not SITE.hire(q), "cannot hire without gold")
	hud._refresh()
	_check(hud.context.find_child("WorkSiteHire", true, false).disabled, "the hire action is disabled without gold")
	res.add("gold", 100)
	var gold: int = res.get_amount("gold")
	hud._refresh()
	hud.context.find_child("WorkSiteHire", true, false).pressed.emit()
	_check(SITE.miners_of(q).size() == 1 and res.get_amount("gold") == gold - 20, "the panel hires a miner for 20 gold")
	var waiting := WorkerData.new("quarry_test_waiting", "대기 광부", WorkerData.Job.MINER)
	_check(roster.add_worker(waiting), "add a waiting resident")
	hud._refresh()
	var picker: OptionButton = hud.context.find_child("WorkSiteCandidates", true, false)
	_check(picker != null and picker.get_selected_metadata() == waiting.id, "the panel offers the waiting resident")
	if picker != null:
		hud.context.find_child("WorkSiteAssign", true, false).pressed.emit()
	_check(waiting.get_workplace() == q and SITE.miners_of(q).size() == 2 and res.get_amount("gold") == gold - 20, "assigning an existing resident fills the slot without a hiring fee")
	var release: Button = hud.context.find_child("WorkSiteRelease_" + waiting.id, true, false)
	if release != null:
		release.pressed.emit()
	_check(not waiting.is_assigned() and roster.get_worker(waiting.id) == waiting, "releasing a worker sends them to the waiting roster")
	var reassign: Button = hud.context.find_child("WorkSiteAssign", true, false)
	if reassign != null:
		reassign.pressed.emit()
	_check(waiting.get_workplace() == q, "the site can take a worker again after release")
	_check(not SITE.hire(q) and SITE.hire_block_reason(q).begins_with("자리가 없음"), "third miner is refused at level 1")
	_check(not hud.context.find_child("WorkSiteHire", true, false).visible, "a full quarry hides the hiring action")
	_check(roster.get_actor_count() >= 2 and get_nodes_in_group("miners_3d").size() >= 2, "hired miners appear in the world")
	# 업그레이드
	res.spend("wood", res.get_amount("wood"))
	_check(not SITE.upgrade(q), "cannot upgrade without materials")
	res.add("wood", 30)
	res.add("stone", 20)
	hud._refresh()
	hud.context.find_child("WorkSiteUpgrade", true, false).pressed.emit()
	_check(SITE.level_of(q) == 2 and q.get_slot_capacity() == 4, "the selection panel upgrades the quarry and raises miner slots to 4")
	# 광부가 실제로 걸어 들어가 돌을 캐는지
	var stone: int = res.get_amount("stone")
	for i in 900:
		await physics_frame
		if res.get_amount("stone") > stone:
			break
	_check(res.get_amount("stone") > stone, "miners walk in and produce stone")
	hud._refresh()
	_check(hud.context.find_child("WorkSiteProduction", true, false).text.ends_with("작업 중"), "the panel reflects actual quarry production")
	# 해고
	var first: WorkerData = SITE.miners_of(q)[0]
	_check(SITE.dismiss(q, first) and SITE.miners_of(q).size() == 1, "dismissing removes a miner")
	# 저장·불러오기
	var save := root.get_node_or_null("SaveGame3D")
	if save == null:
		save = get_first_node_in_group("save_game_3d")
	if save != null:
		_check(save.save_slot("quarry_site_test"), "game saves")
		SITE.set_level(q, 1)
		SITE.dismiss(q, SITE.miners_of(q)[0])
		_check(save.load_slot_now("quarry_site_test"), "game loads")
		for i in 20:
			await process_frame
		q = get_first_node_in_group("site_quarry_3d")
		_check(SITE.level_of(q) == 2 and SITE.miners_of(q).size() == 1, "quarry level and miner come back after loading")
	else:
		_check(false, "save node found")
	print("QUARRY_SITE_ASSERTIONS=%d/%d" % [checks - failures, checks])
	print("QUARRY_SITE_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
