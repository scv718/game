extends SceneTree

## 2026-12-23 룬 재기획 첫 버전: 14종이 밤 전투(평타·스킬)에서 하는 일과 안전 규칙(룬이 룬을 부르지 않음, 한 공격에 한 번, 적 8명까지,
## 묶임 뒤 4초 면역, 정예 절반·보스 4분의 1, 기본 공격력만 사용). 스킬 실제 시전, 부대 공유 대기, 탑, 치료사도 본다.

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
		await process_frame


func _merc(id: String, cls: int, grade: String) -> MercenaryData:
	var m := MercenaryData.new(id, "룬 " + id, cls)
	m.set_meta("grade", grade)
	m.max_hp = 300
	m.attack_damage = 40
	return m


func _btn(hud: Node, name: String) -> Button:
	return hud.context.find_child(name, true, false) as Button


func _foe(world: Node, pos: Vector3, hp := 5000) -> EnemyActor3D:
	var e: EnemyActor3D = load("res://scenes/enemy_3d.tscn").instantiate()
	e.setup("rune_foe_%d" % randi(), "허수아비 적", "west")
	e.records_death = false
	e.max_hp = hp
	world.add_child(e)
	e.global_position = pos
	e.current_hp = hp
	e.set_physics_process(false)
	return e


const RC := Runes3D.Combat
var world: Node3D
var enemies: Array = []


func _actor(look: String, cls: int, rune: String) -> MercenaryActor3D:
	var actor: MercenaryActor3D = load("res://scenes/mercenary_3d.tscn").instantiate()
	var m := _merc("rc_" + look, cls, "legendary")
	MercSprite3D.assign_look(m.id, look)
	m.level = 10
	m.set_meta("runes", rune)
	actor.merc_data = m
	actor.model_look = look
	world.add_child(actor)
	actor.set_physics_process(false)
	return actor


func _reset() -> void:
	for e in enemies:
		if is_instance_valid(e):
			e.remove_from_group("enemies_3d")
			e.queue_free()
	enemies.clear()
	for i in 10:
		var e := _foe(world, Vector3(3.0 + i * 0.8, 0, 0), 20000)
		e.armor = 1.0
		enemies.append(e)
	EnemyGrid3D.invalidate()


## 룬을 갈아 끼우고 적과 상태를 처음부터.
func _wear(actor: MercenaryActor3D, rune: String) -> void:
	_reset()
	actor.remove_meta("rune_state")
	actor.merc_data.set_meta("runes", rune)
	actor.refresh_runes()


## 공격 한 번(위력 100)으로 적들을 차례로 때린다.
func _hit(actor: MercenaryActor3D, skill: bool, targets := [0]) -> void:
	var a := RC.action(actor, skill)
	for i in targets:
		RC.direct(a, enemies[i], 100)


func _hurt(i: int) -> int:
	return 20000 - enemies[i].current_hp


func _burn(i: int) -> int:
	var node: Node = enemies[i].get_node_or_null("RuneBurn")
	return node.per_second if node != null else 0


func _count(actor: Node) -> int:
	return RC.state(actor).get("actions", 0)


func _cast(actor: MercenaryActor3D, key: String) -> void:
	var cds := {}
	for entry in ElementSkills3D.unlocked(actor.merc_data):
		if entry.id != key:
			cds[entry.id] = 50.0
	var name := ElementSkills3D.try_cast(actor.merc_data, cds, Vector3.ZERO, 100, 24, world, actor)
	_check(name == ElementSkills3D.SKILLS[key].name, "live cast %s = %s" % [key, name])


