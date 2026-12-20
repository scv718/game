extends SceneTree

const E := preload("res://scripts/element_skills_3d.gd")
const W := preload("res://scripts/weakness_fracture_3d.gd")
const FX := preload("res://scripts/vfx/skill_weakness_fracture.gd")
const MERC := preload("res://scenes/mercenary_3d.tscn")
const FOE := preload("res://scenes/enemy_3d.tscn")
const GATE := preload("res://scenes/gate_3d.tscn")
const ID := "dagger_weakness_fracture"
const DEF := E.SKILLS.dagger_weakness_fracture
const CLASS := MercenaryData.MercClass
const STATE := MercenaryActor3D.MercState
const HERE := Vector3(8, 0, 8)
const ORIGIN := HERE + Vector3.LEFT * 3.38
const RIGHT := HERE + Vector3.RIGHT * 3.55

class Trial extends MercenaryActor3D:
	var kit := "fracture"
	var steps := 0
	var turns := 0
	var release := -1
	var marker := false
	var release_cd := 0.0

	func _ground_skill_slots() -> Array:
		if kit == "plain":
			return []
		if kit == "unique":
			var slots := super._ground_skill_slots()
			for i in slots.size():
				if slots[i].id == "dagger_interrupt":
					slots[i] = {"id": ID, "def": DEF, "unlock": 10}
			return slots
		if kit == "fallback":
			return [{"id": "dagger_slow", "def": E.SKILLS.dagger_slow}, {"id": ID, "def": DEF}]
		if kit == "higher":
			return [{"id": ID, "def": DEF}, {"id": "dagger_twin", "def": E.SKILLS.dagger_twin}]
		var id := ID if kit == "fracture" else kit
		return [{"id": id, "def": E.SKILLS[id]}]

	func _attack_step() -> void:
		steps += 1
		var ready := _attack_cd <= 0.0
		super._attack_step()
		if ready and _attack_cd > 0:
			turns += 1
			release = Engine.get_physics_frames()
			marker = _model3d != null and _model3d.released_now()
			release_cd = _skill_cds.get(ID, 0.0)


class TrialEnemy extends EnemyActor3D:
	var attempts: Array[int] = []
	var blocked := false
	var dodge := false

	func take_rune_damage(amount: int) -> void:
		attempts.append(amount)
		super.take_rune_damage(amount)

	func take_damage(amount: int) -> void:
		attempts.append(amount)
		if blocked:
			return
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


var field: Node3D
var scene: Node3D
var hero: Trial
var mate: Trial
var enemy: TrialEnemy
var hits: Array
var clock
var checks := 0
var failures := 0
var seq := 0
var clangs := 0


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
	await _ticks(4)
	await _selection()
	await _automatic()
	await _directions()
	await _damage()
	await _excluded_hits()
	await _timing()
	clock.set_time_scale(1.0)
	field.free()
	root.get_node("AudioManager").stop_one_shots()
	await _ticks(8)
	await create_timer(0.1, true, false, true).timeout
	print("WEAKNESS_FRACTURE checks=%d failures=%d" % [checks, failures])
	quit(0 if failures == 0 else 1)


func _sound(node: Node) -> void:
	if node is AudioStreamPlayer and node.stream != null and node.stream == FX._chime:
		clangs += 1


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
	print(("PASS " if ok else "FAIL ") + label)


func _ticks(count: int) -> void:
	for _i in count:
		await physics_frame


func _merc(at: Vector3, role: int, kit := "plain", model := "dagger_shadow_scout") -> Trial:
	seq += 1
	var data := MercenaryData.new("wf_%d" % seq, "연계 시험", role)
	data.max_hp = 1000
	data.level = 10
	data.attack_damage = 100
	data.attack_interval = 6.0
	data.set_meta("grade", "unique")
	MercSprite3D.assign_look(data.id, "dagger_shadow_scout" if kit == "unique" else "wf_trial")
	var actor := MERC.instantiate()
	actor.set_script(Trial)
	actor.kit = kit
	actor.merc_data = data
	actor.model_look = model
	actor.position = at
	scene.add_child(actor)
	actor.set_physics_process(false)
	actor._target = enemy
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
	e.hit_taken.connect(func(amount): hits.append([amount, Engine.get_physics_frames()]))
	EnemyGrid3D.invalidate()
	return e


