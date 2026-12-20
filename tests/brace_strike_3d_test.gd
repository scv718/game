extends SceneTree

## 실제 무기 표식, EnemyActor3D의 근접 타격, 보호막 소진과 전술 시간으로 검증한다.
const E := preload("res://scripts/element_skills_3d.gd")
const BR := preload("res://scripts/brace_strike_3d.gd")
const FX := preload("res://scripts/vfx/skill_brace_strike.gd")
const MERC := preload("res://scenes/mercenary_3d.tscn")
const FOE := preload("res://scenes/enemy_3d.tscn")
const GATE := preload("res://scenes/gate_3d.tscn")
const C := MercenaryData.MercClass
const R := MonsterRoles3D.Role
const M := MercenaryActor3D.MercState
const ID := "axe_brace_strike"
const DEF := E.SKILLS.axe_brace_strike
const HOME := Vector3(9, 0, 9)
const CONTACT := HOME + Vector3.RIGHT * 3.1

class Trial extends MercenaryActor3D:
	var slots: Array
	var calls := 0
	var fired := []

	func _ground_skill_slots() -> Array:
		var result := []
		for id in slots:
			result.append({"id":id, "def":E.SKILLS[id], "unlock":5})
		return result

	func _attack_step() -> void:
		calls += 1
		var before := _attack_cd
		super._attack_step()
		if _attack_cd > before:
			fired.append([Engine.get_physics_frames(), last_skill, _model3d != null and _model3d.released_now(),
				_model3d._player.current_animation if _model3d else &"", float(_skill_cds.get(ID, 0.0))])


var checks := 0
var failures := 0
var clock: Node
var world: Node3D
var field: Node3D
var hero: Trial
var foe: EnemyActor3D
var hits := []
var dealt := []
var swings := []
var blocks := []
var strikes := []
var started: int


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


func _run() -> void:
	clock = root.get_node(^"GameTime")
	clock.set_auto_advance(false)
	world = Node3D.new()
	root.add_child(world)
	current_scene = world
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 60
	camera.position = HOME + Vector3(35, 35, 0)
	camera.rotation_degrees = Vector3(-45, 90, 0)
	world.add_child(camera)
	node_added.connect(_effect)
	await _ticks(3)
	await _automatic()
	await _poses()
	await _warrior_looks()
	await _axe_contact()
	await _selection()
	await _fallback()
	await _sources()
	await _mitigation()
	await _rune_actions()
	await _clocks()
	await _endings()
	clock.set_time_scale(1.0)
	world.free()
	root.get_node(^"AudioManager").stop_all()
	await _ticks(8)
	print("BRACE_STRIKE checks=%d failures=%d" % [checks, failures])
	quit(0 if failures == 0 else 1)


func _effect(n: Node) -> void:
	if n.name == &"BraceKnock":
		strikes.append(Engine.get_physics_frames() - started)
	if n.name == &"BraceBlock":
		blocks.append(Engine.get_physics_frames() - started)


func _new_merc(point: Vector3, trial: bool, look := "") -> MercenaryActor3D:
	var d := MercenaryData.new("test_brace_" + str(trial), "시험 전사", C.WARRIOR)
	d.level = 5
	d.set_meta("grade", "common")
	d.attack_damage = 100
	d.max_hp = 1600
	d.attack_interval = 4.0
	MercSprite3D.assign_look(d.id, "trial_warrior")
	var a := MERC.instantiate()
	if trial:
		a.set_script(Trial)
	a.merc_data = d
	a.model_look = look if not look.is_empty() else ("shield_bulwark" if trial else "m2_veteran")
	a.position = point
	field.add_child(a)
	a.set_physics_process(false)
	return a


func _new_foe(point: Vector3, amount := 40) -> EnemyActor3D:
	var e := FOE.instantiate() as EnemyActor3D
	e.records_death = false
	MonsterRoles3D.apply(e, R.CHARGER)
	e.position = point
	e.attack_interval = 0.55
	e.attack_damage = amount
	e.max_hp = 1000
	field.add_child(e)
	e.set_physics_process(false)
	e._target = hero
	e.state = EnemyActor3D.EnemyState.ATTACK
	e._attack_cd = 0.67
	e._slice = 0
	e.attack_performed.connect(func(m): swings.append([Engine.get_physics_frames() - started, e.get_instance_id(), m]))
	return e


func _setup(slots := [ID], look := "") -> void:
	if is_instance_valid(field):
		field.free()
	field = Node3D.new()
	world.add_child(field)
	hits = []
	dealt = []
	swings = []
	strikes = []
	blocks = []
	hero = _new_merc(HOME, true, look) as Trial
	hero.slots = slots
	foe = _new_foe(CONTACT)
	hero._attack_cd = 0.0
	hero._target = foe
	hero.state = M.ATTACK
	hero.hit_taken.connect(func(amount): hits.append([Engine.get_physics_frames() - started, amount]))
	foe.hit_taken.connect(func(amount): dealt.append([Engine.get_physics_frames() - started, amount]))
	EnemyGrid3D.invalidate()
	started = Engine.get_physics_frames()


