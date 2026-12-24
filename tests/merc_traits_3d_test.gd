extends SceneTree

## 용병 특성·이름 바꾸기(2026-12-24): 뽑는 규칙, 저장, 예전 저장, 이름, 전투 행동, 발현, 망령, 치료, 다시 불러오기 꼼수.

const T := preload("res://scripts/merc_traits_3d.gd")
const CLS := MercenaryData.MercClass

var checks := 0
var failures := 0
var world: Node3D
var roster: Node
var res: Node
var time: Node
var _n := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
	print(("PASS " if ok else "FAIL ") + message)


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _data(traits: String, cls := CLS.SWORDSMAN, hp := 1000, gained := "") -> MercenaryData:
	_n += 1
	var m := MercenaryData.new("tr_%d" % _n, "용병%d" % _n, cls)
	m.max_hp = hp
	m.attack_damage = 100
	m.set_meta("grade", "common")
	m.set_meta(T.BORN, traits)
	if gained != "":
		m.set_meta(T.GAINED, gained)
	return m


## 멈춰 세운 용병(움직임은 그 검사에서만 켠다).
func _merc(traits: String, at := Vector3.ZERO, cls := CLS.SWORDSMAN, live := false) -> MercenaryActor3D:
	var a: MercenaryActor3D = load("res://scenes/mercenary_3d.tscn").instantiate()
	a.merc_data = _data(traits, cls)
	a.position = Vector3(-900, 0, 400) + at
	world.add_child(a)
	a.set_physics_process(live)
	T.refresh(a)
	return a


func _foe(at := Vector3.ZERO, tier := "common", look := "") -> EnemyActor3D:
	_n += 1
	var e: EnemyActor3D = load("res://scenes/enemy_3d.tscn").instantiate()
	e.setup("foe_%d" % _n, "적%d" % _n, "west")
	e.records_death = false
	e.max_hp = 10000
	e.current_hp = 10000
	e.sprite_look = look
	e.set_meta("tier", tier)
	e.position = Vector3(-900, 0, 400) + at
	world.add_child(e)
	e.set_physics_process(false)
	return e


func _ghost(traits: String, at := Vector3.ZERO) -> GhostActor3D:
	_n += 1
	var g: GhostActor3D = load("res://scenes/ghost_3d.tscn").instantiate()
	g.setup_ghost("g_%d" % _n, "망령%d" % _n, "west", "", "src_%d" % _n)
	g.merc_look = "m3_knight"
	g.max_hp = 1000
	g.attack_damage = 100
	T.haunt(g, traits)
	g.position = Vector3(-900, 0, 400) + at
	world.add_child(g)
	g.set_physics_process(false)
	T.refresh(g)
	return g


func _clear() -> void:
	for group in ["mercenaries_3d", "enemies_3d"]:
		for n in get_nodes_in_group(group):
			n.remove_from_group(group)
			n.queue_free()
	await _frames(2)
	EnemyGrid3D.invalidate()


## 이 공격 한 번이 깎는 체력(여러 번 때려 가장 큰 값: 빗나감을 뺀다).
func _hurt(by: MercenaryActor3D, e: EnemyActor3D) -> int:
	T.refresh(by)
	var most := 0
	for i in 6:
		var before := e.current_hp
		by._land_melee_basic(e, by._get_attack_damage())
		most = maxi(most, before - e.current_hp)
	return most


func _took(m: MercenaryActor3D, amount: int, by: EnemyActor3D = null) -> int:
	var before := m.current_hp
	m._receive_hp(amount, by, null)
	return before - m.current_hp


# ── 뽑기 ─────────────────────────────────────────────────────

