extends SceneTree

## godot --headless --path . --fixed-fps 60 -s res://tests/fixed_shot_3d_test.gd
const E := preload("res://scripts/element_skills_3d.gd")
const MERC := preload("res://scenes/mercenary_3d.tscn")
const FOE := preload("res://scenes/enemy_3d.tscn")
const GATE := preload("res://scenes/gate_3d.tscn")
const ID := "bow_fixed_shot"
const DIR := Vector3.FORWARD

## 테스트 인스턴스 하나의 칸만 대체한다. 조준부터 발사, 재사용과 평타까지 실제 공격 코드를 탄다.
class TrialArcher extends MercenaryActor3D:
	var trial_slots := ["bow_fixed_shot"]
	var steps := 0
	var aim_tick := -1
	var release_tick := -1
	var tip := Vector3.ZERO

	func _ground_skill_slots() -> Array:
		var slots := []
		for id in trial_slots:
			slots.append({"id": id, "def": ElementSkills3D.SKILLS[id]})
		return slots

	func _attack_step() -> void:
		steps += 1
		super._attack_step()
		if _fixed_aim != null and aim_tick < 0:
			aim_tick = Engine.get_physics_frames()
		if _skill_cds.has("bow_fixed_shot") and release_tick < 0:
			release_tick = Engine.get_physics_frames()
			if _model3d != null:
				tip = _model3d.tip_position()


var checks := 0
var failures := 0
var field: Node3D
var battle: Node3D
var actor: TrialArcher
var clock
var rear: EnemyActor3D
var events: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, name: String) -> void:
	checks += 1
	if not ok:
		failures += 1
	print(("PASS " if ok else "FAIL ") + name)


func _ticks(n: int) -> void:
	for i in n:
		await physics_frame


func _enemy(at: Vector3) -> EnemyActor3D:
	var e := FOE.instantiate() as EnemyActor3D
	e.max_hp = 999
	e.position = at
	battle.add_child(e)
	e.set_physics_process(false)
	return e


func _setup(automatic := true, look := "crossbow_ranger") -> void:
	if is_instance_valid(battle):
		battle.free()
	battle = Node3D.new()
	field.add_child(battle)
	events.clear()
	var body := MERC.instantiate()
	body.set_script(TrialArcher)
	actor = body as TrialArcher
	var mid := MercenaryData.new("trial_archer", "사선 시험", MercenaryData.MercClass.ARCHER)
	MercSprite3D.assign_look(mid.id, "unassigned_archer")
	mid.attack_damage = 100
	mid.attack_interval = 2.0
	actor.merc_data = mid
	actor.model_look = look
	battle.add_child(actor)
	actor.attack_performed.connect(func(target): events.append(target.get_instance_id()))
	rear = _enemy(DIR * 21)
	if not automatic:
		actor.set_physics_process(false)
	else:
		actor.set_focus_target(rear)
	await _ticks(2)


func _aim() -> bool:
	for i in 24:
		if actor._fixed_aim != null:
			return true
		await physics_frame
	return false


func _release() -> MeshInstance3D:
	for i in 40:
		if actor.release_tick >= 0:
			return battle.get_node_or_null("SkillFlight") as MeshInstance3D
		await physics_frame
	return null


func _gate(distance: float, open: bool) -> Gate3D:
	var gate := GATE.instantiate() as Gate3D
	gate.position = DIR * distance
	gate.setup("north")
	battle.add_child(gate)
	gate.set_open(open)
	return gate


func _box(layer: int, distance: float) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.collision_mask = 0
	body.position = DIR * (distance + 0.5) + Vector3.UP
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2, 2, 1)
	collider.shape = box
	body.add_child(collider)
	battle.add_child(body)
	return body


