extends SceneTree

## 고정 용병 슬롯을 바꾸지 않고 실제 전투의 사격·무기 표식·체력 감소를 대조한다.
const E := preload("res://scripts/element_skills_3d.gd")
const RF := preload("res://scripts/return_fire_3d.gd")
const Bolt := preload("res://scripts/return_fire_arrow_3d.gd")
const Delay := preload("res://scripts/return_fire_delay_3d.gd")
const MERC := preload("res://scenes/mercenary_3d.tscn")
const FOE := preload("res://scenes/enemy_3d.tscn")
const GATE := preload("res://scenes/gate_3d.tscn")
const ID := "bow_return_fire"
const DEF := E.SKILLS.bow_return_fire
const C := MercenaryData.MercClass
const R := MonsterRoles3D.Role
const ZONE := MercenaryData.DefenseZone
const AT := Vector3(24, 0, 18)
const X := Vector3.RIGHT
const Z := Vector3.BACK
const HP := 1200
const DT := 1.0 / 60.0

class Trial extends MercenaryActor3D:
	var kit := [ID]
	var steps := 0
	var turns := 0
	var marker := false
	var tip := Vector3.ZERO
	var fired_at := -1
	var chosen: Node
	var aim_at := -1

	func _ground_skill_slots() -> Array:
		var slots: Array = []
		for key in kit:
			slots.append({"id":key, "def":E.SKILLS[key], "unlock":10})
		return slots

	func _attack_step() -> void:
		steps += 1
		var ready := _attack_cd <= 0.0
		super._attack_step()
		if _return_aim != null and aim_at < 0:
			aim_at = Engine.get_physics_frames()
		if ready and _attack_cd > 0.0:
			turns += 1
			fired_at = Engine.get_physics_frames()
			marker = _model3d != null and _model3d.released_now()
			if _model3d != null:
				tip = _model3d.tip_position()


var world: Node3D
var stage: Node3D
var hero: Trial
var ally: MercenaryActor3D
var foe: EnemyActor3D
var front: EnemyActor3D
var clock
var seq := 0
var checks := 0
var failures := 0
var shots := []
var hurts := []


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
	print(("PASS " if ok else "FAIL ") + label)


func _ticks(n: int) -> void:
	for i in n:
		await physics_frame


func _run() -> void:
	clock = root.get_node(^"GameTime")
	clock.set_auto_advance(false)
	world = Node3D.new()
	root.add_child(world)
	current_scene = world
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 60
	camera.position = AT + Vector3(34, 34, 0)
	camera.rotation_degrees = Vector3(-45, 90, 0)
	world.add_child(camera)
	_box(world, Vector3.DOWN * 0.5, Vector3(170, 1, 170), CollisionLayers3D.GROUND)
	await _ticks(3)
	await _automatic()
	_receipts()
	await _selection()
	await _terrain()
	await _impact()
	await _clocks()
	await _reentry()
	clock.set_time_scale(1.0)
	world.free()
	root.get_node("AudioManager").stop_one_shots()
	await _ticks(12)
	await create_timer(0.1, true, false, true).timeout
	print("RETURN_FIRE checks=%d failures=%d" % [checks, failures])
	quit(0 if failures == 0 else 1)


func _box(parent: Node, at: Vector3, size: Vector3, layer: int) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.collision_mask = 0
	body.position = at
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	collider.shape = box
	body.add_child(collider)
	parent.add_child(body)
	return body


func _gate(x := 10.0) -> Gate3D:
	var g := GATE.instantiate() as Gate3D
	g.setup("west")
	g.position = AT - X * x
	stage.add_child(g)
	g.set_open(true)
	return g


func _merc(at: Vector3, trial: bool) -> MercenaryActor3D:
	seq += 1
	var data := MercenaryData.new("return_test_%d" % seq, "맞불 시험", C.ARCHER if trial else C.WARRIOR)
	data.set_defense_zone(ZONE.WEST)
	data.set_meta("grade", "unique" if trial else "common")
	data.level = 10
	data.max_hp = HP
	data.attack_damage = 100
	data.attack_interval = 4.0
	MercSprite3D.assign_look(data.id, "trial_archer" if trial else "trial_warrior")
	var a := MERC.instantiate()
	if trial:
		a.set_script(Trial)
		a.attack_performed.connect(func(t): a.chosen = t)
	a.merc_data = data
	a.model_look = "crossbow_ranger" if trial else "shield_bulwark"
	a.position = at
	stage.add_child(a)
	a.set_physics_process(false)
	a.defense_point = at
	return a


