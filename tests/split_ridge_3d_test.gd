extends SceneTree

## 지상 마법사의 시험 슬롯만 바꾼다. 발사 표식과 피해는 본편의 무기와 전투 경로를 거친다.
const E := preload("res://scripts/element_skills_3d.gd")
const Ridge := preload("res://scripts/split_ridge_3d.gd")
const Plan := Ridge.Plan
const Ground := Ridge.Ground
const MERC := preload("res://scenes/mercenary_3d.tscn")
const FOE := preload("res://scenes/enemy_3d.tscn")
const GATE := preload("res://scenes/gate_3d.tscn")
const ID := "e_split_ridge"
const DEF := E.SKILLS.e_split_ridge
const C := MercenaryData.MercClass
const R := MonsterRoles3D.Role
const AT := Vector3(24, 0, 18)
const X := Vector3.RIGHT
const Z := Vector3.BACK
const Y := Vector3.UP
const D := Vector3.LEFT
const S := Vector3.FORWARD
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
var enemies: Array[EnemyActor3D] = []
var clock
var seq := 0
var checks := 0
var failures := 0
var hits := []
var signals := []
var effects := []
var sounds := []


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
	node_added.connect(_watch)
	await _automatic()
	await _selection()
	await _pressure()
	await _sweep()
	await _terrain()
	await _doors()
	await _formations()
	await _immune()
	await _clocks()
	await _teardown()
	clock.set_time_scale(1.0)
	world.free()
	root.get_node("AudioManager").stop_one_shots()
	await _ticks(12)
	await create_timer(0.1, true, false, true).timeout
	print("SPLIT_RIDGE checks=%d failures=%d" % [checks, failures])
	quit(0 if failures == 0 else 1)


func _watch(n: Node) -> void:
	if n is MeshInstance3D and str(n.name).begins_with("Ridge"):
		effects.append([Engine.get_physics_frames(), str(n.name)])
	if n is AudioStreamPlayer and n.stream != null:
		sounds.append([Engine.get_physics_frames(), n.stream.resource_path])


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


func _mage(at: Vector3) -> Trial:
	seq += 1
	var data := MercenaryData.new("ridge_test_%d" % seq, "시험 마법사", C.MAGE)
	data.set_defense_zone(MercenaryData.DefenseZone.WEST)
	data.set_meta("grade", "epic")
	data.level = 5
	data.max_hp = HP
	data.attack_damage = 100
	data.attack_interval = 4.0
	MercSprite3D.assign_look(data.id, "ridge_trial")
	var a := MERC.instantiate()
	a.set_script(Trial)
	a.merc_data = data
	a.model_look = "rune_artificer"
	a.position = at
	stage.add_child(a)
	a.set_physics_process(false)
	a.defense_point = at
	a.attack_performed.connect(func(t): signals.append([Engine.get_physics_frames(), t.get_instance_id()]))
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
	e.velocity = -D * 3.0
	e._slice = 0
	e.state = EnemyActor3D.EnemyState.MOVE
	e.set_physics_process(false)
	var n := enemies.size()
	enemies.append(e)
	e.hit_taken.connect(func(h): hits.append([Engine.get_physics_frames(), n, h]))
	EnemyGrid3D.invalidate()
	return e


func _setup(kit := [ID]) -> void:
	if is_instance_valid(stage):
		stage.free()
	stage = Node3D.new()
	world.add_child(stage)
	hits.clear()
	signals.clear()
	effects.clear()
	sounds.clear()
	enemies.clear()
	hero = _mage(AT)
	hero.kit = kit
	_enemy(AT + D * 8.46)
	for side in [-1.0, 1.0]:
		_enemy(AT + D * 11.4 + S * side * 1.55)
	hero._target = enemies[0]
	hero.state = MercenaryActor3D.MercState.ATTACK


func _turn(cd := 0.0) -> Ridge:
	hero._attack_cd = cd
	var before := hero.turns
	hero.set_physics_process(true)
	for i in 90:
		await physics_frame
		if hero.turns != before:
			break
	hero.set_physics_process(false)
	return hero.get_node_or_null(^"SplitRidge") as Ridge


