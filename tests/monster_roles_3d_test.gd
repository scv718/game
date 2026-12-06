extends SceneTree

## 몬스터 역할 AI 1단계(2026-11-05): 역할 배정·능력치·공격 대상 우선순위·의도 표시를 실제 월드에서 확인한다.

var checks := 0
var failures := 0
var world: Node3D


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


func _enemy(look: String, pos: Vector3, tier := "common") -> EnemyActor3D:
	var e: EnemyActor3D = load("res://scenes/enemy_3d.tscn").instantiate()
	e.setup("role_%s_%d" % [look, Time.get_ticks_usec()], "Raider", "west")
	e.sprite_look = look
	MonsterRoles3D.apply(e, MonsterRoles3D.role_for(look, tier))
	world.add_child(e)
	e.global_position = pos
	# 실제 습격 적처럼 거점을 목표로 둔다(공성 탐색은 거점 목표가 있는 적만 한다).
	for b in get_nodes_in_group("core_buildings_3d"):
		if b.get_core_type() == "keep":
			e.set_core_target(b)
	e.state = EnemyActor3D.EnemyState.MOVE
	return e


func _merc_actor(id: String) -> Node3D:
	var roster: Node = get_first_node_in_group("mercenary_roster_3d")
	var a: Node3D = roster.get_actor(id)
	a.set_physics_process(false)
	return a


