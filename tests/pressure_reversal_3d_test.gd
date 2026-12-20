extends SceneTree

const E := preload("res://scripts/element_skills_3d.gd")
const P := preload("res://scripts/pressure_reversal_3d.gd")
const FX := preload("res://scripts/vfx/skill_pressure_reversal.gd")
const MERC := preload("res://scenes/mercenary_3d.tscn")
const FOE := preload("res://scenes/enemy_3d.tscn")
const GATE := preload("res://scenes/gate_3d.tscn")
const ID := "axe_pressure_reversal"
const DEF := E.SKILLS.axe_pressure_reversal
const CENTER := Vector3(10, 0, 10)
const LEFT := CENTER + Vector3.LEFT * 2.58
const RIGHT := CENTER + Vector3.RIGHT * 2.58
const CASTER := CENTER + Vector3.BACK * 2.50
const ALLY := CENTER + Vector3.FORWARD * 1.10

class TrialWarrior extends MercenaryActor3D:
	var kit := "reversal"
	var started := -1
	var released := -1
	var release_cd := 0.0
	var marker := false
	var steps := 0
	var turns := 0

	func _ground_skill_slots() -> Array:
		if kit == "none":
			return []
		if kit == "epic":
			var actual := super._ground_skill_slots()
			for i in actual.size():
				if actual[i].id == "axe_rend":
					actual[i] = {"id": ID, "def": DEF, "unlock": 10}
			return actual
		if kit == "shield":
			return [{"id": "sword_shield_push", "def": E.SKILLS.sword_shield_push}]
		if kit == "line":
			return [{"id": "sword_hold_line", "def": E.SKILLS.sword_hold_line}]
		var out := []
		if kit == "fallback":
			out.append({"id": "axe_hook", "def": E.SKILLS.axe_hook})
		out.append({"id": ID, "def": DEF, "unlock": 10})
		return out

	func _attack_step() -> void:
		steps += 1
		var before := _attack_cd
		super._attack_step()
		if _pressure != null and started < 0:
			started = Engine.get_physics_frames()
		if _attack_cd > 0.0 and before <= 0.0:
			turns += 1
			if released < 0:
				released = Engine.get_physics_frames()
				release_cd = _skill_cds.get(ID, 0.0)
				marker = _model3d != null and _model3d.released_now()


var checks := 0
var failures := 0
var field: Node3D
var scene: Node3D
var clock
var hero: TrialWarrior
var ally: MercenaryActor3D
var left: EnemyActor3D
var right: EnemyActor3D
var hits: Array
var strikes: Array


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
	clock = root.get_node("GameTime")
	clock.set_auto_advance(false)
	field = Node3D.new()
	root.add_child(field)
	current_scene = field
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 60
	camera.position = CENTER + Vector3(35, 35, 0)
	camera.rotation_degrees = Vector3(-45, 90, 0)
	field.add_child(camera)
	var region := NavigationRegion3D.new()
	var nav := NavigationMesh.new()
	nav.vertices = PackedVector3Array([Vector3(-90, 0, -90), Vector3(90, 0, -90), Vector3(90, 0, 90), Vector3(-90, 0, 90)])
	nav.add_polygon(PackedInt32Array([0, 1, 2, 3]))
	region.navigation_mesh = nav
	field.add_child(region)
	await _ticks(3)
	await _selection()
	await _automatic()
	await _obstacles()
	await _changes()
	await _timing()
	await _combat()
	await _held_melee_target()
	clock.set_time_scale(1.0)
	field.free()
	root.get_node("AudioManager").stop_one_shots()
	var deadline := Time.get_ticks_msec() + 120
	await _ticks(8)
	var remaining := deadline - Time.get_ticks_msec()
	if remaining > 0:
		OS.delay_msec(remaining)
		await process_frame
	print("PRESSURE_REVERSAL checks=%d failures=%d" % [checks, failures])
	quit(0 if failures == 0 else 1)