func _plan() -> Plan:
	EnemyGrid3D.invalidate()
	return Plan.predict(hero, hero._attack_range(), DEF)


func _automatic() -> void:
	_setup()
	var p := _plan()
	_check(p != null, "선두와 후속 둘의 접근 축")
	if p != null:
		print("AIM ", p.start, " ", p.axis, " ", p.forecast, " ", p.limits)
	_check(DEF.candidate and ID not in E.pool("earth", "high") and ID not in E.slot_ids("earth", "epic", "rune_artificer"), "기본 배정과 분리")
	_check(E.cast(DEF, AT, 100, 17, stage, hero, enemies[0]) == 0, "공격 차례 밖 강제 호출 금지")
	var field := await _turn(0.35)
	print("AUTO ", hero.steps, " marker=", hero.marker, " tip=", hero.tip, " cd=", hero._skill_cds, " skill=", hero.last_skill)
	_check(hero.turns == 1 and hero.marker and hero.steps > 1 and signals.size() == 1, "지팡이 타격 표식에서 한 번만 발사")
	_check(field != null and hero.last_skill == DEF.name and hero._skill_cds.get(ID) == 13.0, "시험 슬롯에서 발사하며 대기 시작")
	if field == null:
		return
	_check(field.plan.forecast[0] > 0 and field.plan.forecast[1] > 0, "두 전면 적중 가능성 예측")
	_check(field._art.get_node(^"RidgeFocus").global_position.distance_to(hero.tip) < 0.05, "지팡이 끝에서 빛이 난다")
	for i in 55:
		for e in enemies:
			e.global_position += e.velocity * DT
		await physics_frame
		if i == 17:
			_check(hits.is_empty() and field.fronts[0] == 0.0, "예고 중 피해 없음")
	print("ARRIVED ", hits, " strikes=", field.struck, " lengths=", field.fronts, " audio=", sounds)
	_check(field.struck.size() == 3 and hits.size() == 3, "예측대로 세 적 적중")
	_check(hits.all(func(h):return h[2] == 125), "공격력 100의 1.25배")
	await _ticks(35)
	_check(not is_instance_valid(field), "이동과 잔상 끝 정리")


func _still(center: Vector3 = AT + D * 5.0) -> MercenaryActor3D:
	var ally := MERC.instantiate() as MercenaryActor3D
	var m := MercenaryData.new("ridge_front", "전열", C.WARRIOR)
	MercSprite3D.assign_look(m.id, "shield_bulwark")
	ally.merc_data = m
	ally.position = center
	stage.add_child(ally)
	ally.set_physics_process(false)
	for i in 3:
		var e := enemies[i]
		e.global_position = center + D * 2.35 + S * (i - 1) * 1.6
		e.state = EnemyActor3D.EnemyState.ATTACK
		e._target = ally
		e.velocity = Vector3.ZERO
	return ally


