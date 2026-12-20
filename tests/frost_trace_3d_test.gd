extends SceneTree

## 유나의 실제 지팡이 동작과 본편 공격 차례를 사용한다. 고정 슬롯은 바꾸지 않는다.
const E := preload("res://scripts/element_skills_3d.gd")
const Trace := preload("res://scripts/frost_trace_3d.gd")
const Bolt := preload("res://scripts/frost_trace_bolt_3d.gd")
const MERC := preload("res://scenes/mercenary_3d.tscn")
const FOE := preload("res://scenes/enemy_3d.tscn")
const GATE := preload("res://scenes/gate_3d.tscn")
const ID := "i_frost_trace"
const DEF := E.SKILLS.i_frost_trace
const C := MercenaryData.MercClass
const R := MonsterRoles3D.Role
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

	func _ground_skill_slots() -> Array:
		var slots: Array = []
		for key in kit:
			slots.append({"id": key, "def": E.SKILLS[key], "unlock": 3})
		return slots

	func _attack_step() -> void:
		steps += 1
		var before := _attack_cd
		super._attack_step()
		if before <= 0.0 and _attack_cd > 0.0:
			turns += 1
			fired_at = Engine.get_physics_frames()
			marker = _model3d != null and _model3d.released_now()
			if _model3d != null:
				tip = _model3d.tip_position()


var world: Node3D
var stage: Node3D
var hero: Trial
var foe: EnemyActor3D
var next: EnemyActor3D
var clock
var seq := 0
var checks := 0
var failures := 0
var hits := []
var signals := []
var entries := []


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
	await _recast()
	await _automatic()
	await _edges()
	await _filters()
	await _contact()
	await _terrain()
	await _stack()
	await _clocks()
	await _clean()
	clock.set_time_scale(1.0)
	world.free()
	root.get_node("AudioManager").stop_one_shots()
	await _ticks(12)
	await create_timer(0.1, true, false, true).timeout
	print("FROST_TRACE checks=%d failures=%d" % [checks, failures])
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


func _mage(at: Vector3) -> Trial:
	seq += 1
	var data := MercenaryData.new("frost_test_%d" % seq, "시험 마법사", C.MAGE)
	data.set_defense_zone(MercenaryData.DefenseZone.WEST)
	data.set_meta("grade", "common")
	data.level = 3
	data.max_hp = HP
	data.attack_damage = 100
	data.attack_interval = 4.0
	MercSprite3D.assign_look(data.id, "temple_healer")
	var a := MERC.instantiate()
	a.set_script(Trial)
	a.merc_data = data
	a.model_look = "temple_healer"
	a.position = at
	stage.add_child(a)
	a.set_physics_process(false)
	a.defense_point = at
	a.attack_performed.connect(func(t): signals.append([Engine.get_physics_frames(), t.get_instance_id()]))
	a.child_entered_tree.connect(func(n):
		if n is Trace:
			n.entered.connect(func(q): entries.append([Engine.get_physics_frames(), q.get_instance_id()])))
	return a


func _enemy(at: Vector3, role := R.CHARGER) -> EnemyActor3D:
	var e := FOE.instantiate() as EnemyActor3D
	e.records_death = false
	e.sprite_look = "skeleton_warrior"
	MonsterRoles3D.apply(e, role)
	e.position = at
	e.max_hp = HP
	e.attack_damage = 40
	e.attack_interval = 1.5
	stage.add_child(e)
	e._target = hero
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
	hits.clear()
	signals.clear()
	entries.clear()
	hero = _mage(AT)
	hero.kit = kit
	foe = _enemy(AT - X * 15.5)
	next = _enemy(foe.global_position - X)
	hero._target = foe
	hero.state = MercenaryActor3D.MercState.ATTACK
	foe.hit_taken.connect(func(h): hits.append([Engine.get_physics_frames(), h]))


func _turn(cd := 0.0) -> Bolt:
	hero._attack_cd = cd
	var before := hero.turns
	hero.set_physics_process(true)
	for i in 90:
		await physics_frame
		if hero.turns != before:
			break
	hero.set_physics_process(false)
	return hero.get_node_or_null(^"FrostTraceBolt") as Bolt


func _land(shot: Bolt) -> Trace:
	for i in 91:
		if not is_instance_valid(shot) or shot.is_queued_for_deletion():
			break
		await physics_frame
	return hero.get_node_or_null(^"FrostTrace") as Trace


