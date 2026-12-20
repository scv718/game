extends SceneTree

## 2026-11-21 사용자: "아군이 근처에 적이 있어도 공격을 잘 안 한다".
## 우클릭 이동·작전판 지점 이동으로 '지킴(징집)' 상태가 된 근접 유닛은 3.25 안에 붙은 적만 쳐서 대형 뒷줄은 구경만 했다.
## 이제 자리 둘레(DRAFT_ENGAGE) 안의 적에게 나가 싸우고, 적이 없으면 자리로 돌아온다. 이동 중에는 싸우지 않는다.

var checks := 0
var failures := 0
var world: Node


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


func _merc(id: String, cls: int, pos: Vector3) -> MercenaryActor3D:
	var a: MercenaryActor3D = load("res://scenes/mercenary_3d.tscn").instantiate()
	a.merc_data = MercenaryData.new(id, id, cls)
	world.add_child(a)
	a.global_position = pos
	a.defense_point = pos
	return a


func _foe(id: String, pos: Vector3) -> EnemyActor3D:
	var f: EnemyActor3D = load("res://scenes/enemy_3d.tscn").instantiate()
	f.setup(id, id, "west")
	f.records_death = false
	world.add_child(f)
	f.global_position = pos
	f.max_hp = 1000
	f.current_hp = 1000
	f.set_physics_process(false)
	return f


