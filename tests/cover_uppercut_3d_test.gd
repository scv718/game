extends SceneTree

const E := preload("res://scripts/element_skills_3d.gd")
const Cover := preload("res://scripts/cover_uppercut_3d.gd")
const MERC := preload("res://scenes/mercenary_3d.tscn")
const ENEMY := preload("res://scenes/enemy_3d.tscn")
const GATE := preload("res://scenes/gate_3d.tscn")
const C := MercenaryData.MercClass
const M := MercenaryActor3D.MercState
const R := MonsterRoles3D.Role
const ID := "axe_cover_uppercut"
const DEF := E.SKILLS.axe_cover_uppercut
const HOME := Vector3(10, 0, 10)
const AXE := "shortwand_elven_mage"

class Trial extends MercenaryActor3D:
	var slots := []
	var releases := []

	func _ground_skill_slots() -> Array:
		return slots.map(func(id): return {"id": id, "def": E.SKILLS[id], "unlock": 5})

	func _attack_step() -> void:
		var before := _attack_cd
		super._attack_step()
		if _attack_cd > before:
			releases.append([Engine.get_physics_frames(), _model3d.released_now(), str(_model3d._player.current_animation)])


var clock: Node
var arena: Node3D
var guard: Trial
var ally: MercenaryActor3D
var attacker: EnemyActor3D
var swings := []
var hits := []
var effects := []
var sound_frames := []
var recoil_frames := []
var recoil_updates := 0
var turns := []
var checks := 0
var failures := 0
var start := 0
var keep_models: Array[Resource] = []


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
	seed(1827)
	clock = root.get_node("GameTime")
	clock.set_auto_advance(false)
	for look in [AXE, "m2_veteran"]:
		var rig: Dictionary = MercModel3D._load_rigs()[look]
		for file in [rig.get("motion_skin", look + ".glb"), "weapons/" + str(rig.weapon) + ".glb", "motions/" + str(rig.motion_set) + ".res"]:
			var path: String = MercModel3D.DIR + file
			if ResourceLoader.exists(path):
				keep_models.append(load(path))
	var world := Node3D.new()
	root.add_child(world)
	current_scene = world
	var camera := Camera3D.new()
	camera.position = HOME + Vector3(0, 28, 36)
	camera.rotation_degrees.x = -38.0
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 60.0
	world.add_child(camera)
	node_added.connect(func(n):
		if n is AudioStreamPlayer and n.bus == &"SFX":
			if n.stream == Cover.FX.sound(false) or n.stream == Cover.FX.sound(true):
				sound_frames.append(["lift" if n.stream == Cover.FX.sound(false) else "catch", Engine.get_physics_frames() - start])
		if n.name == &"UppercutRecoil":
			recoil_frames.append(Engine.get_physics_frames() - start)
			n.modification_processed.connect(func(): recoil_updates += 1)
		if n.name in [&"UppercutLift", &"UppercutCatch", &"CoverUppercut"]:
			effects.append([n.name, Engine.get_physics_frames() - start]))
	await _ticks(3)
	await _pair()
	await _wide_view(camera)
	await _competition()
	await _selection()
	await _cancel()
	await _damage()
	await _time()
	_dungeon()
	world.free()
	keep_models.clear()
	root.get_node("AudioManager").stop_all()
	await _ticks(6)
	print("COVER_UPPERCUT checks=%d failures=%d" % [checks, failures])
	quit(0 if failures == 0 else 1)


func _unit(pos: Vector3, trial := false, look := "m2_veteran") -> MercenaryActor3D:
	var a := MERC.instantiate() as MercenaryActor3D
	if trial:
		a.set_script(Trial)
	var d := MercenaryData.new("cover_%d" % a.get_instance_id(), "시험 전사", C.WARRIOR)
	d.set_defense_zone(MercenaryData.DefenseZone.WEST)
	d.set_meta("grade", "rare")
	d.level = 5
	d.attack_interval = 2.0
	d.attack_damage = 100
	d.max_hp = 1000
	MercSprite3D.assign_look(d.id, "trial_warrior")
	a.merc_data = d
	a.model_look = look
	a.position = pos
	a.defense_point = pos
	arena.add_child(a)
	a.set_physics_process(false)
	return a


