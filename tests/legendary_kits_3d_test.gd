extends SceneTree

## 레전더리 후보 네 명의 새 기술 16개: 레벨별 배정, 발동 조건, 수치, 연계, 정지·정리.
const E := preload("res://scripts/element_skills_3d.gd")
const K := preload("res://scripts/legendary_kits_3d.gd")
const F := preload("res://scripts/legendary_fields_3d.gd")
const RANKS := preload("res://scripts/skill_ranks_3d.gd")
const MERC := preload("res://scenes/mercenary_3d.tscn")
const FOE := preload("res://scenes/enemy_3d.tscn")
const CLASS := MercenaryData.MercClass
const STATE := MercenaryActor3D.MercState
const ROLE := MonsterRoles3D.Role
const HERE := Vector3(8, 0, 8)
const X := Vector3.RIGHT
const Z := Vector3.BACK
const KITS := {
	"harna": ["axe_legend_ranks", "axe_legend_lead", "axe_legend_beat", "axe_legend_reply", "axe_iron_standard"],
	"neb": ["dagger_legend_footfall", "dagger_legend_cross", "dagger_legend_ankle", "dagger_legend_turned", "dagger_legend_decoy"],
	"orbin": ["bow_legend_read", "bow_legend_heel", "bow_legend_guide", "bow_legend_survey", "bow_legend_cordon"],
	"noxia": ["s_moon_needle", "s_tack", "s_knot", "s_dark_seam", "s_eclipse_suture"],
}


class Trial extends MercenaryActor3D:
	var kit := ""

	func _ground_skill_slots() -> Array:
		var slots: Array = []
		for entry in kit.split(",", false):   # "id" 또는 단계를 붙인 "id:3"
			var id := entry.get_slice(":", 0)
			slots.append({"id": id, "def": RANKS.def_at(id, int(entry.get_slice(":", 1))) if entry.contains(":") else E.SKILLS[id]})
		return slots


class TrialFoe extends EnemyActor3D:
	var hits: Array[int] = []

	func _receive_hp(amount: int) -> void:
		var before := current_hp
		super(amount)
		if current_hp < before:
			hits.append(before - current_hp)


var scene: Node3D
var clock
var checks := 0
var failures := 0
var seq := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	clock = root.get_node("GameTime")
	clock.set_auto_advance(false)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 60
	camera.position = HERE + Vector3(34, 34, 0)
	camera.rotation_degrees = Vector3(-45, 90, 0)
	root.add_child(camera)
	await _ticks(3)
	_catalog()
	await _harna()
	await _neb()
	await _orbin()
	await _noxia()
	await _upkeep()
	clock.set_time_scale(1.0)
	scene.free()
	camera.free()
	root.get_node("AudioManager").stop_one_shots()
	await _ticks(10)
	await create_timer(0.1, true, false, true).timeout
	print("LEGENDARY_KITS checks=%d failures=%d" % [checks, failures])
	quit(0 if failures == 0 else 1)


func _check(ok: bool, label: String, seen: Variant = "") -> void:
	checks += 1
	if not ok:
		failures += 1
	print(("PASS " if ok else "FAIL ") + label + ("" if ok else "  ← " + str(seen)))


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _reset() -> void:
	if is_instance_valid(scene):
		scene.free()
	scene = Node3D.new()
	root.add_child(scene)
	var ground := StaticBody3D.new()
	ground.collision_layer = CollisionLayers3D.GROUND
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(200, 1, 200)
	ground.add_child(shape)
	ground.position = Vector3(0, -0.5, 0)
	scene.add_child(ground)
	EnemyGrid3D.invalidate()


func _merc(at: Vector3, role: int, kit := "") -> Trial:
	seq += 1
	var data := MercenaryData.new("lk_%d" % seq, "레전더리 시험", role)
	data.level = 10
	data.max_hp = 1200
	data.attack_damage = 100
	data.attack_interval = 4.0
	MercSprite3D.assign_look(data.id, "legend_trial")
	var actor := MERC.instantiate()
	actor.set_script(Trial)
	actor.kit = kit
	actor.merc_data = data
	actor.model_look = "dagger_shadow_scout"
	actor.position = at
	scene.add_child(actor)
	actor.set_physics_process(false)
	actor.defense_point = HERE
	actor.state = STATE.ATTACK
	return actor