func _rules() -> void:
	var bad := 0
	var wrong := []
	var seen := {}
	var total := 6000
	for i in total:
		var cls: int = [CLS.ARCHER, CLS.SWORDSMAN, CLS.MAGE, CLS.HEALER][i % 4]
		var ids := T.born("r%d" % i, "m3_knight", cls)
		if ids.size() != 2 or not ids[0] in T.FIRST_GOOD or not ids[1] in T.FIRST_OTHER or not T.fits(ids[1], [ids[0]], cls):
			wrong.append(ids)
		bad += 1 if T.is_bad(ids[1]) else 0
		for id in ids:
			seen[id] = int(seen.get(id, 0)) + 1
	_check(wrong.is_empty(), "처음 특성은 좋음 1개와 장단점·나쁨 1개, 직업과 짝 규칙을 지킨다 %s" % [wrong.slice(0, 3)])
	_check(seen.size() == T.FIRST_GOOD.size() + T.FIRST_OTHER.size(), "처음 특성 17종이 모두 나온다 (%d)" % seen.size())
	for id in seen:
		print("SPREAD %s %.1f%%" % [T.TRAITS[id][0], 100.0 * seen[id] / total])
	print("SPREAD 나쁜 특성이 있는 용병 %.1f%%" % (100.0 * bad / total))
	_check(T.born("same", "m3_knight", 0) == T.born("same", "m3_knight", 0), "같은 용병은 언제 뽑아도 같다")
	for look in T.LEGENDS:
		var ids: Array = T.LEGENDS[look]
		_check(ids.size() == 2 and ids == T.born("any", look, CLS.WARRIOR) and T.fits(ids[1], [ids[0]], CLS.ARCHER), "레전더리 %s은 특성이 정해져 있다" % look)
	for pair in T.CLASH:
		_check(T.TRAITS.has(pair[0]) and T.TRAITS.has(pair[1]) and not T.fits(pair[0], [pair[1]], CLS.ARCHER) and not T.fits(pair[1], [pair[0]], CLS.ARCHER), "%s와 %s는 함께 못 가진다" % pair)
	_check(T.price(100, ["tough", "clumsy"]) == 83 and T.price(100, ["tough", "loner"]) == 100, "나쁜 특성이 있을 때만 고용비가 싸다")
	for id in T.TRAITS:
		_check(T.TRAITS[id].size() == 3 and T.TRAITS[id][2].length() <= 40, "설명이 짧다: " + id)
	var day_one := MercCandidates.today(self)
	_check(day_one == MercCandidates.today(self) and day_one.all(func(c): return c.traits.size() == 2), "주점 후보에 특성이 붙고 같은 날에는 같다")
	for c in day_one:
		_check(T.of(MercCandidates.to_mercenary(c)) == c.traits, "%s: 고용하면 후보에 적힌 특성 그대로다" % c.name)
	_check(T.josa("카일", "이", "가") == "카일이" and T.josa("시아", "이", "가") == "시아가" and T.josa("'겁쟁이'", "을", "를") == "'겁쟁이'를" and T.josa("Kai", "이", "가") == "Kai이(가)", "토씨가 받침을 따른다")


## 저장 파일을 거친 것과 같은 자료(save_game_3d.gd와 같은 방식).
func _through_disk(data: Dictionary) -> Dictionary:
	return JSON.to_native(JSON.parse_string(JSON.stringify(JSON.from_native(data))))


# ── 저장, 이름 ───────────────────────────────────────────────

func _saving() -> void:
	var save: Node = get_first_node_in_group("save_game_3d")
	if save == null:
		save = current_scene.find_child("SaveGame3D", true, false)
	var a := _data("tough,clumsy", CLS.SWORDSMAN, 100, "coward")
	a.set_meta(T.LOST, 1)
	a.set_meta(T.EVENTS, "brink")
	var old := MercenaryData.new("old_merc", "예전", CLS.ARCHER)
	old.set_meta("grade", "rare")
	roster.add_mercenary(a)
	roster.add_mercenary(old)
	T.rename(self, a, "  검은늑대  ")
	_check(a.display_name == "검은늑대", "이름의 앞뒤 빈칸은 지운다")
	_check(MercSwords3D.name_of(a.id).begins_with("검은늑대"), "무기 이름도 따라 바뀐다 (%s)" % MercSwords3D.name_of(a.id))
	var data: Dictionary = _through_disk(save.capture())
	save.apply(data)
	await _frames(3)
	a = roster.get_mercenary(a.id)
	old = roster.get_mercenary("old_merc")
	_check(T.of(a) == ["tough", "clumsy", "coward"] and int(a.get_meta(T.LOST)) == 1 and str(a.get_meta(T.EVENTS)) == "brink", "특성과 겪은 일이 저장된다")
	_check(a.display_name == "검은늑대", "바꾼 이름이 저장된다")
	var given := T.of(old)
	_check(given.size() == 2 and T.fits(given[1], [given[0]], CLS.ARCHER), "특성 없는 예전 저장의 용병은 처음 열 때 2개를 받는다 %s" % [given])
	save.apply(data)
	await _frames(3)
	_check(T.of(roster.get_mercenary("old_merc")) == given, "저장하지 않고 다시 열어도 같은 특성이다")
	save.apply(_through_disk(save.capture()))
	await _frames(3)
	_check(T.of(roster.get_mercenary("old_merc")) == given, "저장하고 다시 열어도 같은 특성이다")
	a = roster.get_mercenary(a.id)
	T.rename(self, a, "가나다라마바사아자차")
	_check(a.display_name == "가나다라마바사아", "이름은 8자까지")
	T.rename(self, a, "[b]\n카일")
	_check(a.display_name == "b카일", "글상자 표시 글자와 줄바꿈은 이름에 못 넣는다")
	T.rename(self, roster.get_mercenary("old_merc"), "b카일")
	_check(roster.get_mercenary("old_merc").display_name == "b카일", "같은 이름을 써도 된다")
	T.rename(self, a, "   ")
	_check(a.display_name == MercCandidates.name_of_look(MercSprite3D.look_for(a.id)), "비우면 원래 이름으로 돌아간다")
	roster._mercenaries.clear()


# ── 처음 특성의 행동 ─────────────────────────────────────────