func _enemy(at: Vector3, role := R.RANGED) -> EnemyActor3D:
	var e := FOE.instantiate() as EnemyActor3D
	e.records_death = false
	e.sprite_look = "goblin_archer" if role == R.RANGED else "skeleton_warrior"
	MonsterRoles3D.apply(e, role)
	e.position = at
	e.max_hp = HP
	e.attack_damage = 40
	e.attack_interval = 1.5
	stage.add_child(e)
	e._target = ally
	e._slice = 0
	e.state = EnemyActor3D.EnemyState.ATTACK
	e.set_physics_process(false)
	EnemyGrid3D.invalidate()
	return e


func _setup(kit := [ID]) -> void:
	if is_instance_valid(stage):
		stage.free()
	stage = Node3D.new()
	world.add_child(stage)
	shots.clear()
	hurts.clear()
	hero = _merc(AT, true)
	hero.kit = kit
	ally = _merc(AT - X * 10.0, false)
	foe = _enemy(AT - X * 20.0)
	front = _enemy(AT - X * 5.0 + Z * 6.0, R.CHARGER)
	hero._target = front
	hero.state = MercenaryActor3D.MercState.ATTACK
	foe.attack_performed.connect(func(_t): shots.append(Engine.get_physics_frames()))
	ally.hit_taken.connect(func(_d): hurts.append(Engine.get_physics_frames()))


func _fire(e: EnemyActor3D, unit: MercenaryActor3D) -> int:
	var hp := unit.current_hp
	e._target = unit
	e._attack_cd = 0.0
	e._self_defense_cd = 0.3
	e._tick_attack(DT)
	return hp - unit.current_hp


func _reports() -> Array:
	return get_nodes_in_group(RF.REPORTS).filter(func(h): return not h.is_queued_for_deletion())


func _turn(archer: Trial, cd := 0.0) -> Bolt:
	archer._attack_cd = cd
	var before := archer.turns
	archer.set_physics_process(true)
	for i in 64:
		await physics_frame
		if archer.turns != before:
			break
	archer.set_physics_process(false)
	return archer.get_node_or_null(^"ReturnFireArrow") as Bolt


func _land(arrow: Bolt) -> void:
	for i in 65:
		if not is_instance_valid(arrow) or arrow.is_queued_for_deletion():
			return
		await physics_frame


func _automatic() -> void:
	_setup()
	_check(DEF.candidate and not E.ARCHER_SKILLS.values().any(func(ids): return ID in ids), "맞불 사격 미배정")
	_check(DEF.power == 1.2 and DEF.window == 1.4 and DEF.hold == 0.45 and DEF.duration == 3.0 and DEF.cooldown == 11.0, "시험 수치")
	foe.set_physics_process(true)
	await _ticks(4)
	_check(shots.size() == 1 and shots == hurts and HP - ally.current_hp == 40, "적 실제 사격과 체력 피해는 같은 틱")
	_check(_reports().size() == 1 and _reports()[0].tick == shots[0], "실제 사격 한 번에 피해 기록 하나")
	var arrow := await _turn(hero, 0.22)
	_check(hero.steps > 1 and hero.turns == 1 and arrow != null, "지상 궁수 _attack_step 자동 발사")
	if arrow == null:
		print("NO_ARROW ", hero.steps, " ", hero.turns, " ", hero.aim_at, " ", hero.last_skill, " ", hero.marker, " ", _reports())
		return
	_check(hero.marker and hero.aim_at < hero.fired_at and hero.aim_at >= 0, "조준 이후 모델의 발사 표식 일치")
	_check(hero.tip.distance_to(arrow.global_position) < 0.03, "실제 쇠뇌 끝에서 황동 촉 출발")
	_check(hero._target == front and hero.chosen == foe and arrow.foe == foe, "사수 한 명을 향하고 원래 표적은 보존")
	_check(hero.last_skill == DEF.name and is_equal_approx(hero._skill_cds[ID], 11.0), "발사 때 11초 한 번 차감")
	_check(foe.current_hp == HP and foe._return_fire_delay == null, "비행 중 선행 피해와 지연 없음")
	await _land(arrow)
	var mark := foe._return_fire_delay
	_check(foe.current_hp == HP - 120 and front.current_hp == HP, "선택한 사수에게만 1.20배")
	_check(mark != null and not mark.waiting and mark.has_node(^"BowClasp"), "지정 사수에만 걸쇠 표시")
	if mark == null:
		return
	_check(foe._attack_cd > 0.0 and foe._target == ally and foe.velocity.is_zero_approx(), "지연 준비 중 표적과 공격 시계 유지")
	for i in 120:
		if not is_instance_valid(mark) or mark.waiting:
			break
		await physics_frame
	var due := Engine.get_physics_frames() - 1
	_check(is_instance_valid(mark) and mark.waiting and is_equal_approx(mark.left, 0.45), "다음 일반 사격 가능 시점에 0.45초 시작")
	_check(foe._attack_cd == 0.0 and shots.size() == 1 and mark._voice != null, "원래 시계가 0인 채 소리만 시작")
	await _ticks(26)
	_check(shots.size() == 1 and foe._return_fire_delay != null and ally.current_hp == HP - 40, "26틱 동안 피해·사격 신호 보류")
	await _ticks(1)
	_check(shots.size() == 2 and shots[1] - due == 27 and shots == hurts, "27틱째 지연된 사격과 체력 피해 동시 발생")
	_check(foe._return_fire_delay == null and not is_instance_valid(mark), "실제 발사 시 소리와 표식 제거")
	await _ticks(96)
	_check(shots.size() == 3 and abs(shots[2] - shots[1] - 90) <= 3, "그 다음 사격은 원래 간격")
	print("DUEL ", shots, " ", hurts, " due=", due)