func _make_merc(point: Vector3, is_trial: bool, kit: String) -> MercenaryActor3D:
	var data := MercenaryData.new("pressure_" + str(point) + kit, "시험 전사" if is_trial else "보호 대상",
		MercenaryData.MercClass.WARRIOR if is_trial else MercenaryData.MercClass.MAGE)
	data.max_hp = 2000
	data.attack_damage = 100
	data.attack_interval = 6.0
	data.level = 10
	data.set_meta("grade", "epic" if is_trial else "unique")
	var look := "shortwand_elven_mage" if kit == "epic" else "pressure_trial"
	MercSprite3D.assign_look(data.id, look if is_trial else "f1_tsundere")
	var actor := MERC.instantiate()
	if is_trial:
		actor.set_script(TrialWarrior)
		actor.kit = kit
	actor.merc_data = data
	actor.model_look = "shield_bulwark" if is_trial else "f1_tsundere"
	actor.position = point
	scene.add_child(actor)
	actor.set_physics_process(false)
	return actor


func _enemy(point: Vector3, target: Node3D, index: int) -> EnemyActor3D:
	var actor := FOE.instantiate() as EnemyActor3D
	actor.position = point
	actor.records_death = false
	MonsterRoles3D.apply(actor, MonsterRoles3D.Role.CHARGER)
	actor.max_hp = 999
	actor.attack_interval = 0.9
	actor.attack_damage = 20
	actor.move_speed = 3.6
	scene.add_child(actor)
	actor._target = target
	actor._attack_cd = 0.55
	actor.state = EnemyActor3D.EnemyState.ATTACK
	actor.set_physics_process(false)
	actor.hit_taken.connect(func(amount): hits.append([index, amount, Engine.get_physics_frames()]))
	actor.attack_performed.connect(func(victim): strikes.append([index, Engine.get_physics_frames(), victim == ally,
			WorldCoords3D.distance_xz(actor.global_position, victim.global_position)]))
	EnemyGrid3D.invalidate()
	return actor


func _setup(kit := "reversal") -> void:
	if is_instance_valid(scene):
		scene.free()
	hits = []
	strikes = []
	scene = Node3D.new()
	field.add_child(scene)
	hero = _make_merc(CASTER, true, kit) as TrialWarrior
	ally = _make_merc(ALLY, false, "")
	left = _enemy(LEFT, ally, 0)
	right = _enemy(RIGHT, ally, 1)
	EnemyGrid3D.invalidate()


func _ready_pair() -> bool:
	var a = P.begin(hero, hero._ground_skill_slots(), hero._skill_cds)
	if a == null:
		return false
	a.clear()
	hero._model3d.cancel_aim_shot()
	return true


func _activate() -> void:
	hero.set_physics_process(true)
	for i in 55:
		await physics_frame
		if hero.started >= 0 or hero.released >= 0:
			return


func _turn() -> bool:
	for i in 85:
		if hero.released >= 0:
			return true
		await physics_frame
	return false


func _marks(label: String) -> int:
	var n := 0
	for v in get_nodes_in_group("skill_vfx_3d"):
		if not v is MeshInstance3D or v.mesh == null or not v.is_visible_in_tree():
			continue
		# 같은 부모 밑에 두 개가 생기면 엔진에서 뒤쪽 이름을 바꾼다.
		if (label == "PressureGuard" and v.mesh == FX._cue) or (label == "PressureLine" and v.mesh == FX._split) \
				or (label == "Pressure" and v.mesh in [FX._cue, FX._edge, FX._split, FX._dust]):
			n += 1
	return n


func _wall(sign_x: float, gap := 0.0) -> StaticBody3D:
	var wall := StaticBody3D.new()
	wall.collision_layer = CollisionLayers3D.WALL
	wall.collision_mask = 0
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.5, 3, 8)
	collider.shape = shape
	wall.add_child(collider)
	wall.position = CENTER + Vector3.UP * 1.25 + Vector3.RIGHT * sign_x * (2.58 + 1.25 + gap)
	scene.add_child(wall)
	return wall


func _gate(gap: float, open: bool) -> Gate3D:
	var gate := GATE.instantiate() as Gate3D
	gate.setup("west")
	gate.position = RIGHT + Vector3.RIGHT * (1.0 + gap + gate.get_footprint_size().x * 0.5 * WorldCoords3D.PX_TO_UNIT)
	scene.add_child(gate)
	gate.set_open(open)
	return gate


