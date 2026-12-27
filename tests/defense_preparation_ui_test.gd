extends SceneTree

var checks := 0
var failures := 0
var hud: Node
var squads: Node


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
	print(("PASS: " if ok else "FAIL: ") + message)


func _text(panel: Node) -> String:
	return "\n".join(panel.find_children("*", "Label", true, false).map(func(l): return l.text))


func _pick() -> OptionButton:
	return hud.squad_list.find_child("LeaderPick", true, false)


func _index(pick: OptionButton, id: String) -> int:
	for i in pick.item_count:
		if pick.get_item_metadata(i) == id:
			return i
	return -1


func _run() -> void:
	root.size = Vector2i(1280, 720)
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 40:
		await process_frame
	hud = get_first_node_in_group("command_hud_3d")
	squads = get_first_node_in_group("squad_roster_3d")
	var live := get_first_node_in_group("mercenary_roster_3d")
	var roster := root.get_node("MercenaryRoster")
	root.get_node("InnCapacity")._level = 3
	for i in 11:
		var look := "iron_vanguard"
		if i == 9:
			look = "greatstaff_mage"
		elif i == 10:
			look = "crossbow_ranger"
		var m := MercenaryData.new("prep_%d" % i, "용병%02d" % i, MercCandidates.class_of_look(look))
		m.set_meta("grade", "rare")
		m.set_defense_zone(MercenaryData.DefenseZone.WEST)
		MercSprite3D.assign_look(m.id, look)
		roster.add_mercenary(m)
	squads.muster()
	hud.toggle_squad_window()
	await process_frame
	_check(hud.squad_window.position.y >= 0 and hud.squad_window.get_rect().end.y <= root.size.y, "formation fits the first 720p frame")
	var side := _text(hud.squad_side)
	_check(roster.get_count() == 11 and hud.squad_summary.text.contains("정예 5/5 · 부대장 5/5 · 대기 1명"), "eleven hires fill five elite slots, five commands and one reserve")
	_check(side.contains("용병10") and side.contains("정예와 부대장 자리가 찼습니다") and side.count("지상 출전 · 서문") == 5, "reserve has a reason and ground elites have posts")
	var picks: Array[Node] = hud.squad_list.find_children("LeaderPick", "OptionButton", true, false)
	_check(picks.size() == 5, "all five squads have their own leader selector")
	for i in mini(picks.size(), squads.squads.size()):
		var picker := picks[i] as OptionButton
		var squad: Dictionary = squads.squads[i]
		var leader: String = squads.leader_name(squad)
		_check(picker.is_visible_in_tree() and picker.get_selected_metadata() == squad.elite_id and not leader.is_empty() and picker.text.begins_with(leader), "squad %d shows its actual leader in the selector" % (i + 1))
	_check(not _text(hud.squad_list).contains("· 부대장 용병"), "the same leader is not repeated on the plate")
	time._phase = time.Phase.NIGHT
	_check(live.spawn_night_actors() == 10 and live.get_actor("prep_10") == null, "ten ground actors, reserve absent")
	live.despawn_night_actors()
	time._phase = time.Phase.DAY
	var first: Dictionary = squads.squads[0]
	var old := str(first.elite_id)
	var idx := _index(_pick(), "prep_10")
	_check(idx > 0, "reserve is selectable")
	if idx > 0:
		_pick().item_selected.emit(idx)
		_check(first.elite_id == "prep_10" and squads.role_of(old) == "bench" and _text(hud.squad_side).contains(roster.get_mercenary(old).display_name), "leader swap refreshes reserve")
		_pick().item_selected.emit(_index(_pick(), old))
	var tower: WatchTower3D = WatchTower3D.towers(self)[0]
	var other: WatchTower3D = WatchTower3D.towers(self)[1]
	hud.selected_id = ""
	hud.selected_building = tower
	hud._refresh()
	_check(_text(hud.context).contains("부대에서 일반병 1명을 옮깁니다"), "full training allocation explains transfer")
	first.soldiers -= 1
	hud._refresh()
	_check(_text(hud.context).contains("일반병 1명을 감시탑에 배치합니다"), "vacancy does not promise a transfer")
	squads.muster()
	tower.add_soldier()
	hud._refresh()
	_check(hud.squad_label.text == "10 / 10" and hud.squad_cards.soldiers.text == hud.squad_label.text, "pending transfer never double-counts the soldier")
	squads._process(1.0)
	hud._refresh()
	_check(hud.squad_label.text == "10 / 10" and hud.squad_label.get_parent().tooltip_text.contains("부대 9명 · 감시탑 1명"), "HUD and formation both include the tower soldier")
	_check(hud.squad_summary.text.contains("훈련장 정원 10명 · 부대 9명 · 감시탑 1명") and _text(hud.context).contains("부대로 돌아갑니다"), "shared slots follow soldier transfer")
	tower.station_elite("prep_10")
	squads._process(1.0)
	hud._refresh()
	_check(hud.squad_summary.text.contains("부대 10명 · 감시탑 0명") and _text(hud.squad_side).count("감시탑 주둔") == 1, "tower archer takes one elite slot and releases the soldier")
	var mage: MercenaryData = roster.get_mercenary("prep_9")
	mage.set_meta("grade", "legendary")
	mage.level = 10
	other.station_elite(mage.id)
	hud.selected_building = other
	hud._refresh()
	var panel := _text(hud.context)
	_check(panel.contains("레전더리") and panel.contains("물탄") and panel.contains("물보라") and panel.contains("물줄기") and not panel.contains("소용돌이"), "saved grade does not override Arin's kit")
	var header: Node = hud.context_title
	hud._refresh()
	_check(hud.context_title == header, "unchanged tower keeps its controls")
	_check(_text(hud.squad_list).contains("부대장 용병09 · 감시탑 주둔 · 지상 전술 중지") and squads.role_of(mage.id) == "leader", "tower leader retains role but cannot use ground tactics")
	SiegeTarget3D.damage(other, 1000)
	hud._refresh()
	_check(_text(hud.context).contains("수리 전 사격 중지") and not _text(hud.context).contains("탑에서 자동 사용") and _text(hud.squad_list).contains("감시탑 파괴"), "both open panels show destruction")
	for resource in ["stone", "wood"]:
		root.get_node("VillageResources").add(resource, 500)
	_check(SiegeTarget3D.repair(other), "repair succeeds")
	hud._refresh()
	_check(_text(hud.context).contains("탑에서 자동 사용") and not _text(hud.squad_list).contains("감시탑 파괴"), "repair refreshes both panels")
	var expedition := root.get_node("DungeonExpedition")
	expedition.party.append({"id": "prep_0", "alive": true})
	expedition.state = expedition.State.LATE
	time._phase = time.Phase.NIGHT
	hud._refresh_squads()
	_check(_text(hud.squad_side).count("귀환 지연") == 1 and live.spawn_night_actors() == 7 and live.get_actor("prep_0") == null and live.get_actor(mage.id) == null and live.get_actor("prep_10") == null, "late return and two garrisons do not duplicate ground actors")
	expedition.party.clear()
	expedition.state = expedition.State.IDLE
	live.spawn_night_actors()
	squads.spawn_night()
	await process_frame
	await process_frame
	var enemy: Node3D = load("res://scenes/enemy_3d.tscn").instantiate()
	enemy.setup("prep_raider", "Raider", "west")
	get_first_node_in_group("world3d").add_child(enemy)
	enemy.global_position = other.top_position() + Vector3(6, 0, 0)
	enemy.set_physics_process(false)
	var spawner := get_first_node_in_group("first_encounter_spawner_3d")
	spawner._enemies.append(enemy)
	enemy.died.connect(spawner._on_enemy_died)
	EnemyGrid3D.invalidate()
	other._physics_process(0.016)
	_check(other.last_skill != "" and panel.contains("탑에서 자동 사용 · " + other.last_skill), "mage casts a listed ability")
	time._phase = time.Phase.DAY
	live._on_phase_changed(time.Phase.DAY, time.get_day_number())
	squads._on_phase_changed(time.Phase.DAY, time.get_day_number())
	tower.unstation_elite()
	tower.add_soldier()
	hud._refresh()
	var pick := _pick()
	_check(spawner.has_lingering() and pick.disabled and hud.squad_summary.text.contains("교전 중인 일반병 10명") and hud.squad_summary.text.contains("부대 9명 · 감시탑 1명"), "ongoing battle separates live troops and next allocation")
	_check(hud.squad_label.text == "10 / 10" and hud.squad_label.get_parent().tooltip_text.contains("교전 종료 후"), "HUD separates live troops from delayed muster")
	pick.item_selected.emit(0)
	_check(first.elite_id == old, "lingering battle blocks clearing")
	idx = _index(pick, "prep_10")
	if idx > 0:
		pick.item_selected.emit(idx)
	_check(idx > 0 and first.elite_id == old, "lingering battle blocks replacement")
	enemy.die()
	await process_frame
	await process_frame
	hud._process(0.25)
	print("AFTER_CLEAR ", hud.squad_summary.text, " disabled=", _pick().disabled, " actors=", squads.soldier_actors().size())
	_check(hud.squad_window.visible and not _pick().disabled and squads.total_soldiers() == 9 and not hud.squad_summary.text.contains("교전"), "last kill restores open controls and musters nine")
	idx = _index(_pick(), "prep_10")
	if idx > 0:
		_pick().item_selected.emit(idx)
	_check(first.elite_id == "prep_10", "leader replacement works after combat")
	_pick().item_selected.emit(0)
	_check(first.elite_id != "prep_10" and squads.role_of("prep_10") == "bench", "clearing works after combat")
	print("DEFENSE_PREP checks=%d failures=%d" % [checks, failures])
	print("DEFENSE_PREP_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