func _setup(kit := "fracture", models := false) -> void:
	if is_instance_valid(scene):
		scene.free()
	scene = Node3D.new()
	field.add_child(scene)
	hits = []
	clangs = 0
	enemy = _foe(HERE)
	hero = _merc(ORIGIN, CLASS.ROGUE, kit, "rose_sash_duelist" if models else "dagger_shadow_scout")
	mate = _merc(RIGHT, CLASS.WARRIOR, "plain", "shield_bulwark" if models else "dagger_shadow_scout")


func _swing(actor: Trial) -> void:
	actor._attack_cd = 0.0
	actor._attack_step()


func _mark() -> W:
	if not is_instance_valid(enemy):
		return null
	return enemy.get_node_or_null(W.MARK) as W


func _visible(mesh: Mesh) -> int:
	var n := 0
	for node in get_nodes_in_group(&"skill_vfx_3d"):
		if node is MeshInstance3D and node.mesh == mesh and node.is_visible_in_tree():
			n += 1
	return n


func _gate(x: float) -> Gate3D:
	var gate := GATE.instantiate() as Gate3D
	gate.setup("west")
	gate.position = HERE + Vector3.RIGHT * x
	scene.add_child(gate)
	gate.set_closed()
	return gate


func _selection() -> void:
	_setup()
	await _ticks(2)
	_check(DEF.candidate and DEF.tier == "mid" and DEF.tier in E.SLOT_TIERS.unique, "유니크 도적의 중급 후보")
	for table in E.CLASS_LOADOUTS.values():
		for key in table:
			_check(not ID in table[key], "고정 무기 배정 유지 " + str(key))
	_check(W.partner(hero) == mate, "동일 지상 적을 공격하는 근접 용병")
	_check(W.preferred(hero, hero._ground_skill_slots(), {ID: 2.0}) == null, "재사용 중 건너뜀")
	_check(E.cast(DEF, HERE, 100, 4.0, scene) == 0, "시전자 없이 표식 생성 불가")
	_check(E.cast(DEF, HERE, 100, 4.0, scene, mate, enemy) == 0, "도적만 생성 가능")
	for st in [STATE.IDLE, STATE.MOVE_TO_TARGET, STATE.REGROUP, STATE.RETREAT, STATE.RETURN_TO_DEFENSE_ZONE, STATE.DEAD]:
		mate.state = st
		_check(W.partner(hero) == null, "공격 중이 아닌 아군 제외 " + str(STATE.keys()[st]))
	mate.state = STATE.ATTACK
	mate.velocity.x = 2.0
	_check(W.partner(hero) == null, "이동 속도가 남은 아군 제외")
	mate.velocity = Vector3.ZERO
	mate._target = null
	_check(W.partner(hero) == null, "공격 대상 없는 아군 제외")
	var gone := _foe(HERE)
	mate._target = gone
	await _ticks(2)
	gone.queue_free()
	await _ticks(2)
	_check(W.partner(hero) == null, "전투 상태에 남은 제거된 표적 제외")
	mate._target = enemy
	for role in [CLASS.MAGE, CLASS.ARCHER, CLASS.HEALER]:
		mate.merc_data.merc_class = role
		_check(W.partner(hero) == null, "원거리 직업 제외 " + str(CLASS.keys()[role]))
	for role in [CLASS.SWORDSMAN, CLASS.WARRIOR, CLASS.ROGUE, CLASS.LANCER]:
		mate.merc_data.merc_class = role
		_check(W.partner(hero) == mate, "근접 직업 허용 " + str(CLASS.keys()[role]))
	mate.merc_data.merc_class = CLASS.WARRIOR
	mate.alive = false
	_check(W.partner(hero) == null, "사망한 용병 제외")
	mate.alive = true
	mate.position.y = 0.3
	_check(W.partner(hero) == null, "높이가 다른 아군 제외")
	mate.position = RIGHT
	mate.on_wall = true
	_check(W.partner(hero) == null, "성벽의 아군 제외")
	mate.on_wall = false
	hero.on_wall = true
	_check(W.partner(hero) == null, "성벽의 시전자 제외")
	hero.on_wall = false
	enemy.on_wall = true
	_check(W.partner(hero) == null, "성벽의 적 제외")
	enemy.on_wall = false
	enemy._climber = WallClimber3D.new(enemy)
	enemy._climber.phase = WallClimber3D.Phase.CLIMB
	_check(W.partner(hero) == null, "등반 중인 적 제외")
	enemy._climber.free()
	enemy._climber = null
	enemy.alive = false
	_check(W.partner(hero) == null, "죽은 적 제외")
	enemy.alive = true
	mate.position = HERE
	_check(W.partner(hero) == null, "방향을 정할 수 없는 중첩 지점 제외")
	mate.position = HERE + Vector3.RIGHT * 4.05
	_check(W.partner(hero) == null, "처음 접근할 때는 공격 유지 여유 없음")
	mate.position = RIGHT
	hero.position = HERE + Vector3.LEFT * 4.05
	_check(W.partner(hero) == null, "시전자 범위 엄수")
	hero.position = ORIGIN
	var gate := _gate(1.78)
	await _ticks(2)
	_check(W.partner(hero) == null, "아군과 적 사이 닫힌 성문")
	gate.set_open(true)
	await _ticks(2)
	_check(W.partner(hero) == mate, "성문을 연 뒤 재검사")
	gate.position = HERE + Vector3.LEFT * 1.7
	gate.set_closed()
	await _ticks(2)
	_check(W.partner(hero) == null, "도적과 적 사이 닫힌 성문")
	gate.free()
	var wall := StaticBody3D.new()
	wall.collision_layer = CollisionLayers3D.WALL
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.24, 3, 1)
	var col := CollisionShape3D.new()
	col.shape = shape
	wall.add_child(col)
	wall.position = HERE + Vector3(1.5, 1.25, 0)
	scene.add_child(wall)
	await _ticks(2)
	_check(W.partner(hero) == null, "성벽을 가로질러 선택하지 않음")
	var other := _merc(HERE + Vector3.FORWARD * 3.86, CLASS.LANCER)
	_check(W.partner(hero) == other, "가까운 아군의 길이 막히면 다음 용병")
	wall.free()
	await _ticks(2)
	_check(W.partner(hero) == mate, "같은 적을 노린 두 명 중 더 가까운 쪽")
	other.position = HERE + Vector3.FORWARD * 3.55
	var stable := mate if mate.get_instance_id() < other.get_instance_id() else other
	_check(W.partner(hero) == stable, "동거리 인스턴스 순서")
	mate.remove_from_group("mercenaries_3d")
	mate.add_to_group("mercenaries_3d")
	_check(W.partner(hero) == stable, "탐색 순서가 바뀌어도 동일")
	other.free()
	mate.order_attack(enemy)
	_check(W.partner(hero) == null, "공격 명령만 내린 순간은 제외")
	mate._target = enemy
	_check(W.partner(hero) == mate, "징집 공격 활성화 후 유효")
	mate.order_move(RIGHT + Vector3.RIGHT * 10)
	_check(W.partner(hero) == null, "이동 명령으로 표적을 버린 아군 제외")
	await _ticks(2)


