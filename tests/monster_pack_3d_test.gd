extends SceneTree

## 몬스터 집단 전술 2단계(2026-11-05): 지휘관 무리 행군 → 성문 앞 집결 → 돌격, 지휘관 사망 시 혼란.

var checks := 0
var failures := 0
var world: Node3D
var keep: Node3D
var spawner: Node
var hud: Node


func _initialize() -> void:
	call_deferred("_run")


func _check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
	print(("PASS: " if value else "FAIL: ") + message)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _physics(n: int) -> void:
	for i in n:
		await physics_frame


func _route(from: Vector3) -> Array:
	var start: Vector3 = spawner.get_spawn_world_point("west", world)
	var all: Array = spawner.build_route_waypoints("west", start, world)
	return all.filter(func(p): return p.x > from.x + 2.0)


func _monster(look: String, tier: String, pos: Vector3) -> EnemyActor3D:
	var e: EnemyActor3D = load("res://scenes/enemy_3d.tscn").instantiate()
	var stats: Dictionary = spawner.TIER_STATS[tier]
	e.setup("pack_%s_%d" % [look, Time.get_ticks_usec()], String(stats.name), "west")
	e.max_hp = int(stats.hp)
	e.current_hp = e.max_hp
	e.attack_damage = int(stats.damage)
	e.move_speed *= float(stats.speed)
	e.sprite_look = look
	MonsterRoles3D.apply(e, MonsterRoles3D.role_for(look, tier))
	world.add_child(e)
	e.global_position = pos
	e.set_route(_route(pos), keep.global_position)
	e.set_core_target(keep)
	return e


func _band(at: Vector3) -> Array:
	var leader := _monster("giant_troll", "elite", at)
	var members: Array = []
	var looks := ["goblin_warrior", "skeleton_warrior", "goblin_archer", "corrupted_slime"]
	for i in looks.size():
		members.append(_monster(looks[i], "common", at + Vector3(-3.0 - (i / 2) * 2.0, 0, (i % 2) * 4.0 - 2.0)))
	return [leader, members]


