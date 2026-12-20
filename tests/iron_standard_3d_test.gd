extends SceneTree

const E := preload("res://scripts/element_skills_3d.gd")
const S := preload("res://scripts/iron_standard_3d.gd")
const FX := preload("res://scripts/vfx/skill_iron_standard.gd")
const W := preload("res://scripts/weakness_fracture_3d.gd")
const MERC := preload("res://scenes/mercenary_3d.tscn")
const FOE := preload("res://scenes/enemy_3d.tscn")
const GATE := preload("res://scenes/gate_3d.tscn")
const ID := "axe_iron_standard"
const DEF := E.SKILLS.axe_iron_standard
const CLASS := MercenaryData.MercClass
const STATE := MercenaryActor3D.MercState
const HERE := Vector3(8, 0, 8)
const X := Vector3.RIGHT
const Z := Vector3.BACK

class Trial extends MercenaryActor3D:
	var kit := ""
	var steps := 0
	var turns: Array = []
	var lead := -1

	func _ground_skill_slots() -> Array:
		if kit == "":
			return []
		if kit == "legend":
			var original := super._ground_skill_slots()
			for i in original.size():
				if original[i].id == "axe_rend":
					original[i] = {"id": ID, "def": DEF, "unlock": 10}
			return original
		var slots: Array = []
		for id in kit.split(","):
			slots.append({"id": id, "def": E.SKILLS[id]})
		return slots

	func _attack_step() -> void:
		steps += 1
		var ready := _attack_cd <= 0.0
		var old_cd := _skill_cds.duplicate()
		super._attack_step()
		if _model3d != null and _model3d.time_to_release() > 0.0 and lead < 0:
			lead = Engine.get_physics_frames()
		if ready and _attack_cd > 0:
			var skill := ""
			for key in _skill_cds:
				if _skill_cds[key] > old_cd.get(key, 0.0):
					skill = key
			turns.append({"tick":Engine.get_physics_frames(), "skill":skill, "cd":_skill_cds.get(skill, 0.0),
				"marker":_model3d != null and _model3d.released_now(), "lead":lead, "interval":_attack_cd})
			lead = -1


class TrialEnemy extends EnemyActor3D:
	var attempts: Array[int] = []
	var hit_log: Array = []
	var blocked := false
	var dodge := false

	func take_damage(amount: int) -> void:
		attempts.append(amount)
		if blocked:
			return
		var before := current_hp
		if dodge:
			rune_fx = {"steam": 10.0}
			for i in range(1, 50):
				seed(i)
				if randf() < Runes3D.evade_chance(rune_fx):
					seed(i)
					break
		super.take_damage(amount)
		if dodge:
			rune_fx = {}
		if before != current_hp:
			hit_log.append([Engine.get_physics_frames(), before - current_hp])


var field: Node3D
var scene: Node3D
var hero: Trial
var target: TrialEnemy
var allies: Array[Trial] = []
var foes: Array[TrialEnemy] = []
var clock
var checks := 0
var failures := 0
var seq := 0
var planted := 0
var impacts := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	clock = root.get_node("GameTime")
	clock.set_auto_advance(false)
	field = Node3D.new()
	root.add_child(field)
	current_scene = field
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 60
	camera.position = HERE + Vector3(34, 34, 0)
	camera.rotation_degrees = Vector3(-45,90,0)
	field.add_child(camera)
	root.get_node("AudioManager").child_entered_tree.connect(_sound)
	await _ticks(3)
	await _selection()
	await _turns()
	await _consumption()
	await _stacking()
	await _clocks()
	await _automatic()
	clock.set_time_scale(1.0)
	field.free()
	root.get_node("AudioManager").stop_one_shots()
	await _ticks(10)
	await create_timer(0.1, true, false, true).timeout
	print("IRON_STANDARD checks=%d failures=%d" % [checks, failures])
	quit(0 if failures == 0 else 1)