func _automatic() -> void:
	_setup()
	mate.free()
	_swing(hero)
	_check(hero.turns == 1 and hero.last_skill == "" and enemy.current_hp == 2900, "도적 혼자일 때 평타")
	_check(_mark() == null and not hero._skill_cds.has(ID), "혼자일 때 표식과 기술 대기 없음")
	_setup("fallback")
	mate.state = STATE.RETREAT
	_swing(hero)
	_check(hero.last_skill == "힘줄 끊기" and hero._skill_cds.has("dagger_slow") and not hero._skill_cds.has(ID),
			"물러나는 동료만 있으면 다음 기술 사용")
	await _ticks(15)
	_check(enemy.current_hp == 2897 and _mark() == null, "대체 기술의 지연 타격 처리")
	_setup("higher")
	_swing(hero)
	_check(hero.last_skill == "쌍날 찌르기" and not hero._skill_cds.has(ID), "사용 가능한 더 높은 칸 우선")
	await _ticks(23)
	_check(enemy.attempts == [75,75], "쌍날 찌르기의 두 번 피해 보존")
	_setup()
	var elsewhere := _foe(HERE + Vector3(-2.8, 0, 2.4))
	var nearer := _merc(elsewhere.position + Vector3.BACK * 1.8, CLASS.SWORDSMAN)
	nearer._target = elsewhere
	var directed := []
	hero.attack_performed.connect(func(target): directed.append(target))
	_swing(hero)
	_check(directed == [elsewhere] and hero._target == enemy and enemy.current_hp == 3000, "아군이 더 가까운 다른 적을 찌르고 기존 명령은 보존")
	_check(elsewhere.current_hp == 2890 and elsewhere.has_node(W.MARK), "선택한 다른 적에게만 첫 피해와 실금")
	var second := _merc(ORIGIN, CLASS.ROGUE, "fracture")
	_swing(second)
	_check(_mark() != null and enemy.current_hp == 2890 and elsewhere.current_hp == 2890, "이미 표시된 적을 건너뛰고 남은 쌍 선택")
	_setup()
	_swing(hero)
	var mark := _mark()
	_check(hero.last_skill == DEF.name and hero.release_cd == 10.0, "기존 공격 차례에 단검 사용과 10초 대기")
	_check(hero._sprite != null and hero._sprite.frame == SwordArts3D.THRUST_FRAME, "루카의 기존 단검 찌르기 프레임과 일치")
	_check(enemy.attempts == [110] and enemy.current_hp == 2890 and mark != null, "단검 1.10배 한 번과 표식")
	if mark == null:
		return
	_check(mark.direction.is_equal_approx(Vector3.RIGHT) and is_equal_approx(mark.remaining, 2.4), "연계할 아군 쪽 월드 축과 2.4초")
	_check(_visible(FX._seam) == 1 and clangs == 0, "적 한쪽의 선 하나만 표시")
	_check(W.partner(hero) == null, "도중에 표식을 덮을 수 없음")
	var next := _merc(ORIGIN, CLASS.ROGUE, "fracture")
	await _ticks(8)
	var saved := mark.remaining
	_swing(next)
	_check(_mark() == mark and _mark().remaining == saved and not next._skill_cds.has(ID), "동일 적 중복 시도는 방향·시간 유지, 새 대기 없음")
	_check(enemy.attempts == [110,100], "두 번째 도적은 반대 방향 평타 한 번")
	_setup("unique")
	var ids := func(v): return v.id
	_check(E.slots_for(hero.merc_data).map(ids) == ["sword_mastery","dagger_twin","dagger_slow","arms_focus","dagger_interrupt"], "루카의 원래 다섯 칸")
	_check(hero._ground_skill_slots().map(ids) == ["sword_mastery","dagger_twin","dagger_slow","arms_focus",ID], "시험 유니크 Lv10 칸만 교체")
	hero.merc_data.level = 7
	_check(not hero._ground_skill_slots().map(ids).has(ID), "시험 칸에도 레벨 제한 적용")
	hero.merc_data.level = 10
	_swing(hero)
	_check(hero.last_skill == DEF.name and enemy.current_hp == 2879 and is_equal_approx(hero.release_cd,8.5),
			"유니크 시험의 기존 무기 숙련·집중 적용 121과 8.5초")
	_setup("fracture", true)
	for a in [hero, mate]:
		a.state = STATE.IDLE
		a._target = null
		a._attack_cd = 0.64 if a == hero else 1.67
		a.set_physics_process(true)
	_check(E.cast(DEF, hero.position, 100, 4.0, scene, hero, enemy) == 0, "모델 타격 표식 전에 직접 단검 피해 불가")
	await _ticks(30)
	_check(hero.steps > 0 and mate.steps > 0 and hero._focus_target == null and mate._focus_target == null, "양쪽 모두 실제 지상 자동 공격")
	_check(hero._target == enemy and mate._target == enemy and hits.is_empty() and not hero._skill_cds.has(ID), "같은 표적 자동 선택, 타격 전 피해와 대기 없음")
	await _ticks(22)
	_check(hero.turns == 1 and hero.marker and hero.last_skill == DEF.name and hero.release_cd == 10.0, "3D 단검 표식에 발동")
	_check(hits == [[110, hero.release]] and _mark() != null, "단검 피해와 3D 표식이 같은 물리 틱")
	await _ticks(68)
	print("FRACTURE_AUTO ", hero.release, " ", mate.release, " hits=",hits)
	_check(mate.turns == 1 and mate.marker and hits == [[110,hero.release],[135,mate.release]], "후속 근접 평타의 3D 타격 때 135 한 번")
	_check(_mark() == null and clangs == 1 and enemy.current_hp == 2755, "자동 공격 시 실제 체력과 실금 소모 및 파열음")
	await _ticks(22)
	_check(_visible(FX._seam) == 0 and _visible(FX._split) == 0, "후속 연출 정리")