func _selection() -> void:
	_setup()
	var p := _plan()
	_check(p != null and absf(p.rays[0].angle_to(p.axis) - PI / 6.0) < 0.0001 and absf(p.rays[1].angle_to(p.axis) - PI / 6.0) < 0.0001, "각 전면은 접근 축 좌우 30도")
	_check(p != null and p.start.distance_to(AT + D * 7.1) < 0.01, "0.32초 뒤 선두에 앞선 지면")
	for i in 8:
		var dir := D.rotated(Y, PI / 4.0 * i)
		for j in 3:
			enemies[j].global_position = AT + dir * (8.46 if j == 0 else 11.4) + dir.cross(Y) * ([0.0, -1.55, 1.55][j] as float)
			enemies[j].velocity = -dir * 3
		p = _plan()
		_check(p != null and p.axis.dot(dir) > 0.999 and p.forecast[0] + p.forecast[1] == 3, "카메라와 무관한 월드 접근 축 %d" % i)
	_setup()
	var third := enemies[2]
	var saved := third.global_position
	third.velocity = D * 3
	_check(_plan() == null, "후퇴 적을 대열에 더하지 않음")
	third.velocity = S * 3
	_check(_plan() == null, "횡이동만 하는 적 제외")
	third.velocity = -D * 3
	third.global_position = AT + D * 18.0
	_check(_plan() == null, "지팡이 사거리 밖 제외")
	third.global_position = saved + Y * 1.0
	_check(_plan() == null, "다른 높이의 적 제외")
	third.global_position = saved
	third.on_wall = true
	_check(_plan() == null, "성벽 위 제외")
	third.on_wall = false
	third._climber = WallClimber3D.new(third)
	third.add_child(third._climber)
	third._climber.phase = WallClimber3D.Phase.CLIMB
	_check(_plan() == null, "등반하는 후속 제외")
	third._climber.phase = WallClimber3D.Phase.TOP
	_check(_plan() == null, "도착한 성벽 위 제외")
	_setup()
	hero.on_wall = true
	_check(_plan() == null, "성벽 마법사 제외")
	hero.on_wall = false
	hero.global_position.y = 0.5
	_check(_plan() == null, "지면 밖의 마법사 제외")
	hero.global_position = AT
	for e in enemies:
		e.global_position.x = AT.x - 10.0
	_check(_plan() == null, "선두와 후속이 없는 단일 횡대 제외")
	for e in enemies:
		e.velocity = Vector3.ZERO
	_check(_plan() == null, "압박 대상 없이 정지한 적 셋 제외")
	_setup()
	enemies[2].queue_free()
	var invalid := await _turn(0.22)
	_check(invalid == null and not hero._skill_cds.has(ID) and hero.turns == 1, "두 명이면 대기 없이 평타로 전환")
	await _ticks(26)
	_check(enemies[0].current_hp == HP - 100, "기존 마력탄 한 발의 피해")
	_setup(["w_wave", ID])
	enemies[2].velocity = Vector3.ZERO
	invalid = await _turn()
	_check(invalid == null and hero._skill_cds.has("w_wave") and not hero._skill_cds.has(ID), "다음 유효 기술로 전환")
	_setup()
	hero._skill_cds[ID] = 1.0
	_check(await _turn() == null and hero._skill_cds[ID] < 1.0 and hero._skill_cds[ID] > 0.0, "대기 중 발사하지 않음")
	_setup()
	hero._skill_cds[ID] = 1.0e-14
	_check(await _turn() != null and hero._skill_cds[ID] == 13.0, "잔여 오차가 다음 공격을 막지 않음")
	_setup()
	hero._attack_cd = 0.42
	hero.set_physics_process(true)
	await _ticks(12)
	_check(hero.turns == 0 and hero._skill_cds.is_empty() and _plan() != null, "표식 전에는 대기 미소모")
	enemies[2].velocity = S * 2.0
	await _ticks(18)
	_check(hero.turns == 1 and hero.marker and hero._skill_cds.is_empty(), "표식 전에 흩어지면 평타")


func _pressure() -> void:
	_setup()
	var ally := _still()
	var p := _plan()
	_check(p != null and p.axis.dot(D) > 0.999 and p.forecast[0] > 0 and p.forecast[1] > 0, "같은 전열 수비수를 압박하는 정지 무리")
	ally.on_wall = true
	_check(_plan() == null, "성벽 수비수는 다른 층")
	ally.on_wall = false
	ally.global_position.y = 0.26
	_check(_plan() == null, "수비수가 지상에서 벗어남")
	ally.global_position.y = 0.0
	enemies[0]._target = hero
	_check(_plan() == null, "다른 아군 공격은 섞지 않음")
	enemies[0]._target = ally
	enemies[0].global_position += D * 1.5
	_check(_plan() == null, "사거리 바깥에서 멈춘 적 제외")
	enemies[0].global_position -= D * 1.5
	var wall := _box(stage, AT + D * 6.0 + Y, Vector3(0.18, 2.0, 4.0), CollisionLayers3D.WALL)
	await _ticks(2)
	_check(_plan() == null, "전열과 적 사이의 벽")
	wall.free()
	await _ticks(2)
	var field := await _turn()
	_check(field != null, "정지한 공격 무리에서도 실제 발사")
	if field != null:
		await _ticks(62)
		_check(field.struck.size() >= 2 and 0 in field.struck.values() and 1 in field.struck.values(), "같은 수비수 양옆에 실제 적중")
		_check(enemies.all(func(e):return e._target == ally and e.state == EnemyActor3D.EnemyState.ATTACK), "전열과 적의 표적 보존")