func _first_traits() -> void:
	var foe := _foe(Vector3(2, 0, 0))
	var plain := _merc("quick_heal,sticky")
	var base := _hurt(plain, foe)
	_check(base == 100 and _took(plain, 100, foe) == 100, "능력치와 상관없는 특성은 피해를 바꾸지 않는다 (%d)" % base)
	_check(_took(_merc("tough,sticky"), 100, foe) == 85, "강인함: 덜 다친다")

	# 감싸는 사람
	var guard := _merc("guardian,sticky", Vector3(0, 0, 2))
	var hurt := _merc("quick_heal,sticky", Vector3(0, 0, 4))
	hurt.current_hp = 400
	_check(_took(hurt, 50, foe) == 0 and guard.current_hp == 950, "감싸는 사람: 옆의 다친 동료 대신 맞는다")
	_check(_took(hurt, 50, foe) == 50, "감싸는 사람: 잠깐 쉬었다가 다시 막는다")
	guard.traits.erase("_cover")
	guard.current_hp = 300
	_check(_took(hurt, 50, foe) == 50, "감싸는 사람: 자기도 위험하면 막지 못한다")
	var gone := _merc("tough,sticky")
	foe._target = gone
	gone.free()
	EnemyGrid3D.invalidate()
	guard.current_hp = 1000
	_check(guard._resolve_priority_target() == foe and T.kit(foe._target).is_empty(), "사라진 용병을 가리키는 적도 문제없이 노린다")
	await _clear()

	# 밤눈: 시야 밖(30칸)의 적을 먼저 알아챈다
	var far := _foe(Vector3(31, 0, 0))
	EnemyGrid3D.invalidate()
	_check(_merc("quick_heal,sticky")._resolve_priority_target() == null and _merc("night_eyes,sticky")._resolve_priority_target() == far, "밤눈: 남보다 먼 적을 알아챈다")
	await _clear()

	# 사냥꾼의 눈
	var near := _foe(Vector3(3, 0, 0))
	var weak := _foe(Vector3(10, 0, 0))
	weak.current_hp = 2000
	EnemyGrid3D.invalidate()
	var hunter := _merc("hunter_eye,sticky")
	_check(hunter._resolve_priority_target() == weak and _merc("tough,sticky")._resolve_priority_target() == near, "사냥꾼의 눈: 다친 적을 먼저 노린다")
	_check(_hurt(hunter, weak) == 125, "사냥꾼의 눈: 다친 적에게 더 아프다")

	# 용감함, 약골
	var brave := _merc("brave,sticky")
	var frail := _merc("quick_heal,frail")
	var pace := frail._get_move_speed()
	_check(_hurt(brave, near) == 100 and _hurt(frail, near) == 100, "멀쩡할 때는 용감함과 약골이 같다")
	brave.current_hp = 300
	frail.current_hp = 500
	_check(_hurt(brave, near) == 130, "용감함: 체력이 낮으면 강해진다")
	_check(_hurt(frail, near) == 80 and frail._get_move_speed() < pace * 0.9, "약골: 조금 다쳐도 약해지고 느려진다")

	# 싸움꾼, 신중한 사수, 난사광
	var brawler := _merc("quick_heal,brawler")
	_check(_hurt(brawler, near) == 120, "싸움꾼: 가까운 적에게 강하다")
	brawler.on_wall = true
	T.refresh(brawler)
	_check(brawler._get_attack_damage() == 75, "싸움꾼: 성벽 위에서는 약하다")
	var careful := _merc("quick_heal,careful", Vector3.ZERO, CLS.ARCHER)
	var rapid := _merc("quick_heal,rapid", Vector3.ZERO, CLS.ARCHER)
	_check(careful._get_attack_damage() == 135 and is_equal_approx(careful._get_attack_interval(), 1.3), "신중한 사수: 강하지만 느리다")
	var misses := 0
	for i in 1000:
		misses += 1 if T.fumbles(rapid, randf) else 0
	_check(is_equal_approx(rapid._get_attack_interval(), 0.7) and misses > 130 and misses < 270, "난사광: 빠르지만 가끔 빗나간다 (%d/1000)" % misses)
	var clumsy := _merc("quick_heal,clumsy")
	misses = 0
	for i in 1000:
		var hp := near.current_hp
		Runes3D.Combat.direct(Runes3D.Combat.action(clumsy, false), near, 1, null, Callable(), clumsy)
		misses += 1 if near.current_hp == hp else 0
	_check(misses > 70 and misses < 180, "덤벙댐: 평타가 가끔 빗나간다 (%d/1000)" % misses)
	await _clear()

	# 외톨이
	foe = _foe(Vector3(2, 0, 0))
	var loner := _merc("quick_heal,loner")
	_check(_hurt(loner, foe) == 125, "외톨이: 혼자면 강하다")
	_merc("tough,sticky", Vector3(0, 0, 3))
	_check(_hurt(loner, foe) == 100, "외톨이: 한 명까지는 괜찮다")
	_merc("tough,sticky", Vector3(0, 0, -3))
	_check(_hurt(loner, foe) == 88, "외톨이: 뭉치면 약하다")
	await _clear()

	# 피에 굶주림
	var thirsty := _merc("quick_heal,bloodthirst")
	var calm_wait := thirsty._get_attack_interval()
	var calm_sight := T.sight(thirsty)
	for i in 3:
		var prey := _foe(Vector3(2, 0, 0))
		prey.current_hp = 1
		thirsty._land_melee_basic(prey, 100)
	_check(thirsty._get_attack_interval() < calm_wait * 0.86 and thirsty.traits["_thirst"] == 3, "피에 굶주림: 잡을 때마다 빨라진다")
	_check(T.sight(thirsty) > calm_sight, "피에 굶주림: 더 멀리 쫓아간다")
	T.tick(thirsty, 9.0)
	_check(is_equal_approx(thirsty._get_attack_interval(), calm_wait), "피에 굶주림: 잠시 뒤 가라앉는다")
	await _clear()

	# 눈에 띔
	foe = _foe()
	var quiet := _merc("tough,sticky", Vector3(1.6, 0, 0))
	var bright := _merc("tough,conspicuous", Vector3(-3, 0, 0))
	_check(foe._find_nearby_mercenary() == bright and quiet != null, "눈에 띔: 적이 더 가까운 사람을 두고 먼저 노린다")
	await _clear()

	# 늦잠꾸러기
	time._phase = time.Phase.NIGHT
	time._elapsed = 0.0
	var lazy := _merc("tough,sleepyhead", Vector3.ZERO, CLS.SWORDSMAN, true)
	_foe(Vector3(6, 0, 0))
	await _frames(30)
	_check(lazy.traits.has("_nap") and lazy._target == null, "늦잠꾸러기: 밤이 시작돼도 자고 있다")
	lazy.order_move(lazy.global_position + Vector3(0, 0, 30))
	await _frames(20)
	_check(not lazy.traits.has("_nap") and lazy.velocity.length() > 0.1, "늦잠꾸러기: 명령하면 바로 일어난다")
	time._elapsed = 60.0
	_check(not _merc("tough,sleepyhead").traits.has("_nap"), "늦잠꾸러기: 밤이 한참 지나 도착하면 자지 않는다")
	time._phase = time.Phase.DAY
	await _clear()