func _swing() -> void:
	var before := hero.fired.size()
	hero.set_physics_process(true)
	for i in 55:
		await physics_frame
		if hero.fired.size() > before:
			break
	hero.set_physics_process(false)


func _arm() -> void:
	_setup()
	await _swing()
	_check(hero._brace_guard != null, "실제 무기 적중에서 버팀 시작")


func _hit(e: EnemyActor3D, amount := 40) -> int:
	var hp := hero.current_hp
	e.attack_damage = amount
	e._attack_cd = 0.0
	e._tick_attack(1.0 / 60.0)
	return hp - hero.current_hp


func _automatic() -> void:
	var trials := []
	for kit in [[], [ID]]:
		_setup(kit)
		foe._slice = (3 - started % 3) % 3
		hero.set_physics_process(true)
		foe.set_physics_process(true)
		var home := hero.defense_point
		await _ticks(11)
		_check(not hero._skill_cds.has(ID) and dealt.is_empty() and hero._brace_guard == null, "준비 중 타격·대기·버팀 없음")
		await _ticks(11)
		_check(hero.calls > 1 and hero.fired.size() == 1 and hero.fired[0][2], "본편 공격 차례와 실제 무기 release")
		_check(foe._target == hero and hero._target == foe and hero.defense_point == home, "상호 표적과 방어 지점 유지")
		_check(not E.is_stunned(foe) and foe.global_position.is_equal_approx(CONTACT), "경직·강제 이동 없음")
		if not kit.is_empty():
			_check(hero.fired[0][1] == "버팀 일격" and hero.fired[0][4] == 6.0, "무기 적중 순간부터 6초 대기")
			_check(hero._brace_guard != null and hero._brace_guard.source == foe, "타격한 적 한 명만 연결")
			_check(strikes == [dealt[0][0]] and blocks.is_empty(), "선타에 자루 연출만 한 번")
			_check(hero.fired[0][3] == &"brace/slot", "첫 타격에 전용 자루 자세")
			var model := hero._model3d
			var h := model.weapon_hand
			var axis := (h.global_basis * Vector3(h.get_meta("axis_up"))).normalized()
			_check(axis.dot(model.global_basis.x.normalized()) < 0.0, "검끝보다 손잡이가 앞서는 접점")
			_check(h.global_position.distance_to(model._palm("R")) < 0.02, "검 손잡이를 오른손에 유지")
			_check(model._player.get_animation(&"brace/slot").get_marker_time(&"release") == model._player.get_animation(&"stance/slot").get_marker_time(&"release"), "원본 타격 표식 시각 보존")
		else:
			_check(hero.fired[0][3] == &"stance/slot" and strikes.is_empty(), "평타의 원래 모션과 이펙트 보존")
			_check(not hero._model3d._player.has_animation_library(&"brace"), "미배정 모델에 변형 클립 없음")
		await _ticks(77)
		_check(hits.size() == 2 and swings.size() == 2, "실제 적 AI의 공격 두 차례 유지")
		_check(hero._brace_guard == null, "첫 방어 이후 효과 소멸")
		_check(foe.current_hp == (900 if kit.is_empty() else 905), "평타 100과 자루 타격 95")
		_check(blocks == ([] if kit.is_empty() else [hits[0][0]]), "피해 감소 틱과 막기 연출 일치")
		trials.append([dealt[0][0], hits.duplicate(true), hero.current_hp])
		print("DUEL ", kit, " ", trials.back())
	var base: Array = trials[0]
	var skill: Array = trials[1]
	_check(base[0] == skill[0] and base[1][0][0] == skill[1][0][0] and base[1][1][0] == skill[1][1][0], "전사·적 양쪽의 타격 시각 동일")
	_check(base[2] == 1520 and skill[2] == 1530, "피해 40+40과 30+40")
	_check(FX.sound(false) != FX.sound(true) and FX.sound(true).get_length() < 0.25, "자루 소리와 짧은 금속 막기 소리 분리")


func _posture(m: MercModel3D, clip: StringName, at: float) -> PackedVector3Array:
	m._player.play(clip, 0.0)
	m._player.seek(at, true)
	m._skel.force_update_all_bone_transforms()
	m._upright()
	return PackedVector3Array([m.to_local(m._bone_pos("L_Foot")), m.to_local(m._bone_pos("R_Foot")),
		m.to_local(m._bone_pos("Head")), m.to_local(m.tip_position())])