func _directions() -> void:
	_setup()
	_swing(hero)
	var mark := _mark()
	if mark == null:
		_check(false, "방향 시험 표식 생성")
		return
	await process_frame
	await process_frame
	var p := mark.stroke.global_position
	var b := mark.stroke.global_basis
	var axis := mark.direction
	enemy.rotation_degrees.y += 117
	enemy.position += Vector3.BACK * 1.68
	await process_frame
	await process_frame
	_check(mark.direction == axis and mark.stroke.global_basis.x.is_equal_approx(b.x), "몸을 돌려도 표식 축이 월드 방향 유지")
	_check(mark.stroke.global_position.is_equal_approx(p + Vector3.BACK * 1.68), "이동한 적의 중심을 따라가는 실금")
	mate.position = enemy.position + Vector3.LEFT * 3
	_swing(mate)
	_check(_mark() == mark and enemy.attempts == [110,100] and clangs == 0, "선택된 아군이 반대편으로 가면 기본 피해와 표식 유지")
	var third := _merc(enemy.position + Vector3.RIGHT * 3, CLASS.LANCER)
	_swing(third)
	_check(_mark() == null and enemy.attempts == [110,100,135] and clangs == 1, "같은 방향의 다른 근접 아군도 소모 가능")
	_check(_visible(FX._split) == 1 and _visible(FX._seam) == 0, "실금이 사라지며 쪼개지는 연출 한 번")
	for angle: float in [-180.0,-90.0,-55.1,-55.0,-54.9,0.0,54.9,55.0,55.1,90.0,180.0]:
		_setup()
		_swing(hero)
		mate.position = HERE + Vector3.RIGHT.rotated(Vector3.UP,deg_to_rad(angle)) * 3.35
		_swing(mate)
		var yes := absf(angle) <= 55.0
		_check(enemy.attempts.back() == (135 if yes else 100) and (_mark() == null) == yes and clangs == int(yes),
				"좌우 55도 경계 %s" % angle)
	_setup()
	_swing(hero)
	var door := _gate(1.83)
	await _ticks(2)
	_swing(mate)
	_check(_mark() != null and enemy.attempts.back() == 100, "도중에 닫힌 성문 너머에서 강화하지 않음")
	door.set_open(true)
	await _ticks(2)
	_swing(mate)
	_check(_mark() == null and enemy.attempts.back() == 135, "성문을 다시 열면 남아 있던 실금 사용")
	_setup()
	_swing(hero)
	mate.position = HERE + Vector3.RIGHT * 4.4
	_swing(mate)
	_check(_mark() != null and enemy.attempts.back() == 100, "사거리에 진입하지 않은 용병은 범위 밖에서 연계 불가")
	mate.position = RIGHT
	mate.on_wall = true
	_swing(mate)
	_check(_mark() != null and enemy.attempts.back() == 100, "벽 위에서 때리면 표식 보존")
	mate.on_wall = false
	mate.position.y = 0.4
	_swing(mate)
	_check(_mark() != null and enemy.attempts.back() == 100, "높이 차가 생기면 표식 보존")
	mate.position = RIGHT
	_swing(mate)
	_check(_mark() == null and clangs == 1, "다시 지상 같은 높이에서 유효")
	_setup()
	_check(mate._in_attack_range(), "기존 평타 사거리 진입")
	mate.position = HERE + Vector3.RIGHT * 4.4
	_check(mate._in_attack_range() and W.partner(hero) == mate, "기존 평타가 계속 닿으면 연계 가능")
	_swing(hero)
	_swing(mate)
	_check(_mark() == null and enemy.attempts == [110,135], "유지 사거리 내 평타도 강화")
	mate.position = HERE + Vector3.RIGHT * 5.25
	_check(W.partner(hero) == null and not mate._in_attack_range(), "대상을 놓친 거리에서는 연계 불가")