func _force_evade() -> void:
	for i in 100:
		seed(i)
		if randf() < Runes3D.evade_chance({"steam":1.0}):
			seed(i)
			return


func _pick(a: Trial) -> EnemyActor3D:
	var aim := RF.begin(a, a._ground_skill_slots())
	return aim.report.shooter if aim != null else null


func _receipts() -> void:
	_setup()
	foe.attack_damage = 0
	_check(_fire(foe, ally) == 0 and _reports().is_empty(), "무효 직접 공격은 기록하지 않음")
	foe.attack_damage = 40
	ally.rune_fx = {"steam":1.0}
	_force_evade()
	_check(_fire(foe, ally) == 0 and ally.get_meta("rune_missed", false) and _reports().is_empty(), "수증기 회피는 기록하지 않음")
	ally.rune_fx = {}
	ally.apply_tactic_shield(50, 1.0)
	_check(_fire(foe, ally) == 0 and ally.tactic_shield == 10 and _reports().is_empty(), "전술 보호막 완전 흡수 미기록")
	_check(_fire(foe, ally) == 30 and ally.tactic_shield == 0 and _pick(hero) == foe, "일부 흡수 뒤 체력 피해만 기록")
	_check(_reports().size() == 1 and _reports()[0].defender == ally and _reports()[0].zone == ZONE.WEST, "사수·피해자·방어 구역 유지")
	_setup()
	Runes3D.Combat.shield(ally, "earth", 0.04)
	_check(_fire(foe, ally) == 0 and _reports().is_empty(), "룬 보호막 완전 흡수 미기록")
	_check(_fire(foe, ally) == 32 and _pick(hero) == foe, "룬 보호막 잔량 8 보존")
	_setup()
	foe.rune_fx = {"obsidian":1.0}
	Runes3D.Combat.shield(foe, "obsidian", 0.08)
	ally.apply_tactic_shield(40, 1.0)
	_check(_fire(foe, ally) == 10 and ally.tactic_shield == 0, "본체는 흡수, 흑요석 파생 피해 10만 체력에 적용")
	_check(_reports().is_empty() and _pick(hero) == null, "같은 발에서 뒤따른 룬 피해와 직접 피해 분리")
	_setup()
	Runes3D.Combat.derived(ally, 12)
	Runes3D.Combat.direct(Runes3D.Combat.action(foe), ally, 9)
	_check(ally.current_hp == HP - 21 and _reports().is_empty(), "출처 없는 룬과 자동 기술 미기록")
	foe.rune_fx = {"fire":1.0}
	ally.apply_tactic_shield(40, 1.0)
	_check(_fire(foe, ally) == 0 and ally.has_node(^"RuneBurn") and _reports().is_empty(), "불 룬 예약은 유지하되 신호 제외")
	var burn := ally.get_node(^"RuneBurn")
	_check(burn.per_second == 10, "기존 사격 화상 피해 보존")
	for role in [R.SUPPORT, R.SIEGE, R.CHARGER]:
		_setup()
		var other := _enemy(ally.global_position + Z * 2.0, role)
		_check(_fire(other, ally) > 0 and _reports().is_empty(), "일반 사수 외 역할 %s 제외" % role)
	_setup()
	foe.set_meta("tier", "elite")
	_check(_fire(foe, ally) > 0 and _reports().is_empty(), "정예 사수 제외")
	foe.set_meta("tier", "common")
	foe.add_to_group("ghosts_3d")
	_check(_fire(foe, ally) > 0 and _reports().is_empty(), "환영 제외")
	foe.remove_from_group("ghosts_3d")
	ally.on_wall = true
	_check(_fire(foe, ally) > 0 and _reports().is_empty(), "성벽 위 용병 피격 제외")
	ally.on_wall = false
	ally.merc_data.set_defense_zone(ZONE.NONE)
	_check(_fire(foe, ally) > 0 and _reports().is_empty(), "무배치 용병 제외")
	_setup()
	ally.add_to_group("summons_3d")
	_check(_fire(foe, ally) > 0 and _reports().is_empty(), "소환물 피격 제외")
	ally.remove_from_group("summons_3d")
	ally.add_to_group("wall_garrison_3d")
	_check(_fire(foe, ally) > 0 and _reports().is_empty(), "성벽 수비병 피격 제외")
	ally.remove_from_group("wall_garrison_3d")
	ally.add_to_group("squad_actors_3d")
	ally.set_meta("squad_leader", false)
	_check(_fire(foe, ally) > 0 and _reports().is_empty(), "일반 부대 병사는 용병과 구분")
	ally.set_meta("squad_leader", true)
	_check(_fire(foe, ally) > 0 and _pick(hero) == foe, "용병 부대장 피격은 포함")
	_setup()
	foe.global_position = AT - X * 11.0
	_check(_fire(foe, hero) == 40 and _pick(hero) == foe, "같은 구역에서 궁수 본인이 입은 직접 피해 포함")