func _poses() -> void:
	_setup()
	for look: String in ["shield_bulwark", "m2_veteran", "rustcloak_swordsman", "immortal_knight", "shortwand_elven_mage"]:
		var actor := _new_merc(HOME + Vector3.BACK * 4.0, false, look)
		await _ticks(2)
		var m := actor._model3d
		var expected := 1 if look == "shortwand_elven_mage" else 2
		_check(m._motions.size() == expected, look + " 무기 모션 %d종 로드" % expected)
		for motion in m._motions:
			m.current_motion = motion
			var clip := m._player.get_animation(motion)
			var at := clip.get_marker_time(&"release")
			var original := _posture(m, motion, at)
			BR.POSE.select(m, true)
			var id := m._player.current_animation
			var rig := look + " " + String(id)
			var changed := _posture(m, id, at)
			_check(id.begins_with("brace/") and m._player.get_animation(id).get_marker_time(&"release") == at, rig + " 타격 시간")
			_check(original[2].y - changed[2].y > 0.4 * WorldCoords3D.ACTOR_SCALE and original[3].distance_to(changed[3]) > 1.0 * WorldCoords3D.ACTOR_SCALE, rig + " 상체 낮춤과 자루 방향")
			var drift := 0.0
			var prev := changed[3]
			var jump := 0.0
			for j in ceili((clip.length - at) * 60):
				var t := at + j / 60.0
				var base := _posture(m, motion, t)
				var next := _posture(m, id, t)
				for leg in 2:
					drift = maxf(drift, base[leg].distance_to(next[leg]))
				jump = maxf(jump, prev.distance_to(next[3]))
				prev = next[3]
			_check(drift < 0.005 and jump < 1.5, rig + " 발 고정과 복귀 시 무기 연속성")
			BR.POSE.select(m, false)
			_check(m._player.current_animation == motion and _posture(m, motion, at)[2].is_equal_approx(original[2]), rig + " 원본 복구")
		actor.queue_free()
		await _ticks(2)


func _warrior_looks() -> void:
	for look: String in ["shortwand_elven_mage", "immortal_knight"]:
		_setup([ID], look)
		await _ticks(2)
		_check(E.cast(DEF, HOME, 100, 4.0, field, hero, foe) == 0, look + " 공격 차례 밖의 직접 호출 제외")
		await _swing()
		_check(hero.fired.size() == 1 and hero.last_skill == DEF.name and hero._brace_guard != null, look + " 시험 전사 공격 차례에만 발동")
		if hero._model3d == null:
			_check(hero._sprite != null and hero._sprite.animation.begins_with("attack_"), look + " 기존 스프라이트 공격 유지")
		else:
			_check(hero._model3d._player.current_animation.begins_with("brace/"), look + " 3D 자루 접촉")
		_check(dealt.size() == 1 and dealt[0][1] == 95 and _hit(foe) == 30 and _hit(foe) == 40, look + " 같은 위력과 1회 방어")
		_check(strikes.size() == 1 and blocks.size() == 1, look + " 타격과 방어 표시 분리")


## 실제 공격 차례가 돌아왔을 때 즉시 타격과 남은 준비가 있는 두 경우를 비교한다.
func _axe_contact() -> void:
	for delay: float in [0.0, 0.79]:
		_setup([], "shortwand_elven_mage")
		await _ticks(2)
		hero._attack_cd = delay
		var base := Engine.get_physics_frames()
		await _swing()
		var normal_tick := int(hero.fired[0][0]) - base if not hero.fired.is_empty() else -1
		_setup([ID], "shortwand_elven_mage")
		await _ticks(2)
		hero._attack_cd = delay
		var t := Engine.get_physics_frames()
		if delay > 0.0:
			hero.set_physics_process(true)
			await _ticks(42)
			_check(hero._attack_cd > 0.0 and hero._model3d._player.current_animation == &"brace/hatchet_bite"
				and hero.fired.is_empty() and dealt.is_empty() and strikes.is_empty() and not hero._skill_cds.has(ID),
				"제나 42틱에 대기가 남아 있어도 미리 자루를 들고 피해와 효과는 표식까지 보류")
		await _swing()
		var m := hero._model3d
		var mark := hero.get_node_or_null(^"BraceKnock") as Node3D
		var what := "제나 %.2f초 대기 " % delay
		_check(mark != null and dealt.size() == 1 and hero.fired.size() == 1, what + "실제 타격 신호")
		if m == null or mark == null or hero.fired.is_empty():
			continue
		var tick: int = hero.fired[0][0] - t
		# physics_frame에서 시작한 첫 공격 처리 틱의 오프셋은 0이다.
		_check(tick == normal_tick and tick + 1 == maxi(1, ceili(delay * 60.0))
			and hero.fired[0][2] and hero.fired[0][4] == 6.0,
			what + "평타와 같은 공격 차례에 적중과 대기 시작 " + str(tick + 1))
		var grip := m.weapon_hand
		var palm := m._palm("R")
		# 현재 도끼 손잡이 끝을 로컬 좌표로 직접 대조한다.
		var end := grip.global_transform * (Vector3.DOWN * 0.243612)
		var forward := (foe.global_position - hero.global_position).normalized()
		var cam := root.get_camera_3d()
		_check(grip.visible and palm.distance_to(grip.global_position) < 0.002, what + "손바닥 안에 자루 고정")
		_check((end - palm).dot(forward) > 0.0 and (m.tip_position() - palm).dot(forward) < 0.0,
			what + "도끼날은 뒤로 자루는 앞으로")
		_check(cam.unproject_position(end).distance_to(cam.unproject_position(mark.global_position)) < 0.1,
			what + "실제 자루 끝과 타격 표시가 0.1px 이내")


