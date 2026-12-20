extends SceneTree

## 시험 인스턴스의 장착 칸만 바꾸고 시전·피해·이동은 본편 경로를 사용한다.
const E := preload("res://scripts/element_skills_3d.gd")
const WB := preload("res://scripts/weight_break_3d.gd")
const MERC := preload("res://scenes/mercenary_3d.tscn")
const FOE := preload("res://scenes/enemy_3d.tscn")
const GATE := preload("res://scenes/gate_3d.tscn")
const C := MercenaryData.MercClass
const M := MercenaryActor3D.MercState
const R := MonsterRoles3D.Role
const S := EnemyActor3D.EnemyState
const ZONE := MercenaryData.DefenseZone
const ID := "axe_weight_break"
const DEF := E.SKILLS.axe_weight_break
const HOME := Vector3(20, 0, 10)
const X := Vector3.RIGHT
const Z := Vector3.BACK
const Y := Vector3.UP
const AT := HOME - Z * 3.68

class Trial extends MercenaryActor3D:
	var slots: Array
	var turns := []
	var step_count := 0

	func _ground_skill_slots() -> Array:
		var out := []
		for id in slots:
			out.append({"id": id, "def": E.SKILLS[id], "unlock": 5})
		return out

	func _attack_step() -> void:
		step_count += 1
		var prior := _attack_cd
		super._attack_step()
		if _attack_cd > prior:
			turns.append([Engine.get_physics_frames(), last_skill, _model3d.released_now(),
					_model3d._player.current_animation, float(_skill_cds.get(ID, 0.0))])


var world: Node3D
var arena: Node3D
var clock: Node
var hero: Trial
var foe: EnemyActor3D
var checks := 0
var failures := 0
var release := []
var effects := []
var hits := []
var enemy_hits := []
var start: int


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
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 60.0
	cam.position = HOME + Vector3(35, 35, 0)
	cam.rotation_degrees = Vector3(-45, 90, 0)
	world.add_child(cam)
	node_added.connect(_added)
	await _ticks(3)
	await _automatic()
	await _selection()
	await _barriers()
	await _interrupt()
	await _command()
	await _preserve()
	await _tactical()
	await _removal()
	await _live()
	await _crowded()
	clock.set_time_scale(1.0)
	world.free()
	root.get_node(^"AudioManager").stop_all()
	await _ticks(8)
	print("WEIGHT_BREAK checks=%d failures=%d" % [checks, failures])
	quit(0 if failures == 0 else 1)


func _added(n: Node) -> void:
	if n.name.begins_with("Weight"):
		effects.append([str(n.name), Engine.get_physics_frames() - start])


func _count(label: String) -> int:
	return effects.filter(func(v): return v[0].begins_with(label)).size()


func _box(position: Vector3, size: Vector3, layer: int) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.collision_layer = layer
	b.collision_mask = 0
	var shape := CollisionShape3D.new()
	var mesh := BoxShape3D.new()
	mesh.size = size
	shape.shape = mesh
	b.add_child(shape)
	b.position = position
	arena.add_child(b)
	return b


func _ally(at: Vector3, trial := false, look := "shortwand_elven_mage") -> MercenaryActor3D:
	var data := MercenaryData.new("test_weight_" + str(at), "시험 전사", C.WARRIOR)
	data.set_defense_zone(ZONE.WEST)
	data.level = 5
	data.set_meta("grade", "unique")
	data.max_hp = 2000
	data.attack_damage = 100
	data.attack_interval = 1.6
	MercSprite3D.assign_look(data.id, "trial_warrior")
	var a := MERC.instantiate() as MercenaryActor3D
	if trial:
		a.set_script(Trial)
	a.merc_data = data
	a.model_look = look
	a.position = at
	arena.add_child(a)
	a.set_physics_process(false)
	a.defense_point = at
	return a