func _sweep() -> void:
	var width := float(DEF.width) * 0.5
	for sx in [-1.0, 1.0]:
		var edge: Vector3 = X * 0.6 + Z * sx * width
		_check(absf(Ground.contact(edge, edge, X, 0.5, 0.7, width) - 0.5) < 0.0001, "전면 폭 끝을 포함")
		edge += Z * sx * 0.001
		_check(Ground.contact(edge, edge, X, 0.5, 0.7, width) == INF, "1.35 폭 바깥은 빗나감")
	_check(absf(Ground.contact(X * 1.3, X * 0.1, X, 0.6, 0.8, width) - 0.5) < 0.0001, "틱 사이에 전면과 교차")
	_check(Ground.contact(X * 0.7, X * 1.0, X, 0.6, 0.8, width) == INF, "적이 전면보다 빠르게 멀어짐")
	_check(Ground.contact(X * 0.6 + Z * 2, X * 0.8 - Z * 2, X, 0.6, 0.8, width) < 0.5, "나란히 움직일 때 횡단하는 첫 순간")
	_setup()
	var f := await _turn()
	if f == null:
		_check(false, "두 갈래 검사 시전")
		return
	var base := f.plan.start
	var left := f.plan.rays[0]
	var right := f.plan.rays[1]
	var center := enemies[0]
	var shared := enemies[1]
	var late := enemies[2]
	center.global_position = base + D * 3.2
	shared.global_position = base + D * 0.6 + S * 0.1
	late.global_position = base + left * 4.0
	var side := _enemy(base + right * 4.0)
	var gone := _enemy(base + right * 3.1)
	var passed := _enemy(base - D * 0.5)
	var edge := _enemy(base + right * 5.15)
	hero.global_position += Z * 2.0
	hero.defense_point += X * 3.0
	await _ticks(19)
	_check(f.global_position.is_equal_approx(base) and f.plan.axis.is_equal_approx(D) and f.struck.is_empty(), "월드 예고 고정, 첫 0.32초 전 피해 없음")
	gone.queue_free()
	await _ticks(6)
	_check(shared.current_hp == HP - 125 and f.struck.get(shared.get_instance_id(), -1) == 0, "겹친 단면은 먼저 닿은 갈래 한 번")
	await _ticks(13)
	shared.global_position = base + right * 4.3
	await _ticks(15)
	_check(shared.current_hp == HP - 125, "이미 맞은 적의 반대 갈래 재진입")
	_check(late.current_hp == HP - 125 and side.current_hp == HP - 125, "같은 틱 좌우 한 명씩")
	_check(center.current_hp == HP and passed.current_hp == HP and edge.current_hp == HP, "두 갈래 사이와 출발점 뒤, 길이 밖의 적")
	_check(is_equal_approx(f.fronts[0], 5.0) and is_equal_approx(f.fronts[1], 5.0) and f.stopped == [true, true], "정확히 5유닛씩 종료")
	await _ticks(11)
	_check(absf((late.global_position - base - left * 4.0).dot(S) + 1.3) < 0.001, "왼쪽으로 정확히 1.3")
	_check(absf((side.global_position - base - right * 4.0).dot(S) - 1.3) < 0.001, "오른쪽으로 정확히 1.3")
	_check(f.pushes.size() == 3 and f.pushes.all(func(q):return absf(q.moved - 1.3) < 0.001), "한 명 한 번씩만 이동")
	_check(enemies[0].velocity == -D * 3.0 and not E.is_stunned(late), "강제 경직과 속도 변경 없음")
	_check(f.find_children("*", "CollisionObject3D", true, false).is_empty() and f.find_children("*", "NavigationObstacle3D", true, false).is_empty(), "연출이 물리·항법 장애물을 만들지 않음")

