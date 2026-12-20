extends SceneTree

const E := preload("res://scripts/element_skills_3d.gd")
const S := preload("res://scripts/eclipse_suture_3d.gd")
const ROUTES := preload("res://scripts/eclipse_approach_3d.gd")
const FX := preload("res://scripts/vfx/skill_eclipse_suture.gd")
const MERC := preload("res://scenes/mercenary_3d.tscn")
const FOE := preload("res://scenes/enemy_3d.tscn")
const GATE := preload("res://scenes/gate_3d.tscn")
const ID := "s_eclipse_suture"
const DEF := E.SKILLS.s_eclipse_suture
const CLASS := MercenaryData.MercClass
const ROLE := MonsterRoles3D.Role
const HERE := Vector3(24, 0, 18)
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
const HP := 1200
const REACH := 17.0


class Trial extends MercenaryActor3D:
	var kit := ID
	var steps := 0
	var released := false
	var windup := false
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
		if _model3d != null and _model3d.time_to_release() > 0.0:
			windup = true
		if ready and _attack_cd > 0.0:
			turns += 1
			released = _model3d != null and _model3d.released_now()


var clock
var world: Node3D
var stage: Node3D
var hero: Trial
var foes: Array[EnemyActor3D] = []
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
	await _ticks(3)
	await _geometry()
	await _filters()
	await _auto()
	await _marks()
	await _windows()
	await _doors()
	await _clock_and_cleanup()
	await _movement()
	clock.set_time_scale(1.0)
	world.free()
	root.get_node("AudioManager").stop_one_shots()
	await _ticks(10)
	await create_timer(0.1, true, false, true).timeout
	print("ECLIPSE_SUTURE checks=%d failures=%d" % [checks, failures])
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


func _mage(at: Vector3) -> Trial:
	seq += 1
	var data := MercenaryData.new("es_%d" % seq, "봉합 시험", CLASS.MAGE)
	data.level = 10
	data.max_hp = HP
	data.attack_damage = 100
	data.attack_interval = 4.0
	data.set_meta("grade", "legendary")
	MercSprite3D.assign_look(data.id, "eclipse_trial")
	var a := MERC.instantiate()
	a.set_script(Trial)
	a.merc_data = data
	a.model_look = "moon_selene"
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
	e.move_speed = 7.0
	stage.add_child(e)
	e.set_route([HERE], HERE + Z * 48.0)
	e.velocity = motion
	e.set_physics_process(false)
	EnemyGrid3D.invalidate()
	return e


func _place(angle := 90.0, d := 10.0) -> void:
	for side in 2:
		var outward := X.rotated(Y, deg_to_rad(angle * side))
		for j in 2:
			var e := foes[side * 2 + j]
			e.global_position = HERE + outward * d + outward.cross(Y) * (j * 2 - 1) * 1.3
			e.velocity = -outward * 7.0
	EnemyGrid3D.invalidate()


func _reset(angle := 90.0) -> void:
	if is_instance_valid(stage):
		stage.free()
	stage = Node3D.new()
	world.add_child(stage)
	foes.clear()
	cues.clear()
	hero = _mage(HERE + Z * 4.5)
	for j in 4:
		foes.append(_foe(HERE, Vector3.ZERO))
	_place(angle)
	hero._target = foes[0]


func _plan() -> Dictionary:
	return ROUTES.plan(hero, REACH, DEF)


func _cast(a: Trial = null) -> S:
	if a == null:
		a = hero
	var res := E._try_cast_slots(a._ground_skill_slots(), a.merc_data, a._skill_cds, a.global_position, 100, REACH, stage, a)
	_check(res == DEF.name and a._skill_cds.get(ID) == 24.0, "예고와 동시에 재사용 시작")
	return a.get_node_or_null("EclipseSuture") as S


func _put(index: int, p: Vector3) -> void:
	foes[index].global_position = p
	EnemyGrid3D.invalidate()


func _step_in(f: S) -> void:
	_put(0, f.entries[0])
	_put(2, f.entries[1])