func _eligible() -> bool:
	return BR._can_strike(hero, foe, DEF)


func _selection() -> void:
	_setup()
	await _ticks(2)
	_check(DEF.candidate and DEF.tier == "basic" and DEF.cooldown == 6.0 and DEF.duration == 0.85, "일반 미배정 후보와 기본 수치")
	var assigned := false
	for entry in E.CLASS_LOADOUTS.values():
		for slots in entry.values():
			assigned = assigned or ID in slots
	for slots in E.LOOK_SKILLS.values():
		assigned = assigned or ID in slots.values()
	_check(not assigned and not E.has_unlocked(hero.merc_data, ID), "본편 개인 및 직업 고정 슬롯 유지")
	_check(_eligible(), "지점에서 서로를 노리는 근접 적")
	_check(E.cast(DEF, HOME, 100, 4.0, field, hero, foe) == 0, "무기 표식이 없는 직접 호출 거부")
	_check(E.cast(DEF, HOME, 100, 4.0, field) == 0, "시전자 없는 별도 발동 거부")
	hero.defense_point = HOME + Vector3.BACK * 3.001
	_check(not _eligible(), "지점에서 3유닛 초과 제외")
	hero.defense_point = HOME + Vector3.BACK * 3.0
	_check(_eligible(), "지점 경계 3유닛 포함")
	hero.defense_point = HOME
	foe.global_position = HOME + Vector3.RIGHT * (foe.attack_range + 0.01)
	_check(not _eligible(), "적이 근접 사거리 밖에서 추격하는 중")
	foe.global_position = HOME + Vector3.RIGHT * foe.attack_range
	_check(_eligible(), "적의 실제 근접 사거리 경계")
	foe.position = CONTACT
	foe.state = EnemyActor3D.EnemyState.MOVE
	_check(not _eligible(), "공격 상태가 아닌 적")
	foe.state = EnemyActor3D.EnemyState.ATTACK
	for role in [R.CHARGER, R.ASSASSIN, R.BERSERKER, R.GUARD, R.DISRUPTOR]:
		foe.role = role
		_check(_eligible(), "일반 근접 허용 " + str(R.keys()[role]))
	for role in [R.BOSS, R.SIEGE, R.COMMANDER, R.RANGED, R.SUPPORT]:
		foe.role = role
		_check(not _eligible(), "일반 근접 이외 제외 " + str(R.keys()[role]))
	foe.role = R.CHARGER
	foe.set_meta("tier", "elite")
	_check(not _eligible(), "정예 등급 제외")
	foe.set_meta("tier", "common")
	foe.on_wall = true
	_check(not _eligible(), "성벽 위 적 제외")
	foe.on_wall = false
	foe.position.y += 0.22
	_check(not _eligible(), "다른 높이 제외")
	foe.position = CONTACT
	foe.add_to_group(&"ghosts_3d")
	_check(not _eligible(), "망령 제외")
	foe.remove_from_group(&"ghosts_3d")
	hero.on_wall = true
	_check(not _eligible(), "성벽 위 시전자 제외")
	hero.on_wall = false
	hero.state = M.RETREAT
	_check(not _eligible(), "후퇴 중 발동 불가")
	hero.state = M.ATTACK
	hero.merc_data.merc_class = C.SWORDSMAN
	_check(not _eligible(), "검사에게 전사 슬롯 미적용")
	hero.merc_data.merc_class = C.WARRIOR
	var other := _new_foe(HOME + Vector3.BACK * 3.0)
	hero._target = other
	_check(not _eligible(), "현재 무기 표적 외의 적 미선택")
	hero._target = foe
	foe._target = _new_merc(CONTACT + Vector3.RIGHT * 2.8, false)
	_check(not _eligible(), "옆 아군을 공격하는 적 제외")
	foe._target = hero
	foe._panic_left = 0.2
	_check(not _eligible(), "공격할 수 없는 도주 중인 적")
	foe._panic_left = 0.0
	var wall := StaticBody3D.new()
	wall.collision_layer = CollisionLayers3D.WALL
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.2, 5, 3)
	collider.shape = box
	wall.add_child(collider)
	wall.position = CONTACT.lerp(HOME, 0.5) + Vector3.UP * 1.25
	field.add_child(wall)
	await _ticks(2)
	_check(not _eligible(), "벽 너머 자루 타격 금지")
	wall.free()
	var gate := GATE.instantiate() as Gate3D
	gate.setup("west")
	gate.position = CONTACT.lerp(HOME, 0.5)
	field.add_child(gate)
	gate.set_closed()
	await _ticks(2)
	_check(not _eligible(), "닫힌 성문 너머 제외")
	gate.set_open(true)
	await _ticks(2)
	_check(_eligible(), "같은 지점에서 개문 시 복구")


