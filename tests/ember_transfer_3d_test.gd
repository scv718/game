extends SceneTree

## godot --headless --path . --fixed-fps 60 -s res://tests/ember_transfer_3d_test.gd
const E := preload("res://scripts/element_skills_3d.gd")
const BURNS := preload("res://scripts/burn_ticks_3d.gd")
const EMBER := preload("res://scripts/ember_transfer_3d.gd")
const MERC := preload("res://scenes/mercenary_3d.tscn")
const FOE := preload("res://scenes/enemy_3d.tscn")
const GATE := preload("res://scenes/gate_3d.tscn")
const ID := "f_ember_transfer"
const DEF := E.SKILLS.f_ember_transfer
const FROM := Vector3.ZERO
const HOT := Vector3(0, 0, -11)
const NEXT := HOT + Vector3.RIGHT * 3.35


## 실제 기술 선택과 공격 동작을 거치되 시험 인스턴스의 칸만 바꾼다.
class TrialMage extends MercenaryActor3D:
	var trial_slots := ["f_ember_transfer"]
	var replace_rare := false
	var steps := 0
	var release_tick := -1
	var launch_cd := 0.0

	func _ground_skill_slots() -> Array:
		if replace_rare:
			var actual := super._ground_skill_slots()
			for i in actual.size():
				if actual[i].id == "f_wall":
					actual[i] = {"id": "f_ember_transfer", "def": ElementSkills3D.SKILLS.f_ember_transfer, "unlock": 10}
			return actual
		var out := []
		for id in trial_slots:
			out.append({"id": id, "def": ElementSkills3D.SKILLS[id]})
		return out

	func _attack_step() -> void:
		steps += 1
		super._attack_step()
		if release_tick < 0 and _skill_cds.has("f_ember_transfer"):
			release_tick = Engine.get_physics_frames()
			launch_cd = _skill_cds.f_ember_transfer


class Target extends Node3D:
	var alive := true
	var on_wall := false
	var current_hp := 9999
	var max_hp := 9999
	var hits: Array[int] = []
	var stamps: Array[int] = []
	var remaining: Array[int] = []
	var _sprite: AnimatedSprite3D

	func take_damage(amount: int) -> void:
		current_hp -= amount
		hits.append(amount)
		stamps.append(Engine.get_physics_frames())
		remaining.append(BURNS.pending(self, true))


var checks := 0
var failures := 0
var field: Node3D
var scene: Node3D
var clock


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


func _reset() -> void:
	if is_instance_valid(scene):
		scene.free()
	scene = Node3D.new()
	field.add_child(scene)
	EnemyGrid3D.invalidate()


func _target(p: Vector3) -> Target:
	var enemy := Target.new()
	enemy.position = p
	scene.add_child(enemy)
	enemy.add_to_group(&"enemies_3d")
	EnemyGrid3D.invalidate()
	return enemy


func _enemy(p: Vector3, hp := 9999) -> EnemyActor3D:
	var enemy := FOE.instantiate() as EnemyActor3D
	enemy.max_hp = hp
	enemy.records_death = false
	enemy.position = p
	scene.add_child(enemy)
	enemy.set_physics_process(false)
	EnemyGrid3D.invalidate()
	return enemy


func _gate(at: Vector3, open: bool) -> Gate3D:
	var gate := GATE.instantiate() as Gate3D
	gate.position = at
	gate.setup("north")
	scene.add_child(gate)
	gate.set_open(open)
	return gate


func _cast() -> int:
	return E.cast(DEF, FROM, 100, 17.0, scene)


func _pair() -> Array:
	_reset()
	var first := _target(HOT)
	var second := _target(NEXT)
	E._burn(first, 5, 3.0)
	return [first, second]


func _wait_bridge() -> bool:
	for i in 55:
		if scene.get_node_or_null("EmberBridge") != null:
			return true
		await physics_frame
	return false


