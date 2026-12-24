extends SceneTree

var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
	print(("PASS: " if ok else "FAIL: ") + message)

func _run() -> void:
	root.size = Vector2i(1280, 720)
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 45:
		await process_frame
	var roster: Node = get_first_node_in_group("squad_roster_3d")
	var hud: Node = get_first_node_in_group("command_hud_3d")
	var merc := MercenaryData.new("formation_test", "편성 검사")
	root.get_node("MercenaryRoster").add_mercenary(merc)
	var squad: Dictionary = roster.squads[0]
	hud.toggle_squad_window()
	await process_frame
	var yard: Control = hud.squad_window
	_check(yard.visible and yard._stage.room != null and yard._stage.world.world_3d != root.world_3d, "formation window opens on the 3D training yard")
	var standing := 0
	for q in roster.squads:
		standing += int(q.soldiers)
	for i in 90:
		if yard._waiting.is_empty():
			break
		await process_frame
	_check(standing > 0 and yard._people.size() == standing, "every squad soldier stands in the yard (%d/%d)" % [yard._people.size(), standing])
	_check(yard.list.get_children().all(func(c): return Rect2(Vector2.ZERO, yard.size).grow(1).encloses(c.get_rect())), "every squad place and plate fits on screen")
	hud.toggle_squad_window()
	_check(yard._stage.room == null and yard._people.is_empty(), "closing the window frees the yard")
	hud.toggle_squad_window()
	await process_frame
	_check(hud.squad_window.find_child("EliteRoster", true, false).text.contains("편성 검사"), "unassigned elite is listed separately")
	var card: Node = hud.squad_window.find_child("SquadCard_" + str(squad.id), true, false)
	_check(not card.find_children("*", "Button", true, false).any(func(b): return b.text in ["북", "동", "남", "서"]), "squad cards have no directional defense buttons")
	hud._refresh_cards()
	hud._select_slot(0)
	_check(not hud.context.find_children("*", "Button", true, false).any(func(b): return b.text in ["북", "동", "남", "서"]), "mercenary window has no directional defense buttons")
	var inn: Node = get_first_node_in_group("inn_roster_ui")
	inn._refresh_mercenaries()
	_check(not inn._mercenary_list.find_children("*", "Button", true, false).any(func(b): return b.text in ["북", "동", "남", "서"]), "inn mercenary list has no directional defense buttons")
	var tactical: Node = get_first_node_in_group("tactical_command_ui_3d")
	_check(not tactical.get_node("TacticalPanel/DefenseZoneHint").visible and not tactical.get_node("%DefenseZoneRow").visible, "old tactical direction selector is hidden")
	var pick: OptionButton = card.find_child("LeaderPick", true, false)
	var index := -1
	for i in pick.item_count:
		if pick.get_item_metadata(i) == merc.id:
			index = i
	_check(index > 0, "daytime leader picker includes the mercenary")
	if index > 0:
		pick.select(index)
		pick.item_selected.emit(index)
	await process_frame
	_check(roster.get_squad(squad.id).elite_id == merc.id and roster.role_of(merc.id) == "leader", "selecting a leader updates the actual squad")
	await process_frame
	await process_frame
	_check(yard._people.keys().any(func(key): return key.begins_with("0/-1/")), "the new leader joins his squad in the yard")
	card = hud.squad_window.find_child("SquadCard_" + str(squad.id), true, false)
	pick = card.find_child("LeaderPick", true, false)
	pick.select(0)
	pick.item_selected.emit(0)
	await process_frame
	_check(roster.get_squad(squad.id).elite_id == "" and roster.role_of(merc.id) == "elite", "clearing the leader restores the mercenary to elites")
	time.advance(time.get_phase_duration() + 0.1)
	for i in 10:
		await process_frame
	hud._refresh_squads()
	_check(hud.squad_window.find_child("LeaderPick", true, false) == null and hud.squad_window.find_child("SquadPhaseHint", true, false).text.contains("낮"), "night explains that leader changes are daytime only")
	# HUD 부대 줄(2026-12-03): 정예 카드와 따로, 부대장 없는 부대도 눌러서 지휘 선택. 방향 대신 진지 이름.
	hud._refresh_cards()
	var squad_button: Button = hud.squad_row.find_child("SquadButton_" + str(squad.id), true, false)
	_check(squad_button != null and squad_button.tooltip_text.contains(DefensePosts3D.name_of(DefensePosts3D.post_of_squad(roster.get_squad(squad.id)))), "HUD squad row shows the squad with its post (%s)" % (squad_button.tooltip_text if squad_button != null else "none"))
	_check(not hud.squad_row.find_children("*", "Button", true, false).any(func(b): return b.text in ["북", "동", "남", "서"]), "HUD squad row has no directional buttons")
	_check(hud.cards.all(func(c): return not hud.squad_row.is_ancestor_of(c.button)), "squad row is separate from elite cards")
	if squad_button != null:
		squad_button.pressed.emit()
		await process_frame
	var picked: Array = hud.unit_command.alive_selected()
	var members: Array = roster.get_actors(squad.id).filter(func(a): return a.alive)
	_check(not members.is_empty() and picked.size() == members.size() and picked.all(func(a): return a in members), "leaderless squad button selects that squad at night (%d/%d)" % [picked.size(), members.size()])
	print("SQUAD_FORMATION_ASSERTIONS=%d/%d" % [checks - failures, checks])
	print("SQUAD_FORMATION_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
