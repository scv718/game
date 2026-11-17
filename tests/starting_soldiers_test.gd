extends SceneTree

## 새 게임 기본 병사 2명: 실제 고용 경로(autoload roster → 3D roster)로 들어가고, 밤에 서쪽에 출전하며, 반복 지급되지 않는다.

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
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 20:
		await process_frame
	var source := root.get_node("MercenaryRoster")
	var roster := main.get_node("MercenaryRoster3D")
	var sync := main.get_node("MercenaryHireSync3D")
	_check(source.get_mercenaries().is_empty(), "test runs start without automatic soldiers")
	_check(sync.grant_starting_soldiers() == 2, "new game grants two starting soldiers")
	_check(roster.get_mercenaries().size() == 2, "soldiers reach the 3D roster")
	_check(sync.grant_starting_soldiers() == 0, "starting soldiers are granted only once")
	# 2026-11-15: 시작 용병은 무작위 직업·외형. 외형은 그 직업의 외형 목록 안에서 뽑힌다.
	_check(source.get_mercenaries().all(func(m): return MercSprite3D.look_for(m.id) in MercCandidates.CLASS_LOOKS.get(m.merc_class, MercSprite3D.LOOKS) and (m.is_ranged() or not (MercSprite3D.look_for(m.id) in MercCandidates.CLASS_LOOKS[MercenaryData.MercClass.ARCHER] or MercSprite3D.look_for(m.id) in MercCandidates.CLASS_LOOKS[MercenaryData.MercClass.MAGE]))), "starting soldiers get a look that matches their random class")
	_check(source.get_mercenaries()[0].display_name != source.get_mercenaries()[1].display_name, "starting soldiers have different names")
	_check(roster.get_mercenaries().all(func(m): return m.defense_zone == MercenaryData.DefenseZone.WEST), "soldiers guard the west")
	time.advance(time.get_phase_duration() + .1)
	for i in 5:
		await process_frame
	var actors := get_nodes_in_group("mercenaries_3d")
	_check(actors.size() == 2, "both soldiers deploy at night (%d)" % actors.size())
	print("STARTING_SOLDIERS_ASSERTIONS=%d/%d" % [checks - failures, checks])
	print("STARTING_SOLDIERS_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