func _enemy(point: Vector3, role := R.CHARGER, charge := true) -> EnemyActor3D:
	var e := FOE.instantiate() as EnemyActor3D
	e.records_death = false
	MonsterRoles3D.apply(e, role)
	e.max_hp = 1000
	e.attack_damage = 40
	e.move_speed = 5.0
	e.attack_interval = 1.0
	e.position = point
	arena.add_child(e)
	e.set_physics_process(false)
	e._target = hero
	e.state = S.MOVE
	e._attack_cd = 0.0
	e._slice = 0
	if charge:
		e.start_charge(8.0, 1.2, 1.1)
	e._tick_role(0.0)
	e.velocity = Z * e.move_speed
	e.hit_taken.connect(func(amount): hits.append([Engine.get_physics_frames() - start, e.get_instance_id(), amount]))
	EnemyGrid3D.invalidate()
	return e


func _setup(slots := [ID], look := "shortwand_elven_mage", floor_half := 20.0) -> void:
	if is_instance_valid(arena):
		arena.free()
	arena = Node3D.new()
	world.add_child(arena)
	release = []
	effects = []
	hits = []
	enemy_hits = []
	start = Engine.get_physics_frames()
	_box(HOME - Y * 0.25, Vector3(floor_half * 2.0, 0.5, 40.0), CollisionLayers3D.GROUND)
	hero = _ally(HOME, true, look) as Trial
	hero.slots = slots
	foe = _enemy(AT)
	hero._target = foe
	hero.state = M.ATTACK
	hero._attack_cd = 0.0
	hero.attack_performed.connect(func(t): release.append([Engine.get_physics_frames() - start, t]))
	hero.hit_taken.connect(func(n): enemy_hits.append([Engine.get_physics_frames() - start, n]))


func _turn(delay := 0.0) -> void:
	var count := hero.turns.size()
	hero._attack_cd = delay
	hero.set_physics_process(true)
	for i in 65:
		await physics_frame
		if hero.turns.size() > count:
			break
	hero.set_physics_process(false)


func _automatic() -> void:
	_check(DEF.candidate and DEF.tier == "mid" and DEF.name == "무게 꺾기", "미배정 유니크 전사 후보")
	var plain_tick := 0
	for kit: Array in [[], [ID]]:
		_setup(kit)
		var next := _enemy(AT + X * 2.0)
		var original := hero.defense_point
		await _ticks(2)
		_check(foe.attack_damage == 44 and is_equal_approx(foe.move_speed, 6.0), "돌격 중 이동 1.2배와 공격 1.1배")
		_check(E.cast(DEF, HOME, 100, 4.0, arena, hero, foe) == 0, "표식 전 강제 호출 제외")
		await _turn(0.42)
		print("WEIGHT AUTO ", [kit, hero.turns, hits, effects, foe.position, foe.is_charging()])
		_check(hero.step_count > 1 and hero.turns.size() == 1 and hero.turns[0][2], "본편 공격 차례와 실제 무기 표식")
		_check(release.size() == 1 and release[0][1] == foe and hits.size() == 1 and release[0][0] == hits[0][0], "공격 신호와 피해가 같은 틱")
		_check(hero.defense_point == original and hero._target == foe and foe._target == hero, "방어 위치와 원래 쌍방 표적 유지")
		if kit.is_empty():
			plain_tick = release[0][0] if not release.is_empty() else -1
			_check(foe.current_hp == 900 and foe.is_charging() and foe.attack_damage == 44, "평타는 돌격을 유지")
			_check(effects.is_empty(), "미장착 준비와 타격 연출 없음")
		else:
			_check(not release.is_empty() and release[0][0] == plain_tick, "평타 차례 시점 그대로 사용")
			_check(not hero.turns.is_empty() and hero.turns[0][1] == DEF.name and hero.turns[0][4] == 12.0, "표식에 무게 꺾기와 12초 대기")
			_check(foe.current_hp == 880 and not foe.is_charging(), "1.20배 타격과 돌격 해제")
			_check(foe.attack_damage == 40 and is_equal_approx(foe.move_speed, 5.0), "즉시 두 배율 해제")
			_check(_count("WeightRead") == 1 and _count("WeightBreak") == 1, "낮은 준비와 잔광 절단 한 번씩")
			_check(_count("WeightDeflection") == 1 and _count("WeightDust") == 0, "이동 전에는 먼지 없음")
			await _ticks(15)
			var shift := foe.position - AT
			print("WEIGHT MOVE ", [shift, effects, foe._weight_shift])
			_check(is_equal_approx(shift.length(), 1.4) and absf(shift.dot(Z)) < 0.0001, "돌격 측면 1.4유닛")
			_check(_count("WeightDust") > 0 and not is_instance_valid(foe._weight_shift), "이동 때 먼지와 비껴내기 종료")
		_check(next.is_charging() and next.current_hp == 1000 and next.attack_damage == 44 and next.move_speed == 6.0, "옆 돌격병은 무피해와 원래 돌격 배율")
		foe.position = HOME - Z * 3.0
		foe.state = S.ATTACK
		foe._tick_attack(1.0 / 60.0)
		_check(enemy_hits.size() == 1 and enemy_hits[0][1] == (44 if kit.is_empty() else 40), "같은 적이 주는 첫 실제 근접 피해")


