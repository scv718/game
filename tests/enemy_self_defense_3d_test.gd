extends SceneTree

## 2026-11-23 사용자: "적 궁수도 우리 용병이 달려들어 자기가 표적이 되면 그 유닛을 먼저 공격하게 → 성 밖에 근접을 내보낼 근거".
## 적 궁수는 성벽 위 용병을 먼저 노리다가, 자기를 노리고 달려드는 용병이 사거리에 들어오면 그쪽으로 바꾼다.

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
	a.merc_data.max_hp = 2000
	world.add_child(a)
	a.global_position = pos
	a.defense_point = pos
	a.current_hp = 2000
	return a


func _run() -> void:
	root.get_node("GameTime").set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _frames(40)
	world = get_first_node_in_group("world3d")

	# 성벽 위 궁수(서문 북쪽 구간)
	var wall_archer := _merc("sd_wall", MercenaryData.MercClass.ARCHER, Vector3(-80, 0, 34))
	await _frames(3)
	var slot: Array = WallRampart3D.free_slots(self, Vector3(FortressLayout3D.TOWN_GATES[0].x, 0, 34), 1)
	wall_archer.mount_wall(slot[0].pos, slot[0].segment)
	wall_archer.set_physics_process(false)

	# 성 밖 적 궁수: 성벽에서 10칸
	var foe: EnemyActor3D = load("res://scenes/enemy_3d.tscn").instantiate()
	foe.setup("sd_archer", "고블린 궁수", "west")
	foe.records_death = false
	MonsterRoles3D.apply(foe, MonsterRoles3D.Role.RANGED)
	foe.max_hp = 5000
	foe.current_hp = 5000
	world.add_child(foe)
	foe.global_position = Vector3(slot[0].pos.x - 10.0, 0, slot[0].pos.z)
	foe.set_route([], Vector3(slot[0].pos.x - 10.0, 0, slot[0].pos.z))
	foe.state = EnemyActor3D.EnemyState.MOVE
	await _frames(60)
	_check(foe.get("_target") == wall_archer, "an enemy archer shoots at the wall archer first (%s)" % [foe.get("_target")])
	var hp_before := wall_archer.current_hp
	await _frames(120)
	_check(wall_archer.current_hp < hp_before, "the wall archer takes hits")

	# 성 밖 근접 용병이 그 궁수를 노리고 달려든다
	var sword := _merc("sd_sword", MercenaryData.MercClass.SWORDSMAN, foe.global_position + Vector3(-11, 0, 0))
	await _frames(3)
	sword.order_attack(foe)
	var switched := false
	for i in 120:
		await physics_frame
		if foe.get("_target") == sword:
			switched = true
			break
	_check(switched, "once a swordsman charges it, the archer turns to shoot the swordsman")
	var wall_hp := wall_archer.current_hp
	var sword_hp := sword.current_hp
	await _frames(180)
	_check(wall_archer.current_hp == wall_hp, "the wall archer is left alone while the archer fights the swordsman")
	_check(sword.current_hp < sword_hp, "the charging swordsman draws the fire")

	# 달려든 용병이 사라지면 다시 성벽을 노린다
	sword.queue_free()
	await _frames(150)
	_check(foe.get("_target") == wall_archer, "with the swordsman gone, it goes back to the wall archer")
	print("ENEMY_SELF_DEFENSE_ASSERTIONS=%d/%d" % [checks - failures, checks])
	print("ENEMY_SELF_DEFENSE_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