func _selection() -> void:
	_setup()
	ally.merc_data.set_defense_zone(ZONE.EAST)
	_fire(foe, ally)
	_check(_reports().size() == 1 and _pick(hero) == null, "다른 방어 구역 피격 불가")
	ally.merc_data.set_defense_zone(ZONE.WEST)
	_check(_pick(hero) == null, "이동 전 구역의 피격을 가져오지 않음")
	_setup()
	_fire(foe, ally)
	ally.merc_data.set_defense_zone(ZONE.EAST)
	_check(_pick(hero) == null, "피격 대상이 구역을 떠나면 무효")
	ally.merc_data.set_defense_zone(ZONE.WEST)
	hero.on_wall = true
	_check(_pick(hero) == null, "성벽 위 궁수 제외")
	hero.on_wall = false
	hero._skill_cds[ID] = 0.1
	_check(_pick(hero) == null, "대기가 남은 궁수 제외")
	hero._skill_cds.clear()
	foe.global_position = AT - X * (hero._attack_range(foe) + 0.05)
	_check(_pick(hero) == null, "궁수 사거리 밖 제외")
	foe.global_position = AT - X * hero._attack_range(foe)
	_check(_pick(hero) == foe, "최대 사거리 포함")
	foe.on_wall = true
	_check(_pick(hero) == null, "지상에서 벗어난 사수 제외")
	foe.on_wall = false
	_setup()
	var near := _enemy(AT - X * 16 + Z * 3)
	_fire(near, ally)
	_fire(foe, ally)
	_check(_reports().size() == 2 and _reports()[0].tick == _reports()[1].tick, "같은 틱 사수 둘의 실제 피해")
	_check(_pick(hero) == near, "같은 틱은 나중에 발사한 사수보다 가까운 사수 우선")
	near.global_position = AT - X * 16 + Z * 12
	_check(_pick(hero) == (foe if foe.get_instance_id() < near.get_instance_id() else near), "동률은 등록 순서와 무관한 고정 ID")
	near.global_position = AT - X * 16 + Z * 3
	await _ticks(2)
	_fire(foe, ally)
	_check(_pick(hero) == foe, "더 먼 사수라도 나중에 맞힌 쪽 우선")
	foe.global_position = AT - X * 42.0
	_check(_pick(hero) == near, "가장 최근 피해자가 사거리 밖이면 다음 기록")
	foe.global_position = AT - X * 20.0
	var shot := await _turn(hero)
	_check(shot != null and shot.foe == foe and hero.marker, "즉시 공격 가능한 리그의 첫 발사 표식")
	await _land(shot)
	_check(foe.current_hp == HP - 120 and near.current_hp == HP, "동일 사수 다중 기록도 한 발만 명중")
	_setup(["bow_aimed", ID])
	var fallback := await _turn(hero)
	_check(fallback == null and hero.last_skill == "조준 사격" and not hero._skill_cds.has(ID), "기록이 없으면 다음 유효 기술")
	_setup()
	var plain := await _turn(hero)
	_check(plain == null and hero.chosen == front and hero.turns == 1 and hero._skill_cds.is_empty(), "기술 조건 불충족 시 열린 표적 평타")
	_setup()
	_fire(foe, ally)
	await _ticks(85)
	_check(_reports().size() == 1 and is_equal_approx(_reports()[0].age, 1.4) and _pick(hero) == foe, "1.4초까지 유효")
	await _ticks(1)
	_check(_reports().is_empty() and _pick(hero) == null, "1.4초 초과 기록 제거")
	_setup()
	_fire(foe, ally)
	await _ticks(77)
	var stale := await _turn(hero, 0.22)
	_check(hero.aim_at >= 0 and stale == null and hero.chosen == front and not hero._skill_cds.has(ID), "준비 중 만료되면 평타로 복귀")


