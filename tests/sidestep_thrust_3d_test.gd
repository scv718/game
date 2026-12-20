extends SceneTree

## 실제 단검 무기 표식, 양측 공격 주기, 옆걸음과 몸체 충돌을 검사한다.
const E := preload("res://scripts/element_skills_3d.gd")
const Step := preload("res://scripts/sidestep_thrust_3d.gd")
const Contact := preload("res://scripts/vfx/skill_contact.gd")
const L := preload("res://scripts/collision_layers_3d.gd")
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
const MERC := preload("res://scenes/mercenary_3d.tscn")
const FOE := preload("res://scenes/enemy_3d.tscn")
const GATE := preload("res://scenes/gate_3d.tscn")
const C := MercenaryData.MercClass
const R := MonsterRoles3D.Role
const M := MercenaryActor3D.MercState
const ID := "dagger_sidestep"
const DEF := E.SKILLS.dagger_sidestep
const HOME := Vector3(9, 0, 9)
const CONTACT := HOME + Vector3.RIGHT * 3.1

class Trial extends MercenaryActor3D:
	var slots: Array
	var calls := 0
	var fired := []
	var marker_at := 0

	func _ground_skill_slots() -> Array:
		var result := []
		for id in slots:
			result.append({"id":id, "def":E.SKILLS[id], "unlock":5})
		return result

	func _attack_step() -> void:
		calls += 1
		var before := _attack_cd
		super._attack_step()
		if _attack_cd > before:
			marker_at = Engine.get_physics_frames()
			fired.append([marker_at, last_skill, _model3d != null and _model3d.released_now(),
				_model3d._player.current_animation if _model3d else &"", float(_skill_cds.get(ID, 0.0))])


var checks := 0
var failures := 0
var clock: Node
var world: Node3D
var field: Node3D
var hero: Trial
var foe: EnemyActor3D
var hits := []
var dealt := []
var swings := []
var started: int
var support: StaticBody3D
var glints := 0
var dust := 0
var first_tip := Vector3.ZERO


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
	print(("PASS " if ok else "FAIL ") + label)


func _ticks(count: int) -> void:
	for i in count:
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
	camera.position = HOME + Vector3(35, 35, 0)
	camera.rotation_degrees = Vector3(-45, 90, 0)
	world.add_child(camera)
	node_added.connect(_effect)
	support = _box(world, HOME - Y * 0.5, Vector3(120, 1, 120), L.GROUND)
	var region := NavigationRegion3D.new()
	var nav := NavigationMesh.new()
	nav.vertices = PackedVector3Array([Vector3(-16, 0, -16), Vector3(60, 0, -16), Vector3(60, 0, 46), Vector3(-16, 0, 46)])
	nav.add_polygon(PackedInt32Array([0, 1, 2, 3]))
	region.navigation_mesh = nav
	world.add_child(region)
	await _ticks(3)
	await _duels()
	await _selection()
	await _obstacles()
	await _late_blocks()
	await _commands()
	await _clock()
	await _teardown()
	clock.set_time_scale(1.0)
	world.free()
	root.get_node(^"AudioManager").stop_all()
	await _ticks(12)
	print("SIDESTEP_THRUST checks=%d failures=%d" % [checks, failures])
	quit(0 if failures == 0 else 1)


func _effect(n: Node) -> void:
	if n.name == &"DaggerGlint":
		glints += 1
		first_tip = Contact.tip(hero._model3d)
	if n.name == &"StepDust":
		dust += 1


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


func _new_merc(point: Vector3, trial: bool) -> MercenaryActor3D:
	var d := MercenaryData.new("test_sidestepping_" + str(trial), "시험 도적", C.ROGUE)
	d.level = 5
	d.set_meta("grade", "common")
	d.attack_damage = 100
	d.max_hp = 1600
	d.attack_interval = 0.96
	MercSprite3D.assign_look(d.id, "trial_rogue")
	var a := MERC.instantiate()
	if trial:
		a.set_script(Trial)
	a.merc_data = d
	a.model_look = "dagger_shadow_scout" if trial else "m2_veteran"
	a.position = point
	field.add_child(a)
	a.set_physics_process(false)
	return a