func _morning_traits() -> void:
	var quick := _data("quick_heal,sticky", CLS.SWORDSMAN, 100)
	MercCare3D.set_hp(quick, 40)
	T.morning(self, [quick], 3)
	_check(MercCare3D.hp(quick) == 60, "빠른 회복: 아침에 더 낫는다 (%d)" % MercCare3D.hp(quick))
	var fat := _data("tough,glutton")
	for id in res.FOOD_DEFS:
		if res.get_food(id) > 0:
			res.remove_food(id, res.get_food(id))
	res.add("stew", 5)
	T.morning(self, [fat], 3)
	_check(res.get_food("stew") == 4 and T.set_of(fat)["_fed"] == 1 and is_equal_approx(T.power(T.set_of(fat), 1.0, -1, false), T.N.fed), "대식가: 한 사람 몫을 더 먹고 강해진다")
	res.remove_food("stew", 4)
	res.add("berry", 1)
	T.morning(self, [fat], 4)
	_check(res.get_food("berry") == 1 and T.power(T.set_of(fat), 1.0, -1, false) < 1.0, "대식가: 배를 못 채우면 약해진다(모자란 식량은 건드리지 않음)")
	var thief := _data("tough,sticky")
	var took := 0
	var twice := true
	for day in 200:
		var left := T.pocket(self, [thief], {"gold": 100, "herb": 2}, day)
		twice = twice and left == T.pocket(self, [thief], {"gold": 100, "herb": 2}, day)
		took += 1 if left.gold == 85 else 0
	_check(took > 45 and took < 95 and twice, "손버릇이 나쁨: 가끔 골드만 슬쩍하고 다시 열어도 같다 (%d/200)" % took)
	var dreamer := _data("tough,loner", CLS.SWORDSMAN, 100, "nightmare")
	var tired := 0
	for day in 200:
		dreamer.remove_meta(MercCare3D.FATIGUE)
		T.morning(self, [dreamer], day)
		tired += 1 if MercCare3D.is_fatigued(dreamer) else 0
	_check(tired > 35 and tired < 85, "악몽: 가끔 아침에 피로가 남는다 (%d/200)" % tired)


# ── 게임 중 특성의 행동 ──────────────────────────────────────