func _prepare() -> void:
	_fire(foe, ally)
	hero._attack_cd = 0.23
	hero.set_physics_process(true)
	for i in 11:
		await physics_frame
		if hero._return_aim != null:
			break
	_check(hero._return_aim != null and hero._skill_cds.is_empty(), "발사 전 피해 한 건 조준·대기 미소모")


func _terrain() -> void:
	_setup()
	_fire(foe, ally)
	var g := _gate(14.0)
	g.set_closed()
	_check(_pick(hero) == null, "같은 틱에 닫힌 문 너머의 기록은 제외")
	hero._target = foe
	hero.set_focus_target(foe)
	hero.set_physics_process(true)
	await _ticks(18)
	_check(hero._skill_cds.is_empty() and hero.turns == 0 and foe.current_hp == HP, "막힌 강제 표적을 향한 대체 평타도 차단")
	_setup()
	g = _gate(14.0)
	await _prepare()
	g.set_closed()
	await _ticks(21)
	_check(hero.turns == 1 and hero.chosen == front and hero._skill_cds.is_empty(), "조준 중 문 폐쇄 시 열린 쪽 평타 한 번")
	_check(hero._return_aim == null and not hero.has_node(^"ReturnFireArrow"), "조준 취소 뒤 잔류 화살 없음")
	_setup()
	_fire(foe, ally)
	_box(stage, AT - X * 14.0 + Vector3.UP, Vector3(1, 2, 8), CollisionLayers3D.WALL)
	await _ticks(2)
	_check(_pick(hero) == null, "성벽이 가린 사수 제외")
	_setup()
	g = _gate(15.0)
	_fire(foe, ally)
	var arrow := await _turn(hero)
	_check(arrow != null, "열린 문으로 발사")
	if arrow != null:
		await _ticks(5)
		g.set_closed()
		await _ticks(2)
		_check(is_instance_valid(arrow) and foe.current_hp == HP, "문을 만날 때까지 탄두 유지")
		await _land(arrow)
		var spark := hero.get_node_or_null(^"BrassSplinter") as Node3D
		var col := g.get_node(^"CollisionShape3D") as CollisionShape3D
		var at_wall := col.to_local(spark.global_position) if spark else Vector3.INF
		_check(spark != null and absf(at_wall.x - col.shape.size.x * 0.5) < 0.08, "닫힌 문의 실제 앞면에서 탄두 소멸")
		_check(foe.current_hp == HP and foe._return_fire_delay == null and hero._skill_cds.has(ID), "문에 막힌 발은 피해·지연 없이 사용 처리")
	_setup()
	g = _gate(8.0)
	_fire(foe, ally)
	arrow = await _turn(hero)
	if arrow != null:
		for i in 43:
			if not is_instance_valid(arrow) or arrow.global_position.x < AT.x - 12.0:
				break
			await physics_frame
		_check(is_instance_valid(arrow), "열린 성문을 이미 통과한 화살")
		g.set_closed()
		await _land(arrow)
	_check(foe.current_hp == HP - 120 and foe._return_fire_delay != null, "탄두 뒤에서 닫힌 문은 명중을 되돌리지 않음")
	_setup()
	_fire(foe, ally)
	arrow = await _turn(hero)
	_box(stage, AT - X * 14.0 + Vector3.UP, Vector3(0.2, 2, 10), CollisionLayers3D.WALL)
	await _land(arrow)
	_check(foe.current_hp == HP and foe._return_fire_delay == null and hero._skill_cds.has(ID), "비행 중 생긴 얇은 벽의 교차 구간 차단")
	_setup()
	await _prepare()
	foe.take_damage(HP * 2)
	await _ticks(20)
	_check(hero.turns == 1 and hero.chosen == front and hero._skill_cds.is_empty(), "준비 중 사수 처치 시 원래 평타로 복귀")
	_setup()
	await _prepare()
	ally.queue_free()
	await _ticks(20)
	_check(hero.turns == 1 and hero.chosen == front and hero._skill_cds.is_empty(), "준비 중 피해자가 사라지면 무효")
	_setup()
	await _prepare()
	var next := _enemy(AT - X * 16.0)
	_fire(next, ally)
	foe.global_position = AT - X * 41.0
	await _ticks(20)
	_check(hero.turns == 1 and hero.chosen == front and hero._skill_cds.is_empty(), "처음 조준한 사수가 사라져도 새 피해 기록으로 바꿔치지 않음")
	_setup()
	_fire(foe, ally)
	arrow = await _turn(hero)
	foe.free()
	await _ticks(3)
	_check(not is_instance_valid(arrow) and _reports().is_empty() and hero._skill_cds.has(ID), "비행 중 사수 제거 시 화살과 기록만 제거, 대기 유지")


