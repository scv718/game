extends SceneTree

## godot --headless --path . --fixed-fps 60 -s res://tests/volley_cordon_3d_test.gd

const E := preload("res://scripts/element_skills_3d.gd")
const S := preload("res://scripts/volley_cordon_3d.gd")
const Plan := S.Plan
const FX := preload("res://scripts/vfx/skill_volley_cordon.gd")
const MERC := preload("res://scenes/mercenary_3d.tscn")
const FOE := preload("res://scenes/enemy_3d.tscn")
const GATE := preload("res://scenes/gate_3d.tscn")
const ID := "bow_legend_cordon"
const DEF := E.SKILLS.bow_legend_cordon
const CLASS := MercenaryData.MercClass
const ROLE := MonsterRoles3D.Role
const HERE := Vector3(24, 0, 18)
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
const HP := 1200
const DISTANCES := [10.0, 13.2, 15.26, 20.52]


class Trial extends MercenaryActor3D:
	var kit := ID
	var steps := 0
	var released := false
	var tip := Vector3.ZERO
	var release_at := -1
	var turns := 0

	func _ground_skill_slots() -> Array:
		var slots: Array = []
		for key in kit.split(","):
			slots.append({"id":key, "def":E.SKILLS[key], "unlock":10})
		return slots

	func _attack_step() -> void:
		steps += 1
		var ready := _attack_cd <= 0.0
		super._attack_step()
		if ready and _attack_cd > 0.0:
			turns += 1
			release_at = Engine.get_physics_frames()
			if _model3d != null:
				tip = _model3d.tip_position()
			released = _model3d != null and _model3d.released_now()


var clock
var world: Node3D
var stage: Node3D
var hero: Trial
var front: EnemyActor3D
var column: Array[EnemyActor3D] = []
var floor_body: StaticBody3D
var seq := 0
var checks := 0
var failures := 0
var cues: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	clock = root.get_node("GameTime")
	clock.set_auto_advance(false)
	world = Node3D.new()
	root.add_child(world)
	current_scene = world
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 60
	camera.position = HERE + Vector3(34, 34, 0)
	camera.rotation_degrees = Vector3(-45, 90, 0)
	world.add_child(camera)
	var region := NavigationRegion3D.new()
	var nav := NavigationMesh.new()
	nav.vertices = PackedVector3Array([Vector3(-90, 0, -90), Vector3(90, 0, -90), Vector3(90, 0, 90), Vector3(-90, 0, 90)])
	nav.add_polygon(PackedInt32Array([0, 1, 2, 3]))
	region.navigation_mesh = nav
	world.add_child(region)
	root.get_node("AudioManager").child_entered_tree.connect(_sound)
	floor_body = _box(world, Vector3.DOWN * 0.5, Vector3(170, 1, 170), CollisionLayers3D.GROUND)
	await _ticks(3)
	await _auto()
	await _filters()
	await _doors()
	await _wall()
	await _resample()
	await _clock_and_cleanup()
	await _preview()
	clock.set_time_scale(1.0)
	world.free()
	root.get_node("AudioManager").stop_one_shots()
	await _ticks(10)
	await create_timer(0.1, true, false, true).timeout
	print("VOLLEY_CORDON checks=%d failures=%d" % [checks, failures])
	quit(0 if failures == 0 else 1)


func _sound(node: Node) -> void:
	if node is AudioStreamPlayer and node.stream != null and FX._notes.values().has(node.stream):
		cues.append(FX._notes.find_key(node.stream))


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
	print(("PASS " if ok else "FAIL ") + label)


func _ticks(n: int) -> void:
	for i in n:
		await physics_frame


func _archer(at: Vector3) -> Trial:
	seq += 1
	var data := MercenaryData.new("vc_%d" % seq, "화살막 시험", CLASS.ARCHER)
	data.level = 10
	data.max_hp = HP
	data.attack_damage = 100
	data.attack_interval = 4.0
	data.set_meta("grade", "legendary")
	MercSprite3D.assign_look(data.id, "trial_archer")
	var a := MERC.instantiate()
	a.set_script(Trial)
	a.merc_data = data
	a.model_look = "crossbow_ranger"
	a.position = at
	stage.add_child(a)
	a.set_physics_process(false)
	return a