func _foe(at: Vector3, hp := 5000) -> TrialFoe:
	var e := FOE.instantiate()
	e.set_script(TrialFoe)
	e.position = at
	e.records_death = false
	MonsterRoles3D.apply(e, ROLE.CHARGER)
	e.max_hp = hp
	scene.add_child(e)
	e.current_hp = hp
	e.set_physics_process(false)
	EnemyGrid3D.invalidate()
	return e


func _duo(at: Vector3, foe: TrialFoe) -> Trial:
	var ally := _merc(at, CLASS.SWORDSMAN)
	ally._target = foe
	return ally


func _act(actor: Trial, foe: Node = null) -> void:
	if foe != null:
		actor._target = foe
	EnemyGrid3D.invalidate()
	actor._attack_cd = 0.0
	actor._attack_step()


## 후열을 쫓는 중인 적: 원거리 용병을 노리고 사거리 밖에서 다가온다.
func _pursue(foe: TrialFoe, prey: Trial) -> void:
	foe.state = EnemyActor3D.EnemyState.ATTACK
	foe._target = prey
	foe._aggro = true
	foe._attack_cd = 0.0
	foe.velocity = (prey.global_position - foe.global_position).normalized() * 5.0


func _catalog() -> void:
	for sample in [
		["banner_harna", CLASS.WARRIOR, KITS.harna],
		["feather_orbin", CLASS.ARCHER, KITS.orbin],
		["polearm_lancer", CLASS.LANCER, ["sword_mastery", "sword_lunge", "sword_pommel", "arms_focus", "sword_pierce"]],
	]:
		var merc := MercenaryData.new("unlock_" + str(sample[0]), sample[0], sample[1])
		MercSprite3D.assign_look(merc.id, sample[0])
		for level in range(1, 11):
			merc.level = level
			var count := [1, 3, 5, 7, 10].filter(func(lv): return lv <= level).size()
			_check(E.unlocked(merc).map(func(slot): return slot.id) == sample[2].slice(0, count), "%s Lv.%d 실제 해금" % [sample[0], level])
		MercSprite3D.assigned_looks.erase(merc.id)
	for who in KITS:
		for i in 5:
			var id: String = KITS[who][i]
			var def: Dictionary = E.SKILLS.get(id, {})
			_check(def.get("tier") == "unique" and str(def.get("note", "")) != "" and (def.get("kind") == "passive") == (E.SLOT_KINDS[i] == "passive"), "%s %d번 칸 종류와 설명" % [who, i + 1])
			var used := E.LOOK_SKILLS.values().any(func(t): return t.values().has(id)) \
				or E.CLASS_LOADOUTS.values().any(func(t): return t.values().any(func(ids): return ids.has(id)))
			_check(used == (who in ["harna", "orbin"]), id + " 레벨 해금 구성 여부")
			if E.SLOT_KINDS[i] == "active" and i < 4:
				_check(not SoundBank.get_def(E.sound_id(def)).is_empty(), id + " 효과음 지정")
	for element in E.ELEMENT_NAMES:
		for tier in ["basic", "mid", "high"]:
			_check(not E.pool(element, tier).any(func(id): return "legend" in id or id in KITS.noxia), "공용 칸에 섞이지 않음 %s %s" % [element, tier])