func _later_traits() -> void:
	var foe := _foe(Vector3(2, 0, 0))
	var rock := _merc("quick_heal,last_stand")
	_took(rock, 5000, foe)
	_check(rock.alive and rock.current_hp == 1 and _took(rock, 5000, foe) == 0, "끝까지 버팀: 쓰러질 공격을 한 번 버티고 잠시 다치지 않는다")
	T.tick(rock, 3.0)
	_took(rock, 5000, foe)
	_check(not rock.alive, "끝까지 버팀: 한 밤에 한 번뿐이다")
	_check(_hurt(_merc("quick_heal,reckless"), foe) == 120 and _took(_merc("quick_heal,reckless"), 100, foe) == 115, "몸을 안 사림: 강하고 더 다친다")
	var elite := _foe(Vector3(2, 0, 1), "elite")
	_check(_hurt(_merc("quick_heal,giant_slayer"), elite) == 125 and _hurt(_merc("quick_heal,giant_slayer"), foe) == 100, "거인 사냥꾼: 정예와 보스에게만 강하다")
	var ghost := _ghost("", Vector3(2, 0, -1))
	_check(_hurt(_merc("quick_heal,ghost_hunter"), ghost) == 130 and _hurt(_merc("quick_heal,ghost_fear"), ghost) == 75, "망령 사냥꾼과 공포증")
	ghost = _ghost("", Vector3(2, 0, -1))
	_check(_took(_merc("quick_heal,ghost_fear"), 100, ghost) == 120, "망령 공포증: 망령에게 더 다친다")
	var imp := _foe(Vector3(-2, 0, 0), "common", "flame_imp")
	_check(_took(_merc("quick_heal,fire_proof"), 100, imp) == 50 and _took(_merc("quick_heal,fire_fear"), 100, imp) == 130, "불에 익숙함과 불 공포증")
	var singed := _merc("quick_heal,fire_proof")
	Runes3D.burn(singed, 100, 1.0)
	await create_timer(1.3).timeout
	_check(singed.current_hp == 950, "불에 익숙함: 화상도 덜 아프다 (%d)" % singed.current_hp)
	var pyro := _merc("quick_heal,pyromaniac")
	for i in 60:
		pyro._land_melee_basic(foe, 1)
	_check(foe.has_node("RuneBurn"), "방화광: 평타가 가끔 불을 붙인다")
	await _clear()

	var calm := _merc("quick_heal,calm")
	var foes := [_foe(Vector3(2, 0, 0)), _foe(Vector3(-2, 0, 0))]
	_check(_took(calm, 100, foes[0]) == 100, "침착함: 적이 적으면 그대로")
	_foe(Vector3(0, 0, 2))
	_check(_took(calm, 100, foes[0]) == 70, "침착함: 둘러싸이면 덜 다친다")
	await _clear()

	# 자만함: 가까운 잡졸을 두고 멀리 있는 강한 적에게
	_foe(Vector3(5, 0, 0))
	var chief := _foe(Vector3(33, 0, 0), "elite")
	EnemyGrid3D.invalidate()
	_check(_merc("quick_heal,arrogant")._resolve_priority_target() == chief, "자만함: 강한 적에게 먼저 달려든다")
	var boss_ordered := _merc("quick_heal,arrogant")
	boss_ordered.order_hold()
	_check(boss_ordered._drafted_auto_target() != chief, "자만함: 자리를 지키라고 하면 멀리 가지 않는다")
	await _clear()

	# 겁쟁이
	var foe2 := _foe(Vector3(2, 0, 0))
	var coward := _merc("quick_heal,coward", Vector3.ZERO, CLS.SWORDSMAN, true)
	coward.order_attack(foe2)
	await _frames(5)
	_took(coward, 750, foe2)
	var from := coward.global_position
	await _frames(60)
	_check(coward.traits.has("_flee") and WorldCoords3D.distance_xz(from, coward.global_position) > 3.0 and coward._order_target == foe2, "겁쟁이: 명령 중에도 잠깐 도망친다 (%.1f)" % WorldCoords3D.distance_xz(from, coward.global_position))
	T.tick(coward, 0.0)
	coward.traits["_flee"] = 0.01
	await _frames(30)
	_check(not coward.traits.has("_flee") and coward._target == foe2, "겁쟁이: 곧 돌아와 명령을 따른다")
	_took(coward, 10, foe2)
	_check(not coward.traits.has("_flee"), "겁쟁이: 한 밤에 한 번뿐이다")
	await _clear()

	# 일반 병사는 아무것도 바뀌지 않는다
	var soldier: MercenaryActor3D = load("res://scenes/mercenary_3d.tscn").instantiate()
	soldier.merc_data = MercenaryData.new("squad_soldier_x", "병사")
	soldier.position = Vector3(-900, 0, 400)
	world.add_child(soldier)
	soldier.set_physics_process(false)
	_check(soldier.traits.is_empty() and Runes3D.Combat.action(soldier, true).is_empty() and _took(soldier, 30) == 30, "일반 병사는 특성이 없다")
	await _clear()


# ── 겪은 일과 발현 ───────────────────────────────────────────

