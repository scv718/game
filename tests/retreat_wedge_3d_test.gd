extends SceneTree

## 시험 인스턴스의 장착 칸만 바꾸고 시전과 공격 표식은 본편 경로를 사용한다.
const E := preload("res://scripts/element_skills_3d.gd")
const RW := preload("res://scripts/retreat_wedge_3d.gd")
const Plan := RW.Plan
const MERC := preload("res://scenes/mercenary_3d.tscn")
const FOE := preload("res://scenes/enemy_3d.tscn")
const GATE := preload("res://scenes/gate_3d.tscn")
const C := MercenaryData.MercClass
const M := MercenaryActor3D.MercState
const R := MonsterRoles3D.Role
const S := EnemyActor3D.EnemyState
const ZONE := MercenaryData.DefenseZone
const ID := "dagger_retreat_wedge"
const DEF := E.SKILLS.dagger_retreat_wedge
const HOME := Vector3(20, 0, 10)
const X := Vector3.RIGHT
const Z := Vector3.BACK
const Y := Vector3.UP
const LINE := HOME + Z * 1.60

class Trial extends MercenaryActor3D:
	var slots: Array
	var turns := []
	var step_count := 0

	func _ground_skill_slots() -> Array:
		var out := []
		for id in slots:
			out.append({"id": id, "def": E.SKILLS[id], "unlock": 5})
		return out

	func _attack_step() -> void:
		step_count += 1
		var prior := _attack_cd
		super._attack_step()
		if _attack_cd > prior:
			turns.append([Engine.get_physics_frames(), last_skill, _model3d.released_now(),
					_model3d._player.current_animation, float(_skill_cds.get(ID, 0.0))])


var world: Node3D
var arena: Node3D
var clock: Node
var hero: Trial
var protected: MercenaryActor3D
var chasers: Array[EnemyActor3D]
var direct: EnemyActor3D
var checks := 0
var failures := 0
var releases := []
var effects := []
var start: int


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
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 60.0
	cam.position = HOME + Vector3(35, 35, 0)
	cam.rotation_degrees = Vector3(-45, 90, 0)
	world.add_child(cam)
	node_added.connect(_added)
	await _ticks(3)
	await _automatic()
	await _selection()
	await _interrupt()
	await _crossing()
	await _terrain()
	await _tactical()
	await _cleanup()
	await _live()
	clock.set_time_scale(1.0)
	world.free()
	root.get_node(^"AudioManager").stop_all()
	await _ticks(8)
	print("RETREAT_WEDGE checks=%d failures=%d" % [checks, failures])
	quit(0 if failures == 0 else 1)


func _added(n: Node) -> void:
	if n.name.begins_with("Wedge"):
		effects.append([str(n.name), Engine.get_physics_frames() - start])


func _count(label: String) -> int:
	return effects.filter(func(v): return v[0].begins_with(label)).size()


func _box(position: Vector3, size: Vector3, layer: int) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.collision_layer = layer
	b.collision_mask = 0
	var shape := CollisionShape3D.new()
	var mesh := BoxShape3D.new()
	mesh.size = size
	shape.shape = mesh
	b.add_child(shape)
	b.position = position
	arena.add_child(b)
	return b


func _actor(pos: Vector3, role: int) -> MercenaryActor3D:
	var d := MercenaryData.new("wedge_test_" + str(pos), "지원 시험", role)
	d.set_defense_zone(ZONE.WEST)
	d.set_meta("grade", "epic")
	d.level = 5
	d.attack_damage = 100
	d.max_hp = 1200
	d.move_speed = 80.0
	MercSprite3D.assign_look(d.id, "rw_trial")
	var a := MERC.instantiate() as MercenaryActor3D
	if role == C.ROGUE:
		a.set_script(Trial)
		a.model_look = "dagger_shadow_scout"
	else:
		a.model_look = "crossbow_ranger" if role == C.ARCHER else ("grove_herbalist" if role == C.HEALER else "greatstaff_mage")
	a.merc_data = d
	a.position = pos
	arena.add_child(a)
	a.defense_point = pos
	a.set_physics_process(false)
	return a