func _harna() -> void:
	_reset()
	await _ticks(3)
	var foe := _foe(HERE - Z * 3.0)
	var hero := _merc(HERE, CLASS.WARRIOR, "axe_legend_lead")
	_act(hero, foe)
	_check(foe.hits == [160] and not E.is_stunned(foe), "선두의 일격 혼자 1.6배, 경직 없음", foe.hits)
	_check(is_equal_approx(hero._skill_cds.axe_legend_lead, 6.0) and hero.last_skill == "선두의 일격", "재사용 6초")
	_act(hero, foe)
	_check(foe.hits == [160, 100], "재사용 중에는 평타", foe.hits)
	var ally := _duo(HERE - Z * 3.0 + X * 3.0, foe)
	hero._skill_cds.clear()
	_act(hero, foe)
	_check(foe.hits.back() == 210 and E.is_stunned(foe), "협공 2.1배와 경직", foe.hits)
	hero.kit = "axe_legend_ranks"
	_act(hero, foe)
	_check(foe.hits.back() == 106, "동료 한 명에 평타 +6%", foe.hits)
	for i in 4:
		var other := _foe(HERE + X * (4.0 + i) + Z * 5.0)
		_duo(HERE + X * (4.0 + i) + Z * 2.5, other)
	_act(hero, foe)
	_check(foe.hits.back() == 118, "동료가 많아도 최대 +18%", foe.hits)
	ally.state = STATE.RETREAT
	_check(not K.comrades(hero, 8.0).has(ally), "후퇴하는 동료는 세지 않음")

	_reset()
	await _ticks(3)
	foe = _foe(HERE - Z * 3.0)
	hero = _merc(HERE, CLASS.WARRIOR, "axe_legend_lead,axe_legend_beat,axe_legend_reply")
	hero._skill_cds = {"axe_legend_lead": 6.0}
	_act(hero, foe)
	_check(foe.hits == [100] and not hero._skill_cds.has("axe_legend_beat"), "동료가 없으면 박자 대신 평타", foe.hits)
	var allies: Array[Trial] = []
	for i in 3:
		var side := _foe(HERE + X * (4.0 + i * 2.5) + Z * 5.0)
		allies.append(_duo(HERE + X * (4.0 + i * 2.5) + Z * 2.0, side))
	allies[0]._attack_cd = 0.75
	allies[1]._attack_cd = 1.0
	allies[2]._attack_cd = 0.8
	_act(hero, foe)
	_check(foe.hits.back() == 90 and is_equal_approx(allies[1]._attack_cd, 0.7) and is_equal_approx(allies[2]._attack_cd, 0.5), "박자 맞추기 0.9배와 두 동료 0.3초 단축", foe.hits)
	_check(allies[0]._attack_cd == 0.75, "준비에 들어갈 동료는 그대로")
	hero._skill_cds.axe_legend_lead = 6.0
	_act(allies[0])
	_check(hero._skill_cds.axe_legend_lead == 6.0, "신호를 받지 않은 동료의 공격은 무관")
	_act(allies[1])
	_check(is_equal_approx(hero._skill_cds.axe_legend_lead, 4.5), "응답 한 번에 1.5초 감소", hero._skill_cds)
	_act(allies[1])
	_check(is_equal_approx(hero._skill_cds.axe_legend_lead, 4.5), "같은 신호에 두 번 응답하지 않음")
	await _ticks(245)
	_act(allies[2])
	_check(is_equal_approx(hero._skill_cds.axe_legend_lead, 4.5), "4초가 지난 응답은 무효")
	hero.kit += ",axe_iron_standard"
	hero._skill_cds = {"axe_legend_lead": 6.0, "axe_legend_beat": 9.0}
	for ally2 in allies:
		ally2._attack_cd = 2.0
	_act(hero, foe)
	_check(hero.last_skill == "철기 군령", "다섯째 칸은 기존 철기 군령", hero.last_skill)
	_act(allies[0])
	_act(allies[1])
	_check(is_equal_approx(hero._skill_cds.axe_legend_lead, 3.0), "철기 군령에도 두 동료가 응답", hero._skill_cds)