func _selection() -> void:
	_setup()
	await _ticks(2)
	_check(WB._choose(hero) == foe, "정상 돌격과 본인 방향")
	foe.velocity = Vector3.ZERO
	foe.state = S.ATTACK
	_check(WB._choose(hero) == null, "이미 붙어서 멈춘 적 제외")
	foe.state = S.MOVE
	for dir: Vector3 in [X, -Z, Vector3(0.6, 0, 0.8)]:
		foe.velocity = dir * 6.0
		_check(WB._choose(hero) == null, "횡이동·후퇴·빗겨가는 돌격 제외 " + str(dir))
	foe.velocity = Z * 6.0
	foe.position = HOME - Z * 4.05
	_check(WB._choose(hero) == null, "평타 유지 여유 거리에는 새 대상 없음")
	foe.position = AT + Y * 0.22
	_check(WB._choose(hero) == null, "다른 높이 제외")
	foe.position = AT
	foe.on_wall = true
	_check(WB._choose(hero) == null, "성벽 위의 적 제외")
	foe.on_wall = false
	foe._climber = WallClimber3D.new(foe)
	for phase in [WallClimber3D.Phase.CLIMB, WallClimber3D.Phase.TOP]:
		foe._climber.phase = phase
		_check(WB._choose(hero) == null, "등반·성벽 도착 제외 " + str(phase))
	foe._climber.free()
	foe._climber = null
	for role in [R.BOSS, R.COMMANDER, R.RANGED, R.SIEGE, R.SUPPORT]:
		foe.role = role
		_check(WB._choose(hero) == null, "역할 제외 " + str(R.keys()[role]))
	foe.role = R.CHARGER
	for tier in ["elite", "boss"]:
		foe.set_meta(&"tier", tier)
		_check(WB._choose(hero) == null, "일반 역할이어도 등급 제외 " + tier)
	foe.set_meta(&"tier", "common")
	foe.set_eclipse_rate(654, 0.0)
	_check(WB._choose(hero) == null, "이동 정지 대상 제외")
	foe.set_eclipse_rate(654, 1.0)
	foe.velocity = Z * 6.0
	foe.end_charge()
	_check(WB._choose(hero) == null, "가속 없는 일반 이동 제외")
	await _turn()
	_check(foe.current_hp == 900 and hero._skill_cds.get(ID, 0.0) == 0.0, "유효 후보 없으면 같은 차례 평타")
	_setup(["sword_shield_push", ID])
	foe.end_charge()
	await _ticks(2)
	await _turn()
	_check(hero.last_skill == E.SKILLS.sword_shield_push.name and not hero._skill_cds.has(ID), "다음 유효 기술로 양보")
	await _ticks(20)
	_setup()
	var other := _enemy(HOME - Z * 3.31)
	await _ticks(2)
	_check(WB._choose(hero) == other, "원래 표적보다 가까이 달려든 적 선택")
	other.position = AT + X * 0.51
	foe.position = AT - X * 0.51
	EnemyGrid3D.invalidate()
	var first := foe if foe.get_instance_id() < other.get_instance_id() else other
	_check(WB._choose(hero) == first, "동거리 개체 번호 순")
	arena.move_child(other, 0)
	EnemyGrid3D.invalidate()
	_check(WB._choose(hero) == first, "순회 순서가 바뀌어도 동률 유지")
	foe.position = AT
	other.position = HOME - Z * 3.31
	await _turn()
	_check(release.size() == 1 and release[0][1] == other and hero._target == foe, "이번 무기만 더 가까운 후보를 공격")
	_check(foe.current_hp == 1000 and foe.is_charging() and other.current_hp == 880 and not other.is_charging(), "선두 한 명만 차단")
	_setup()
	foe.position = HOME - X * 2.65 - Z * 2.6
	await _ticks(2)
	_check(WB._choose(hero) == null, "내 옆의 빈 길로 접근하면 제외")
	var ally := _ally(HOME - X * 2.65)
	ally.merc_data.set_defense_zone(ZONE.EAST)
	_check(WB._choose(hero) == null, "다른 방어 구역 제외")
	ally.merc_data.set_defense_zone(ZONE.WEST)
	ally.state = M.RETREAT
	_check(WB._choose(hero) == null, "후퇴 중인 아군 제외")
	ally.state = M.IDLE
	ally.on_wall = true
	_check(WB._choose(hero) == null, "성벽 위 아군 제외")
	ally.on_wall = false
	ally.position.z += 2.2
	_check(WB._choose(hero) == null, "전열 뒤쪽의 아군 제외")
	ally.position.z = HOME.z
	_check(WB._choose(hero) == foe, "같은 전열의 아군 방향 선택")
	hero.on_wall = true
	_check(WB.preferred(hero, hero._ground_skill_slots(), 0.0) == null, "지상 전사만 발동")
	hero.on_wall = false
	await _turn()
	var prior := foe.position
	await _ticks(11)
	_check(foe.current_hp == 880 and foe.position.x < prior.x - 1.39 and foe.position.distance_to(ally.position) > prior.distance_to(ally.position), "아군 둘과의 최소 거리를 더 벌리는 쪽으로 비껴냄")