func _new_foe(point: Vector3, amount := 40) -> EnemyActor3D:
	var e := FOE.instantiate() as EnemyActor3D
	e.records_death = false
	MonsterRoles3D.apply(e, R.CHARGER)
	e.position = point
	e.attack_interval = 0.75
	e.move_speed = 6.0
	e.attack_damage = amount
	e.max_hp = 1000
	field.add_child(e)
	e.set_physics_process(false)
	e._target = hero
	e.state = EnemyActor3D.EnemyState.ATTACK
	e._attack_cd = 0.40
	e._slice = 0
	e.attack_performed.connect(func(m): swings.append([Engine.get_physics_frames() - started, e.get_instance_id(), m]))
	return e


func _setup(slots := [ID], role := R.CHARGER) -> void:
	if is_instance_valid(field):
		field.free()
	field = Node3D.new()
	world.add_child(field)
	hits = []
	dealt = []
	swings = []
	glints = 0
	dust = 0
	hero = _new_merc(HOME, true) as Trial
	hero.slots = slots
	foe = _new_foe(CONTACT)
	foe.role = role
	hero._attack_cd = 0.33
	hero._target = foe
	hero.state = M.ATTACK
	hero.hit_taken.connect(func(amount): hits.append([Engine.get_physics_frames() - started, amount]))
	foe.hit_taken.connect(func(amount): dealt.append([Engine.get_physics_frames() - started, amount]))
	EnemyGrid3D.invalidate()
	started = Engine.get_physics_frames()


func _fire() -> void:
	hero.set_physics_process(true)
	for i in 48:
		await physics_frame
		if not hero.fired.is_empty():
			return


func _plan() -> Vector3:
	return Step.choose(hero, foe, DEF.distance)


func _distance() -> float:
	return WorldCoords3D.distance_xz(hero.global_position, foe.global_position)


func _moved() -> float:
	return WorldCoords3D.distance_xz(hero.global_position, HOME)


func _duels() -> void:
	var times := {}
	for role in [R.CHARGER, R.ASSASSIN]:
		for kit in [[], [ID]]:
			_setup(kit, role)
			foe._slice = (3 - started % 3) % 3
			var target := foe
			var at := hero.defense_point
			await _ticks(2)
			foe.set_physics_process(true)
			await _fire()
			_check(hero.fired.size() == 1 and hero.fired[0][2] and hero.calls > 1, "본편 _attack_step의 단검 표식")
			_check(dealt == [[hero.marker_at - started, 100]] and glints == kit.size(), "무기 표식에 1배 타격, 단검 섬광 구분")
			_check(hero._target == target and foe._target == hero and hero.defense_point == at, "상호 공격 대상과 방어점 유지")
			_check(_moved() < 0.0001 and not E.is_stunned(foe), "표식에 순간 이동하거나 적을 경직시키지 않음")
			var facing := hero._visual.rotation.y
			if not kit.is_empty():
				_check(hero.last_skill == DEF.name and hero._skill_cds.get(ID, 0.0) == 6.0, "성공한 타격 표식에서 6초 대기")
				_check(hero._sidestep != null and hero.fired[0][3] == &"stance/shoulder_point", "실제 단검 찌르기 자세에서 옆걸음 시작")
				var flare := hero.get_node_or_null(^"SidestepThrust/DaggerGlint") as MeshInstance3D
				var cam := root.get_camera_3d()
				_check(flare != null and cam.unproject_position(flare.global_position).distance_to(cam.unproject_position(first_tip)) < 0.1, "화면의 섬광 중심과 단검 끝이 일치")
				_check(dust == 0, "발을 떼기 전 먼지 없음")
			var valid_motion := true
			var last := 0.0
			var peak := 0.0
			for i in 10:
				await physics_frame
				peak = maxf(peak, _distance())
				if not kit.is_empty():
					valid_motion = valid_motion and _moved() > last and _moved() - last <= 0.26 \
							and is_equal_approx(hero._visual.rotation.y, facing) and (hero._sidestep != null) == (i < 9)
				last = _moved()
			_check(absf(last - (0.0 if kit.is_empty() else 1.60)) < 0.001 and valid_motion, "0.16초 뒤 실제 몸체 거리와 찌르는 방향 유지")
			_check(hero._sidestep == null and (dust > 0) == not kit.is_empty(), "발자국은 실제 이동에만 생김")
			_check(hero._target == target and target._target == hero and hero.defense_point == at, "옆걸음 뒤 공격 명령 유지")
			if not kit.is_empty():
				_check(peak > foe.attack_range and peak < foe.attack_range * 1.5, "근접 기본 사거리를 벗어나도 유지 거리 안")
				_check(absf(hero._skill_cds[ID] - (6.0 - 10.0 / 60.0)) < 0.0001, "옆걸음 중에도 재사용 시계 진행")
			await _ticks(66)
			_check(hits.size() == 2 and dealt.size() == 2 and swings.size() == 2, "양측 다음 공격을 실제로 수행")
			_check(hero.current_hp == 1520 and foe.current_hp == 800, "피해 감소·추가 회피·추가 피해 없음")
			_check(not hero.has_node(^"SidestepThrust"), "잔여 섬광과 먼지 정리")
			if hits.size() < 2 or dealt.size() < 2:
				continue
			if kit.is_empty():
				times[role] = [hits.duplicate(true), dealt.duplicate(true)]
			elif times.has(role):
				_check(dealt == times[role][1], "첫 타격과 도적의 다음 평타 시각 보존")
				var first: int = times[role][0][0][0]
				if role == R.CHARGER:
					_check(hits == times[role][0] and foe.global_position.is_equal_approx(CONTACT), "추격하지 않는 돌격병은 원래 시각에 근접 공격 유지")
				else:
					_check(hits[0][0] > first and _distance() <= foe.attack_range and foe.global_position.x < CONTACT.x - 0.2, "암살자는 다시 접근해 첫 타격")
					_check(absi(hits[1][0] - hits[0][0] - roundi(foe.attack_interval * 60.0)) <= 1, "암살자의 다음 공격 주기 유지")