func _run() -> void:
	root.get_node("GameTime").set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _frames(30)
	world = get_first_node_in_group("world3d")

	# 지킴 중인 검사 셋이 한 줄로 서 있고, 적이 가운데 앞에 붙었다: 셋 다 싸운다
	var line: Array = []
	for k in 3:
		line.append(_merc("hold_%d" % k, MercenaryData.MercClass.SWORDSMAN, Vector3(-60 + k * 2.6, 0, 140)))
	await _frames(5)
	for u in line:
		u.order_hold()
	var foe := _foe("hold_foe", Vector3(-57.4, 0, 142.6))
	var hits := {}
	for i in 240:
		await physics_frame
		for u in line:
			if u.get_target() == foe and WorldCoords3D.distance_xz(u.global_position, foe.global_position) <= u._attack_range():
				hits[u.name] = true
	_check(hits.size() == 3, "every held swordsman in the line fights the foe at their spot (%d/3)" % hits.size())
	_check(foe.current_hp <= 1000 - 90, "the held line deals real damage (%d)" % (1000 - foe.current_hp))

	# 적이 사라지면 자기 자리로 돌아온다
	foe.queue_free()
	await _frames(180)
	var back := line.all(func(u): return WorldCoords3D.distance_xz(u.global_position, u.defense_point) <= MercenaryActor3D.REACH_DISTANCE)
	_check(back, "with the foe gone they return to their held spots")

	# 멀리 있는 적(자리에서 DRAFT_ENGAGE 밖)은 쫓아가지 않는다
	var far := _foe("hold_far", line[0].defense_point + Vector3(0, 0, MercenaryActor3D.DRAFT_ENGAGE + 6.0))
	await _frames(90)
	_check(line.all(func(u): return WorldCoords3D.distance_xz(u.global_position, u.defense_point) <= MercenaryActor3D.REACH_DISTANCE), "a foe beyond the engage ring does not pull the line out")
	far.queue_free()

	# 이동 명령 중에는 싸우지 않고 먼저 자리로 간다
	var runner := _merc("runner", MercenaryData.MercClass.SWORDSMAN, Vector3(-60, 0, 170))
	await _frames(3)
	var dest := Vector3(-40, 0, 170)
	runner.order_move(dest)
	var passer := _foe("passer", Vector3(-55, 0, 171.5))
	await _frames(40)
	_check(passer.current_hp == 1000 and WorldCoords3D.distance_xz(runner.global_position, Vector3(-60, 0, 170)) > 3.0, "a moving unit keeps walking past foes on the way")
	passer.queue_free()
	await _frames(240)
	_check(WorldCoords3D.distance_xz(runner.global_position, dest) <= 1.6, "and arrives at its ordered spot")
	# 2026-11-21 스크린샷: 부대 전원이 같은 집결 지점을 받아 한 점에 뭉치고, 원거리 적에게 맞기만 했다.
	var post := Vector3(-40, 0, 152)
	var squad: Array = []
	for k in 6:
		squad.append(_merc("sq_%d" % k, MercenaryData.MercClass.SWORDSMAN, post + Vector3(-14 + 0.3 * k, 0, 0.3 * k)))
	await _frames(3)
	for u in squad:
		u.set_defense_zone(MercenaryData.DefenseZone.WEST, post)
	var archer: EnemyActor3D = load("res://scenes/enemy_3d.tscn").instantiate()
	archer.setup("sq_archer", "고블린 궁수", "west")
	archer.records_death = false
	world.add_child(archer)
	archer.global_position = post + Vector3(6.5, 0, 0)
	MonsterRoles3D.apply(archer, MonsterRoles3D.Role.RANGED)
	archer.max_hp = 2000
	archer.current_hp = 2000
	var fighting := {}
	for i in 600:
		await physics_frame
		for u in squad:
			if u.alive and u.get_target() == archer:
				fighting[u.name] = true
	var idle_returning: Array = squad.filter(func(u): return u.alive and u.state == MercenaryActor3D.MercState.RETURN_TO_DEFENSE_ZONE)
	_check(fighting.size() >= 5, "a squad sent to one rally point all turn on a ranged foe nearby (%d/6)" % fighting.size())
	_check(idle_returning.is_empty(), "nobody is left stuck 'returning' to an occupied spot (%d)" % idle_returning.size())
	_check(archer.current_hp < 2000 - 150, "the ranged foe takes real damage (%d)" % (2000 - archer.current_hp))
	var swinging: Array = squad.filter(func(u): return u.alive and u.state == MercenaryActor3D.MercState.ATTACK)
	_check(swinging.size() >= 4, "most of the squad is actually swinging, not circling (%d/6)" % swinging.size())
	archer.queue_free()
	for u in squad:
		u.queue_free()
	await _frames(2)

	# 2026-12-20: 같은 쪽에서 달려간 근접 넷은 한 점에 겹치지 않고 적을 에워싸며, 모두 때릴 수 있는 자리에 선다
	var ring_foe := _foe("ring_foe", Vector3(-40, 0, 152))
	var ring: Array = []
	for k in 4:
		ring.append(_merc("ring_%d" % k, MercenaryData.MercClass.SWORDSMAN, Vector3(-52, 0, 148 + k * 2.6)))
	for i in 150:
		await physics_frame
	var widest := 0.0
	for u in ring:
		for v in ring:
			var du: Vector3 = u.global_position - ring_foe.global_position
			var dv: Vector3 = v.global_position - ring_foe.global_position
			widest = maxf(widest, rad_to_deg(Vector2(du.x, du.z).angle_to(Vector2(dv.x, dv.z))))
	_check(ring.all(func(u): return WorldCoords3D.distance_xz(u.global_position, ring_foe.global_position) <= u._attack_range() + MercenaryActor3D.ATTACK_HOLD_MARGIN), "all four stand where they can strike")
	_check(widest >= 100.0, "they spread around the foe (%.0f degrees)" % widest)
	ring_foe.queue_free()
	for u in ring:
		u.queue_free()
	await _frames(2)

	# 같은 지점으로 보낸 부대원은 이제 둘레에 제 자리를 받는다
	var spots := SquadRoster3D.formation([1, 0, 0, 2, 0, 0, 2])
	var apart := true
	for i in spots.size():
		for j in i:
			apart = apart and spots[i].distance_to(spots[j]) >= UnitSpacing3D.SAME_GAP
	_check(apart, "squad members get distinct spots around a post")
	_check([1, 2, 4, 5].all(func(i): return spots[i].y >= spots[3].y and spots[i].y >= spots[6].y), "spears stand in front of archers")
	print("DRAFTED_ENGAGE_ASSERTIONS=%d/%d" % [checks - failures, checks])
	print("DRAFTED_ENGAGE_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