func _barriers() -> void:
	for sides in [1, 2, 3]:
		_setup()
		for sign_x: int in [-1, 1]:
			if sign_x == 1 and sides == 1:
				continue
			var gap := 0.63 if sides == 3 and sign_x == -1 else 0.003
			_box(AT + Y * 1.4 + X * (1.25 + gap) * sign_x, Vector3(0.5, 3.0, 5.0), CollisionLayers3D.WALL)
		await _ticks(2)
		await _turn()
		_check(foe.current_hp == 880 and not foe.is_charging() and hero._skill_cds.get(ID) == 12.0, "밀 공간과 관계없이 피해와 단일 돌격 종료 " + str(sides))
		await _ticks(12)
		var moved := foe.position - AT
		print("WEIGHT WALL ", [sides, moved, effects])
		match sides:
			1:
				_check(moved.is_equal_approx(X * 1.4), "한쪽 차단 시 열린 쪽으로 이동")
			2:
				_check(moved.is_zero_approx() and _count("WeightContact") == 1, "양쪽 막힘은 제자리 접촉")
				_check(_count("WeightDust") + _count("WeightDeflection") + _count("WeightBreak") == 0, "막힌 자리에는 먼지와 분리 연출 없음")
			3:
				_check(moved.x < -0.58 and moved.x >= -0.631, "좁은 틈에서 몸체가 벽 직전 정지")
	_setup([ID], "shortwand_elven_mage", 0.68)
	await _ticks(2)
	await _turn()
	await _ticks(12)
	_check(absf(foe.position.x - AT.x) > 0.65 and absf(foe.position.x - AT.x) <= 0.681, "단차와 지면 경계 앞에서 종료")
	_setup()
	var gate := GATE.instantiate() as Gate3D
	gate.setup("west")
	gate.position = AT - X * (1.0 + 0.88 + gate.get_footprint_size().x * 0.5 * WorldCoords3D.PX_TO_UNIT)
	arena.add_child(gate)
	gate.set_open(true)
	await _ticks(3)
	await _turn()
	await _ticks(2)
	var before := AT.x - foe.position.x
	gate.set_open(false)
	await _ticks(12)
	var after := AT.x - foe.position.x
	print("WEIGHT GATE ", [before, after, effects])
	_check(before > 0.2 and before < 0.88 and gate.is_closed(), "열린 문 쪽 이동 도중 폐쇄")
	_check(after >= before and after <= 0.881 and not is_instance_valid(foe._weight_shift), "후속 이동마다 닫힌 문 충돌 검사")
	var count := _count("WeightDust")
	await _ticks(6)
	_check(count > 0 and _count("WeightDust") == count and is_equal_approx(AT.x - foe.position.x, after), "멈춘 뒤 추가 이동과 먼지 없음")