func _foe(pos: Vector3) -> EnemyActor3D:
	var e := FOE.instantiate() as EnemyActor3D
	e.records_death = false
	MonsterRoles3D.apply(e, R.ASSASSIN)
	e.max_hp = 1000
	e.attack_damage = 17
	e.attack_interval = 0.8
	e.move_speed = 14.0
	e.position = pos
	arena.add_child(e)
	e.set_physics_process(false)
	e._target = protected
	e.state = S.ATTACK
	e.velocity = Z * e.move_speed
	e._attack_cd = 0.0
	e._slice = 0
	EnemyGrid3D.invalidate()
	return e


func _setup(count := 2, at_post := true, role := C.ARCHER, kit := [ID]) -> void:
	if is_instance_valid(arena):
		arena.free()
	arena = Node3D.new()
	world.add_child(arena)
	chasers.clear()
	effects.clear()
	releases.clear()
	direct = null
	_box(HOME - Y * 0.25, Vector3(65, 0.5, 65), CollisionLayers3D.GROUND)
	protected = _actor(HOME, role)
	protected.retreat(HOME + Z * 20.0)
	protected.velocity = Z * 10.0
	for i in count:
		chasers.append(_foe(HOME - Z * 7.0 + X * (i - (count - 1) * 0.5)))
	hero = _actor(HOME + X * 8.0, C.ROGUE) as Trial
	hero.slots = kit
	if at_post:
		hero.order_hold()
	else:
		direct = _foe(hero.position - Z * 2.8)
		direct.velocity = Vector3.ZERO
		direct._target = hero
		hero._target = direct
		hero.state = M.ATTACK
	hero._attack_cd = 0.0
	hero.attack_performed.connect(func(t): releases.append([Engine.get_physics_frames() - start, t]))
	await _ticks(2)
	start = Engine.get_physics_frames()


func _line() -> RW:
	for n in protected.get_children():
		if n is RW and not n.is_queued_for_deletion():
			return n
	return null


func _preview() -> void:
	hero.set_physics_process(true)
	await physics_frame
	protected.position = HOME + Z * 3.0


func _release() -> RW:
	await _preview()
	await _ticks(18)
	hero.set_physics_process(false)
	return _line()


func _automatic() -> void:
	_check(DEF.name == "퇴로 쐐기" and DEF.candidate and DEF.tier == "high", "미배정 에픽 도적 후보")
	for mode in ["hold", "idle", "combat"]:
		await _setup(2, mode != "combat")
		if mode == "idle":
			hero.set_drafted(false)
			hero._target = null
			hero.state = M.IDLE
			hero._idle_scan_left = 0.0
		var site := hero.position
		var dest := hero.defense_point
		var original := hero._target
		_check(E.cast(DEF, site, 100, 4.0, arena, hero) == 0, mode + " 표식 전 강제 호출 불가")
		await _preview()
		var mark := _line()
		_check(is_instance_valid(mark) and not mark.planted and _count("WedgePreview") == 1, mode + " 준비 시작")
		if not is_instance_valid(mark):
			print("PREVIEW MISSING ", hero.turns, hero.state, hero.velocity, protected.state, protected.velocity)
			continue
		_check(mark.global_position.is_equal_approx(LINE) and mark.plan.extent.is_equal_approx(Vector2(-2.5, 2.5)), mode + " 0.3초 뒤 지점에서 1.4 뒤, 폭 5")
		_check(is_zero_approx(mark.plan.side.dot(Z)) and mark.plan.axis == Z, mode + " 뒤로 움직이는 방향에 수직")
		await _ticks(17)
		_check(hero._skill_cds.get(ID, 0.0) == 0.0 and releases.is_empty() and not mark.planted, mode + " 17틱까지 대기와 판정 없음")
		await physics_frame
		hero.set_physics_process(false)
		print("WEDGE TURN ", [mode, hero.turns, effects, releases, hero._target, hero.state])
		_check(hero.step_count == 19 and releases.size() == 1 and releases[0] == [18, null], mode + " 실제 공격 차례 18틱 뒤 지원 신호")
		_check(mark.planted and _count("WedgeLine") == 1 and hero._skill_cds.get(ID) == 14.0, mode + " 설치 순간 대기 14초")
		_check(hero.turns.size() == 1 and hero.turns[0][1] == DEF.name and hero.turns[0][2], mode + " 본편 단검 표식 확인")
		_check(hero.position == site and hero.defense_point == dest and hero._target == original, mode + " 도적 방어점과 적대 대상 보존")
		_check(not is_instance_valid(direct) or direct.current_hp == 1000, mode + " 동시 평타 없음")
		protected.position += X + Z * 2.0
		await _ticks(2)
		_check(mark.global_position.is_equal_approx(LINE) and mark.triggered.is_empty(), mode + " 아군 이동 뒤에도 고정")