func _meet(f: S) -> void:
	_put(0, f.center + X * 1.5)
	_put(2, f.center - X * 1.5)


func _gate(at: Vector3) -> Gate3D:
	var g := GATE.instantiate() as Gate3D
	g.setup("west")
	g.position = at
	stage.add_child(g)
	return g


func _geometry() -> void:
	_reset()
	await _ticks(2)
	_check(DEF.candidate and DEF.tier == "unique", "미배정 레전더리 고유 후보")
	for table in E.CLASS_LOADOUTS.values():
		for key in table:
			_check(not ID in table[key], "기존 고정 기술 유지 " + str(key))
	for kit in E.LOOK_SKILLS.values():
		_check(not kit.values().has(ID), "기존 고유 기술 유지")
	_check(ID not in E.pool("void", "unique"), "기본 뽑기에서 제외")
	var plan := _plan()
	_check(not plan.is_empty() and plan.center.is_equal_approx(HERE), "90도 교차점")
	_check(is_equal_approx(plan.angle, 90.0) and plan.entries.size() == 2, "서로 다른 두 입구")
	_check(plan.entries[0].distance_to(plan.entries[1]) > 2.0 * DEF.entry_radius, "입구 반경 중첩 없음")
	_check(plan.entries[0].x < (foes[0].global_position + foes[0].velocity * DEF.warning).x, "예고 종료 예상점 앞에 설치")
	_check(plan.eta > 0.0 and plan.eta < DEF.duration, "남은 시간에 합류 가능")
	for foe in foes:
		foe.remove_from_group("enemies_3d")
	for j in range(3, -1, -1):
		foes[j].add_to_group("enemies_3d")
	EnemyGrid3D.invalidate()
	_check(_plan() == plan, "격자 등록 순서 독립")
	for angle in [45.0, 90.0, 135.0, 178.0, 180.0]:
		_place(angle)
		var p := _plan()
		_check(not p.is_empty() and p.entries[0].distance_to(p.entries[1]) > 4.4, "%s도 합류 / 입구 분리" % angle)
	for angle in [44.99, 30.0, 0.0]:
		_place(angle)
		_check(_plan().is_empty(), "%s도 미달" % angle)
	_place()
	_check(ROUTES.plan(hero, 8.0, DEF).is_empty(), "사거리 밖")
	for e in foes:
		e.velocity *= -1.0
	_check(_plan().is_empty(), "멀어지는 무리")
	_place()
	for e in foes:
		e.velocity *= 0.1
	_check(_plan().is_empty(), "시간 안에 합류할 수 없는 속도")
	_place()
	for i in [0, 1]:
		foes[i].velocity *= 3.0
	_check(_plan().is_empty(), "합류 반경 체류 시간이 엇갈림")
	_place()
	for i in [2, 3]:
		foes[i].velocity = Vector3.ZERO
	_check(_plan().is_empty(), "한 방향 접근뿐")
	_place()
	_put(1, HERE + X * 10 + Z * 6.0)
	_check(_plan().is_empty(), "함께 지나갈 수 없는 간격")
	_place()
	hero.global_position += Y * 0.5
	_check(_plan().is_empty(), "시전자와 적의 층 분리")