func _selection() -> void:
	_setup()
	await _ticks(2)
	_check(not E.slots_for(hero.merc_data).any(func(slot): return slot.id == ID), "시험 도적의 원본 기술 칸 유지")
	MercSprite3D.assign_look(hero.merc_data.id, "dagger_shadow_scout")
	_check(not E.slots_for(hero.merc_data).any(func(slot): return slot.id == ID), "루카 미배정")
	MercSprite3D.assign_look(hero.merc_data.id, "trial_rogue")
	_check(E.cast(DEF, HOME, 100, 4.0, field, hero, foe) == 0 and dealt.is_empty(), "표식 전 임의 호출로 피해·이동 불가")
	hero.defense_point = HOME + Z * 70
	var first := _plan()
	_check(first.x < 0 and first.z > 0 and absf(first.x + first.z) < 0.001, "먼 방어점도 옆뒤 방향 선택에만 사용")
	hero.defense_point = HOME - Z * 70
	_check(_plan().z < 0, "반대편 방어점 우선")
	hero.defense_point = HOME
	_check(_plan() == _plan() and not _plan().is_zero_approx(), "동거리도 일정한 방향")
	foe.global_position = HOME + X * 3.9
	_check(not _plan().is_zero_approx(), "접근 중인 적도 도적의 사거리 안이면 유효")
	foe.global_position = HOME + X * 4.05
	hero._in_range_target = foe
	_check(_plan().is_zero_approx(), "평타 유지 여유는 새 기술 사거리에 포함하지 않음")
	foe.global_position = CONTACT
	for role in [R.CHARGER, R.ASSASSIN, R.GUARD, R.BERSERKER, R.DISRUPTOR]:
		foe.role = role
		_check(not _plan().is_zero_approx(), "일반 근접 " + R.keys()[role])
	for role in [R.BOSS, R.COMMANDER, R.SIEGE, R.RANGED, R.SUPPORT]:
		foe.role = role
		_check(_plan().is_zero_approx(), "대상 제외 " + R.keys()[role])
	foe.role = R.CHARGER
	foe.set_meta("tier", "elite")
	_check(_plan().is_zero_approx(), "정예 제외")
	foe.set_meta("tier", "common")
	foe.state = EnemyActor3D.EnemyState.MOVE
	_check(_plan().is_zero_approx(), "실제 공격 상태가 아닌 적 제외")
	foe.state = EnemyActor3D.EnemyState.ATTACK
	foe.on_wall = true
	_check(_plan().is_zero_approx(), "성벽 위 적 제외")
	foe.on_wall = false
	foe.global_position.y = 0.2
	_check(_plan().is_zero_approx(), "다른 층 제외")
	foe.global_position = CONTACT
	hero.on_wall = true
	_check(_plan().is_zero_approx(), "도적 지상 조건")
	hero.on_wall = false
	hero.merc_data.merc_class = C.WARRIOR
	_check(_plan().is_zero_approx(), "도적 외 직업 제외")
	hero.merc_data.merc_class = C.ROGUE
	foe._climber = WallClimber3D.new(foe)
	foe.add_child(foe._climber)
	foe._climber.phase = WallClimber3D.Phase.CLIMB
	_check(_plan().is_zero_approx(), "등반 제외")
	_setup()
	var partner := _new_merc(HOME + Z * 6, false)
	foe._target = partner
	await _fire()
	_check(glints == 0 and hero._sidestep == null and not hero._skill_cds.has(ID) and foe.current_hp == 900, "다른 아군을 노리면 평타")
	_check(foe._target == partner and hero._target == foe, "타인의 공격 대상 불변")
	_setup()
	hero._skill_cds[ID] = 1.5
	await _fire()
	_check(foe.current_hp == 900 and hero._sidestep == null and glints == 0, "기술 대기 중에는 평타")
	_setup()
	hero._skill_cds[ID] = 0.00000001
	hero._attack_cd = 0.0
	await _fire()
	_check(hero._sidestep != null and hero.fired[0][2], "대기가 끝난 즉시 표식 리그도 정상 시전")
	_setup()
	foe.current_hp = 50
	await _fire()
	await _ticks(12)
	_check(is_equal_approx(_moved(), 1.6) and hero._skill_cds.get(ID, 0.0) > 5.5, "처치 후에도 이미 시작한 옆걸음만 마침")