func _selection() -> void:
	await _setup(2, false)
	for kind in [C.ARCHER, C.MAGE, C.HEALER, C.ROGUE, C.WARRIOR, C.SWORDSMAN, C.LANCER]:
		protected.merc_data.merc_class = kind
		_check((Plan.select(hero, DEF) != null) == (kind in [C.ARCHER, C.MAGE, C.HEALER]), "후열 직업 선별 %s" % C.keys()[kind])
	protected.merc_data.merc_class = C.ARCHER
	protected.state = M.RETURN_TO_DEFENSE_ZONE
	_check(Plan.select(hero, DEF) == null, "자동 복귀는 후퇴 명령에서 제외")
	protected.move_to_point(HOME + Z * 15.0)
	_check(Plan.select(hero, DEF) != null, "지정 위치 재집결 중 엄호")
	protected.attack_move_to(HOME + Z * 15.0)
	_check(Plan.select(hero, DEF) == null, "공격 이동은 제외")
	protected.retreat(HOME + Z * 20.0)
	protected.defense_point = HOME + Z * 16.0
	protected.regroup()
	_check(Plan.select(hero, DEF) != null, "구역 재집결 중 엄호")
	protected.retreat(HOME + Z * 20.0)
	protected.velocity = Vector3.ZERO
	_check(Plan.select(hero, DEF) == null, "명령만 남고 정지한 후열은 제외")
	protected.velocity = -Z * 10.0
	_check(Plan.select(hero, DEF) == null, "퇴각 목표와 반대로 걷는 후열 제외")
	protected.velocity = Z * 10.0
	protected.on_wall = true
	_check(Plan.select(hero, DEF) == null, "성벽 위 제외")
	protected.on_wall = false
	hero.position = HOME + X * 12.01
	_check(Plan.select(hero, DEF) == null, "도적 12유닛 밖 제외")
	hero.position = HOME + X * 12.0
	_check(Plan.select(hero, DEF) != null, "도적 반경 경계 포함")
	hero.position = HOME + X * 8.0
	var other := chasers[1]
	for role in [R.RANGED, R.COMMANDER, R.BOSS, R.SIEGE, R.SUPPORT]:
		other.role = role
		_check(Plan.select(hero, DEF) == null, "일반 근접 외 추격자 제외 %s" % R.keys()[role])
	other.role = R.ASSASSIN
	other.set_meta("tier", "elite")
	_check(Plan.select(hero, DEF) == null, "정예 추격자 제외")
	other.set_meta("tier", "common")
	other.on_wall = true
	_check(Plan.select(hero, DEF) == null, "성벽 위 추격자 제외")
	other.on_wall = false
	other.position.y = 0.27
	_check(Plan.select(hero, DEF) == null, "추격자와 층 차이 제외")
	other.position.y = 0.0
	other._attack_cd = 0.3
	_check(Plan.select(hero, DEF) != null, "공격 직후 재추격 중인 적 포함")
	other.velocity = X * 10.0
	_check(Plan.select(hero, DEF) == null, "횡이동 제외")
	other.velocity = Z * 12.0
	other._target = hero
	_check(Plan.select(hero, DEF) == null, "서로 다른 표적 추격은 제외")
	other._target = protected
	other.state = S.MOVE
	_check(Plan.select(hero, DEF) == null, "이전 표적만 남은 행군 제외")
	other.state = S.ATTACK
	other._shadow_decoy = arena
	_check(Plan.select(hero, DEF) == null, "허상 쪽으로 유인된 적 제외")
	other._shadow_decoy = null
	other.set_eclipse_rate(110, 0.0)
	_check(Plan.select(hero, DEF) == null, "정지된 추격자 제외")
	other.set_eclipse_rate(110, 1.0)
	await _setup(1, false)
	hero.set_physics_process(true)
	await _ticks(42)
	_check(_count("WedgePreview") == 0 and direct.current_hp < 1000 and not hero._skill_cds.has(ID), "한 명 추격 때 정상 평타")
	await _setup(2, false, C.MAGE, ["dagger_slow", ID])
	protected.state = M.IDLE
	hero.set_physics_process(true)
	await _ticks(42)
	_check(_count("WedgePreview") == 0 and hero._skill_cds.has("dagger_slow") and not hero._skill_cds.has(ID), "무명령이면 다음 기술")
	await _setup(2, false, C.ARCHER, [ID, "dagger_twin"])
	hero.set_physics_process(true)
	await _ticks(42)
	_check(_count("WedgePreview") == 0 and hero._skill_cds.has("dagger_twin"), "상위 기술 우선순위 유지")
	await _setup(2, true, C.HEALER, [ID, "dagger_twin"])
	var support := await _release()
	_check(is_instance_valid(support) and support.planted and not hero._skill_cds.has("dagger_twin"), "직접 표적이 없으면 상위 단검 공격을 남기고 치료사 엄호")
	await _setup(2, true, C.ARCHER, ["dagger_twin"])
	hero.set_physics_process(true)
	await _ticks(24)
	_check(hero.turns.is_empty() and hero.step_count == 0 and _line() == null, "기존 단검 장비는 제자리에서 공격 차례를 만들지 않음")
	for mode in ["idle", "solo"]:
		await _setup(2 if mode == "idle" else 1)
		if mode == "idle":
			protected.state = M.IDLE
		hero.set_physics_process(true)
		await _ticks(24)
		_check(hero.step_count == 0 and hero.turns.is_empty() and _line() == null, "엄호 조건이 없을 때 제자리 공격 호출 없음 " + mode)
	await _setup()
	hero._attack_cd = 0.55
	hero.set_physics_process(true)
	await _ticks(25)
	_check(_count("WedgePreview") == 0 and releases.is_empty(), "공격 대기 중 제자리 발동 없음")
	await _setup()
	hero.order_move(HOME + X * 16.0)
	_check(RW.at_post(hero, hero._ground_skill_slots()).is_empty() and hero.defense_point.x == HOME.x + 16.0, "도적의 이동 명령 보존")
	hero.retreat(HOME + X * 8.0 + Z * 12.0)
	_check(RW.at_post(hero, hero._ground_skill_slots()).is_empty() and hero.state == M.RETREAT, "도적의 퇴각 명령 보존")


