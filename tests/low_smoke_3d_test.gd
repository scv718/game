extends SceneTree

## 실제 원거리 평타와 도적의 시험 슬롯을 사용한다. 전장 배정이나 피격 로직은 시험에서 덮어쓰지 않는다.
const E := preload("res://scripts/element_skills_3d.gd")
const RF := preload("res://scripts/return_fire_3d.gd")
const Smoke := preload("res://scripts/low_smoke_3d.gd")
const Field := Smoke.Field
const MERC := preload("res://scenes/mercenary_3d.tscn")
const FOE := preload("res://scenes/enemy_3d.tscn")
const GATE := preload("res://scenes/gate_3d.tscn")
const ID := "dagger_low_smoke"
const DEF := E.SKILLS.dagger_low_smoke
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
	var support := 0
	var selected: Node
	var aim_at := -1

	func _ground_skill_slots() -> Array:
		var slots: Array = []
		for key in kit:
			slots.append({"id":key, "def":E.SKILLS[key], "unlock":10})
		return slots

	func _attack_step() -> void:
		steps += 1
		if not _post_order.is_empty():
			support += 1
		var ready := _attack_cd <= 0.0
		super._attack_step()
		if is_instance_valid(_smoke_aim):
			selected = _smoke_aim.ally
			if aim_at < 0:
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
	await _selection()
	await _interruption()
	await _directions()
	await _terrain()
	await _layers()
	await _overlap()
	await _clocks()
	await _cleanup()
	clock.set_time_scale(1.0)
	world.free()
	root.get_node("AudioManager").stop_one_shots()
	await _ticks(12)
	await create_timer(0.1, true, false, true).timeout
	print("LOW_SMOKE checks=%d failures=%d" % [checks, failures])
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
	var data := MercenaryData.new("smoke_test_%d" % seq, "연막 시험", C.ROGUE if trial else C.WARRIOR)
	data.set_defense_zone(ZONE.WEST)
	data.set_meta("grade", "rare" if trial else "common")
	data.level = 10
	data.max_hp = HP
	data.attack_damage = 100
	data.attack_interval = 4.0
	MercSprite3D.assign_look(data.id, "trial_rogue" if trial else "trial_warrior")
	var a := MERC.instantiate()
	if trial:
		a.set_script(Trial)
	a.merc_data = data
	a.model_look = "dagger_shadow_scout" if trial else "shield_bulwark"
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


func _setup(kit := [ID], post := true) -> void:
	if is_instance_valid(stage):
		stage.free()
	stage = Node3D.new()
	world.add_child(stage)
	shots.clear()
	hurts.clear()
	hero = _merc(AT, true)
	hero.kit = kit
	ally = _merc(AT - X * 5.0, false)
	foe = _enemy(AT - X * 15.0)
	if post:
		hero.order_hold()
	else:
		front = _enemy(AT + Z * 2.0, R.CHARGER)
		hero._target = front
		hero.state = MercenaryActor3D.MercState.ATTACK
	foe.attack_performed.connect(func(_t): shots.append(Engine.get_physics_frames()))
	ally.hit_taken.connect(func(_d): hurts.append(Engine.get_physics_frames()))


func _fire(e: EnemyActor3D, unit: MercenaryActor3D) -> int:
	var hp := unit.current_hp
	e._target = unit
	e.state = EnemyActor3D.EnemyState.ATTACK
	e._attack_cd = 0.0
	e._self_defense_cd = 0.3
	e._tick_attack(DT)
	return hp - unit.current_hp


func _reports() -> Array:
	return get_nodes_in_group(RF.REPORTS).filter(func(h): return not h.is_queued_for_deletion())


func _force_evade() -> void:
	for i in 100:
		seed(i)
		if randf() < Runes3D.evade_chance({"steam":1.0}):
			seed(i)
			return


func _fields() -> Array:
	return get_nodes_in_group(Field.FIELDS)


func _pick() -> MercenaryActor3D:
	return Smoke._pick(hero, DEF)


func _field() -> Field:
	for f in _fields():
		if f.get_parent() == hero:
			return f
	return null


func _turn(a: Trial, limit := 50) -> void:
	var before := a.turns
	a.set_physics_process(true)
	for i in limit:
		await physics_frame
		if a.turns != before:
			break
	a.set_physics_process(false)