func _rate(e: EnemyActor3D, want: float) -> bool:
	return absf(e._eclipse_rate - want) < 0.0001


func _automatic() -> void:
	_setup()
	var slots := E.slots_for(hero.merc_data).map(func(s): return s.id)
	print("LOADOUT ", slots, " model=", hero.model_look, " class=", hero.merc_data.merc_class)
	_check(ID not in slots and DEF.candidate and ID not in E.pool("ice", "basic"), "일반 마법사 미배정 시안")
	_check(DEF.power == 1.0 and DEF.radius == 1.25 and DEF.duration == 1.8 and DEF.thaw == 0.25 and DEF.slow_factor == 0.82 and DEF.cooldown == 5.0, "서리 자국 시험 수치")
	_check(E.cast(DEF, AT, 100, 30, stage, hero, foe) == 0, "발사 표식 전 강제 호출 금지")
	var shot := await _turn(0.3)
	print("AUTO ", hero.steps, " marker=", hero.marker, " tip=", hero.tip, " cd=", hero._skill_cds, " skill=", hero.last_skill)
	_check(shot != null and hero.marker and hero.steps > 1 and hero.turns == 1, "지상 유나의 실제 공격 차례와 지팡이 표식")
	if shot == null:
		return
	_check(hero.last_skill == DEF.name and is_equal_approx(hero._skill_cds[ID], 5.0), "발사 시점에 5초 대기 한 번")
	_check(hero.tip.distance_to(shot.global_position) < 0.03 and shot.has_node(^"FrostTip"), "지팡이 끝의 실제 냉기탄")
	_check(shot.foe == foe and signals.size() == 1 and signals[0] == [hero.fired_at, foe.get_instance_id()], "공격 대상과 공격 신호 유지")
	_check(foe.current_hp == HP and not hero.has_node(^"FrostTrace"), "비행 중 피해와 자국 없음")
	var before := foe.global_position
	foe.global_position += Z * 2.0
	next.global_position = foe.global_position + Z * 1.24
	var impact := foe.global_position
	var trace := await _land(shot)
	_check(foe.current_hp == HP - 100 and hits.size() == 1 and hits[0][1] == 100, "속성 숙련과 함께 써도 직접 피해는 평타 1.00배")
	_check(trace != null, "생존 적의 발밑에 자국 생성")
	if trace == null:
		return
	print("TRACE ", hits, " place=",trace.global_position," age=",trace.age," entries=",entries)
	_check(trace.global_position.is_equal_approx(impact) and trace.global_position != before, "발사 뒤 이동한 선두의 실제 적중 위치")
	_check(trace._born == hits[0][0] and entries.size() == 1 and entries[0] == [trace._born, next.get_instance_id()], "적중 순간 기존 후속 적에게 즉시 적용")
	_check(_rate(foe, 1.0) and _rate(next, 0.82) and next.current_hp == HP, "최초 대상 제외와 뒤따른 적 무피해")
	_check(trace._art._sheet.mesh.size == Vector2(2.5, 2.5) and trace._art._rim != null, "실제 반경과 바닥·가장자리 크기 일치")
	_check(trace._art._sound.playing and trace._art._sound.bus == &"SFX" and trace._art._sound.stream.get_length() < 0.3, "얇은 얼음 전용 타격음")
	_check(trace._art.has_node(^"IceFootprint"), "진입 시 얼음 발자국")
	hero.global_position += X * 2
	foe.global_position += X * 2
	await _ticks(2)
	_check(trace.global_position.is_equal_approx(impact), "마법사와 선두 이동 뒤에도 자국 월드 위치 고정")
	foe.global_position = impact
	await _ticks(2)
	_check(_rate(foe, 1.0), "최초 대상이 돌아와도 같은 자국에서 제외")
	_check(hero._target == foe and hero.defense_point == AT and hero.turns == 1, "명령·공격 대상과 차례 유지")


func _deposit(who: MercenaryActor3D, point: Vector3, skip: EnemyActor3D) -> Trace:
	Trace.leave(who, point, point + Vector3.UP * 2.1, skip.get_instance_id(), DEF)
	return who.get_node(^"FrostTrace") as Trace