func _sound(node: Node) -> void:
	if node is AudioStreamPlayer and node.stream != null:
		if node.stream == FX._plant_sound:
			planted += 1
		elif node.stream == FX._hit_sound:
			impacts += 1


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
	print(("PASS " if ok else "FAIL ") + label)


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _merc(at: Vector3, role: int, kit := "", model := "dagger_shadow_scout") -> Trial:
	seq += 1
	var data := MercenaryData.new("is_%d" % seq, "군령 시험", role)
	data.level = 10
	data.max_hp = 1200
	data.attack_damage = 100
	data.attack_interval = 4.0
	data.set_meta("grade", "legendary")
	MercSprite3D.assign_look(data.id, "shortwand_elven_mage" if kit == "legend" else "iron_trial")
	var actor := MERC.instantiate()
	actor.set_script(Trial)
	actor.kit = kit
	actor.merc_data = data
	actor.model_look = model
	actor.position = at
	scene.add_child(actor)
	actor.set_physics_process(false)
	actor.state = STATE.ATTACK
	return actor


func _foe(at: Vector3) -> TrialEnemy:
	var e := FOE.instantiate()
	e.set_script(TrialEnemy)
	e.position = at
	e.records_death = false
	MonsterRoles3D.apply(e, MonsterRoles3D.Role.CHARGER)
	e.max_hp = 3000
	scene.add_child(e)
	e.set_physics_process(false)
	EnemyGrid3D.invalidate()
	return e


func _setup(count := 2, kit := ID, rig := false) -> void:
	if is_instance_valid(scene):
		scene.free()
	scene = Node3D.new()
	field.add_child(scene)
	allies.clear()
	foes.clear()
	planted = 0
	impacts = 0
	hero = _merc(HERE, CLASS.WARRIOR, kit, "m2_veteran" if rig else "dagger_shadow_scout")
	target = _foe(HERE - Z * 3.25)
	hero._target = target
	var looks := ["rustcloak_swordsman","m1_bastard","rose_sash_duelist","shield_bulwark"]
	var positions := [-X * 5, X * 6, Z * 7, -Z * 9]
	for i in count:
		var pos: Vector3 = HERE + positions[i]
		var ally := _merc(pos, CLASS.WARRIOR, "", looks[i] if rig else "dagger_shadow_scout")
		var foe := _foe(pos + (pos - HERE).normalized() * 3.25)
		ally._target = foe
		allies.append(ally)
		foes.append(foe)


func _swing(actor: Trial) -> void:
	actor._attack_cd = 0.0
	actor._attack_step()


func _order(actor: Node) -> S:
	return actor.get_node_or_null(S.ORDER) as S if is_instance_valid(actor) else null


func _chosen() -> Array[MercenaryActor3D]:
	return S.recipients(hero, DEF)


func _visible(mesh: Mesh) -> int:
	var count := 0
	for v in get_nodes_in_group(&"skill_vfx_3d"):
		if v is MeshInstance3D and v.mesh != null and v.mesh == mesh and v.is_visible_in_tree():
			count += 1
	return count


func _move_pair(i: int, delta: Vector3) -> void:
	allies[i].position += delta
	foes[i].position += delta
	EnemyGrid3D.invalidate()