func _automatic() -> void:
	_setup()
	_check(DEF.candidate and DEF.name == "낮은 연막" and ID not in E.CLASS_LOADOUTS[C.ROGUE].dagger_shadow_scout, "기존 도적 배정과 분리")
	_check(DEF.reach == 9.0 and DEF.window == 1.0 and DEF.windup == 0.24 and DEF.cooldown == 10.0, "사거리·피격 기한·설치 시간·기본 대기")
	_check(DEF.radius == 2.4 and DEF.duration == 2.5 and DEF.reduction == 0.35 and DEF.limit == 2, "반경·지속·감경·한도")
	_check(E.cast(DEF, AT, 10, 9.0, stage, hero) == 0 and _fields().is_empty(), "준비와 무기 표식이 없으면 미설치")
	foe.set_physics_process(true)
	await _ticks(4)
	foe.set_physics_process(false)
	_check(shots.size() == 1 and shots == hurts and HP - ally.current_hp == 40, "실제 적 사격과 체력 감소가 같은 틱")
	_check(_reports().size() == 1 and _pick() == ally, "맞불 사격과 연막의 피격 정보")
	hero._attack_cd = 0.12
	await _turn(hero)
	var area := _field()
	_check(area != null and hero.steps > 1 and hero.support > 1 and hero.turns == 1, "직접 칠 적이 없는 제자리 _attack_step")
	print("SUPPORT ", hero.aim_at, " ", hero.fired_at, " ", hero.steps, " ", hero.marker, " ", hero._skill_cds, " ", hero.state)
	if area == null:
		return
	_check(hero.marker and hero.fired_at - hero.aim_at == 15, "0.24초를 지난 첫 물리 틱과 단검 표식에서 설치")
	_check(hero.last_skill == DEF.name and hero._skill_cds[ID] == 10.0, "설치 때 재사용 시작")
	_check(hero._target == null and hero.defense_point == AT and hero.drafted, "자리 지키기 명령 보존")
	_check(area.global_position == ally.global_position and area.remaining == 2.5 and area.charges == 2, "두 발이 남은 지상 영역")
	_check(area._art._fog.size() == 11 and area._art._counts.all(func(m): return m.visible), "낮은 연무와 두 신호")
	_check(_fire(foe, ally) == 26 and area.charges == 1 and _reports().size() == 2, "후속 사격 40에서 26, 한 번 감경과 기록 유지")
	_check(area._art._counts[0].visible and not area._art._counts[1].visible, "한 발의 신호만 남음")
	var other := _merc(ally.global_position + Z, false)
	_check(_fire(foe, other) == 26 and area.charges == 0 and _fields().is_empty(), "같은 틱 다른 용병이 둘째 발을 나눔")
	_check(area._art._counts.all(func(m): return not m.visible), "두 번째에 신호 소멸")
	_check(_fire(foe, ally) == 40 and shots.size() == 4 and _reports().size() == 4, "같은 틱 세 번째 사격부터 원래 피해")
	await _ticks(18)
	_check(not is_instance_valid(area), "소진 뒤 연출 정리")
	_setup([ID], false)
	_fire(foe, ally)
	await _turn(hero)
	_check(hero.turns == 1 and hero.marker and hero.support == 0 and _field() != null, "실제 교전 공격 차례에서도 자동 설치")
	_check(hero._target == front and front.current_hp == HP and hero._attack_cd > 0.0, "원래 적을 유지하고 같은 차례 추가 평타 없음")
	_check(hero.selected == ally and hero.fired_at - hero.aim_at == 15, "교전 중에도 0.24초 준비")
	_setup([ID], false)
	await _turn(hero)
	_check(hero.turns == 1 and front.current_hp == HP - 100 and not hero._skill_cds.has(ID), "피격 없으면 원래 단검 평타 한 번")
	_setup([ID])
	await _turn(hero, 6)
	_check(hero.steps == 0 and hero.turns == 0 and _fields().is_empty(), "조건 없는 제자리 대기")

func _begin(post := true) -> void:
	_setup([ID], post)
	_fire(foe, ally)
	hero.set_physics_process(true)
	await _ticks(5)
	_check(is_instance_valid(hero._smoke_aim) and hero._skill_cds.is_empty() and _fields().is_empty(), "설치 표식 전 대기와 구역 없음")