func _edges() -> void:
	_setup()
	var p := foe.global_position
	next.global_position = p + Z * 1.251
	var trace := _deposit(hero, p, foe)
	_check(_rate(next, 1.0) and entries.is_empty(), "반경 1.25 바깥 제외")
	next.global_position = p + Z * 1.25
	await _ticks(2)
	_check(_rate(next, 0.82) and entries.size() == 1, "경계에 닿을 때 진입")
	next.global_position -= Z * 0.84
	await _ticks(2)
	next.global_position -= Z * 0.84
	await _ticks(2)
	var prints := trace._art.get_children().filter(func(c): return c is MeshInstance3D and c.mesh == Trace.Art._mesh(&"boot"))
	_check(prints.size() == 3 and entries.size() == 1, "한 번 진입해 실제로 이동한 거리에서 세 걸음")
	next.global_position = p + X * 1.26
	await _ticks(1)
	var before := trace.age
	await _ticks(6)
	_check(_rate(next, 0.82 + 0.18 * 6.0 / 15.0), "이탈 후 6틱에 서리 배율만 선형 복원")
	print("EXIT ", trace.age - before, " rate=",next._eclipse_rate)
	next.global_position = p
	await _ticks(1)
	_check(_rate(next, 0.82) and entries.size() == 2, "녹는 도중 다시 들어오면 한 배율 복구")
	await _ticks(14)
	_check(_rate(next, 0.82) and next._eclipse_rates.size() == 1, "이전 이탈 시한이 새 진입을 풀지 않음")
	next.global_position = p + X * 2.1
	await _ticks(15)
	_check(next._eclipse_rate < 1.0 and next._eclipse_rate > 0.98, "이탈 14틱에 잔여 서리")
	await _ticks(1)
	_check(_rate(next, 1.0) and next._eclipse_rates.is_empty(), "이탈 15틱에 원래 이동으로 복귀")
	_setup()
	trace = _deposit(hero, foe.global_position, foe)
	var outside := _enemy(foe.global_position - Z * 1.5)
	await _ticks(108)
	_check(trace.active and _rate(next, 0.82), "만료 직전까지 1.8초 유지")
	await _ticks(1)
	_check(not trace.active and is_equal_approx(trace.age, 1.8) and _rate(next, 0.82), "1.8초에 새 진입 중지, 기존 감속 해빙 시작")
	outside.global_position = trace.global_position
	await _ticks(8)
	_check(_rate(outside, 1.0) and _rate(next, 0.916), "해빙 중 새 적 제외와 8틱 잔여 배율")
	var melt := float(trace._art._sheet.get_instance_shader_parameter(&"thaw_progress"))
	_check(is_equal_approx(melt, 8.0 / 15.0) and trace._art._rim.scale.y < 0.65, "지면과 결정의 해빙 진행도 동기화")
	await _ticks(7)
	_check(not is_instance_valid(trace) and _rate(next, 1.0) and next._eclipse_rates.is_empty(), "2.05초에 서리와 이동 제약 모두 종료")


