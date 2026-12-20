extends SceneTree

## godot --headless --path . --fixed-fps 60 -s res://tests/shadow_decoy_3d_test.gd
const MERC := preload("res://scenes/mercenary_3d.tscn")
const ENEMY := preload("res://scenes/enemy_3d.tscn")
const GATE := preload("res://scenes/gate_3d.tscn")
const E := preload("res://scripts/element_skills_3d.gd")
const ID := "dagger_legend_decoy"
const C := MercenaryData.MercClass
const R := MonsterRoles3D.Role
var checks := 0
var failures := 0
var field: Node3D
var battle: Node3D
var caster: MercenaryActor3D
var ally: MercenaryActor3D
var a: EnemyActor3D
var b: EnemyActor3D
var nav: NavigationManager3D
var cds := {}


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
	print(("PASS " if ok else "FAIL ") + description)


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _box(parent: Node3D, layer: int, pos: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.position = pos
	var shape := BoxShape3D.new()
	shape.size = size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)
	parent.add_child(body)
	return body


func _ally(job: int, pos: Vector3, look: String) -> MercenaryActor3D:
	var m := MERC.instantiate() as MercenaryActor3D
	m.merc_data = MercenaryData.new("decoy_%d" % m.get_instance_id(), look, job)
	m.merc_data.max_hp = 1000
	MercSprite3D.assign_look(m.merc_data.id, look)
	m.position = pos
	battle.add_child(m)
	m.set_physics_process(false)
	return m


func _enemy(role: int, pos: Vector3) -> EnemyActor3D:
	var e := ENEMY.instantiate() as EnemyActor3D
	e.position = pos
	MonsterRoles3D.apply(e, role)
	e.move_speed = 6.0
	e.set_meta(&"tier", "common")
	battle.add_child(e)
	e.set_route([Vector3(0, 0, -15)], Vector3(0, 0, -26))
	e.set_core_target(field)
	return e


func _setup(job := C.ARCHER) -> void:
	if is_instance_valid(battle):
		battle.free()
	battle = Node3D.new()
	field.add_child(battle)
	cds.clear()
	caster = _ally(C.ROGUE, Vector3(-5, 0, -2.8), "dagger_shadow_scout")
	ally = _ally(job, Vector3.ZERO, "crossbow_ranger")
	a = _enemy(R.CHARGER, Vector3(0, 0, 7.6))
	b = _enemy(R.ASSASSIN, Vector3(2.4, 0, 9))
	await _ticks(10)
	_check(a.decoy_pursuit_target() == ally and b.decoy_pursuit_target() == ally, "본편 돌격병과 암살자가 후열을 선택하고 이동")


func _cast() -> bool:
	var slot := {"id": ID, "def": E.SKILLS[ID]}
	return E._try_cast_slots([slot], caster.merc_data, cds, caster.global_position, 50, 3.0, battle, caster, a) == "그림자 미끼"