func _interrupt() -> void:
	for mode in ["turn", "stop", "pass", "retarget", "death", "absent", "floor", "gate", "caster"]:
		await _setup(2, false)
		await _preview()
		var line := _line()
		_check(line != null and not line.planted, "예고 중 조건 변경 " + mode)
		await _ticks(12)
		match mode:
			"turn":
				protected.retreat(protected.position + X * 15.0)
				protected.velocity = X * 10.0
			"stop":
				protected.velocity = Vector3.ZERO
			"pass":
				protected.position = LINE + Z * 7.0
				for e in chasers:
					e.position.z = LINE.z + 0.10
			"retarget":
				chasers[0]._target = hero
			"death":
				protected.take_damage(5000)
			"absent":
				chasers[1].queue_free()
			"floor":
				protected.position.y = 0.4
			"gate":
				var door := _gate(LINE)
				door.set_open(false)
			"caster":
				hero.retreat(hero.position)
		await _ticks(30)
		_check(not hero._skill_cds.has(ID) and _count("WedgeLine") == 0, "실패 차례 기술 대기 없음 " + mode)
		_check(not is_instance_valid(line) and not is_instance_valid(hero._wedge), "예고 정리 " + mode)
		if mode == "caster":
			_check(hero.state == M.RETREAT and releases.is_empty(), "도적의 퇴각 우선")
		else:
			_check(not releases.is_empty() and releases[0][1] == direct and direct.current_hp < 1000, "무효화 뒤 기존 공격 복귀 " + mode)