func _filters() -> void:
	_setup()
	var p := foe.global_position
	var far := _enemy(p + X * 0.9 + Vector3.UP * 0.12)
	var high := _enemy(p + X)
	high.on_wall = true
	var climber := _enemy(p)
	if climber._climber == null:
		climber._climber = WallClimber3D.new(climber)
		climber.add_child(climber._climber)
	climber._climber.phase = WallClimber3D.Phase.CLIMB
	var boss := _enemy(p, R.BOSS)
	var elite := _enemy(p, R.COMMANDER)
	var siege := _enemy(p, R.SIEGE)
	var ranked := _enemy(p)
	ranked.set_meta(&"tier", "elite")
	var ghost := _enemy(p)
	ghost.add_to_group(&"ghosts_3d")
	var common := _enemy(p - Z * 0.8, R.RANGED)
	var assassin := _enemy(p + Z * 0.8, R.ASSASSIN)
	var dead := _enemy(p)
	dead.die()
	var trace := _deposit(hero, p, foe)
	_check(entries.size() == 3 and _rate(next, 0.82) and _rate(common, 0.82) and _rate(assassin, 0.82), "살아 있는 일반 지상 적만 적용하며 사수도 포함")
	for e in [far, high, climber, boss, elite, siege, ranked, ghost]:
		_check(_rate(e, 1.0), "층·성벽·등반·보스·지휘관·공성·정예·망령 제외 " + str(e.get_instance_id()))
	climber._climber.phase = WallClimber3D.Phase.TOP
	common.on_wall = true
	assassin.global_position.y += 3.0
	await _ticks(2)
	_check(_rate(climber, 1.0) and _rate(common, 1.0) and _rate(assassin, 1.0), "다른 층으로 넘어간 적은 즉시 해제")
	_check(trace._tracks.size() == 1, "제외된 적은 이동 배율을 보유하지 않음")
	_setup()
	var wall := Node3D.new()
	wall.set_meta(&"wall_style", WallRampart3D.STYLE)
	stage.add_child(wall)
	hero.mount_wall(AT + Vector3.UP * 5, wall)
	_check(await _turn() == null and hero.on_wall and hero.turns == 1 and not hero._skill_cds.has(ID), "성벽 위 마법사는 서리 자국 미사용")
	await _ticks(56)
	_setup()
	foe.on_wall = true
	_check(await _turn() == null and not hero._skill_cds.has(ID), "성벽 위 표적에 서리 자국 미사용")
	await _ticks(56)
	_setup()
	foe.global_position.y = 0.75
	_check(await _turn() == null and not hero._skill_cds.has(ID), "층 차이 난 표적 제외")
	await _ticks(56)
	_setup()
	hero._skill_cds[ID] = 1.7
	_check(await _turn() == null and hero.turns == 1 and hero.last_skill != DEF.name, "재사용 중 기존 공격 차례 유지")
	await _ticks(56)


func _force_evade() -> void:
	for i in 100:
		seed(i)
		if randf() < Runes3D.evade_chance({"steam": 1.0}):
			seed(i)
			return


func _contact() -> void:
	_setup()
	var shot := await _turn()
	foe.die()
	_check(await _land(shot) == null and hits.is_empty() and hero._skill_cds.has(ID), "선행 사망 시 이미 발사한 대기만 남음")
	_setup()
	shot = await _turn()
	stage.remove_child(foe)
	stage.add_child(foe)
	_check(await _land(shot) == null and hits.is_empty(), "비행 중 표적을 뺐다 붙여도 탄이 부활하지 않음")
	_setup()
	shot = await _turn()
	foe.queue_free()
	_check(await _land(shot) == null and hits.is_empty() and entries.is_empty(), "비행 중 표적 제거")
	_setup()
	shot = await _turn()
	foe.global_position.y += 3.0
	_check(await _land(shot) == null and hits.is_empty(), "비행 중 다른 층으로 이동한 표적 제외")
	_setup()
	foe.current_hp = 100
	var point := foe.global_position
	var trace := await _land(await _turn())
	_check(trace != null and hits.size() == 1 and (not is_instance_valid(foe) or not foe.alive), "이 냉기탄이 처치한 경우 자국 생성")
	_check(trace != null and trace.global_position.is_equal_approx(point) and _rate(next, 0.82), "처치 자리에서 즉시 후속 적 감속")
	_setup()
	shot = await _turn()
	foe.rune_fx = {"steam": 1.0}
	_force_evade()
	trace = await _land(shot)
	_check(foe.get_meta(&"rune_missed", false) and hits.is_empty() and trace == null, "회피는 빗나감으로 처리")
	_setup()
	Runes3D.Combat.shield(foe, "earth", 0.1)
	trace = await _land(await _turn())
	_check(foe.current_hp == HP and trace != null and _rate(next, 0.82), "보호막이 전부 흡수해도 닿은 자리는 결빙")
	_setup()
	hero.rune_fx = {"fire": 1.0}
	foe.armor = 0.75
	Runes3D.Combat.shield(foe, "earth", 0.05)
	trace = await _land(await _turn())
	_check(foe.current_hp == HP - 15 and trace != null and hits.size() == 1, "기존 방어 0.75와 보호막 60 적용 뒤 15 피해")
	_check(foe.has_node(^"RuneBurn") and foe.get_node(^"RuneBurn").per_second == roundi(100.0 * 0.125), "기술 화상 12.5% 보존")
	_check(Runes3D.Combat.state(hero).get("actions", 0) == 1 and not DEF.has("rune_action"), "룬 행동 한 번과 공용 정의 불변")
	_check(next.current_hp == HP and not next.has_node(^"RuneBurn"), "후속 적은 룬·직접 피해 제외")