func _run() -> void:
	clock = root.get_node("GameTime")
	clock.set_auto_advance(false)
	field = Node3D.new()
	root.add_child(field)
	current_scene = field
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 60
	cam.position = Vector3(35, 35, 0)
	cam.rotation_degrees = Vector3(-45, 90, 0)
	field.add_child(cam)
	await _old_burns()
	await _selection()
	await _success()
	await _changes()
	await _barriers()
	await _time_and_cleanup()
	await _automatic()
	_reset()
	root.get_node("AudioManager").stop_one_shots()
	field.free()
	# --fixed-fps는 게임만 가속한다. 종료 직전에 멈춘 WAV는 실제 오디오 믹서가 놓을 때까지 기다린다.
	var mixer_deadline := Time.get_ticks_msec() + 120
	await _ticks(8)
	var remaining := mixer_deadline - Time.get_ticks_msec()
	if remaining > 0:
		OS.delay_msec(remaining)
		await process_frame
	print("EMBER_TRANSFER checks=%d failures=%d" % [checks, failures])
	quit(0 if failures == 0 else 1)


func _old_burns() -> void:
	_reset()
	var ignite := _target(Vector3.RIGHT * 7)
	var wall := _target(Vector3.RIGHT * 47)
	var barrier := _target(Vector3.RIGHT * 87)
	var stack := _target(Vector3.RIGHT * 127)
	var empty := _target(Vector3.RIGHT * 167)
	E._burn(empty, 0, 2.0)
	E._burn(empty, 11, 0.75)
	_check(BURNS.pending(empty) == 0, "실제 피해 예약이 0개면 출발점이 아님")
	E._burn(stack, 7, 1.0)
	E._burn(stack, 11, 2.0)
	BURNS.add(stack, 3, 3.0, false)
	_check(BURNS.pending(stack) == 6 and BURNS.pending(stack, true) == 3, "겹친 기존 틱과 전이 틱을 따로 집계")
	_check(E.cast(E.SKILLS.f_ignite, FROM, 100, 17, scene) == 1, "기존 발화 시전")
	_check(E.cast(E.SKILLS.f_wall, Vector3.RIGHT * 40, 100, 17, scene) == 1, "기존 불장막 시전")
	_check(E.cast(E.SKILLS.f_blockade, Vector3.RIGHT * 80, 100, 17, scene) == 1, "기존 화염 봉쇄 시전")
	await _ticks(10)
	_check(ignite.hits == [80] and BURNS.pending(ignite, true) == 4, "발화 첫 피해 80과 원본 틱 4회")
	_check(wall.hits == [130] and BURNS.pending(wall, true) == 3, "불장막 첫 피해 130과 원본 틱 3회")
	_check(barrier.hits == [82] and BURNS.pending(barrier, true) == 3, "화염 봉쇄 첫 피해 82와 원본 틱 3회")
	await _ticks(57)
	_check(stack.hits == [7, 11, 3] and BURNS.pending(stack, true) == 1 and BURNS.pending(stack) == 3, "서로 독립적인 중첩 피해와 남은 원본 한 틱")
	await _ticks(60)
	_check(BURNS.pending(stack, true) == 0 and BURNS.pending(stack) == 1, "원본이 끝난 뒤 전이 틱만 남으면 출발 자격 종료")
	_check(stack.remaining.size() >= 4 and stack.remaining[3] == 0, "마지막 기존 피해 신호 시점에 원본 자격 소멸")
	await _ticks(60)
	_check(stack.hits == [7, 11, 3, 11, 3, 3] and not stack.has_meta(BURNS.KEY), "원본과 전이 피해 전부 소진 후 상태 제거")
	_check(BURNS.pending(ignite, true) == 1 and BURNS.pending(wall) == 0 and BURNS.pending(barrier) == 0, "기술별 원래 화상 지속 시간 보존")
	await _ticks(60)
	_check(ignite.hits == [80, 40, 40, 40, 40], "발화 기존 피해 순서와 수치 보존")
	_check(wall.hits == [130, 46, 46, 46], "불장막 기존 피해 순서와 수치 보존")
	_check(barrier.hits == [82, 25, 25, 25], "화염 봉쇄 재진입 없는 한 번의 기존 화상")
	for target in [ignite, wall, barrier]:
		var spaced := true
		for i in range(1, target.stamps.size()):
			spaced = spaced and abs(target.stamps[i] - target.stamps[i - 1] - 60) <= 3
		_check(spaced and not target.has_meta(BURNS.KEY), "기존 화상 1초 간격과 마지막 상태 정리")