func _gate(p: Vector3) -> Gate3D:
	var g := GATE.instantiate() as Gate3D
	g.setup("west")
	g.position = p
	arena.add_child(g)
	g.set_open(true)
	return g


func _cross(e: EnemyActor3D, x := 0.0, z := 0.2) -> void:
	e.position = LINE + X * x + Z * z
	e.velocity = Z * 11.0
	EnemyGrid3D.invalidate()


func _crossing() -> void:
	await _setup(5)
	var line := await _release()
	if line == null:
		_check(false, "다섯 추격자 설치")
		return
	protected.position = LINE + Z * 10.0
	for i in 5:
		_cross(chasers[i], i - 2, [-0.8, -0.6, -0.3, -0.3, -0.1][i])
	await physics_frame
	for i in 5:
		_cross(chasers[i], i - 2, [0.2, 0.4, 0.7, 0.7, 0.9][i])
	await physics_frame
	_check(line.triggered == [chasers[4].get_instance_id(), chasers[2].get_instance_id(), chasers[3].get_instance_id()], "같은 틱 교차 시각 우선, 동시 교차는 개체 번호")
	_check(_count("WedgeFlash") == 3 and _count("WedgeAnkle") == 3, "실제 교차 지점 세 곳만 발동")
	_check(not is_instance_valid(line._line) and is_zero_approx(line.remaining), "세 명 뒤 선만 즉시 소멸")
	for i in 5:
		var e := chasers[i]
		_check(is_equal_approx(e._eclipse_rate, 0.58 if i >= 2 else 1.0), "선 통과 상한 %d" % i)
		_check(e.current_hp == 1000 and e._target == protected and e.state == S.ATTACK, "적 체력·공격 대상·추격 유지 %d" % i)
	await _ticks(53)
	_check(line._slowed.size() == 3 and is_equal_approx(chasers[2]._eclipse_rate, 0.58), "53틱에는 감속 유지")
	await physics_frame
	_check(not is_instance_valid(line) and chasers.all(func(e): return e._eclipse_rates.is_empty()), "0.9초째 전원 해제")
	await _setup()
	line = await _release()
	protected.position = LINE + Z * 6.0
	var a := chasers[0]
	var b := chasers[1]
	var outsider := _foe(LINE - Z * 1.0)
	outsider._target = hero
	_cross(a, 0.0, -0.2)
	_cross(b, 2.61, -0.2)
	await physics_frame
	_cross(a, 0.0, 0.0)
	_cross(b, 2.61, 0.1)
	_cross(outsider)
	await physics_frame
	_check(line.triggered == [a.get_instance_id()] and _count("WedgeFlash") == 1, "경계 접촉 포함, 끝 바깥과 다른 표적 제외")
	_check(a.velocity.is_equal_approx(Z * 11.0 * 0.58) and is_equal_approx(a.move_speed, 14.0), "실제 이동만 감속하고 원본 속력 보존")
	var before := protected.current_hp
	a.position = protected.position - Z * 2.9
	a._tick_attack(0.016)
	_check(protected.current_hp < before and a._attack_cd > 0.0 and a._target == protected, "감속된 적도 사거리 안에서 즉시 공격")
	await _ticks(54)
	_cross(a, 0.0, -0.6)
	_cross(b, 0.0, -0.6)
	await physics_frame
	_check(line.triggered.size() == 1, "반대 방향으로 선을 지날 때 미발동")
	_cross(a)
	_cross(b)
	b._target = hero
	await physics_frame
	_check(line.triggered.size() == 1 and is_equal_approx(a._eclipse_rate, 1.0) and is_equal_approx(b._eclipse_rate, 1.0), "이미 감속된 적의 재통과 및 표적 변경 제외")
	_cross(b, 1.5, -0.2)
	b._target = protected
	await physics_frame
	_cross(b, 1.5, 0.5)
	await physics_frame
	_check(line.triggered.size() == 2 and is_equal_approx(b._eclipse_rate, 0.58), "추격 재개 후 처음 넘은 적만 새로 감속")
	await _setup()
	line = await _release()
	await _ticks(119)
	_check(line.planted and line.remaining > 0.0 and is_instance_valid(line._line), "119틱에는 미사용 선 유지")
	await physics_frame
	_check(not is_instance_valid(line) and _count("WedgeFlash") == 0, "2초 미사용 만료, 섬광 없음")
	await _setup()
	line = await _release()
	protected.position = LINE + Z * 7.0
	await _ticks(118)
	_cross(chasers[0], 0.0)
	await physics_frame
	_cross(chasers[1], 1.0, -0.7)
	await physics_frame
	_check(is_instance_valid(line) and not is_instance_valid(line._line) and is_equal_approx(chasers[0]._eclipse_rate, 0.58), "막판 발동은 선 만료와 별도로 0.9초 보장")
	_cross(chasers[1], 1.0, 0.6)
	await _ticks(53)
	_check(not is_instance_valid(line) and _count("WedgeFlash") == 1, "만료 뒤 새 통과자 제외 및 남은 효과 정리")