func _enemy(pos: Vector3, target: Node) -> EnemyActor3D:
	var e := ENEMY.instantiate() as EnemyActor3D
	e.records_death = false
	MonsterRoles3D.apply(e, R.CHARGER)
	e.attack_damage = 40
	e.max_hp = 1500
	e.attack_interval = 0.55
	e.position = pos
	arena.add_child(e)
	e.set_physics_process(false)
	e._target = target
	e._attack_cd = 0.78
	e._slice = 0
	e.state = EnemyActor3D.EnemyState.ATTACK
	e.attack_performed.connect(func(t): swings.append([Engine.get_physics_frames() - start, "guard" if t == guard else "ally" if t == ally else "other"]))
	EnemyGrid3D.invalidate()
	return e


func _setup(slots := [ID], look := AXE) -> void:
	if is_instance_valid(arena):
		arena.free()
	arena = Node3D.new()
	current_scene.add_child(arena)
	start = Engine.get_physics_frames()
	swings = []
	hits = []
	effects = []
	sound_frames = []
	recoil_frames = []
	recoil_updates = 0
	turns = []
	guard = _unit(HOME, true, look) as Trial
	ally = _unit(HOME + Vector3.BACK * 2.4)
	ally.current_hp = 400
	attacker = _enemy(HOME + Vector3(2.7, 0, 1.2), ally)
	guard.slots = slots
	guard._attack_cd = 0.0
	guard._target = attacker
	guard.state = M.ATTACK
	guard.attack_performed.connect(func(t): turns.append(t))
	attacker.hit_taken.connect(func(d): hits.append([Engine.get_physics_frames() - start, d]))


func _swing(delay := 0.0) -> void:
	guard._attack_cd = delay
	guard.set_physics_process(true)
	var n := guard.releases.size()
	for i in 85:
		await physics_frame
		if guard.releases.size() > n:
			break
	guard.set_physics_process(false)


func _arm() -> void:
	_setup()
	await _swing()
	_check(attacker._uppercut != null and guard._skill_cds.get(ID) == 9.0, "교대 1건 대기 및 9초 재사용")


func _hit(e: EnemyActor3D) -> void:
	e._attack_cd = 0.0
	e._tick_attack(1.0 / 60.0)


func _pair() -> void:
	var timing := []
	var contact := 0
	for enabled in [false, true]:
		_setup([ID] if enabled else [])
		await _ticks(3)
		while Engine.get_physics_frames() % 3 != 0:
			await physics_frame
		start = Engine.get_physics_frames()
		guard._attack_cd = 0.51
		guard.set_physics_process(true)
		attacker.set_physics_process(true)
		await _ticks(103)
		guard.set_physics_process(false)
		attacker.set_physics_process(false)
		print("PAIR slot=", enabled, " swings=", swings, " damage=", [1000 - guard.current_hp, 400 - ally.current_hp], " hit=", hits, " effects=", effects, " turns=", guard.releases)
		_check(swings.size() == 2 and guard.releases.size() == 1 and hits.size() == 1, "실제 AI 무기 한 차례와 적 평타 둘")
		if swings.size() != 2 or hits.is_empty() or guard.releases.is_empty():
			continue
		_check(guard.releases[0][1] and hits[0][0] == guard.releases[0][0] - start, "도끼 release와 같은 틱")
		_check(hits[0][1] == (110 if enabled else 100) and guard._attack_cd > 0.0, "계수 및 평타 한 차례 비용")
		_check(swings[0][1] == ("guard" if enabled else "ally") and swings[1][1] == "ally", "첫 타격 수신자와 둘째 원래 표적")
		_check(guard.current_hp == (960 if enabled else 1000) and ally.current_hp == (360 if enabled else 320), "두 수신자 실제 체력")
		_check(attacker._target == ally and guard._target == attacker and guard.defense_point == HOME, "표적과 방어점 보존")
		if enabled:
			_check(guard.releases[0][2].begins_with("uppercut/") and contact == hits[0][0], "올려치기 전용 리그, 평타와 동일 접촉 시점")
			_check(timing == [swings[0][0], swings[1][0]], "두 타격 모두 미장착과 동일한 AI 틱")
			_check(effects == [[&"UppercutLift", contact], [&"CoverUppercut", contact], [&"UppercutCatch", swings[0][0]]], "두 연출은 해당 접촉 프레임에만 생성")
			_check(sound_frames == [["lift", contact], ["catch", swings[0][0]]], "비음악 두 소리도 해당 접촉 프레임에 한 번씩")
			_check(recoil_frames == [swings[0][0]] and recoil_updates > 0, "실제 교대에만 오른손과 팔의 반동 적용")
			_check(not guard._model3d._skel.has_node("UppercutRecoil"), "교대 0.2초 후 후속 타격 전에 반동 종료")
		else:
			timing = [swings[0][0], swings[1][0]]
			contact = hits[0][0]
			_check(effects.is_empty(), "미장착 시 연출 없음")
			_check(sound_frames.is_empty() and recoil_frames.is_empty(), "미장착 시 기술음과 팔 반동 없음")