func _awakening() -> void:
	var foe := _foe(Vector3(2, 0, 0))
	var m := _merc("quick_heal,sticky")
	_took(m, 850, foe)
	_check(not m.merc_data.has_meta(T.EVENTS), "많이 다쳐도 아슬아슬하지 않으면 기록되지 않는다")
	_took(m, 50, foe)
	_check(str(m.merc_data.get_meta(T.EVENTS, "")) == "brink", "죽을 뻔한 일이 기록된다")
	var ghost := _ghost("", Vector3(2, 0, 1))
	m = _merc("quick_heal,sticky")
	_took(m, 200, ghost)
	_took(m, 150, ghost)
	_check("ghost" in str(m.merc_data.get_meta(T.EVENTS, "")), "망령에게 크게 다친 일이 기록된다")
	var boss := _foe(Vector3(2, 0, 2), "boss")
	boss.current_hp = 5
	m = _merc("quick_heal,sticky")
	m._land_melee_basic(boss, 100)
	_check(str(m.merc_data.get_meta(T.EVENTS, "")) == "boss", "보스를 마무리한 일이 기록된다")
	var friend := _merc("tough,sticky", Vector3(0, 0, 3))
	_took(friend, 9999, foe)
	_check("loss" in str(m.merc_data.get_meta(T.EVENTS, "")), "옆에서 동료가 죽은 일이 기록된다")
	await _clear()

	var nights := 0
	var got := {3: 0, 4: 0}
	var spread := {}
	var repeat := true
	for day in 4000:
		var a := _data("quick_heal,sticky")
		a.id = "solo"
		a.set_meta(T.EVENTS, "brink,ghost,fire,loss,boss")
		var open := 3 if day % 2 == 0 else 4
		if open == 4:
			a.set_meta(T.GAINED, "coward")
		var won := T.awaken([a], day)
		nights += 1
		if not won.is_empty():
			got[open] += 1
			spread[won.id] = int(spread.get(won.id, 0)) + 1
			if open == 4 and T.is_bad(won.id):
				repeat = false
		_check_quiet(not a.has_meta(T.EVENTS), "겪은 일은 아침에 지워진다")
	print("AWAKEN 세 번째 %.1f%% 네 번째 %.1f%% %s" % [got[3] / 20.0, got[4] / 20.0, spread])
	_check(absf(got[3] / 2000.0 - T.N.third) < 0.04 and absf(got[4] / 2000.0 - T.N.fourth) < 0.03, "발현 확률: 세 번째가 네 번째보다 잦다")
	_check(repeat, "게임 중 나쁜 특성은 한 사람에 하나까지")
	_check(spread.size() == 12, "발현 특성 12종이 모두 나온다 (%d)" % spread.size())

	var most := 0
	for day in 300:
		var team := []
		for i in 6:
			var one := _data("quick_heal,sticky")
			one.id = "team%d" % i
			one.set_meta(T.EVENTS, "brink")
			team.append(one)
		T.awaken(team, day)
		most = maxi(most, team.filter(func(x): return not T.gained(x).is_empty()).size())
	_check(most == 1, "하룻밤에 한 명까지만 생긴다 (%d)" % most)

	var full := _data("quick_heal,sticky", CLS.SWORDSMAN, 100, "calm")
	full.set_meta(T.LOST, 1)
	var none := true
	for day in 300:
		full.set_meta(T.EVENTS, "brink")
		none = none and T.awaken([full], day).is_empty()
	_check(none, "치료로 비운 자리에는 다시 생기지 않는다")

	var fewer := 0
	var even := 0
	for day in 3000:
		var a := _data("quick_heal,sticky")
		a.id = "x"
		a.set_meta(T.EVENTS, "brink")
		var b := _data("quick_heal,sticky", CLS.SWORDSMAN, 100, "reckless")
		fewer += 1 if T.awaken([a, b], day).get("id", "") == "reckless" else 0
		a = _data("quick_heal,sticky")
		a.id = "x"
		a.set_meta(T.EVENTS, "brink")
		even += 1 if T.awaken([a], day).get("id", "") == "reckless" else 0
	_check(fewer < even * 0.65, "다른 용병이 가진 특성은 덜 나온다 (%d < %d)" % [fewer, even])

	# 저장을 다시 불러와도 같은 결과: 같은 아침을 두 번 맞는다
	var same := true
	for day in 200:
		var results := []
		for turn in 2:
			var a := _data("quick_heal,sticky")
			a.id = "reload"
			a.set_meta(T.EVENTS, "brink,loss")
			results.append(T.awaken([a], day).get("id", ""))
		same = same and results[0] == results[1]
	_check(same, "저장을 다시 불러와도 발현 결과가 같다")


var _quiet_bad := 0
func _check_quiet(ok: bool, message: String) -> void:
	if not ok:
		_quiet_bad += 1
		if _quiet_bad == 1:
			_check(false, message)


# ── 망령 ─────────────────────────────────────────────────────

