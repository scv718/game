extends SceneTree

## 2026-12-23 밤 전투의 반응 24가지와 새 룬 10종이 실제로 일어나는지, 스킬 모양마다 붙는 자리, 안전 규칙(SPEC 3~5장).
## 싸움터를 서로 멀리 여럿 만들어 한꺼번에 돌린다. 땅에 남는 효과는 화면에 여섯까지라 묶음을 나눈다.

const RC := Runes3D.Combat
const N := Runes3D.Config.RUNES
const R := Runes3D.Config.REACTIONS
const HP := 20000
var checks := 0
var failures := 0
var world: Node3D
var used := 0
var arenas: Array = []


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
	print(("PASS: " if condition else "FAIL: ") + message)


func _actor(look: String, cls: int, runes: String, at: Vector3) -> MercenaryActor3D:
	var m := MercenaryData.new("rr_%d_%d" % [used, randi()], "룬 " + look, cls)
	m.set_meta("grade", "legendary")
	m.set_meta("runes", runes)
	m.max_hp = 300
	m.attack_damage = 40
	m.level = 10
	MercSprite3D.assign_look(m.id, look)
	var actor: MercenaryActor3D = load("res://scenes/mercenary_3d.tscn").instantiate()
	actor.merc_data = m
	actor.model_look = look
	world.add_child(actor)
	actor.global_position = at
	actor.set_physics_process(false)
	return actor


## 새 싸움터: 용병 하나와 앞으로 0.8칸씩 늘어선 적. {hero, foes, at}
func _arena(runes: String, foes := 10, look := "iron_vanguard", cls := MercenaryData.MercClass.SWORDSMAN) -> Dictionary:
	used += 1
	var at := Vector3(0, 0, used * 60.0)
	var a := {"at": at, "hero": _actor(look, cls, runes, at), "foes": []}
	for i in foes:
		var e: EnemyActor3D = load("res://scenes/enemy_3d.tscn").instantiate()
		e.setup("rr_foe_%d_%d" % [used, i], "허수아비 적", "west")
		e.records_death = false
		e.max_hp = HP
		world.add_child(e)
		e.global_position = at + Vector3(3.0 + i * 0.8, 0, 0)
		e.current_hp = HP
		e.armor = 1.0
		e.set_physics_process(false)
		a.foes.append(e)
	EnemyGrid3D.invalidate()
	arenas.append(a)
	return a


func _clear() -> void:
	for a in arenas:
		for n in a.foes + [a.hero] + a.get("more", []):
			if is_instance_valid(n):
				for g in ["enemies_3d", "mercenaries_3d"]:
					n.remove_from_group(g)
				n.queue_free()
	for g in get_nodes_in_group("rune_ground_3d"):
		g.queue_free()
	arenas.clear()
	await process_frame
	EnemyGrid3D.invalidate()


## 상태의 남은 시간은 물리 틱이 돌리지만 배우를 세워 두었으므로 직접 돌린다.
func _wait(seconds: float) -> void:
	var left := seconds
	while left > 0.0:
		await physics_frame
		var dt := 1.0 / 60.0
		left -= dt
		for a in arenas:
			for u in a.foes + [a.hero] + a.get("more", []):
				if is_instance_valid(u):
					RC.tick(u, dt)


func _hurt(a: Dictionary, count := 10) -> Array:
	return range(count).map(func(i): return HP - a.foes[i].current_hp)


func _with(a: Dictionary, key: String) -> Array:
	return range(a.foes.size()).filter(func(i): return RC.state(a.foes[i]).has(key))


func _skill(a: Dictionary, element: String, kind := "single", radius := 0.0) -> Dictionary:
	return RC.action(a.hero, true, {"element": element, "kind": kind, "power": 2.0, "radius": radius})


func _basic(a: Dictionary, target := 0) -> void:
	RC.direct(RC.action(a.hero, false), a.foes[target], 100)


func _run() -> void:
	root.get_node("GameTime").set_auto_advance(false)
	world = Node3D.new()
	root.add_child(world)
	current_scene = world
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.position = Vector3(5, 14, 25)
	cam.look_at(Vector3.ZERO)
	cam.current = true
	await process_frame
	await _reactions()
	await _shapes()
	await _casts()
	await _runes()
	await _rules()
	await _special_mercs()
	await _clear()
	world.queue_free()
	await create_timer(0.6).timeout
	root.get_node("AudioManager").stop_one_shots()
	await process_frame
	print("RUNE_REACT checks=%d failures=%d" % [checks, failures])
	quit(0 if failures == 0 else 1)