func _wall(sign_z: float) -> StaticBody3D:
	return _box(field, HOME - X * 1.15 + Z * sign_z * 1.94 + Y, Vector3(0.5, 2, 0.28), L.WALL)


func _gate(clearance: float) -> Gate3D:
	var door := GATE.instantiate() as Gate3D
	door.setup("west")
	var half := door.get_footprint_size().x * WorldCoords3D.PX_TO_UNIT * 0.5
	door.position = HOME - X * (half + clearance)
	field.add_child(door)
	door.set_open(true)
	return door


func _obstacles() -> void:
	for side: int in [-1, 1]:
		_setup()
		hero.defense_point = HOME + Z * 64.0 * side
		_wall(side)
		await _ticks(2)
		_check(_plan().z * side < 0.0, "선호하는 한쪽을 벽이 막으면 반대로")
		await _fire()
		await _ticks(10)
		_check(absf(_moved() - 1.60) < 0.001 and (hero.global_position - HOME).z * side < 0.0, "벽 반대편으로 실제 이동")
		_check(hero.defense_point.is_equal_approx(HOME + Z * 64.0 * side), "먼 방어 위치 유지")
	_setup()
	_wall(-1)
	_wall(1)
	await _ticks(2)
	_check(_plan().is_zero_approx(), "양쪽 벽은 착지 불가")
	await _fire()
	_check(foe.current_hp == 900 and glints == 0 and not hero._skill_cds.has(ID) and _moved() == 0.0, "양쪽 벽이면 평타로 전환")
	_setup(["dagger_twin", ID])
	_wall(-1)
	_wall(1)
	await _fire()
	_check(hero.last_skill == E.SKILLS.dagger_twin.name and hero._skill_cds.has("dagger_twin") and not hero._skill_cds.has(ID), "차순위 쌍날 찌르기 선택")
	await _ticks(20)
	_check(foe.current_hp == 850 and dust == 0, "지연된 쌍날 두 타격과 제자리 보존")
	_setup()
	var ally := _new_merc(HOME - X * 1.2 - Z * 2.95, false)
	await _ticks(2)
	_check(_plan().z > 0.0, "아군의 실제 구체가 차지한 쪽 제외")
	var other := _new_foe(HOME - X * 1.2 + Z * 2.95)
	await _ticks(2)
	_check(_plan().is_zero_approx(), "반대편 적의 몸체도 제외")
	ally.free()
	other.free()
	var worker := _box(field, HOME - X * 1.2 - Z * 2.0 + Y, Vector3(0.4, 1, 0.4), L.WORKER)
	await _ticks(2)
	_check(_plan().z > 0, "일꾼을 포함한 유닛 충돌 마스크")
	worker.free()
	_setup()
	var door := _gate(1.8)
	await _ticks(2)
	_check(not _plan().is_zero_approx(), "열린 문 쪽에 디딜 수 있는 자리")
	door.set_closed()
	await _ticks(1)
	_check(_plan().is_zero_approx(), "발 중심이 닿기 전이라도 실제 충돌체가 문과 부딪히면 제외")
	await _fire()
	_check(_moved() == 0.0 and foe.current_hp == 900 and not hero._skill_cds.has(ID), "뒤가 닫힌 성문이면 평타")
	_setup()
	var front_wall := _box(field, HOME + X * 1.55 + Y, Vector3(0.15, 2.0, 12.0), L.WALL)
	hero.set_physics_process(true)
	await _ticks(26)
	_check(dealt.is_empty() and hero._skill_cds.is_empty() and hero.fired.is_empty(), "단검 사선 차단 시 대체 평타도 벽 관통 금지")
	front_wall.free()
	await _fire()
	_check(foe.current_hp == 900 and hero._sidestep != null, "사선이 열리면 본래 공격 차례로 시전")
	_setup()
	support.collision_layer = 0
	_box(field, HOME + X * 4.42 - Y * 0.5, Vector3(10, 1, 20), L.GROUND)
	_box(field, HOME - X * 5.9 - Y * 0.5, Vector3(10, 1, 20), L.GROUND)
	await _ticks(2)
	_check(_plan().is_zero_approx(), "도착점이 멀쩡해도 두 바닥 사이 틈을 건너지 않음")
	_setup()
	_box(field, HOME + X * 4.42 - Y * 0.5, Vector3(10, 1, 20), L.GROUND)
	_box(field, HOME - X * 5.58 - Y * 0.26, Vector3(10, 1, 20), L.GROUND)
	await _ticks(2)
	_check(_plan().is_zero_approx(), "다른 높이의 지면으로 오르지 않음")
	support.collision_layer = L.GROUND
	_setup()
	await _ticks(2)
	_check(not _plan().is_zero_approx(), "지면 복구")
	hero.global_position = Vector3(0, 0, 0)
	foe.global_position = X * 3.1
	hero.defense_point = Vector3.ZERO
	for i in 8:
		var dir := X.rotated(Y, i * PI / 4.0)
		foe.global_position = dir * 3.1
		hero.defense_point = dir.cross(Y) * 9
		var chosen := _plan()
		_check(chosen.dot(dir) < -0.70 and chosen.dot(hero.defense_point) > 0.0, "월드 방향별 옆뒤와 방어점 우선 %d" % i)