func _selection() -> void:
	_setup(4)
	await _ticks(3)
	_check(DEF.candidate and DEF.tier == "unique" and DEF.cooldown == 22.0, "레전더리 전사 고유 후보")
	for table in E.CLASS_LOADOUTS.values():
		for key in table:
			_check(not ID in table[key], "상시 무기 슬롯 유지 " + str(key))
	for kit in E.LOOK_SKILLS.values():
		_check(not kit.values().has(ID), "기존 고유 배정 유지")
	_check(_chosen() == [allies[0],allies[1],allies[2]], "네 명 중 거리순 세 명")
	_move_pair(1, -X)
	var first := allies[0] if allies[0].get_instance_id() < allies[1].get_instance_id() else allies[1]
	_check(_chosen().front() == first, "동거리 작은 인스턴스 ID")
	first.remove_from_group(&"mercenaries_3d")
	first.add_to_group(&"mercenaries_3d")
	_check(_chosen().front() == first, "등록 순서가 바뀌어도 같은 동료")
	_move_pair(1, X)
	var a := allies[0]
	for st in [STATE.MOVE_TO_TARGET,STATE.RETREAT,STATE.REGROUP,STATE.RETURN_TO_DEFENSE_ZONE,STATE.ON_WALL,STATE.DEAD]:
		a.state = st
		_check(_chosen() == [allies[1],allies[2],allies[3]], "전투 이탈 동료 제외 " + str(STATE.keys()[st]))
	a.state = STATE.ATTACK
	a.velocity = X
	_check(not _chosen().has(a), "실제로 이동 중인 동료 제외")
	a.velocity = Vector3.ZERO
	a.art_lock = 0.2
	_check(not _chosen().has(a), "행동 불능 중 제외")
	a.art_lock = 0.0
	E.stun(a, 4.0)
	_check(not _chosen().has(a), "경직 상태 제외")
	a.remove_meta("stun_until")
	a.process_mode = Node.PROCESS_MODE_DISABLED
	_check(not _chosen().has(a), "처리 중단 동료 제외")
	a.process_mode = Node.PROCESS_MODE_INHERIT
	a.add_to_group(&"summons_3d")
	_check(not _chosen().has(a), "소환물 제외")
	a.remove_from_group(&"summons_3d")
	a.alive = false
	_check(not _chosen().has(a), "사망한 동료 제외")
	a.alive = true
	for role in [CLASS.ARCHER,CLASS.HEALER,CLASS.MAGE]:
		a.merc_data.merc_class = role
		_check(not _chosen().has(a), "원거리 직업 제외 %d" % role)
	for role in [CLASS.LANCER,CLASS.ROGUE,CLASS.WARRIOR,CLASS.SWORDSMAN]:
		a.merc_data.merc_class = role
		_check(_chosen().has(a), "근접 직업 허용 %d" % role)
	a.on_wall = true
	_check(not _chosen().has(a), "성벽 위의 동료 제외")
	a.on_wall = false
	_move_pair(0, Vector3.UP * 0.25)
	_check(not _chosen().has(a), "다른 높이의 동료 제외")
	_move_pair(0, Vector3.DOWN * 0.25)
	foes[0].on_wall = true
	_check(not _chosen().has(a), "성벽 위의 적만 있는 경우 제외")
	foes[0].on_wall = false
	foes[0].alive = false
	_check(not _chosen().has(a), "살아 있는 적이 있어야 함")
	foes[0].alive = true
	foes[0].position.x -= 0.75
	EnemyGrid3D.invalidate()
	_check(_chosen().has(a), "자기 공격 사거리 경계 4유닛")
	foes[0].position.x -= 0.01
	_check(not _chosen().has(a), "공격 사거리 밖의 적")
	foes[0].position.x += 0.76
	hero.on_wall = true
	_check(_chosen().is_empty(), "성벽 위에서 발동 불가")
	hero.on_wall = false
	hero.merc_data.merc_class = CLASS.ROGUE
	_check(_chosen().is_empty(), "전사만 설치")
	hero.merc_data.merc_class = CLASS.WARRIOR
	_check(E.cast(DEF, HERE, 100, 4.0, scene) == 0, "시전자 없는 발동 거부")
	_setup()
	_move_pair(0, -X * 5)
	_check(_chosen() == [allies[1],allies[0]], "반경 10 경계 포함")
	_move_pair(0, -X * 0.01)
	_check(_chosen() == [allies[1]], "10 초과 제외")
	_move_pair(0, X * 5.01)
	allies[0].order_attack(foes[0])
	allies[0]._target = foes[0]
	_check(_chosen().has(allies[0]), "징집 중 실제 교전 허용")
	allies[0].order_attack(foes[1])
	_check(not _chosen().has(allies[0]), "속도가 바뀌기 전에도 먼 적 추격 명령 우선")
	allies[0]._target = foes[1]
	_check(not _chosen().has(allies[0]), "다른 적이 옆에 있어도 지정 대상 추격 중이면 제외")
	allies[0].order_hold()
	_check(_chosen().has(allies[0]), "자리 지키기 명령과 가까이 있는 적")
	allies[0].order_move(HERE + Z * 8)
	_check(not _chosen().has(allies[0]), "징집 이동 명령 제외")
	await _ticks(3)
	_setup(4)
	var gate := GATE.instantiate() as Gate3D
	gate.setup("west")
	gate.position = HERE - X * 2.5
	scene.add_child(gate)
	gate.set_closed()
	await _ticks(3)
	_check(not _chosen().has(allies[0]), "닫힌 문 너머로 신호 차단")
	gate.set_open(true)
	await _ticks(2)
	_check(_chosen().has(allies[0]), "열린 문으로 신호 전달")
	gate.position = HERE - X * 6.54
	gate.set_closed()
	await _ticks(3)
	_check(not _chosen().has(allies[0]), "동료와 적 사이의 닫힌 문도 검사")
	gate.free()
	var wall := StaticBody3D.new()
	wall.collision_layer = CollisionLayers3D.WALL
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.4, 3.0, 0.8)
	var col := CollisionShape3D.new()
	col.shape = shape
	wall.add_child(col)
	wall.position = HERE + Vector3(-2.2,1,0)
	scene.add_child(wall)
	await _ticks(3)
	_check(_chosen() == [allies[1],allies[2],allies[3]], "가까운 동료를 벽이 막으면 네 번째 동료 선택")