func _wide_view(camera: Camera3D) -> void:
	var before := camera.size
	camera.size = 210.0
	await _arm()
	var blade := guard._model3d.tip_position()
	var hand := guard._model3d.weapon_hand.global_position
	var point := hand.lerp(blade, 0.19)
	var lift := guard.get_node_or_null(^"UppercutLift") as MeshInstance3D
	_check(lift != null and is_equal_approx(lift.global_basis.y.length(), 1.4), "야간 원경은 올려치기 궤적만 1.4배")
	_hit(attacker)
	var block := arena.get_node_or_null(^"UppercutCatch") as MeshInstance3D
	_check(block != null and is_equal_approx(block.global_basis.y.length(), 1.8), "야간 원경 막기 표시 크기")
	_check(block != null and (block.global_position - point).slide(camera.global_basis.z).length() < 0.01, "막기 표시가 원경에서도 자루의 화면 위치에 고정")
	_check(guard.current_hp == 960 and ally.current_hp == 400 and blade.distance_to(hand) < 1.85 and guard._attack_range(attacker) == 4.0, "원경 표시 변경 후 무기 길이와 평타 거리·피격 보존")
	camera.size = before
	await _ticks(2)


func _competition() -> void:
	_setup()
	var second := _unit(HOME + Vector3(1.4, 0, 0), true, AXE) as Trial
	second.slots = [ID]
	second._target = attacker
	second.state = M.ATTACK
	second._attack_cd = 0.0
	second.set_physics_process(true)
	await _swing()
	second.set_physics_process(false)
	_check(second.releases.size() == 1 and hits.size() == 2 and attacker.current_hp == 1290, "두 도끼 중 한 명만 1.10배, 다른 한 명은 평타")
	_check(guard._skill_cds.has(ID) and not second._skill_cds.has(ID), "먼저 성공한 전사만 재사용 소모")
	guard.hit_taken.connect(func(_d): _hit(attacker), CONNECT_ONE_SHOT)
	_hit(attacker)
	_check(guard.current_hp == 960 and second.current_hp == 1000 and ally.current_hp == 360, "같은 틱 피격 신호 재진입 시 원래 아군")
	_check(attacker._uppercut == null and effects.size() == 3 and swings.size() == 2, "교대 1회만 소비")
	_setup()
	_hit(attacker)
	await _swing()
	_check(ally.current_hp == 360 and guard.current_hp == 1000, "이미 끝난 타격 유지")
	var rival := _enemy(attacker.position + Vector3.LEFT * 0.2, ally)
	_hit(rival)
	_check(ally.current_hp == 320 and attacker._uppercut != null, "다른 적의 평타 제외")
	_hit(attacker)
	_hit(attacker)
	_check(guard.current_hp == 960 and ally.current_hp == 280 and attacker._attack_cd == attacker.attack_interval, "동일 틱 지정 적의 첫 한 건과 다음 정상 공격")
	await _ticks(2)