func _terrain() -> void:
	_setup()
	var gate := _gate()
	gate.set_open(false)
	var shot := await _turn()
	_check(shot != null and hero._skill_cds.has(ID), "발사된 탄은 닫힌 문에 막혀도 대기 사용")
	_check(await _land(shot) == null and hits.is_empty(), "닫힌 성문을 통과하지 않음")
	_setup()
	gate = _gate(11.8)
	shot = await _turn()
	await _ticks(4)
	gate.set_open(false)
	_check(await _land(shot) == null and hits.is_empty() and _rate(next, 1.0), "비행 중 문 닫힘에 탄과 자국 모두 차단")
	_setup()
	gate = _gate(7.0)
	shot = await _turn()
	for i in 60:
		if not is_instance_valid(shot) or shot.global_position.x < AT.x - 12.5:
			break
		await physics_frame
	_check(is_instance_valid(shot) and hits.is_empty(), "성문 통과 뒤 적중 전 구간")
	gate.set_open(false)
	_check(await _land(shot) != null and hits.size() == 1, "이미 지난 문이 닫혀도 그 앞에서 정상 적중")
	_setup()
	shot = await _turn()
	_box(stage, AT - X * 12 + Vector3.UP * 3.5, Vector3(0.12, 7, 10), CollisionLayers3D.WALL)
	_check(await _land(shot) == null and hits.is_empty(), "비행 구간의 얇은 벽도 통과하지 않음")
	_setup()
	var point := foe.global_position
	var wall := _box(stage, point - X * 0.5 + Vector3.UP, Vector3(0.08, 2, 10), CollisionLayers3D.WALL)
	await _ticks(2)
	_deposit(hero, point, foe)
	_check(_rate(next, 1.0) and entries.is_empty(), "반경 안이라도 벽에 가린 적은 감속 제외")
	wall.free()
	await _ticks(2)
	_check(_rate(next, 0.82) and entries.size() == 1, "가림이 걷히면 그때부터 감속")
	gate = _gate(16.0)
	gate.set_open(false)
	await _ticks(1)
	_check(_rate(next, 1.0) and next._eclipse_rates.is_empty(), "닫힌 성문이 가로막으면 잔여 감속도 제거")
	gate.set_open(true)
	await _ticks(2)
	_check(_rate(next, 0.82) and entries.size() == 2, "재개방 후 남은 자국 안에서는 한 번만 적용")


## 월식의 합류 판정까지는 전용 검사에서 다룬다. 여기서는 실제 봉합 타격부터 해제까지 겹친다.
func _eclipse(point: Vector3) -> Node3D:
	const Eclipse := preload("res://scripts/eclipse_suture_3d.gd")
	var moon := Eclipse.new()
	moon.center = point
	moon.entries = [point - X * 3, point + X * 3]
	moon._power = 1
	moon._def = E.SKILLS.s_eclipse_suture
	moon._born = Engine.get_physics_frames()
	moon.top_level = true
	hero.add_child(moon)
	moon.global_position = moon.center
	moon._art = Eclipse.ART.new()
	moon.add_child(moon._art)
	moon._art.start(moon.center, moon.entries, moon._def)
	var hits_in_ring: Array[EnemyActor3D] = [next]
	moon._land(hits_in_ring)
	return moon