func _selection() -> void:
	_reset()
	var first := _target(HOT)
	var other := _target(NEXT)
	_check(_cast() == 0 and scene.get_node_or_null("EmberSeed") == null, "화상이 없는 두 적에게 미발사")
	E._burn(first, 5, 2)
	E._burn(other, 5, 2)
	_check(_cast() == 0, "이미 불타는 수신자 제외")
	var far := _target(HOT + Vector3.LEFT * 3.61)
	_check(_cast() == 0, "3.6 바깥 이웃 제외")
	far.position.x = -3.6
	EnemyGrid3D.invalidate()
	_check(EMBER._neighbor(first, 3.6) == far, "3.6 경계 포함")
	far.on_wall = true
	_check(_cast() == 0, "높이 수치가 같아도 지상과 성벽 위 사이 전이 불가")
	far.on_wall = false
	far.position.y = 4.0
	_check(_cast() == 0, "다른 높이의 전장 제외")
	_reset()
	first = _target(Vector3(0, 0, -17.1))
	other = _target(Vector3(0, 0, -16.1))
	E._burn(first, 1, 2)
	_check(_cast() == 0, "이웃만 사거리 안에 있으면 미발사")
	_reset()
	first = _target(HOT)
	other = _target(NEXT)
	BURNS.add(first, 11, 2.0, false)
	_check(_cast() == 0, "전이 화상만으로는 다시 번지지 않음")
	E._burn(first, 9, 1.0)
	_check(EMBER._source(scene, null, FROM, 17, 3.6) == first, "전이와 원본이 겹치면 원본이 있는 동안 출발 가능")
	await _ticks(65)
	_check(_cast() == 0 and BURNS.pending(first) == 1, "전이만 남으면 출발 불가")
	E._burn(other, 1, 3.0)
	_check(_cast() == 0, "전이로 타는 적도 수신자에서 제외")
	await _ticks(60)
	_check(EMBER._neighbor(other, 3.6) == first, "전이 마지막 피해 뒤 다시 수신 가능")
	_reset()
	var isolated := _target(Vector3(0, 0, -3))
	first = _target(HOT)
	E._burn(isolated, 1, 2.0)
	E._burn(first, 1, 2.0)
	var a := _target(HOT + Vector3.RIGHT * 2.0)
	var b := _target(HOT + Vector3.LEFT * 2.0)
	var expected := a if a.get_instance_id() < b.get_instance_id() else b
	_check(EMBER._source(scene, null, FROM, 17, 3.6) == first, "가장 가까운 불탄 적이 고립되면 다음 출발점 검사")
	_check(EMBER._neighbor(first, 3.6) == expected, "동거리 이웃의 순서를 인스턴스 ID로 고정")
	a.remove_from_group("enemies_3d")
	a.add_to_group("enemies_3d")
	EnemyGrid3D.invalidate()
	_check(EMBER._neighbor(first, 3.6) == expected, "그룹 순서를 바꿔도 동거리 선택 동일")
	b.position.x = -1.25
	_check(EMBER._neighbor(first, 3.6) == b, "가장 가까운 불타지 않는 이웃 우선")
	var closer := _target(Vector3(2.0, 0, -3))
	_check(EMBER._source(scene, null, FROM, 17, 3.6) == isolated and EMBER._neighbor(isolated, 3.6) == closer, "여러 쌍이면 시전자에게 가까운 유효 출발점 우선")


