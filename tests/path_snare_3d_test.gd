extends SceneTree

## godot --headless --path . --fixed-fps 60 -s res://tests/path_snare_3d_test.gd

const E := preload("res://scripts/element_skills_3d.gd")
const S := preload("res://scripts/path_snare_3d.gd")
const AIM := preload("res://scripts/path_snare_aim_3d.gd")
const FX := preload("res://scripts/vfx/skill_path_snare.gd")
const MERC := preload("res://scenes/mercenary_3d.tscn")
const FOE := preload("res://scenes/enemy_3d.tscn")
const GATE := preload("res://scenes/gate_3d.tscn")
const ID := "bow_path_snare"
const DEF := E.SKILLS.bow_path_snare
const CLASS := MercenaryData.MercClass
const ROLE := MonsterRoles3D.Role
const HERE := Vector3(24, 0, 18)
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
const HP := 1200
const POST := HERE - X * 12.0


class Trial extends MercenaryActor3D:
	var kit := ID
	var steps := 0
	var released := false
	var tip := Vector3.ZERO
	var release_at := -1
	var aim_at := -1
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
		if _snare_aim != null and aim_at < 0:
			aim_at = Engine.get_physics_frames()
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
	await _doors_and_turns()
	await _entries()
	await _clock_and_cleanup()
	await _melee_and_overlap()
	clock.set_time_scale(1.0)
	world.free()
	root.get_node("AudioManager").stop_one_shots()
	await _ticks(10)
	await create_timer(0.1, true, false, true).timeout
	print("PATH_SNARE checks=%d failures=%d" % [checks, failures])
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
	var data := MercenaryData.new("ps_%d" % seq, "길목 시험", CLASS.ARCHER)
	data.level = 10
	data.max_hp = HP
	data.attack_damage = 100
	data.attack_interval = 4.0
	data.set_meta("grade", "rare")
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
	e.move_speed = 10.0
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


func _gate() -> Gate3D:
	var g := GATE.instantiate() as Gate3D
	g.setup("west")
	g.position = HERE - X * 7.0
	stage.add_child(g)
	g.set_open(true)
	return g


func _reset() -> void:
	if is_instance_valid(stage):
		stage.free()
	stage = Node3D.new()
	world.add_child(stage)
	cues.clear()
	hero = _archer(HERE)
	front = _foe(HERE - X * 21, X * 10)
	hero.state = MercenaryActor3D.MercState.ATTACK
	hero._target = front


func _wait_for_shot() -> S:
	for i in 38:
		var shot := hero.get_node_or_null("PathSnare") as S
		if shot != null:
			return shot
		await physics_frame
	return null


func _cast() -> S:
	S.launch(hero, POST, DEF, 100)
	return hero.get_node_or_null("PathSnare") as S


func _land(shot: S) -> void:
	for i in 21:
		if not is_instance_valid(shot) or shot.phase != S.Phase.FLYING:
			return
		await physics_frame