func _foe(at: Vector3, motion: Vector3) -> EnemyActor3D:
	var e := FOE.instantiate() as EnemyActor3D
	e.position = at
	e.records_death = false
	e.sprite_look = "skeleton_warrior"
	MonsterRoles3D.apply(e, ROLE.CHARGER)
	e.max_hp = HP
	e.move_speed = 4.0
	stage.add_child(e)
	e.set_route([HERE], HERE + X * 48.0)
	e.velocity = motion
	e.set_physics_process(false)
	EnemyGrid3D.invalidate()
	return e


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


func _reset(offset := 0.0) -> void:
	if is_instance_valid(stage):
		stage.free()
	stage = Node3D.new()
	world.add_child(stage)
	cues.clear()
	column.clear()
	hero = _archer(HERE)
	for d in DISTANCES:
		column.append(_foe(HERE - X * (d + offset), X * 4))
	front = column[0]
	hero.state = MercenaryActor3D.MercState.ATTACK
	hero._target = front


func _shoot() -> S:
	hero.set_focus_target(front)
	hero.set_physics_process(true)
	for step in 44:
		await physics_frame
		if hero.turns > 0:
			break
	hero.set_physics_process(false)
	return stage.get_node_or_null("VolleyCordon") as S


func _plan() -> Plan:
	EnemyGrid3D.invalidate()
	return Plan.predict(hero, hero.global_position, hero._attack_range(), DEF)


func _wait(field: S, index: int) -> void:
	for i in 75:
		if not is_instance_valid(field) or field.next_zone >= index:
			return
		await physics_frame


func _auto() -> void:
	_reset()
	_check(not E.slots_for(hero.merc_data).any(func(s): return s.id == ID) and not E.ARCHER_SKILLS.crossbow_ranger.has(ID), "시험 슬롯을 실제 고정 배정과 분리")
	var field := await _shoot()
	_check(field != null and hero.turns == 1 and hero.steps > 0, "본편 지상 궁수 자동 공격")
	if field == null:
		print("NO_CORDON ", hero.steps, " ", hero._skill_cds, " ", hero.last_skill, " ", _plan())
		return
	_check(hero.released and field._birth == hero.release_at, "실제 모델의 발사 표식에 지점 고정")
	_check(hero.last_skill == DEF.name and is_equal_approx(hero._skill_cds[ID], 20.0), "재사용은 발사 때 시작")
	_check(field.forecast == PackedInt32Array([2, 1, 1]), "세 시각의 최초 예상 점유 2명, 1명, 1명")
	var points := field.points.duplicate()
	for i in 3:
		var at := HERE - X * (7.68 + i * 4.3)
		_check(points[i].distance_to(at) < 0.01, "선두 0.58초 앞부터 방어점 바깥으로 %.1f" % (i * 4.3))
		_check(field._zones[i].global_position.distance_to(at) < 0.01 and field._zones[i]._ring.visible, "지면 예고와 %d번 착탄점 일치" % (i + 1))
	# 한 명은 두 원의 공통 영역에 남고 선두는 옆으로 빠진다. 뒤에 들어온 제삼자도 실제 위치로 판정한다.
	hero.global_position += Z * 8.0
	hero.defense_point += Z * 14.0
	front.global_position = points[0] + Z * 3.64
	column[1].global_position = points[0].lerp(points[1], 0.5)
	column[2].global_position = points[1]
	column[3].global_position = points[2]
	var visitor := _foe(points[0] - Z * 3.59, Vector3.ZERO)
	var above := _foe(points[0] + Y, Vector3.ZERO)
	var wall := _foe(points[1] - Z, Vector3.ZERO)
	wall.on_wall = true
	var climber := _foe(points[2] - Z, Vector3.ZERO)
	climber._climber = WallClimber3D.new(climber)
	climber.add_child(climber._climber)
	climber._climber.phase = WallClimber3D.Phase.CLIMB
	var passed := _foe(points[0] + X * 3.62, Vector3.ZERO)
	_check(cues.is_empty() and field.struck.is_empty(), "발사 순간 예고만 표시")
	await _ticks(32)
	_check(field.age < 0.58 and column[1].current_hp == HP and cues.is_empty(), "첫 착탄 전 조기 타격 없음")
	_check(field._zones[0]._arrows.visible and not field._zones[2]._arrows.visible, "첫 화살만 지붕 위에서 하강")
	for i in 3:
		await _wait(field, i + 1)
		var time := 0.58 + i * 0.24
		_check(field.age >= time - 0.00001 and field.age < time + 1.0 / 60.0, "착탄 시각 %.2f초" % time)
		_check(cues.size() == i + 1 and cues.back() == i, "구역 %d에 착탄음 한 번" % (i + 1))
		_check(field._zones[i]._arrows.position.y < 0.1 and field._zones[i]._dust.visible, "촉이 닿는 순간 접촉 흔적")
		_check(field.points == points, "시전자 이동 뒤에도 중심 유지")
		_check(column[i + 1].current_hp == HP - 215 and column[i + 1].get_meta("slow_token", 0) == 1, "구역 %d 위력 2.15배와 첫 감속" % (i + 1))
		if i < 2:
			_check(column[i + 2].current_hp == HP, "다음 구역은 아직 무피해")
	_check(field.struck.size() == 4 and visitor.current_hp == HP - 215, "새로 들어온 적 포함")
	_check(front.current_hp == HP and passed.current_hp == HP, "옆으로 피했거나 지나간 적 제외")
	_check(above.current_hp == HP and wall.current_hp == HP and climber.current_hp == HP, "다른 층, 성벽, 등반 제외")
	_check(column[1].current_hp == HP - 215 and column[1].get_meta("slow_token", 0) == 1, "겹치는 두 영역에서 중복 피해와 갱신 없음")
	_check(is_equal_approx(column[1].move_speed, 1.8), "기존 45% 속도 배율")
	await _ticks(26)
	_check(not is_instance_valid(field) and cues == [0, 1, 2], "착탄 종료 후 연출 제거")
	await _ticks(67)
	_check(is_equal_approx(column[1].move_speed, 1.8), "2.2초 직전까지 첫 적 감속 유지")
	await _ticks(13)
	_check(is_equal_approx(column[1].move_speed, 4.0) and is_equal_approx(column[3].move_speed, 1.8), "착탄마다 독립적으로 감속 해제")
	await _ticks(28)
	_check(is_equal_approx(column[3].move_speed, 4.0), "셋째 구역 감속도 종료")