func _turns() -> void:
	_setup(1)
	_swing(hero)
	_check(hero.turns.size() == 1 and not hero._skill_cds.has(ID) and target.attempts == [100], "동료 한 명이면 평타 한 번과 군령 대기 없음")
	_check(_order(allies[0]) == null and planted == 0 and _visible(FX._cloth) == 0, "실패 시 무신호·무음")
	_setup(1, "sword_round_cut," + ID)
	_swing(hero)
	_check(hero.last_skill == "회전 베기" and not hero._skill_cds.has(ID), "인원 미달이면 다음 기술을 선택")
	await _ticks(25)
	_check(target.attempts == [125], "대체 기술의 지연 타격 유지")
	_setup(2, ID + ",sword_round_cut")
	_swing(hero)
	_check(hero.last_skill == "회전 베기" and not hero._skill_cds.has(ID), "사용 가능한 상위 기술에 양보")
	await _ticks(25)
	_setup()
	hero.attack_performed.connect(func(_who): allies[1].state = STATE.RETREAT, CONNECT_ONE_SHOT)
	_swing(hero)
	_check(hero.turns.size() == 1 and target.attempts == [100] and planted == 0, "군기 설치 직전 한 명이 후퇴하면 같은 차례 평타")
	_check(not hero._skill_cds.has(ID) and _order(allies[0]) == null, "마지막 재검사 실패는 부분 수신과 대기 없음")
	_setup(4)
	hero.attack_performed.connect(func(_who): allies[1].art_lock = 1.0, CONNECT_ONE_SHOT)
	_swing(hero)
	_check(_order(allies[1]) == null and _order(allies[3]) != null, "설치 순간 행동 불능 대신 네 번째 동료 선택")
	_check(planted == 1 and _visible(FX._stamp) == 3 and _visible(FX._signal) == 3, "선택된 세 명에게만 문장과 신호")
	_check(_order(hero) == null and _visible(FX._cloth) == 1, "시전자 제외와 군기 한 개")
	_setup(3)
	var saved := []
	for i in 3:
		allies[i]._attack_cd = 0.25 + i * 0.54
		allies[i]._skill_cds["axe_hook"] = 4.2 + i
		saved.append([allies[i]._attack_cd, allies[i]._skill_cds.duplicate(), allies[i]._target])
	_swing(hero)
	_check(hero.last_skill == DEF.name and hero._skill_cds.get(ID) == 22.0, "성공 타격부터 기본 재사용 22초")
	_check(target.current_hp == 3000 and target.attempts.is_empty(), "군기 자체의 적 피해 없음")
	for i in 3:
		var a := allies[i]
		var order := _order(a)
		_check(order != null and order.remaining == 2.0 and order.bonus == 0.3, "개별 수신 두 초 %d" % i)
		_check(saved[i] == [a._attack_cd, a._skill_cds, a._target], "공격 대기·기술 대기·표적 유지 %d" % i)
	_check(planted == 1 and impacts == 0 and FX._plant_sound != FX._hit_sound, "설치음만 한 번")
	_swing(hero)
	_check(target.attempts == [100] and planted == 1, "재사용 중 평타로 이어짐")
	_setup(2, "legend")
	var ids := func(v): return v.id
	_check(E.slots_for(hero.merc_data).map(ids) == ["sword_mastery","axe_hook","axe_sunder","arms_focus","axe_rend"], "기존 전사 5칸 보존")
	_check(hero._ground_skill_slots().map(ids) == ["sword_mastery","axe_hook","axe_sunder","arms_focus",ID], "시험 인스턴스 10레벨 슬롯만 대체")
	_swing(hero)
	_check(hero.last_skill == DEF.name and is_equal_approx(hero._skill_cds.get(ID, 0.0),18.7), "기존 무기 집중 보유 시 22초에 0.85배 적용")
	await _ticks(3)