func _auto() -> void:
	_reset()
	front.global_position = HERE - X * 13.5  # 돌격병의 추격 포기 거리 14 안에서 시작한다.
	front.state = EnemyActor3D.EnemyState.ATTACK
	front._aggro = true
	front._target = hero
	front.set_physics_process(true)
	# 첫 경로 동기화가 지연되는 실행에서도 실제 접근이 시작된 뒤 공격 차례를 연다.
	for i in 30:
		await physics_frame
		if front.global_position.x > HERE.x - 13.48 and front.velocity.x > 0.0:
			break
	_check(front.velocity.x > 0.0, "적의 실제 경로 이동 시작")
	hero.set_focus_target(front)
	hero.set_physics_process(true)
	await _ticks(5)
	_check(hero._snare_aim != null and hero.has_node("SnareAim"), "실제 공격 차례에서 빈 땅에 조준")
	_check(hero._skill_cds.is_empty() and hero._attack_cd == 0.0 and hero.turns == 0, "조준 중 대기 미소모")
	var shot := await _wait_for_shot()
	_check(shot != null, "지상 궁수의 실제 _attack_step 발사")
	if shot == null:
		print("NO_SHOT ", hero.steps, " ", hero.turns, " ", hero._skill_cds, " ", front.state, " ", front.velocity)
		return
	_check(hero.release_at - hero.aim_at == 11 and hero.released, "0.18초 준비 뒤 모델의 발사 시점과 일치")
	_check(shot.start.distance_to(hero.tip) < 0.03, "모델 무기 끝에서 탄두 시작")
	_check(hero.turns == 1 and hero.last_skill == DEF.name and is_equal_approx(hero._skill_cds[ID], 8.0), "발사 시점에 8초 대기")
	_check(absf(shot.global_position.distance_to(front.global_position) - 4.5) < 0.19, "발사 당시 선두 0.45초 앞 고정")
	var point := shot.global_position
	_check(shot.phase == S.Phase.FLYING and shot._art.has_node("SnareArrow") and not hero.has_node("SnareAim"), "조준에서 탄두로 전환")
	await _land(shot)
	_check(shot.phase == S.Phase.ARMED and shot._art.has_node("TripLine") and cues == [0], "착지 소리와 깃·줄 설치")
	_check(front.current_hp == HP and not front.is_eclipse_bound(), "착지 전후 덫 밖에서는 피해 없음")
	for i in 20:
		if shot.phase == S.Phase.BOUND:
			break
		await physics_frame
	_check(shot.phase == S.Phase.BOUND and shot.caught == front, "실제 추격 중인 적이 스스로 줄을 밟음")
	_check(front.current_hp == HP - 75 and front.is_eclipse_bound(), "0.75배 단일 피해와 이동 정지")
	_check(shot.global_position == point and front.global_position.distance_to(point) <= 1.1, "실제 반경에서만 발동")
	var stop := front.global_position
	await _ticks(12)
	_check(cues == [0, 1] and shot._art.has_node("AnkleKnot") and not shot._art._loop.visible, "설치 후 별도 발목 줄 소리와 매듭")
	await _ticks(23)
	_check(front.global_position == stop and front.is_eclipse_bound(), "35틱째 이동 정지")
	await _ticks(1)
	_check(not front.is_eclipse_bound() and not hero.has_node("PathSnare"), "36틱에 정지 해제와 화살 정리")
	await _ticks(8)
	_check(front.global_position.x > stop.x and front._target == hero and front.current_hp == HP - 75, "원래 적 AI가 정상 추격하며 추가 피해 없음")


func _candidate() -> EnemyActor3D:
	EnemyGrid3D.invalidate()
	var aim := AIM.begin(hero, hero._ground_skill_slots()) as AIM
	if aim == null:
		return null
	var enemy := aim.foe
	aim.clear()
	hero._model3d.cancel_aim_shot()
	return enemy