func _interrupt() -> void:
	for why in ["expired", "stopped", "turned", "separated", "hidden", "wall", "removed"]:
		_setup()
		var other := _enemy(HOME - Z * 3.2 + X * 0.35)
		if why == "wall" or why == "hidden":
			other.end_charge()
		await _ticks(2)
		await _prepare()
		var armed := hero._weight_aim
		_check(armed != null and armed.foe == (foe if why in ["wall", "hidden"] else other), "준비 때 고른 돌격 대상 " + why)
		match why:
			"expired": other._tick_role(8.02)
			"stopped": other.velocity = Vector3.ZERO
			"turned": other.velocity = X * 6.0
			"separated": other.position = AT - Z
			"removed": other.free()
			"hidden": foe.on_wall = true
			"wall": _box(HOME - Z * 1.8 + Y, Vector3(4.0, 3.0, 0.4), CollisionLayers3D.WALL)
		await _ticks(17)
		hero.set_physics_process(false)
		_check(hero._skill_cds.get(ID, 0.0) == 0.0 and _count("WeightDeflection") == 0, "표식 전에 무효가 되면 돌격 차단 대기 없음 " + why)
		if why == "wall":
			_check(hits.is_empty() and release.is_empty(), "시야 차단 때 벽 너머 대체 평타도 막음")
		elif why != "hidden":
			_check(foe.current_hp == 900 and foe.is_charging() and release.size() == 1 and release[0][1] == foe, "선택이 풀리면 기존 평타 한 발 " + why)
		_check(hero.get_node_or_null("WeightRead") == null, "접촉 전 남은 신호 정리 " + why)
	_setup()
	await _ticks(2)
	foe.rune_fx = {"steam": 1.0}
	hero.attack_performed.connect(_evade, CONNECT_ONE_SHOT)
	await _turn()
	_check(hits.is_empty() and release.size() == 1 and foe.is_charging(), "회피한 적은 돌격을 유지하며 대체 공격 중복 없음")
	_check(_count("WeightBreak") == 0 and hero._skill_cds.get(ID, 0.0) == 0.0, "회피에는 돌격 종료 연출과 기술 대기 없음")
	_setup()
	foe.current_hp = 95
	await _ticks(2)
	await _turn()
	_check((not is_instance_valid(foe) or not foe.alive) and hero._skill_cds.get(ID) == 12.0, "처치도 성공한 타격")
	_check(_count("WeightContact") == 1 and _count("WeightDeflection") == 0 and _count("WeightDust") == 0, "처치한 적은 별도로 움직이지 않음")


func _prepare() -> void:
	hero._attack_cd = 0.42
	hero.set_physics_process(true)
	for i in 25:
		await physics_frame
		if hero._weight_aim != null and not hero._weight_aim._preview:
			return


func _evade(_target: Node) -> void:
	for n in 100:
		seed(n)
		if randf() < Runes3D.evade_chance({"steam": 1.0}):
			seed(n)
			return