func _consumption() -> void:
	_setup(4)
	_swing(hero)
	for i in 4:
		_swing(allies[i])
		_check(foes[i].attempts == ([130] if i < 3 else [100]), "첫 유효 평타의 위력 %d" % i)
		_check(_order(allies[i]) == null, "후속 문장의 별도 소비 %d" % i)
		_swing(allies[i])
		_check(foes[i].attempts.back() == 100, "두 번째 평타는 정상 %d" % i)
	_check(impacts == 3 and _visible(FX._shock) == 3 and _visible(FX._stamp) == 0, "충격선과 강화 타격음은 수신자별 한 번")
	for mode in ["dodge","block"]:
		_setup()
		_swing(hero)
		var saved := _order(allies[0])
		foes[0].dodge = mode == "dodge"
		foes[0].blocked = mode == "block"
		_swing(allies[0])
		_check(foes[0].attempts == [130] and foes[0].current_hp == 3000 and _order(allies[0]) == saved, mode + " 피해 0이면 군령 보존")
		_check(impacts == 0 and _visible(FX._shock) == 0, mode + " 강화 타격 소리와 선 없음")
		foes[0].dodge = false
		foes[0].blocked = false
		_swing(allies[0])
		_check(foes[0].current_hp == 2870 and _order(allies[0]) == null and impacts == 1, mode + " 같은 틱 다음 실제 적중 강화")
		_check(_order(allies[1]) != null, mode + " 다른 동료의 수신 독립")
	_setup()
	_swing(hero)
	var mate := allies[0]
	var mark := _order(mate)
	mate.kit = "sword_round_cut"
	_swing(mate)
	mate.set_physics_process(true)
	await _ticks(36)
	mate.set_physics_process(false)
	_check(mate.last_skill == "회전 베기" and foes[0].attempts == [125] and mark == _order(mate), "자동 범위 기술은 정상 위력과 문장 유지")
	_check(is_equal_approx(mate._skill_cds["sword_round_cut"],11.4) and mate.art_lock <= 0.0, "기술 재사용과 행동 잠금은 보통 속도로 감소")
	mate._land_hit(foes[0], 73, "", X)
	_check(foes[0].attempts.back() == 73 and mark == _order(mate), "원거리 지연 적중은 비대상")
	mate.merc_data.merc_class = CLASS.ARCHER
	mate.kit = ""
	_swing(mate)
	await _ticks(32)
	_check(foes[0].attempts.back() == 100 and _order(mate) == mark, "실제 투사체 도착 뒤 군령 유지")
	mate.merc_data.merc_class = CLASS.WARRIOR
	_swing(mate)
	_check(foes[0].attempts == [125,73,100,130] and impacts == 1, "자동 기술과 화살 다음 첫 근접 적중만 강화")
	_setup()
	_swing(hero)
	mate = allies[0]
	mate.add_to_group(&"summons_3d")
	_swing(mate)
	_check(foes[0].attempts == [100] and _order(mate) != null, "전달 뒤 소환물 표식에도 군령 비적용")
	mate.remove_from_group(&"summons_3d")
	mate._target = foes[1]
	mate.global_position = foes[1].global_position + X * 3.5
	await process_frame
	await process_frame
	_check(_order(mate).emblem.global_position.is_equal_approx(mate.global_position + Vector3.UP * 0.29), "이동한 수신자 발밑 문장 추적")
	_swing(mate)
	_check(foes[1].attempts == [130] and _order(mate) == null, "신호 반경을 떠나 다른 적을 때려도 유지")
	_setup()
	_swing(hero)
	var another := _merc(HERE + Z * 1.4, CLASS.WARRIOR, ID)
	another._target = target
	hero.state = STATE.RETREAT
	await _ticks(22)
	var left := _order(allies[0]).remaining
	_swing(another)
	_check(not another._skill_cds.has(ID) and planted == 1 and _order(allies[0]).remaining == left, "다른 군기가 기존 신호를 덮거나 갱신하지 않음")
	var extra := []
	for side: float in [-1.0,1.0]:
		var a := _merc(HERE + X * 6.0 * side + Z * 3.0, CLASS.ROGUE)
		a._target = _foe(a.position + Z * 3)
		extra.append(a)
	_swing(another)
	_check(another.last_skill == DEF.name and planted == 2 and _order(extra[0]) != null and _order(extra[1]) != null, "새 군기는 비수신자 두 명에게 전달")
	_check(_order(allies[0]).remaining == left and _order(allies[1]).remaining == left, "이전 신호의 남은 시간 유지")
	await _ticks(101)
	_check(_order(allies[0]) == null and _order(extra[0]) != null, "군기별 수신 시각에서 독립 만료")