func _fallback() -> void:
	_setup()
	hero.defense_point += Vector3.RIGHT * 4.0
	await _swing()
	_check(dealt.size() == 1 and dealt[0][1] == 100 and not hero._skill_cds.has(ID), "위치 무효 시 평타와 대기 미소모")
	_setup([ID])
	foe._target = _new_merc(CONTACT + Vector3.RIGHT * 2.8, false)
	await _swing()
	_check(strikes.is_empty() and dealt.size() == 1 and dealt[0][1] == 100, "아군을 향하는 적에게는 평타")
	_setup(["axe_sunder", ID])
	foe.armor = 0.8
	hero.defense_point += Vector3.BACK * 3.25
	await _swing()
	_check(hero.last_skill == E.SKILLS.axe_sunder.name and not hero._skill_cds.has(ID), "버팀 무효 시 다음 유효 기술 발동")
	_setup([ID, "axe_sunder"])
	foe.armor = 0.8
	await _swing()
	_check(hero.last_skill == E.SKILLS.axe_sunder.name and not hero._skill_cds.has(ID), "상위 기술 우선순위 보존")
	_check(hero.fired[0][3] == &"stance/slot", "다른 기술에 자루 동작 미사용")
	_setup([ID, "axe_iron_standard"])
	hero.set_physics_process(true)
	await _ticks(10)
	_check(hero._model3d._player.current_animation == &"brace/slot", "수신자가 없는 군령은 건너뛰고 이 차례의 자루를 준비")
	await _swing()
	_check(hero._brace_guard != null and hero.last_skill == DEF.name and not hero._skill_cds.has("axe_iron_standard"),
		"같은 선별 결과로 준비와 적중 처리")
	_setup()
	hero.set_physics_process(true)
	await _ticks(10)
	_check(hero._model3d._player.current_animation == &"brace/slot", "상호 공격 조건에서만 자루 준비")
	foe._target = _new_merc(CONTACT + Vector3.RIGHT * 2.8, false)
	await _swing()
	_check(hero.fired[0][3] == &"stance/slot" and dealt[0][1] == 100, "타격 전 상대가 돌아서면 원래 동작과 평타")
	_check(not hero._skill_cds.has(ID) and hero._brace_guard == null and strikes.is_empty(), "준비 취소에는 버팀·기술 대기·이펙트 없음")
	_setup()
	hero.set_physics_process(true)
	await _ticks(17)
	_check(hero.fired.is_empty() and hero._model3d._player.current_animation == &"brace/slot", "표식 직전까지 유지한 자루 준비")
	foe._target = null
	await _ticks(1)
	_check(hero.fired.size() == 1 and hero.fired[0][3] == &"stance/slot" and dealt[0][1] == 100 \
		and not hero._skill_cds.has(ID), "타격 틱에 상대가 표적을 놓으면 평타로 복귀")
	_setup()
	hero.order_attack(foe)
	var home := hero.defense_point
	await _swing()
	_check(hero._brace_guard != null and hero.get_order_target() == foe and hero.defense_point == home, "제자리 직접 추격 명령 유지")
	_setup()
	hero._model3d._motion_turn = 1
	await _swing()
	_check(hero.fired[0][3] == &"brace/notch" and hero.fired[0][2], "두 번째 클립도 기존 표식에서 타격")
	_check(hero._model3d._player.get_animation(&"brace/notch").get_marker_time(&"release") == hero._model3d._player.get_animation(&"stance/notch").get_marker_time(&"release"), "두 번째 클립 표식 유지")
	_setup()
	foe.current_hp = 95
	await _swing()
	_check(dealt[0][1] == 95 and hero._brace_guard == null and hero.fired[0][4] == 6.0, "표적 처치도 대기 소모, 버팀 없음")
	_check(strikes.size() == 1 and blocks.is_empty(), "처치 시 자루 타격만 발생")