func _filters() -> void:
	_reset()
	await _ticks(1)
	var e := foes[1]
	for role in [ROLE.CHARGER, ROLE.ASSASSIN, ROLE.BERSERKER, ROLE.GUARD, ROLE.DISRUPTOR]:
		e.role = role
		_check(not _plan().is_empty(), "허용 일반 근접 " + str(ROLE.keys()[role]))
	for role in [ROLE.BOSS, ROLE.COMMANDER, ROLE.SIEGE, ROLE.RANGED, ROLE.SUPPORT]:
		e.role = role
		_check(_plan().is_empty(), "제외 역할 " + str(ROLE.keys()[role]))
	e.role = ROLE.CHARGER
	for tier in ["elite", "boss"]:
		e.set_meta("tier", tier)
		_check(_plan().is_empty(), "역할이 돌격병이더라도 " + tier + " 제외")
	e.set_meta("tier", "common")
	e.add_to_group("ghosts_3d")
	_check(_plan().is_empty(), "망령 제외")
	e.remove_from_group("ghosts_3d")
	e.on_wall = true
	_check(_plan().is_empty(), "성벽 위 제외")
	e.on_wall = false
	e._climber = WallClimber3D.new(e)
	for phase in [WallClimber3D.Phase.CLIMB, WallClimber3D.Phase.TOP]:
		e._climber.phase = phase
		_check(_plan().is_empty(), "등반 및 성벽 이동 제외")
	e._climber.free()
	e._climber = null
	e.state = EnemyActor3D.EnemyState.HOLD
	_check(_plan().is_empty(), "멈춘 적에게 남은 속도 무시")
	e.state = EnemyActor3D.EnemyState.MOVE
	e.global_position.y += 0.25
	_check(_plan().is_empty(), "다른 높이 제외")
	e.global_position.y -= 0.25
	e.attack_range = 10.0
	_check(_plan().is_empty(), "원거리 사거리 제외")
	e.attack_range = EnemyActor3D.ATTACK_RANGE
	e._emerge_left = 0.25
	_check(_plan().is_empty(), "포탈에서 나오는 중 제외")
	e._emerge_left = 0.0
	E.stun(e, 20.0)
	_check(_plan().is_empty(), "경직 중 남은 속도 무시")
	e.remove_meta("stun_until")
	hero.on_wall = true
	_check(S.cast(DEF, hero, REACH, 100) == 0, "성벽 시전자 제외")
	hero.on_wall = false
	hero.merc_data.merc_class = CLASS.ARCHER
	_check(S.cast(DEF, hero, REACH, 100) == 0, "마법사 외 발동 금지")
	hero.merc_data.merc_class = CLASS.MAGE
	_check(not _plan().is_empty(), "원상 복귀 후 적격")
	e.queue_free()
	_check(_plan().is_empty(), "예약 삭제 대상 제외")
	await _ticks(2)
	_check(_plan().is_empty(), "세 명은 한 쌍 부족")


func _turn() -> void:
	hero._attack_cd = 0.55
	hero.order_hold()
	hero.set_physics_process(true)
	for i in 100:
		await physics_frame
		if hero.turns > 0:
			break
	hero.set_physics_process(false)
	_check(hero.steps > 1 and hero.turns == 1, "본편 자동 공격 한 차례")
	_check(hero.windup and hero.released, "마법사 3D 준비와 지팡이 발사 표식")


func _auto() -> void:
	_reset()
	await _turn()
	var f := hero.get_node_or_null("EclipseSuture") as S
	_check(is_instance_valid(f) and hero.last_skill == DEF.name, "임시 슬롯 월식 봉합 자동 발동")
	_check(hero._skill_cds.get(ID) == 24.0 and f.elapsed == 0.0, "예고 시작 틱에 24초")
	_check(not E.unlocked(hero.merc_data).any(func(s): return s.id == ID), "기본 마법사 슬롯 유지")
	_check(E._try_cast_slots(hero._ground_skill_slots(), hero.merc_data, hero._skill_cds, hero.global_position, 100, REACH, stage, hero) == "", "동일 시전자 대기 중 재시전 없음")
	_check(cues == [0], "지면 예고음 한 번")
	_step_in(f)
	await _ticks(21)
	_meet(f)
	await _ticks(11)
	_check(f.impact_at > 0.0 and foes[0].current_hp == HP - 165, "본편 공격 피해 배율")
	_reset()
	foes[3].velocity = Vector3.ZERO
	await _turn()
	_check(not hero.has_node("EclipseSuture") and not hero._skill_cds.has(ID), "불충분할 때 월식 미사용")
	await _ticks(58)
	_check(foes.any(func(e): return e.current_hp == HP - 100), "다른 기술이 없으면 평타로 공격")
	_reset()
	hero.kit = "f_lance," + ID
	foes[0].velocity = Vector3.ZERO
	await _turn()
	_check(hero.last_skill == E.SKILLS.f_lance.name and hero._skill_cds.has("f_lance") and not hero._skill_cds.has(ID), "다음 유효 기술로 이월")
	_reset()
	hero._attack_cd = 0.54
	hero.order_hold()
	hero.set_physics_process(true)
	await _ticks(22)
	_check(hero.windup and not hero.has_node("EclipseSuture"), "준비 중에는 예고와 대기 없음")
	foes[1].queue_free()
	await _ticks(31)
	_check(hero.turns == 1 and not hero._skill_cds.has(ID), "공격 표식에서 무리가 줄었으면 취소")


