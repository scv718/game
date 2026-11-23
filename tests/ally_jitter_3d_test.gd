extends SceneTree

## 2026-11-23 사용자: "계속 부르르르 떨면서 아군 용병 ai 고장나는데?" (우클릭 이동 고리 옆에서 떨던 용병 스크린샷)
## - 사거리 경계에서 조금씩 움직이는 적을 칠 때 공격 ↔ 추격이 매 프레임 바뀌지 않는다.
## - 같은 지점(또는 이미 누가 서 있는 지점)으로 보낸 아군이 서로 밀며 떨지 않고 멈춰 선다.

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
	a.merc_data.attack_damage = 1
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
	f.max_hp = 100000
	f.current_hp = 100000
	f.set_physics_process(false)
	return f


## frames 동안 units의 이동 방향 뒤집힘 수와 상태 바뀜 수를 센다.
func _watch(units: Array, frames: int, mover: Callable = Callable()) -> Dictionary:
	var flips := 0
	var changes := 0
	var prev_v := {}
	var prev_st := {}
	for i in frames:
		if mover.is_valid():
			mover.call(i)
		await physics_frame
		for u in units:
			var v: Vector3 = u.velocity
			v.y = 0.0
			var pv: Vector3 = prev_v.get(u, Vector3.ZERO)
			if v.length() > 0.5 and pv.length() > 0.5 and v.normalized().dot(pv.normalized()) < -0.3:
				flips += 1
			prev_v[u] = v
			var st := int(u.state) + (100 if u.drafted else 0)
			if prev_st.has(u) and prev_st[u] != st:
				changes += 1
			prev_st[u] = st
	return {"flips": flips, "changes": changes}


func _run() -> void:
	root.get_node("GameTime").set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _frames(30)
	world = get_first_node_in_group("world3d")

	# 1) 사거리 경계에서 앞뒤로 조금씩 움직이는 적: 근접 용병이 공격 ↔ 추격으로 떨지 않는다
	var base := Vector3(-60, 0, 140)
	var sword := _merc("jit_sword", MercenaryData.MercClass.SWORDSMAN, base)
	var foe := _foe("jit_foe", base + Vector3(MercenaryActor3D.ATTACK_RANGE - 0.3, 0, 0))
	await _frames(40)
	var edge := MercenaryActor3D.ATTACK_RANGE
	var shuffle := func(i: int) -> void:
		# 용병 쪽에서 사거리 경계(±0.5)를 오가게 움직인다.
		var d := edge + (0.5 if (i / 6) % 2 == 0 else -0.3)
		var dir: Vector3 = (foe.global_position - sword.global_position)
		dir.y = 0.0
		foe.global_position = sword.global_position + dir.normalized() * d
	var r1: Dictionary = await _watch([sword], 240, shuffle)
	_check(r1.changes <= 4, "a swordsman fighting a foe shuffling at the range edge does not flip attack/chase every few frames (%d changes)" % r1.changes)
	_check(sword.state == MercenaryActor3D.MercState.ATTACK, "and is still attacking")
	# 적이 확실히 멀어지면(여유 폭 밖) 다시 쫓아간다
	var away: Vector3 = (foe.global_position - sword.global_position)
	away.y = 0.0
	foe.global_position = sword.global_position + away.normalized() * (edge + MercenaryActor3D.ATTACK_HOLD_MARGIN + 2.0)
	await _frames(4)
	_check(sword.state == MercenaryActor3D.MercState.MOVE_TO_TARGET, "but chases again once the foe really steps away")
	foe.queue_free()
	sword.queue_free()
	await _frames(3)

	# 2) 우클릭 이동: 셋을 같은 지점으로, 그 지점엔 이미 한 명이 서 있다
	var spot := Vector3(-40, 0, 160)
	var sitter := _merc("jit_sitter", MercenaryData.MercClass.SWORDSMAN, spot)
	var movers: Array = []
	for k in 3:
		movers.append(_merc("jit_mv_%d" % k, MercenaryData.MercClass.SWORDSMAN, spot + Vector3(-12, 0, -2 + 2 * k)))
	await _frames(5)
	for u in movers:
		u.move_to_point(spot)
	await _frames(300)
	var units: Array = movers + [sitter]
	var r2: Dictionary = await _watch(units, 180)
	_check(r2.flips <= 3, "units sent onto an occupied spot do not shove back and forth after settling (%d flips)" % r2.flips)
	_check(r2.changes <= 4, "and do not bounce between states (%d changes)" % r2.changes)
	_check(units.all(func(u): return Vector2(u.velocity.x, u.velocity.z).length() < 0.2), "they end up standing still")

	# 3) 직접 지휘(징집) 이동 명령도 같은 지점에서 멈춰 선다
	var spot2 := Vector3(-40, 0, 180)
	var drafted: Array = []
	for k in 3:
		drafted.append(_merc("jit_dr_%d" % k, MercenaryData.MercClass.SWORDSMAN, spot2 + Vector3(-12, 0, -2 + 2 * k)))
	await _frames(5)
	for u in drafted:
		u.order_move(spot2)
	await _frames(300)
	var r3: Dictionary = await _watch(drafted, 180)
	_check(r3.flips <= 3, "drafted units ordered onto one spot do not jitter against each other (%d flips)" % r3.flips)
	_check(drafted.all(func(u): return Vector2(u.velocity.x, u.velocity.z).length() < 0.2), "drafted units end up standing still")

	print("ALLY_JITTER_ASSERTIONS=%d/%d" % [checks - failures, checks])
	print("ALLY_JITTER_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