func _run() -> void:
	root.get_node("GameTime").set_auto_advance(false)
	world = Node3D.new()
	root.add_child(world)
	var region := NavigationRegion3D.new()
	var nav := NavigationMesh.new()
	nav.vertices = PackedVector3Array([Vector3(-12, 0, -12), Vector3(12, 0, -12), Vector3(12, 0, 12), Vector3(-12, 0, 12)])
	nav.add_polygon(PackedInt32Array([0, 1, 2, 3]))
	region.navigation_mesh = nav
	world.add_child(region)
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.position = Vector3(5, 14, 25)
	cam.look_at(Vector3.ZERO)
	cam.current = true
	_reset()
	# ── 원소 하나 ──
	var hero := _actor("rose_sash_duelist", MercenaryData.MercClass.SWORDSMAN, "f")
	_hit(hero, false)
	_check(_hurt(0) == 100 and _burn(0) == 12 and enemies[0].get_node("RuneBurn").left == 3.0 and _burn(1) == 0, "불: 맞은 적만 1초 30%씩 3초")
	_wear(hero, "f")
	_hit(hero, true, [0, 1])
	_check(_burn(0) == 12 and _burn(1) == 12 and enemies[1].get_node("RuneBurn").left == 2.0, "불 스킬: 맞은 적 모두 2초")
	_wear(hero, "w")
	var speed: float = enemies[0].move_speed
	_hit(hero, false)
	_check(is_equal_approx(enemies[0].move_speed, speed * 0.75) and RC.state(enemies[0]).chill == 0.25 and not RC.state(enemies[1]).has("chill"), "물: 움직임과 공격 25% 느려짐")
	RC.hinder(enemies[0], 0.1, 5.0)
	_check(is_equal_approx(enemies[0].move_speed, speed * 0.75) and RC.state(enemies[0]).chill == 0.25, "약한 둔화가 센 둔화를 덮지 못한다")
	_wear(hero, "a")
	for i in 3:
		_hit(hero, false)
	_check(_hurt(0) == 300 + 28, "바람: 세 번째 평타마다 70%% 한 번 더 (%d)" % _hurt(0))
	hero._attack_cd = 1.0
	_hit(hero, true)
	_check(hero._attack_cd == 0.0, "바람 스킬: 다음 평타가 바로 나간다")
	_hit(hero, true)
	_check(RC.next_wait(hero, 1.0) == 0.0 and RC.next_wait(hero, 1.0) == 1.0, "평타를 치는 중에 쓴 스킬이면 다음 대기를 한 번 건너뛴다")
	_wear(hero, "e")
	RC.tick(hero, 0.1)
	_check(not RC.state(hero).has("shell"), "대지: 싸우지 않을 때는 껍질이 없다")
	_hit(hero, false)
	RC.tick(hero, 0.1)
	_check(RC.state(hero).shell == 60, "대지: 싸우면 최대 체력 20%% 껍질 (%s)" % [RC.state(hero)])
	hero.current_hp = 300
	hero.take_damage(50)
	hero.take_damage(50)
	_check(hero.current_hp == 260 and not RC.state(hero).has("shell"), "껍질이 피해를 먼저 받고 넘친 만큼만 다친다 (%d)" % hero.current_hp)
	RC.tick(hero, 0.1)
	_check(not RC.state(hero).has("shell"), "깨진 껍질은 8초가 지나야 돌아온다")
	_hit(hero, true)
	_check(RC.state(hero).shell == 60, "대지 스킬: 껍질이 바로 돌아온다")

	# ── 같은 원소 둘 ──
	_wear(hero, "ff")
	for i in 5:
		_hit(hero, false)
	_check(_hurt(0) == 500 + 80 and RC.state(enemies[0]).keys().filter(func(k): return k.begins_with("heat")).is_empty(), "백열: 다섯 번째에 200%로 터지고 비워진다")
	_hit(hero, true)
	_hit(hero, true)
	_hit(hero, false)
	_check(_hurt(0) == 800 + 160, "백열 스킬: 두 칸씩 찬다")
	_wear(hero, "ww")
	for i in 3:
		_hit(hero, false)
	_check(RC.state(enemies[0]).has("ice") and ElementSkills3D.is_stunned(enemies[0]) and is_equal_approx(RC.state(enemies[0]).ice_left, 2.5), "서리: 세 번째에 2.5초 언다")
	RC.tick(enemies[0], 2.6)
	for i in 3:
		_hit(hero, false)
	_check(not RC.state(enemies[0]).has("ice"), "풀린 뒤 4초 동안은 다시 얼지 않는다")
	for tier in [["elite", 1.25], ["boss", 0.625]]:
		_reset()
		enemies[0].set_meta("tier", tier[0])
		for i in 3:
			_hit(hero, false)
		_check(is_equal_approx(RC.state(enemies[0]).ice_left, tier[1]), "서리: %s는 %.2f초" % tier)
	_wear(hero, "aa")
	_hit(hero, false)
	_check(range(4).map(_hurt) == [100, 9, 9, 9], "칼바람: 뒤로 한 줄 셋까지 22%% %s" % [range(4).map(_hurt)])
	enemies[1].global_position = Vector3(3.8, 0, 3.0)
	_hit(hero, false)
	_check(_hurt(1) == 9, "칼바람: 줄에서 벗어난 적은 맞지 않는다")
	_wear(hero, "ee")
	hero.current_hp = 300
	RC.tick(hero, 0.1)
	RC.tick(hero, 1.0)
	hero.take_damage(100)
	RC.tick(hero, 1.0)
	hero.take_damage(100)
	_check(hero.current_hp == 130, "반석: 2초 서 있으면 받는 피해 30%% 감소 (%d)" % hero.current_hp)
	hero.global_position.x -= 1.0
	RC.tick(hero, 0.1)
	hero.take_damage(100)
	_check(hero.current_hp == 30, "반석: 움직이면 풀린다")
	_hit(hero, true)
	hero.global_position.x += 1.0
	RC.tick(hero, 0.1)
	hero.take_damage(10)
	_check(hero.current_hp == 23, "반석 스킬: 바로 굳고 움직여도 풀리지 않는다")
	hero.current_hp = 300

	# ── 다른 원소 둘 ──
	_wear(hero, "fw")
	_hit(hero, false)
	RC.tick(hero, 0.1)
	hero.take_damage(100)
	_check(hero.current_hp == 300 and hero.get_meta("rune_missed"), "안개: 흐려진 동안 모두 빗나간다")
	RC.tick(hero, 1.5)
	hero.take_damage(100)
	_check(hero.current_hp == 200, "안개: 1.5초 뒤에는 맞는다")
	var friend := _actor("crossbow_ranger", MercenaryData.MercClass.ARCHER, "")
	friend.global_position = Vector3(-1, 0, 1)
	_hit(hero, true)
	_check(RC.state(hero).has("veil") and RC.state(friend).has("veil"), "안개 스킬: 곁 아군 한 명도 흐려진다")
	_wear(hero, "af")
	_hit(hero, false)
	_check(range(6).map(_burn) == [6, 6, 6, 6, 6, 0], "들불: 다섯까지 번진다 %s" % [range(6).map(_burn)])
	_wear(hero, "af")
	_hit(hero, true, [0, 5])
	_check(range(10).filter(func(i): return _burn(i) > 0).size() == 8, "들불 스킬: 여덟까지")
	_wear(hero, "aw")
	var at: Array = enemies.map(func(e): return e.global_position.x)
	_hit(hero, false)
	await create_timer(0.4).timeout
	var pushed := range(10).filter(func(i): return enemies[i].global_position.x > at[i] + 1.5)
	_check(pushed == [0, 1, 2], "물보라: 맞은 적과 곁의 둘이 밀린다 %s" % [pushed])
	_hit(hero, false)
	await create_timer(0.4).timeout
	_check(is_equal_approx(enemies[4].global_position.x, at[4]) and RC.state(hero).has("aw_cd_left"), "물보라: 3초에 한 번")
	_wear(hero, "aw")
	RC.status(RC.state(enemies[0]), "stone", 0.3, 5.0)
	_check(not RC.shove(hero, enemies[0], 3.0), "굳은 반석은 밀리지 않는다")
	_wear(hero, "ew")
	_hit(hero, false)
	_check(range(4).map(func(i): return RC.state(enemies[i]).has("root")) == [true, true, true, false] and enemies[0]._eclipse_rate == 0.0, "진흙: 맞은 적과 곁의 둘이 3초 묶인다")
	await create_timer(3.2).timeout
	_check(enemies[0]._eclipse_rate == 1.0, "진흙: 3초 뒤 풀린다")
	_wear(hero, "ew")
	_hit(hero, true, [0, 3])
	_check(is_equal_approx(RC.state(enemies[3]).root_left, 1.0) and not RC.state(enemies[1]).has("root"), "진흙 스킬: 맞은 적만 1초")
	_wear(hero, "ae")
	_hit(hero, false)
	_check(range(6).filter(func(i): return RC.state(enemies[i]).has("blind")).size() == 5 and RC.state(enemies[0]).blind == 0.35, "모래바람: 다섯의 눈을 가린다")
	seed(5)
	var missed := 0
	hero.current_hp = 1000000
	for i in 400:
		var hp := hero.current_hp
		RC.status(RC.state(enemies[0]), "blind", 0.35, 3.0)
		RC.direct({}, hero, 10, enemies[0])
		missed += 1 if hero.current_hp == hp else 0
	_check(missed > 110 and missed < 170, "눈이 가린 적은 35%%쯤 빗맞힌다 (%d/400)" % missed)
	hero.current_hp = 300
	_wear(hero, "ef")
	_hit(hero, false)
	_hit(hero, false)
	await create_timer(3.3).timeout
	_check(_hurt(0) == 200 + 36 and _hurt(3) == 36 and _hurt(8) == 0, "용암: 1초 30%%씩 세 번, 6초에 한 번 %s" % [range(10).map(_hurt)])

	# ── 안전 규칙 ──
	hero.merc_data.set_meta("runes", "ef")
	_wear(hero, "ef")
	_hit(hero, false)
	hero.remove_from_group("mercenaries_3d")
	hero.queue_free()
	await create_timer(1.2).timeout
	_check(_hurt(3) == 0, "시전자가 사라지면 용암도 식는다")
	hero = _actor("rose_sash_duelist", MercenaryData.MercClass.SWORDSMAN, "ff,aa,af")
	_reset()
	RC.Config.on = false   # 끈 상태에서는 스킬에 낀 룬이 모두 붙는다
	var a := RC.action(hero, true)
	RC.Config.on = true
	_check(RC.action(hero, true).fx.keys() == ["ff"], "켠 상태에서는 스킬에 첫 칸 룬 하나만 붙는다")
	var actions := _count(hero)
	for e in enemies:
		RC.direct(a, e, 100)
	_check(_count(hero) == actions + 1, "스킬 하나는 여럿을 때려도 발동 한 번")
	_check(range(10).filter(func(i): return _burn(i) > 0).size() == 8, "룬 하나가 한 공격에서 건드리는 적은 여덟까지")
	_check(_hurt(1) == 109 and _hurt(9) == 100, "룬 피해는 다른 룬을 부르지 않는다 %s" % [range(10).map(_hurt)])
	hero.potion_attack_multiplier = 3.0
	_wear(hero, "aa")
	_hit(hero, false)
	_check(_hurt(1) == 9, "룬 피해는 물약에 커지지 않는다")
	hero.merc_data.set_meta("runes", "aa,aa")
	hero.refresh_runes()
	_check(hero.rune_fx == {"aa": 1.0}, "같은 룬은 하나만 켜진다")

	# ── 부대 ──
	var soldier := _actor("iron_vanguard", MercenaryData.MercClass.SWORDSMAN, "")
	soldier.apply_squad_runes(["f"])
	_reset()
	_hit(soldier, false)
	_check(_burn(0) == 6 and RC.action(soldier, true).is_empty(), "부대원은 절반 세기, 스킬로는 발동하지 않는다")
	_reset()
	enemies[0].rune_fx = {"ww": 1.0}
	for i in 3:
		RC.direct(RC.action(enemies[0], false), soldier, 1, enemies[0])
	_check(ElementSkills3D.is_stunned(soldier) and is_equal_approx(RC.state(soldier).ice_left, 1.25), "망령의 서리는 용병을 절반만 얼린다")
	RC.hinder(friend, 0.25, 2.0)
	_check(is_equal_approx(RC.pace(friend), 0.75), "느려진 용병은 천천히 걷는다")

	# ── 실제 시전 ──
	_reset()
	var ran := _actor("navy_musketeer", MercenaryData.MercClass.ARCHER, "f")
	_cast(ran, "r_barrage")
	enemies[0].queue_free()
	await create_timer(1.8).timeout
	_check(_count(ran) == 1 and _burn(1) > 0, "란 일제사격: 첫 표적이 사라져도 발동 한 번")
	_reset()
	ran.remove_meta("volley_until")
	var before := _count(ran)
	var action := RC.action(ran, false)
	Arsenal3D.fire(ran.merc_data, ran.global_position, 100, 24, world, ran, action)
	ArcaneVolley3D.hand_shot(ran, enemies[0], func(e, _i): RC.direct(action, e, 100))
	await create_timer(1.45).timeout
	_check(_count(ran) == before + 1, "란의 손 총과 등 뒤 총은 평타 하나로 친다")
	_reset()
	var selene := _actor("moon_selene", MercenaryData.MercClass.MAGE, "w")
	RC.Config.on = false   # 끈 상태. 켜면 번개 + 물 반응이 대신 일어난다(rune_react_3d_test).
	_cast(selene, "l_chain")
	RC.Config.on = true
	await create_timer(0.65).timeout
	_check(_count(selene) == 1 and RC.state(enemies[0]).has("chill") and RC.state(enemies[1]).has("chill"), "번개 사슬에 맞은 적마다 느려진다")
	_reset()
	var kardin := _actor("kardin_blade", MercenaryData.MercClass.SWORDSMAN, "ef")
	_cast(kardin, "c_wave")
	await create_timer(0.7).timeout
	_check(_count(kardin) == 1 and RC.state(kardin).has("fight"), "검기 하나에 용암 하나")
	kardin.queue_free()
	_reset()
	var healer := _actor("grove_herbalist", MercenaryData.MercClass.HEALER, "e")
	friend.current_hp = 1
	_check(healer._try_heal(100), "치료 구슬을 쏜다")
	RC.tick(healer, 0.1)
	await create_timer(0.5).timeout
	_check(_count(healer) == 0 and friend.current_hp > 1 and RC.state(healer).get("shell", 0) == 60, "치료도 싸움으로 쳐 껍질이 생기지만 공격 룬은 발동하지 않는다")
	var start := friend.global_position
	SwordArts3D._dash(friend, start + Vector3(2, 0, 0), 0.1, world, 0)
	await create_timer(0.3).timeout
	_check(is_equal_approx(friend.global_position.x - start.x, 2.0), "돌진 거리는 룬과 상관없다")

	# ── 셀레나: 원소가 든 룬이면 연계가 켜진다 ──
	for pair in [["f", ["f", 1.0]], ["fw,af", ["f", 2.0]], ["ww", ["w", 1.0]], ["aw,ae", ["a", 2.0]], ["ee", ["e", 1.0]], ["f,w", ["e", 0.0]]]:
		selene.merc_data.set_meta("runes", pair[0])
		_check(VoidSpace3D.rune_power(selene.merc_data, pair[1][0]) == pair[1][1], "셀레나 연계 %s → %s ×%d" % [pair[0], pair[1][0], pair[1][1]])
	RC.direct(RC.action(healer), enemies[0], 100)
	world.queue_free()
	await create_timer(1.1).timeout
	root.get_node("AudioManager").stop_one_shots()
	await _frames(3)
	print("RUNE_ACTIONS checks=%d failures=%d" % [checks, failures])
	quit(0 if failures == 0 else 1)