func _marks() -> void:
	_reset()
	var f := _cast()
	var at := f.center
	var gates := f.entries.duplicate()
	hero.global_position += X * 4.0
	_put(0, gates[0])
	await _ticks(21)
	_check(f.elapsed < 0.35 and f.marked.is_empty() and foes[0]._eclipse_rate == 1.0, "예고 동안은 감속하지 않음")
	_check(f.global_position.is_equal_approx(at) and f.entries == gates and f._art._knot.global_position.slide(Y).is_equal_approx(at), "시전자가 이동해도 지면에 고정")
	_check(f._art._arcs.size() == 2 and f._art._arcs[0].mesh == FX._disk and f._art._knot.mesh == FX._star, "두 입구와 교차점의 모양 분리")
	await _ticks(1)
	_check(f.connected == 1 and f.marked.size() == 1 and is_equal_approx(f.elapsed, 0.35), "예고 종료에 밟고 있던 한 명 기록")
	_check(foes[0].velocity.is_equal_approx(-X * 4.9) and foes[0].move_speed == 7.0, "원래 속도를 보존하며 30% 감속")
	_check(cues == [0, 1] and f._art._accepted[1] < 0.0 and f._art._pins[0].visible and not f._art._pins[1].visible, "먼저 도착한 쪽만 점등")
	_put(0, gates[1])
	await _ticks(10)
	_check(f.connected == 1 and f.marked.values() == [1] and cues == [0, 1], "동일 적이 반대편도 밟아도 중복 집계 금지")
	_put(0, at)
	await _ticks(10)
	_check(foes[0]._eclipse_rate == 0.7 and f.closing_at < 0.0, "0.35초 직전까지 첫 감속 / 합류 대기")
	await _ticks(1)
	_check(foes[0]._eclipse_rate == 1.0 and foes[0].velocity.is_equal_approx(-X * 7.0), "입구를 바꿔도 최초 진입 후 0.35초에 해제")
	_put(0, gates[0])
	_put(1, gates[0])
	_put(2, gates[1])
	_put(3, gates[1])
	var extra := _foe(at, Vector3.ZERO)
	await _ticks(2)
	_check(f.connected == 3 and f.marked.size() == 4 and not f.marked.has(extra.get_instance_id()), "각 입구 두 명과 입구를 거치지 않은 중앙 적")
	_check(cues == [0, 1, 2] and foes[0]._eclipse_rate == 1.0, "입구별 신호는 한 번 / 재방문 감속 없음")
	_check(f.closing_at < 0.0 and extra.current_hp == HP, "입구 두 곳만으로는 봉합 안 함")
	_meet(f)
	_put(1, at + Z * 3.0)
	_put(3, at - Z * 3.01)
	foes[1].armor = 0.6
	await _ticks(1)
	_check(f.closing_at > 0.0 and f.impact_at < 0.0, "두 쪽이 모이면 조이기 시작")
	await _ticks(9)
	_check(foes[0].current_hp == HP and foes[2].current_hp == HP, "0.15초는 아직 피해 이전")
	await _ticks(1)
	_check(is_equal_approx(f.impact_at - f.closing_at, 10.0 / 60.0), "0.16초 이후 첫 물리 틱")
	_check(foes[0].current_hp == HP - 165 and foes[2].current_hp == HP - 165, "두 방향의 유효 대상만 1.65배")
	_check(foes[1].current_hp == HP - 99 and foes[1].is_eclipse_bound(), "반경 경계 포함 / 기존 방어 계산")
	_check(not foes[3].is_eclipse_bound() and foes[3].current_hp == HP and extra.current_hp == HP, "3.01 및 무표식 제외")
	_check(cues == [0, 1, 2, 3] and f._art._cuffs.size() == 3 and f._art._cracks.visible and f._art._strike.visible, "실제 피해에만 충격음·균열·대상 문양")
	_check(not f._art._arcs[0].visible and not f._art._knot.visible, "두 예고면과 중심표 소거")
	_put(3, at)
	await _ticks(47)
	_check(foes[0].is_eclipse_bound() and not E.is_stunned(foes[0]) and not f._art._strike.visible, "짧은 섬광 뒤 이동만 멈춤")
	_check(foes[0].current_hp == HP - 165 and foes[3].current_hp == HP, "타격은 한 번 / 뒤늦은 합류 제외")
	await _ticks(2)
	_check(not is_instance_valid(f) and foes.all(func(e): return e._eclipse_rate == 1.0 and e._eclipse_rates.is_empty()), "0.8초 후 이동과 효과 해제")
	_check(get_nodes_in_group("skill_vfx_3d").is_empty(), "잔여 연출 없음")