func _success() -> void:
	var targets := _pair()
	var first: Target = targets[0]
	var other: Target = targets[1]
	var third := _target(HOT + Vector3.LEFT * 3.5)
	var fired := Engine.get_physics_frames()
	_check(_cast() == 1 and scene.get_node_or_null("EmberSeed") != null, "실제 첫 불씨가 생성되면 사용 처리")
	_check(first.hits.is_empty() and BURNS.pending(other) == 0, "발사 순간에 즉시 피해나 선행 전이 없음")
	_check(await _wait_bridge(), "첫 적중 뒤 두 적 사이에 짧은 호 생성")
	var begin := Engine.get_physics_frames()
	_check(first.hits == [125] and other.hits.is_empty(), "첫 적 단일 피해 125와 둘째 적 즉시 피해 없음")
	_check(abs(begin - fired - 30) <= 2, "첫 탄은 기존 마법 투사체 속도")
	_check(scene.get_node_or_null("EmberSeed") == null and BURNS.pending(other) == 0, "첫 탄 소멸과 전이 비행을 구분")
	for i in 20:
		if BURNS.pending(other) > 0:
			break
		await physics_frame
	var received := Engine.get_physics_frames()
	print("EMBER_CUE first=",begin-fired," hop=",received-begin)
	_check(abs(received - begin - 10) <= 1, "전이 비행은 약 0.16초")
	_check(BURNS.pending(other) == 2 and BURNS.pending(other, true) == 0, "수신자에게 재전이되지 않는 2틱 예약")
	_check(other.get_node_or_null("TransferredEmbers") != null and first.get_node_or_null("TransferredEmbers") == null, "둘째 적에게만 새 잔불")
	_check(BURNS.pending(third) == 0 and third.hits.is_empty(), "세 번째 적에게 전이와 광역 피해 없음")
	await _ticks(51)
	_check(other.hits.is_empty(), "도착 직후 1초 전 미리 화상 피해를 주지 않음")
	await _ticks(16)
	_check(other.hits == [22] and BURNS.pending(other) == 1, "첫 1초에 기본 공격력의 22%")
	await _ticks(60)
	_check(other.hits == [22, 22] and BURNS.pending(other) == 0, "둘째 1초에 같은 피해를 주고 종료")
	_check(other.stamps.size() == 2 and abs(other.stamps[0] - received - 60) <= 3 and abs(other.stamps[1] - other.stamps[0] - 60) <= 3, "정확한 전이 피해 주기")
	_check(other.get_node_or_null("TransferredEmbers") == null and scene.get_node_or_null("EmberBridge") == null, "전이 호와 잔불 정리")
	_check(first.hits == [125, 5, 5] and third.hits.is_empty(), "처음 타던 적의 기존 화상 유지, 전이 연쇄 없음")