func _filters() -> void:
	_reset()
	var last := column[3]
	var goal := last.global_position
	last.velocity = Vector3.ZERO
	_check(_plan() == null, "접근 셋과 정지 한 명")
	last.velocity = Z * 4.0
	_check(_plan() == null, "횡이동 제외")
	last.velocity = -X * 4.0
	_check(_plan() == null, "후퇴 제외")
	last.velocity = X * 4.0
	last.on_wall = true
	_check(_plan() == null, "성벽 위의 적은 접근 인원에서 제외")
	last.on_wall = false
	last.global_position.y = 0.18
	_check(_plan() == null, "높이 차가 있는 접근 제외")
	last.global_position = goal
	last.lit = false
	_check(_plan() == null and hero._attack_range(last) == 18.0, "어둠 속 사거리 밖인 네 번째 적 제외")
	last.lit = true
	_check(_plan() != null, "같은 거리에서 조명 회복")
	hero.defense_point = HERE - X * 38
	_check(_plan() == null, "궁수 쪽으로 와도 지정 방어점에서 멀어지면 제외")
	hero.defense_point = HERE
	for i in 4:
		column[i].global_position = HERE - X * 10.0 + Z * (float(i) - 1.5) * 0.74
	_check(_plan() == null, "네 적의 가장 빠른 점유가 한 곳이면 미시전")
	var shot := await _shoot()
	_check(shot == null and hero.turns == 1 and not hero._skill_cds.has(ID), "미충족 시 재사용 없이 실제 평타")
	await _ticks(39)
	_check(front.current_hp == HP - 100 and cues.is_empty(), "대체 평타는 단일 피해만")
	_reset()
	column[3].velocity = Vector3.ZERO
	hero.kit = "bow_barrage," + ID
	shot = await _shoot()
	_check(shot == null and not hero._skill_cds.has(ID) and hero.last_skill == E.SKILLS.bow_barrage.name, "차순위 일제 사격으로 전환")
	await _ticks(64)
	_check(column.all(func(e): return e.current_hp == HP - 130), "일제 사격의 표적별 피해 유지")
	_reset()
	for i in 4:
		column[i].global_position = HERE - X * (10 + i * 0.82)
	_check(_plan() == null, "첫 구역과 두 번째 구역을 모두 지나더라도 첫 시점만 집계")
	column[3].global_position = HERE - X * 15.26
	var plan := _plan()
	_check(plan != null and plan.forecast == PackedInt32Array([3, 1, 0]), "네 명이 두 구역에 나뉘어 진입")
	_reset()
	var diagonal := Vector3(-0.8, 0, 0.6)
	for i in 4:
		column[i].global_position = HERE + diagonal * DISTANCES[i]
		column[i].velocity = -diagonal * 4.0
	plan = _plan()
	_check(plan != null and (plan.points[2] - plan.points[0]).normalized().dot(diagonal) > 0.999, "비스듬히 접근할 때 실제 진행 축 고정")
	_reset()
	for e in column:
		e.global_position += X * 0.2
		e.velocity = X * 4.0
	var ridge := _box(stage, HERE - X * 9.7, Vector3(0.3, 2.0, 16.0), CollisionLayers3D.WALL)
	await _ticks(2)
	_check(_plan() == null, "성벽이 대열을 갈라 놓으면 미시전")
	ridge.free()
	var split := HERE.x - 9.7
	floor_body.collision_layer = 0
	_box(stage, Vector3(split + 35.5, -0.5, 0), Vector3(70, 1, 100), CollisionLayers3D.GROUND)
	_box(stage, Vector3(split - 35.5, -0.5, 0), Vector3(70, 1, 100), CollisionLayers3D.GROUND)
	await _ticks(2)
	_check(_plan() == null, "두 중심 사이 바닥만 끊어져도 미시전")
	floor_body.collision_layer = CollisionLayers3D.GROUND
	_reset()
	await _ticks(2)
	_check(_plan() != null, "지면 복구 뒤 정상 계획")