func _selection() -> void:
	_setup()
	_check(_pick() == null, "아직 피해 없는 아군")
	var far := _merc(AT - X * 9.0, false)
	var near := _merc(AT + Z * 1.0, false)
	_fire(foe, near)
	_fire(foe, far)
	_check(_pick() == near, "동시 피격이면 가까운 아군")
	await _ticks(1)
	_fire(foe, far)
	_check(_pick() == far, "9유닛 경계의 더 최근 피해 우선")
	far.global_position -= X * 0.002
	_check(_pick() == near, "9유닛 바깥 제외")
	near.global_position = AT + Z * 5.0
	far.global_position = AT - X * 5.0
	_fire(foe, near)
	var tie := near if near.get_instance_id() < far.get_instance_id() else far
	_check(_pick() == tie, "동시 동거리 인스턴스 순서")
	_fire(foe, near)
	_fire(foe, far)
	_check(_pick() == tie, "피격 신호 순서와 무관")
	_setup()
	_fire(foe, ally)
	ally.merc_data.set_defense_zone(ZONE.EAST)
	_check(_pick() == null, "다른 방어 구역 제외")
	hero.merc_data.set_defense_zone(ZONE.EAST)
	_check(_pick() == null, "구역 변경 전 사격 기록 제외")
	_fire(foe, ally)
	_check(_pick() == ally, "현재 구역에서 다시 피격")
	ally.on_wall = true
	_check(_pick() == null, "성벽 위 아군 제외")
	ally.on_wall = false
	ally.global_position += Vector3.UP * 0.3
	_check(_pick() == null, "다른 층 아군 제외")
	ally.global_position -= Vector3.UP * 0.3
	hero.on_wall = true
	_check(Smoke.at_post(hero, hero._ground_skill_slots()).is_empty(), "성벽 도적 제외")
	hero.on_wall = false
	hero.merc_data.merc_class = C.ARCHER
	_check(Smoke.at_post(hero, hero._ground_skill_slots()).is_empty(), "다른 직업 제외")
	_setup()
	var archer := _enemy(AT + X * 10.0)
	_check(_fire(archer, hero) == 40 and _pick() == hero, "사격을 맞은 도적 자신")
	await _turn(hero)
	_check(_field() != null and _field().global_position == hero.global_position, "자기 발밑에 제자리 설치")
	_setup()
	_fire(foe, ally)
	foe.free()
	_check(_pick() == ally, "사수 소실 뒤에도 유효한 아군 피격")
	await _ticks(61) # physics_frame은 해당 틱의 노드 처리 직전에 온다.
	_check(_pick() == ally and is_equal_approx(ally.get_node(^"LowSmokeHit").age, 1.0), "피격 1초 경계 포함")
	await _ticks(1)
	_check(_pick() == null, "1초 초과 기록 만료")
	_setup()
	_fire(foe, ally)
	await _ticks(51)
	await _turn(hero, 19)
	_check(hero.aim_at >= 0 and hero.turns == 0 and hero._skill_cds.is_empty(), "준비 도중 1초 초과 시 미설치")
	_setup(["dagger_slow", ID], false)
	await _turn(hero)
	_check(hero._skill_cds.has("dagger_slow") and not hero._skill_cds.has(ID), "무피격이면 다음 유효 기술")
	_setup([ID, "dagger_twin"], false)
	_fire(foe, ally)
	await _turn(hero)
	_check(hero._skill_cds.has("dagger_twin") and hero.aim_at < 0, "공격 차례의 상위 기술 순서 보존")
	_setup([ID, "dagger_twin"])
	_fire(foe, ally)
	await _turn(hero)
	_check(_field() != null and not hero._skill_cds.has("dagger_twin"), "제자리에서 공격 전용 칸 건너뛰기")
	_setup()
	hero._skill_cds[ID] = 0.5
	_fire(foe, ally)
	await _turn(hero, 12)
	_check(hero.aim_at < 0, "남은 재사용 시간 보존")
	hero._skill_cds[ID] = 1e-13
	await _turn(hero)
	_check(hero.turns == 1 and hero._skill_cds[ID] == 10.0, "부동소수점 잔여 시간과 다음 차례")
	_setup()
	_fire(foe, ally)
	foe.free()
	hero.set_drafted(false)
	hero._idle_scan_left = 0.0
	await _turn(hero)
	_check(hero.support > 0 and _field() != null, "일반 대기 도적도 엄호")
	_setup()
	_fire(foe, ally)
	var close := _enemy(AT + Z * 2.0, R.CHARGER)
	_check(Smoke.at_post(hero, hero._ground_skill_slots()).is_empty(), "직접 칠 적이 있으면 통상 공격 흐름")
	_check(close.alive and hero._target == null, "지원 검색이 표적을 지정하지 않음")