func _terrain() -> void:
	_setup()
	var p := _plan()
	var left := p.rays[0]
	var right := p.rays[1]
	var origin := p.start
	var half := float(DEF.width) * 0.5
	var wall := _box(stage, origin - S * 1.9 + D * 2.2 + Y, Vector3(5.0, 2.0, 0.14), CollisionLayers3D.WALL)
	await _ticks(2)
	var blocked := Ground.limit(hero, origin, left, 5, half)
	_check(blocked > 2.25 and blocked < 2.51, "중심선보다 바깥 모서리가 먼저 벽에 닿음")
	_check(Ground.limit(hero, origin, right, 5, half) == 5.0, "반대편은 열린 길")
	var f := await _turn()
	_check(f != null and f.plan.limits[0] < 5.0 and f.plan.limits[1] == 5.0, "한쪽 벽에도 발사")
	if f != null:
		enemies[0].global_position = origin + left * 1.25
		enemies[1].global_position = origin + left * 4.2
		enemies[2].global_position = origin + right * 4.2
		await _ticks(64)
		_check(enemies[0].current_hp == HP - 125 and enemies[1].current_hp == HP and enemies[2].current_hp == HP - 125, "벽 앞과 열린 쪽만 타격")
		_check(f.pushes.size() == 2 and f.pushes[0].moved < 1.21 and is_equal_approx(f.pushes[1].moved, 1.3), "벽에 막힌 실변위만 적용")
		_check(effects.filter(func(v): return v[1] == "RidgeStop").size() == 1, "일찍 멈춘 쪽의 가루 한 번")
	wall.free()
	var step := _box(stage, origin + right * 2.9 + Y * 0.14, Vector3(0.65, 0.28, 0.7), CollisionLayers3D.GROUND)
	await _ticks(2)
	_check(Ground.limit(hero, origin, right, 5, half) < 2.8 and Ground.limit(hero, origin, left, 5, half) == 5.0, "높은 바닥에서 해당 쪽만 멈춤")
	_check(not Ground.supported(hero, origin + right * 2.9), "높이가 다른 바닥 위는 타격하지 않음")
	step.free()
	_check(Ground.limit(hero, Vector3(83.0, 0, 20), X, 5.0, half) <= 2.01 and not Ground.supported(hero, Vector3(86, 0, 20)), "바닥 끝에서 멈춤")
	_setup()
	_box(stage, origin + Y, Vector3(0.45, 2.0, 6), CollisionLayers3D.WALL)
	await _ticks(2)
	_check(Ground.limit(hero, origin, right, 5.0, half) == 0 and Ground.limit(hero, origin, left, 5.0, half) == 0, "양쪽 출발 위치가 막힘")
	_check(_plan() == null, "양쪽이 막힌 대열은 부적격")
	_check(await _turn() == null and not hero._skill_cds.has(ID), "양쪽 차단으로 둔덕 대기를 쓰지 않음")


func _gate(at: Vector3, direction: String, offset: Vector3, gap: float) -> Gate3D:
	var gate := GATE.instantiate() as Gate3D
	stage.add_child(gate)
	gate.setup(direction)
	var size: Vector3 = gate.get_node(^"CollisionShape3D").shape.size
	gate.global_position = at + offset * (absf(size.dot(offset)) * 0.5 + gap)
	return gate