func _run() -> void:
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	root.get_node("ThreatSystem").set_auto_grow(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _frames(30)
	world = get_first_node_in_group("world3d")

	# ── 역할 데이터 ──
	_check(MonsterSprite3D.LOOKS.keys().all(func(look): return MonsterRoles3D.LOOK_ROLE.has(look)), "every monster look has a role")
	var probe: EnemyActor3D = load("res://scenes/enemy_3d.tscn").instantiate()
	probe.max_hp = 60
	probe.attack_damage = 8
	MonsterRoles3D.apply(probe, MonsterRoles3D.Role.RANGED)
	_check(probe.max_hp == 42 and probe.attack_range == 13.0 and probe.role == MonsterRoles3D.Role.RANGED, "ranged role: 0.7 HP, shoots from 13 units (2026-11-23)")
	probe.free()

	# ── 스포너: 웨이브마다 역할이 풀린다 ──
	var spawner: Node = main.get_node("FirstEncounterSpawner3D")
	var scene: PackedScene = load("res://scenes/enemy_3d.tscn")
	var seen := {}
	for wave in [1, 5]:
		spawner._role_wave = wave
		var roles := {}
		for i in 16:
			var e: EnemyActor3D = spawner._make_enemy(scene, "common", "west", i)
			roles[e.role] = true
			e.free()
		seen[wave] = roles
	_check(seen[1].keys().all(func(r): return r in [MonsterRoles3D.Role.CHARGER, MonsterRoles3D.Role.RANGED]), "wave 1 only has chargers and archers (%s)" % [seen[1].keys()])
	_check(seen[5].size() >= 5, "by wave 5 every common role appears (%d roles)" % seen[5].size())

	# ── 용병 준비: 검사 하나, 궁수 하나 ──
	var mercs := root.get_node("MercenaryRoster")
	var sword := MercenaryData.new("role_sword", "검사 칼")
	var archer := MercenaryData.new("role_archer", "궁수 리아", MercenaryData.MercClass.ARCHER)
	for m in [sword, archer]:
		m.set_defense_zone(MercenaryData.DefenseZone.WEST)
		mercs.add_mercenary(m)
	main.get_node("MercenaryHireSync3D")._sync()
	time.advance(time.get_phase_duration() + 0.1)
	await _frames(10)
	for e in get_nodes_in_group("enemies_3d"):
		e.queue_free()
	await _frames(2)
	var a_sword := _merc_actor("role_sword")
	var a_archer := _merc_actor("role_archer")
	var base := Vector3(-60, 0, 30)
	a_sword.global_position = base
	a_archer.global_position = base + Vector3(14, 0, 0)

	# ── 원거리: 멀리 멈춰 서서 쏜다 ──
	var bow := _enemy("goblin_archer", base + Vector3(-6, 0, 0))
	var hp0: int = a_sword.current_hp
	await _physics(90)
	_check(bow.state == EnemyActor3D.EnemyState.ATTACK and bow._target == a_sword, "goblin archer engages from 6 units away")
	_check(a_sword.current_hp < hp0, "arrows actually hurt the swordsman (%d → %d)" % [hp0, a_sword.current_hp])
	_check(WorldCoords3D.distance_xz(bow.global_position, a_sword.global_position) > 4.0, "archer keeps its distance instead of closing in")
	bow.queue_free()

	# ── 암살자: 가까운 검사 대신 멀리 있는 궁수를 노린다 ──
	var wolf := _enemy("wolf", base + Vector3(-3, 0, 2))
	await _physics(2)
	_check(wolf._target == a_archer, "wolf skips the nearby swordsman and hunts the archer")
	_check(wolf.get_intent_text() == "!", "assassin shows a red ! when it locks on")
	var d0 := WorldCoords3D.distance_xz(wolf.global_position, a_archer.global_position)
	await _physics(60)
	var d1 := WorldCoords3D.distance_xz(wolf.global_position, a_archer.global_position)
	_check(d1 < d0 - 3.0, "wolf runs past the line toward the archer (%.1f → %.1f)" % [d0, d1])
	wolf.queue_free()

	# ── 호위병: 단단하고, 곁의 원거리 동료를 노리는 용병을 막는다 ──
	var orc := _enemy("orc_shieldbearer", base + Vector3(-12, 0, 0))
	orc.set_physics_process(false)
	var hp_before: int = orc.current_hp
	orc.take_damage(10)
	_check(hp_before - orc.current_hp == 8, "shieldbearer takes 25% less damage")
	var ward := _enemy("goblin_archer", base + Vector3(-3, 0, 4))
	ward.set_physics_process(false)
	orc.global_position = base + Vector3(-12, 0, 6)
	_check(orc._pick_merc_target() == a_sword, "shieldbearer goes for the merc threatening its archer (outside its own reach)")
	orc.queue_free()
	ward.queue_free()

	# ── 광전사: 체력이 줄면 빠르고 세진다 ──
	var ghoul := _enemy("ghoul", base + Vector3(-30, 0, -20))
	ghoul.set_physics_process(false)
	ghoul._tick_role(0.016)   # _physics_process는 몇 틱에 한 번만 판단해서(CALM_SLICE) 프레임 번호에 따라 건너뛴다
	var speed0: float = ghoul.move_speed
	var dmg0: int = ghoul.attack_damage
	ghoul.current_hp = int(ghoul.max_hp * 0.15)
	ghoul._tick_role(0.016)
	_check(ghoul.is_enraged() and ghoul.move_speed > speed0 * 1.25 and ghoul.attack_damage > dmg0, "wounded ghoul enrages (speed %.1f→%.1f, dmg %d→%d)" % [speed0, ghoul.move_speed, dmg0, ghoul.attack_damage])
	_check(ghoul.get_intent_text() == "!!", "berserker shows !! when enraged")
	ghoul.queue_free()

	# ── 공성병: 붙어 있는 용병보다 건물을 먼저, 큰 피해로 ──
	var building: Node3D = null
	for node in SiegeTarget3D.candidates(self):
		if not SiegeTarget3D.is_destroyed(node) and SiegeTarget3D.current_hp(node) > 50:
			building = node
			break
	_check(building != null, "a siege target exists in the town")
	if building != null:
		var spot := SiegeTarget3D.attack_point(building, building.global_position + Vector3(20, 0, 20))
		var slime := _enemy("corrupted_slime", spot)
		a_sword.global_position = spot + Vector3(1.5, 0, 0)
		# 2026-11-29 마을 넓이 2배: 붙은 자리 옆에 더 가까운 건물이 있으면 그 건물을 친다(건물이기만 하면 된다).
		var siege_hp := {}
		for node in SiegeTarget3D.candidates(self):
			siege_hp[node] = SiegeTarget3D.current_hp(node)
		await _physics(150)
		var hit: Node3D = slime.get_structure_target()
		_check(hit != null and siege_hp.has(hit), "slime attacks a building, not the swordsman beside it")
		_check(slime._target == null, "slime never switched to the swordsman")
		var lost: int = int(siege_hp.get(hit, 0)) - SiegeTarget3D.current_hp(hit) if hit != null else 0
		_check(lost >= int(round(slime.attack_damage * 2.5)), "siege hits are 2.5x on buildings (lost %d)" % lost)
		slime.queue_free()

	# ── 역할 없는 적(기존 fixture)은 예전 그대로 ──
	var plain: EnemyActor3D = load("res://scenes/enemy_3d.tscn").instantiate()
	world.add_child(plain)
	_check(plain.role == -1 and plain.attack_range == EnemyActor3D.ATTACK_RANGE and plain.armor == 1.0, "enemies without a role keep the old melee behaviour")
	plain.queue_free()

	print("MONSTER_ROLES checks=%d failures=%d" % [checks, failures])
	print("MONSTER_ROLES_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(1 if failures > 0 else 0)