func _sources() -> void:
	await _arm()
	var other := _new_foe(HOME + Vector3.BACK * 2.95)
	await _ticks(2)
	var t := Engine.get_physics_frames()
	_check(_hit(other) == 40 and hero._brace_guard != null, "다른 적의 선타는 감경과 소비 없음")
	_check(_hit(foe) == 30 and hero._brace_guard == null, "같은 틱의 지정 상대에게 1회 방어")
	_check(_hit(foe) == 40 and _hit(other) == 40, "같은 틱 후속 타격 원래 수치")
	_check(t == Engine.get_physics_frames() and blocks.size() == 1 and hits.size() == 4, "동일 틱 실제 네 번 타격에 막기는 한 번")
	await _arm()
	other = _new_foe(HOME + Vector3.BACK * 2.95)
	await _ticks(2)
	_check(_hit(foe) == 30 and _hit(other) == 40 and blocks.size() == 1, "선후가 반대여도 지정 적만 감소")
	await _arm()
	other = _new_foe(HOME + Vector3.BACK * 2.95)
	await _ticks(2)
	_hit(other, 50)
	await _ticks(17)
	_check(hero._brace_guard != null and _hit(foe) == 30, "다른 적의 선타 뒤 시간차를 둔 본래 상대")
	await _arm()
	hero.hit_taken.connect(_again, CONNECT_ONE_SHOT)
	var before := hero.current_hp
	_hit(foe)
	_check(before - hero.current_hp == 70 and blocks.size() == 1, "피격 신호 안의 같은 적 재타는 소비 후 일반 피해")
	await _arm()
	other = _new_foe(HOME + Vector3.BACK * 2.9)
	await _ticks(2)
	hero._target = other
	_check(_hit(other) == 40 and _hit(foe) == 30, "전사의 표적 변경으로 버티는 상대가 바뀌지 않음")
	await _arm()
	foe.role = R.RANGED
	foe.attack_range = 27.0
	_check(_hit(foe) == 40 and hero._brace_guard != null, "같은 개체의 원거리 사격도 평소 피해")
	foe.role = R.SIEGE
	foe.attack_range = EnemyActor3D.ATTACK_RANGE
	_check(_hit(foe) == 40 and hero._brace_guard != null, "공성 피해 미소모")
	foe.role = R.CHARGER
	hero.take_damage(8)
	_check(hits.back()[1] == 8 and hero._brace_guard != null, "직접 호출·환경 피해 미소모")
	Runes3D.burn(hero, 9, 1.0)
	var burn := hero.get_node(^"RuneBurn")
	burn._tick = 0.001
	burn._process(0.01)
	_check(hits.back()[1] == 9 and hero._brace_guard != null and blocks.is_empty(), "실제 룬 화상 틱에 미소모")
	_check(_hit(foe) == 30 and blocks.size() == 1, "근접 공격으로만 소비")
	_setup()
	foe.rune_fx = {"fire":1.0}
	_check(_hit(foe) == 40 and hero.get_node(^"RuneBurn").per_second == 10, "일반 공격과 불 룬 기존 수치")
	await _arm()
	foe.rune_fx = {"fire":1.0}
	_check(_hit(foe) == 30 and hero.get_node(^"RuneBurn").per_second == 10, "막아도 룬의 별도 피해는 원래 공격력 기준")
	_check(foe.attack_damage == 40 and foe._attack_cd == foe.attack_interval, "적 원본 위력과 공격 주기 보존")


func _again(_amount: int) -> void:
	_hit(foe)


func _force_evade() -> void:
	for n in 100:
		seed(n)
		if randf() < Runes3D.evade_chance({"steam":1.0}):
			seed(n)
			return