func _run() -> void:
	clock = root.get_node("GameTime")
	clock.set_auto_advance(false)
	field = Node3D.new()
	root.add_child(field)
	current_scene = field
	var cam := Camera3D.new()
	field.add_child(cam)
	cam.rotation_degrees = Vector3(-45, 90, 0)
	cam.position = Vector3(35, 35, 0)
	await _setup()
	_check(await _aim(), "실제 자동 공격에서 준비 시작")
	_check(actor._skill_cds.is_empty() and actor._attack_cd == 0.0 and events.is_empty(), "준비 중 공격과 기술 대기 미소모")
	_check(actor.get_node_or_null("FixedShotAim") != null, "짧은 조준선 표시")
	var first := await _release()
	if not is_instance_valid(first):
		print("FAIL 발사 누락 ",actor.state," ",actor.steps," ",actor._skill_cds," ",actor._target)
		quit(1)
		return
	var ticks := actor.release_tick - actor.aim_tick
	var start: Vector3 = first.get_meta("launch")
	print("RELEASE lead_ticks=", ticks, " tip=",actor.tip," launch=",start)
	_check(ticks == 11 and actor.steps >= 12, "60Hz에서 0.18초가 지난 첫 물리 틱에 발사")
	_check(start.is_equal_approx(actor.tip) and actor.tip.length() > 1.0, "발사 자세의 쇠뇌 끝에서 시작")
	_check(events.size() == 1 and actor.last_skill == "사선 고정" and is_equal_approx(actor._skill_cds.get(ID, 0.0), 5.0), "발사 표식과 신호·재사용 5초")
	_check(actor.get_node_or_null("FixedShotAim") == null and rear.current_hp == 999, "발사 후 조준선 정리·피해 대기")
	var previous := first.global_position
	var crossed := false
	for i in 65:
		await physics_frame
		if rear.current_hp < 999:
			crossed = true
			break
		if is_instance_valid(first):
			previous = first.global_position
	_check(crossed and rear.current_hp == 864 and not is_instance_valid(first), "위력 1.35배로 한 번 적중하고 화살 제거")
	_check(21.0 - previous.dot(DIR) > 0.0 and 21.0 - previous.dot(DIR) <= RangedSkills3D.SHOT_SPEED / 60.0 + 0.001, "전 틱의 탄두와 실제 타격은 한 물리 틱 이내")
	await _lines()
	await _cancel()
	await _obstructions()
	await _turns()
	await _release_direction()
	await _crossing()
	await _timing()
	battle.free()
	field.free()
	await process_frame
	print("FIXED_SHOT checks=%d failures=%d" % [checks, failures])
	quit(0 if failures == 0 else 1)


func _lines() -> void:
	await _setup()
	var blocker := _enemy(DIR * 12.0)
	_check(await _release() != null, "두 명이 같은 줄에 있을 때 한 발 발사")
	await _ticks(70)
	_check(blocker.current_hp == 864 and rear.current_hp == 999 and events.size() == 1, "앞 한 명만 맞고 뒤 적에게 관통하지 않음")
	await _setup()
	blocker = _enemy(DIR * 13 + Vector3.RIGHT * 4)
	var arrow := await _release()
	await _ticks(5)
	blocker.position.x = 0.0
	await _ticks(60)
	_check(blocker.current_hp == 864 and rear.current_hp == 999 and not is_instance_valid(arrow), "발사 후 사선으로 들어온 앞 적이 대신 맞음")
	await _setup()
	arrow = await _release()
	var at := arrow.global_position
	rear.position.x += 6.0
	await _ticks(12)
	_check(is_instance_valid(arrow) and absf(at.x - arrow.global_position.x) < 0.001 and arrow.global_position.z < at.z, "발사 후 표적 이동에도 직진")
	await _ticks(60)
	_check(rear.current_hp == 999 and actor._skill_cds[ID] > 0.0 and not is_instance_valid(arrow), "빗나가면 피해 없이 재사용 소비")
	await _setup()
	blocker = _enemy(DIR * 12.0 + Vector3.RIGHT * 0.46)
	var edge := _enemy(DIR * 15.0 + Vector3.LEFT * 0.45)
	await _release()
	await _ticks(65)
	_check(blocker.current_hp == 999 and edge.current_hp == 864 and rear.current_hp == 999, "반폭 0.45 경계 포함·0.46 제외")
	await _setup()
	var gate := _gate(14, true)
	arrow = await _release()
	await _ticks(5)
	gate.set_closed()
	await _ticks(24)
	_check(not is_instance_valid(arrow) and rear.current_hp == 999 and actor._skill_cds[ID] > 0.0, "비행 중 닫힌 성문이 차단하고 재사용 유지")
	await _ticks(32)
	_check(rear.current_hp == 999, "성문 뒤 예약 피해 없음")