func _filters() -> void:
	_reset()
	await _ticks(2)
	_check(DEF.candidate and DEF.tier == "mid" and DEF.name == "길목 멈춤살", "레어 후보 등록")
	var assigned := false
	for table in E.CLASS_LOADOUTS.values():
		for key in table:
			assigned = assigned or ID in table[key]
	_check(not assigned and not E.has_unlocked(hero.merc_data, ID), "기존 개인별 기술 및 시험 궁수의 실제 고정 슬롯에 미배정")
	_check(E._try_cast_slots(hero._ground_skill_slots(), hero.merc_data, hero._skill_cds, HERE, 100, 30, stage, hero).is_empty(), "발사 표식 없는 직접 호출 방지")
	_check(_candidate() == front, "방어 지점으로 접근 중인 선두")
	var lead := _foe(HERE - X * 17 + Z * 1.2, X * 10)
	_check(_candidate() == lead, "먼저 도달할 선두 우선")
	lead.global_position = front.global_position
	var first := lead if lead.get_instance_id() < front.get_instance_id() else front
	_check(_candidate() == first, "동일 도착 시간에는 안정적인 순서")
	lead.free()
	for role in [ROLE.CHARGER, ROLE.ASSASSIN, ROLE.BERSERKER, ROLE.GUARD, ROLE.DISRUPTOR]:
		front.role = role
		_check(_candidate() == front, "일반 근접 후보 " + str(ROLE.keys()[role]))
	for role in [ROLE.BOSS, ROLE.COMMANDER, ROLE.RANGED, ROLE.SUPPORT, ROLE.SIEGE]:
		front.role = role
		_check(_candidate() == null, "조준 제외 " + str(ROLE.keys()[role]))
	front.role = ROLE.CHARGER
	front.set_meta("tier", "elite")
	_check(_candidate() == null, "정예 제외")
	front.set_meta("tier", "common")
	front.on_wall = true
	_check(_candidate() == null, "성벽 위 적 제외")
	front.on_wall = false
	front._climber = WallClimber3D.new(front)
	for p in [WallClimber3D.Phase.CLIMB, WallClimber3D.Phase.TOP]:
		front._climber.phase = p
		_check(_candidate() == null, "등반·성벽 이동 제외")
	front._climber.free()
	front._climber = null
	front.global_position.y += 0.5
	_check(_candidate() == null, "다른 높이 제외")
	front.global_position.y -= 0.5
	front.state = EnemyActor3D.EnemyState.HOLD
	_check(_candidate() == null, "정지 상태의 남은 속도 제외")
	front.state = EnemyActor3D.EnemyState.MOVE
	for v in [Vector3.ZERO, Z * 10, -X * 10, X * 10 + Z * 4]:
		front.velocity = v
		_check(_candidate() == null, "정지·횡이동·후퇴·비껴가는 적 제외 " + str(v))
	front.velocity = X * 10
	front._fleeing = true
	front._panic_left = 1.0
	_check(_candidate() == null, "공포 도주 제외")
	front._panic_left = 0.0
	var at := front.global_position
	front.global_position = HERE - X * 4.9
	_check(_candidate() == null, "줄까지 닿기 전에 근접 사거리에서 멈추는 적 제외")
	front.global_position = HERE - X * 95
	_check(_candidate() == null, "사거리 밖 제외")
	front.global_position = at
	hero.on_wall = true
	_check(_candidate() == null, "성벽 궁수는 사용하지 않음")
	hero.on_wall = false
	hero._skill_cds[ID] = 1.0
	_check(_candidate() == null, "재사용 대기 중 제외")
	hero._skill_cds.clear()
	hero.kit = ID + ",bow_pin"
	_check(_candidate() == null, "더 높은 발동 가능 칸의 기존 순서 유지")
	hero.kit = ID
	front.global_position += Z * 8
	_check(_candidate() == null, "후열이나 방어 지점과 관계없는 접근 제외")
	var ally := _archer(HERE + Z * 8)
	front.state = EnemyActor3D.EnemyState.ATTACK
	front._target = ally
	for c in [CLASS.MAGE, CLASS.ARCHER, CLASS.HEALER]:
		ally.merc_data.merc_class = c
		_check(_candidate() == front, "방어 지점에서 벗어난 후열 추격 인식 " + str(c))
	ally.merc_data.merc_class = CLASS.WARRIOR
	_check(_candidate() == null, "길목을 벗어난 전사 추격 제외")
	ally.merc_data.merc_class = CLASS.MAGE
	ally.on_wall = true
	_check(_candidate() == null, "성벽 위 후열 제외")
	ally.on_wall = false
	ally.alive = false
	_check(_candidate() == null, "죽은 후열 제외")
	hero.defense_point = HERE + Z * 8
	front.state = EnemyActor3D.EnemyState.MOVE
	front._target = null
	_check(_candidate() == front, "궁수 위치가 아닌 지정 방어 지점 인식")
	_reset()
	await physics_frame
	var occupied := _foe(front.global_position + X * 6.3, Vector3.ZERO)
	occupied.role = ROLE.BOSS
	_check(_candidate() == null, "보스가 차지한 땅에는 조준하지 않음")
	occupied.free()
	floor_body.collision_layer = 0
	await physics_frame
	_check(_candidate() == null, "바닥이 없는 땅 제외")
	floor_body.collision_layer = CollisionLayers3D.GROUND
	await physics_frame
	_check(not S.floor_clear(hero, Vector3(WorldCoords3D.WORLD_HALF_UNITS + 1, 0, 0), true), "월드 경계 밖 제외")
	_check(_candidate() == front, "지면 복귀 후 다시 유효")