func _mitigation() -> void:
	await _arm()
	_check(_hit(foe, 0) == 0 and hero._brace_guard != null, "무효 공격 미소모")
	hero.rune_fx = {"steam":1.0}
	_force_evade()
	_check(_hit(foe) == 0 and hero._brace_guard != null and blocks.is_empty(), "수증기 룬 회피에는 버팀 유지")
	hero.rune_fx = {}
	_check(_hit(foe) == 30 and hero._brace_guard == null, "회피 직후 첫 유효 근접 피해에 사용")
	await _arm()
	hero.apply_tactic_shield(52, 1.0)
	_check(_hit(foe) == 0 and hero.tactic_shield == 12 and blocks.is_empty(), "보호막이 전부 흡수하면 효과음·파편 없음")
	_check(hero._brace_guard != null and _hit(foe) == 21 and hero.tactic_shield == 0, "부분 흡수 후 체력 피해 28을 21로 감소")
	await _arm()
	hero.set_meta(ImmortalKnight3D.ALLY_UNTIL_META, Time.get_ticks_msec() + 1000)
	hero.set_meta(ImmortalKnight3D.SHIELD_META, 48.0)
	_check(_hit(foe) == 0 and hero._brace_guard != null, "기사 보호 갑주에 전부 흡수된 경우 유지")
	_check(_hit(foe) == 24 and hero._brace_guard == null, "갑주 잔량 8 소진 뒤 32에서 24로 감소")
	for kit in [[], [ID]]:
		_setup(kit)
		await _swing()
		hero.potion_damage_taken_multiplier = 0.5
		hero.rune_fx = {"earth":1.0}
		hero.apply_tactic_shield(4, 1.0)
		hero.set_meta(ImmortalKnight3D.ALLY_UNTIL_META, Time.get_ticks_msec() + 1000)
		hero.set_meta(ImmortalKnight3D.SHIELD_META, 4.0)
		var value := _hit(foe, 100)
		_check(value == (32 if kit.is_empty() else 24), "물약·대지 룬·방패·기사 갑주를 거친 피해 " + str(value))
		_check(hero.tactic_shield == 0 and hero.get_meta(ImmortalKnight3D.SHIELD_META) == 0.0, "버팀 여부와 무관하게 보호막 잔량 동일")
		_check(_hit(foe, 100) == 40, "다음 타격에 물약과 대지 룬만 적용")
	await _arm()
	_check(_hit(foe, 1) == 1 and hero._brace_guard != null and blocks.is_empty(), "반올림 후 체력 차이가 없으면 방어 성공 아님")
	_check(_hit(foe, 10) == 8 and blocks.size() == 1, "피해 7.5는 기존 방어와 같은 반올림")
	await _arm()
	hero.current_hp = 35
	_check(_hit(foe) == 30 and hero.alive and hero.current_hp == 5, "치명타가 될 피해도 차감 전에 한 번 감소")
	_setup()
	foe.armor = 0.8
	await _swing()
	_check(dealt[0][1] == 76 and hero._brace_guard != null, "적 갑주 계산 보존")
	_setup()
	foe.rune_fx = {"steam":1.0}
	hero.attack_performed.connect(func(_target): _force_evade(), CONNECT_ONE_SHOT)
	await _swing()
	_check(dealt.is_empty() and hero._brace_guard != null and hero.fired[0][4] == 6.0, "자루를 회피해도 살아 있는 상대와 버팀 시작")


func _rune_actions() -> void:
	_setup()
	hero.rune_fx = {"fire":1.0}
	await _swing()
	_check(dealt.size() == 1 and dealt[0][1] == 95, "불 룬과 함께 써도 자루 피해는 한 번")
	var burn := foe.get_node_or_null(^"RuneBurn")
	_check(burn != null and burn.per_second == 12, "자루 피해 95에 기술 불 룬 12.5% 적용")
	var action := Runes3D.Combat.state(hero)
	_check(action.get("actions", 0) == 1 and not DEF.has("rune_action"), "룬 행동 1회, 기술 정의 원본 유지")
	var hp := hero.current_hp
	Runes3D.Combat.derived(hero, 12)
	_check(hp - hero.current_hp == 12 and hero._brace_guard != null, "별도 룬 피해는 출처 없는 타격으로 처리")
	_check(_hit(foe) == 30 and action.get("actions", 0) == 1, "방어 후 시전자 공격 룬 추가 발동 없음")
	_setup()
	hero.rune_fx = {"earth":1.0}
	await _swing()
	var shield := Runes3D.Combat.state(hero)
	_check(shield.get("earth", 0) == 64, "기술 대지 룬으로 체력 1600의 4% 보호막")
	_check(_hit(foe) == 0 and shield.get("earth", 0) == 32 and hero._brace_guard != null, "대지 룬 감경 후 보호막 먼저 사용")
	_check(_hit(foe) == 0 and shield.get("earth", 0) == 0 and blocks.is_empty(), "보호막 마지막 32 소진 시 버팀 유지")
	_check(_hit(foe) == 24 and blocks.size() == 1 and hero._brace_guard == null, "실제 체력에 닿는 32만 24로 감소")