func _changes() -> void:
	_reset()
	var source := _enemy(HOT, 300)
	var receiver := _target(NEXT)
	E._burn(source, 11, 3)
	_check(_cast() == 1, "선행 사망 시험 발사")
	await _ticks(9)
	source.take_damage(500)
	await _ticks(45)
	_check(not is_instance_valid(source) and BURNS.pending(receiver) == 0 and receiver.hits.is_empty(), "첫 탄보다 먼저 죽으면 전이 없음")
	_check(scene.get_node_or_null("EmberSeed") == null and scene.get_node_or_null("EmberBridge") == null, "사라진 첫 표적의 투사체 정리")
	_reset()
	source = _enemy(HOT, 100)
	receiver = _target(NEXT)
	E._burn(source, 11, 3)
	_check(_cast() == 1, "처치 시험 발사")
	await _ticks(36)
	_check(not is_instance_valid(source) and scene.get_node_or_null("EmberBridge") != null, "첫 타격으로 죽어도 그 자리에서 전이탄 생성")
	await _ticks(12)
	_check(BURNS.pending(receiver) == 2, "사라진 출발점을 참조하지 않고 수신자에게 예약")
	await _ticks(124)
	_check(receiver.hits == [22, 22], "첫 타격 처치 시 수신자에게도 두 번만 화상")
	_reset()
	var hot := _target(HOT)
	receiver = _target(NEXT)
	E._burn(hot, 17, 1)
	await _ticks(43)
	_check(_cast() == 1, "발사 순간에는 화상이 남아 있음")
	await _ticks(50)
	_check(hot.hits == [17, 125] and BURNS.pending(receiver) == 0, "첫 탄보다 먼저 화상이 끝나면 단일 타격만 적용")
	var pair := _pair()
	var later := _target(HOT + Vector3.LEFT * 3.5)
	_cast()
	await _ticks(12)
	pair[1].position.x = 5.0
	later.position.x = -2.0
	await _ticks(42)
	_check(BURNS.pending(pair[1]) == 0 and BURNS.pending(later) == 2, "비행 중 순서가 바뀌면 첫 적중 위치에서 이웃을 다시 선택")
	pair = _pair()
	_cast()
	await _ticks(12)
	pair[1].position.x = 3.7
	await _ticks(38)
	_check(pair[0].hits == [125] and BURNS.pending(pair[1]) == 0, "첫 적중 때 반경 밖이면 첫 피해만 적용")
	pair = _pair()
	_cast()
	await _ticks(8)
	pair[0].position.x = 6.0
	later = _target(Vector3(8.0, 0, HOT.z))
	pair[1].position.x = 1.0
	await _ticks(47)
	_check(BURNS.pending(later) == 2 and BURNS.pending(pair[1]) == 0, "움직인 첫 적의 실제 위치에서 전이 시작")
	pair = _pair()
	later = _target(HOT + Vector3.LEFT * 3.5)
	_cast()
	await _wait_bridge()
	pair[1].queue_free()
	await _ticks(20)
	_check(BURNS.pending(later) == 0 and scene.get_node_or_null("EmberBridge") == null, "전이 대상이 사라져도 세 번째 적으로 변경하지 않음")
	pair = _pair()
	later = _target(HOT + Vector3.LEFT * 3.5)
	_cast()
	await _wait_bridge()
	E._burn(pair[1], 31, 2)
	later.position.x = -0.5
	await _ticks(21)
	_check(BURNS.pending(pair[1]) == 2 and BURNS.pending(pair[1], true) == 2 and BURNS.pending(later) == 0, "도착 직전 다른 기술에 불붙으면 중복 부여나 재선택 없음")
	_check(pair[1].get_node_or_null("TransferredEmbers") == null, "실패한 전이는 새 잔불을 남기지 않음")
	pair = _pair()
	later = _target(HOT + Vector3.LEFT * 3.5)
	_cast()
	await _wait_bridge()
	later.position.x = -0.5
	pair[0].position.x = -7
	await _ticks(21)
	_check(BURNS.pending(pair[1]) == 2 and BURNS.pending(later) == 0, "첫 적중 뒤에는 출발점의 이동과 더 가까운 새 이웃을 무시")
	pair = _pair()
	_check(_cast() == 1 and _cast() == 1, "둘이 같은 표적에 동시 발사 가능")
	await _ticks(51)
	_check(pair[0].hits == [125, 125] and BURNS.pending(pair[1]) == 2, "동시 전이탄의 첫 피해는 각각 적용하고 잔불은 한 차례만 부여")