func _gate(distance: float) -> Gate3D:
	var gate := GATE.instantiate() as Gate3D
	gate.setup("west")
	gate.position = HERE - X * distance
	stage.add_child(gate)
	gate.set_open(true)
	return gate


func _pin(field: S) -> void:
	front.global_position = field.points[0]
	column[1].global_position = field.points[0] + Z
	column[2].global_position = field.points[1]
	column[3].global_position = field.points[2]
	EnemyGrid3D.invalidate()


func _doors() -> void:
	_reset()
	var gate := _gate(5.0)
	gate.set_closed()
	_check(_plan() == null, "닫힌 같은 틱의 사선 차단")
	var field := await _shoot()
	_check(field == null and hero.turns == 0 and not hero._skill_cds.has(ID), "문 너머 잘못된 대체 평타와 재사용 차단")
	gate.set_open(true)
	await _ticks(3)
	_check(_plan() != null, "개방 후 실제 사선 회복")
	_reset()
	gate = _gate(9.83)
	field = await _shoot()
	_check(field != null, "열린 문을 따라 시전")
	if field != null:
		_pin(field)
		var through := _foe(field.points[0] - X * 3.4, Vector3.ZERO)
		gate.set_closed()
		await _ticks(4)
		_check(field._zones[0].visible and not field._zones[1].visible and not field._zones[2].visible, "문이 닫히면 먼 두 예고 제거")
		_check(field._zones[0]._reach(-X) < 1.3, "남은 테두리도 닫힌 문 직전에서 자름")
		await _wait(field, 3)
		_check(cues == [0] and field.struck.size() == 2 and front.current_hp == HP - 215, "열린 첫 구역만 착탄")
		_check(through.current_hp == HP, "구역 안에서도 반대편에는 무피해")
		_check(column[2].current_hp == HP and column[3].current_hp == HP, "닫힌 뒤 이어지는 두 구역 차단")
		_check(hero._skill_cds[ID] > 0.0, "발사 뒤 차단되어도 재사용 유지")
	_reset()
	gate = _gate(9.83)
	field = await _shoot()
	if field != null:
		_pin(field)
		await _wait(field, 1)
		gate.set_closed()
		await _ticks(4)
		_check(not field._zones[1].visible, "첫 충돌 뒤 닫힌 문에서 다음 경고 중단")
		await _wait(field, 2)
		gate.set_open(true)
		await _ticks(4)
		_check(field._zones[2].visible and not field._zones[1].visible, "재개방하면 아직 시간이 남은 예고만 복구")
		await _wait(field, 3)
		_check(cues == [0, 2] and column[2].current_hp == HP and column[3].current_hp == HP - 215, "두 번째 타격은 소급하지 않고 셋째만 재검사")
	_reset()
	gate = _gate(14.13)
	field = await _shoot()
	if field != null:
		_pin(field)
		await _wait(field, 2)
		gate.set_closed()
		await _wait(field, 3)
		_check(cues == [0, 1] and column[3].current_hp == HP, "두 착탄 뒤 닫힌 문")
	_reset()
	field = await _shoot()
	if field != null:
		_pin(field)
		floor_body.collision_layer = 0
		await _wait(field, 3)
		_check(field.struck.is_empty() and cues.is_empty(), "발사 후 바닥 소실")
		floor_body.collision_layer = CollisionLayers3D.GROUND
	await _ticks(2)