func _cancel() -> void:
	await _setup()
	var gate := _gate(11, false)
	await _ticks(22)
	_check(events.is_empty() and actor._skill_cds.is_empty() and actor._fixed_aim == null, "닫힌 성문 너머를 조준하거나 평타로 통과하지 않음")
	gate.set_open(true)
	_check(await _aim(), "성문이 열리면 조준 시작")
	await _ticks(3)
	gate.set_closed()
	await _ticks(15)
	_check(actor._skill_cds.is_empty() and actor._fixed_aim == null and events.is_empty(), "준비 중 성문이 닫히면 재사용 없이 취소")
	await _setup()
	_check(await _aim(), "표적 소실 시험 준비")
	var alternative := _enemy(DIR * 14 + Vector3.RIGHT * 5)
	rear.queue_free()
	await _ticks(12)
	_check(actor._skill_cds.is_empty() and actor._fixed_aim == null and events == [alternative.get_instance_id()], "조준 표적 소실 시 다른 표적 평타로 전환")
	await _ticks(42)
	_check(alternative.current_hp == 899, "평타 피해만 적용")


func _obstructions() -> void:
	for layer in [CollisionLayers3D.WALL, CollisionLayers3D.BUILDING, CollisionLayers3D.RESOURCE, CollisionLayers3D.GROUND]:
		await _setup(false)
		_box(layer, 12.0)
		actor.set_focus_target(rear)
		actor.set_physics_process(true)
		await _ticks(24)
		_check(actor.aim_tick == -1 and events.is_empty() and actor._skill_cds.is_empty(), "차단층 %d 너머로 조준·발사 없음" % layer)
	await _setup(false)
	_box(CollisionLayers3D.WALL, 10.0)
	var exposed := _enemy(DIR * 18 + Vector3.RIGHT * 7)
	actor.set_focus_target(rear)
	actor.set_physics_process(true)
	await _ticks(65)
	_check(events == [exposed.get_instance_id()] and exposed.current_hp == 864 and rear.current_hp == 999, "첫 후보만 가려지면 사선이 열린 다른 적을 조준")
	await _setup()
	await _aim()
	actor.trial_slots = ["bow_aimed", ID]
	exposed = _enemy(DIR * 22 + Vector3.RIGHT * 8)
	_box(CollisionLayers3D.WALL, 10.0)
	await _ticks(65)
	_check(events == [exposed.get_instance_id()] and exposed.current_hp == 899 and rear.current_hp == 999 and actor._skill_cds.is_empty(), "조준 중 지형 변경 시 벽 너머로 다른 기술을 쓰지 않고 열린 쪽에 평타")
	await _setup()
	var far := _enemy(DIR * 12.28)
	var near := _enemy(DIR * 12.18)
	var arrow := await _release()
	_box(CollisionLayers3D.WALL, 12.35)
	await _ticks(36)
	_check(near.current_hp == 864 and far.current_hp == 999 and rear.current_hp == 999, "같은 틱에 두 적과 벽이 들어오면 등록 순서와 무관하게 첫 적만 적중")
	_check(not is_instance_valid(arrow), "첫 적을 맞힌 화살 정리")
	await _setup()
	near = _enemy(DIR * 12.28)
	arrow = await _release()
	_box(CollisionLayers3D.WALL, 12.18)
	await _ticks(36)
	_check(near.current_hp == 999 and rear.current_hp == 999 and not is_instance_valid(arrow) and actor._skill_cds[ID] > 0.0, "같은 틱에 벽이 조금 앞서면 화살만 소멸하고 재사용 소비")
	await _setup()
	var gate := _gate(11, true)
	arrow = await _release()
	await _ticks(18)
	gate.set_closed()
	await _ticks(33)
	_check(rear.current_hp == 864 and not is_instance_valid(arrow), "이미 지난 성문이 닫혀도 비행 중인 화살은 계속 직진")