func _damage() -> void:
	for mode in ["dodge", "block", "kill"]:
		_setup()
		if mode == "kill":
			enemy.current_hp = 14
		enemy.dodge = mode == "dodge"
		enemy.blocked = mode == "block"
		_swing(hero)
		_check(_mark() == null and clangs == 0 and _visible(FX._seam) == 0, mode + " 단검 피해 실패 또는 처치에는 실금 없음")
		_check(hero.release_cd == 10.0 and hero.last_skill == DEF.name and enemy.attempts == [110], mode + " 단검 실행은 사용으로 처리")
		_check((not enemy.alive and hits.size() == 1) if mode == "kill" else (hits.is_empty() and enemy.current_hp == 3000), mode + " 단검 체력 검증")
	for mode in ["dodge", "block"]:
		_setup()
		_swing(hero)
		var mark := _mark()
		enemy.dodge = mode == "dodge"
		enemy.blocked = mode == "block"
		_swing(mate)
		_check(_mark() == mark and enemy.current_hp == 2890 and hits.size() == 1 and clangs == 0, mode + " 후속 무피해는 실금 유지")
		enemy.dodge = false
		enemy.blocked = false
		var other := _merc(RIGHT, CLASS.ROGUE)
		_swing(other)
		_check(enemy.current_hp == 2755 and _mark() == null and clangs == 1, mode + " 직후 같은 틱 첫 유효 평타 135")
		_swing(mate)
		_check(enemy.current_hp == 2655 and enemy.attempts == [110,135,135,100] and clangs == 1, mode + " 이미 소모한 뒤에는 원래 피해")
	_setup()
	_swing(hero)
	var another := _merc(RIGHT, CLASS.SWORDSMAN)
	another.merc_data.attack_damage = 60
	_swing(another)
	_swing(mate)
	_check(enemy.attempts == [110,81,100] and hits[1][1] == hits[2][1], "물리 한 틱에 겹친 서로 다른 공격력 중 첫 평타만 강화")
	_check(_mark() == null and clangs == 1 and _visible(FX._split) == 1, "중복 소리·파열 없음")
	_setup()
	_swing(hero)
	var nested := _merc(RIGHT, CLASS.SWORDSMAN)
	enemy.hit_taken.connect(func(_n): _swing(nested), CONNECT_ONE_SHOT)
	_swing(mate)
	_check(enemy.attempts == [110,135,100] and clangs == 1, "피격 도중 다른 타격이 발생해도 중복 증폭 없음")
	_setup()
	enemy.armor = 0.6
	_swing(hero)
	_check(hits[0][0] == 66 and enemy.attempts[0] == 110 and _mark() != null, "단검 방어 적용")
	_swing(mate)
	_check(hits[1][0] == 81 and enemy.attempts[1] == 135 and _mark() == null, "방어 계산 전에 1.35배")
	_setup()
	enemy.armor = 0.6
	_swing(hero)
	var breaker := _merc(HERE + Vector3.RIGHT * 3.2, CLASS.WARRIOR, "axe_sunder")
	_swing(breaker)
	await _ticks(23)
	_check(breaker.last_skill == "갑주 깨기" and enemy._armor_exposure != null and _mark() != null, "갑주 깨기와 실금 공존")
	_check(hits.size() == 2 and clangs == 0 and enemy.attempts[1] == 142, "갑주 깨기 자체는 실금 소모 안 함")
	_swing(mate)
	_check(hits.back()[0] == 116 and _mark() == null and enemy._armor_exposure.time_left > 0.0, "갑주 노출 방어율 0.86으로 강화 평타 계산")
	_swing(mate)
	_check(hits.back()[0] == 86 and enemy.armor == 0.6, "다음 공격은 갑주 노출만 지속")
	_setup()
	_swing(hero)
	enemy.current_hp = 40
	_swing(mate)
	_check(not enemy.alive and clangs == 1 and _mark() == null and enemy.attempts.back() == 135, "처치한 후속 평타도 파열은 한 번")
	await _ticks(4)