func _both() -> void:
	_setup()
	var rogue := _merc(foes[0].position - X * 3.25, CLASS.ROGUE, "dagger_weakness_fracture")
	rogue._target = foes[0]
	_swing(rogue)
	_swing(hero)


func _stacking() -> void:
	_both()
	var a := allies[0]
	var e := foes[0]
	_check(e.attempts == [110] and e.has_node(W.MARK) and _order(a) != null, "실금과 군령 동시 준비")
	e.dodge = true
	_swing(a)
	e.dodge = false
	e.blocked = true
	_swing(a)
	e.blocked = false
	_check(e.attempts == [110,165,165] and e.current_hp == 2890 and impacts == 0, "두 보너스의 합산 시도와 회피·피해 0")
	_check(e.has_node(W.MARK) and _order(a) != null, "실금과 군령 모두 남음")
	a.rune_fx = {"fire":1.0}
	_swing(a)
	var burn := e.get_node_or_null("RuneBurn")
	_check(burn != null and burn.per_second == 25, "불 룬 피해는 합산 전 기본 피해의 25%")
	_check(e.hit_log.size() == 2 and e.current_hp == 2725 and e.attempts.back() == 165, "1.65배를 단 한 번 타격")
	_check(not e.has_node(W.MARK) and _order(a) == null and impacts == 1, "동시 소비와 군령 응답음 한 번")
	_swing(a)
	_check(e.attempts.back() == 100 and impacts == 1, "그 다음 평타는 기본 피해")
	_both()
	foes[0].armor = 0.6
	_swing(allies[0])
	_check(foes[0].attempts == [110,165] and foes[0].hit_log.back()[1] == 99, "합산 피해를 기존 방어 계산에 한 번 전달")
	_both()
	allies[0].merc_data.attack_damage = 13
	_swing(allies[0])
	_check(foes[0].attempts == [110,21], "13에 합산 후 한 번만 반올림")
	_both()
	a = allies[0]
	e = foes[0]
	var right := a.position
	a.position = e.position - X * 3.0
	_swing(a)
	_check(e.attempts.back() == 130 and e.has_node(W.MARK) and _order(a) == null, "반대편 평타에는 군령만 적용")
	a.position = right
	_swing(a)
	_check(e.attempts.back() == 135 and not e.has_node(W.MARK), "방향이 맞은 다음 평타에는 실금만 적용")
	_both()
	e = foes[0]
	e.hit_taken.connect(func(_amount): _swing(allies[0]), CONNECT_ONE_SHOT)
	_swing(allies[0])
	_check(e.attempts == [110,165,100] and impacts == 1 and not e.has_node(W.MARK), "동일 틱 피해 신호 재진입에도 보너스 중복 없음")
	_both()
	foes[0].current_hp = 40
	_swing(allies[0])
	_check(not foes[0].alive and _order(allies[0]) == null and impacts == 1, "마지막 일격에도 군령 소비")
	await _ticks(4)
	_setup()
	_swing(hero)
	a = allies[0]
	a.merc_data.merc_class = CLASS.SWORDSMAN
	MercSprite3D.assign_look(a.merc_data.id, "kardin_blade")
	a._skill_cds = {"c_wave":10.0, "c_execute":10.0, "c_behead":10.0}
	a.set_meta(KardinBlade3D.BONUS_META, true)
	_swing(a)
	_check(foes[0].attempts == [195] and _order(a) == null, "카르딘의 살육 본능 150에 군령 적용")
	await _ticks(14)
	_check(foes[0].attempts == [195,60] and impacts == 1, "검귀의 잔상은 기존 60 유지")
	_setup()
	a = allies[0]
	a.merc_data.merc_class = CLASS.SWORDSMAN
	MercSprite3D.assign_look(a.merc_data.id, "immortal_knight")
	_swing(hero)
	ImmortalKnight3D._counter(a)
	_check(foes[0].attempts == [220] and a._skill_cds.has("k_counter") and impacts == 0 and _order(a) != null, "발테르의 파멸의 반격은 그대로 220, 군령 유지")
	await _ticks(3)