func _turns() -> void:
	_check(E.ARCHER_SKILLS.crossbow_ranger == ["bow_mastery", "bow_aimed", "bow_pierce", "bow_watch", "bow_snipe"], "세오의 고정 배정 유지")
	_check(E.LOOK_SKILLS.navy_musketeer.values() == ["r_arsenal", "r_sentence", "r_barrage", "r_zone", "r_judgment"], "란의 고유 배정 유지")
	for kit in E.ARCHER_SKILLS.values():
		_check(not ID in kit, "고정 궁수에 사선 고정 미배정")
	await _setup(false)
	var slots := actor._ground_skill_slots()
	var unprepared := E._try_cast_slots(slots, actor.merc_data, actor._skill_cds, Vector3.ZERO, 100, 30, battle, actor)
	_check(unprepared.is_empty() and actor._skill_cds.is_empty() and battle.get_node_or_null("SkillFlight") == null, "공용 공격 경로에서 준비 없는 즉시 사용 방지")
	actor.on_wall = true
	_check(E.cast(E.SKILLS[ID], Vector3.ZERO, 100, 30, battle, actor, rear) == 0, "성벽 위 궁수 발사 제외")
	actor.on_wall = false
	rear.position = DIR * 30.2
	_check(E.cast(E.SKILLS[ID], Vector3.ZERO, 100, 30, battle, actor, rear) == 0, "공격 유지 여유 폭 밖의 적을 향해 발사하지 않음")
	await _setup(false)
	rear.role = MonsterRoles3D.Role.SIEGE
	var melee := _enemy(DIR * 10 + Vector3.RIGHT * 4)
	actor.set_physics_process(true)
	await _ticks(66)
	_check(actor._focus_target == null and actor.steps >= 12 and actor.release_tick >= 0, "집중 명령 없는 지상 궁수의 자동 발사")
	_check(events == [melee.get_instance_id()] and melee.current_hp == 864 and rear.current_hp == 999, "먼 공성병을 따로 우선하지 않음")
	await _setup(false)
	actor._skill_cds[ID] = 4.0
	actor.set_focus_target(rear)
	actor.set_physics_process(true)
	await _ticks(58)
	_check(actor.aim_tick == -1 and rear.current_hp == 899 and events.size() == 1, "재사용 중 평타 허용")
	await _setup(false)
	actor.trial_slots = [ID, "bow_aimed"]
	actor.set_focus_target(rear)
	actor.set_physics_process(true)
	await _ticks(58)
	_check(actor.aim_tick == -1 and not actor._skill_cds.has(ID) and rear.current_hp == 829, "다른 높은 칸이 준비됐으면 그 기술 우선")
	await _setup()
	await _aim()
	rear.queue_free()
	await _ticks(22)
	_check(events.is_empty() and actor._skill_cds.is_empty() and actor.get_node_or_null("FixedShotAim") == null, "표적 소실 후 대체 대상이 없으면 조준 해제")
	rear = _enemy(DIR * 17)
	actor.set_focus_target(rear)
	await _ticks(52)
	_check(rear.current_hp == 864 and actor._skill_cds.has(ID), "이전 취소가 다음 교전의 사선 고정을 건너뛰지 않음")