func _command() -> void:
	_setup()
	foe.end_charge()
	var leader := _enemy(AT - Z * 5.0, R.COMMANDER, false)
	var other := _enemy(AT + X * 3.0, R.GUARD, false)
	var pack := MonsterPack3D.form(leader, [foe, other])
	foe._waypoints.assign([HOME + Z * 3.0, HOME + Z * 8.0])
	var route: Array = foe._waypoints.duplicate()
	var slot := foe.pack_slot
	pack.tick_leader(0.05, true, false)
	pack.tick_leader(MonsterPack3D.RALLY_MIN - 0.1, true, false)
	_check(pack.stage == MonsterPack3D.Stage.RALLY and not foe.is_charging(), "무리의 첫 집결 대기")
	pack.tick_leader(0.2, true, false)
	for e in [foe, other]:
		e._tick_role(0.0)
		e.velocity = Z * e.move_speed
	_check(pack.stage == MonsterPack3D.Stage.CHARGE and foe.is_charging() and other.is_charging(), "실제 지휘관의 집결 완료 명령")
	await _ticks(2)
	await _turn()
	_check(not foe.is_charging() and other.is_charging() and foe.attack_damage == 40 and other.attack_damage == 44, "두 대원 중 한 명에게만 돌격 종료")
	_check(foe.pack == pack and foe.pack_slot == slot and foe._waypoints == route and foe._target == hero, "적대 대상과 무리·경로·대형 유지")
	pack.charge()
	pack.commit_charge()
	pack.tick_leader(0.1, true, true)
	_check(not foe.is_charging() and other.is_charging(), "같은 지휘관 명령을 재호출해도 돌격 복원 없음")
	await _ticks(12)
	foe.position = AT
	foe.velocity = Z * 5.0
	for i in 719:
		E.tick(hero._skill_cds, 1.0 / 60.0)
	_check(not WB._ready_slot(hero, hero._ground_skill_slots(), 0.0), "12초 전 마지막 틱은 아직 재사용 불가")
	E.tick(hero._skill_cds, 1.0 / 60.0)
	_check(WB._ready_slot(hero, hero._ground_skill_slots(), 0.0), "12초째 재사용 허용")
	var next_leader := _enemy(AT - Z * 6.0, R.COMMANDER, false)
	var next_pack := MonsterPack3D.form(next_leader, [foe])
	next_pack.tick_leader(0.1, true, false)
	next_pack.tick_leader(3.1, true, false)
	foe._tick_role(0.0)
	foe.velocity = Z * foe.move_speed
	_check(foe.is_charging() and foe.move_speed == 6.0 and foe.attack_damage == 44, "이후 새 지휘관의 실제 돌격은 유효")
	hero.state = M.ATTACK
	hero._target = foe
	await _turn()
	_check(foe.current_hp == 760 and not foe.is_charging() and _count("WeightDeflection") == 2, "다른 돌격에서 같은 대상에게 재발동")


func _preserve() -> void:
	_setup()
	foe.position = HOME - Z * 3.0
	foe.set_meta(&"rune_state", {"weaken": 0.25, "chill": 0.4})
	foe.set_meta(&"base_move_speed", 5.0)
	foe.set_meta(&"slow_factor", 0.65)
	foe.set_eclipse_rate(763, 0.82)
	foe.start_panic(5.0, false)
	foe.start_charge(8.0, 1.2, 1.1)
	foe._tick_role(0.0)
	foe.velocity = Z * foe.move_speed * 0.82
	await _ticks(2)
	await _turn()
	_check(foe.current_hp == 880 and not foe.is_charging() and foe.is_panicked() and is_equal_approx(foe._panic_left, 5.0), "돌격 외의 공포 시간은 보존")
	_check(is_equal_approx(foe.move_speed, 5.0 * 0.65 * 0.6) and is_equal_approx(foe._eclipse_rate, 0.82), "기존 감속과 출처별 이동 배율 유지")
	_check(foe.attack_damage == 30 and is_equal_approx(foe.attack_interval, 1.6) and foe.get_meta(&"rune_state").chill == 0.4, "약화·공포 주기·냉각 유지")
	foe.state = S.ATTACK
	foe._tick_attack(1.0 / 60.0)
	_check(is_instance_valid(foe._weight_shift) and enemy_hits.size() == 1 and enemy_hits[0][1] == 30, "비껴내기 중 사거리 안의 즉시 타격 허용")
	await _ticks(1)
	foe.start_charge(5.0, 1.2, 1.1)
	foe._tick_role(0.0)
	var stop := foe.position
	await _ticks(6)
	_check(foe.is_charging() and not is_instance_valid(foe._weight_shift) and foe.position == stop, "비껴내는 도중 새 명령은 이전 이동을 끝냄")
	_setup()
	foe.role = R.BERSERKER
	foe.current_hp = 340
	var control := _enemy(AT + X * 8.0, R.BERSERKER, false)
	control.current_hp = 220
	control._tick_role(0.0)
	await _ticks(2)
	await _turn()
	_check(foe.current_hp == 220 and foe.attack_damage == control.attack_damage and foe.attack_damage > 40, "체력이 같으면 광전사 분노 피해도 동일")
	_check(is_equal_approx(foe.move_speed, control.move_speed) and is_equal_approx(foe.attack_interval, control.attack_interval), "광전사 이동 속도와 공격 간격 보존")