func _selection() -> void:
	_setup()
	await _ticks(2)
	_check(_ready_pair(), "같은 지상 아군 둘러싼 일반 근접 적 두 명")
	_check(not hero._skill_cds.has(ID) and hits.is_empty(), "준비만으로 피해나 재사용 대기 없음")
	_check(E.cast(DEF, CASTER, 100, 4.0, scene, hero, left) == 0, "타격 표식 없이 직접 발동 불가")
	var different := _make_merc(ALLY + Vector3.RIGHT * 0.2, false, "")
	right._target = different
	_check(not _ready_pair(), "서로 다른 아군 제외")
	right._target = hero
	left._target = hero
	hero.position = CENTER
	_check(not _ready_pair(), "전사 자신에게 몰렸을 때 제외")
	hero.position = CASTER
	left._target = ally
	right._target = ally
	right.state = EnemyActor3D.EnemyState.MOVE
	_check(not _ready_pair(), "이동 중 기억한 표적만으로 발동하지 않음")
	right.state = EnemyActor3D.EnemyState.ATTACK
	right.attack_range = 2.79
	_check(not _ready_pair(), "각 적의 실제 근접 사거리 적용")
	right.attack_range = EnemyActor3D.ATTACK_RANGE
	right.position = CENTER + Vector3.RIGHT * 3.14
	_check(not _ready_pair(), "전사의 공격 유지 여유 거리로 사거리를 늘리지 않음")
	right.position = RIGHT
	for role in [MonsterRoles3D.Role.RANGED, MonsterRoles3D.Role.BOSS, MonsterRoles3D.Role.COMMANDER, MonsterRoles3D.Role.SIEGE, MonsterRoles3D.Role.SUPPORT]:
		right.role = role
		_check(not _ready_pair(), "역할 제외 " + MonsterRoles3D.NAMES_KO[role])
	for role in [MonsterRoles3D.Role.GUARD, MonsterRoles3D.Role.BERSERKER, MonsterRoles3D.Role.ASSASSIN, MonsterRoles3D.Role.DISRUPTOR, MonsterRoles3D.Role.CHARGER]:
		right.role = role
		_check(_ready_pair(), "일반 근접 역할 " + MonsterRoles3D.NAMES_KO[role])
	right.set_meta("tier", "elite")
	_check(not _ready_pair(), "정예 등급 제외")
	right.set_meta("tier", "boss")
	_check(not _ready_pair(), "보스 등급 제외")
	right.set_meta("tier", "common")
	right.add_to_group("ghosts_3d")
	_check(not _ready_pair(), "유령 적 제외")
	right.remove_from_group("ghosts_3d")
	right.on_wall = true
	_check(not _ready_pair(), "성벽 위 적 제외")
	right.on_wall = false
	right._climber = WallClimber3D.new(right)
	right._climber.phase = WallClimber3D.Phase.CLIMB
	_check(not _ready_pair(), "등반 중인 적 제외")
	right._climber.free()
	right._climber = null
	right.attack_range = 12.0
	_check(not _ready_pair(), "원거리 능력치 제외")
	right.attack_range = EnemyActor3D.ATTACK_RANGE
	ally.on_wall = true
	_check(not _ready_pair(), "성벽 위 보호 대상 제외")
	ally.on_wall = false
	hero.on_wall = true
	_check(not _ready_pair(), "성벽 위 시전자 제외")
	hero.on_wall = false
	hero.merc_data.merc_class = MercenaryData.MercClass.SWORDSMAN
	_check(not _ready_pair(), "전사 전용")
	hero.merc_data.merc_class = MercenaryData.MercClass.WARRIOR
	var extra := _enemy(CENTER + Vector3.RIGHT * 1.55, ally, 2)
	var pick = P.begin(hero, hero._ground_skill_slots(), {})
	var tie := left if left.get_instance_id() < right.get_instance_id() else right
	_check(pick != null and pick.first == extra and pick.second == tie, "세 적 중 아군과 가까운 둘, 동거리는 고정 순서")
	if pick != null:
		pick.clear()
	left.remove_from_group("enemies_3d")
	left.add_to_group("enemies_3d")
	EnemyGrid3D.invalidate()
	pick = P.begin(hero, hero._ground_skill_slots(), {})
	_check(pick != null and pick.first == extra and pick.second == tie, "그룹 순서를 바꿔도 동거리 선택 유지")
	if pick != null:
		pick.clear()
	_check(P.begin(hero, hero._ground_skill_slots(), {ID: 2.0}) == null, "재사용 중에는 준비하지 않음")
	_check(P.begin(hero, [{"id": "legacy", "def": {}}], {}) == null, "kind가 없는 기존 기술은 그대로 통과")
	await _ticks(3)