func _excluded_hits() -> void:
	_setup()
	_swing(hero)
	hero.position = HERE + Vector3.RIGHT * 3.45
	_swing(hero)
	_check(enemy.attempts == [110,100] and _mark() != null and clangs == 0, "방향이 맞아도 시전자 자신의 평타는 제외")
	mate._land_hit(enemy, 91, "", Vector3.LEFT)
	_check(enemy.attempts.back() == 91 and _mark() != null, "공용 원거리 지연 적중은 소모하지 않음")
	var bow := _merc(HERE + Vector3.RIGHT * 9.0, CLASS.ARCHER)
	_swing(bow)
	_check(enemy.attempts.size() == 3 and _mark() != null, "화살 발사 시 실금 유지")
	await _ticks(35)
	_check(bow.turns == 1 and enemy.attempts == [110,100,91,100] and _mark() != null, "표시 방향에서 날아온 실제 원거리 평타도 유지")
	var area := _merc(RIGHT, CLASS.WARRIOR, "sword_round_cut")
	_swing(area)
	await _ticks(27)
	_check(area.last_skill == "회전 베기" and enemy.attempts.back() == 125 and _mark() != null, "근접 아군의 지연 범위 공격 제외")
	E._burn(enemy, 7, 1.0)
	await _ticks(66)
	_check(enemy.attempts.back() == 7 and _mark() != null and clangs == 0, "다른 기술의 화상 틱에는 잔존")
	_swing(mate)
	_check(enemy.attempts.back() == 135 and _mark() == null and clangs == 1, "여러 비대상 피해가 끝난 뒤 적중 한 번")
	_setup()
	_swing(hero)
	hero.position = HERE + Vector3.RIGHT * 3.45
	hero.kit = "sword_round_cut"
	_swing(hero)
	await _ticks(27)
	_check(hero.last_skill == "회전 베기" and enemy.attempts == [110,125] and _mark() != null and clangs == 0,
			"표시된 쪽에서 시전자가 범위 기술을 맞혀도 실금 유지")
	_swing(mate)
	_check(enemy.attempts.back() == 135 and _mark() == null and clangs == 1, "시전자 범위 기술 다음 아군 평타 강화")
	_setup()
	_swing(hero)
	var twin := _merc(RIGHT, CLASS.ROGUE, "dagger_twin")
	_swing(twin)
	await _ticks(22)
	_check(enemy.attempts == [110,75,75] and _mark() != null, "연속 단검의 첫 공격과 지연 후속타는 남김")
	var adjacent := _foe(HERE + Vector3.FORWARD * 2.0)
	Runes3D.on_hit({"sandstorm":1.0}, mate, adjacent, 100)
	_check(enemy.attempts.back() == 35 and _mark() != null, "모래 폭풍 룬의 범위 피해 제외")
	mate.rune_fx = {"fire":1.0}
	_swing(mate)
	var burn := enemy.get_node_or_null("RuneBurn")
	_check(burn != null and burn.per_second == 25 and enemy.attempts.back() == 135, "불 룬의 기준은 강화 전 원래 평타 100")
	_setup()
	_swing(hero)
	var kardin := _merc(RIGHT, CLASS.SWORDSMAN)
	kardin.merc_data.set_meta("grade", "legendary")
	MercSprite3D.assign_look(kardin.merc_data.id, "kardin_blade")
	kardin._skill_cds = {"c_wave":10.0, "c_execute":10.0, "c_behead":10.0}
	kardin.set_meta(KardinBlade3D.BONUS_META, true)
	_swing(kardin)
	_check(enemy.attempts.back() == 203 and _mark() == null and clangs == 1, "살육 본능 150에 실금 1.35배 반올림 적용")
	var rogue2 := _merc(ORIGIN, CLASS.ROGUE, "fracture")
	_swing(rogue2)
	_check(_mark() != null and _mark().source_id == rogue2.get_instance_id(), "소모 직후 새 단검은 다른 실금 생성 가능")
	await _ticks(14)
	_check(enemy.attempts == [110,203,110,60] and _mark() != null and clangs == 1, "검귀의 잔상은 기존 60 피해로 새 실금을 보존")
	_setup()
	_swing(hero)
	var left := _foe(HERE + Vector3.FORWARD * 5)
	mate._target = left
	mate.position = left.position + Vector3.RIGHT * 3
	_swing(mate)
	_check(left.current_hp == 2900 and _mark() != null and enemy.current_hp == 2890, "다른 적의 평타에는 해당 적 실금만 검사")
	await _ticks(2)