func _interruption() -> void:
	await _begin()
	ally.global_position += Z * 1.2
	await _ticks(12)
	var area := _field()
	_check(area != null and area.global_position.distance_to(ally.global_position) < 0.001, "설치 시점의 도착지로 갱신")
	if area != null:
		var site := area.global_position
		ally.global_position += Z * 4.0
		hero.order_move(AT + Z * 6.0)
		await _ticks(5)
		_check(area.global_position == site and hero.defense_point == AT + Z * 6.0, "설치 뒤 이동 명령과 무관한 고정 지면")
		_check(_fire(foe, ally) == 40 and area.charges == 2, "벗어난 아군에게 이동식 보호 없음")
		ally.global_position = site
		_check(_fire(foe, ally) == 26 and area.charges == 1, "재진입하면 다시 엄호")
	await _begin(false)
	ally.global_position -= X * 5.0
	await _ticks(30)
	_check(hero.turns == 1 and not hero._skill_cds.has(ID) and front.current_hp == HP - 100, "투척 거리 초과 시 한 번의 원래 평타")
	await _begin()
	ally.merc_data.set_defense_zone(ZONE.EAST)
	await _ticks(16)
	_check(hero.turns == 0 and hero._smoke_aim == null and hero._skill_cds.is_empty(), "설치 전 구역 변경 취소")
	await _begin()
	hero.order_move(AT + Z * 12.0)
	await _ticks(2)
	_check(hero._smoke_aim == null and hero._skill_cds.is_empty() and hero.defense_point == AT + Z * 12.0, "이동 명령 우선")
	await _begin(false)
	hero.retreat(AT + X * 15.0)
	await _ticks(2)
	_check(hero._smoke_aim == null and hero._skill_cds.is_empty() and hero.state == MercenaryActor3D.MercState.RETREAT, "도적이 후퇴하면 준비 취소")
	await _begin(false)
	hero.defense_point = AT + X * 15.0
	hero.regroup()
	_check(hero.state == MercenaryActor3D.MercState.REGROUP, "기존 재집결 명령 진입")
	await _ticks(2)
	_check(hero._smoke_aim == null and hero._skill_cds.is_empty() and hero.defense_point == AT + X * 15.0, "재집결 중 가까운 적 반응을 유지하며 준비 취소")
	await _begin()
	ally.queue_free()
	await _ticks(20)
	_check(hero.turns == 0 and hero._smoke_aim == null and _fields().is_empty(), "준비 중 아군 제거")
	await _begin()
	hero.queue_free()
	await _ticks(20)
	_check(_fields().is_empty() and _fire(foe, ally) == 40, "준비 중 도적 제거")
	await _begin()
	ally.global_position.y += 0.25
	await _ticks(17)
	_check(hero.turns == 0 and _fields().is_empty(), "설치 직전 지면 차이")
	await _begin(false)
	front.queue_free()
	await _ticks(2)
	_check(hero.turns == 0 and _fields().is_empty() and hero._skill_cds.is_empty(), "교전 중 원래 표적 소실 시 진행 차례 취소")


func _place() -> Field:
	Field.place(hero, ally.global_position, DEF)
	return _field()


func _directions() -> void:
	_setup()
	var area := _place()
	var center := area.global_position
	foe.global_position = center - X * 2.4
	_check(_fire(foe, ally) == 40 and area.charges == 2, "경계에 선 사수는 안쪽")
	foe.global_position = center - X
	_check(_fire(foe, ally) == 40 and area.charges == 2, "안에서 안으로")
	ally.global_position = center + Z * 2.5
	_check(_fire(foe, ally) == 40 and area.charges == 2, "안에서 밖으로")
	foe.global_position = center - X * 8.0
	ally.global_position = center + X * 2.402
	_check(_fire(foe, ally) == 40 and area.charges == 2, "연막을 뚫고 바깥으로")
	ally.global_position = center + X * 2.4
	_check(_fire(foe, ally) == 26 and area.charges == 1, "아군 발이 경계 위에 있을 때 포함")
	ally.global_position = center
	foe.global_position = center + Z * 2.402
	_check(_fire(foe, ally) == 26 and area.charges == 0, "사수가 반경 밖으로 나온 직후")
	_setup()
	area = _place()
	ally.global_position.y = 0.2
	_check(_fire(foe, ally) == 40 and area.charges == 2 and _pick() == null, "다른 높이 피격자")
	foe.global_position.y = 0.2
	_check(_fire(foe, ally) == 40 and area.charges == 2, "사수와 아군이 함께 다른 층")
	ally.global_position.y = 0.0
	_check(_fire(foe, ally) == 40 and area.charges == 2, "다른 높이 사수")
	foe.global_position.y = 0.0
	ally.on_wall = true
	_check(_fire(foe, ally) == 40 and area.charges == 2, "성벽에 선 아군")
	ally.on_wall = false
	foe.on_wall = true
	_check(_fire(foe, ally) == 40 and area.charges == 2, "성벽에 선 적")
	foe.on_wall = false
	foe.set_meta("tier", "elite")
	_check(_fire(foe, ally) == 40 and _pick() == null and area.charges == 2, "정예 사수")
	foe.set_meta("tier", "common")
	foe.add_to_group(&"ghosts_3d")
	_check(_fire(foe, ally) == 40 and area.charges == 2, "망령 사수")
	foe.remove_from_group(&"ghosts_3d")
	ally.add_to_group(&"summons_3d")
	_check(_fire(foe, ally) == 40 and area.charges == 2, "소환물은 용병 피격에서 제외")
	ally.remove_from_group(&"summons_3d")
	_check(_fire(foe, ally) == 26 and area.charges == 1, "같은 층으로 돌아온 용병")
	_setup()
	area = _place()
	var other := _merc(ally.global_position + Z, false)
	_fire(foe, ally)
	await _ticks(1)
	_check(_pick() == ally and _reports().size() == 1, "감경 뒤 실제 손실도 피격 기록")
	_fire(foe, other)
	_check(_pick() == other and _reports().size() == 2, "다른 수신자 피격도 독립 기록")
	for role in [R.SUPPORT, R.SIEGE, R.CHARGER, R.BOSS]:
		_setup()
		area = _place()
		var e := _enemy(ally.global_position - X * 2.7, role)
		_check(_fire(e, ally) == 40 and _pick() == null and area.charges == 2, "다른 역할 %d의 원래 피해" % role)