func _run() -> void:
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	root.get_node("ThreatSystem").set_auto_grow(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _frames(30)
	world = get_first_node_in_group("world3d")
	spawner = main.get_node("FirstEncounterSpawner3D")
	hud = get_first_node_in_group("command_hud_3d")
	for b in get_nodes_in_group("core_buildings_3d"):
		if b.get_core_type() == "keep":
			keep = b
	time.advance(time.get_phase_duration() + 0.1)
	await _frames(10)
	for e in get_nodes_in_group("enemies_3d"):
		e.queue_free()
	await _frames(2)

	# ── 스포너가 지휘관 둘레로 무리를 묶는다(보스 제외) ──
	var probe_leader := _monster("giant_troll", "elite", Vector3(-300, 0, 60))
	var probe_a := _monster("goblin_warrior", "common", Vector3(-302, 0, 60))
	var probe_boss := _monster("ragged_flesh_golem", "boss", Vector3(-304, 0, 60))
	var packs: Array = spawner._form_pack([probe_leader, probe_a, probe_boss])
	_check(packs.size() == 1 and packs[0].leader == probe_leader and packs[0].members == [probe_a], "spawner forms one pack around the troll, boss stays independent")
	_check(probe_boss.pack == null and probe_a.pack_slot == 0 and probe_leader.pack_slot == -1, "pack slots assigned")
	_check(spawner._form_pack([probe_a]).is_empty(), "no commander, no pack (plain wave)")
	for e in [probe_leader, probe_a, probe_boss]:
		e.queue_free()

	# ── 행군 → 집결 → 돌격 ──
	var gate: Vector2 = load("res://scripts/fortress_layout_3d.gd").GATES["west"].at
	var gate_x := gate.x
	var band := _band(Vector3(gate_x - 53.0, 0, gate.y))
	var leader: EnemyActor3D = band[0]
	var members: Array = band[1]
	var pack: MonsterPack3D = MonsterPack3D.form(leader, members)
	_check(pack.stage == MonsterPack3D.Stage.MARCH, "pack starts marching")
	await _physics(60)
	var ahead := members.filter(func(m): return m.global_position.x > leader.global_position.x + 1.0)
	var spread: float = members.map(func(m): return WorldCoords3D.distance_xz(m.global_position, leader.global_position)).max()
	_check(ahead.is_empty(), "members march behind the commander, nobody runs ahead")
	_check(spread < 9.0, "members keep formation around the commander (max %.1f)" % spread)
	var rallied := false
	for i in 600:
		await physics_frame
		if pack.stage != MonsterPack3D.Stage.MARCH:
			rallied = true
			break
	_check(rallied, "pack stops to rally before the west gate")
	_check(leader.global_position.x < gate_x - 20.0, "rally point is in front of the gate (x=%.1f)" % leader.global_position.x)
	_check(leader.get_intent_text() == "..." or pack.stage == MonsterPack3D.Stage.CHARGE, "commander shows ... while gathering")
	_check(hud.event_items.any(func(it): return String(it.text).contains("적 지휘관 집결")), "HUD warns the commander is gathering")
	var charged := false
	for i in 720:
		await physics_frame
		if pack.stage == MonsterPack3D.Stage.CHARGE:
			charged = true
			break
	_check(charged, "commander orders the charge once gathered")
	_check(members.all(func(m): return not is_instance_valid(m) or not m.alive or m.is_charging()), "every member is charging")
	var w: EnemyActor3D = members[0]
	await _physics(2)
	_check(absf(w.move_speed - w._base_speed * MonsterPack3D.CHARGE_SPEED) < 0.05, "charge speeds members up (%.1f vs %.1f)" % [w.move_speed, w._base_speed])
	_check(hud.event_items.any(func(it): return String(it.text).contains("돌격")), "HUD announces the charge")
	for e in [leader] + members:
		if is_instance_valid(e):
			e.queue_free()
	await _frames(2)

	# ── 먼 출현 지점에서도 무리가 함께 행군한다(밸런스 시뮬레이션에서 무리가 출현 지점에 멈춰 선 버그) ──
	var far_at: Vector3 = spawner.get_spawn_world_point("west", world)
	var band3 := _band(far_at)
	var leader3: EnemyActor3D = band3[0]
	var members3: Array = band3[1]
	MonsterPack3D.form(leader3, members3)
	await _physics(600)
	var lag: float = members3.map(func(m): return WorldCoords3D.distance_xz(m.global_position, leader3.global_position)).max()
	_check(WorldCoords3D.distance_xz(leader3.global_position, far_at) > 40.0, "commander marches away from the far spawn")
	_check(lag < 12.0, "members keep up over a long march from the spawn (max lag %.1f)" % lag)
	_check(members3.all(func(m): return m._waypoints.size() == leader3._waypoints.size()), "members tick off route waypoints with the commander")
	var x_mid: Array = members3.map(func(m): return m.global_position.x)
	leader3.take_damage(99999)
	await _physics(int(MonsterPack3D.PANIC_SECONDS * 60) + 240)
	var forward := 0
	for i in members3.size():
		if members3[i].global_position.x > x_mid[i] - 2.0:
			forward += 1
	_check(forward >= members3.size() - 1, "after the commander falls, members carry on toward town instead of walking back to the spawn (%d/%d)" % [forward, members3.size()])
	for e in [leader3] + members3:
		if is_instance_valid(e):
			e.queue_free()
	await _frames(2)

	# ── 지휘관을 먼저 잡으면 무리가 흩어진다 ──
	var band2 := _band(Vector3(gate_x - 68.0, 0, gate.y))
	var leader2: EnemyActor3D = band2[0]
	var members2: Array = band2[1]
	var pack2: MonsterPack3D = MonsterPack3D.form(leader2, members2)
	await _physics(30)
	var x_before: Array = members2.map(func(m): return m.global_position.x)
	leader2.take_damage(99999)
	await _physics(2)
	_check(pack2.stage == MonsterPack3D.Stage.BROKEN, "commander death breaks the pack")
	_check(members2.all(func(m): return m.is_panicked()), "every member panics")
	_check(members2.any(func(m): return m.is_fleeing()) and not members2.all(func(m): return m.is_fleeing()), "some flee, the rest stay but falter")
	_check(members2[1].attack_interval > members2[1]._base_interval * 1.4 and members2[1].move_speed < members2[1]._base_speed * 0.7, "panic slows movement and attacks")
	_check(members2.all(func(m): return m.get_intent_text() == "?"), "panicked monsters show ?")
	_check(hud.event_items.any(func(it): return String(it.text).contains("흩어집니다")), "HUD announces the commander kill")
	await _physics(90)
	var flee_idx := -1
	for i in members2.size():
		if members2[i].is_fleeing():
			flee_idx = i
	_check(flee_idx >= 0 and members2[flee_idx].global_position.x < x_before[flee_idx] - 3.0, "fleeing monster runs back the way it came")
	await _physics(int(MonsterPack3D.PANIC_SECONDS * 60) + 30)
	_check(members2.all(func(m): return not is_instance_valid(m) or not m.is_panicked()), "panic wears off")
	_check(members2.all(func(m): return not is_instance_valid(m) or absf(m.move_speed - m._base_speed) < 0.01), "speed returns to normal after panic")

	print("MONSTER_PACK checks=%d failures=%d" % [checks, failures])
	print("MONSTER_PACK_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(1 if failures > 0 else 0)