func _late_blocks() -> void:
	_setup()
	var gate := _gate(1.82)
	await _ticks(2)
	hero.set_physics_process(true)
	await _ticks(14)
	_check(hero._model3d.time_to_release() > 0 and not _plan().is_zero_approx() and hero._skill_cds.is_empty(), "공격 준비 중 열린 착지점과 대기 미소모")
	gate.set_closed()
	await _fire()
	_check(foe.current_hp == 900 and hero._sidestep == null and not hero._skill_cds.has(ID), "타격 전 닫힌 문 재검사")
	_setup()
	hero.set_physics_process(true)
	await _ticks(14)
	foe._target = _new_merc(HOME + Z * 6, false)
	await _fire()
	_check(foe.current_hp == 900 and hero._sidestep == null and not hero._skill_cds.has(ID), "준비 도중 적이 다른 아군으로 표적 변경")
	_setup()
	hero.set_physics_process(true)
	await _ticks(14)
	_wall(-1)
	await _fire()
	_check(hero._sidestep != null and hero._sidestep.direction.z > 0.0, "표식에서 새로 열린 반대편 선택")
	_setup()
	gate = _gate(1.82)
	await _fire()
	var effect := hero._sidestep
	await _ticks(2)
	_check(effect != null and _moved() > 0.4 and _moved() < 0.5, "측면 이동 도중")
	gate.set_closed()
	await _ticks(9)
	_check(hero._sidestep == null and _moved() < 1.17 and _moved() > 0.5, "닫히는 성문 앞에서 몸체 반경을 남기고 정지")
	_check(hero.global_position.x - HOME.x > -0.821 and foe.current_hp == 900 and glints == 1 and hero._skill_cds[ID] > 5.7, "중도 차단은 피해와 대기를 되돌리지 않음")
	if is_instance_valid(effect) and effect._trail != null:
		var trace := effect._trail
		var tip := trace.global_position + trace.global_basis.x
		_check(WorldCoords3D.distance_xz(tip, hero.global_position) < 0.002 and absf(trace.global_basis.x.length() - _moved()) < 0.002, "문에 멈춘 지점에서 먼지 선도 종료")
	else:
		_check(false, "차단된 이동의 먼지 선 보존")
	var ended := hero.global_position
	gate.set_open(true)
	await _ticks(16)
	_check(hero.global_position.is_equal_approx(ended) and hero._sidestep == null, "문을 다시 열어도 중간에 멈춘 발걸음을 재개하지 않음")
	for kind in ["wall", "ally", "hostile", "ground", "raised"]:
		_setup()
		await _fire()
		await _ticks(2)
		var from := hero.global_position
		var dir := hero._sidestep.direction
		var at := HOME + dir * 3.13
		match kind:
			"wall": _box(field, HOME + dir * 2.27 + Y, Vector3(0.25, 2, 0.25), L.WALL)
			"ally": _new_merc(at, false)
			"hostile": _new_foe(at)
			"ground": support.collision_layer = 0
			"raised": _box(field, HOME - X * 1.48 - Y * 0.25, Vector3(1.56, 1, 10), L.GROUND)
		await _ticks(10)
		_check(hero._sidestep == null and _moved() <= 1.15 and _moved() >= 0.46, "이동 중 장애물 발생 시 조기 종료 " + kind)
		_check((hero.global_position - from).dot(dir) >= -0.001 and absf(hero.global_position.y) < 0.002, "역방향 보정이나 다른 층 이동 없음 " + kind)
		support.collision_layer = L.GROUND