func _clocks() -> void:
	await _arm()
	await _ticks(50)
	_check(hero._brace_guard != null and is_equal_approx(hero._brace_guard.remaining, 1.0 / 60.0), "1배속 50틱째 한 틱 유효")
	_check(_hit(foe) == 30, "만료 직전 마지막 타격")
	await _arm()
	await _ticks(51)
	_check(hero._brace_guard == null and blocks.is_empty(), "0.85초 즉시 만료")
	_check(_hit(foe) == 40 and not hero.has_node(^"BraceStrike"), "일반 피해로 복귀하고 잔여 효과 없음")
	_setup()
	hero.set_physics_process(true)
	await _ticks(10)
	var before := hero._model3d.time_to_release()
	clock.set_time_scale(0.0)
	await _ticks(16)
	_check(paused and before > 0.0 and hero._model3d.time_to_release() == before and hero.fired.is_empty(), "준비 중 전술 정지")
	clock.set_time_scale(1.0)
	await _swing()
	_check(hero._brace_guard != null and hero.fired.size() == 1, "재개 후 같은 무기 표식에서 1회 타격")
	hero.set_physics_process(true)
	await _ticks(9)
	var guard := hero._brace_guard
	var left := guard.remaining
	var cd := float(hero._skill_cds[ID])
	var animation := hero._model3d._player.current_animation_position
	clock.set_time_scale(0.0)
	await _ticks(40)
	_check(guard.remaining == left and hero._skill_cds[ID] == cd and guard._indicator.is_visible_in_tree(), "정지 중 버팀 시간·표시·대기 동결")
	_check(hero._model3d._player.current_animation_position == animation, "정지 중 전사 무기 위치 유지")
	clock.set_time_scale(2.0)
	await _ticks(1)
	left = guard.remaining
	cd = hero._skill_cds[ID]
	await _ticks(10)
	_check(is_equal_approx(left - guard.remaining, 1.0 / 3.0), "2배속 10틱은 전술 시간 1/3초")
	_check(is_equal_approx(cd - float(hero._skill_cds[ID]), 1.0 / 3.0), "기술 재사용도 같은 배속")
	_check(_hit(foe) == 30 and hero._brace_guard == null, "2배속 중 최초 1회 감소")
	await _arm()
	await _ticks(25)
	_check(hero._brace_guard != null and is_equal_approx(hero._brace_guard.remaining, 1.0 / 60.0), "2배속 25틱 후 약 0.0167초 유지")
	await _ticks(1)
	_check(hero._brace_guard == null and _hit(foe) == 40, "2배속 26틱에 만료")
	clock.set_time_scale(1.0)
	await _ticks(3)
	_setup()
	hero.merc_data.attack_interval = 1.2
	hero.set_physics_process(true)
	await _ticks(370)
	_check(strikes.size() == 1 and hero.fired.size() > 3 and hero._skill_cds[ID] > 0.0, "첫 발동 뒤 6초 전까지 일반 평타만 사용")
	await _ticks(105)
	_check(strikes.size() == 2 and strikes[1] - strikes[0] >= 360, "재사용 가능해진 뒤 다음 공격 차례에 재시전")
	_check(hero.fired.back()[2] and str(hero.fired.back()[3]).begins_with("brace/"), "재발동에도 원본 무기 표식과 자루 자세")
	hero.set_physics_process(false)


func _endings() -> void:
	await _arm()
	var point := hero.defense_point
	hero.retreat(HOME + Vector3.BACK * 10.0)
	_check(hero.state == M.RETREAT and hero._brace_guard == null, "후퇴 명령 즉시 버팀 해제")
	_check(_hit(foe) == 40 and strikes.size() == 1 and blocks.is_empty(), "같은 틱 후퇴 중 일반 피해")
	_check(point == hero.defense_point, "기술이 방어 위치를 옮기지 않음")
	await _arm()
	foe.die()
	_check(hero._brace_guard == null and blocks.is_empty(), "연결된 적 사망 즉시 해제")
	await _arm()
	var original := foe.get_instance_id()
	foe.free()
	foe = _new_foe(CONTACT)
	await _ticks(2)
	_check(hero._brace_guard == null and original != foe.get_instance_id() and _hit(foe) == 40, "같은 자리에 재생성한 다른 적에게 승계 금지")
	await _arm()
	var node := hero._brace_guard
	hero.die()
	_check(hero._brace_guard == null and not node.is_visible_in_tree(), "전사 사망 즉시 표시와 제약 해제")
	await _ticks(3)
	_check(not is_instance_valid(node), "전사 사망 뒤 남은 노드 없음")
	await _arm()
	node = hero._brace_guard
	hero.queue_free()
	await _ticks(3)
	_check(not is_instance_valid(node) and foe.alive, "전사를 장면에서 제거하면 적에게 남은 상태 없음")
	await _arm()
	node = hero._brace_guard
	clock.set_time_scale(0.0)
	foe.free()
	_check(hero._brace_guard == null and not node.visible, "전술 정지 중 적이 사라져도 즉시 해제")
	clock.set_time_scale(1.0)
	await _ticks(3)
	await _arm()
	node = hero._brace_guard
	var mark := node._indicator
	field.free()
	await _ticks(4)
	_check(not is_instance_valid(node) and not is_instance_valid(mark), "장면 종료 후 방어와 표시 제거")
	_check(get_nodes_in_group(&"skill_vfx_3d").is_empty(), "자루 타격과 막기 잔상도 함께 정리")
