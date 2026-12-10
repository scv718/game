extends SceneTree

## 2026-12-11 사용자: 아침에도 적이 남아 있으면 유닛 지휘가 막히지 않아야 하고, 적이 모두 죽으면 아군이 퇴근한다.
## - 적 없는 낮: 지휘 꺼짐(낮 관리 UI 그대로).
## - 적을 남긴 채 아침: 선택 유지, 선택 지휘·지점 집결·공격 모드·정예 패널이 밤처럼 동작, 부대 편성은 잠김.
## - 지휘한 채 마지막 적 처치: 용병·부대 퇴근, 지휘 꺼짐, 편성 다시 가능.

var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, label: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + label)
	if not ok:
		failures += 1


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _deployed() -> Array:
	return get_nodes_in_group("mercenaries_3d").filter(func(m): return is_instance_valid(m) and not m.is_queued_for_deletion())


func _run() -> void:
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _frames(30)
	var spawner := main.find_child("FirstEncounterSpawner3D", true, false)
	var roster := get_first_node_in_group("mercenary_roster_3d")
	var squads := get_first_node_in_group("squad_roster_3d")
	var cmd := get_first_node_in_group("unit_command_3d")
	var hud := get_first_node_in_group("command_hud_3d")
	spawner.force_wave_scaling = true
	var elite := MercenaryData.new("linger_elite", "정예 검사")
	elite.set_defense_zone(MercenaryData.DefenseZone.WEST)
	root.get_node("MercenaryRoster").add_mercenary(elite)
	await _frames(2)
	# 적 없는 첫 낮: 지휘는 꺼져 있다.
	_check(time.get_phase() == time.Phase.DAY and not UnitCommand3D.battle_on(self), "quiet day: no battle command")
	_check(not cmd.active() and not roster.begin_move_order(roster.get_alive().map(func(m): return m.id)), "quiet day: unit command and move order off")
	# 밤: 출전 후 적을 남긴 채 아침을 맞는다.
	time.advance(time.get_phase_duration() + 0.1)
	await _frames(5)
	_check(UnitCommand3D.battle_on(self), "night: battle command on")
	cmd.select(cmd.units())
	var picked: int = cmd.alive_selected().size()
	time.advance(time.get_phase_duration() + 0.1)
	await _frames(5)
	_check(time.get_phase() == time.Phase.DAY and spawner.has_lingering(), "dawn with %d enemies left" % spawner.lingering_count())
	_check(UnitCommand3D.battle_on(self) and cmd.active(), "lingering dawn: unit command stays active")
	_check(picked > 0 and cmd.alive_selected().size() == picked, "lingering dawn: selection kept (%d / %d)" % [cmd.alive_selected().size(), picked])
	_check(hud.elites_visible(), "lingering dawn: elite command panel stays visible")
	# 선택 지휘: 지점으로 보내면 실제 목적지가 바뀐다.
	var point := Vector3(3.0, 0.0, 4.0)
	cmd.order_move(point)
	var moved: Array = cmd.alive_selected().filter(func(u): return Vector2(u.defense_point.x, u.defense_point.z).distance_to(Vector2(point.x, point.z)) < 12.0)
	_check(moved.size() == picked, "lingering dawn: move order reaches selected units (%d / %d)" % [moved.size(), picked])
	# 정예 지점 집결·공격 모드.
	var elite_ids: Array = roster.get_alive().map(func(m): return m.id).filter(func(id): return roster.get_actor(id) != null)
	_check(roster.begin_move_order(elite_ids) and roster.is_move_order_active(), "lingering dawn: rally order opens")
	roster.cancel_move_order()
	_check(roster.toggle_focus_mode() and roster.is_focus_mode_active(), "lingering dawn: attack mode opens")
	roster.toggle_focus_mode()
	# 부대 편성은 싸움이 끝날 때까지 잠긴다.
	var squad_id: String = str(squads.squads[0].id) if not squads.squads.is_empty() else ""
	var any_elite: String = str(roster.get_alive()[0].id) if not roster.get_alive().is_empty() else ""
	_check(squads.assign_block_reason(squad_id, any_elite) == "남은 적을 물리친 뒤 바꿀 수 있습니다", "lingering dawn: squad edits locked while deployed")
	var squad_count: int = squads.squads.size()
	# 마지막 적까지 처치 → 퇴근.
	cmd.order_attack(spawner.get_enemies().filter(func(e): return is_instance_valid(e) and e.alive and e.is_in_group("enemies_3d"))[0])
	await _frames(10)
	_check(cmd.active() and not _deployed().is_empty(), "still commanding while enemies remain")
	for e in spawner.get_enemies():
		if is_instance_valid(e) and e.alive and e.is_in_group("enemies_3d"):
			e.take_damage(99999)
	await _frames(5)
	_check(not spawner.has_lingering() and not UnitCommand3D.battle_on(self), "last enemy down: battle over")
	_check(_deployed().is_empty(), "last enemy down: mercenaries and squads go home (%d left)" % _deployed().size())
	_check(not cmd.active() and cmd.alive_selected().is_empty(), "last enemy down: unit command off")
	_check(not roster.begin_move_order(elite_ids), "last enemy down: rally order closed")
	_check(squads.squads.size() >= squad_count and squads.assign_block_reason(squad_id, any_elite) != "남은 적을 물리친 뒤 바꿀 수 있습니다", "last enemy down: squads mustered and editable again")
	# 다음 밤 출전은 정상.
	time.advance(time.get_phase_duration() + 0.1)
	await _frames(5)
	_check(not _deployed().is_empty() and cmd.active(), "next night deploys and commands normally (%d)" % _deployed().size())
	print("LINGERING_COMMAND failures=%d" % failures)
	quit(1 if failures > 0 else 0)