func _barriers() -> void:
	_reset()
	var gate := _gate(HOT, false)
	var hot := _target(HOT + Vector3.BACK * 1.65)
	var next := _target(HOT + Vector3.FORWARD * 1.65)
	E._burn(hot, 9, 8)
	await _ticks(2)
	_check(_cast() == 0 and scene.get_node_or_null("EmberSeed") == null, "두 적 사이 닫힌 실제 성문 차단")
	gate.set_open(true)
	await _ticks(2)
	_check(_cast() == 1, "열린 성문은 전이 허용")
	await _ticks(8)
	gate.set_closed()
	await _ticks(36)
	_check(hot.hits == [125] and BURNS.pending(next) == 0, "첫 탄 도중 닫힌 문은 전이를 막음")
	gate.set_open(true)
	await _ticks(2)
	_check(_cast() == 1 and await _wait_bridge(), "열린 문 너머 수신자에게 전이탄을 보냄")
	gate.set_closed()
	await _ticks(21)
	_check(BURNS.pending(next) == 0 and next.get_node_or_null("TransferredEmbers") == null, "전이 도중 닫힌 문은 수신자의 화상을 차단")
	gate.set_open(true)
	await _ticks(2)
	_cast()
	await _ticks(43)
	_check(BURNS.pending(next) == 2, "도착까지 열려 있으면 2틱 예약")
	_reset()
	hot = _target(HOT + Vector3.BACK * 1.65)
	next = _target(HOT + Vector3.FORWARD * 1.65)
	var wall := StaticBody3D.new()
	wall.collision_layer = CollisionLayers3D.WALL
	wall.collision_mask = 0
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(6, 2, 1)
	collider.shape = shape
	wall.add_child(collider)
	wall.position = HOT + Vector3.UP
	scene.add_child(wall)
	E._burn(hot, 1, 3)
	await _ticks(2)
	_check(_cast() == 0, "두 적 사이 성벽 충돌체 차단")
	var visible := _target(hot.position + Vector3.LEFT * 3.48)
	_check(EMBER._neighbor(hot, 3.6) == visible, "성벽 뒤 가까운 적을 지나 통하는 쪽의 가장 가까운 적 선택")
	var pair := _pair()
	_cast()
	await _wait_bridge()
	pair[1].position.y = 3.5
	await _ticks(20)
	_check(BURNS.pending(pair[1]) == 0, "전이 중 다른 높이로 이동하면 화상 없음")


func _time_and_cleanup() -> void:
	var pair := _pair()
	_cast()
	await _ticks(8)
	var seed := scene.get_node_or_null("EmberSeed") as MeshInstance3D
	if not is_instance_valid(seed):
		_check(false, "정지 시험의 첫 탄 생성")
		return
	var point := seed.global_position
	clock.set_time_scale(0.0)
	await _ticks(39)
	_check(seed.global_position == point and pair[0].hits.is_empty() and BURNS.pending(pair[0]) == 3, "첫 비행 중 정지하면 탄두와 원래 화상 보류")
	clock.set_time_scale(2.0)
	var resumed := Engine.get_physics_frames()
	var active := await _wait_bridge()
	var bridge := scene.get_node_or_null("EmberBridge") as MeshInstance3D
	_check(active and Engine.get_physics_frames() - resumed <= 13 and pair[0].hits == [125], "2배속 재개 후 남은 비행을 절반 시간에 진행")
	if not is_instance_valid(bridge):
		clock.set_time_scale(1.0)
		return
	var head := bridge.get_node("EmberSpark") as MeshInstance3D
	await _ticks(2)
	point = head.global_position
	clock.set_time_scale(0.0)
	await _ticks(22)
	_check(head.global_position == point and BURNS.pending(pair[1]) == 0, "호가 멈춘 동안 수신자는 불타지 않음")
	clock.set_time_scale(2.0)
	await _ticks(6)
	_check(BURNS.pending(pair[1]) == 2 and pair[1].hits.is_empty(), "2배속으로 전이 비행 완료")
	clock.set_time_scale(0.0)
	var old_hp: int = pair[0].current_hp
	await _ticks(77)
	_check(pair[1].hits.is_empty() and pair[0].current_hp == old_hp and BURNS.pending(pair[1]) == 2, "전술 정지 중 두 적의 피해와 남은 횟수 보존")
	clock.set_time_scale(2.0)
	await _ticks(32)
	_check(pair[1].hits == [22] and BURNS.pending(pair[1]) == 1, "2배속 0.5초에 첫 화상")
	await _ticks(30)
	_check(pair[1].hits == [22, 22] and BURNS.pending(pair[1]) == 0, "2배속 두 번째 화상 뒤 종료")
	clock.set_time_scale(1.0)
	pair = _pair()
	_cast()
	await _ticks(6)
	scene.queue_free()
	await _ticks(45)
	_check(not is_instance_valid(pair[0]) and get_nodes_in_group("skill_vfx_3d").is_empty(), "첫 비행 중 장면 종료 시 예약 피해와 메시 정리")
	pair = _pair()
	_cast()
	await _wait_bridge()
	scene.queue_free()
	await _ticks(30)
	_check(not is_instance_valid(pair[1]) and get_nodes_in_group("skill_vfx_3d").is_empty(), "전이 비행 중 장면 제거 시 전달 예약과 호 정리")
	pair = _pair()
	_cast()
	await _ticks(45)
	_check(BURNS.pending(pair[1]) == 2, "전이 화상 진행 중에 장면을 제거할 준비")
	scene.queue_free()
	await _ticks(130)
	_check(not is_instance_valid(pair[1]) and get_nodes_in_group("skill_vfx_3d").is_empty(), "전이 화상 도중 장면 종료 후 잔불과 타이머 유령 피해 없음")
	_reset()
	var transient := _target(HOT)
	E._burn(transient, 70, 3)
	scene.remove_child(transient)
	_check(not transient.has_meta(BURNS.KEY), "트리에서 분리하며 화상 상태 폐기")
	scene.add_child(transient)
	E._burn(transient, 10, 1)
	await _ticks(74)
	_check(transient.hits == [10] and BURNS.pending(transient) == 0, "재진입 뒤 이전 장면 타이머가 새 화상과 섞이지 않음")