func _automatic() -> void:
	_setup()
	_check(DEF.candidate and DEF.tier == "high" and E.SLOT_TIERS.epic.has(DEF.tier), "에픽 상급 칸 미배정 시안")
	for table in E.CLASS_LOADOUTS.values():
		for look in table:
			_check(not ID in table[look], "기존 무기 기술 배정 유지 " + str(look))
	var home := ally.defense_point
	var warrior_home := hero.defense_point
	await _activate()
	_check(hero.steps > 0 and hero.started > 0 and not is_instance_valid(hero._focus_target), "집중 명령 없는 실제 자동 전투에서 준비")
	_check(_marks("PressureGuard") == 1 and hits.is_empty() and hero._skill_cds.is_empty(), "아군 발밑 한 번만 신호, 대기 없음")
	await _ticks(11)
	_check(_marks("PressureGuard") == 1 and hero.released < 0 and hits.is_empty(), "준비 중 공격과 피해가 없음")
	_check(await _turn(), "무기 타격 시점 도달")
	print("PRESSURE_CUE start=",hero.started," hit=",hero.released," marker=",hero.marker," attacks=",hits)
	_check(hero.released - hero.started == 15 and hero.marker, "0.25초 준비와 모델 타격 표식 일치")
	_check(hero.last_skill == DEF.name and hero.turns == 1 and _marks("PressureGuard") == 0, "성공한 공격 한 번과 신호 정리")
	_check(is_equal_approx(hero.release_cd, 13.0), "준비 후 실제 타격에서 13초 재사용 시작")
	_check(hits.size() == 2 and hits[0][1] == 85 and hits[1][1] == 85 and hits[0][2] == hits[1][2] and hits[0][2] == hero.released, "두 적 모두 같은 틱에 85 단발")
	_check(left._target == ally and right._target == ally and ally.defense_point == home, "적 공격 대상과 보호 대상 배치 지점 유지")
	_check(not left.has_meta("stun_until") and not right.has_meta("stun_until") and is_equal_approx(left._attack_cd, 0.55), "경직·적 공격 취소 없음")
	await _ticks(4)
	_check(left.position.x < LEFT.x and right.position.x > RIGHT.x and _marks("PressureLine") == 2, "양옆으로 갈라지는 지면 선 두 개")
	await _ticks(12)
	print("PRESSURE_END ",left.position, " ",right.position)
	_check(left.position.is_equal_approx(LEFT + Vector3.LEFT * 1.8) and right.position.is_equal_approx(RIGHT + Vector3.RIGHT * 1.8), "각각 정확히 1.8유닛 이동")
	_check(hits.size() == 2 and hero.defense_point == warrior_home, "추가 피해와 시전자 배치 변경 없음")
	await _ticks(29)
	_check(left.get_node_or_null("PressureShift") == null and right.get_node_or_null("PressureShift") == null, "위치 이동 종료")
	_check(_marks("Pressure") == 0, "지면 선·신호·먼지 정리")
	_setup("epic")
	var ids := func(v): return v.id
	_check(E.slots_for(hero.merc_data).map(ids) == ["sword_mastery","axe_hook","axe_sunder","arms_focus","axe_rend"], "제나의 원래 기술 구성 유지")
	_check(hero._ground_skill_slots().map(ids) == ["sword_mastery","axe_hook","axe_sunder","arms_focus",ID], "시험 전사의 마지막 에픽 슬롯에만 연결")
	hero.merc_data.level = 7
	_check(not hero._ground_skill_slots().map(ids).has(ID), "시험에서도 레벨 제한 적용")
	hero.merc_data.level = 10
	await _activate()
	_check(await _turn() and hero.last_skill == DEF.name, "실제 5칸 구성의 전사가 우선 발동")
	_check(is_equal_approx(hero.release_cd, 11.05) and left.current_hp == 905 and right.current_hp == 905, "기존 숙련과 집중 패시브 적용 시 94·11.05초")