func _windows() -> void:
	_reset()
	var f := _cast()
	_put(0, f.entries[0])
	await _ticks(25)
	_put(0, f.center)
	await _ticks(89)
	_check(not is_instance_valid(f) and cues == [0, 1] and foes[0].current_hp == HP, "한쪽만 진입하면 만료 시 사라짐")
	_reset()
	f = _cast()
	_step_in(f)
	await _ticks(22)
	_meet(f)
	await _ticks(8)
	_put(2, f.center + X * 3.1)
	await _ticks(4)
	_check(f.closing_at < 0.0 and f.impact_at < 0.0 and foes[0].current_hp == HP, "조이는 도중 한 무리가 이탈하면 타격 무효")
	_put(2, f.center)
	await _ticks(9)
	_check(f.impact_at < 0.0, "재합류 시 온전한 예고 시간 보장")
	await _ticks(3)
	_check(f.impact_at > 0.0, "기한 안 재합류 성공")
	_reset()
	f = _cast()
	_step_in(f)
	await _ticks(22)
	_meet(f)
	await _ticks(10)
	foes[2].queue_free()
	await _ticks(83)
	_check(not is_instance_valid(f) and foes[0].current_hp == HP and not 3 in cues, "직전 한쪽 대상 소실로 봉합 해제")
	_reset()
	f = _cast()
	_step_in(f)
	await _ticks(22)
	_meet(f)
	await _ticks(4)
	foes[2].on_wall = true
	await _ticks(89)
	_check(foes[2]._eclipse_rate == 1.0 and foes[0].current_hp == HP, "표시 대상이 성벽 위로 이동")
	_reset()
	f = _cast()
	await _ticks(110)
	_put(0, f.entries[0])
	await _ticks(1)
	_check(f.marked.size() == 1 and foes[0]._eclipse_rate == 0.7, "입구 닫기 직전의 첫 진입")
	_put(2, f.entries[1])
	await _ticks(1)
	_check(not f.visible and f.marked.size() == 1 and foes[2]._eclipse_rate == 1.0, "1.5초 끝에는 새 입장 차단")
	await _ticks(21)
	_check(not is_instance_valid(f) and foes[0]._eclipse_rate == 1.0, "마지막 감속 0.35초는 보장")
	_reset()
	f = _cast()
	_step_in(f)
	await _ticks(108)
	_meet(f)
	await _ticks(4)
	_check(f.closing_at > 0.0 and f.impact_at < 0.0, "입장 마감 전 시작한 조임은 유지")
	await _ticks(7)
	_check(foes[0].current_hp == HP - 165 and foes[2].current_hp == HP - 165, "마감 직전 합류도 0.16초 후 재확인")
	_reset()
	f = _cast()
	_step_in(f)
	await _ticks(22)
	_meet(f)
	await _ticks(5)
	foes[0].take_damage(HP + 1)
	await _ticks(13)
	_check(f.impact_at < 0.0 and foes[2].current_hp == HP and not foes[2].is_eclipse_bound(), "타격 직전 마지막 한 명 사망 시 남은 쪽 보호")