func _counter() -> Bolt:
	_fire(foe, ally)
	return await _turn(hero)


func _arm() -> Delay:
	var arrow := await _counter()
	await _land(arrow)
	return foe._return_fire_delay


func _impact() -> void:
	_setup()
	var shot := await _counter()
	foe.rune_fx = {"steam":1.0}
	_force_evade()
	await _land(shot)
	_check(foe.current_hp == HP and foe.get_meta("rune_missed", false), "맞불 화살 회피 판정 유지")
	_check(foe._return_fire_delay == null and hero._skill_cds.has(ID), "회피한 적은 지연 없고 이미 발사한 궁수만 대기")
	_setup()
	Runes3D.Combat.shield(foe, "earth", 0.1)
	var mark := await _arm()
	_check(foe.current_hp == HP and mark == null and hero._skill_cds.has(ID), "사수 보호막에 전부 흡수되면 지연 없음")
	_setup()
	hero.rune_fx = {"obsidian":1.0}
	Runes3D.Combat.shield(hero, "obsidian", 0.08)
	Runes3D.Combat.shield(foe, "earth", 0.1)
	mark = await _arm()
	_check(foe.current_hp == HP - 30 and mark == null, "맞불 본타 흡수 뒤 흑요석 추가 피해에 지연 없음")
	_setup()
	hero.rune_fx = {"fire":1.0}
	foe.armor = 0.75
	Runes3D.Combat.shield(foe, "earth", 0.05)
	mark = await _arm()
	_check(foe.current_hp == HP - 30 and mark != null, "기존 방어 0.75와 보호막 60 이후 실제 피해 30")
	_check(foe.has_node(^"RuneBurn") and foe.get_node(^"RuneBurn").per_second == 15, "기술 화상은 120의 12.5% 보존")
	_check(Runes3D.Combat.state(hero).get("actions", 0) == 1 and not DEF.has("rune_action"), "기술 룬 행동 한 번·정의 원본 불변")
	_setup()
	foe.current_hp = 120
	shot = await _counter()
	await _land(shot)
	_check(not is_instance_valid(foe) or (not foe.alive and foe._return_fire_delay == null), "맞불로 사망한 사수에게 표식 없음")
	_setup()
	var other := _merc(AT + Z * 1.4, true) as Trial
	other._target = front
	other.state = MercenaryActor3D.MercState.ATTACK
	mark = await _arm()
	_check(mark != null and not mark.waiting, "첫 궁수의 명중으로 지연 준비")
	if mark == null:
		return
	var before := mark.left
	shot = await _turn(other)
	_check(shot != null and shot.foe == foe, "둘째 궁수도 같은 피해 기록을 보고 사격")
	await _land(shot)
	_check(foe.current_hp == HP - 240 and other._skill_cds.has(ID), "두 궁수의 직접 피해 각 한 번")
	_check(foe._return_fire_delay == mark and mark.left < before - 0.3, "중복 명중이 첫 지연을 갱신하지 않음")
	foe._attack_cd = 0.0
	foe.set_physics_process(true)
	await _ticks(4)
	var remaining := mark.left
	Delay.apply(foe, DEF)
	_check(mark.waiting and mark.left == remaining and foe._return_fire_delay == mark, "실제 보류 도중에도 연장 불가")
	await _ticks(32)
	_check(foe._return_fire_delay == null and shots.size() == 2 and shots == hurts, "중복 명중 뒤 한 번만 지연")
	_setup()
	mark = await _arm()
	var gate := _gate(17.4)
	gate.set_closed()
	foe._gate_target = gate
	foe._attack_cd = 0.0
	var hp := gate.current_hp
	foe._tick_gate_attack(DT)
	_check(gate.current_hp < hp and foe._attack_cd == foe.attack_interval, "성문 공격은 즉시 기존 피해와 대기 적용")
	_check(mark != null and not mark.waiting and foe._return_fire_delay == mark, "성문 공격은 일반 사격 지연을 소모하지 않음")
	gate.set_open(true)
	await _ticks(2)
	foe._attack_cd = 0.0
	var original := foe.move_speed
	foe._tick_attack(DT)
	_check(mark.waiting and foe.move_speed == original and foe._target == ally, "보류 중 이동 속도·대상 불변")
	ally.global_position = AT + X * 30
	foe._tick_attack(DT)
	_check(foe.state == EnemyActor3D.EnemyState.MOVE and foe._target == null, "보류 중 사거리 이탈로 기존 이동 복귀")
	await _ticks(32)
	_check(foe._return_fire_delay == null and shots.size() == 2, "중단된 사격을 예약 발사하지 않음")