func _obstacles() -> void:
	_setup()
	_wall(-1)
	await _ticks(2)
	print("ROOM ",P.Shift.room(left, Vector3.LEFT, 1.8)," ", P.Shift.room(right, Vector3.RIGHT, 1.8))
	await _activate()
	_check(await _turn() and hero.last_skill == DEF.name, "한쪽이 벽이면 기술 성공")
	await _ticks(5)
	_check(left.position == LEFT and right.position.x > RIGHT.x, "막힌 적은 제자리, 열린 적만 이동")
	_check(left.current_hp == 914 and right.current_hp == 914 and hits.size() == 2, "막힌 쪽에도 85 한 번, 추가 충돌 피해 없음")
	_check(left.get_node_or_null("PressureShift") == null and _marks("PressureLine") == 1, "막힌 쪽에 이동 흔적 없음")
	await _ticks(12)
	_check(right.position.is_equal_approx(RIGHT + Vector3.RIGHT * 1.8), "열린 반대편 최대 거리")
	_setup()
	_wall(-1)
	_wall(1)
	await _ticks(2)
	await _activate()
	_check(await _turn() and hero.started < 0 and hero.last_skill.is_empty() and not hero._skill_cds.has(ID), "양쪽 차단 시 기술 대기 없이 평타 복귀")
	_check(hits.size() == 1 and hits[0][1] == 100 and right.position == RIGHT and left.position == LEFT, "양쪽 차단 시 평타 외 기술 피해 없음")
	_setup()
	_wall(-1, 0.74)
	_gate(0.49, false)
	await _ticks(2)
	await _activate()
	_check(await _turn() and hero.last_skill == DEF.name, "벽과 닫힌 성문 앞에 공간이 있으면 성공")
	await _ticks(16)
	print("PRESSURE_CLIP wall=", LEFT.x-left.position.x, " gate=",right.position.x-RIGHT.x)
	_check(absf(left.position.x - LEFT.x + 0.74) < 0.02 and absf(right.position.x - RIGHT.x - 0.49) < 0.02, "실제 적 충돌체가 닿기 직전에 각각 정지")
	_setup()
	var gate := _gate(1.22, true)
	await _ticks(2)
	await _activate()
	_check(await _turn() and hero.last_skill == DEF.name, "열린 문을 향해 이동 시작")
	await _ticks(2)
	var prior := right.position.x
	_check(prior > RIGHT.x and prior < RIGHT.x + 1.22, "문이 닫히기 전 일부 이동")
	gate.set_closed()
	await _ticks(14)
	print("PRESSURE_GATE ",prior - RIGHT.x, " -> ",right.position.x - RIGHT.x)
	_check(right.position.x >= prior and absf(right.position.x - RIGHT.x - 1.22) < 0.02, "도중에 닫힌 성문 재검사")
	_check(left.position.is_equal_approx(LEFT + Vector3.LEFT * 1.8), "문이 닫혀도 반대편 이동에 영향 없음")