func _terrain() -> void:
	await _setup()
	var gate := _gate(LINE)
	gate.set_open(false)
	_check(Plan.select(hero, DEF) == null, "폐쇄 즉시 유효 지면에서 제외")
	await _ticks(2)
	_check(Plan.select(hero, DEF) == null, "닫힌 문 위에 설치 불가")
	gate.set_open(true)
	await _ticks(2)
	_check(Plan.select(hero, DEF) != null, "열린 문 통행 복귀")
	var line := await _release()
	protected.position = LINE + Z * 9.0
	_cross(chasers[0])
	gate.set_open(false)
	await physics_frame
	_check(not is_instance_valid(line) and is_equal_approx(chasers[0]._eclipse_rate, 1.0), "설치 뒤 문이 닫히면 문을 관통하지 않음")
	await _setup()
	_box(HOME + Y + X * 4.0, Vector3(0.5, 3.0, 10.0), CollisionLayers3D.WALL)
	await _ticks(2)
	_check(Plan.select(hero, DEF) == null, "벽 너머 도적은 지원하지 않음")
	await _setup()
	_box(LINE + Y - X * 2.12, Vector3(0.45, 2.0, 1.1), CollisionLayers3D.WALL)
	await _ticks(2)
	line = await _release()
	_check(is_instance_valid(line) and line.plan.extent.y < 2.0 and is_equal_approx(line.plan.extent.x, -2.5), "한쪽만 막히면 열린 부분까지 설치")
	protected.position = LINE + Z * 7.0
	_cross(chasers[0], -2.1, -0.8)
	_cross(chasers[1], 2.3, -0.8)
	await physics_frame
	_cross(chasers[0], -2.1, 0.1)
	_cross(chasers[1], 2.3, 0.1)
	await physics_frame
	_check(is_equal_approx(chasers[0]._eclipse_rate, 1.0) and is_equal_approx(chasers[1]._eclipse_rate, 0.58), "잘린 끝은 통과해도 감속 없음")
	await _setup()
	line = await _release()
	protected.position = LINE + Z * 7.0
	_box(LINE + Y + Z * 3.0, Vector3(8, 3, 0.6), CollisionLayers3D.WALL)
	await physics_frame
	_cross(chasers[1])
	await physics_frame
	_check(line.triggered.is_empty(), "통과 시점에 후열과 벽으로 갈라지면 제외")