func _resample() -> void:
	_reset()
	column[3].global_position += Z * 10
	# 한 명은 옆줄에 있고 같은 방어점으로 온다. 발동 인원과 착탄 수를 분리한다.
	var plan := _plan()
	_check(plan != null and plan.forecast == PackedInt32Array([2, 1, 0]), "사거리 안에 접근 넷, 첫 두 영역에 세 명")
	column[3].velocity = Vector3.ZERO
	_check(_plan() == null, "다른 줄이 멈추면 유효한 셋만으로 발동하지 않음")
	_reset()
	var spread := [Vector3(10, 0, 0), Vector3(11.5, 0, 1.6), Vector3(12, 0, -2.1), Vector3(12.9, 0, 2.4)]
	for i in column.size():
		column[i].global_position = HERE - spread[i]
	_check(_plan() == null, "폭이 넓은 한 횡대의 가장자리를 가짜 후속 대열로 세지 않음")
	_reset()
	var shift := Vector3(4.3, 0, 7.7)
	stage.position = shift
	hero.defense_point = HERE + shift
	EnemyGrid3D.invalidate()
	var field := await _shoot()
	_check(field != null and field.points[0].distance_to(HERE + shift - X * 7.68) < 0.01, "부모 이동을 중복하지 않는 월드 좌표")
	if field == null:
		return
	_pin(field)
	var original := field.points.duplicate()
	var mark := field._zones[2]
	var target := column[3]
	var removed := target.get_instance_id()
	target.free()
	var arriving := _foe(Vector3.ZERO, Vector3.ZERO)
	arriving.global_position = original[2]
	EnemyGrid3D.invalidate()
	_check(mark._crest.visible and not mark._arrows.visible, "마지막 예고의 공중 깃과 낙하 묶음 구분")
	await _wait(field, 3)
	_check(not field.struck.has(removed) and arriving.current_hp == HP - 215, "발사 뒤 바뀐 실제 점유자만 피해")
	_check(field.points == original and not mark._crest.visible, "착탄 후 깃은 남지 않음")
	_reset()
	var first := await _shoot()
	if first == null:
		_check(false, "겹친 두 시전 중 첫 발")
		return
	var second := _archer(HERE + Z * 0.4)
	second.defense_point = HERE
	var other := S.fire(DEF, second.global_position, 100, second._attack_range(), stage, second)
	_check(other == 4, "같은 장면의 두 번째 궁수는 독립적으로 예고")
	_pin(first)
	await _ticks(70)
	_check(column.all(func(e): return e.current_hp == HP - 430), "한 시전당 한 번씩 두 명이 독립 타격")
	_check(cues.size() == 6, "두 묶음의 여섯 접촉음")
	_check(is_equal_approx(column[1].move_speed, 1.8), "두 시전이 겹쳐도 감속 배율을 곱하지 않음")


func _wall() -> void:
	_reset(11.4)
	_check(_plan() == null, "지상 30 사거리에서는 마지막 적 제외")
	var battlement := _box(stage, HERE + Y * 2.5, Vector3(2.8, 5.0, 8), CollisionLayers3D.WALL)
	battlement.set_meta("wall_style", "fortress")
	hero.mount_wall(HERE + Y * 5.0, battlement)
	await _ticks(2)
	_check(hero.on_wall and hero._attack_range() == 34.0 and _plan() != null, "성벽 보너스와 높은 발사 위치의 열린 사선")
	var obstacle := _box(stage, HERE - X * 10.0 + Y * 5, Vector3(0.6, 10, 12), CollisionLayers3D.WALL)
	await _ticks(2)
	_check(_plan() == null, "성벽 사선도 높은 장애물에 차단")
	obstacle.free()
	await _ticks(2)
	var field := await _shoot()
	_check(field != null and hero.on_wall and hero.released, "성벽 공격 차례에서도 모델 표식으로 발사")
	if field != null:
		_pin(field)
		await _wait(field, 3)
		_check(field.points[0].y == 0.0 and field.struck.size() == 4 and cues == [0, 1, 2], "성벽의 화살은 지면에 세 번 도달")