func _cloth() -> MeshInstance3D:
	for n in get_nodes_in_group(&"skill_vfx_3d"):
		if n is MeshInstance3D and n.mesh == FX._cloth:
			return n
	return null


func _clocks() -> void:
	_setup()
	_swing(hero)
	await _ticks(120)
	var order := _order(allies[0])
	_check(order != null and absf(order.remaining - 1.0 / 60.0) < 0.0001, "두 초가 지나기 한 물리 틱 전")
	_swing(allies[0])
	await _ticks(1)
	_check(_order(allies[1]) == null and _visible(FX._stamp) == 0, "정확히 2초가 지난 시점에 만료")
	_swing(allies[1])
	_check(foes[0].attempts == [130] and foes[1].attempts == [100] and impacts == 1, "만료 경계 전후의 피해")
	_setup()
	_swing(hero)
	await _ticks(10)
	order = _order(allies[0])
	var cloth := _cloth()
	if order == null or cloth == null:
		_check(false, "정지 확인에 필요한 수신자와 군기")
		return
	var before := order.remaining
	var age: float = cloth.get_instance_shader_parameter(&"command_age")
	clock.set_time_scale(0.0)
	await _ticks(32)
	_check(paused and order.remaining == before and _visible(FX._stamp) == 2, "전술 정지 중 개인별 지속 시간과 문장 유지")
	_check(cloth.get_instance_shader_parameter(&"command_age") == age and _visible(FX._signal) == 2, "펼쳐지던 군기와 금빛 신호 정지")
	clock.set_time_scale(2.0)
	await _ticks(1)
	var start := order.remaining
	await _ticks(24)
	_check(absf(start - order.remaining - 0.8) < 0.0001, "2배속 24물리 틱은 전술 시간 0.8초")
	_check(is_instance_valid(cloth) and _visible(FX._signal) == 0 and _visible(FX._stamp) == 2, "신호 뒤에는 군기와 문장 유지")
	await _ticks(34)
	_check(_order(allies[0]) == null and not is_instance_valid(cloth) and impacts == 0, "배속 중 군기와 수신 종료, 응답 소리 없음")
	clock.set_time_scale(1.0)
	await _ticks(3)
	_setup()
	_swing(hero)
	var seal := _order(allies[0]).emblem
	hero.queue_free()
	await _ticks(8)
	_check(is_instance_valid(seal) and _order(allies[1]) != null, "시전자가 사라져도 전달된 개인별 군령 유지")
	_swing(allies[0])
	_check(foes[0].attempts == [130] and impacts == 1, "시전자 소실 뒤 강화 발동")
	await _ticks(115)
	_check(_order(allies[1]) == null and not is_instance_valid(seal), "시전자 소실 뒤 미사용 신호만 만료")
	_setup()
	_swing(hero)
	seal = _order(allies[0]).emblem
	allies[0].queue_free()
	allies[1].alive = false
	await _ticks(4)
	_check(not is_instance_valid(seal) and _visible(FX._stamp) == 0 and impacts == 0, "수신자 제거와 사망에서 각자 문장 정리")
	_setup()
	_swing(hero)
	_swing(allies[0])
	var last := _order(allies[1])
	seal = last.emblem
	clock.set_time_scale(0.0)
	scene.queue_free()
	await _ticks(3)
	_check(not is_instance_valid(last) and not is_instance_valid(seal), "정지 중 장면이 사라져도 개인별 수신 정리")
	_check(_visible(FX._stamp) + _visible(FX._signal) + _visible(FX._shock) + _visible(FX._cloth) == 0, "장면 종료 뒤 군기·신호·충격선 없음")
	clock.set_time_scale(1.0)
	await _ticks(3)