func _tactical() -> void:
	await _setup()
	await _preview()
	await _ticks(6)
	var line := _line()
	var ready := line.remaining
	clock.set_time_scale(0.0)
	await _ticks(16)
	_check(is_equal_approx(line.remaining, ready) and not line.planted and releases.is_empty(), "전술 정지 중 예고와 단검 유지")
	clock.set_time_scale(1.0)
	await _ticks(12)
	_check(line.planted and _count("WedgePreview") == 1 and _count("WedgeLine") == 1, "정지 해제 후 남은 준비만 진행")
	protected.position = LINE + Z * 7.0
	var a := chasers[0]
	_cross(a, -0.6)
	await physics_frame
	var cd: float = hero._skill_cds[ID]
	var time := line.remaining
	var mark: MeshInstance3D = line._slowed[a.get_instance_id()].mark
	clock.set_time_scale(0.0)
	await _ticks(28)
	_check(line.remaining == time and is_equal_approx(hero._skill_cds[ID], cd), "정지 중 설치 시간과 기술 대기 고정")
	_check(is_equal_approx(a._eclipse_rate, 0.58) and mark.visible, "정지 중 발목 잔상과 감속 유지")
	clock.set_time_scale(2.0)
	await physics_frame
	var prior: float = hero._skill_cds[ID]
	await _ticks(8)
	_check(is_equal_approx(prior - hero._skill_cds[ID], 16.0 / 60.0), "2배속 대기 시간")
	hero.set_physics_process(false)
	clock.set_time_scale(1.0)
	for rate in [1.0, 2.0]:
		clock.set_time_scale(rate)
		await _setup()
		await _preview()
		line = _line()
		var prep_ticks := roundi(18.0 / rate)
		await _ticks(prep_ticks)
		hero.set_physics_process(false)
		_check(line.planted and releases[0][0] == prep_ticks, "0.30초 설치 %s" % rate)
		protected.position = LINE + Z * 7.0
		_cross(chasers[0])
		await physics_frame
		mark = line._slowed[chasers[0].get_instance_id()].mark
		var slowed := roundi(54.0 / rate)
		await _ticks(slowed - 1)
		_check(is_instance_valid(mark) and is_equal_approx(chasers[0]._eclipse_rate, 0.58), "해제 직전 발목과 감속 %s" % rate)
		await physics_frame
		_check(not is_instance_valid(mark) and chasers[0]._eclipse_rates.is_empty(), "0.90초에 발목과 감속 동시 해제 %s" % rate)
		await _ticks(roundi(120.0 / rate) - slowed - 2)
		_check(is_instance_valid(line) and line.remaining > 0.0, "만료 직전 잔여 선 %s" % rate)
		await physics_frame
		_check(not is_instance_valid(line), "설치 후 2.0초 만료 %s" % rate)
		clock.set_time_scale(1.0)


func _cleanup() -> void:
	await _setup()
	var other := _actor(HOME - X * 8.0, C.ROGUE) as Trial
	other.slots = [ID]
	other.order_hold()
	other._attack_cd = 0.0
	other.set_physics_process(true)
	var line := await _release()
	other.set_physics_process(false)
	protected.position = LINE + Z * 7.0
	var a := chasers[0]
	a.set_eclipse_rate(401, 0.82)
	_cross(a)
	await physics_frame
	_check(a._eclipse_rates.size() == 3 and is_equal_approx(a._eclipse_rate, 0.58), "두 쐐기와 기존 서리 배율은 곱하지 않음")
	a.set_eclipse_rate(402, 0.0)
	await physics_frame
	_check(a.is_eclipse_bound(), "다른 출처의 이동 정지가 더 강함")
	line.queue_free()
	await physics_frame
	_check(a._eclipse_rates.size() == 3 and a.is_eclipse_bound(), "선 하나를 제거해도 나머지 출처 보존")
	a.set_eclipse_rate(402, 1.0)
	_check(is_equal_approx(a._eclipse_rate, 0.58), "정지 해제 후 남은 쐐기 배율")
	await _ticks(53)
	_check(is_equal_approx(a._eclipse_rate, 0.82) and a._eclipse_rates.size() == 1, "쐐기 해제 뒤 서리만 유지")
	for mode in ["death", "ally", "enemy", "caster", "scene"]:
		await _setup()
		line = await _release()
		protected.position = LINE + Z * 7.0
		a = chasers[0]
		_cross(a)
		await physics_frame
		var mark: MeshInstance3D = line._slowed[a.get_instance_id()].mark
		match mode:
			"death": protected.take_damage(5000)
			"ally": protected.queue_free()
			"enemy": arena.remove_child(a)
			"caster": hero.queue_free()
			"scene": arena.queue_free()
		await _ticks(2)
		if mode == "caster":
			_check(is_instance_valid(line) and is_equal_approx(a._eclipse_rate, 0.58), "설치가 끝나면 보호 대상이 선을 소유")
			await _ticks(54)
			_check(not is_instance_valid(mark) and is_equal_approx(a._eclipse_rate, 1.0), "도적 소실 후에도 정상 해제")
		elif mode == "enemy":
			_check(line._slowed.is_empty() and a._eclipse_rates.is_empty() and not is_instance_valid(mark), "이탈한 적에게 출처와 잔상이 남지 않음")
			a.free()
		else:
			_check(not is_instance_valid(mark) and not is_instance_valid(line), "선과 잔상 정리 " + mode)
			_check(not is_instance_valid(a) or a._eclipse_rates.is_empty(), "속도 상태 정리 " + mode)
	await _setup()
	await _preview()
	line = _line()
	hero.queue_free()
	await _ticks(2)
	_check(not is_instance_valid(line) and _count("WedgeLine") == 0, "예고 도중 도적 제거")