func _changes() -> void:
	for mode in ["ally_lost", "enemy_lost", "target_changed", "outside", "chasing", "both_closed"]:
		_setup()
		await _activate()
		await _ticks(4)
		_check(hero.started > 0 and _marks("PressureGuard") == 1, mode + " 준비 중 조건 변경")
		match mode:
			"ally_lost":
				ally.queue_free()
			"enemy_lost":
				right.queue_free()
			"target_changed":
				right._target = hero
			"outside":
				right.position += Vector3.RIGHT * 0.7
			"chasing":
				ally.position += Vector3.FORWARD * 1.1
			"both_closed":
				_wall(-1)
				_wall(1)
		await _ticks(12)
		_check(_marks("PressureGuard") == 0 and hero._pressure == null, mode + " 신호와 준비 제거")
		_check(hits.is_empty() and not hero._skill_cds.has(ID), mode + " 기술 피해·대기 없음")
		_check(await _turn() and hero.last_skill.is_empty() and hero.turns == 1, mode + " 일반 공격 복귀")
		_check(hits.size() == 1 and hits[0][1] == 100 and not hero._skill_cds.has(ID), mode + " 평타만 한 번")
	_setup()
	await _activate()
	await _ticks(7)
	_wall(-1)
	_check(await _turn() and hits.size() == 2, "준비 도중 한쪽만 막히면 둘 다 타격")
	await _ticks(13)
	_check(left.position == LEFT and right.position.x > RIGHT.x + 1.79, "타격 때 닫힌 길을 다시 계산")
	_setup()
	var third := _enemy(ALLY + Vector3.LEFT * 1.3 + Vector3.BACK * 1.0, ally, 2)
	await _activate()
	_check(hero._pressure != null and hero._pressure.first == third, "가장 가까운 적이 준비 대상")
	third.queue_free()
	await _ticks(17)
	_check(hero._pressure == null and hits.is_empty() and not hero._skill_cds.has(ID), "준비 대상 소실 시 남은 둘로 즉시 갈아타지 않음")
	_setup()
	await _activate()
	var late := _enemy(ALLY + Vector3.BACK, ally, 2)
	_check(await _turn() and left.current_hp == 914 and right.current_hp == 914 and late.current_hp == 999, "더 가까운 적이 합류해도 처음 두 대상 유지")
	_setup()
	left.position = CENTER + Vector3.RIGHT * 0.9
	EnemyGrid3D.invalidate()
	await _activate()
	_check(await _turn() and hits.size() == 2, "한쪽으로 몰린 두 적을 타격")
	await _ticks(14)
	_check(is_equal_approx(left.position.x, CENTER.x + 0.9) and is_equal_approx(right.position.x, RIGHT.x + 1.8), "아군 쪽으로 파고드는 방향만 금지")
	_setup()
	await _activate()
	ally.position = CENTER + Vector3.RIGHT * 0.38
	hero.position = CENTER + Vector3.LEFT * 0.48
	var start := left.position
	var end := right.position
	_check(await _turn() and hero.last_skill == DEF.name, "준비 중 전사와 보호 대상이 방향을 바꾸면 타격 순간 축 사용")
	await _ticks(13)
	_check(is_equal_approx(left.position.x,start.x) and is_equal_approx(right.position.x,end.x) and
			absf(left.position.z-start.z)>1.79 and absf(right.position.z-end.z)>1.79 and
			(left.position-start).dot(right.position-end)<-3.23, "새 전사·동료 축에 수직으로 대칭 이동")
	_setup("fallback")
	left._target = hero
	await _activate()
	_check(await _turn() and hero.last_skill == "도끼 걸기" and hero._skill_cds.has("axe_hook") and not hero._skill_cds.has(ID), "유효한 쌍이 없으면 다른 유효 기술")
	_setup()
	await _activate()
	hero.alive = false
	await _ticks(23)
	_check(hero._pressure == null and hits.is_empty() and _marks("PressureGuard") == 0, "시전자 사망 시 준비 취소")
	_setup()
	hero.order_attack(left)
	await _activate()
	_check(hero._pressure != null, "제자리에서 공격하는 징집 전사도 준비 가능")
	var far := _enemy(CENTER + Vector3.RIGHT * 22.0, ally, 2)
	hero.order_attack(far)
	await _ticks(2)
	_check(hero._pressure == null and _marks("PressureGuard") == 0 and hits.is_empty() and not hero._skill_cds.has(ID),
			"다른 적 추격 명령 시 이전 발밑 신호 정리, 피해·대기 없음")
	_setup()
	await _activate()
	scene.queue_free()
	await _ticks(20)
	_check(hits.is_empty() and _marks("Pressure") == 0, "준비 중 장면 제거 시 지연 피해나 신호 잔존 없음")
	_setup()
	await _activate()
	await _turn()
	await _ticks(3)
	scene.queue_free()
	await _ticks(30)
	_check(hits.size() == 2 and _marks("Pressure") == 0 and not is_instance_valid(right), "이동 중 장면 제거로 이동과 흙먼지 정리")
	_setup()
	await _activate()
	await _turn()
	await _ticks(3)
	var left_trail: MeshInstance3D = left.get_node("PressureShift").trail
	var actual := left_trail.global_basis.x.length()
	left.queue_free()
	await _ticks(2)
	_check(not is_instance_valid(left) and (not is_instance_valid(left_trail) or is_equal_approx(left_trail.global_basis.x.length(), actual)),
			"한 적이 이동 중 사라지면 실제 이동 구간에서 선의 연장 중지")
	_check(right.get_node("PressureShift").trail.global_basis.x.length() > actual, "남은 적의 선은 계속 연장")
	await _ticks(28)
	_check(right.position.is_equal_approx(RIGHT + Vector3.RIGHT * 1.8) and _marks("Pressure") == 0, "남은 적 이동 완료 후 연출 정리")