func _selection() -> void:
	_setup()
	var hurt := _unit(HOME + Vector3.FORWARD * 2.1)
	hurt.current_hp = 200
	var other := _enemy(HOME + Vector3(2.4, 0, -1), hurt)
	await _swing()
	_check(guard._target == attacker and other._uppercut != null and other.current_hp == 1390 and turns == [other], "접촉 가능한 더 낮은 생존 비율, 추적 유지")
	_setup()
	guard._focus_target = attacker
	hurt = _unit(HOME + Vector3.FORWARD * 2.1)
	hurt.current_hp = 100
	other = _enemy(HOME + Vector3(2.4, 0, -1), hurt)
	await _swing()
	_check(other.current_hp == 1500 and attacker._uppercut != null, "집중 명령 유지")
	_setup()
	ally.current_hp = 1000
	await _swing()
	_check(not guard._skill_cds.has(ID) and hits.size() == 1 and hits[0][1] == 100 and effects.is_empty(), "생존 비율 동률이면 평타")
	_setup(["axe_sunder", ID])
	attacker._target = guard
	attacker.armor = 0.8
	await _swing()
	_check(guard.last_skill == E.SKILLS.axe_sunder.name and not guard._skill_cds.has(ID), "위험 아군 부재 시 다음 유효 기술")
	_setup([ID, "axe_sunder"])
	attacker.armor = 0.8
	await _swing()
	_check(guard.last_skill == E.SKILLS.axe_sunder.name and not guard._skill_cds.has(ID), "상위 기술 우선")
	_setup()
	guard._skill_cds[ID] = 3.0
	await _swing()
	_check(hits.size() == 1 and hits[0][1] == 100 and attacker._uppercut == null, "재사용 중 평타")
	_setup([ID], "iron_vanguard")
	await _swing()
	_check(attacker._uppercut == null and not guard._skill_cds.has(ID), "도끼 외 무기 제외")
	_setup()
	_check(E.cast(DEF, HOME, 100, 4, arena, guard, attacker) == 0 and hits.is_empty(), "무기 표식 없는 강제 호출 차단")
	attacker.current_hp = 80
	await _swing()
	_check((not is_instance_valid(attacker) or not attacker.alive) and guard._skill_cds.has(ID) and effects.size() == 1, "올려치기로 처치 시 교대 예약 없음")
	_check(sound_frames.size() == 1 and sound_frames[0][0] == "lift" and recoil_frames.is_empty(), "적을 처치하면 올려치기만 재생하고 방어음과 반동 없음")
	_setup()
	Runes3D.Combat.status(Runes3D.Combat.state(attacker), "veil", 1.0, 3.0)
	await _swing()
	_check(hits.is_empty() and guard.releases.size() == 1 and attacker._uppercut == null and effects.is_empty(), "도끼가 빗나가면 교대·추가 타격 없음")


func _gate() -> Gate3D:
	var gate := GATE.instantiate() as Gate3D
	gate.setup("west")
	gate.position = attacker.position.lerp(HOME, 0.5)
	arena.add_child(gate)
	gate.set_closed()
	return gate


func _cancel() -> void:
	for which in ["wall", "height", "zone", "gate", "far", "charge", "stun", "ranged", "siege", "target", "left", "dead", "retreat", "friend_far", "friend_left", "enemy_wall"]:
		_setup()
		await _swing()
		var expected := ally
		match which:
			"wall": guard.on_wall = true
			"height": ally.position.y += 0.15
			"zone": ally.merc_data.set_defense_zone(MercenaryData.DefenseZone.EAST)
			"gate": _gate()
			"far": guard.position.x -= 2.0
			"charge": attacker.start_charge(2.0, 1.2, 1.4)
			"stun": E.stun(guard, 2.0)
			"ranged":
				attacker.role = R.RANGED
				attacker.attack_range = 13.0
				ally._target = attacker
			"siege": attacker.role = R.SIEGE
			"target":
				expected = _unit(ally.position + Vector3.RIGHT)
				attacker._target = expected
			"left": arena.remove_child(guard)
			"dead": guard.take_damage(3000)
			"retreat": guard.state = M.RETREAT
			"friend_far": ally.position.z += 1.4
			"friend_left": arena.remove_child(ally)
			"enemy_wall": attacker.on_wall = true
		await _ticks(2)
		_check(attacker._uppercut == null and effects.size() == 2, "예약 해제 " + which)
		if which not in ["friend_left", "friend_far"]:
			var hp := expected.current_hp
			_hit(attacker)
			_check(expected.current_hp == hp - 40 and effects.size() == 2, "원래 공격 판정 유지 " + which)
		if which == "left":
			guard.free()
		if which == "friend_left":
			ally.free()
		await _ticks(2)
	_setup()
	var gate := _gate()
	await _ticks(2)
	_check(Cover.choose(guard) == null, "닫힌 문 발동 차단")
	gate.set_open(true)
	await _ticks(3)
	_check(Cover.choose(guard) == attacker, "문 열림 후 통로 복구")
	var body := StaticBody3D.new()
	body.collision_layer = CollisionLayers3D.WALL
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.18, 3, 5)
	col.shape = box
	body.position = HOME + Vector3(1.35, 1, 1)
	body.add_child(col)
	arena.add_child(body)
	await _ticks(2)
	_check(Cover.choose(guard) == null, "성벽 충돌체 뒤 발동 불가")
	await _arm()
	ally.take_damage(1000)
	_hit(attacker)
	_check(guard.current_hp == 1000 and attacker._uppercut == null and swings.is_empty(), "피해 전 아군 사망")
	await _arm()
	attacker.take_damage(5000)
	_check(attacker._uppercut == null and effects.size() == 2, "표식 적 사망 즉시 해제")
	await _arm()
	guard.position.x -= 1.0
	_hit(attacker)
	_check(ally.current_hp == 360 and attacker._uppercut == null, "같은 틱 내 거리 재검사")
	await _arm()
	_gate()
	_hit(attacker)
	_check(ally.current_hp == 360 and attacker._uppercut == null, "문이 닫힌 틱 소비 차단")
	await _ticks(2)