func _battle(count: int, active: bool, mixed := false) -> Dictionary:
	_setup(count, ID if active else "", true)
	hero._attack_cd = 0.66
	var delays := [0.89,1.52,2.11,1.86]
	for i in count:
		allies[i]._attack_cd = delays[i]
	if mixed:
		allies[0].kit = "sword_round_cut"
		allies[0].merc_data.attack_interval = 1.03
		allies[0]._attack_cd = 1.1
	for actor in [hero] + allies:
		actor.set_physics_process(true)
	var origin := Engine.get_physics_frames()
	await _ticks(43)
	var sent := _visible(FX._stamp)
	_check(sent == (mini(count,3) if active else 0), "무기 표식에서 선별한 수신 인원 %d" % sent)
	_check(hero.turns.size() == 1 and hero.turns[0].marker and hero.steps > 1, "실제 시전자의 준비와 타격")
	if active:
		_check(hero.turns[0].skill == ID and hero.turns[0].cd == 22.0, "무기 표식에서 군령 재사용 시작")
	if not mixed:
		_check(allies[0].lead >= 0 and allies[0].lead < hero.turns[0].tick and allies[0].turns.is_empty(), "이미 준비하고 있던 첫 평타")
	await _ticks(118)
	var actions := []
	var contacts := []
	var damage := 0
	for i in count:
		for turn in allies[i].turns:
			actions.append([i,turn.lead - origin,turn.tick - origin, turn.skill, turn.cd, turn.interval])
			_check(turn.marker and turn.lead < turn.tick, "실제 수신자 무기 표식 %d" % i)
		for hit in foes[i].hit_log:
			contacts.append([i,hit[0] - origin])
			damage += hit[1]
	_check(_visible(FX._stamp) == 0, "두 초 안에 실제 교전한 문장 정리")
	print("STANDARD_AUTO ", [count,active,mixed,actions,contacts,damage,impacts,3000 - target.current_hp])
	return {"actions":actions, "contacts":contacts, "damage":damage, "replies":impacts,
			"captain":3000 - target.current_hp, "release":hero.turns[0].tick - origin}


func _automatic() -> void:
	for n in [2,3,4,0]:
		var mixed: bool = n == 0
		var count: int = 2 if mixed else n
		var base := await _battle(count, false, mixed)
		var active := await _battle(count, true, mixed)
		var label := "회전 베기 혼합" if mixed else "동료 %d명" % count
		_check(base.release == active.release and base.captain == 100 and active.captain == 0, label + " 전사 평타 한 번 대신 군기 설치")
		_check(base.actions == active.actions and base.contacts == active.contacts, label + " 준비·발동·적중·재사용 시각 전부 일치")
		_check(base.replies == 0 and active.replies == mini(count,3), label + " 실제 응답 인원")
		_check(base.damage == count * 100 + (125 if mixed else 0) and active.damage == base.damage + 30 * mini(count,3), label + " 2초 실제 피해 차이")
		if mixed:
			_check(foes[0].attempts == [125,130] and allies[0].turns[0].skill == "sword_round_cut" and allies[0].turns[1].skill == "", "자동 기술 이후 평타에만 적용")
	_setup(2, ID, true)
	hero._attack_cd = 0.66
	hero.set_physics_process(true)
	await _ticks(34)
	_check(hero.lead >= 0 and not hero._skill_cds.has(ID) and _order(allies[0]) == null, "3D 준비 단계에는 아직 미발동")
	_check(E.cast(DEF, HERE, 100, 4.0, scene, hero) == 0, "무기 표식 전 직접 호출로 설치 불가")
	allies[1].state = STATE.RETREAT
	await _ticks(12)
	_check(target.attempts == [100] and hero.turns.size() == 1 and not hero._skill_cds.has(ID) and planted == 0, "준비 도중 조건 소실 시 원래 타격에서 평타")
	_setup(2, ID, true)
	target.queue_free()
	hero._target = null
	hero.state = STATE.IDLE
	hero.defense_point = HERE
	hero._idle_scan_left = 0.0
	hero.set_physics_process(true)
	await _ticks(37)
	_check(hero.turns.size() == 1 and hero.turns[0].marker and hero.turns[0].skill == ID and _visible(FX._stamp) == 2,
			"직접 공격할 대상이 없는 후방에서도 실제 전사 공격 경로 발동")
	_check(hero.global_position.is_equal_approx(HERE) and hero.steps > 1 and planted == 1, "후방 발동은 이동과 강제 표적 필요 없음")
	_setup(2, ID, true)
	hero._target = null
	target.queue_free()
	hero.state = STATE.IDLE
	hero.defense_point = HERE
	hero._idle_scan_left = 0.0
	hero.set_physics_process(true)
	await _ticks(15)
	allies[0].art_lock = 3.0
	await _ticks(21)
	_check(planted == 0 and not hero._skill_cds.has(ID) and hero._attack_cd == 0.0, "후방 준비 중 인원 미달 시 무소모")