func _run() -> void:
	field = Node3D.new()
	root.add_child(field)
	current_scene = field
	_box(field, CollisionLayers3D.GROUND, Vector3(0, -0.5, 0), Vector3(90, 1, 90))
	nav = NavigationManager3D.new()
	nav.set_parse_root(field)
	field.add_child(nav)
	for i in 120:
		await physics_frame
		if NavigationServer3D.map_get_iteration_id(nav.get_navigation_map()) > 0 and nav.is_target_reachable(Vector3.ZERO, Vector3(12, 0, 0)):
			break
	_check(nav.is_target_reachable(Vector3.ZERO, Vector3(12, 0, 0)), "실제 길찾기 지면")
	await _setup()
	_check(E.slots_for(caster.merc_data).map(func(s): return s.id) == ["sword_mastery", "dagger_twin", "dagger_slow", "arms_focus", "dagger_interrupt"], "기존 루카 다섯 칸 유지")
	_check(_cast(), "미배정 시안의 실제 발동")
	if not is_instance_valid(a._shadow_decoy):
		print("FAILED_SETUP ", a.state, " ", a.velocity, " ", a._target, " ", b.state, " ", b.velocity, " ", b._target)
		quit(1)
		return
	var decoy := a._shadow_decoy
	var initial := [a.global_position, b.global_position]
	var waypoint := a._waypoints.duplicate()
	_check(decoy == b._shadow_decoy and not _cast() and is_equal_approx(cds[ID], 18.0), "한 시전과 재사용 대기시간")
	_check(not decoy.has_method("take_damage") and decoy.find_children("*", "CollisionObject3D", true, false).is_empty() and get_nodes_in_group("mercenaries_3d").size() == 2, "분신에는 충돌·전투 그룹·피격 기능 없음")
	_check(decoy.global_position.length() > initial[0].length() and decoy.global_position.length() > initial[1].length(), "두 적과 후열 사이 거리가 벌어지는 측면")
	await _ticks(30)
	_check(a._nav_dest == decoy.global_position and b._nav_dest == decoy.global_position and absf(a.position.x) > 1.5 and absf(b.position.x - 2.4) > 1.5, "두 적 모두 실제 경로 변경")
	_check(a._target == ally and b._target == ally and a._core_target == field and a._waypoints == waypoint, "공격·방어 목표 및 경유지 보존")
	_check(a.current_hp == a.max_hp and b.current_hp == b.max_hp and ally.current_hp == 1000, "피해 없음")
	var before := a.global_position
	var lock_before := a._shadow_lock.time_left
	paused = true
	await _ticks(45)
	_check(a.global_position == before and a._shadow_lock.time_left == lock_before and is_instance_valid(decoy), "정지 중 경로와 재유인 제한 정지")
	paused = false
	Engine.time_scale = 2.0
	await _ticks(20)
	_check(a._shadow_decoy == decoy, "2배속 1.2초 직전 지속")
	await _ticks(2)
	Engine.time_scale = 1.0
	_check(a._shadow_decoy == null and b._shadow_decoy == null and not is_instance_valid(decoy), "2배속 1.2초 종료")
	await _ticks(5)
	_check(a._target == ally and b._target == ally and a._nav_dest == ally.position and b._nav_dest == ally.position, "두 적이 원래 표적 추격 재개")
	_check(get_nodes_in_group("skill_vfx_3d").is_empty(), "잔상 정리")
	await _ticks(132)
	_check(ally.current_hp < 1000, "유인 후 실제 근접 공격 재개")
	_check(a.decoy_pursuit_target() == null and b.decoy_pursuit_target() == null, "타격 중인 적 제외")
	await _eligibility()
	await _unaffected_ai()
	await _geography()
	await _lifecycle()
	field.free()
	await process_frame
	print("SHADOW_DECOY checks=%d failures=%d" % [checks, failures])
	quit(0 if failures == 0 else 1)