func _doors() -> void:
	for close in [10, 28]:
		_setup()
		var p := _plan()
		var gate := _gate(p.start + D * 2.4, "north", S, 1.9)
		gate.set_open(true)
		await _ticks(2)
		var f := await _turn()
		_check(f != null and f.plan.limits[1] == 5.0, "열린 문에서 발사")
		if f == null:
			continue
		enemies[0].global_position = p.start + p.rays[0] * 4.7
		enemies[1].global_position = p.start + p.rays[1] * 4.7
		enemies[2].global_position = p.start + p.rays[1] * 1.5
		await _ticks(close)
		gate.set_closed()
		_check(Ground.limit(hero, p.start, p.rays[1], 5.0, 0.675) < 2.64, "닫힘 신호 즉시 성문 반영")
		await _ticks(2)
		var cap := f.plan.limits[1]
		_check(cap > 2.5 and cap < 2.65 and f.plan.limits[0] == 5.0, "%d틱에 닫힌 문의 한쪽 예고 단축" % close)
		await _ticks(37 - close)
		_check(f.stopped[1] and not f.stopped[0] and is_equal_approx(f.fronts[1], cap), "닫힌 문을 만난 전면만 정지")
		gate.set_open(true)
		await _ticks(15)
		_check(is_equal_approx(f.fronts[1], cap) and f.fronts[0] == 5.0, "다시 열어도 멈춘 전면은 재출발하지 않음")
		_check(enemies[0].current_hp == HP - 125 and enemies[1].current_hp == HP and enemies[2].current_hp == HP - 125, "문 뒤 피해 없음, 반대쪽과 문 앞 적중")
	_setup()
	var door := _gate(AT, "west", D, 4.2)
	await _ticks(2)
	_check(door.is_closed() and _plan() == null, "닫힌 서문 건너편 대열 제외")
	door.set_open(true)
	await _ticks(2)
	_check(_plan() != null, "열린 서문 너머 유효")


func _immune() -> void:
	_setup()
	var f := await _turn()
	if f == null:
		_check(false, "밀림 예외 시전")
		return
	var p := f.plan
	var l := p.rays[0]
	var r := p.rays[1]
	var b := p.start
	enemies[0].global_position = b + l * 2.0
	enemies[0].role = R.BOSS
	enemies[1].global_position = b + r * 2.0
	enemies[1].role = R.SIEGE
	enemies[2].global_position = b + r * 3.4
	enemies[2].set_meta("tier", "boss")
	var raised := _enemy(b + Y * 0.5 + l * 3.4)
	var on_wall := _enemy(b + l * 4.6)
	on_wall.on_wall = true
	var dying := _enemy(b + r * 4.7)
	dying.current_hp = 20
	var saved := enemies.slice(0, 3).map(func(e): return e.global_position)
	await _ticks(63)
	for i in 3:
		_check(enemies[i].current_hp == HP - 125 and enemies[i].global_position.is_equal_approx(saved[i]), "보스·공성·보스 등급 피해만 %d" % i)
	_check(raised.current_hp == HP and on_wall.current_hp == HP, "다른 층과 성벽 위는 통과")
	_check(not is_instance_valid(dying) or not dying.alive, "처치한 적은 다시 이동시키지 않음")
	_check(f.struck.size() == 4 and f.pushes.is_empty(), "네 번 적중, 밀림 없음")
	_check(effects.all(func(v): return v[1] not in ["RidgeDust", "RidgeTrack"]), "실제 이동 없는 곳의 흙먼지 없음")