func _live() -> void:
	var region := NavigationRegion3D.new()
	var nav := NavigationMesh.new()
	nav.vertices = PackedVector3Array([Vector3(-16, 0, -16), Vector3(60, 0, -16), Vector3(60, 0, 46), Vector3(-16, 0, 46)])
	nav.add_polygon(PackedInt32Array([0, 1, 2, 3]))
	region.navigation_mesh = nav
	world.add_child(region)
	await _ticks(3)
	var trial := []
	for kit: Array in [[], [ID]]:
		await _setup(2, true, C.ARCHER, kit)
		var goal := protected.get_retreat_point()
		hero.position = HOME + X * 10.5
		hero.order_hold()
		hero._attack_cd = 0.09
		hero.set_physics_process(true)
		protected.velocity = Vector3.ZERO
		protected.set_physics_process(true)
		for e in chasers:
			e.velocity = Vector3.ZERO
			e.set_physics_process(true)
		var arrival := -1
		var damage := -1
		var first := -1
		var far := 0.0
		var kept := true
		var was_slow := [false, false]
		var closed := false
		# 본편의 경로 재탐색 제한은 실제 밀리초다. 프레임 제한이 없는 헤드리스에서도
		# 이 구간만 60Hz를 넘겨 달리지 않게 하여 실제 적 AI의 재탐색 기회를 보존한다.
		var origin_ms := Time.get_ticks_msec()
		for tick in range(1, 203):
			var wait_ms := origin_ms + roundi(1000.0 * tick / 60.0) - Time.get_ticks_msec()
			if wait_ms > 0:
				OS.delay_msec(wait_ms)
			await physics_frame
			if first == -1 and protected.current_hp < 1200:
				first = tick
			if arrival < 0 and protected.velocity.is_zero_approx() and protected.position.distance_to(goal) <= MercenaryActor3D.REACH_DISTANCE:
				arrival = tick
				damage = 1200 - protected.current_hp
			for j in 2:
				if chasers[j]._target != protected:
					kept = false
				if is_equal_approx(chasers[j]._eclipse_rate, 0.58):
					was_slow[j] = true
				elif was_slow[j]:
					closed = true
			if tick == 88:
				far = protected.position.distance_to(chasers[0].position)
		trial.append([arrival, damage, first, far])
		print("WEDGE LIVE ", [kit, trial[-1], was_slow, kept, releases, effects, hero.position, protected.position, chasers[0].position])
		_check(arrival > 0 and first > 0, "실전 길찾기와 적의 실제 근접 공격 " + str(kit))
		_check(kept and protected.get_retreat_point() == goal and hero.position.distance_to(hero.defense_point) < 0.1, "퇴각과 제자리 명령 및 적 표적 보존 " + str(kit))
		_check(was_slow == ([false, false] if kit.is_empty() else [true, true]), "쐐기 사용 시 두 추격자만 감속 " + str(kit))
		if not kit.is_empty():
			_check(closed and hero.turns.size() == 1 and hero.turns[0][2] and _count("WedgeFlash") == 2, "실전 단검과 두 발동 후 해제")
	_check(absi(trial[0][0] - trial[1][0]) <= 1 and trial[0][1] > trial[1][1], "도착 시각 차이 1틱 이내, 도중 받은 피해 감소")
	_check(trial[0][2] < trial[1][2] and trial[0][3] < trial[1][3], "첫 피격 지연과 후열 거리 증가")