func _tactical() -> void:
	_setup()
	await _ticks(2)
	await _prepare()
	var pending := hero._weight_aim
	var clock_before := hero._attack_cd
	clock.set_time_scale(0.0)
	await _ticks(19)
	_check(clock_before > 0.0 and hero._attack_cd == clock_before and hits.is_empty(), "전술 정지 중 준비와 체력 고정")
	_check(hero._weight_aim == pending and _count("WeightRead") == 1, "정지 중 표시와 대상을 유지")
	clock.set_time_scale(1.0)
	for i in 30:
		await physics_frame
		if not hits.is_empty():
			break
	_check(hits.size() == 1 and foe.current_hp == 880 and _count("WeightRead") == 1, "정지 해제 뒤 다시 준비하지 않고 한 번 타격")
	await _ticks(2)
	var pos := foe.position
	var cd := float(hero._skill_cds.get(ID, 0.0))
	clock.set_time_scale(0.0)
	await _ticks(24)
	_check(foe.position == pos and pos != AT and cd > 11.0 and hero._skill_cds.get(ID) == cd, "비껴내기와 재사용 중 정지")
	clock.set_time_scale(2.0)
	# physics_frame 신호에서 바꾸면 그 틱은 이미 받은 delta로 진행한다.
	await _ticks(1)
	cd = float(hero._skill_cds.get(ID, 0.0))
	await _ticks(4)
	_check(is_equal_approx(foe.position.distance_to(AT), 1.4) and not is_instance_valid(foe._weight_shift), "배속 전환 뒤 네 틱 이내 남은 이동 완료")
	_check(is_equal_approx(cd - hero._skill_cds.get(ID, 0.0), 8.0 / 60.0), "2배속 재사용 시간")
	clock.set_time_scale(1.0)
	hero.set_physics_process(false)
	for rate in [1.0, 2.0]:
		_setup()
		await _ticks(2)
		clock.set_time_scale(rate)
		await _turn()
		var f := Engine.get_physics_frames()
		for i in 16:
			if not is_instance_valid(foe._weight_shift):
				break
			await physics_frame
		_check(Engine.get_physics_frames() - f == (10 if rate == 1.0 else 5), "0.16초 측면 이동 틱 수 " + str(rate))
		_check(is_equal_approx(foe.position.distance_to(AT), 1.4), "배속과 무관한 변위 " + str(rate))
		clock.set_time_scale(1.0)
	_setup()
	await _ticks(2)
	await _prepare()
	foe.velocity = Vector3.ZERO
	await _ticks(2)
	foe.velocity = Z * foe.move_speed
	await _ticks(17)
	_check(_count("WeightRead") == 1 and hits.size() == 1 and foe.current_hp == 880, "밀집 시 두 틱 멎어도 예고 재생은 한 번")
	hero.set_physics_process(false)


func _removal() -> void:
	_setup()
	await _ticks(2)
	await _prepare()
	var mark := hero.get_node_or_null("WeightRead")
	hero.queue_free()
	await _ticks(18)
	_check(not is_instance_valid(mark) and hits.is_empty() and foe.is_charging(), "전사 제거 시 미발동 표시 정리")
	_setup()
	await _ticks(2)
	await _turn()
	var shift := foe._weight_shift
	foe.queue_free()
	await _ticks(12)
	_check(not is_instance_valid(shift) and hero._weight_aim == null, "적 제거 시 이동 정리")
	_setup()
	await _ticks(2)
	await _turn()
	shift = foe._weight_shift
	arena.queue_free()
	await _ticks(22)
	_check(not is_instance_valid(shift) and not is_instance_valid(hero) and not is_instance_valid(foe), "장면 종료 후 참조와 연출 정리")