func _mage(look: String, use_trial: bool, rare_slots := false, at := Vector3.ZERO) -> MercenaryActor3D:
	var data := MercenaryData.new("ember_" + look, look, MercenaryData.MercClass.MAGE)
	MercSprite3D.assign_look(data.id, look if not use_trial or rare_slots else "ember_test_look")
	data.set_meta("grade", "rare" if use_trial else "unique")
	data.attack_damage = 100
	data.attack_interval = 6.0
	data.level = 10
	var node := MERC.instantiate()
	if use_trial:
		node.set_script(TrialMage)
		node.replace_rare = rare_slots
	var mage := node as MercenaryActor3D
	mage.merc_data = data
	mage.model_look = look
	mage.position = at
	scene.add_child(mage)
	return mage


func _wait_turn(mage: MercenaryActor3D) -> bool:
	# 애니메이션마다 준비 동작의 길이가 다르다. 공격이 끝나 6초 쿨타임을 쓴 첫 틱을 읽는다.
	for i in 90:
		if mage._attack_cd > 1.0:
			print("AUTO ", mage.model_look, " turn=", i, " skill=", mage.last_skill, " cds=", mage._skill_cds)
			return true
		await physics_frame
	return false


func _automatic() -> void:
	_reset()
	_check(DEF.tier == "mid" and E.SLOT_TIERS.rare.has(DEF.tier), "레어 마법사의 중급 칸으로 시험 가능")
	_check(E.pool("fire", "mid") == ["f_wall"] and E.pool("fire", "basic") == ["f_lance", "f_fireball", "f_ignite"], "공용 불 계열 목록에 미배정")
	for grade in E.SLOT_TIERS:
		_check(not ID in E.slot_ids("fire", grade), grade + " 자동 배정 유지")
	var normal := _mage("m1_lighter", true, true) as TrialMage
	var lena := _mage("f1_tsundere", false, false, Vector3.LEFT * 6.0)
	var ids := func(s): return s.id
	_check(E.slots_for(normal.merc_data).map(ids) == ["p_mastery", "f_lance", "f_fireball", "p_focus", "f_wall"], "바스의 고정 구성 유지")
	_check(E.slots_for(lena.merc_data).map(ids) == ["p_mastery", "f_lance", "f_blockade", "p_focus", "f_ignite"], "레나의 고정 구성 유지")
	_check(normal._ground_skill_slots().map(ids) == ["p_mastery", "f_lance", "f_fireball", "p_focus", ID], "해당 시험 인스턴스만 마지막 칸을 교체")
	normal.merc_data.level = 5
	_check(not ID in normal._ground_skill_slots().map(ids), "시험 슬롯도 레벨이 부족하면 사용하지 않음")
	normal.merc_data.level = 10
	var first := _enemy(HOT)
	var second := _enemy(NEXT)
	normal._attack_cd = 0.85
	_check(await _wait_turn(lena), "레나의 공격 표식 도달")
	_check(lena.last_skill == "발화" and first.current_hp == 9911 and BURNS.pending(first, true) == 4, "실제 레나 Lv10이 먼저 발화와 4틱 화상을 적용")
	_check(normal.steps > 0 and normal.release_tick < 0, "다른 마법사의 공격 차례가 되기 전 발사하지 않음")
	_check(await _wait_turn(normal), "레어 마법사의 다음 공격 표식 도달")
	_check(normal.last_skill == "불씨 전이" and normal.release_tick > 0 and normal._focus_target == null, "두 마법사의 실제 자동 전투에서 집중 명령 없이 전이 발동")
	_check(is_equal_approx(normal.launch_cd, 6.8) and BURNS.pending(second) == 0, "발사 시점에 8초 대기와 실제 속성 집중 15% 감소 적용")
	await _ticks(54)
	var spent := 4 - BURNS.pending(first, true)
	_check(spent > 0 and first.current_hp == 9911 - 138 - 44 * spent and BURNS.pending(second) == 2, "첫 피해에 속성 숙련 적용, 원래 발화와 전이 동시 유지")
	await _ticks(127)
	_check(second.current_hp == 9999 - 44, "레어 패시브가 있어도 전이 화상은 기본 공격력의 22%씩 두 번")
	_reset()
	first = _enemy(HOT)
	second = _enemy(NEXT)
	var trial := _mage("m1_lighter", true) as TrialMage
	_check(await _wait_turn(trial), "전이 조건 미충족 시 평타 발사")
	await _ticks(40)
	_check(trial.steps > 0 and trial.release_tick < 0 and not trial._skill_cds.has(ID), "화상 없는 두 적이면 전이 대기 미소모")
	_check(first.current_hp == 9899 and second.current_hp == 9999 and trial.last_skill.is_empty(), "쌍이 없으면 일반 마법 평타 한 번")
	_reset()
	first = _enemy(HOT)
	second = _enemy(NEXT)
	trial = _mage("m1_lighter", true) as TrialMage
	trial.trial_slots = ["f_lance", ID]
	_check(await _wait_turn(trial), "다른 유효한 공격 칸 사용")
	_check(trial.last_skill == "화염창" and not trial._skill_cds.has(ID) and trial._skill_cds.has("f_lance"), "유효한 쌍이 없으면 다음 기술을 발동")
	_reset()
	first = _enemy(HOT)
	second = _enemy(NEXT)
	E._burn(first, 6, 3)
	trial = _mage("m1_lighter", true) as TrialMage
	_check(await _wait_turn(trial), "패시브가 없는 시험 마법사 발사")
	_check(is_equal_approx(trial.launch_cd, 8.0) and trial.release_tick > 0 and first.current_hp == 9999, "첫 발사 시 대기 8초를 적용하고 피해는 비행 뒤에 발생")
	var cd: float = trial._skill_cds.get(ID, 0.0)
	clock.set_time_scale(0.0)
	await _ticks(22)
	_check(cd > 0.0 and cd == trial._skill_cds.get(ID, 0.0) and first.current_hp == 9999, "전술 정지 동안 시전자의 재사용 대기도 멈춤")
	clock.set_time_scale(2.0)
	first.queue_free()
	await _ticks(28)
	_check(trial._skill_cds.get(ID, 0.0) < cd - 0.8 and trial._skill_cds.get(ID, 0.0) > 0.0, "첫 표적이 사라져도 대기를 되돌리지 않고 2배속 적용")
	_check(BURNS.pending(second) == 0 and second.current_hp == 9999, "자동 공격 중 첫 표적 소실 시 남은 이웃에게 피해 없음")
	clock.set_time_scale(1.0)