func _commands() -> void:
	for command in ["move", "advance", "retreat", "regroup", "draft", "hold", "attack", "rally", "cancel"]:
		_setup()
		var goal := HOME + Z * 12.0
		if command in ["draft", "hold", "attack", "cancel"]:
			hero.order_attack(foe)
		await _fire()
		await _ticks(3)
		var here := hero.global_position
		var current := hero._sidestep
		_check(current != null and _moved() > 0.5, "명령 전 실제 옆걸음 " + command)
		match command:
			"move": hero.move_to_point(goal)
			"advance": hero.attack_move_to(goal)
			"retreat": hero.retreat(goal)
			"regroup": hero.regroup()
			"draft": hero.order_move(goal)
			"hold": hero.order_hold()
			"attack": hero.order_attack(_new_foe(goal))
			"rally": hero.set_defense_zone(MercenaryData.DefenseZone.WEST, goal)
			"cancel": hero.set_drafted(false)
		_check(hero._sidestep == null and hero.global_position == here, "새 명령과 같은 틱에 보류 이동 제거 " + command)
		if command in ["move", "advance", "draft", "rally"]:
			_check(hero.defense_point.is_equal_approx(goal), "새 배치 좌표 보존 " + command)
		elif command == "retreat":
			_check(hero.get_retreat_point() == goal and hero.state == M.RETREAT, "후퇴 명령 보존")
		elif command == "regroup":
			_check(hero.state == M.REGROUP and hero._target == null, "집결 명령 보존")
		elif command == "hold":
			_check(hero.defense_point == here, "정지 지점 보존")
		hero.set_physics_process(false)
		await _ticks(12)
		_check(not is_instance_valid(current) and hero.global_position == here and hero._skill_cds[ID] > 5.8, "취소 후 지연 이동·환급 없음 " + command)
	_setup()
	hero.order_hold()
	hero.set_fire_at_will(true)
	await _fire()
	_check(hero.drafted and hero._sidestep != null and hero._target == foe, "제자리 경계 중 자동 근접 공격")
	await _ticks(11)
	_check(hero.defense_point == HOME and not hero._order_target and _moved() > 1.59, "옆걸음이 경계 명령을 바꾸지 않음")
	_setup()
	hero.order_attack(foe)
	await _fire()
	await _ticks(11)
	_check(hero.get_order_target() == foe and hero.get_target() == foe and _moved() > 1.59, "지정 공격 명령 유지")
	_setup()
	foe.hit_taken.connect(func(_v): hero.retreat(HOME + X * 14), CONNECT_ONE_SHOT)
	await _fire()
	await _ticks(2)
	_check(hero._sidestep == null and hero.state == M.RETREAT and hero._skill_cds[ID] > 5.8, "동기 피해 신호의 후퇴를 덮어쓰지 않음")