func _doors_and_turns() -> void:
	_reset()
	var gate := _gate()
	gate.set_closed()
	await _ticks(2)
	_check(_candidate() == null, "닫힌 성문 건너편 조준 금지")
	hero._attack_step()
	_check(hero.turns == 0 and hero._snare_aim == null and hero._skill_cds.is_empty(), "닫힌 성문만 보이면 평타도 보류")
	gate.set_open(true)
	await _ticks(2)
	_check(_candidate() == front, "열린 사선 복구")
	_reset()
	hero.kit = "bow_aimed," + ID
	await physics_frame
	hero._attack_step()
	_check(hero._snare_aim != null and hero._skill_cds.is_empty(), "다른 기술보다 높은 칸에서 준비 시작")
	front.velocity = -X * 10
	await physics_frame
	hero._attack_step()
	_check(hero._snare_aim == null and hero.turns == 1 and hero._skill_cds.has("bow_aimed") and not hero._skill_cds.has(ID), "조준 중 후퇴 시 다음 유효 기술")
	_reset()
	hero.kit = "bow_fixed_shot," + ID
	front.velocity = Z * 10
	await physics_frame
	hero._attack_step()
	_check(hero._fixed_aim != null and hero._snare_aim == null, "다음 칸의 사선 고정도 준비 가능")
	_reset()
	gate = _gate()
	await _ticks(2)
	hero._attack_step()
	_check(hero._snare_aim != null, "개문 상태 준비 시작")
	gate.set_closed()
	hero._attack_step()
	_check(hero.turns == 0 and hero._skill_cds.is_empty(), "성문이 닫힌 틱에 대체 사격을 보류")
	await physics_frame
	hero._attack_step()
	_check(hero._snare_aim == null and not hero.has_node("PathSnare") and not hero._skill_cds.has(ID), "조준 중 폐쇄 시 발사·대기 없음")
	await _ticks(60)
	_check(not hero.has_node("SnareAim") and front.current_hp == HP, "조준 취소 뒤 닫힌 문 너머 피해 없음")
	var open_target := _foe(HERE + Z * 5.0, Vector3.ZERO)
	hero._attack_step()
	await _ticks(60)
	_check(hero._target == open_target and hero.turns == 1 and open_target.current_hp == HP - 100 \
			and front.current_hp == HP and not hero._skill_cds.has(ID), "같은 쪽 열린 사선의 적에게만 평타 대체")
	_reset()
	gate = _gate()
	hero.set_focus_target(front)
	hero.set_physics_process(true)
	var fired := await _wait_for_shot()
	_check(fired != null and hero._skill_cds.has(ID), "실제 발사로 대기 시작")
	if fired != null:
		await _ticks(3)
		gate.set_closed()
		await _ticks(2)
		_check(fired.phase == S.Phase.CUT and not fired._art.has_node("TripLine"), "비행 중 성문이 닫히면 화살 소멸")
		await _ticks(18)
		_check(not hero.has_node("PathSnare") and hero._skill_cds[ID] > 7.0 and front.current_hp == HP, "차단 뒤에도 대기는 유지하고 설치·피해 없음")
	for layer in [CollisionLayers3D.WALL, CollisionLayers3D.BUILDING, CollisionLayers3D.RESOURCE]:
		_reset()
		var block := _box(stage, HERE - X * 8 + Y, Vector3(1, 2, 4), layer)
		await _ticks(2)
		_check(_candidate() == null, "정적 장애물 너머 조준 금지 " + str(layer))
		block.collision_layer = 0
		var shot := _cast()
		await _ticks(4)
		block.collision_layer = layer
		await _ticks(2)
		_check(shot.phase == S.Phase.CUT, "비행 중 새로 생긴 장애물 " + str(layer))
	_reset()
	gate = _gate()
	var last := _cast()
	await _ticks(ceili(last.travel * 60.0) - 1)
	_check(last.phase == S.Phase.FLYING, "착지 한 틱 전")
	gate.set_closed()
	await _ticks(2)
	_check(last.phase == S.Phase.CUT and not last._art.has_node("TripLine"), "착지 틱에 닫힌 문 재확인")
	_reset()
	last = _cast()
	await _ticks(ceili(last.travel * 60.0) - 1)
	floor_body.collision_layer = 0
	await _ticks(2)
	_check(last.phase == S.Phase.CUT, "착지 때 유효한 지면이 없으면 설치 무효")
	floor_body.collision_layer = CollisionLayers3D.GROUND
	_reset()
	gate = _gate()
	var landed := _cast()
	await _land(landed)
	gate.set_closed()
	front.global_position = POST + X * 0.7
	await _ticks(1)
	_check(landed.phase == S.Phase.BOUND and front.current_hp == HP - 75, "착지한 뒤 궁수 쪽 문이 닫혀도 이미 설치한 줄은 유지")
	_reset()
	hero.set_focus_target(front)
	hero.set_physics_process(true)
	await _ticks(5)
	front.queue_free()
	await _ticks(14)
	_check(hero._snare_aim == null and not hero.has_node("SnareAim") and not hero.has_node("PathSnare") and not hero._skill_cds.has(ID), "조준 도중 선두 소실 시 취소")
	_reset()
	hero.set_focus_target(front)
	hero.set_physics_process(true)
	var free_shot := await _wait_for_shot()
	if free_shot != null:
		var goal := free_shot.global_position
		hero.global_position += Z * 6.0
		front.free()
		await _land(free_shot)
		_check(free_shot.phase == S.Phase.ARMED and free_shot.global_position == goal, "발사 후 궁수 이동·선두 소실과 무관한 고정 착지점")
		_check(free_shot._art._shaft.global_position.is_equal_approx(goal), "땅에 닿은 탄두와 덫 중심 일치")
	_reset()
	var observed := []
	front.velocity = X * 10.0 + Z * 1.3
	hero.attack_performed.connect(func(foe): observed.append([foe, hero._model3d.tip_position()]))
	hero.set_focus_target(front)
	hero.set_physics_process(true)
	var oblique := await _wait_for_shot()
	_check(oblique != null and observed.size() == 1 and observed[0][0] == front, "비스듬한 접근 시 기존 공격 신호에 선두 유지")
	if oblique != null and observed.size() == 1:
		_check(oblique.start.distance_to(observed[0][1]) < 0.01 and hero.tip.distance_to(oblique.start) < 0.01, "발사 신호 도중과 직후 모두 무기 끝을 착지점으로 유지")
	_reset()
	var active := _cast()
	_check(not S.launch(hero, POST + Z * 6, DEF, 100) and _candidate() == null, "자기 화살 비행 중 중복 금지")
	await _land(active)
	_check(not S.launch(hero, POST + Z * 6, DEF, 100) and _candidate() == null, "자기 화살 설치 중 중복 금지")
	hero._attack_step()
	_check(hero.turns == 1 and hero._skill_cds.is_empty(), "설치 중에는 평타로 복귀")



