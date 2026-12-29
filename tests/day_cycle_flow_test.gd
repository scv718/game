extends SceneTree

var passed := 0
var checks := 0


func _initialize() -> void:
	run.call_deferred()


func expect(yes: bool, label: String) -> void:
	checks += 1
	passed += int(yes)
	print("PASS " if yes else "FAIL ", label)


func run() -> void:
	var clock = root.get_node("GameTime")
	clock.set_auto_advance(false)
	var main = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 60:
		await process_frame
	var flow = get_first_node_in_group("day_cycle_flow")
	var raid = get_first_node_in_group("first_encounter_spawner_3d")
	var bank = root.get_node("VillageResources")
	var save = get_first_node_in_group("save_game_3d")
	var trip = root.get_node("DungeonExpedition")
	var wm = root.get_node("WaveManager")
	var history = []
	var waves = []
	var reports = []
	var recursive = []
	wm.wave_triggered.connect(func(a, b): waves.append([a, b]))
	flow.morning_ready.connect(func(r): reports.append(r))
	clock.phase_changed.connect(
		func(p, d):
			history.append([p, d])
			if p == 1:
				recursive.append(flow.request_night(true).ok)
	)
	var view = flow.board.get_node("DayReport")
	clock.set_time_scale(0)
	view.refresh(false, false)
	expect(view.start.disabled and "일시정지" in view.start.tooltip_text, "pause reason in HUD")
	expect(not flow.request_night(true).ok and clock.get_phase() == 0, "pause blocks")
	clock.set_time_scale(2)
	view.refresh(false, true)
	expect(view.start.disabled and "남은 적" in view.start.tooltip_text, "lingering reason in HUD")
	view.refresh(false, false)
	expect(not view.start.disabled, "night button restored")
	view.start.pressed.emit()
	expect(view.visible and paused and history.is_empty(), "confirmation pauses without transition")
	view.close()
	expect(not paused and clock.get_time_scale() == 2, "cancel restores 2x")
	expect(flow.request_night(false).confirm and history.is_empty(), "unprepared warning has no side effects")
	var m = MercenaryData.new("test_day", "검증 궁수", MercenaryData.MercClass.ARCHER)
	root.get_node("MercenaryRoster").add_mercenary(m)
	root.get_node("DungeonManager").create_dungeon("ne_ruins")
	trip.begin_draft("ne_ruins")
	trip.draft_add(m.id)
	expect(trip.depart() == "", "actual departure")
	trip.loot = {"gold": 11}
	expect(not save.save_slot("day_trip"), "no save on expedition")
	var answer = flow.request_night(false)
	expect(answer.confirm and "원정" in answer.message and trip.loot.gold == 11, "expedition warning before night")
	raid.force_wave_scaling = true
	var wood = bank.get_amount("wood")
	var gold = bank.get_amount("gold")
	expect(flow.request_night(true).ok, "confirmed night at 2x")
	expect(
		not flow.request_night(true).ok and recursive == [false] and waves.size() == 1 and history.size() == 1,
		"duplicate/reentrant suppressed"
	)
	expect(
		trip.state == trip.State.LATE and trip.loot.gold == 5 and trip.last_summary.late_lost.gold == 6,
		"one late loot penalty"
	)
	expect(wood == bank.get_amount("wood") and gold == bank.get_amount("gold"), "no synthetic harvest")
	expect(not save.save_slot("day_night"), "no night save")
	clock.set_time_scale(1)
	for i in 20:
		await process_frame
	raid._place_all()
	var freed := EnemyActor3D.new()
	raid._enemies.append(freed)
	freed.free()
	var with_freed: int = raid.get_enemy_count()
	raid._enemies.pop_back()
	expect(with_freed == raid.get_enemy_count() and with_freed > 0, "skip freed enemy before type check")
	var start = flow.day_status()
	print("STATUS ", start)
	expect(start.waiting > 0 and start.enemies > 0, "first surge with reserves")
	for e in raid.get_enemies():
		if e.is_in_group("enemies_3d"):
			e.take_damage(5000)
	for i in 3:
		await process_frame
	var gap = flow.day_status()
	print("GAP ", gap)
	expect(
		gap.enemies == 0 and gap.pending and gap.waiting > 0 and reports.is_empty(),
		"empty field between attacks is pending"
	)
	clock.advance(clock.get_phase_duration())
	for i in 5:
		await process_frame
	print("REPORT ", reports, " treasury ", bank.get_amount("gold"))
	expect(reports.size() == 1 and reports[0].pending and reports[0].lingering == 0, "pending reserves at dawn")
	expect(clock.get_time_scale() == 1 and history == [[1, 1], [0, 2]], "one dawn")
	print("FLOW ", passed, "/", checks)
	quit(int(checks != passed))