func _eligibility() -> void:
	await _setup(C.MAGE)
	var role_before := b.role
	for excluded in [R.BOSS, R.COMMANDER, R.SIEGE, R.RANGED, R.SUPPORT, -1]:
		b.role = excluded
		_check(not _cast() and cds.is_empty() and b._target == ally and a._shadow_decoy == null, "역할 %d 제외·한 명일 때 미소모" % excluded)
	b.role = role_before
	for tier in ["boss", "elite"]:
		b.set_meta("tier", tier)
		_check(not _cast() and cds.is_empty(), tier + " 등급 제외")
	b.set_meta("tier", "common")
	b.attack_range += 1.0
	_check(not _cast(), "사거리 증가형 원거리 제외")
	b.attack_range = EnemyActor3D.ATTACK_RANGE
	b.on_wall = true
	_check(not _cast(), "성벽 위 제외")
	b.on_wall = false
	b.position.y = 9.0
	_check(not _cast(), "성벽 높이의 적 제외")
	b.position.y = 0.0
	b._climber = WallClimber3D.new(b)
	b._climber.phase = WallClimber3D.Phase.CLIMB
	_check(not _cast(), "등반 중 제외")
	b._climber.free()
	b._climber = null
	b._attack_cd = 0.35
	_check(not _cast(), "타격 직후 제외")
	b._attack_cd = 0.0
	var velocity := b.velocity
	b.velocity = Vector3.ZERO
	_check(not _cast(), "멈춘 적 제외")
	b.velocity = -velocity
	_check(not _cast(), "후열에서 멀어지는 적 제외")
	b.velocity = velocity
	var point := b.position
	b.position = Vector3(0, 0, 2.4)
	_check(not _cast(), "타격 사거리 안 제외")
	b.position = point
	b.set_meta("stun_until", Time.get_ticks_msec() + 9999)
	_check(not _cast(), "경직 중 제외")
	b.remove_meta("stun_until")
	ally.merc_data.merc_class = C.WARRIOR
	_check(not _cast(), "전열 추격 제외")
	ally.merc_data.merc_class = C.MAGE
	ally.alive = false
	_check(not _cast(), "후열 사망 시 미발동")
	ally.alive = true
	caster.merc_data.merc_class = C.ARCHER
	_check(not _cast(), "도적 전용")
	caster.merc_data.merc_class = C.ROGUE
	var start := caster.position
	caster.position = Vector3(-12, 0, -2)
	_check(not _cast() and cds.is_empty(), "16 바깥 대상 제외")
	caster.position = start
	_check(_cast(), "마법사 추격 유효")
	await _setup(C.HEALER)
	var third := _enemy(R.ASSASSIN, Vector3(0, 0, 11.5))
	await _ticks(9)
	_check(third.decoy_pursuit_target() == ally and _cast(), "치료사를 쫓는 세 적")
	_check(a._shadow_decoy != null and b._shadow_decoy != null and third._shadow_decoy == null, "접촉이 임박한 두 명만 유인")
	await _ticks(5)
	_check(third._target == ally and third._nav_dest == ally.position and third.velocity.z < 0.0, "세 번째 적은 원래 행동 유지")


func _unaffected_ai() -> void:
	await _setup()
	var elite := _enemy(R.ASSASSIN, Vector3(1, 0, 8.6))
	elite.set_meta("tier", "elite")
	var archer := _enemy(R.RANGED, Vector3(9, 0, 1))
	var siege := _enemy(R.SIEGE, Vector3(7, 0, 4))
	var boss := _enemy(R.BOSS, Vector3(2, 0, 0))
	boss.set_meta("tier", "boss")
	await _ticks(9)
	_check(_cast(), "제외 대상과 함께 있어도 일반 추격자 둘에게 발동")
	var elite_start := elite.global_position
	var siege_start := siege.global_position
	await _ticks(24)
	_check([elite, archer, siege, boss].all(func(e): return e._shadow_decoy == null and e._shadow_lock == null), "제외 대상에 유인과 재유인 제한 없음")
	_check(elite._target == ally and elite.global_position.z < elite_start.z, "정예 암살자는 후열 추격 유지")
	_check(archer._attack_cd > 0.0 and boss._attack_cd > 0.0 and ally.current_hp < 1000, "원거리와 교전 중인 보스는 원래 공격 유지")
	_check(siege.state == EnemyActor3D.EnemyState.MOVE and siege.position.z < siege_start.z, "공성병은 거점 행군 유지")