func _terrain() -> void:
	_setup()
	_fire(foe, ally)
	var wall := _box(stage, AT - X * 2.5 + Vector3.UP, Vector3(0.2, 4, 8), CollisionLayers3D.WALL)
	await _ticks(2)
	_check(_pick() == null and Smoke.at_post(hero, hero._ground_skill_slots()).is_empty(), "벽에 막힌 투척로")
	wall.free()
	await _ticks(2)
	_check(_pick() == ally, "벽이 사라진 투척로")
	_setup()
	var gate := _gate(4.5)
	ally.global_position = AT - X * 9.0
	foe.global_position = AT - X * 18.0
	await _ticks(2)
	_fire(foe, ally)
	hero.set_physics_process(true)
	await _ticks(9)
	_check(is_instance_valid(hero._smoke_aim), "열린 문 너머 준비 진입")
	gate.set_closed()
	_check(_pick() == null, "물리 서버 갱신 전에도 문 닫힘 반영")
	await _ticks(12)
	_check(_fields().is_empty() and hero._skill_cds.is_empty(), "준비 중 문 폐쇄, 재사용 보존")
	_setup()
	gate = _gate(10.0)
	await _ticks(3)
	var area := _place()
	_check(_fire(foe, ally) == 26, "열린 성문 사이의 사격")
	gate.set_closed()
	var raw := _fire(foe, ally)
	_check(raw in [0, 40] and area.charges == 1, "닫힘 신호가 온 발은 기존 사격의 결과를 유지")
	await _ticks(3)
	_check(_fire(foe, ally) == 0 and area.charges == 1, "닫힌 성문에는 원래 사선부터 차단")
	gate.set_open(true)
	await _ticks(3)
	_check(_fire(foe, ally) == 26 and area.charges == 0, "문이 다시 열린 시점의 엄호")
	_setup()
	area = _place()
	var origin := ally.global_position
	ally.global_position = origin + Z * 2.2
	foe.global_position = ally.global_position - X * 8.0
	_box(stage, origin + Z * 1.1 + Vector3.UP, Vector3(8, 4, 0.24), CollisionLayers3D.WALL)
	await _ticks(3)
	_check(_fire(foe, ally) == 40 and area.charges == 2, "사수 사선이 열려도 연막 중심 건너편 벽 뒤면 미감경")
	_setup()
	area = _place()
	_box(stage, ally.global_position - X * 5 + Vector3.UP, Vector3(0.2, 4, 8), CollisionLayers3D.WALL)
	await _ticks(3)
	_check(not area.covers(ally, foe) and _fire(foe, ally) == 0 and area.charges == 2, "사수와 아군 사이 벽")
	_setup()
	ally.global_position = Vector3(124, 0, 110)
	hero.global_position = ally.global_position + X * 4.0
	foe.global_position = ally.global_position - X * 6.0
	_check(_fire(foe, ally) == 40 and _pick() == null, "투척 지점에 바닥이 없는 경우")