func _timing() -> void:
	_setup()
	_swing(hero)
	var mark := _mark()
	if mark == null:
		_check(false, "실금 시간 시험 준비")
		return
	await _ticks(144)
	_check(_mark() == mark and absf(mark.remaining - 1.0 / 60.0) < 0.0001, "마지막 물리 틱까지 2.4초 유지")
	await _ticks(1)
	_check(_mark() == null and clangs == 0 and _visible(FX._seam) == 0 and _visible(FX._split) == 0, "2.4초 만료는 파열음·추가 피해 없이 소멸")
	_swing(mate)
	_check(enemy.attempts == [110,100] and W.partner(hero) == mate, "만료 후 원래 평타와 새 표식 자리 복구")
	_setup()
	_swing(hero)
	await _ticks(19)
	mark = _mark()
	var before := mark.remaining
	var health := enemy.current_hp
	clock.set_time_scale(0.0)
	await _ticks(32)
	_check(paused and clock.get_time_scale() == 0.0 and mark.remaining == before, "전술 정지 중 남은 시간 유지")
	_check(_visible(FX._seam) == 1 and enemy.current_hp == health and clangs == 0, "정지 중 화면과 체력 유지")
	clock.set_time_scale(2.0)
	await _ticks(1)
	var start := mark.remaining
	await _ticks(24)
	_check(absf(start - mark.remaining - 0.8) < 0.0001, "2배속에서 24물리 틱은 0.8초")
	await _ticks(37)
	_check(_mark() != null, "2배속 만료 직전")
	await _ticks(3)
	_check(_mark() == null and clangs == 0 and enemy.current_hp == health, "2배속 만료 처리")
	clock.set_time_scale(1.0)
	await _ticks(3)
	_setup()
	_swing(hero)
	var visual := _mark().stroke
	enemy.queue_free()
	await _ticks(4)
	_check(not is_instance_valid(visual) and clangs == 0, "적이 사라지면 연결된 실금 정리")
	_setup()
	_swing(hero)
	hero.queue_free()
	mate.queue_free()
	await _ticks(4)
	var relief := _merc(RIGHT, CLASS.WARRIOR)
	_swing(relief)
	_check(_mark() == null and enemy.attempts == [110,135] and clangs == 1, "시전자와 처음 동료가 사라져도 고정 방향의 새 아군이 연계")
	_setup()
	_swing(hero)
	scene.queue_free()
	await _ticks(6)
	_check(_visible(FX._seam) == 0 and _visible(FX._split) == 0 and hits.size() == 1 and clangs == 0,
			"실금 유지 중 장면 종료 때 지연 피해와 소리 없음")
	_setup()
	_swing(hero)
	_swing(mate)
	scene.queue_free()
	await _ticks(30)
	_check(_visible(FX._seam) == 0 and _visible(FX._split) == 0 and hits.size() == 2 and clangs == 1,
			"파열 도중 장면 제거로 연출 정리")
	_check(FX.chime().get_length() > 0.2 and FX.chime().get_length() < 0.3 and FX.chime().data.size() == 11760,
			"짧은 금속 파열음 생성과 재사용")