func _neb() -> void:
	_reset()
	await _ticks(3)
	var foe := _foe(HERE - Z * 3.0)
	var hero := _merc(HERE, CLASS.ROGUE, "dagger_legend_cross")
	var archer := _merc(HERE + X * 12.0, CLASS.ARCHER)
	foe._target = hero
	_act(hero, foe)
	_check(foe.hits == [110], "엇갈린 칼끝 앞쪽 1.1배", foe.hits)
	await _ticks(23)
	_check(foe.hits == [110, 60], "마주 본 적에게 뒤쪽 0.6배", foe.hits)
	foe._target = archer
	hero._skill_cds.clear()
	_act(hero, foe)
	await _ticks(23)
	_check(foe.hits == [110, 60, 110, 110], "다른 아군을 노리는 적에게 뒤쪽 1.1배", foe.hits)
	hero.kit = "dagger_legend_footfall"
	foe.state = EnemyActor3D.EnemyState.ATTACK
	_act(hero, foe)
	_check(foe.hits.back() == 125, "후열을 노리는 적에게 +25%", foe.hits)
	foe._target = hero
	_act(hero, foe)
	_check(foe.hits.back() == 100, "네브를 노리는 적에게는 보너스 없음", foe.hits)
	foe._target = archer
	hero.kit = "dagger_legend_cross"
	hero._skill_cds.clear()
	_act(hero, foe)
	hero.alive = false
	var count := foe.hits.size()
	await _ticks(25)
	_check(foe.hits.size() == count, "시전자가 쓰러지면 그림자 칼도 사라짐", foe.hits)

	_reset()
	await _ticks(3)
	foe = _foe(HERE - Z * 3.0)
	hero = _merc(HERE, CLASS.ROGUE, "dagger_legend_cross,dagger_legend_ankle,dagger_legend_turned")
	hero._skill_cds = {"dagger_legend_cross": 5.0}
	archer = _merc(HERE + X * 11.0 + Z * 2.0, CLASS.ARCHER)
	foe._target = hero
	_act(hero, foe)
	_check(foe.hits == [100] and not hero._skill_cds.has("dagger_legend_ankle"), "추격자가 없으면 평타", foe.hits)
	var far := _foe(HERE + X * 2.0 - Z * 7.0)
	var close := _foe(HERE + X * 9.0 - Z * 4.0)
	for e in [far, close]:
		_pursue(e, archer)
	_check(close.decoy_pursuit_target() == archer, "추격 상황 준비")
	_act(hero, foe)
	_check(hero.last_skill == "발목 그림자" and close.hits.is_empty(), "그림자가 닿기 전에는 피해 없음", hero.last_skill)
	await _ticks(12)
	_check(close.hits == [80] and close.is_eclipse_bound() and not far.is_eclipse_bound(), "후열에 먼저 닿을 하나만 묶임", close.hits)
	_check(K.marked(close, K.TURNED), "묶인 적은 등을 보임")
	close.global_position = HERE + X * 3.0
	close._target = hero
	hero._skill_cds.dagger_legend_cross = 0.0
	hero._skill_cds.dagger_legend_ankle = 9.0
	_act(hero, foe)
	_check(close.hits == [80, 110] and foe.hits == [100], "등을 보인 적을 먼저 찌름", [close.hits, foe.hits])
	await _ticks(23)
	_check(close.hits == [80, 110, 154], "뒤쪽 칼 1.1배에 40% 추가", close.hits)
	_check(not K.marked(close, K.TURNED), "표식은 한 번만 쓴다")
	_check(close.is_eclipse_bound(), "0.9초가 지나기 전에는 묶여 있음")
	await _ticks(32)
	_check(not close.is_eclipse_bound(), "0.9초 뒤 이동 가능")