func _damage() -> void:
	await _arm()
	ally.take_damage(7)
	Runes3D.Combat.derived(ally, 9)
	Runes3D.Combat.direct({}, ally, 13, null, Callable(), attacker)
	_check(ally.current_hp == 371 and guard.current_hp == 1000 and attacker._uppercut != null, "광역·룬·별도 직접 피해 미교대")
	attacker.attack_damage = 0
	_hit(attacker)
	_check(ally.current_hp == 371 and guard.current_hp == 1000 and attacker._uppercut != null, "피해 없는 공격은 교대 미소모")
	attacker.attack_damage = 40
	attacker.rune_fx = {"f": 1.0}
	_hit(attacker)
	var burn := guard.get_node_or_null("RuneBurn")
	_check(guard.current_hp == 960 and burn != null and burn.per_second == 12 and not ally.has_node("RuneBurn"), "적 평타에 붙은 룬도 실제 수신자에게 한 번")
	await _ticks(2)
	_setup()
	guard.rune_fx = {"f": 1.0}
	await _swing()
	burn = attacker.get_node_or_null("RuneBurn")
	_check(burn != null and burn.per_second == 30 and hits.size() == 1 and not DEF.has("rune_action"), "도끼 기술의 불 룬과 원본 정의 보존")
	await _arm()
	guard.apply_tactic_shield(50, 4.0)
	_hit(attacker)
	_check(guard.tactic_shield == 10 and guard.current_hp == 1000 and ally.current_hp == 400 and attacker._uppercut == null, "전사 방패에서 흡수해도 수신자는 한 명")
	_check(sound_frames.size() == 2 and recoil_frames.size() == 1, "전사 방패가 직접 막은 한 타격은 막기음 한 번")
	await _ticks(2)
	await _arm()
	Runes3D.Combat.state(guard)["shell"] = 50
	_hit(attacker)
	_check(guard.current_hp == 1000 and Runes3D.Combat.state(guard).shell == 10 and sound_frames.size() == 2 and recoil_frames.size() == 1, "전사 룬 방어막이 직접 소모돼도 막기음 한 번")
	await _ticks(2)
	await _arm()
	var helper := _unit(HOME + Vector3.LEFT * 2.0)
	helper.traits["guardian"] = true
	helper.add_to_group(&"trait_guardians")
	guard.current_hp = 520
	_hit(attacker)
	_check(guard.current_hp == 520 and ally.current_hp == 400 and helper.current_hp == 960 and attacker._uppercut == null, "감싸기 특성으로 제삼자가 받은 타격은 그 한 명에게만 전달")
	_check(sound_frames.size() == 1 and recoil_frames.is_empty() and effects.size() == 2, "제삼자가 받은 타격에는 도끼 전사의 막기음과 반동 없음")
	await _ticks(2)
	await _arm()
	var knight := _unit(HOME + Vector3.LEFT * 3.0)
	knight.merc_data.level = 10
	knight.merc_data.set_meta("grade", "legendary")
	MercSprite3D.assign_look(knight.merc_data.id, "immortal_knight")
	_check(E.has_unlocked(knight.merc_data, "k_oath"), "발테르 맹세 해금 확인")
	knight.set_meta(ImmortalKnight3D.SHIELD_META, 0.0)
	for unit in [guard, ally]:
		unit.set_meta(ImmortalKnight3D.ALLY_UNTIL_META, Time.get_ticks_msec() + 5000)
		unit.set_meta(ImmortalKnight3D.SHIELD_META, 10.0)
	_hit(attacker)
	print("OATH ", guard.current_hp, " ", ally.current_hp, " ", knight.current_hp)
	_check(guard.current_hp == 979 and knight.current_hp == 991 and ally.current_hp == 400, "전사 갑주 10 소진 후 맹세 9 분담, 전사 21")
	_check(ally.get_meta(ImmortalKnight3D.SHIELD_META) == 10.0, "보호 아군 갑주 유지")
	await _ticks(2)
	await _arm()
	Runes3D.Combat.status(Runes3D.Combat.state(guard), "veil", 1.0, 2.0)
	_hit(attacker)
	_check(guard.current_hp == 1000 and ally.current_hp == 400 and effects.size() == 2 and attacker._uppercut == null, "전사가 회피한 평타는 피격 효과 없음, 재시도 없음")
	_check(sound_frames.size() == 1 and recoil_frames.is_empty(), "전사가 회피하면 막기 소리와 반동 없음")


