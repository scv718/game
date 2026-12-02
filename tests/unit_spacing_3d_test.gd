extends SceneTree

## 2026-11-19 유닛 간격: 한 자리에 겹쳐 놓은 용병·적이 서로 밀려나 떨어진다. 다른 편끼리는 근접 사거리 안에 남는다.

var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
	print(("PASS: " if condition else "FAIL: ") + message)


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _min_gap(list: Array) -> float:
	var best := INF
	for i in list.size():
		for j in range(i + 1, list.size()):
			best = minf(best, WorldCoords3D.distance_xz(list[i].global_position, list[j].global_position))
	return best


func _run() -> void:
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _frames(30)
	var spacing: UnitSpacing3D = get_first_node_in_group(UnitSpacing3D.GROUP)
	_check(spacing != null, "the scene has a unit spacing service")
	var world := get_first_node_in_group("world3d")
	var spot := FortressLayout3D.spread3(Vector3(-60, 0, 120))
	var mercs: Array = []
	for k in 6:
		var m := MercenaryData.new("space_%d" % k, "간격 %d" % k, MercenaryData.MercClass.SWORDSMAN)
		var a: MercenaryActor3D = load("res://scenes/mercenary_3d.tscn").instantiate()
		a.merc_data = m
		world.add_child(a)
		a.global_position = spot + Vector3(0.05 * k, 0, 0)
		a.set_physics_process(false)
		mercs.append(a)
	_check(_min_gap(mercs) < 0.5, "six allies start stacked on one spot")
	await _frames(90)
	var gap := _min_gap(mercs)
	_check(gap >= UnitSpacing3D.SAME_GAP * 0.85, "allies spread apart (closest %.2f)" % gap)
	var foe: EnemyActor3D = load("res://scenes/enemy_3d.tscn").instantiate()
	foe.setup("space_foe", "허수아비", "west")
	foe.records_death = false
	world.add_child(foe)
	foe.global_position = mercs[0].global_position + Vector3(0.1, 0, 0)
	foe.set_physics_process(false)
	await _frames(60)
	var fd := WorldCoords3D.distance_xz(foe.global_position, mercs[0].global_position)
	_check(fd >= UnitSpacing3D.FOE_GAP * 0.85 and fd <= MercenaryActor3D.ATTACK_RANGE, "a foe is pushed off but stays in melee reach (%.2f)" % fd)
	print("UNIT_SPACING_ASSERTIONS=%d/%d" % [checks - failures, checks])
	print("UNIT_SPACING_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