func _haunting() -> void:
	var foe := _foe(Vector3(2, 0, 0))
	var fallen := _merc("tough,bloodthirst")
	fallen.merc_data.set_meta(T.GAINED, "last_stand")
	fallen.traits = T.set_of(fallen.merc_data)
	fallen.merc_data.display_name = "검은늑대"
	_took(fallen, 99999, foe)
	_check(fallen.alive, "버티는 용병은 한 번 산다")
	fallen.traits.erase("_stand")
	_took(fallen, 99999, foe)
	var ledger := root.get_node("DeathLedger")
	var record: DeathRecord = null
	for r in ledger.get_pending_records():
		if r.source_uid == fallen.merc_data.id:
			record = r
	_check(record != null and record.display_name == "검은늑대" and str(record.metadata.get("traits", "")) == "tough,bloodthirst,last_stand", "사망 기록에 바꾼 이름과 특성이 남는다")
	time._phase = time.Phase.NIGHT
	var mix := get_first_node_in_group("ghost_spawn_mix")
	mix.spawn_ghost_mix(world, Vector3(-900, 0, 430), [], Vector3.ZERO, "west")
	var ghost: GhostActor3D = null
	for g in get_nodes_in_group("ghosts_3d"):
		if g.source_uid == fallen.merc_data.id:
			ghost = g
	time._phase = time.Phase.DAY
	_check(ghost != null and ghost.traits.has("tough") and ghost.traits.has("last_stand"), "망령은 생전 특성을 그대로 갖고 나온다")
	if ghost != null:
		ghost.set_physics_process(false)
		var label: Label3D = ghost.get_node("Visual/IdentityLabel")
		var traits_text: String = ghost.get_node("Visual/TraitLabel").text
		_check(label.text == "검은늑대" and "강인함" in traits_text and "끝까지 버팀" in traits_text, "망령 머리 위에 이름과 특성이 보인다 (%s / %s)" % [label.text, traits_text.replace("\n", " / ")])
		var plain := _merc("quick_heal,sticky")
		var before := ghost.current_hp
		plain._land_melee_basic(ghost, 100)
		_check(before - ghost.current_hp == 85, "망령의 강인함도 덜 다친다")
		ghost.take_damage_from(99999, plain)
		_check(ghost.alive and ghost.current_hp == 1, "망령도 한 번 버틴다")
	await _clear()

	var target := _merc("quick_heal,sticky")
	_check(_took(target, 100, _ghost("reckless")) == 120, "몸을 안 사린 망령은 더 아프다")
	_check(_took(target, 100, _ghost("tough")) == 100, "보통 망령")
	_ghost("ghost_fear", Vector3(3, 0, 0))
	_check(_took(target, 100, _ghost("tough")) == 120, "망령 공포증 망령은 곁의 망령을 강하게 한다")
	await _clear()
	var strong := _merc("tough,sticky", Vector3(12, 0, 0))
	strong.merc_data.attack_damage = 900
	var close := _merc("tough,sticky", Vector3(6, 0, 0))
	var slayer := _ghost("giant_slayer")
	_check(slayer._aggro_mercenary() == strong and close != null and slayer._chases(), "거인 사냥꾼 망령은 가장 강한 용병을 노린다")
	var scared := _ghost("coward")
	scared.take_damage_from(750, close)
	_check(scared.is_fleeing(), "겁쟁이 망령은 도망친다")
	T.tick(scared, 6.0)
	_check(not scared.is_fleeing(), "겁쟁이 망령은 다시 온다")
	var fire := _merc("quick_heal,sticky")
	fire._vfx_look = "m1_lighter"
	var burnt := _ghost("fire_fear")
	fire._land_melee_basic(burnt, 100)
	_check(burnt.max_hp - burnt.current_hp == 130 and burnt.is_fleeing(), "불 공포증 망령은 불에 약하고 피한다")
	# 훔치기
	for id in res.FOOD_DEFS:
		if res.get_food(id) > 0:
			res.remove_food(id, res.get_food(id))
	res.add("stew", 20)
	res.add("gold", 100)
	var gold: int = res.get_amount("gold")
	var thief := _ghost("glutton,sticky")
	thief._on_attack_visual(close)
	thief._on_attack_visual(close)
	_check(res.get_amount("gold") == gold - 15 and res.get_food("stew") == 12 and thief.is_fleeing(), "훔치는 망령은 한 번만 훔쳐 달아난다")
	thief.take_damage_from(99999, close)
	_check(res.get_amount("gold") == gold and res.get_food("stew") == 20, "쓰러뜨리면 되찾는다")
	await _clear()


# ── 던전 ─────────────────────────────────────────────────────

func _panel_unit(traits: String, hp := 100, front := true) -> Dictionary:
	return {"merc_id": "p", "name": "가", "hp": hp, "max_hp": 100, "dmg": 10, "interval": 1.0, "ranged": false, "healer": false, "front": front,
		"potions": [], "runes": [], "skills": [], "traits": T.parse(traits)}