func _layers() -> void:
	_setup()
	var area := _place()
	foe.attack_damage = 0
	_check(_fire(foe, ally) == 0 and area.charges == 2 and _pick() == null, "무효 공격")
	foe.attack_damage = 40
	ally.rune_fx = {"steam":1.0}
	_force_evade()
	_check(_fire(foe, ally) == 0 and ally.get_meta("rune_missed", false) and area.charges == 2, "룬 회피 우선")
	ally.rune_fx = {}
	ally.apply_tactic_shield(50, 1.0)
	_check(_fire(foe, ally) == 0 and ally.tactic_shield == 10 and area.charges == 2, "전술 보호막 완전 흡수")
	_check(_pick() == null and _reports().is_empty(), "체력 손실이 없을 때 양쪽 모두 미기록")
	_check(_fire(foe, ally) == 20 and ally.tactic_shield == 0 and area.charges == 1, "남은 30 피해에만 0.65배 반올림")
	_setup()
	area = _place()
	Runes3D.Combat.shield(ally, "earth", 0.04)
	_check(_fire(foe, ally) == 0 and area.charges == 2 and _pick() == null, "룬 보호막 완전 흡수")
	_check(_fire(foe, ally) == 21 and area.charges == 1, "룬 보호막 잔량 8 처리 뒤 감경")
	_setup()
	area = _place()
	ally.potion_damage_taken_multiplier = 0.75
	ally.rune_fx = {"earth":1.0}
	Runes3D.Combat.shield(ally, "earth", 0.01)
	ally.apply_tactic_shield(6, 1.0)
	_check(_fire(foe, ally) == 4 and area.charges == 1 and ally.tactic_shield == 0, "40에서 물약 30, 방어 24, 룬·전술 보호막 6, 연막 4 순서")
	_setup()
	area = _place()
	foe.attack_damage = 1
	_check(_fire(foe, ally) == 1 and area.charges == 2 and _pick() == ally, "반올림으로 감소가 없어도 실제 체력 손실 기록")
	foe.attack_damage = 2
	_check(_fire(foe, ally) == 1 and area.charges == 1, "2에서 1로 실제 감소")
	foe.attack_damage = 40
	ally.current_hp = 27
	_check(_fire(foe, ally) == 26 and ally.alive and ally.current_hp == 1 and area.charges == 0, "치명타를 생존으로 바꾼 경우만 소모")
	_setup()
	area = _place()
	ally.current_hp = 26
	_check(_fire(foe, ally) == 26 and not ally.alive and area.charges == 2, "감경 뒤에도 같은 체력 0이면 횟수 보존")
	_check(_pick() == null and not area._art.has_node(^"SmokeGraze"), "사망자는 엄호 후보와 효과음 대상에서 제외")
	_setup()
	area = _place()
	foe.rune_fx = {"obsidian":1.0}
	Runes3D.Combat.shield(foe, "obsidian", 0.08)
	ally.apply_tactic_shield(40, 1.0)
	_check(_fire(foe, ally) == 10 and _reports().is_empty() and _pick() == null and area.charges == 2, "직격 완전 흡수 후 흑요석만 체력 피해")
	_setup()
	area = _place()
	foe.rune_fx = {"obsidian":1.0}
	Runes3D.Combat.shield(foe, "obsidian", 0.08)
	_check(_fire(foe, ally) == 36 and area.charges == 1 and _reports().size() == 1, "직격 26과 파생 룬 10, 직접 손실 한 번")
	_setup()
	area = _place()
	foe.rune_fx = {"fire":1.0}
	ally.apply_tactic_shield(40, 1.0)
	_check(_fire(foe, ally) == 0 and ally.has_node(^"RuneBurn") and area.charges == 2, "화상 예약은 유지")
	await _ticks(64)
	_check(HP - ally.current_hp == 10 and area.charges == 2 and _pick() == null, "예약된 첫 화상 10은 미감경·미기록")
	_setup()
	area = _place()
	foe.rune_fx = {"earth":1.0}
	ally.take_damage(10)
	Runes3D.Combat.derived(ally, 12)
	Runes3D.Combat.direct(Runes3D.Combat.action(foe, false), ally, 8)
	Runes3D.Combat.direct(Runes3D.Combat.action(foe, true), ally, 14, foe)
	_check(HP - ally.current_hp == 44 and area.charges == 2 and _pick() == null, "일반 피해 함수·룬·소유자만 있는 공격·특수기는 사격으로 추정하지 않음")
	var receipts := []
	Runes3D.Combat.direct({}, ally, 40, null, func(): receipts.append(ally.current_hp), foe)
	_check(receipts == [HP - 84] and area.charges == 2 and _pick() == null, "출처와 콜백이 있는 특수기에도 일반 사격 신호가 필요")
	_check(not area._art.has_node(^"SmokeGraze"), "실제 감경 전에는 소용돌이 없음")
	_fire(foe, ally)
	var swirl := area._art.get_node_or_null(^"SmokeGraze") as MeshInstance3D
	_check(swirl != null and absf(swirl.global_position.x - (ally.global_position.x - DEF.radius)) < 0.01, "사수 쪽 진입 경계에만 소용돌이")
	_check(Smoke.Art.rustle().data.size() > 0 and Smoke.Art.rustle().get_length() < 0.20, "짧은 천 마찰음")