func _timing() -> void:
	_setup()
	await _activate()
	await _ticks(6)
	if hero._pressure == null:
		_check(false, "정지 시험 준비 실패")
		return
	var saved := hero._pressure.remaining
	var pose := hero._model3d.tip_position()
	clock.set_time_scale(0.0)
	await _ticks(28)
	_check(hero._pressure != null and is_equal_approx(hero._pressure.remaining, saved) and hits.is_empty(), "전술 정지에서 준비 시간과 판정 유지")
	_check(paused and clock.get_time_scale() == 0.0, "전술 시간 정지")
	_check(_marks("PressureGuard") == 1 and pose.is_equal_approx(hero._model3d.tip_position()), "정지 중 발밑 신호와 무기 위치 유지")
	clock.set_time_scale(2.0)
	var resume := Engine.get_physics_frames()
	_check(await _turn() and absi(hero.released - resume - ceili(saved * 30.0)) <= 1, "2배속에서 남은 준비 시간 절반")
	await _ticks(2)
	var l := left.position
	var r := right.position
	var cd := float(hero._skill_cds.get(ID, 0.0))
	_check(l.x < LEFT.x and l.x > LEFT.x - 1.8 and r.x > RIGHT.x and r.x < RIGHT.x + 1.8, "2배속 이동 도중")
	clock.set_time_scale(0.0)
	await _ticks(26)
	_check(left.position == l and right.position == r and hero._skill_cds.get(ID) == cd, "정지 중 이동과 쿨타임 중단")
	clock.set_time_scale(2.0)
	await _ticks(1)
	cd = float(hero._skill_cds.get(ID, 0.0))
	await _ticks(6)
	_check(left.position.is_equal_approx(LEFT + Vector3.LEFT * 1.8) and right.position.is_equal_approx(RIGHT + Vector3.RIGHT * 1.8), "재개 후 2배속에서도 정해진 거리까지만 이동")
	_check(absf(cd-float(hero._skill_cds.get(ID, 0.0))-0.2)<0.002 and hits.size()==2, "2배속 쿨타임과 타격 중복 방지")
	clock.set_time_scale(1.0)
	await _ticks(30)
	_check(_marks("Pressure") == 0, "시간 전환 후 연출 정리")