func _clocks() -> void:
	_setup()
	await _prepare()
	var hit: RF.Report = _reports()[0]
	var elapsed := hit.age
	var cd := hero._attack_cd
	clock.set_time_scale(0.0)
	await _ticks(22)
	_check(paused and hero._attack_cd == cd and hit.age == elapsed and hero.turns == 0, "전술 정지 중 준비·피해 기록 동결")
	clock.set_time_scale(1.0)
	await _ticks(16)
	var arrow := hero.get_node_or_null(^"ReturnFireArrow") as Bolt
	_check(arrow != null and hero.turns == 1 and hero.marker, "재개 후 같은 표식에서 발사")
	if arrow == null:
		return
	var pos := arrow.global_position
	elapsed = hit.age
	cd = hero._skill_cds[ID]
	clock.set_time_scale(0.0)
	await _ticks(17)
	_check(arrow.global_position == pos and hit.age == elapsed and hero._skill_cds[ID] == cd, "탄두·피격 기록·기술 대기 동결")
	clock.set_time_scale(2.0)
	await _ticks(1)
	elapsed = arrow.age
	var receipt_age := hit.age
	cd = hero._skill_cds[ID]
	await _ticks(5)
	_check(is_equal_approx(arrow.age - elapsed, 1.0 / 6.0) and arrow.global_position != pos, "2배속 비행 시간")
	_check(is_equal_approx(hit.age - receipt_age, 1.0 / 6.0) and is_equal_approx(cd - hero._skill_cds[ID], 1.0 / 6.0), "2배속 피해 기록과 기술 대기")
	await _land(arrow)
	hero.set_physics_process(false)
	var mark := foe._return_fire_delay
	_check(mark != null and foe.current_hp == HP - 120, "2배속 명중 한 번")
	if mark == null:
		clock.set_time_scale(1.0)
		return
	var before := mark.left
	await _ticks(6)
	_check(is_equal_approx(before - mark.left, 0.2), "2배속 지연 표식 수명")
	clock.set_time_scale(0.0)
	before = mark.left
	await _ticks(10)
	_check(mark.left == before and not mark.waiting, "대기 중 표식 정지")
	clock.set_time_scale(2.0)
	foe._attack_cd = 0.0
	foe.set_physics_process(true)
	for i in 9:
		await physics_frame
		if mark.waiting:
			break
	_check(mark.waiting and is_equal_approx(mark.left, 0.45) and mark._voice.pitch_scale == 2.0, "사격 차례부터 보류·효과음 2배속")
	await _ticks(4)
	before = mark.left
	clock.set_time_scale(0.0)
	await _ticks(28)
	_check(mark.left == before and mark._voice.stream_paused and shots.size() == 1, "보류 중 시계·효과음 정지")
	clock.set_time_scale(2.0)
	await _ticks(9)
	_check(shots.size() == 1 and foe._return_fire_delay != null, "2배속 13틱까지 발사 보류")
	await _ticks(1)
	_check(foe._return_fire_delay == null and shots.size() == 2 and shots == hurts, "2배속 0.45초를 넘는 첫 틱인 14틱째 발사")
	clock.set_time_scale(1.0)
	await _ticks(2)
	_setup()
	mark = await _arm()
	await _ticks(179)
	_check(mark != null and is_equal_approx(mark.left, DT), "사격 불가 상태 3초 직전까지 남음")
	await _ticks(1)
	_check(foe._return_fire_delay == null and not is_instance_valid(mark), "발사 기회가 없으면 3초에 표식 제거")
	_check(_fire(foe, ally) == 40 and shots.size() == 2, "기한이 지난 일반 사격은 보류 없음")
	_setup()
	mark = await _arm()
	hero.free()
	await _ticks(4)
	_check(foe._return_fire_delay == mark and mark.left < DEF.duration, "사수에 전달된 효과는 궁수 소실 뒤에도 자체 만료")
	foe.take_damage(HP * 2)
	await _ticks(2)
	_check(not is_instance_valid(mark) and _reports().is_empty(), "사망한 적의 표식·기록 제거")
	_setup()
	arrow = await _counter()
	hero.queue_free()
	await _ticks(50)
	_check(not is_instance_valid(arrow) and foe.current_hp == HP, "비행 중 궁수 제거 시 잔류 타격 없음")
	_setup()
	arrow = await _counter()
	stage.free()
	await _ticks(3)
	_check(not is_instance_valid(arrow) and _reports().is_empty(), "장면 제거 시 기록과 비행체 정리")
	_setup()
	mark = await _arm()
	foe._attack_cd = 0.0
	foe._tick_attack(DT)
	var voice := mark._voice
	stage.queue_free()
	await _ticks(34)
	_check(not is_instance_valid(mark) and not is_instance_valid(voice) and _reports().is_empty() and shots.size() == 1, "장면 종료 시 대기·걸쇠·효과음·사격 정리")