func _doors() -> void:
	_reset()
	var gate := _gate(HERE + X * 3.25)
	await _ticks(2)
	_check(_plan().is_empty(), "닫힌 성문 양편의 무리 제외")
	_check(E._try_cast_slots(hero._ground_skill_slots(), hero.merc_data, hero._skill_cds, hero.global_position, 100, REACH, stage, hero) == "" and not hero._skill_cds.has(ID), "닫힌 성문은 대기 미소모")
	gate.collision_layer = CollisionLayers3D.WALL
	await _ticks(2)
	_check(_plan().is_empty(), "성벽 충돌층으로 막힌 방향 제외")
	gate.collision_layer = CollisionLayers3D.GATE
	gate.set_open(true)
	await _ticks(2)
	_check(not _plan().is_empty(), "열린 성문 통과")
	var f := _cast()
	_step_in(f)
	await _ticks(11)
	gate.set_closed()
	await _ticks(13)
	_check(f.blocked == 1 and f.connected == 2 and not f._art._silk[0].visible and f._art._silk[1].visible, "예고 중 닫힌 입구 한쪽 표시 제거")
	_check(foes[0]._eclipse_rate == 1.0 and foes[2]._eclipse_rate == 0.7, "막힌 쪽은 감속 없음")
	_meet(f)
	await _ticks(92)
	_check(foes[0].current_hp == HP and cues == [0, 2] and not is_instance_valid(f), "닫힌 쪽을 합류로 인정하지 않음")
	_reset()
	gate = _gate(HERE + X * 3.25)
	gate.set_open(true)
	await _ticks(2)
	f = _cast()
	_step_in(f)
	await _ticks(22)
	_meet(f)
	await _ticks(8)
	_check(f.closing_at > 0.0 and f.connected == 3, "문이 열렸을 때 양쪽 인정")
	gate.set_closed()
	await _ticks(7)
	_check(f.blocked == 1 and f.closing_at < 0.0 and f.impact_at < 0.0, "조임 중 닫혀도 연결 무효")
	await _ticks(82)
	_check(foes[2].current_hp == HP and cues == [0, 1, 2] and not is_instance_valid(f), "연결 끊긴 상태로 만료")
	_reset()
	f = _cast()
	_put(1, f.entries[0])
	_put(3, f.entries[1])
	foes[1].role = ROLE.BOSS
	foes[3].set_meta("tier", "elite")
	await _ticks(24)
	_check(f.marked.is_empty(), "주문 후 들어오는 정예와 보스 제외")
	foes[1].role = ROLE.CHARGER
	foes[3].set_meta("tier", "common")
	await _ticks(2)
	_check(f.marked.size() == 2 and f.connected == 3, "시전 후 실제로 도착하는 일반 적 재조회")