## 기본 공격력 40 × 스킬 위력 2 → 20% = 16, 15% = 12.
func _reactions() -> void:
	_check(R.size() == 24, "반응 24가지가 모두 있다")
	var at := {}
	for batch in [["lightning+f", "lightning+w", "lightning+a", "lightning+e", "fire+f", "fire+w", "fire+a", "fire+e", "water+f", "water+w", "water+a", "water+e"],
			["ice+f", "ice+w", "ice+a", "ice+e", "wind+f", "wind+w", "wind+a", "wind+e", "earth+f", "earth+w", "earth+a", "earth+e"]]:
		for key in batch:
			var pair: PackedStringArray = key.split("+")
			var a := _arena(pair[1])
			at[key] = a
			a.more = [_actor("crossbow_ranger", MercenaryData.MercClass.ARCHER, "", a.at + Vector3(-2, 0, 1)), _actor("crossbow_ranger", MercenaryData.MercClass.ARCHER, "", a.at + Vector3(-3, 0, -1))]
			for ally in a.more:
				ally.current_hp = 100
				ally._attack_cd = 1.0
			a.hero._attack_cd = 1.0
			a.x = a.foes.map(func(e): return e.global_position.x)
			a.speed = a.foes[0].move_speed
			RC.direct(_skill(a, pair[0]), a.foes[0], 100)
		# 바로 보이는 것
		if at.has("ice+f"):
			var a: Dictionary = at["ice+f"]
			RC.direct({}, a.foes[0], 100)
			_check(_hurt(a)[0] == 215, "얼음 + 불: 받는 피해 15%% 증가 %s" % [_hurt(a, 2)])
			_check(_with(at["ice+w"], "iceroot") == [1, 2, 3, 4] and at["ice+w"].foes[1]._eclipse_rate == 0.0, "얼음 + 물: 곁의 넷이 발이 언다")
			_check(at["wind+w"].more.map(func(m): return m.current_hp) == [112, 112], "바람 + 물: 다친 아군이 체력 4% 회복")
			a = at["wind+a"]
			_check(a.hero._attack_cd == 0.0 and a.more.all(func(m): return m._attack_cd == 0.0), "바람 + 바람: 자신과 곁의 둘의 다음 평타가 바로 나간다")
			_check(_with(at["earth+a"], "blind") == [0, 1, 2, 3] and RC.state(at["earth+a"].foes[0]).blind == 0.3, "대지 + 바람: 3칸 안의 눈을 30% 가린다")
			a = at["earth+e"]
			_check([a.hero, a.more[0], a.more[1]].all(func(m): return RC.state(m).get("shell", 0) == 30), "대지 + 대지: 자신과 곁의 둘에게 체력 10% 껍질")
		else:
			_check(_hurt(at["lightning+w"], 5) == [116, 16, 16, 16, 0] and at["lightning+w"].foes[3].has_meta("stun_until") and not at["lightning+w"].foes[4].has_meta("stun_until"), "번개 + 물: 넷이 동시에 감전되어 움찔 %s" % [_hurt(at["lightning+w"], 5)])
			var a: Dictionary = at["fire+f"]
			_check(a.foes[0].get_node("RuneBurn").per_second == 20 and a.foes[0].get_node("RuneBurn").left == 4.0 and RC.state(a.foes[0]).has("blue"), "불 + 불: 한 명이면 4초 25% 파란 불")
			_check(_hurt(at["fire+w"], 5) == [116, 16, 16, 16, 0], "불 + 물: 3칸 안에 20%% %s" % [_hurt(at["fire+w"], 5)])
			_check(_with(at["fire+e"], "clay") == [0] and ElementSkills3D.is_stunned(at["fire+e"].foes[0]), "불 + 대지: 굳는다")
			_check(_with(at["water+a"], "lift") == [0], "물 + 바람: 떠오른다")
		await _wait(0.45)
		if at.has("ice+f"):
			_check(_with(at["ice+a"], "chill") == [0, 1, 2, 3] and is_equal_approx(RC.state(at["ice+a"].foes[0]).chill, 0.35), "얼음 + 바람: 안의 적 공격이 35% 느려진다")
			var a: Dictionary = at["earth+w"]
			_check(is_equal_approx(a.foes[0].global_position.x - a.x[0], 2.0) and RC.state(a.foes[0]).chill == 0.25, "대지 + 물: 2칸 쓸려 가고 느려진다 (%.2f)" % (a.foes[0].global_position.x - a.x[0]))
			a = at["wind+f"]
			_check(a.foes[0].has_node("RuneBurn") and a.foes[0].get_node("RuneBurn").per_second == 12 and not a.foes[4].has_node("RuneBurn"), "바람 + 불: 불길에 닿은 적이 불탄다")
		else:
			_check(_hurt(at["lightning+f"], 5) == [116, 16, 16, 16, 0], "번개 + 불: 3칸 안에 20%% %s" % [_hurt(at["lightning+f"], 5)])
			var a: Dictionary = at["lightning+e"]
			_check(is_equal_approx(a.x[4] - a.foes[4].global_position.x, 1.5) and a.foes[7].global_position.x == a.x[7], "번개 + 대지: 곁의 적이 1.5칸 끌려온다")
			a = at["fire+w"]
			_check(is_equal_approx(a.foes[3].global_position.x - a.x[3], 2.5), "불 + 물: 2.5칸 밀려난다")
			a = at["water+e"]
			_check(is_equal_approx(a.foes[0].move_speed, a.speed * 0.5) and _with(a, "sink") == [0, 1, 2, 3] and not RC.state(a.foes[0]).has("chill"), "물 + 대지: 이동만 50% 느려진다")
		await _wait(0.9)
		if at.has("ice+f"):
			_check(_hurt(at["earth+f"], 5) == [132, 32, 32, 32, 0], "대지 + 불: 두 번 솟아 20%%씩 %s" % [_hurt(at["earth+f"], 5)])
		else:
			_check(_hurt(at["fire+e"], 5) == [100, 16, 16, 16, 0], "불 + 대지: 깨지며 곁의 셋에게 20%% %s" % [_hurt(at["fire+e"], 5)])
			_check(_hurt(at["water+w"], 5) == [116, 16, 16, 16, 0] and RC.state(at["water+w"].foes[1]).has("chill"), "물 + 물: 물결이 한 번 더 %s" % [_hurt(at["water+w"], 5)])
			_check(_hurt(at["water+a"], 3) == [116, 0, 0], "물 + 바람: 떨어질 때 20%% %s" % [_hurt(at["water+a"], 3)])
		await _wait(1.9)
		if at.has("ice+f"):
			for key in ["ice+e", "wind+e"]:
				_check(_hurt(at[key], 5) == [136, 36, 36, 36, 0], "%s: 3초 동안 1초 15%% %s" % [Runes3D.reaction_name(key), _hurt(at[key], 5)])
		else:
			for key in ["fire+a", "water+f"]:
				_check(_hurt(at[key], 5) == [136, 36, 36, 36, 0], "%s: 3초 동안 1초 15%% %s" % [Runes3D.reaction_name(key), _hurt(at[key], 5)])
			_check(_hurt(at["lightning+a"], 3) == [164, 0, 0], "번개 + 바람: 구슬이 네 번 쏜다 %s" % [_hurt(at["lightning+a"], 3)])
		await _clear()
		at.clear()