func _reentry() -> void:
	# 장면 전환 때 노드가 즉시 파괴되지 않고 잠시 분리될 수 있다.
	_setup()
	var arrow := await _counter()
	_check(arrow != null, "장면 분리 전 무기 발사")
	stage.remove_child(foe)
	stage.add_child(foe)
	await _ticks(56)
	_check(_reports().is_empty() and not is_instance_valid(arrow), "재진입한 사수의 이전 기록·탄두 폐기")
	_check(foe.current_hp == HP and foe._return_fire_delay == null, "분리한 사수에게 이전 장면의 공격 미적용")
	_setup()
	var mark := await _arm()
	stage.remove_child(foe)
	stage.add_child(foe)
	await _ticks(2)
	_check(foe._return_fire_delay == null and not is_instance_valid(mark) and not foe.has_node(^"ReturnFireDelay"), "사수 재진입 뒤 잔류 걸쇠 없음")
	_check(_pick(hero) == null and _reports().is_empty(), "잠시 분리한 사수의 피격 기록으로 새 조준 불가")
	_setup()
	arrow = await _counter()
	stage.remove_child(hero)
	stage.add_child(hero)
	await _ticks(55)
	_check(not is_instance_valid(arrow) and foe.current_hp == HP, "궁수 재진입 뒤 이전 화살 재개 안 함")
	_setup()
	mark = await _arm()
	world.remove_child(stage)
	world.add_child(stage)
	await _ticks(2)
	_check(_reports().is_empty() and not is_instance_valid(mark) and _pick(hero) == null, "전투 장면 전체를 분리했다가 다시 붙여도 효과 정리")