func _overlap() -> void:
	_setup()
	var first := _place()
	var second := _merc(AT + Z * 3, true)
	await _ticks(9)
	Field.place(second, ally.global_position + Z, DEF)
	var other: Field = _fields().filter(func(f): return f != first)[0]
	_check(first.remaining < other.remaining and _fields().size() == 2, "서로 다른 도적의 겹친 연막")
	_check(_fire(foe, ally) == 26 and first.charges == 1 and other.charges == 2, "먼저 만료되는 한 구역만 사용")
	_check(_fire(foe, ally) == 26 and first.charges == 0 and other.charges == 2, "한 발에 한 번, 다음 연막 횟수 유지")
	_check(_fire(foe, ally) == 26 and other.charges == 1, "소진 후 남은 구역에서 보호")
	_setup()
	var mate := _merc(ally.global_position + Z, false)
	first = _place()
	other = null
	var next := _enemy(foe.global_position + Z)
	var losses := []
	ally.hit_taken.connect(func(v):
		losses.append(v)
		_fire(next, mate), CONNECT_ONE_SHOT)
	mate.hit_taken.connect(func(v):
		losses.append(v)
		losses.append(_fire(foe, ally)), CONNECT_ONE_SHOT)
	_fire(foe, ally)
	_check(losses == [26, 26, 40], "첫 피격 처리 중 두 번째와 세 번째 실제 사격")
	_check(first.charges == 0 and _fields().is_empty() and _reports().size() == 3, "재진입에도 감경 두 번과 맞불 세 건")
	_check(HP - ally.current_hp == 66 and HP - mate.current_hp == 26, "재진입 때 사수와 수신자별 체력 일치")
	_setup()
	var a := _place()
	var caster2 := _merc(AT + Z, true)
	Field.place(caster2, ally.global_position, DEF)
	var b: Field = _fields().filter(func(f): return f != a)[0]
	var marks := get_nodes_in_group(Smoke.Art.SIGNALS)
	var spacing := INF
	for i in marks.size():
		for j in range(i):
			spacing = minf(spacing, marks[i].global_position.distance_to(marks[j].global_position))
	_check(marks.size() == 4 and spacing > 1.32, "같은 지면에 설치한 두 연막의 깃 네 개가 서로 분리됨")
	var expected := a if a.get_instance_id() < b.get_instance_id() else b
	_check(_fire(foe, ally) == 26 and expected.charges == 1 and a.charges + b.charges == 3, "동시 설치도 안정적으로 하나만 적용")
	_check(marks.filter(func(m): return m.visible).size() == 3, "첫 감경에 네 깃 중 하나만 꺼짐")
	_setup()
	var rogue := _merc(AT + Z * 3.0, true) as Trial
	rogue.order_hold()
	_fire(foe, ally)
	hero.set_physics_process(true)
	rogue.set_physics_process(true)
	await _ticks(18)
	_check(hero.marker and rogue.marker and _fields().size() == 2, "시험 슬롯 두 도적의 동시 실제 설치")
	_check(_fire(foe, ally) == 26 and _fields()[0].charges + _fields()[1].charges == 3, "겹친 실전 시전의 감경은 35% 한 번")