func _clocks() -> void:
	_setup()
	var f := await _turn()
	if f == null:
		_check(false, "전술 시간 시전")
		return
	var p := f.plan
	hero.set_physics_process(true)
	hero.order_hold()
	enemies[0].global_position = p.start + p.rays[0] * 1.0
	enemies[1].global_position = p.start + p.rays[1] * 3.8
	enemies[2].global_position = p.start + p.axis * 3.5
	await _ticks(10)
	var before := f.age
	var cd := float(hero._skill_cds[ID])
	clock.set_time_scale(0.0)
	await _ticks(19)
	_check(f.age == before and hero._skill_cds[ID] == cd and hits.is_empty(), "정지 중 예고와 재사용 대기 정지")
	clock.set_time_scale(2.0)
	# physics_frame 신호에 들어오기 전에 이 틱의 delta가 이미 정해졌다. 다음 다섯 틱을 잰다.
	await _ticks(1)
	_check(absf(f.age - before - (cd - hero._skill_cds[ID])) < 0.0001, "배속 전환 틱에도 본편 대기와 진행량 일치")
	before = f.age
	cd = hero._skill_cds[ID]
	await _ticks(5)
	print("CLOCK ", [before, f.age, cd, hero._skill_cds[ID], f.fronts])
	_check(absf(f.age - before - DT * 10.0) < 0.0001, "2배속 예고 시간")
	_check(absf(cd - hero._skill_cds[ID] - DT * 10.0) < 0.0001, "2배속에서 재사용도 같은 시계")
	_check(absf(f.fronts[0] - (f.age - 0.32) * 10.0) < 0.0001 and hits.is_empty(), "예고가 끝난 틱의 일부만 전진")
	await _ticks(5)
	var at := enemies[0].global_position
	var fronts := f.fronts.duplicate()
	var plate := f._art._plates[1].global_transform
	var fx := effects.size()
	_check(hits.size() == 1 and f.pushes.size() == 1 and f.pushes[0].moved > 0.0 and f.pushes[0].moved < 1.3, "첫 적중 후 이동 중")
	_check(plate.origin.distance_to(p.start + p.rays[1] * fronts[1] + Y * 0.055) < 0.001, "표시된 흙판과 실제 전면 일치")
	clock.set_time_scale(0.0)
	await _ticks(21)
	_check(f.fronts == fronts and f._art._plates[1].global_transform == plate and effects.size() == fx, "전진과 흙판 정지")
	_check(enemies[0].global_position == at and hits.size() == 1, "정지 중 추가 이동·피해 없음")
	clock.set_time_scale(2.0)
	await _ticks(11)
	_check(f.fronts[1] == 5.0 and f.stopped == [true, true], "2배속에서 두 갈래 종료")
	_check(hits.size() == 2 and f.pushes.size() == 2 and absf(f.pushes[0].moved - 1.3) < 0.001, "재개해 왼쪽 밀림 마무리와 오른쪽 적중")
	_check(enemies[2].current_hp == HP, "2배속에서도 가운데 적은 통과")
	await _ticks(5)
	_check(absf(f.pushes[1].moved - 1.3) < 0.001, "2배속에서도 같은 거리")
	await _ticks(15)
	_check(not is_instance_valid(f), "2배속 종료 정리")
	clock.set_time_scale(1.0)


func _teardown() -> void:
	_setup()
	var f := await _turn()
	if f == null:
		_check(false, "제거 시전")
		return
	await _ticks(12)
	var art := f._art
	hero.die()
	await _ticks(55)
	_check(not is_instance_valid(f) and not is_instance_valid(art) and hits.is_empty(), "예고 중 시전자 사망, 이후 피해 없음")
	_setup()
	f = await _turn()
	enemies[0].global_position = f.plan.start + f.plan.rays[0] * 0.55
	enemies[1].global_position = f.plan.start + f.plan.rays[1] * 4.9
	enemies[2].global_position = f.plan.start + D * 3.3
	await _ticks(26)
	var at := enemies[0].global_position
	_check(f.pushes.size() == 1 and f.pushes[0].moved > 0, "이동이 시작된 상태에서 취소")
	hero.queue_free()
	await _ticks(35)
	_check(not is_instance_valid(f) and hits.size() == 1 and enemies[0].global_position == at, "시전자 제거 즉시 이동·후속 타격과 표시 정리")
	_setup()
	f = await _turn()
	enemies[0].global_position = f.plan.start + f.plan.rays[0] * 0.55
	enemies[1].global_position = f.plan.start + f.plan.rays[1] * 4.9
	await _ticks(26)
	enemies[0].queue_free()
	await _ticks(30)
	_check(f.struck.has(enemies[1].get_instance_id()), "밀리던 적이 사라져도 반대쪽 계속 진행")
	art = f._art
	stage.free()
	var count := effects.size()
	await _ticks(30)
	_check(not is_instance_valid(f) and not is_instance_valid(art) and effects.size() == count, "시전 중 장면 제거와 잔상 소멸")
	_setup()
	var defender := _still()
	defender.free()
	_check(_plan() == null, "사라진 수비수는 압박 근거에서 제외")
	_setup()
	var ally := _still()
	for e in enemies:
		e.global_position += D * 0.4
	ally.queue_free()
	_check(_plan() == null, "수비수 제거 예약 즉시 발동 취소")