func _time() -> void:
	await _arm()
	var mark := attacker._uppercut
	if mark == null:
		return
	var start_left := mark.remaining
	clock.set_time_scale(0.0)
	await _ticks(24)
	_check(paused and mark.remaining == start_left, "전술 정지 동안 1.2초 보존")
	clock.set_time_scale(2.0)
	await _ticks(1)
	var left := mark.remaining
	await _ticks(10)
	_check(is_equal_approx(left - mark.remaining, 1.0 / 3.0), "정지 해제 뒤 두 배속 10틱 동안 1/3초")
	_hit(attacker)
	_check(guard.current_hp == 960 and ally.current_hp == 400, "정지 해제 후 첫 평타 교대")
	await _ticks(2)
	await _arm()
	mark = attacker._uppercut
	await _ticks(35)
	_check(attacker._uppercut == mark and is_equal_approx(mark.remaining, 1.0 / 30.0), "두 배속 35틱 유효")
	await _ticks(1)
	_check(attacker._uppercut == null, "두 배속 36틱 종료")
	clock.set_time_scale(1.0)
	await _arm()
	await _ticks(71)
	_check(attacker._uppercut != null, "정상 71틱 유효")
	await _ticks(1)
	_hit(attacker)
	_check(attacker._uppercut == null and ally.current_hp == 360, "정상 72틱 종료 후 평타")
	await _ticks(2)
	await _arm()
	var pending: WeakRef = weakref(attacker._uppercut)
	arena.free()
	await _ticks(2)
	_check(pending.get_ref() == null, "장면 제거 후 교대 상태 소멸")


func _dungeon() -> void:
	var d := MercenaryData.new("cover_real", "제나", C.WARRIOR)
	MercSprite3D.assign_look(d.id, AXE)
	d.level = 10
	_check(DEF.candidate and not E.has_unlocked(d, ID) and not DungeonPanelBattle.skills_of(d).any(func(s): return s.id == ID), "본편·던전 슬롯 미배정")
	var trial := DEF.duplicate()
	trial.merge({"id": ID, "targets": DungeonPanelBattle.target_count(DEF), "cd": 0.0, "stun": 0.0, "slow": [], "burn": []})
	var unit := {"merc_id":"tester", "name":"도끼", "hp":400, "max_hp":400, "interval":1.0, "dmg":100, "front":true, "healer":false, "ranged":false, "potions":[], "skills":[trial]}
	var foe := {"name":"적", "hp":500, "dmg":40, "interval":1.0, "ranged":false}
	var panel := DungeonPanelBattle.new()
	panel.setup([unit], [foe, foe], 18)
	var fired := panel.use_skill(0)
	_check(fired and trial.targets == 1 and panel.enemies[0].hp == 390 and panel.enemies[1].hp == 500, "던전 시험 칸은 일반 단일 110 피해로 축약")
	_check(panel.party[0].skills[0].cd == 9.0, "던전 강제 시험 칸 대기만 9초")