func _orbin() -> void:
	_reset()
	await _ticks(3)
	var hero := _merc(HERE, CLASS.ARCHER, "bow_legend_heel")
	var lead := _foe(HERE - Z * 9.0)
	var tail := _foe(HERE - Z * 13.0)
	lead.velocity = Z * 4.0
	_act(hero, tail)
	_check(hero.last_skill == "발치 꿰기" and lead.hits.is_empty(), "화살이 닿기 전 피해 없음", hero.last_skill)
	lead.global_position += Z * 1.4
	EnemyGrid3D.invalidate()
	await _ticks(23)
	_check(lead.hits == [200] and tail.hits.is_empty(), "계속 걸어온 선두만 2.0배", [lead.hits, tail.hits])
	hero._skill_cds.clear()
	_act(hero, tail)
	lead.global_position += X * 4.0
	EnemyGrid3D.invalidate()
	await _ticks(23)
	_check(lead.hits == [200] and hero._skill_cds.bow_legend_heel == 6.0, "방향을 바꾸면 빗나가고 재사용은 소모", lead.hits)
	hero.kit = "bow_legend_read"
	lead.global_position = HERE - Z * 9.0
	lead.velocity = Z * 4.0
	_check(is_equal_approx(K.might(hero, lead), 1.2) and K.might(hero, tail) == 1.0, "다가오는 적에게만 +20%")
	lead.velocity = -Z * 4.0
	_check(K.might(hero, lead) == 1.0, "물러나는 적에게는 보너스 없음")

	_reset()
	await _ticks(3)
	hero = _merc(HERE, CLASS.ARCHER, "bow_legend_heel,bow_legend_guide,bow_legend_survey")
	var foes: Array[TrialFoe] = []
	foes.append(_foe(HERE - Z * 10.0))
	foes[0].velocity = Z * 3.0
	hero._skill_cds = {"bow_legend_heel": 6.0}
	_act(hero, foes[0])
	_check(not hero._skill_cds.has("bow_legend_guide"), "한 명만 다가오면 길잡이 살을 아낌")
	for i in 6:
		foes.append(_foe(HERE - Z * 10.5 + X * (i - 2.5) * 0.5))
		foes.back().velocity = Z * 3.0
	_act(hero, foes[0])
	var field := hero.get_node_or_null(^"GuideFeather") as F.Guide
	_check(field != null and hero.last_skill == "길잡이 살", "길목에 깃을 세움", hero.last_skill)
	for e in foes:
		e.global_position = field.global_position + X * (foes.find(e) - 3) * 0.4
		e.velocity = Vector3.ZERO
	EnemyGrid3D.invalidate()
	await _ticks(24)
	var struck := foes.filter(func(e): return not e.hits.is_empty() and e.hits.has(60))
	_check(struck.size() == 5, "최대 다섯 명에게 한 번씩", foes.map(func(e): return e.hits))
	_check(is_equal_approx(struck[0].move_speed, float(struck[0].get_meta("base_move_speed")) * 0.65), "이동 속도 35% 감소")
	await _ticks(30)
	_check(struck.all(func(e): return e.hits.count(60) == 1), "머물러도 다시 맞지 않음")
	var sure: TrialFoe = struck[0]
	hero._skill_cds = {"bow_legend_heel": 0.0, "bow_legend_guide": 9.0, "bow_legend_cordon": 10.0}
	for e in foes:
		if e != sure:
			e.global_position += X * 60.0
	sure.hits.clear()
	_act(hero, sure)
	sure.global_position += X * 3.0
	EnemyGrid3D.invalidate()
	await _ticks(23)
	_check(sure.hits == [260], "측량한 적은 움직여도 맞고 30% 추가", sure.hits)
	_check(is_equal_approx(hero._skill_cds.bow_legend_cordon, 8.0), "삼중 화살막 대기 2초 감소", hero._skill_cds)
	await _ticks(200)
	_check(not is_instance_valid(field), "4초 뒤 깃이 걷힘")


func _noxia() -> void:
	_reset()
	await _ticks(3)
	var hero := _merc(HERE, CLASS.MAGE, "s_moon_needle")
	var a := _foe(HERE - Z * 9.0)
	var b := _foe(HERE - Z * 9.0 + X * 3.0)
	var c := _foe(HERE - Z * 9.0 + X * 9.0)
	hero._land_hit(a, 100, "", -Z)
	_check(a.hits == [100] and b.hits == [35] and c.hits.is_empty(), "달그늘 바늘이 곁의 한 명에게 35%", [a.hits, b.hits, c.hits])
	hero.kit = "s_tack"
	_act(hero, a)
	_check(a.hits == [100, 110] and b.hits == [35, 110], "시침질 첫 피해 1.1배씩", [a.hits, b.hits])
	a.take_damage(200)
	_check(a.hits.back() == 200 and b.hits.back() == 60, "한쪽 피해의 30%를 나눔", [a.hits, b.hits])
	b.take_damage(100)
	_check(a.hits.back() == 30 and b.hits.back() == 100, "반대 방향도 나눔, 되돌아오지 않음", [a.hits, b.hits])
	b.global_position += X * 20.0
	await _ticks(3)
	a.take_damage(100)
	_check(b.hits.back() == 100 and not hero.has_node(^"TackingThread"), "14유닛보다 멀어지면 끊김", b.hits)
	b.global_position -= X * 20.0
	hero._skill_cds.clear()
	_act(hero, a)
	await _ticks(302)
	_check(not hero.has_node(^"TackingThread"), "5초 뒤 실이 풀림")
	b.global_position += X * 60.0
	c.global_position += X * 60.0
	hero._skill_cds.clear()
	_act(hero, a)
	_check(not hero._skill_cds.has("s_tack"), "혼자 있는 적에게는 쓰지 않음")

	_reset()
	await _ticks(3)
	hero = _merc(HERE, CLASS.MAGE, "s_tack,s_dark_seam")
	a = _foe(HERE - Z * 8.0)
	b = _foe(HERE - Z * 9.0 + X * 2.0)
	c = _foe(HERE - Z * 10.0 + X * 5.0)
	_act(hero, a)
	b.take_damage(9000)
	await _ticks(3)
	var thread := hero.get_node_or_null(^"TackingThread") as F.Tether
	_check(thread != null and thread.ends.has(c) and thread.moves == 1, "쓰러진 적 대신 가까운 적으로 옮겨 꿰임")
	c.hits.clear()
	a.take_damage(100)
	_check(c.hits == [30], "옮겨 꿰인 적도 피해를 나눔", c.hits)
	hero.kit = "s_tack"
	a.take_damage(9000)
	await _ticks(3)
	_check(not hero.has_node(^"TackingThread"), "어두운 솔기가 없으면 끊김")

	_reset()
	await _ticks(3)
	hero = _merc(HERE, CLASS.MAGE, "s_knot")
	a = _foe(HERE - Z * 8.0, 3000)
	b = _foe(HERE - Z * 8.0 + X * 2.0, 6000)
	_act(hero, a)
	var knot := hero.get_node_or_null(^"TighteningKnot") as F.Knot
	_check(knot != null and knot.foe == b and b.hits.is_empty(), "체력이 가장 많은 적에게 매듭")
	_check(is_equal_approx(b._eclipse_rate, 0.6), "이동 속도 40% 감소", b._eclipse_rate)
	b.take_damage(400)
	await _ticks(149)
	_check(b.hits == [400], "2.5초 전에는 터지지 않음", b.hits)
	await _ticks(3)
	_check(b.hits == [400, 260] and a.hits == [130], "1.6배 + 쌓인 피해 25%, 주변은 절반", [b.hits, a.hits])
	_check(b._eclipse_rate == 1.0, "감속 해제")
	hero._skill_cds.clear()
	_act(hero, a)
	b.take_damage(3000)
	await _ticks(152)
	_check(b.hits.back() == 360, "쌓인 피해는 최대 2배까지", b.hits)
	hero._skill_cds.clear()
	a.hits.clear()
	a.current_hp = 100
	b.current_hp = 300
	_act(hero, a)
	var last := a.hits
	b.take_damage(300)
	await _ticks(3)
	_check(last == [100] and (not is_instance_valid(a) or not a.alive), "먼저 쓰러지면 그 자리에서 바로 터짐", last)