func _formations() -> void:
	_setup()
	var expected := _plan()
	_enemy(AT + D * 11.0 + S * 5.4)
	_enemy(AT + D * 11.0 - S * 5.4)
	var group := _plan()
	_check(group != null and group.start.is_equal_approx(expected.start) and group.forecast == expected.forecast, "옆길의 두 행렬이 중앙 접근 대열을 가리지 않음")
	var old := _plan()
	var plate := _box(stage, old.start + D * 0.35 + Y, Vector3(0.38, 2, 1.8), CollisionLayers3D.WALL)
	await _ticks(2)
	_check(_plan() == null, "선두가 차단되면 유효 대열 재확인")
	plate.free()
	_setup()
	for i in 3:
		enemies[i].global_position = AT + D * (8.46 + i * 1.35)
	_check(_plan() != null, "좁은 종대도 실제로 닿으면 발사 후보")
	for sign_z in [-1.0, 1.0]:
		_box(stage, AT + D * 7.9 + Y + S * sign_z * 0.53, Vector3(4.0, 2, 0.13), CollisionLayers3D.WALL)
	await _ticks(2)
	_check(Ground.connected(hero, AT, enemies[0].global_position) and _plan() == null, "시야는 열려도 양쪽 단면이 들어갈 수 없는 통로")
	await _turn()
	_check(not hero._skill_cds.has(ID) and hero.turns == 1, "좁은 통로에서는 기술 보존")
	await _ticks(30)
	_check(enemies[0].current_hp == HP - 100, "통로 중앙의 열린 사선으로 평타")
	_setup()
	var door := _gate(AT, "west", D, 9.0)
	for i in 3:
		var e := enemies[i]
		e.global_position = door.global_position - D * 4.1 + S * (i - 1) * 1.52
		e._gate_target = door
		e.state = EnemyActor3D.EnemyState.GATE_ATTACK
		e.velocity = Vector3.ZERO
	await _ticks(2)
	var siege := _plan()
	_check(siege != null and siege.axis.dot(D) < -0.99, "같은 닫힌 성문 한쪽을 공격하는 지상 무리")
	door.set_open(true)
	_check(_plan() == null, "문이 열리면 사라진 압박 조건")
	door.free()
	_check(_plan() == null, "철거된 문을 향한 옛 공격 상태 제외")
	_setup()
	var f := await _turn()
	var p := f.plan
	for i in 3:
		enemies[i].global_position = p.start + p.axis * 3.8
	await _ticks(52)
	_check(hits.is_empty() and f.struck.is_empty() and f.pushes.is_empty(), "예고 중 전원이 중앙으로 피한 경우 빗나감")
	_check(hero._skill_cds.get(ID) == 13.0, "빗나가도 지팡이 표식에서 소비한 대기 유지")
	_check(effects.any(func(v):return v[1] == "RidgeBed") and effects.all(func(v):return v[1] not in ["RidgeHit","RidgeTrack","RidgeDust"]), "전진하는 판자국만 있고 적중 연출 없음")
	_setup()
	f = await _turn()
	p = f.plan
	enemies[0].global_position = p.start + p.rays[1] * 2.0
	enemies[1].global_position = p.start + p.rays[0] * 3.7
	enemies[2].global_position = p.start + D * 3.4
	await _ticks(24)
	enemies[0].global_position = p.start + p.rays[1] * 0.2
	await _ticks(1)
	_check(enemies[0].current_hp == HP - 125, "실제 물리 틱 사이 전면을 가로지른 적 검출")
	await _ticks(32)
	_check(hits.size() == 2 and f.pushes.size() == 2, "횡단과 정지 대상을 각각 한 번만 판정")