func _stack() -> void:
	_setup()
	var second := _mage(AT + Z * 3)
	var p := foe.global_position
	var first := _deposit(hero, p, foe)
	await _ticks(18)
	var other := _deposit(second, p, foe)
	_check(_rate(next, 0.82) and next._eclipse_rates.size() == 2, "두 자국이 겹쳐도 0.82 한 번만 적용")
	_check(not other._art.has_node(^"IceFootprint"), "겹친 서리에 같은 발자국을 중복 생성하지 않음")
	await _ticks(106)
	_check(not is_instance_valid(first) and other.active and _rate(next, 0.82) and next._eclipse_rates.size() == 1, "먼저 생긴 자국만 해제")
	await _ticks(18)
	_check(_rate(next, 1.0) and next._eclipse_rates.is_empty(), "나중 자국도 풀리면 원상 복귀")
	_setup()
	second = _mage(AT + Z * 3)
	first = _deposit(hero, p, foe)
	var stronger := DEF.duplicate()
	stronger.slow_factor = 0.74
	Trace.leave(second, p, p + Vector3.UP, next.get_instance_id(), stronger)
	_check(_rate(next, 0.82) and _rate(foe, 0.74), "최초 대상 제외는 각자의 자국에만 적용")
	var third := _enemy(p + Z)
	await _ticks(3)
	_check(_rate(third, 0.74) and third._eclipse_rates.size() == 2, "다른 세기 두 자국 중 가장 강한 것만 적용")
	second.free()
	_check(_rate(third, 0.82) and _rate(foe, 1.0), "강한 출처가 제거되면 약한 출처만 남음")
	var speed := next.move_speed
	RangedSkills3D._slow(next, 0.45, 0.4)
	_check(is_equal_approx(next.move_speed, speed * 0.45) and _rate(next, 0.82), "냉기탄의 원래 이동 속도 효과 보존")
	await _ticks(30)
	_check(is_equal_approx(next.move_speed, speed) and _rate(next, 0.82), "기존 냉기탄 만료가 서리 배율을 지우지 않음")
	_setup()
	first = _deposit(hero, p, foe)
	var moon := _eclipse(p)
	_check(_rate(next, 0.0) and next.current_hp == HP - 1 and next._eclipse_rates.size() == 2, "월식 봉합 실제 타격은 서리 위에서도 이동 정지")
	await _ticks(48)
	_check(_rate(next, 0.0), "월식 해제 직전 정지 유지")
	await _ticks(1)
	_check(not is_instance_valid(moon) and _rate(next, 0.82), "월식 0.8초 종료 후 남은 서리 적용")
	moon = _eclipse(p)
	first.free()
	_check(_rate(next, 0.0) and next._eclipse_rates.size() == 1, "서리 제거로 월식 정지가 풀리지 않음")
	await _ticks(49)
	_check(_rate(next, 1.0), "월식 단독 만료 후 정상 복귀")
	_setup()
	second = _mage(AT + Z * 3)
	second.merc_data.merc_class = C.ARCHER
	foe.global_position -= Z * 5.0
	_deposit(hero, p, foe)
	const Snare := preload("res://scripts/path_snare_3d.gd")
	_check(Snare.launch(second, p, E.SKILLS.bow_path_snare, 10), "서리 위로 실제 길목 멈춤살 발사")
	await _ticks(21)
	_check(_rate(next, 0.0) and next._eclipse_rates.size() == 2 and next.current_hp < HP, "멈춤살 덫은 서리 안에서도 한 명을 붙잡음")
	await _ticks(38)
	_check(_rate(next, 0.82) and next._eclipse_rates.size() == 1, "멈춤살 0.6초 해제 뒤 서리 유지")


func _clocks() -> void:
	_setup()
	var shot := await _turn(0.15)
	hero.set_physics_process(true)
	await _ticks(2)
	var pos := shot.global_position
	var age := shot.age
	var cd: float = hero._skill_cds[ID]
	clock.set_time_scale(0.0)
	await _ticks(16)
	_check(paused and shot.global_position == pos and shot.age == age and hero._skill_cds[ID] == cd, "전술 정지 중 탄두·대기·비행 시간 동결")
	clock.set_time_scale(2.0)
	await _ticks(1)
	age = shot.age
	cd = hero._skill_cds[ID]
	await _ticks(4)
	_check(is_equal_approx(shot.age - age, 8 * DT) and is_equal_approx(cd - hero._skill_cds[ID], 8 * DT), "2배속 비행과 대기의 전술 시간 일치")
	var trace := await _land(shot)
	hero.set_physics_process(false)
	_check(trace != null and hits.size() == 1 and _rate(next, 0.82), "2배속 적중 한 번")
	if trace == null:
		clock.set_time_scale(1.0)
		return
	await _ticks(5)
	_check(is_equal_approx(trace.age, 10 * DT), "2배속 자국 수명")
	age = trace.age
	clock.set_time_scale(0.0)
	await _ticks(17)
	_check(trace.age == age and _rate(next, 0.82) and trace._art._sheet.visible, "정지 중 바닥과 감속 유지")
	clock.set_time_scale(2.0)
	var prev := trace.age
	for i in 55:
		if not trace.active:
			break
		prev = trace.age
		await physics_frame
	# 정지를 푼 물리 틱에는 엔진에서 이미 산출한 1배속 delta가 들어올 수 있다.
	print("THAW threshold ", prev, " -> ", trace.age)
	_check(not trace.active and prev < 1.8 and trace.age >= 1.8 - 0.00001 and trace.age - prev <= 2 * DT + 0.00001, "배속과 정지 뒤 1.8초를 넘는 첫 물리 틱에 해빙 시작")
	var before := trace.age
	await _ticks(3)
	age = trace.age
	var rate := next._eclipse_rate
	var thaw: float = trace._art._sheet.get_instance_shader_parameter(&"thaw_progress")
	var progress := (age - 1.8) / 0.25
	print("THAW progress ", age, " rate=", rate, " shader=", thaw)
	_check(is_equal_approx(age - before, 0.1) and is_equal_approx(rate, 0.82 + 0.18 * progress) and is_equal_approx(thaw, progress), "2배속 3틱에 0.1초 해빙")
	clock.set_time_scale(0.0)
	await _ticks(13)
	_check(trace.age == age and rate == next._eclipse_rate and trace._art._sheet.get_instance_shader_parameter(&"thaw_progress") == thaw, "정지 중 해빙과 배율 동결")
	clock.set_time_scale(2.0)
	await _ticks(6)
	_check(not is_instance_valid(trace) and _rate(next, 1.0), "2배속에서도 해빙 끝에 제약 정리")
	clock.set_time_scale(1.0)
	await _ticks(2)