func _upkeep() -> void:
	_reset()
	await _ticks(3)
	var hero := _merc(HERE, CLASS.MAGE, "s_knot")
	var foe := _foe(HERE - Z * 8.0)
	_act(hero, foe)
	await _ticks(20)
	var knot := hero.get_node(^"TighteningKnot") as F.Knot
	clock.set_time_scale(0.0)
	var age := knot.age
	await _ticks(30)
	_check(knot.age == age, "전술 정지 중에는 매듭 시간도 멈춤")
	clock.set_time_scale(1.0)
	await _ticks(2)
	hero.alive = false
	await _ticks(3)
	_check(not is_instance_valid(knot) and foe._eclipse_rate == 1.0 and foe.hits.is_empty(), "시전자가 쓰러지면 매듭과 감속 정리", foe.hits)
	for who in KITS:
		for role in [CLASS.WARRIOR, CLASS.ROGUE, CLASS.ARCHER, CLASS.MAGE, CLASS.SWORDSMAN]:
			var other := _merc(HERE + X * 0.5, role)
			for i in [1, 2]:
				var def: Dictionary = E.SKILLS[KITS[who][i]]
				var right: int = {"harna": CLASS.WARRIOR, "neb": CLASS.ROGUE, "orbin": CLASS.ARCHER, "noxia": CLASS.MAGE}[who]
				if role != right:
					_check(E.cast(def, other.global_position, 100, 30.0, scene, other, foe) == 0, "%s는 다른 직업이 못 씀 %d" % [def.name, role])
			other.free()
	for id in ["axe_legend_lead", "dagger_legend_cross", "bow_legend_heel", "s_tack"]:
		_check(E.cast(E.SKILLS[id], HERE, 100, 30.0, scene) == 0, id + " 시전자 없이는 발동 안 함")
	# 놓아준 장면에 남은 예약이 오류를 내지 않는다.
	hero = _merc(HERE, CLASS.ROGUE, "dagger_legend_cross")
	foe = _foe(HERE - Z * 3.0)
	_act(hero, foe)
	var archer := _merc(HERE + Z * 3.0, CLASS.ARCHER, "bow_legend_heel")
	_act(archer, foe)
	_reset()
	await _ticks(40)
	_check(true, "장면을 치운 뒤 예약 정리")