## 같은 반응(번개 + 불 폭발)이 스킬 모양에 따라 어디서 터지는가.
func _shapes() -> void:
	var made := {}
	for kind in ["chain", "line", "cone", "area", "self_aoe", "proj_aoe", "wave_zone"]:
		var a := _arena("f")
		made[kind] = a
		a.foes[1].global_position = a.at + Vector3(12, 0, 0)   # 마지막으로 맞는 적은 멀리
		var act := _skill(a, "lightning", kind, 4.0)
		act.center = Vector3.ZERO
		var hits: Array = [a.foes[0], a.foes[1]]
		RC.Reactions.aim(act, hits, a.at + Vector3(20, 0, 0) if kind == "area" else a.foes[0].global_position)
		for e in hits:
			RC.direct(act, e, 100)
		RC.Reactions.settle(act)
		RC.Reactions.aim(act, hits, a.at)   # 같은 스킬이 한 번 더 때려도
		RC.direct(act, a.foes[0], 100)
		RC.Reactions.settle(act)
	await _wait(0.4)
	for kind in ["chain", "line"]:
		_check(_hurt(made[kind], 3) == [200, 116, 0], "%s: 마지막 적에서 한 번 %s" % [kind, _hurt(made[kind], 3)])
	for kind in ["cone", "proj_aoe", "wave_zone"]:
		_check(_hurt(made[kind], 3) == [216, 100, 16], "%s: 처음 적 자리에서 한 번 %s" % [kind, _hurt(made[kind], 3)])
	_check(_hurt(made.area, 3) == [200, 100, 0], "area: 범위 가운데(적이 없는 곳) %s" % [_hurt(made.area, 3)])
	_check(_hurt(made.self_aoe, 4) == [216, 100, 0, 0], "self_aoe: 시전자 발밑에서 스킬 범위 4칸 %s" % [_hurt(made.self_aoe, 4)])
	await _clear()