func _entries() -> void:
	_check(is_equal_approx(S.crossing(-X * 2, X * 2, 1.1), 0.225), "한 틱에 반대편으로 지나가는 첫 교점")
	_check(is_equal_approx(S.crossing(X * 1.1 + Z * 3, X * 1.1 - Z * 3, 1.1), 0.5), "접선의 경계 접촉")
	_check(is_inf(S.crossing(X * 1.2 + Z * 3, X * 1.2 - Z * 3, 1.1)), "가까이 스친 경우 제외")
	_check(is_inf(S.crossing(X * 1.3, X * 1.4, 1.1)), "멀어지는 선분 제외")
	_check(is_equal_approx(S.crossing(X, X, 1.1), 0.0), "착지 때 이미 안쪽")
	_reset()
	var shot := _cast()
	front.global_position = POST
	await _ticks(3)
	_check(front.current_hp == HP and cues.is_empty(), "적이 탄도 위에 있어도 착지 전에는 미발동")
	await _land(shot)
	_check(shot.phase == S.Phase.BOUND and shot.age == 0.0 and shot.caught == front, "착지 틱에 이미 서 있던 적 처리")
	_check(front.current_hp == HP - 75 and cues == [0], "착지와 동시에 판정하되 소리는 순차 재생")
	await _ticks(8)
	_check(cues == [0, 1], "즉시 발동 소리 두 단계")
	_reset()
	hero.set_focus_target(front)
	hero.set_physics_process(true)
	shot = await _wait_for_shot()
	_check(shot != null, "고정 사점이 있는 자동 사격")
	if shot != null:
		var goal := shot.global_position
		front.global_position += Z * 6
		front.velocity = Z * 7
		var visitor := _foe(goal + Z * 2, -Z * 8)
		await _land(shot)
		_check(shot.phase == S.Phase.ARMED and shot.global_position == goal, "원래 선두가 경로 이탈해도 착지점 유지")
		visitor.global_position = goal + Z * 1.08
		await physics_frame
		_check(shot.caught == visitor and visitor.current_hp == HP - 75 and visitor.is_eclipse_bound(), "제삼자가 먼저 밟으면 그 적만 이동 정지")
		front.global_position = goal
		await _ticks(4)
		_check(front.current_hp == HP and not front.is_eclipse_bound(), "나중에 도착한 기존 선두에게는 미적용")
	_reset()
	front.global_position = POST + X * 2.0
	var early := _foe(POST - Z * 1.2, Vector3.ZERO)
	shot = _cast()
	await _land(shot)
	front.global_position = POST
	early.global_position = POST - Z * 0.7
	await physics_frame
	_check(shot.caught == early and front.current_hp == HP and early.current_hp == HP - 75, "같은 틱 20% 진입이 45% 진입보다 우선")
	_check(early.get_instance_id() > front.get_instance_id(), "더 늦게 생성되고 중심에서 먼 적이 먼저 밟은 경우")
	_reset()
	front.global_position = POST + X * 2
	var b := _foe(POST - X * 2, Vector3.ZERO)
	shot = _cast()
	await _land(shot)
	front.global_position = POST + X * 0.5
	b.global_position = POST - X * 0.5
	stage.move_child(b, 0)
	EnemyGrid3D.invalidate()
	await physics_frame
	var expected := b if b.get_instance_id() < front.get_instance_id() else front
	_check(shot.caught == expected and front.current_hp + b.current_hp == HP * 2 - 75, "진입 동시에는 그룹 순서와 무관하게 고정 순서 한 명")
	_reset()
	front.global_position = POST + X * 3.5
	shot = _cast()
	await _land(shot)
	front.global_position = POST - X * 12
	await physics_frame
	_check(shot.caught == front and front.current_hp == HP - 75, "한 틱 안에 인접 격자를 완전히 벗어나도 통과 검출")
	_reset()
	shot = _cast()
	await _land(shot)
	front.global_position = POST
	for role in [ROLE.BOSS, ROLE.SIEGE, ROLE.RANGED, ROLE.COMMANDER, ROLE.SUPPORT]:
		front.role = role
		await physics_frame
		_check(shot.phase == S.Phase.ARMED and front.current_hp == HP, "밟아도 제외 " + str(ROLE.keys()[role]))
	front.role = ROLE.CHARGER
	front.set_meta("tier", "elite")
	await physics_frame
	_check(shot.phase == S.Phase.ARMED, "정예 미발동")
	front.set_meta("tier", "common")
	front.on_wall = true
	await physics_frame
	_check(shot.phase == S.Phase.ARMED, "성벽 위 발동 금지")
	front.on_wall = false
	front._climber = WallClimber3D.new(front)
	front._climber.phase = WallClimber3D.Phase.CLIMB
	await physics_frame
	_check(shot.phase == S.Phase.ARMED, "등반 중 발동 금지")
	front._climber.free()
	front._climber = null
	front.global_position.y += 0.5
	await physics_frame
	_check(shot.phase == S.Phase.ARMED, "다른 높이의 적 미발동")
	front.global_position.y -= 0.5
	front.alive = false
	await physics_frame
	_check(shot.phase == S.Phase.ARMED, "이미 사망한 적 미발동")
	var occupant := _foe(POST + X * 0.6, Vector3.ZERO)
	occupant.armor = 0.8
	await physics_frame
	_check(shot.caught == occupant and occupant.current_hp == HP - 60, "이후 일반 적 한 명의 실제 방어 계산 유지")
	_reset()
	shot = _cast()
	await _land(shot)
	_box(stage, POST + X * 0.5 + Y, Vector3(0.15, 2, 4), CollisionLayers3D.WALL)
	await _ticks(2)
	front.global_position = POST + X * 0.9
	await physics_frame
	_check(shot.phase == S.Phase.ARMED and front.current_hp == HP, "줄과 적을 가르는 벽 너머 발동 금지")