func _live() -> void:
	var region := NavigationRegion3D.new()
	var nav := NavigationMesh.new()
	nav.vertices = PackedVector3Array([Vector3(-16, 0, -16), Vector3(48, 0, -16), Vector3(48, 0, 32), Vector3(-16, 0, 32)])
	nav.add_polygon(PackedInt32Array([0, 1, 2, 3]))
	region.navigation_mesh = nav
	world.add_child(region)
	await _ticks(3)
	var marker := -1
	for kit: Array in [[], [ID]]:
		_setup(kit)
		foe.end_charge()
		foe.role = R.ASSASSIN
		foe.position = HOME - Z * 8.0
		foe.velocity = Vector3.ZERO
		foe.state = S.ATTACK
		var leader := _enemy(AT - Z * 10.0, R.COMMANDER, false)
		var wing := _enemy(AT - Z * 5.0 + X * 4.0, R.GUARD, false)
		var pack := MonsterPack3D.form(leader, [foe, wing])
		pack.tick_leader(0.01, true, false)
		pack.tick_leader(3.1, true, false)
		await _ticks(2)
		hero.order_hold()
		hero.set_physics_process(true)
		foe.set_physics_process(true)
		var moved := false
		for tick in 120:
			await physics_frame
			if foe.velocity.dot(Z) > 1.0:
				moved = true
			if not hits.is_empty() and not enemy_hits.is_empty():
				break
		print("WEIGHT LIVE ", [kit, hero.turns, moved, hits, enemy_hits, effects, foe.position])
		_check(moved and not hits.is_empty() and hits[0][2] == (100 if kit.is_empty() else 120), "지휘관 명령 뒤 실제로 접근한 대원과 접촉")
		_check(not enemy_hits.is_empty() and enemy_hits[0][1] == (44 if kit.is_empty() else 40), "적 AI가 멈추지 않고 이어간 근접 공격")
		_check(wing.is_charging() and foe._target == hero and hero.defense_point.is_equal_approx(HOME), "실전 추격 표적과 방어점·옆 대원 돌격 유지")
		if kit.is_empty():
			marker = hits[0][0] if not hits.is_empty() else -1
		else:
			_check(not hits.is_empty() and hits[0][0] == marker, "실전 이동 뒤에도 평타와 첫 무기 타격 시각 일치")
			_check(_count("WeightRead") == 1 and not effects.is_empty() and not hits.is_empty() and effects[0][1] < hits[0][0], "즉시 타격 리그가 차례를 늦추지 않고 미리 준비")
		foe.set_physics_process(false)
		hero.set_physics_process(false)


func _crowded() -> void:
	var spacing := UnitSpacing3D.new()
	spacing.enabled = false
	world.add_child(spacing)
	for side: int in [-1, 1]:
		_setup()
		var wing := _enemy(AT + X * 1.9 * side)
		var prior := wing.position
		if side == 1:
			foe.remove_from_group(&"enemies_3d")
			foe.add_to_group(&"enemies_3d")
		await _ticks(2)
		await _turn()
		var distance := 0.0
		var clean := true
		for i in 10:
			var position := foe.position
			spacing.separate()
			clean = clean and position == foe.position
			await physics_frame
			distance = maxf(distance, foe.position.distance_to(AT))
		_check(clean and wing.position != prior, "간격 보정은 옆 대원에게만 적용 " + str(side))
		_check(is_equal_approx(distance, 1.4) and is_equal_approx(foe.position.distance_to(AT), 1.4), "양측 혼전에서도 실제 변위 1.4 이내 " + str(side))
		_check(wing.is_charging() and wing.current_hp == 1000 and wing.attack_damage == 44, "간격 보정 뒤 옆 돌격 유지 " + str(side))
		wing.position = foe.position + X * 1.7
		var p := foe.position
		spacing.separate()
		_check(not is_instance_valid(foe._weight_shift) and foe.position != p, "비껴내기 직후 일반 간격 보정 재개 " + str(side))
	spacing.free()