## 실제 스킬을 쓰면 반응이 붙는다.
func _casts() -> void:
	var acts := {}
	for key in ["l_bolt", "l_chain", "l_discharge", "f_fireball", "f_wall", "f_blockade", "f_ember_transfer", "w_jet", "w_spray", "w_wave", "w_vortex", "i_lance", "i_spikes", "a_gust", "a_tornado", "e_slam", "e_rockfall"]:
		var a := _arena("w", 6, "moon_selene", MercenaryData.MercClass.MAGE)
		var def: Dictionary = ElementSkills3D.SKILLS[key].duplicate()
		def.rune_action = RC.action(a.hero, true, def)
		acts[key] = def.rune_action
		if key == "f_ember_transfer":   # 불씨가 있어야 옮긴다
			ElementSkills3D._burn(a.foes[0], 1, 4.0)
		if ElementSkills3D.cast(def, a.at, 100, 24.0, world, a.hero) <= 0:
			_check(false, "%s 시전" % key)
	await _wait(2.6)
	for key in acts:
		var a: Dictionary = acts[key]
		_check(a.react == str(ElementSkills3D.SKILLS[key].element) + "+w" and (a.reacted or a.touched.has("react")), "%s → %s" % [ElementSkills3D.SKILLS[key].name, a.react])
	await _clear()