## physics_frame 신호 시점에는 현재 틱의 delta가 확정되어 있다. 다음 틱부터 온전한 2배속을 센다.
func _twice() -> void:
	clock.set_time_scale(0.0)
	await process_frame
	clock.set_time_scale(2.0)
	await physics_frame


func _clock_and_cleanup() -> void:
	_reset()
	hero.set_focus_target(front)
	hero.set_physics_process(true)
	await _ticks(5)
	var pending := hero._snare_aim
	_check(pending != null, "배속 시험 전 조준 상태")
	if pending != null:
		var left := hero._snare_aim.left
		clock.set_time_scale(0.0)
		await _ticks(19)
		_check(hero._snare_aim.left == left and hero._skill_cds.is_empty(), "전술 정지 중 조준과 대기 동결")
	await _twice()
	await physics_frame
	_check(hero._snare_aim == pending, "정지·재개 때 같은 조준을 이어 감")
	var shot := await _wait_for_shot()
	_check(shot != null and hero.release_at - hero.aim_at < 30, "조준 후 2배속 발사")
	if shot == null:
		clock.set_time_scale(1.0)
		return
	var age := shot.age
	var start := shot._art._shaft.global_position
	var cd: float = hero._skill_cds[ID]
	clock.set_time_scale(0.0)
	await _ticks(23)
	_check(shot.age == age and shot._art._shaft.global_position == start and hero._skill_cds[ID] == cd, "전술 정지 중 탄두·기술 대기 동결")
	await _twice()
	await _ticks(4)
	_check(shot.phase == S.Phase.FLYING and absf(shot.age - age - 8.0 / 60) < 0.001, "2배속 비행")
	await _land(shot)
	_check(shot.phase == S.Phase.ARMED, "2배속 착지")
	clock.set_time_scale(0.0)
	var goal := shot.global_position
	front.global_position = goal
	await _ticks(30)
	_check(shot.phase == S.Phase.ARMED and shot.age == 0.0 and front.current_hp == HP, "정지 중에는 범위 안에 있어도 피해 없음")
	await _twice()
	await physics_frame
	_check(front.current_hp == HP - 75 and front.is_eclipse_bound(), "재개 첫 틱 진입")
	await _ticks(4)
	clock.set_time_scale(0.0)
	age = shot.age
	var knot := shot._art._knot.global_transform
	await _ticks(40)
	_check(shot.age == age and shot._art._knot.global_transform == knot and front.is_eclipse_bound(), "정지 중 발목 줄과 이동 정지 동결")
	await _twice()
	await _ticks(13)
	_check(front.is_eclipse_bound(), "2배속 이동 정지 17틱 유지")
	await physics_frame
	_check(not front.is_eclipse_bound(), "2배속 이동 정지 18틱 해제")
	clock.set_time_scale(1.0)
	_reset()
	shot = _cast()
	await _land(shot)
	await _ticks(179)
	_check(shot.phase == S.Phase.ARMED and absf(shot.age - 179.0 / 60) < 0.001, "빈 덫 3초 직전 유효")
	await physics_frame
	_check(shot.phase == S.Phase.EXPIRED and cues == [0, 2], "3초 만료 시 줄이 느슨해지며 별도 소리")
	front.global_position = POST
	await _ticks(16)
	_check(not hero.has_node("PathSnare") and not is_instance_valid(shot) and front.current_hp == HP, "만료 후 미발동 및 깃·줄 제거")
	_reset()
	shot = _cast()
	await _land(shot)
	await _twice()
	await _ticks(89)
	_check(shot.phase == S.Phase.ARMED, "2배속 설치 89틱 유지")
	await physics_frame
	_check(shot.phase == S.Phase.EXPIRED, "2배속 설치 90틱 만료")
	clock.set_time_scale(1.0)
	_reset()
	shot = _cast()
	front.global_position = POST - X * 1.2
	await _land(shot)
	await _ticks(179)
	front.global_position = POST - X
	await physics_frame
	_check(shot.caught == front, "마지막 틱 중 경계를 먼저 넘으면 유효")
	_reset()
	shot = _cast()
	front.global_position = POST - X * 1.8
	await _land(shot)
	await _ticks(179)
	front.global_position = POST - X * 1.1
	await physics_frame
	_check(shot.phase == S.Phase.EXPIRED and front.current_hp == HP, "정확히 3초가 된 뒤의 진입 제외")
	_reset()
	hero.set_focus_target(front)
	hero.set_physics_process(true)
	shot = await _wait_for_shot()
	if shot != null:
		# 같은 사격 주기로 4초의 평타와 8초의 재설치를 실제 전술 시간으로 확인한다.
		var first_release := hero.release_at
		await _ticks(247)
		_check(not hero.has_node("PathSnare") and hero.turns == 2 and hero._skill_cds[ID] > 3.0, "덫 만료 뒤 대기 중 다음 차례는 평타")
		await _ticks(220)
		_check(not hero.has_node("PathSnare") and hero._skill_cds[ID] > 0.0, "8초 전까지 재설치 없음")
		var again := await _wait_for_shot()
		_check(again != null and hero.release_at - first_release >= 480 and hero.turns == 3, "8초 대기 뒤 재조준 및 발사")
		if again != null:
			await _land(again)
			_check(again.phase == S.Phase.ARMED and front.current_hp == HP - 100, "두 번째 설치 성공과 중간 평타 피해 분리")
	for step in [S.Phase.FLYING, S.Phase.ARMED, S.Phase.BOUND]:
		_reset()
		shot = _cast()
		if step != S.Phase.FLYING:
			await _land(shot)
		if step == S.Phase.BOUND:
			front.global_position = POST
			await physics_frame
		_check(shot.phase == step, "시전자 제거 전 단계 확인 " + str(step))
		hero.alive = false
		await _ticks(2)
		_check(not is_instance_valid(shot) and not front.is_eclipse_bound(), "시전자 사망 시 남은 판정과 이동 정지 해제 " + str(step))
	_reset()
	shot = _cast()
	front.global_position = POST
	await _land(shot)
	front.set_eclipse_rate(12345, 0.7)
	hero.queue_free()
	await _ticks(2)
	_check(is_equal_approx(front._eclipse_rate, 0.7) and front._eclipse_rates.size() == 1, "궁수 제거 시 다른 출처의 감속은 보존")
	_reset()
	shot = _cast()
	front.global_position = POST
	await _land(shot)
	front.free()
	await _ticks(40)
	_check(not is_instance_valid(shot), "묶인 대상 소실 후 정리")
	_reset()
	shot = _cast()
	front.global_position = POST
	await _land(shot)
	clock.set_time_scale(0.0)
	hero.free()
	_check(not front.is_eclipse_bound() and not is_instance_valid(shot), "전술 정지 상태에서도 노드 소실 즉시 해제")
	clock.set_time_scale(1.0)
	_reset()
	shot = _cast()
	await _land(shot)
	var fx := shot._art._loop
	stage.free()
	await _ticks(3)
	_check(not is_instance_valid(shot) and not is_instance_valid(fx), "장면 제거 후 판정과 표시 잔존 없음")