func _dungeon() -> void:
	var foe := {"name": "적", "hp": 1000, "dmg": 10, "interval": 1.0, "ranged": false, "must_defeat": true}
	var battle := DungeonPanelBattle.new()
	battle.setup([_panel_unit("tough,giant_slayer"), _panel_unit("quick_heal,last_stand"), _panel_unit("quick_heal,coward")], [foe], 7)
	battle._damage(battle.enemies[0], battle.party[0], 20)
	_check(battle.party[0].hp == 83, "던전: 강인함")
	battle._damage(battle.party[0], battle.enemies[0], 100)
	_check(battle.enemies[0].hp == 875, "던전: 거인 사냥꾼은 우두머리에게 강하다")
	_check(not battle._damage(battle.enemies[0], battle.party[1], 500) and battle.party[1].alive and battle.party[1].hp == 1, "던전: 끝까지 버팀")
	battle._damage(battle.enemies[0], battle.party[2], 75)
	_check(battle.party[2].front == false, "던전: 겁쟁이는 뒷줄로 물러난다")
	battle._damage(battle.party[0], battle.enemies[0], 9999)
	_check(battle.party[0].trait_events.has("boss") and battle.party[1].trait_events.has("brink"), "던전에서 겪은 일도 모인다")
	var plain := DungeonPanelBattle.new()
	plain.setup([_panel_unit(""), _panel_unit("")], [foe], 7)
	plain.step(20.0)
	_check(plain.elapsed > 0.0, "특성이 없는 유닛도 그대로 싸운다")
	var drops := 0
	for day in 1000:
		drops += 1 if T.drops_tear("ne_crypt", day) else 0
	_check(drops > 150 and drops < 250 and not range(200).any(func(d): return T.drops_tear("ne_ruins", d)), "눈물은 가장 깊은 던전에서만 드물게 나온다 (%d/1000)" % drops)


# ── 치료 ─────────────────────────────────────────────────────

func _healing() -> void:
	roster._mercenaries.clear()
	var m := _data("tough,clumsy", CLS.SWORDSMAN, 100, "coward")
	m.level = 3
	m.set_defense_zone(MercenaryData.DefenseZone.WEST)
	roster.add_mercenary(m)
	if res.get_amount(T.TEAR) > 0:
		res.spend(T.TEAR, res.get_amount(T.TEAR))
	_check(not T.knows_tear(self), "재료를 얻기 전에는 치료 메뉴를 모른다")
	_check(T.curable(m) == ["coward"], "싸우며 얻은 나쁜 특성만 고칠 수 있다(타고난 것은 안 됨)")
	res.add(T.TEAR, 1)
	res.add("gold", 1000)
	_check(T.knows_tear(self), "재료를 얻으면 메뉴가 보인다")
	var gold: int = res.get_amount("gold")
	_check(T.start_cure(self, m, "clumsy") != "" and T.start_cure(self, m, "coward") == "", "맡기기")
	_check(res.get_amount(T.TEAR) == 0 and res.get_amount("gold") == gold - 120, "재료 1개와 골드를 낸다")
	_check(T.start_cure(self, m, "coward") != "" and res.get_amount("gold") == gold - 120, "두 번 맡겨도 한 번만 낸다")
	_check(T.cancel_cure(self, m) and res.get_amount(T.TEAR) == 1 and res.get_amount("gold") == gold and T.gained(m) == ["coward"], "취소하면 모두 돌려받고 특성은 그대로다")
	_check(not T.cancel_cure(self, m) and res.get_amount(T.TEAR) == 1, "두 번 취소해도 한 번만 돌려받는다")
	T.start_cure(self, m, "coward")
	var save: Node = current_scene.find_child("SaveGame3D", true, false)
	save.apply(_through_disk(save.capture()))
	await _frames(3)
	m = roster.get_mercenary(m.id)
	_check(T.in_cure(m) and res.get_amount(T.TEAR) == 0, "입원 중에 저장하고 열어도 그대로다")
	_check(MercCare3D.busy_reason(m) != "" and root.get_node("VillageCare").bath_block(m.id) != "", "입원 중에는 원정과 목욕을 못 한다")
	time._phase = time.Phase.NIGHT
	var night := get_first_node_in_group("mercenary_roster_3d")
	night.spawn_night_actors()
	_check(night.get_actor(m.id) == null, "입원 중에는 밤에도 싸우지 않는다")
	time._phase = time.Phase.DAY
	T.morning(self, [m], 10)
	_check(T.in_cure(m) and not T.can_cancel(m), "하룻밤이 지나면 취소할 수 없다")
	T.morning(self, [m], 11)
	_check(not T.in_cure(m) and T.gained(m).is_empty() and int(m.get_meta(T.LOST)) == 1 and T.of(m) == ["tough", "clumsy"], "퇴원하면 특성이 사라지고 자리는 빈 채로 남는다")
	_check(T.knows_tear(self), "재료를 다 써도 메뉴는 남는다")
	time._phase = time.Phase.NIGHT
	night.spawn_night_actors()
	_check(night.get_actor(m.id) != null, "퇴원하면 다시 싸운다")
	night.despawn_night_actors()
	time._phase = time.Phase.DAY
	roster._mercenaries.clear()


func _run() -> void:
	time = root.get_node("GameTime")
	time.set_auto_advance(false)
	roster = root.get_node("MercenaryRoster")
	res = root.get_node("VillageResources")
	var game: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await _frames(40)
	world = get_first_node_in_group("world3d")
	_rules()
	await _saving()
	await _first_traits()
	_morning_traits()
	await _later_traits()
	await _awakening()
	await _haunting()
	_dungeon()
	await _healing()
	print("RESULT merc_traits_3d_test checks=%d failures=%d" % [checks, failures])
	quit(0 if failures == 0 else 1)