func _combat() -> void:
	var results := []
	for kit in ["none", "reversal"]:
		_setup(kit)
		for enemy in [left, right]:
			enemy.role = MonsterRoles3D.Role.ASSASSIN
			enemy._target = null
			enemy._attack_cd = 0.46
			enemy._slice = 0
			enemy.set_route([], CENTER + Vector3.FORWARD * 50)
			enemy.set_physics_process(true)
		hero._attack_cd = 0.10
		hero.set_physics_process(true)
		var begin := Engine.get_physics_frames()
		var initial := ally.current_hp
		var gap := 0.0
		var chosen := true
		var away := false
		var returned := false
		for tick in 134:
			await physics_frame
			var span := WorldCoords3D.distance_xz(left.position, right.position)
			gap = maxf(span, gap)
			var in_reach: bool = left.pressure_target() == ally and right.pressure_target() == ally
			if tick >= 6:
				chosen = chosen and left._target == ally and right._target == ally
			if tick > 20 and not in_reach:
				away = true
			if away and in_reach:
				returned = true
		var delay: int = strikes.front()[1] - begin if not strikes.is_empty() else -1
		print("PRESSURE_AI ",kit," first=",delay," per_hit=",strikes, " hp_loss=",initial-ally.current_hp," gap=",gap)
		_check(hero.steps > 0 and hero.turns == 1 and hero._focus_target == null, kit + " 양측 실제 AI 한 차례")
		_check(chosen and ally.defense_point == ALLY, kit + " 추격 도중 원래 대상과 아군 배치 지점 유지")
		_check(strikes.size() >= 2 and strikes.all(func(hit): return hit[2] and hit[3] <= EnemyActor3D.ATTACK_RANGE), kit + " 적은 자기 사거리에서만 타격")
		_check(initial - ally.current_hp == strikes.size() * 20, kit + " 실제 피격과 체력 감소 일치")
		_check((away and returned) if kit == "reversal" else not away, kit + " 이격 후 정상 추격·공격 복귀")
		_check((hero.last_skill == DEF.name and hits.size() == 2) if kit == "reversal" else (hero.last_skill == "" and hits.size() == 1), kit + " 전사 행동 검증")
		results.append([gap, delay, initial-ally.current_hp])
	_check(results[1][0] > results[0][0] + 1.0, "기술 사용 시 두 적의 실제 거리가 벌어짐")
	_check(results[1][1] > results[0][1], "같은 배치의 다음 피격 지연")
	_setup()
	for enemy in [left, right]:
		enemy.role = MonsterRoles3D.Role.ASSASSIN
		enemy.move_speed = 15.75
		enemy.set_physics_process(true)
	await _activate()
	await _turn()
	var widest := 0.0
	for i in 22:
		await physics_frame
		widest = maxf(widest, WorldCoords3D.distance_xz(left.position, right.position))
	_check(absf(widest - 8.76) < 0.01, "추격 속도가 높아도 좌우 이동 1.8씩 완료")
	_check(WorldCoords3D.distance_xz(left.position, right.position) < widest and left._target == ally and right._target == ally,
			"빠른 적도 밀린 직후 기존 대상으로 복귀")
	_setup()
	for enemy in [left, right]:
		enemy.role = MonsterRoles3D.Role.ASSASSIN
		enemy.position.x = CENTER.x + (1.0 if enemy == right else -1.0)
		enemy._attack_cd = 0.0
		enemy.set_physics_process(true)
	await _activate()
	await _turn()
	strikes.clear()
	for enemy in [left, right]:
		enemy._attack_cd = 0.01
	await _ticks(6)
	_check(strikes.size() == 2 and strikes.all(func(hit): return hit[2]), "여전히 근접 사거리 안이면 밀리는 중에도 두 적 모두 타격")
	_check(left.get_node_or_null("PressureShift") != null and not left.has_meta("stun_until"), "이동과 공격이 같은 구간에 공존")


## 이미 붙은 돌격병은 추격형과 달리 기존 표적을 1.5배 거리까지 계속 공격할 수 있다.
func _held_melee_target() -> void:
	var baseline := -1
	for kit in ["none", "reversal"]:
		_setup(kit)
		var start := Engine.get_physics_frames()
		for e in [left, right]:
			e._target = null
			e._attack_cd = 0.60
			e._slice = posmod(1 - start, 3)
			e.set_route([], CENTER + Vector3.FORWARD * 50)
			e.set_physics_process(true)
		hero._attack_cd = 0.10
		hero.set_physics_process(true)
		var hp := ally.current_hp
		await _ticks(50)
		var delay: int = strikes[0][1] - start if not strikes.is_empty() else -1
		print("PRESSURE_HOLD ", kit, " first=", delay, " hits=", strikes, " hp_loss=", hp - ally.current_hp)
		_check(left._target == ally and right._target == ally and not left._aggro and not right._aggro,
				kit + " 근접 돌격병 둘의 원래 표적 유지")
		_check(strikes.size() == 2 and hp - ally.current_hp == 40, kit + " 근접 돌격병의 실제 피격과 체력 감소")
		if kit == "none":
			baseline = delay
		else:
			_check(hero.last_skill == DEF.name and left.position.x < LEFT.x - 1.79 and right.position.x > RIGHT.x + 1.79,
					"근접 돌격병도 정상 이격")
			_check(left.pressure_target() == null and right.pressure_target() == null and
					strikes.all(func(s): return s[3] > left.attack_range and s[3] <= 1.5 * left.attack_range),
					"공격 유지 여유 거리는 압박 반전의 발동 범위에 포함하지 않음")
			_check(delay == baseline and baseline > 0, "공격 유지 범위 안에 남은 돌격병은 다음 타격 지연 없음")