func _clock() -> void:
	_setup()
	await _fire()
	await _ticks(2)
	var step := hero._sidestep
	var step_time := step.elapsed
	var start := hero.global_position
	var skill_left: float = hero._skill_cds[ID]
	var attack_left := hero._attack_cd
	var mark := step._trail
	var extent := mark.global_transform
	clock.set_time_scale(0.0)
	await _ticks(26)
	_check(hero._sidestep == step and step.elapsed == step_time and hero.global_position == start, "전술 정지 중 제자리")
	_check(hero._attack_cd == attack_left and hero._skill_cds[ID] == skill_left and mark.global_transform == extent, "공격·기술·먼지 궤적 정지")
	await process_frame
	clock.set_time_scale(2.0)
	await physics_frame
	await _ticks(2)
	_check(absf(step.elapsed - step_time - 4.0 / 60.0) < 0.0001 and _moved() > 1.1, "2배속 옆걸음")
	_check(absf(skill_left - hero._skill_cds[ID] - 4.0 / 60.0) < 0.0001 and absf(attack_left - hero._attack_cd - 4.0 / 60.0) < 0.0001, "2배속 중 양쪽 시계 일치")
	await _ticks(2)
	_check(hero._sidestep == null and absf(_moved() - 1.6) < 0.001, "2배속 끝거리와 종료")
	clock.set_time_scale(1.0)
	await _ticks(25)
	_check(not is_instance_valid(step) and not is_instance_valid(mark), "연출 정리")
	_setup()
	hero.defense_point = HOME + Z * 18.0
	await _fire()
	await _ticks(2)
	clock.set_time_scale(0.0)
	start = hero.global_position
	hero.order_move(HOME - Z * 24)
	await _ticks(12)
	_check(hero._sidestep == null and start == hero.global_position, "정지 중 명령으로도 취소")
	clock.set_time_scale(1.0)
	_setup()
	hero._attack_cd = 0.0
	hero.merc_data.attack_interval = 1.0
	await _fire()
	await _ticks(12)
	# 원래의 단검 사거리로 다시 들어와 동일 대상을 계속 상대한다.
	foe.global_position = hero.global_position + X * 3.1
	await _ticks(337)
	_check(glints == 1 and hero.fired.size() >= 6 and hero._skill_cds[ID] > 0.0, "대기 동안 단검 평타만 반복")
	await _ticks(58)
	_check(glints == 2 and hero._skill_cds[ID] > 5.0, "6초 이후 유효한 원래 차례에 재발동")


func _teardown() -> void:
	_setup()
	await _fire()
	await _ticks(3)
	var step := hero._sidestep
	var trace := step._trail
	hero.die()
	await _ticks(3)
	_check(not is_instance_valid(hero) and not is_instance_valid(step) and not is_instance_valid(trace), "시전자 사망 후 발걸음과 궤적 제거")
	_setup()
	await _fire()
	await _ticks(2)
	step = hero._sidestep
	trace = step._trail
	foe.reparent(world)
	field.queue_free()
	await _ticks(14)
	_check(not is_instance_valid(step) and not is_instance_valid(trace) and not is_instance_valid(hero), "장면 제거 시 이동과 잔상 정리")
	_check(foe.current_hp == 900 and dealt.size() == 1, "남겨 둔 적에게 지연 피해 없음")
	foe.free()
	_setup()
	await _fire()
	await _ticks(2)
	step = hero._sidestep
	hero.queue_free()
	await _ticks(4)
	_check(not is_instance_valid(step) and not is_instance_valid(hero), "사망 신호 없는 노드 제거")
