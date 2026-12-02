extends SceneTree

## 2026-11-24 사용자: "하룻밤 지나도 적이 남아 있으면 계속 있어야 한다, 그 상태로 밤 되면 몬스터도 쌓이는 거고".
## - 아침이 와도 맵 위 적은 남고, 용병·성문도 그대로(성문 닫힘, 용병 출전 상태).
## - 낮에 마지막 적이 죽으면 성문이 열리고 용병이 돌아간다.
## - 포탈 안에서 기다리던 고비는 다음 밤 첫머리에 함께 나온다(적이 쌓인다).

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


func _alive(spawner: Node) -> Array:
	return spawner.get_enemies().filter(func(e): return is_instance_valid(e) and e.alive)


func _run() -> void:
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _frames(30)
	var spawner := main.find_child("FirstEncounterSpawner3D", true, false)
	var roster := get_first_node_in_group("mercenary_roster_3d")
	spawner.force_wave_scaling = true
	# 밤 1: 첫 고비만 나오고 2·3 고비는 포탈 안에서 기다리는 채로 아침을 맞는다.
	time.advance(time.get_phase_duration() + 0.1)
	await _frames(5)
	var on_map: int = spawner.lingering_count()
	var waiting: int = int(spawner.surge_status().waiting)
	_check(on_map > 0 and waiting > 0, "night 1: first surge out (%d), later surges waiting (%d)" % [on_map, waiting])
	var mercs_night: int = get_nodes_in_group("mercenaries_3d").size()
	time.advance(time.get_phase_duration() + 0.1)   # 아침
	await _frames(5)
	_check(time.get_phase() != time.Phase.NIGHT, "it is day")
	_check(spawner.lingering_count() == on_map, "enemies on the map stay after dawn (%d)" % spawner.lingering_count())
	_check(spawner.has_lingering(), "spawner reports lingering enemies")
	_check(get_nodes_in_group("mercenaries_3d").size() == mercs_night and mercs_night > 0, "mercenaries stay deployed while enemies remain (%d)" % get_nodes_in_group("mercenaries_3d").size())
	var closed: int = get_nodes_in_group("gates_3d").filter(func(g): return g.has_method("is_closed") and g.is_closed()).size()
	_check(closed > 0, "town gates stay closed while enemies remain (%d closed)" % closed)
	_check(spawner._carry_hold.size() == waiting, "waiting surges carried to next night (%d)" % spawner._carry_hold.size())
	# 낮에 남은 적을 모두 쓰러뜨린다.
	for e in _alive(spawner):
		if e.is_in_group("enemies_3d"):
			e.take_damage(99999)
	await _frames(5)
	_check(not spawner.has_lingering(), "no lingering enemies after the day fight")
	_check(get_nodes_in_group("mercenaries_3d").filter(func(m): return is_instance_valid(m) and not m.is_queued_for_deletion()).size() == 0, "mercenaries go home once the last enemy dies")
	var still_closed: int = spawner._closed_gates.filter(func(g): return is_instance_valid(g) and g.is_closed()).size()
	_check(still_closed == 0, "gates closed for the raid reopen after the day fight")
	# 밤 2: 지난밤 포탈에 남은 적이 이번 밤 첫머리에 함께 나온다.
	time.advance(time.get_phase_duration() + 0.1)
	await _frames(5)
	var night2: int = spawner.lingering_count()
	_check(night2 >= waiting, "night 2 starts with last night's waiting enemies out too (%d >= %d)" % [night2, waiting])
	_check(spawner._carry_hold.is_empty(), "carry list emptied")
	# 이번엔 적이 남은 채 아침 → 다음 밤에 새 습격이 겹쳐 쌓인다.
	time.advance(time.get_phase_duration() + 0.1)
	await _frames(5)
	var left_day2: int = spawner.lingering_count()
	time.advance(time.get_phase_duration() + 0.1)
	await _frames(5)
	_check(spawner.lingering_count() >= left_day2 and left_day2 > 0, "enemies pile up into the next night (%d left, now %d)" % [left_day2, spawner.lingering_count()])
	print("LINGERING_ENEMIES failures=%d" % failures)
	quit(1 if failures > 0 else 0)