func _release_direction() -> void:
	await _setup()
	await _aim()
	rear.position.x = 6.0
	var moved := rear.global_position
	var dir := moved.normalized()
	var arrow := await _release()
	var launch: Vector3 = arrow.get_meta(&"launch")
	rear.position.x = 0.0
	var before := _enemy(dir * 16)
	var record := {}
	before.hit_taken.connect(func(_amount): record.point = arrow.global_position)
	await _ticks(64)
	_check(before.current_hp == 864 and rear.current_hp == 999, "조준 중 움직인 방향을 발사 때 고정하고 발사 뒤에는 따라가지 않음")
	if record.has("point"):
		var point: Vector3 = record.point
		_check(absf(point.dot(dir) - 16.0) < 0.001 and (point - launch).normalized().dot(dir) > 0.9999, "피해 신호 시점에 실제 탄두가 대각선상의 적과 같은 거리")
	else:
		_check(false, "대각선 적중 신호 누락")
	await _setup()
	arrow = await _release()
	rear.queue_free()
	var late := _enemy(DIR * 26)
	await _ticks(60)
	_check(late.current_hp == 864 and not is_instance_valid(arrow), "발사 후 표적이 소실돼도 사거리 안의 다음 적과 충돌")
	await _setup()
	await _aim()
	actor.queue_free()
	await _ticks(26)
	_check(events.is_empty() and rear.current_hp == 999 and get_nodes_in_group("skill_vfx_3d").is_empty(), "조준 도중 시전자 제거 시 잔상이나 예약 발사 없음")
	await _setup()
	arrow = await _release()
	battle.queue_free()
	await _ticks(42)
	_check(not is_instance_valid(arrow) and get_nodes_in_group("skill_vfx_3d").is_empty(), "비행 중 전투 장면 제거 시 화살과 콜백 정리")


## 서문 주간에 포착한 누락. 직전 틱에는 적이 촉보다 조금 앞섰고, 다음 틱에는 서로 지나쳤다.
func _crossing() -> void:
	for scale in [1.0, 2.0]:
		clock.set_time_scale(scale)
		await _setup()
		var arrow := await _release()
		var step: float = RangedSkills3D.SHOT_SPEED * scale / 60.0
		var previous: float = arrow.global_position.dot(DIR) + 2.0 * step
		rear.position = DIR * (previous + 0.11)
		await _ticks(2)
		_check(rear.current_hp == 999 and absf(arrow.global_position.dot(DIR) - previous) < 0.002, "%d배속에서 마주 오는 적에게 미리 피해를 주지 않음" % scale)
		var contact := {}
		rear.hit_taken.connect(func(_amount): contact.distance = arrow.global_position.dot(DIR))
		rear.position -= DIR * 0.1875 * scale
		await _ticks(2)
		var expected: float = previous + 0.11 * step / (step + 0.1875 * scale)
		_check(rear.current_hp == 864 and not is_instance_valid(arrow), "%d배속에서 물리 틱 사이에 마주 지나간 적과 한 번 충돌" % scale)
		_check(absf(float(contact.get("distance", -1.0)) - expected) < 0.002, "%d배속에서 두 이동 경로의 교차 지점에 탄두 정렬" % scale)
	clock.set_time_scale(1.0)


func _timing() -> void:
	await _setup()
	_check(await _aim(), "정지 시험 조준 시작")
	var left := actor._fixed_aim.left
	clock.set_time_scale(0.0)
	await _ticks(18)
	_check(actor._fixed_aim.left == left and actor._skill_cds.is_empty(), "정지 중 조준과 재사용 보류")
	clock.set_time_scale(2.0)
	var arrow := await _release()
	_check(arrow != null, "2배속에서 발사")
	if arrow == null:
		clock.set_time_scale(1.0)
		return
	var point := arrow.global_position
	var cd: float = actor._skill_cds[ID]
	clock.set_time_scale(0.0)
	await _ticks(24)
	_check(arrow.global_position == point and actor._skill_cds[ID] == cd and rear.current_hp == 999, "정지 중 화살·피해·쿨타임 정지")
	clock.set_time_scale(2.0)
	# physics_frame 신호 안에서 배속을 바꾼 틱의 delta는 이미 정해져 있다.
	await physics_frame
	print("SWITCH_STEP ",(arrow.global_position - point).dot(DIR)," delta=",actor.get_physics_process_delta_time())
	point = arrow.global_position
	for i in 4:
		await physics_frame
		print("DOUBLE_STEP ",i," ",(arrow.global_position - point).dot(DIR)," delta=",actor.get_physics_process_delta_time())
	_check(absf((arrow.global_position - point).dot(DIR) - 4 * 2.0 * RangedSkills3D.SHOT_SPEED / 60.0) < 0.002, "2배속에서 탄두도 두 배 전진")
	await _ticks(20)
	_check(rear.current_hp == 864 and not is_instance_valid(arrow), "2배속에서 한 번만 적중")
	clock.set_time_scale(1.0)