func _geography() -> void:
	await _setup()
	# 길찾기 재생성 전에 닫혀 있는 실제 성문과 반대편 성벽으로 양쪽을 가린다.
	var gate := GATE.instantiate() as Gate3D
	gate.setup("east")
	gate.position = Vector3(5.3, 0, 7.8)
	battle.add_child(gate)
	var wall := _box(battle, CollisionLayers3D.WALL, Vector3(-4.4, 1, 7.8), Vector3(1, 2, 8))
	await _ticks(3)
	_check(gate.is_closed() and not _cast() and cds.is_empty(), "닫힌 문과 성벽 뒤는 우회 길이 있어도 발동하지 않음")
	wall.free()
	await _ticks(1)
	_check(_cast() and a._shadow_decoy.global_position.x < 0.0, "성문 반대쪽 측면만 선택")
	await _setup()
	_box(battle, CollisionLayers3D.WALL, Vector3(-4.4, 1, 7.8), Vector3(1, 2, 8))
	var obstacle := _box(battle, CollisionLayers3D.WORKER, Vector3(7.5, 1, 8), Vector3(2, 2, 4))
	await _ticks(2)
	_check(not _cast() and cds.is_empty(), "한쪽이 막히고 다른 쪽도 점유되면 미발동")
	obstacle.free()
	await _ticks(1)
	_check(_cast() and a._shadow_decoy.global_position.x > 0.0, "비어 있는 반대 측면을 선택")
	await _setup()
	_box(battle, CollisionLayers3D.WALL, Vector3(0, 1, -1.35), Vector3(30, 2, 0.3))
	await _ticks(2)
	_check(not _cast() and cds.is_empty(), "시전자만 성벽 건너편에 있어도 미발동")
	await _setup()
	nav.remove_from_group(NavigationPolicy3D.SERVICE_GROUP)
	_check(not _cast() and cds.is_empty(), "경로 확인 불가 시 미발동")
	nav.add_to_group(NavigationPolicy3D.SERVICE_GROUP)
	_check(_cast(), "통행 확인 후 동일한 시전 재시도")


func _lifecycle() -> void:
	await _setup()
	_check(_cast(), "중복 시험 첫 발동")
	var decoy := a._shadow_decoy
	var second := _ally(C.ROGUE, Vector3(-4, 0, -3), "dagger_shadow_scout")
	_check(E.cast(E.SKILLS[ID], second.position, 1, 16, battle, second) == 0 and a._shadow_decoy == decoy, "다른 시전자의 중복 유인 거절")
	decoy.free()
	_check(a._shadow_decoy == null and b._shadow_decoy == null, "분신 제거 즉시 해제")
	a.set_physics_process(false)
	b.set_physics_process(false)
	await _ticks(297)
	_check(a._shadow_lock.time_left > 0 and E.cast(E.SKILLS[ID], second.position, 1, 16, battle, second) == 0, "같은 적 5초 이내 재유인 방지")
	a.set_physics_process(true)
	b.set_physics_process(true)
	await _ticks(6)
	_check(E.cast(E.SKILLS[ID], second.position, 1, 16, battle, second) == 2, "5초 경과 후 다른 시전자 허용")
	second.die()
	await _ticks(3)
	_check(a._shadow_decoy == null and b._shadow_decoy == null and a._target == ally, "시전자 사망 시 추격 복귀")
	await _setup()
	_check(_cast(), "후열 소실 시험 발동")
	ally.free()
	await _ticks(6)
	_check(a._shadow_decoy == null and b._shadow_decoy == null, "원래 후열 제거 시 해제")
	await _setup()
	_check(_cast(), "추격자 소실 시험 발동")
	b.free()
	await _ticks(3)
	_check(is_instance_valid(a._shadow_decoy) and a._shadow_decoy._pursuers.size() == 1, "한 적 소실 시 다른 적만 유지")
	a._shadow_decoy.get_node("ShadowEcho").free()
	await _ticks(3)
	_check(a._shadow_decoy == null and a._target == ally, "허상 외형만 제거해도 유인 종료")
	await _setup()
	_check(_cast(), "도적 제거 시험 발동")
	caster.free()
	await _ticks(3)
	_check(a._shadow_decoy == null and b._shadow_decoy == null, "사망 처리 없는 시전자 제거도 해제")
	await _setup()
	_check(_cast(), "장면 제거 시험 발동")
	decoy = a._shadow_decoy
	battle.free()
	await _ticks(2)
	_check(not is_instance_valid(decoy) and get_nodes_in_group("skill_vfx_3d").is_empty(), "장면 종료와 함께 분신과 잔광 모두 정리")