func _melee_and_overlap() -> void:
	_reset()
	var shot := _cast()
	front.global_position = POST - X * 0.6
	await _land(shot)
	var stop := front.global_position
	var goal := front._final_target
	var route := front._waypoints.duplicate()
	hero.global_position = stop + X * 2.9
	front.state = EnemyActor3D.EnemyState.ATTACK
	front._target = hero
	front._aggro = true
	front._attack_cd = 0.0
	front.set_physics_process(true)
	await _ticks(4)
	_check(front.is_eclipse_bound() and hero.current_hp == HP - front.attack_damage, "이동만 정지하고 사거리 내 적 공격 허용")
	var after := hero.current_hp
	hero.global_position = stop + X * 8
	await _ticks(26)
	_check(front.is_eclipse_bound() and front.global_position.is_equal_approx(stop) and hero.current_hp == after, "사거리 밖은 이동 정지 동안 추격과 피격 없음")
	_check(front._target == hero and front._final_target == goal and front._waypoints == route, "원래 공격 대상과 경유지·방어 목표 유지")
	await _ticks(20)
	_check(not front.is_eclipse_bound() and front.global_position.x > stop.x + 0.4 and front._target == hero, "정지 직후 사거리 밖 추격 복귀")
	await _ticks(89)
	_check(hero.current_hp < after, "다시 사거리 안에서 정상 공격")
	_reset()
	var ally := _archer(HERE + Z * 4)
	shot = _cast()
	_check(S.launch(ally, POST, DEF, 100), "다른 궁수는 독립 설치 가능")
	var another := ally.get_node("PathSnare") as S
	await _land(another)
	front.global_position = POST
	await physics_frame
	_check(shot.caught == front and another.caught == front and front._eclipse_rates.size() == 2, "두 궁수의 이동 정지는 별개 출처로 관리")
	hero.free()
	_check(front.is_eclipse_bound() and front._eclipse_rates.size() == 1, "한 궁수 제거로 다른 덫의 제약 해제 금지")
	await _ticks(36)
	_check(not front.is_eclipse_bound() and front._eclipse_rates.is_empty(), "마지막 덫 종료 뒤 원상복구")
	_reset()
	front.current_hp = 40
	front.global_position = POST
	shot = _cast()
	await _land(shot)
	await _ticks(17)
	_check(not is_instance_valid(front) and not is_instance_valid(shot) and cues == [0, 1], "첫 진입 처치 시 마지막 발목 파열 후 정리")