func _clock_and_cleanup() -> void:
	_reset()
	var field := await _shoot()
	if field != null:
		_pin(field)
		hero.set_physics_process(true)
		await _ticks(23)
		var age := field.age
		var height := field._zones[0]._arrows.position
		var remaining: float = hero._skill_cds[ID]
		clock.set_time_scale(0.0)
		await _ticks(26)
		_check(field.age == age and height == field._zones[0]._arrows.position and hero._skill_cds[ID] == remaining, "정지 중 낙하와 대기 동결")
		_check(cues.is_empty() and field.struck.is_empty(), "정지 중 착탄 없음")
		await process_frame
		clock.set_time_scale(2.0)
		await physics_frame
		await _ticks(4)
		_check(absf(field.age - age - 8.0 / 60.0) < 0.001 and field._zones[0]._arrows.position.y < height.y, "2배속 예고 및 비행")
		_check(absf(remaining - hero._skill_cds[ID] - 8.0 / 60.0) < 0.001, "기술 대기도 같은 배속")
		await _wait(field, 1)
		_check(field.next_zone == 1 and front.current_hp == HP - 215, "배속 첫 타격")
		clock.set_time_scale(0.0)
		await _ticks(29)
		_check(field.next_zone == 1 and cues == [0] and is_equal_approx(front.move_speed, 1.8), "첫 충돌 뒤 정지")
		await process_frame
		clock.set_time_scale(2.0)
		await physics_frame
		await _ticks(16)
		_check(field.next_zone == 3 and cues == [0, 1, 2] and field.struck.size() == 4, "2배속으로 나머지 두 착탄")
		_check(hero.turns == 1, "기술 중 다른 자동 공격으로 대기 단축 없음")
		clock.set_time_scale(1.0)
	_reset()
	field = await _shoot()
	if field != null:
		for e in column:
			e.global_position += Z * 11
		await _wait(field, 3)
		_check(cues == [0, 1, 2] and field.struck.is_empty() and hero._skill_cds[ID] == 20.0, "모두 이탈해도 예고한 곳에 착탄하고 대기 유지")
	_reset()
	field = await _shoot()
	if field != null:
		_pin(field)
		var survivor := column[3]
		survivor.reparent(world)
		await _wait(field, 1)
		var rim := field._zones[2]._ring
		stage.queue_free()
		await _ticks(80)
		_check(not is_instance_valid(field) and not is_instance_valid(rim), "장면 제거 즉시 남은 표시 정리")
		_check(survivor.current_hp == HP and cues == [0], "장면 제거 뒤 지연 피해와 착탄음 없음")
		survivor.free()


func _preview() -> void:
	_reset()
	for i in range(1, 4):
		column[i].free()
	front.velocity = Vector3.ZERO
	EnemyGrid3D.invalidate()
	_check(E.cast(DEF, HERE, 100, 25.0, stage) == 1, "시전자 없는 직접 호출은 정지한 적 한 명으로도 시작")
	_check(not stage.has_node("VolleyCordon"), "직접 호출을 자동 발사로 세지 않음")
	var first := _foe(HERE - X * 6, Vector3.ZERO)
	var overlap := _foe(HERE - X * 8, Vector3.ZERO)
	var last := _foe(HERE - X * 14, Vector3.ZERO)
	await _ticks(42)
	_check(first.current_hp == HP - 215 and front.current_hp == HP and last.current_hp == HP, "기존 미리보기의 첫 고정점과 순서")
	await _ticks(30)
	_check(front.current_hp == HP - 215 and last.current_hp == HP - 215 and overlap.current_hp == HP - 215, "기존 미리보기 세 곳의 피해와 중복 방지 유지")
	await _ticks(80)