func _clock_and_cleanup() -> void:
	_reset()
	var f := _cast()
	_step_in(f)
	await _ticks(13)
	var before := f.elapsed
	clock.set_time_scale(0.0)
	await _ticks(24)
	_check(f.elapsed == before and f._art._age == before and f.marked.is_empty(), "전술 정지에서 예고와 초승달 동결")
	clock.set_time_scale(2.0)
	await _ticks(6)
	_check(f.connected == 3 and absf(f.elapsed - before - 0.2) < 0.02, "2배속 입장")
	_meet(f)
	await _ticks(3)
	before = f.elapsed
	var arc := f._art._arcs[0].global_position
	clock.set_time_scale(0.0)
	await _ticks(26)
	_check(f.closing_at > 0.0 and f.elapsed == before and f._art._arcs[0].global_position == arc and f.impact_at < 0.0, "조임 도중 정지")
	clock.set_time_scale(2.0)
	await _ticks(5)
	_check(f.impact_at > 0.0 and foes[0].is_eclipse_bound() and foes[2].current_hp == HP - 165, "2배속 타격")
	clock.set_time_scale(0.0)
	before = f.elapsed
	await _ticks(52)
	_check(f.elapsed == before and foes[0].is_eclipse_bound(), "정지 중 0.8초 유지")
	clock.set_time_scale(2.0)
	await _ticks(19)
	_check(foes[0].is_eclipse_bound(), "배속 정지 만료 전")
	await _ticks(7)
	_check(not is_instance_valid(f) and not foes[0].is_eclipse_bound(), "2배속 해제")
	clock.set_time_scale(1.0)
	await _ticks(2)
	_reset()
	f = _cast()
	_step_in(f)
	await _ticks(23)
	hero.take_damage(HP + 200)
	await _ticks(3)
	_check(not is_instance_valid(f) and foes[0]._eclipse_rate == 1.0 and foes[2]._eclipse_rates.is_empty(), "시전자 사망 즉시 연결·감속 종료")
	_check(not 3 in cues and get_nodes_in_group("skill_vfx_3d").is_empty(), "미발동 효과와 타격음 정리")
	_reset()
	f = _cast()
	_step_in(f)
	await _ticks(22)
	_meet(f)
	await _ticks(12)
	hero.queue_free()
	await _ticks(2)
	_check(foes[0]._eclipse_rate == 1.0 and not is_instance_valid(f), "시전자 제거 후 정지 해제")
	_reset()
	f = _cast()
	_step_in(f)
	await _ticks(22)
	_meet(f)
	await _ticks(12)
	foes[0].reparent(world)
	stage.queue_free()
	await _ticks(2)
	_check(not is_instance_valid(f) and foes[0]._eclipse_rate == 1.0 and get_nodes_in_group("skill_vfx_3d").is_empty(), "장면 제거 시 살아남은 대상에게도 해제")
	foes[0].free()
	_reset()
	f = _cast()
	_step_in(f)
	await _ticks(22)
	foes[0].free()
	await _ticks(91)
	_check(not is_instance_valid(f) and cues == [0, 1, 2], "진입 후 대상 제거 안전")