func _runes() -> void:
	var at := {}
	for id in ["volt", "cloud", "mirage", "avalanche", "eruption", "storm", "blackbolt"]:
		at[id] = _arena(id)
	at.eruption.foes[8].global_position = at.eruption.at + Vector3(9.5, 0, 0)
	at.blackbolt.foes[4].current_hp = HP + 5000
	for e in at.mirage.foes:
		e._target = at.mirage.hero
		e.state = EnemyActor3D.EnemyState.ATTACK
	at.mirage.foes[0].set_meta("tier", "boss")
	for id in at:
		_basic(at[id])
	_check(_hurt(at.volt, 5) == [100, 10, 10, 10, 0], "뇌전: 곁의 셋에게 25%% %s" % [_hurt(at.volt, 5)])
	_check(_hurt(at.blackbolt, 5) == [100, 0, 0, 0, -4880], "흑뢰: 체력이 가장 많은 적에게 300%% %s" % [_hurt(at.blackbolt, 5)])
	_check(_hurt(at.eruption, 5) == [148, 48, 48, 48, 0], "분화: 솟구쳐 120%% %s" % [_hurt(at.eruption, 5)])
	await _wait(0.2)
	var image: Node = world.get_node_or_null("RuneMirage")
	_check(image != null and _with(at.mirage, "lured") == [1, 2, 3] and at.mirage.foes[1]._shadow_decoy == image, "신기루: 분신이 서고 가까운 셋이 속는다. 보스는 속지 않는다 %s" % [_with(at.mirage, "lured")])
	at.mirage.hero.current_hp = 300
	RC.direct({}, at.mirage.hero, 50, at.mirage.foes[1])
	_check(at.mirage.hero.current_hp == 300, "신기루: 속은 적의 공격은 빗나간다")
	_check(_with(at.cloud, "weaken") == [0, 1, 2, 3] and RC.state(at.cloud.foes[0]).weaken == 0.25, "먹구름: 아래 넷의 공격력 25% 감소")
	await _wait(0.6)
	_check(_with(at.avalanche, "down") == [0, 1, 2, 3, 4, 5, 6, 7], "눈사태: 앞의 여덟이 넘어진다 %s" % [_with(at.avalanche, "down")])
	_check(_hurt(at.eruption, 9).slice(4) == [16, 16, 16, 0, 0], "분화: 불덩이 셋이 곁으로 40%% %s" % [_hurt(at.eruption, 9)])
	await _wait(3.6)
	_check(at.mirage.foes[1]._shadow_decoy == null and _with(at.mirage, "lured").is_empty(), "신기루: 4초 뒤 원래 표적으로 돌아간다")
	await _wait(2.0)
	var storm := _hurt(at.storm)
	_check(storm.reduce(func(s, v): return s + v) == 100 + 18 * 18, "뇌우: 6초 동안 1초마다 셋에게 45%% %s" % [storm])
	await _clear()
	at = {}
	for id in ["spring", "glass", "typhoon"]:
		at[id] = _arena(id)
	at.spring.more = [_actor("crossbow_ranger", MercenaryData.MercClass.ARCHER, "", at.spring.at + Vector3(-2, 0, 1))]
	at.spring.more[0].current_hp = 100
	at.spring.hero.current_hp = 200
	at.glass.hero.current_hp = 300
	var x: float = at.typhoon.foes[7].global_position.x
	for id in at:
		_basic(at[id])
	await _wait(0.1)
	_check(at.spring.more[0].current_hp == 115 and at.spring.hero.current_hp == 215, "온천: 싸우면 다친 아군이 체력 5% 회복")
	_check(RC.state(at.glass.hero).get("glass", 0) == 45, "유리: 체력 15% 유리막이 생긴다")
	RC.direct({}, at.glass.hero, 60, at.glass.foes[2])
	_check(at.glass.hero.current_hp == 285 and not RC.state(at.glass.hero).has("glass") and _hurt(at.glass, 6) == [124, 24, 24, 24, 0, 0], "유리: 45를 막고 깨지며 때린 적과 곁의 셋에게 60%% %s" % [_hurt(at.glass, 6)])
	await _wait(4.2)
	_check(_hurt(at.typhoon)[0] == 140 and at.typhoon.foes[7].global_position.x < x - 2.0 and at.typhoon.foes[7].global_position.x > at.typhoon.foes[0].global_position.x, "태풍: 4초 동안 가운데로 끌고 1초 25%% %s" % [_hurt(at.typhoon)])
	_check(at.spring.more[0].current_hp == 115, "온천: 5초마다")
	# 스킬: 속성 없는 스킬이면 룬 자체의 스킬 효과
	var a := _arena("volt")
	RC.direct(RC.action(a.hero, true, {"element": "", "kind": "single"}), a.foes[0], 100)
	_check(_hurt(a, 7) == [100, 10, 10, 10, 10, 10, 0], "뇌전 스킬: 다섯에게 %s" % [_hurt(a, 7)])
	for id in ["cloud", "avalanche", "eruption", "storm", "blackbolt", "typhoon", "glass", "spring", "mirage"]:
		a = _arena(id)
		RC.state(a.hero)[id + "_cd_left"] = 99.0
		a.hero.current_hp = 100
		for e in a.foes:
			e._target = a.hero
			e.state = EnemyActor3D.EnemyState.ATTACK
		var ground := get_nodes_in_group("rune_ground_3d").size() + world.find_children("RuneMirage*", "", false, false).size()
		RC.direct(RC.action(a.hero, true, {"element": "void", "kind": "single"}), a.foes[0], 100)
		var after := get_nodes_in_group("rune_ground_3d").size() + world.find_children("RuneMirage*", "", false, false).size()
		await _wait(0.4)
		_check(after > ground or _hurt(a).reduce(func(s, v): return s + v) > 100 or RC.state(a.hero).has("glass") or a.hero.current_hp > 100 or not _with(a, "down").is_empty(), "%s 스킬: 기다리지 않고 바로 나온다" % Runes3D.DEFS[id].name)
		await _clear()