func _clean() -> void:
	_setup()
	var trace := _deposit(hero, foe.global_position, foe)
	stage.remove_child(next)
	_check(_rate(next, 1.0) and trace._tracks.is_empty(), "후속 적 장면 이탈 즉시 해제")
	stage.add_child(next)
	await _ticks(2)
	_check(_rate(next, 0.82) and trace._tracks.size() == 1, "유효하게 복귀한 적 재진입")
	next.die()
	await _ticks(2)
	_check(trace._tracks.is_empty(), "감속 대상 사망 시 참조 해제")
	_setup()
	trace = _deposit(hero, foe.global_position, foe)
	hero.alive = false
	await _ticks(2)
	_check(not is_instance_valid(trace) and _rate(next, 1.0), "시전자 사망 후 감속 정리")
	_setup()
	var shot := await _turn()
	hero.queue_free()
	await _ticks(58)
	_check(not is_instance_valid(shot) and hits.is_empty() and _rate(next, 1.0), "발사 후 시전자 제거에 미적중 탄 정리")
	_setup()
	trace = _deposit(hero, foe.global_position, foe)
	world.remove_child(stage)
	_check(not trace.active and trace._tracks.is_empty() and _rate(next, 1.0), "장면 분리 시 같은 프레임에 이동 원복")
	world.add_child(stage)
	await _ticks(4)
	_check(not is_instance_valid(trace) and _rate(next, 1.0), "장면 재부착 시 자국 부활 없음")
	_setup()
	trace = _deposit(hero, foe.global_position, foe)
	stage.queue_free()
	await _ticks(6)
	_check(not is_instance_valid(trace) and not is_instance_valid(stage), "장면 종료와 전용 연출 정리")


func _recast() -> void:
	_setup()
	hero.merc_data.attack_interval = 1.0
	hero._attack_cd = 0.4
	hero.set_physics_process(true)
	var start := Engine.get_physics_frames()
	var turns := []
	var releases := []
	for i in 425:
		await physics_frame
		if hero.turns > turns.size():
			turns.append(hero.fired_at - start)
			if is_equal_approx(float(hero._skill_cds.get(ID, 0.0)), DEF.cooldown):
				releases.append(hero.fired_at - start)
	hero.set_physics_process(false)
	await _ticks(125)
	print("RECAST turns=", turns, " releases=", releases)
	_check(turns.size() == 7 and signals.size() == 7, "연속 자동 공격에서 원래 공격 차례 보존")
	_check(releases.size() == 2 and releases[1] - releases[0] == 300, "5초와 정확히 맞물리는 공격 차례에 재사용")
	_check(entries.size() == 2 and _rate(next, 1.0), "두 번 모두 후속 적 감속과 원복")
	_check(hits.size() == 7 and foe.current_hp == HP - 700, "대기 중 평타와 섞여도 합계 피해 700")
	_check(hero._target == foe and hero.defense_point == AT, "반복 발사 뒤 표적과 방어 지점 유지")