func _movement() -> void:
	_reset()
	var f := _cast()
	var e := foes[0]
	var follower := foes[1]
	var final := e._final_target
	var waypoints := e._waypoints.duplicate()
	_step_in(f)
	await _ticks(22)
	_meet(f)
	await _ticks(11)
	var stop := e.global_position
	hero.global_position = stop + Z * 2.9
	e._target = hero
	e._aggro = true
	e._attack_cd = 0.0
	e.state = EnemyActor3D.EnemyState.ATTACK
	e.set_physics_process(true)
	await _ticks(4)
	_check(e.is_eclipse_bound() and hero.current_hp == HP - e.attack_damage, "정지 중 사거리 내 기존 평타 허용")
	var hp := hero.current_hp
	hero.global_position = stop + Z * 10
	_put(1, stop + X * 0.9)
	var near := follower.global_position
	var spacing := UnitSpacing3D.new()
	stage.add_child(spacing)
	spacing.enabled = false
	spacing.separate()
	_check(e.global_position.is_equal_approx(stop) and follower.global_position.x > near.x, "후열의 밀림으로도 봉합 지점 이탈 없음")
	_put(2, stop + Z * 1.9)
	var other := foes[2].global_position
	spacing.separate()
	_check(e.global_position.is_equal_approx(stop) and foes[2].global_position.is_equal_approx(other), "함께 묶인 적끼리 밀어내지 않음")
	await _ticks(33)
	_check(e.global_position.is_equal_approx(stop) and e.velocity == Vector3.ZERO and hero.current_hp == hp, "사거리 밖 추격만 정지")
	_check(e._target == hero and e._final_target == final and e._waypoints == waypoints and e._stuck_timer == 0.0, "공격 대상·경유지·방어 목표·고착 판정 보존")
	await _ticks(25)
	_check(not e.is_eclipse_bound() and e.global_position.z > stop.z + 0.5 and e._target == hero, "효과 종료 뒤 실제 적 AI가 동일 대상을 추격")
	_check(e._final_target == final and e._waypoints == waypoints, "추격 재개 후 경로 보존")
	await _ticks(80)
	_check(hero.current_hp < hp, "자연스럽게 근접 공격 재개")
	_reset()
	e = foes[0]
	var other_mage := _mage(HERE - X)
	f = _cast()
	var second := _cast(other_mage)
	_step_in(f)
	RangedSkills3D._slow(e, 0.6, 0.95)
	await _ticks(23)
	_check(e._eclipse_rates.size() == 2 and e._eclipse_rate == 0.7 and is_equal_approx(e.move_speed, 4.2), "두 군데서 감속해도 기존 이속을 덮거나 제곱하지 않음")
	other_mage.remove_child(second)
	second.free()
	_check(e._eclipse_rates.size() == 1 and e._eclipse_rate == 0.7, "한 시전자 제거로 다른 감속을 풀지 않음")
	_meet(f)
	await _ticks(12)
	_check(e.is_eclipse_bound() and is_equal_approx(e.move_speed, 4.2), "기존 감속 위의 정지")
	e._gap_left = 1.0
	e._gap_exit = HERE + Z * 7.0
	stop = e.global_position
	_check(e._tick_gap_walk(0.1) and e._gap_left == 1.0 and e.global_position == stop, "틈 통과 중에는 경로 시간도 보존")
	await _ticks(30)
	_check(e.is_eclipse_bound() and is_equal_approx(e.move_speed, 7.0), "기존 감속이 먼저 만료돼도 정지 유지")
	await _ticks(20)
	_check(e._eclipse_rates.is_empty() and e._eclipse_rate == 1.0 and is_equal_approx(e.move_speed, 7.0), "모든 효과 해제 후 원래 속도")

	# 대형에서 직전까지 끼여 있던 적은 정지한 0.8초를 추가 끼임으로 세지 않는다.
	_reset()
	f = _cast()
	_step_in(f)
	await _ticks(22)
	_meet(f)
	await _ticks(11)
	e = foes[0]
	hero.global_position = HERE + Z * 12.0
	_put(1, HERE + X * 16.0)
	var squad := MonsterPack3D.form(foes[1], [e])
	foes[1]._waypoints.clear()
	e._pack_stuck_n = EnemyActor3D.PACK_STUCK_SAMPLES - 1
	e._pack_still = 0.49
	e._pack_anchor = e.global_position
	e.state = EnemyActor3D.EnemyState.MOVE
	e._target = null
	waypoints = e._waypoints.duplicate()
	_check(e.is_eclipse_bound() and e._tick_pack(0.1) and e.pack == squad and squad.members.has(e), "정지한 대형 구성원을 고착으로 이탈시키지 않음")
	_check(e._pack_still == 0.49 and e._waypoints == waypoints and e._follow_dest == Vector3.INF, "대형의 위치 표본과 경유지 보존")
	hero.global_position = e.global_position + Z * 2.9
	e._attack_cd = 0.0
	e.set_physics_process(true)
	await _ticks(4)
	_check(e.is_eclipse_bound() and e._target == hero and hero.current_hp == HP - e.attack_damage, "대형의 사거리 내 근접 공격은 정상")
	hero.global_position = HERE + Z * 12.0
	e.set_physics_process(false)
	await _ticks(48)
	e._pack_stuck_n = 0
	e.state = EnemyActor3D.EnemyState.MOVE
	_check(not e.is_eclipse_bound() and e._tick_pack(0.1) and e._follow_dest != Vector3.INF and e.pack == squad, "해제 뒤 지휘관 대형으로 이동 재개")