func _clocks() -> void:
	await _begin()
	var aim := hero._smoke_aim
	var left := aim.remaining
	var p := aim._toss.global_position
	var hit := ally.get_node(^"LowSmokeHit") as Field.Hit
	var age := hit.age
	clock.set_time_scale(0.0)
	await _ticks(17)
	_check(paused and aim.remaining == left and aim._toss.global_position == p and hit.age == age, "전술 정지에서 투척과 최근 피격 동결")
	clock.set_time_scale(2.0)
	await _ticks(1)
	left = aim.remaining
	age = hit.age
	await _ticks(3)
	_check(is_equal_approx(left - aim.remaining, 0.1) and is_equal_approx(hit.age - age, 0.1), "2배속 준비와 피격 창 동기화")
	for i in 12:
		if _field() != null:
			break
		await physics_frame
	var area := _field()
	_check(area != null and hero.marker and hero.turns == 1, "배속 전환 뒤 한 번 설치")
	if area == null:
		clock.set_time_scale(1.0)
		return
	var cd: float = hero._skill_cds[ID]
	left = area.remaining
	var layer: MeshInstance3D = area._art._fog.front()
	var phase: float = layer.get_instance_shader_parameter(&"haze_age")
	clock.set_time_scale(0.0)
	await _ticks(30)
	_check(cd == hero._skill_cds[ID] and area.remaining == left and area.charges == 2, "정지에서 영역과 재사용 대기 동결")
	_check(layer.get_instance_shader_parameter(&"haze_age") == phase and not area.covers(ally, foe), "연무 렌더링도 멈추고 감경 불가")
	clock.set_time_scale(2.0)
	await _ticks(1)
	cd = hero._skill_cds[ID]
	left = area.remaining
	await _ticks(15)
	_check(is_equal_approx(left - area.remaining, 0.5) and is_equal_approx(cd - hero._skill_cds[ID], 0.5), "2배속 연막·재사용 15틱에 0.50초")
	_check(_fire(foe, ally) == 26 and area.charges == 1, "배속 중 한 발 감경")
	var thread := area._art.get_node(^"SmokeThread") as MeshInstance3D
	await _ticks(2)
	var curl := thread.transform
	clock.set_time_scale(0.0)
	await _ticks(21)
	_check(is_instance_valid(thread) and thread.transform == curl, "정지에서 화살 진입 쪽 천의 회전도 멈춤")
	clock.set_time_scale(2.0)
	await _ticks(9)
	_check(not is_instance_valid(thread), "재개 후 2배속에서 천의 회전과 소용돌이 종료")
	clock.set_time_scale(1.0)
	await _ticks(1)
	_setup()
	area = _place()
	await _ticks(150)
	_check(is_equal_approx(area.remaining, DT) and _fields().size() == 1, "지속 2.5초 직전 유효")
	_check(_fire(foe, ally) == 26 and area.charges == 1, "만료 직전 마지막 유효 사격")
	await _ticks(1)
	_check(_fields().is_empty() and _fire(foe, ally) == 40 and area.charges == 1, "2.5초에 남은 횟수와 관계없이 보호 종료")
	_check(area._art._counts.all(func(m): return not m.visible), "잔연무 중에도 만료된 신호 없음")
	await _ticks(19)
	_check(not is_instance_valid(area), "미소진 잔상 정리")
	_setup()
	clock.set_time_scale(2.0)
	await _ticks(2)
	area = _place()
	await _ticks(75)
	_check(is_equal_approx(area.remaining, DT * 2.0) and _fields().size() == 1, "2배속 74회 갱신까지 남음")
	await _ticks(1)
	_check(_fields().is_empty() and _fire(foe, ally) == 40, "2배속 75회 갱신에 만료")
	clock.set_time_scale(1.0)
	await _ticks(2)


func _cleanup() -> void:
	_setup()
	_fire(foe, ally)
	await _turn(hero)
	var area := _field()
	var mate := _merc(ally.global_position + Z, false)
	ally.free()
	await _ticks(3)
	_check(_fields().size() == 1 and _fire(foe, mate) == 26, "설치 뒤 피격 아군 소실 시 다른 아군은 남은 지면 이용")
	hero.take_damage(HP * 2)
	_check(_fields().is_empty() and _fire(foe, mate) == 40, "도적 사망 즉시 보호 종료")
	await _ticks(3)
	_check(not is_instance_valid(area), "도적 사망 뒤 연무 정리")
	_setup()
	area = _place()
	hero.queue_free()
	_check(_fire(foe, ally) == 40, "삭제 예약한 도적의 연막 미적용")
	await _ticks(2)
	_check(_fields().is_empty() and not is_instance_valid(area), "도적 제거 뒤 잔여 판정 없음")
	_setup()
	area = _place()
	var parent := hero.get_parent()
	parent.remove_child(hero)
	_check(_fields().is_empty() and _fire(foe, ally) == 40, "장면에서 도적 분리 즉시 정리")
	parent.add_child(hero)
	await _ticks(3)
	_check(not is_instance_valid(area) and _fields().is_empty(), "같은 인스턴스 재부착으로 되살아나지 않음")
	_setup()
	area = _place()
	_fire(foe, ally)
	var marks := get_nodes_in_group(Field.HITS)
	_check(not marks.is_empty() and area.charges == 1, "장면 제거 전 유효 피격과 한 발")
	stage.free()
	await _ticks(3)
	_check(_fields().is_empty() and get_nodes_in_group(Field.HITS).is_empty() and _reports().is_empty(), "장면 제거 뒤 연막·맞불 기록 정리")
	_check(not is_instance_valid(area) and not is_instance_valid(marks.front()), "연무와 감경 잔상까지 제거")
	await _begin()
	var aim := hero._smoke_aim
	stage.free()
	await _ticks(3)
	_check(not is_instance_valid(aim) and _fields().is_empty(), "투척 도중 장면 종료")