func _rules() -> void:
	# 땅에 남는 효과는 여섯까지, 반응은 용병마다 하나
	var a := _arena("f")
	for i in 3:
		RC.direct(_skill(a, "earth"), a.foes[0], 1)
	await process_frame
	_check(get_nodes_in_group("rune_ground_3d").size() == 1, "한 용병의 땅 반응은 하나만 남는다")
	for i in 8:
		RC.direct(_skill(_arena("e"), "water"), arenas.back().foes[0], 1)
	await process_frame
	_check(get_nodes_in_group("rune_ground_3d").size() == Runes3D.Config.GROUND_LIMIT, "땅에 남는 효과는 여섯까지 (%d)" % get_nodes_in_group("rune_ground_3d").size())
	await _clear()
	# 같은 종류를 겹쳐 밟아도 1초에 한 번
	a = _arena("e")
	a.more = [_actor("iron_vanguard", MercenaryData.MercClass.SWORDSMAN, "e", a.at)]
	RC.direct(_skill(a, "ice"), a.foes[0], 100)
	RC.direct(RC.action(a.more[0], true, {"element": "ice", "kind": "single", "power": 2.0}), a.foes[0], 100)
	# 큰 룬은 1초 띄워서
	var big := _arena("eruption,blackbolt")
	_basic(big)
	_check(RC.state(big.hero).has("eruption_cd_left") and not RC.state(big.hero).has("blackbolt_cd_left"), "큰 룬 둘이 한꺼번에 나오지 않는다")
	await _wait(1.1)
	_check(_hurt(a, 2) == [212, 12], "같은 얼음 가시 둘을 밟아도 1초에 한 번 %s" % [_hurt(a, 2)])
	_basic(big)
	_check(RC.state(big.hero).has("blackbolt_cd_left"), "1초 뒤에는 나온다")
	# 보스의 특수 행동은 끊기지 않는다
	for active in ["Heave", ""]:
		a = _arena("w")
		var boss: EnemyActor3D = a.foes[0]
		boss.set_meta("tier", "boss")
		var specials = load("res://scripts/monster_skills_3d.gd").new()
		specials.unit = boss
		specials.boss = true
		specials.active = active
		boss._specials = specials
		RC.direct(_skill(a, "lightning"), boss, 100)
		RC.hold(boss, "ice", 2.0)
		_check(ElementSkills3D.is_stunned(boss) == (active == ""), "보스가 특수 행동 중이면 움찔도 얼림도 걸리지 않는다" if active != "" else "특수 행동이 아닐 때는 4분의 1만 걸린다")
		boss._specials = null
	# 꺼짐
	Runes3D.Config.on = false
	a = _arena("f,w")
	RC.direct(_skill(a, "lightning"), a.foes[0], 100)
	_check(a.foes[0].has_node("RuneBurn") and RC.state(a.foes[0]).has("chill") and _hurt(a, 2) == [100, 0], "끄면 스킬에 낀 룬이 모두 붙고 반응은 없다")
	Runes3D.Config.on = true
	await _clear()


func _special_mercs() -> void:
	# 치료사
	var said := {"f": "다음 평타에 불", "w": "절반이 다른 아군에게도", "a": "다음 평타가 바로", "e": "체력 8% 껍질"}
	for rune in said:
		var a := _arena(rune, 2, "grove_herbalist", MercenaryData.MercClass.HEALER)
		a.more = [_actor("crossbow_ranger", MercenaryData.MercClass.ARCHER, "", a.at + Vector3(-2, 0, 1)), _actor("crossbow_ranger", MercenaryData.MercClass.ARCHER, "", a.at + Vector3(-3, 0, -1))]
		a.more[0].current_hp = 50
		a.more[1].current_hp = 90
		a.more[0]._attack_cd = 1.0
		a.hero._land_heal(a.more[0], 60)
		var ok := false
		match rune:
			"f":
				RC.direct(RC.action(a.more[0], false), a.foes[0], 10)
				RC.direct(RC.action(a.more[0], false), a.foes[1], 10)
				ok = a.foes[0].has_node("RuneBurn") and not a.foes[1].has_node("RuneBurn")
			"w":
				ok = a.more[1].current_hp == 120
			"a":
				ok = a.more[0]._attack_cd == 0.0
			"e":
				ok = RC.state(a.more[0]).shell == 24
		_check(ok and a.more[0].current_hp == 110, "치료사 %s: %s" % [Runes3D.DEFS[rune].name, said[rune]])
	# 부대
	var a := _arena("f")
	a.hero.apply_squad_runes(["blackbolt"])
	_check(a.hero.rune_fx.is_empty(), "흑뢰 같은 큰 룬은 부대원에게 퍼지지 않는다")
	a.hero.apply_squad_runes(["volt"])
	_basic(a)
	_check(_hurt(a, 3) == [100, 5, 5], "뇌전은 절반 세기로 퍼진다 %s" % [_hurt(a, 3)])
	# 망령: 온천은 곁의 적을 회복시킨다
	a = _arena("")
	var ghost: GhostActor3D = load("res://scenes/ghost_3d.tscn").instantiate()
	ghost.apply_runes("spring,typhoon", "spring")
	ghost.records_death = false
	world.add_child(ghost)
	ghost.global_position = a.at + Vector3(2.5, 0, 0)
	ghost.set_physics_process(false)
	a.foes[0].current_hp = 1000
	RC.direct(RC.action(ghost, false), a.hero, 1, ghost)
	RC.tick(ghost, 0.1)
	_check(a.foes[0].current_hp == 1000 + HP / 20, "온천 망령은 곁의 적을 회복시킨다 (%d)" % a.foes[0].current_hp)
	ghost.remove_from_group("enemies_3d")
	ghost.queue_free()
