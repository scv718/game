extends SceneTree

## V4-003 Exact Dungeon Combat Outcome 검증.
## - depart() -> run_started -> begin_run(신호 실경로)으로 dungeon run을 자동 시작한다.
## - run1: 같은 프레임(physics tick 없음)에 살아 있는 적 전원을 take_damage로 제거하면
##   evaluate_outcome()이 run당 정확히 1회 "VICTORY"를 해소하고 dungeon CLEARED /
##   completion_count 1 / WaveManager dungeon clear 적용(applied size 1) / last_outcome
##   VICTORY / 2차 evaluate_outcome()=="" / phase RESOLVED 경유 IDLE 복귀 / 생존자 복귀 /
##   cleanup이 사망 기록을 만들지 않음을 검증한다.
## - run2: CLEARED -> READY 재진입(depart 2회차) 후 같은 프레임에 파티 전원 사망 ->
##   evaluate_outcome() "DEFEAT", dungeon FAILED / completion_count 유지(1) /
##   dungeon clear 재적용 없음(size 불변 1) / MERCENARY Death Ledger 2건(source_uid
##   고유) / 사망자는 복귀 목록에 없고 roster에서 dead / 재편성 거부를 검증한다.
## - run3(production 경로): FAILED 후 새 파티로 재출발. 일부 파티 사망은 결과를 확정하지
##   않고, 적 전멸 후 evaluate_outcome()을 직접 호출하지 않아도 died 신호 경로가 프레임
##   끝에 정확히 1회 VICTORY를 해소한다. 사망자 1명은 복귀하지 않고 1회만 기록된다.
##   반복 원정의 적 사망도 원정별 고유 source_uid로 Death Ledger에 모두 기록된다.
## - run4: 같은 프레임에 양측 전멸 -> V4-003 명세상 "" (미해소). 상태/신호 변화가 없음을
##   확인하고 수동 end_run으로 정리한다(설계 결정 필요 항목, COMBAT_HANDOFF.md 참조).
## - 모든 stage 함수의 끝 도달을 기록해, 스크립트 오류로 중간에 끊긴 stage가 있으면
##   FAIL로 처리한다. TIMEOUT은 종료 코드 1이다.
## - NOTE: standalone `-s` 모드에서는 autoload 이름 식별자(DungeonManager 등)가
##   entry-script 컴파일 시점에 미등록이라, dungeon_runtime.gd를 compile-time에
##   끌어들이는 DungeonRuntime.RunPhase/Outcome 참조는 사용하지 않는다. 해당 enum은
##   런타임 동적 call로만 접근한다.
##   DungeonState: DISCOVERED=0 READY=1 IN_PROGRESS=2 CLEARED=3 FAILED=4

const DUNGEON_ID := "ne_ruins"
const DYNAMIC_RUNTIME_SCRIPT := "res://scripts/dungeon_runtime.gd"

## 시작 전 settle frame(autoload/_ready 대기).
const SETTLE_FRAMES := 3
## queue_free flush 대기(재진입 전 arena 정리).
const FLUSH_FRAMES := 10
## 부분 사망 후 조기 해소가 없음을 관찰하는 프레임 수.
const OBSERVE_FRAMES := 3
const MAX_FRAMES := 800

const EXPECTED_STAGES := [
	"victory", "victory_cleanup", "defeat", "defeat_cleanup",
	"auto_partial", "auto_victory_kill", "auto_victory_resolved",
	"mutual_wipe", "mutual_wipe_settled", "final",
]

var _frame := 0
var _failures := 0
var _checks := 0
var _stage := 0
var _wait_until := 0
var _stages_done: Array = []

var _runtime: Node = null
var _rt_script: GDScript = null
var _dungeon_manager: Node = null
var _prep_manager: Node = null
var _roster: Node = null
var _ledger: Node = null
var _wave_manager: Node = null

var _run_outcomes: Array = []
var _phase_changed_to: Array = []

var _phase_idle := -1
var _phase_deployment := -1
var _phase_combat := -1
var _phase_resolved := -1
var _outcome_victory := -1
var _outcome_defeat := -1


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if cond:
		print("PASS: " + msg)
	else:
		print("FAIL: " + msg)
		_failures += 1


func _done(stage_name: String) -> void:
	_stages_done.append(stage_name)


func _wait(frames: int) -> void:
	_wait_until = _frame + frames


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame > MAX_FRAMES:
		print("V4003_ASSERTIONS=%d/%d" % [_checks - _failures, _checks])
		print("V4003_RESULT=TIMEOUT")
		quit(1)
		return true
	if _frame < _wait_until:
		return false
	match _stage:
		0:
			if _frame < SETTLE_FRAMES:
				return false
			_run_setup_and_victory()
			_wait(FLUSH_FRAMES)
		1:
			_check_victory_cleanup()
		2:
			_run_defeat()
			_wait(FLUSH_FRAMES)
		3:
			_check_defeat_cleanup()
		4:
			_run_auto_partial_death()
			_wait(OBSERVE_FRAMES)
		5:
			_run_auto_victory_kill()
			_wait(2)
		6:
			_check_auto_victory_resolved()
			_wait(FLUSH_FRAMES)
		7:
			_run_mutual_wipe()
			_wait(OBSERVE_FRAMES)
		8:
			_check_mutual_wipe_settled()
			_wait(FLUSH_FRAMES)
		9:
			_run_final_checks()
		_:
			_finish()
			return true
	_stage += 1
	return false


func _on_run_outcome(outcome: int, _dungeon_id: String) -> void:
	_run_outcomes.append(outcome)


func _on_phase_changed(_from: int, to: int) -> void:
	_phase_changed_to.append(to)


func _run_setup_and_victory() -> void:
	_dungeon_manager = root.get_node_or_null("DungeonManager")
	_prep_manager = root.get_node_or_null("DungeonPreparationManager")
	_roster = root.get_node_or_null("MercenaryRoster")
	_ledger = root.get_node_or_null("DeathLedger")
	_wave_manager = root.get_node_or_null("WaveManager")
	_check(_dungeon_manager != null and _prep_manager != null and _roster != null \
		and _ledger != null and _wave_manager != null, \
		"dungeon managers + roster + ledger + wave autoloads present")

	var game_time := root.get_node_or_null("GameTime")
	var threat := root.get_node_or_null("ThreatSystem")
	if game_time != null and game_time.has_method("set_auto_advance"):
		game_time.set_auto_advance(false)
	if threat != null and threat.has_method("set_auto_grow"):
		threat.set_auto_grow(false)
	if _wave_manager != null and _wave_manager.has_method("reset"):
		_wave_manager.reset()

	_rt_script = load(DYNAMIC_RUNTIME_SCRIPT)
	_check(_rt_script != null, "DungeonRuntime script loads at runtime (autoload scope)")
	var phase_map: Dictionary = _rt_script.get("RunPhase")
	var outcome_map: Dictionary = _rt_script.get("Outcome")
	_phase_idle = phase_map["IDLE"]
	_phase_deployment = phase_map["DEPLOYMENT"]
	_phase_combat = phase_map["COMBAT"]
	_phase_resolved = phase_map["RESOLVED"]
	_outcome_victory = outcome_map["VICTORY"]
	_outcome_defeat = outcome_map["DEFEAT"]
	_check(_phase_idle == 0 and _phase_combat == 2 and _outcome_victory == 1 \
		and _outcome_defeat == 2, "runtime enum cache matches source literals (RunPhase/Outcome)")
	_runtime = _rt_script.new()
	root.add_child(_runtime)
	_check(_runtime != null and is_instance_valid(_runtime), \
		"dynamic DungeonRuntime node wired into tree (run_started auto-connect)")
	_runtime.run_outcome.connect(_on_run_outcome)
	_runtime.phase_changed.connect(_on_phase_changed)

	_check(_dungeon_manager.create_dungeon(DUNGEON_ID) != null, "create dungeon instance")
	_check(_prep_manager.create_preparation(DUNGEON_ID), "create dungeon preparation")
	for id in ["v4003_m1", "v4003_m2"]:
		_check(_roster.add_mercenary(MercenaryData.new(id, id, \
			MercenaryData.MercClass.SWORDSMAN)), "roster add " + id)
		_check(_prep_manager.add_member(DUNGEON_ID, id)["ok"], "prep add " + id)

	# depart() → run_started → begin_run(자동, 동기). physics tick 전에 진행된다.
	var dep: Dictionary = _prep_manager.depart(DUNGEON_ID)
	_check(dep.get("ok", false), "valid party departs (run_started emitted)")
	_check(_runtime.is_run_active(), "runtime reports run active after depart")
	_check(_dungeon_manager.get_dungeon_state(DUNGEON_ID) \
		== DungeonDefinition.DungeonState.IN_PROGRESS, "dungeon state IN_PROGRESS")
	_check(_runtime.get_run_id() == "ne_ruins#1", \
		"run 1 has unique run id ne_ruins#1 (got %s)" % _runtime.get_run_id())
	_check(_runtime.get_phase() == _phase_combat, \
		"phase COMBAT (3 alive enemies) after auto begin_run")

	_check(_runtime.get_alive_party_count() == 2, "2 party actors alive")
	_check(_runtime.get_alive_enemy_count() == 3, "3 enemies spawned from encounter data")
	_check(_runtime.evaluate_outcome() == "", \
		"no premature resolution while both sides alive")

	# 같은 프레임(physics tick 이전)에 적 전원 lethal damage → 1차 해소.
	_kill_alive_enemies()
	_check(_runtime.get_alive_enemy_count() == 0, "all enemies killed by damage")
	_check(_runtime.evaluate_outcome() == "VICTORY", \
		"evaluate_outcome resolves VICTORY (enemies 0, party alive)")
	_check(_runtime.get_last_outcome() == _outcome_victory, \
		"get_last_outcome returns VICTORY")
	_check(_runtime.get_last_outcome_name() == "VICTORY", \
		"get_last_outcome_name returns VICTORY")
	_check(_dungeon_manager.get_dungeon_state(DUNGEON_ID) \
		== DungeonDefinition.DungeonState.CLEARED, "dungeon state CLEARED after victory")
	_check(_dungeon_manager.get_completion_count(DUNGEON_ID) == 1, \
		"completion_count incremented exactly once (1)")
	_check(_wave_manager.is_dungeon_clear_applied(DUNGEON_ID), \
		"WaveManager dungeon clear applied for this run")
	var snap: Dictionary = _wave_manager.get_wave_snapshot()
	_check((snap.get("applied_dungeon_clears", []) as Array).size() == 1, \
		"wave snapshot applied_dungeon_clears size 1")
	_check(_runtime.evaluate_outcome() == "", \
		"second evaluate_outcome returns empty (run resolves exactly once)")
	_check(_runtime.is_run_active() == false, "runtime inactive after victory resolution")
	_check(_runtime.get_phase() == _phase_idle, \
		"phase IDLE after victory (RESOLVED이 관찰됨)")
	_check(_sorted(_runtime.get_returned_alive_ids()) == ["v4003_m1", "v4003_m2"], \
		"both survivors returned after victory")
	_check(_runtime.get_last_run_id() == "ne_ruins#1", "last run id kept after end_run")
	_check(_roster.get_mercenary("v4003_m1").alive and _roster.get_mercenary("v4003_m2").alive, \
		"survivors still alive in MercenaryRoster")
	_check(_count_category("MERCENARY") == 0, "victory with no party loss records no MERCENARY death")
	_done("victory")


func _check_victory_cleanup() -> void:
	_check(_runtime.get_arena() == null, "arena released after victory")
	_check(get_nodes_in_group("enemies_3d").is_empty(), "no enemy actors remain after cleanup")
	_check(get_nodes_in_group("mercenaries_3d").is_empty(), \
		"no party actors remain after cleanup (despawn, not death)")
	_check(_count_category("MERCENARY") == 0, "cleanup despawn records no MERCENARY death")
	_check(_count_category("ENEMY") == 3, "exactly 3 ENEMY deaths after run 1")
	_check(_run_outcomes.size() == 1, "deferred death check did not re-emit run 1 outcome")
	_done("victory_cleanup")


func _run_defeat() -> void:
	root.get_node("GameTime")._day_number += 1
	# 재진입 준비: CLEARED -> READY(ALLOWED_TRANSITIONS) 후 preparation 재구성.
	_check(_dungeon_manager.mark_ready(DUNGEON_ID), "mark_ready allows CLEARED -> READY")
	_check(_dungeon_manager.get_dungeon_state(DUNGEON_ID) \
		== DungeonDefinition.DungeonState.READY, "dungeon state READY")
	_reprepare(["v4003_m1", "v4003_m2"], "2nd run")

	var dep: Dictionary = _prep_manager.depart(DUNGEON_ID)
	_check(dep.get("ok", false), "valid party departs again (re-entry run)")
	_check(_runtime.is_run_active(), "runtime reports 2nd run active")
	_check(_runtime.get_run_id() == "ne_ruins#2", "run 2 has a new run id ne_ruins#2")
	_check(_dungeon_manager.get_dungeon_state(DUNGEON_ID) \
		== DungeonDefinition.DungeonState.IN_PROGRESS, "dungeon state IN_PROGRESS (2nd run)")
	_check(_runtime.get_phase() == _phase_combat, "phase COMBAT on 2nd run")
	_check(_runtime.get_alive_party_count() == 2, "2 party actors alive (2nd run)")
	_check(_runtime.get_alive_enemy_count() == 3, "3 enemies alive (2nd run)")
	_check(_runtime.get_returned_alive_ids().is_empty(), \
		"returned list reset at new run start")
	_check(_runtime.evaluate_outcome() == "", "no premature resolution before party wipe")

	# 같은 프레임(physics tick 이전)에 파티 전원 lethal damage → 2차 해소.
	_kill_alive_party()
	_check(_runtime.get_alive_party_count() == 0, "all party actors killed by damage")
	_check(_runtime.evaluate_outcome() == "DEFEAT", \
		"evaluate_outcome resolves DEFEAT (party 0, enemies alive)")
	_check(_dungeon_manager.get_dungeon_state(DUNGEON_ID) \
		== DungeonDefinition.DungeonState.FAILED, "dungeon state FAILED after defeat")
	_check(_dungeon_manager.get_completion_count(DUNGEON_ID) == 1, \
		"completion_count unchanged on defeat (1)")
	var snap: Dictionary = _wave_manager.get_wave_snapshot()
	_check((snap.get("applied_dungeon_clears", []) as Array).size() == 1, \
		"no dungeon clear applied on defeat (applied size stays 1)")
	_check(_runtime.get_last_outcome() == _outcome_defeat, \
		"get_last_outcome returns DEFEAT after 2nd run")
	_check(_runtime.get_last_outcome_name() == "DEFEAT", "get_last_outcome_name returns DEFEAT")
	_check(_runtime.evaluate_outcome() == "", "second evaluate_outcome returns empty after defeat")
	_check(_runtime.get_returned_alive_ids().is_empty(), "dead party members are not returned")
	_check(not _roster.get_mercenary("v4003_m1").alive \
		and not _roster.get_mercenary("v4003_m2").alive, \
		"dead party members are dead in MercenaryRoster (permanent death)")
	_check(_count_category("MERCENARY") == 2, "each party death recorded once (2)")
	_done("defeat")


func _check_defeat_cleanup() -> void:
	_check(_runtime.is_run_active() == false, "runtime inactive after defeat resolution")
	_check(_runtime.get_phase() == _phase_idle, "phase back to IDLE after defeat resolution")
	_check(get_nodes_in_group("enemies_3d").is_empty(), "surviving enemies despawned after defeat")
	_check(_count_category("ENEMY") == 3, "defeat cleanup records no ENEMY death")
	_check(_count_category("MERCENARY") == 2, "MERCENARY deaths unchanged after defeat cleanup")
	_check(_run_outcomes.size() == 2, "deferred death checks did not re-emit run 2 outcome")
	_done("defeat_cleanup")


func _run_auto_partial_death() -> void:
	_check(_prep_manager.clear_preparation(DUNGEON_ID), "clear preparation after defeat")
	_check(_prep_manager.create_preparation(DUNGEON_ID), "recreate preparation after defeat")
	var rejected: Dictionary = _prep_manager.add_member(DUNGEON_ID, "v4003_m1")
	_check(not rejected["ok"] and rejected["reason"] == "Member is dead", \
		"dead mercenary cannot rejoin a party")
	var inn := root.get_node_or_null("InnCapacity")
	_check(inn != null and inn.get_mercenary_capacity() == 4 and _roster.get_count() == 2 \
		and _roster.get_alive_count() == 0, "fixture: 2 dead records, capacity 4")
	for id in ["v4003_m3", "v4003_m4", "v4003_m5"]:
		_check(_roster.add_mercenary(MercenaryData.new(id, id, \
			MercenaryData.MercClass.SWORDSMAN)), "roster add " + id)
		_check(_prep_manager.add_member(DUNGEON_ID, id)["ok"], "prep add " + id)
	_check(_roster.get_count() == 5 and _roster.get_alive_count() == 3, \
		"dead mercenaries do not occupy inn capacity (5 records, 3 alive, cap 4)")
	var dep: Dictionary = _prep_manager.depart(DUNGEON_ID)
	_check(dep.get("ok", false), "new party departs after FAILED (re-entry after defeat)")
	_check(_runtime.is_run_active(), "runtime reports 3rd run active")
	_check(_runtime.get_run_id() == "ne_ruins#3", "run 3 has run id ne_ruins#3")
	_check(_runtime.get_alive_party_count() == 3, "3 party actors alive (3rd run)")
	var m3: Node = _runtime.get_party_actor("v4003_m3")
	_check(m3 != null, "party actor v4003_m3 spawned")
	if m3 != null:
		m3.take_damage(999999)
	_done("auto_partial")


func _run_auto_victory_kill() -> void:
	_check(_runtime.is_run_active(), "partial party loss does not resolve the run")
	_check(_runtime.get_phase() == _phase_combat, "phase stays COMBAT after partial loss")
	_check(_dungeon_manager.get_dungeon_state(DUNGEON_ID) \
		== DungeonDefinition.DungeonState.IN_PROGRESS, "dungeon still IN_PROGRESS after partial loss")
	_check(_run_outcomes.size() == 2, "no outcome emitted after partial loss")
	_check(_runtime.get_alive_party_count() == 2, "2 party members still alive")
	# evaluate_outcome()을 직접 호출하지 않는다: died 신호 경로가 해소해야 한다.
	_kill_alive_enemies()
	_done("auto_victory_kill")


func _check_auto_victory_resolved() -> void:
	_check(_runtime.is_run_active() == false, "production death path auto-resolved the run")
	_check(_run_outcomes.size() == 3 and _run_outcomes[2] == _outcome_victory, \
		"run 3 emitted exactly one VICTORY outcome")
	_check(_dungeon_manager.get_dungeon_state(DUNGEON_ID) \
		== DungeonDefinition.DungeonState.CLEARED, "dungeon CLEARED by auto resolution")
	_check(_dungeon_manager.get_completion_count(DUNGEON_ID) == 2, "completion_count 2 after run 3")
	_check(_runtime.evaluate_outcome() == "", "re-evaluate after auto resolution is a no-op")
	_check(_dungeon_manager.get_completion_count(DUNGEON_ID) == 2, \
		"re-evaluate does not increment completion_count")
	_check(_sorted(_runtime.get_returned_alive_ids()) == ["v4003_m4", "v4003_m5"], \
		"only survivors returned (dead v4003_m3 excluded)")
	_check(not _roster.get_mercenary("v4003_m3").alive, "v4003_m3 stays dead in roster")
	_check(_count_source("v4003_m3") == 1, "v4003_m3 death recorded exactly once")
	_check(_count_category("MERCENARY") == 3, "MERCENARY deaths total 3")
	_check(_count_category("ENEMY") == 6, \
		"repeat-run enemy deaths are recorded (6 ENEMY records over 2 victories)")
	_check(_ledger.has_record_for_source("ne_ruins#3/enc_Ruins Guard_0"), \
		"enemy source_uid carries the run id")
	_done("auto_victory_resolved")


func _run_mutual_wipe() -> void:
	root.get_node("GameTime")._day_number += 1
	_check(_dungeon_manager.mark_ready(DUNGEON_ID), "mark_ready after auto victory")
	_reprepare(["v4003_m4", "v4003_m5"], "4th run")
	var dep: Dictionary = _prep_manager.depart(DUNGEON_ID)
	_check(dep.get("ok", false), "4th run departs")
	_kill_alive_enemies()
	_kill_alive_party()
	_check(_runtime.evaluate_outcome() == "DEFEAT", "mutual wipe is a defeat")
	_done("mutual_wipe")


func _check_mutual_wipe_settled() -> void:
	_check(_run_outcomes.size() == 4, "mutual wipe emits one defeat (deferred check included)")
	_check(_dungeon_manager.get_dungeon_state(DUNGEON_ID) \
		== DungeonDefinition.DungeonState.FAILED, "mutual wipe closes the dungeon run as failed")
	_check(_dungeon_manager.get_completion_count(DUNGEON_ID) == 2, "mutual wipe adds no completion")
	_check(_count_category("MERCENARY") == 5 and _count_category("ENEMY") == 9, \
		"mutual wipe deaths each recorded once (5 MERCENARY, 9 ENEMY)")
	_check(_runtime.end_run() == 0, "a resolved run needs no additional cleanup")
	_check(_runtime.get_last_outcome() == _outcome_defeat, \
		"the final outcome stays defeat after cleanup")
	_done("mutual_wipe_settled")


func _run_final_checks() -> void:
	_check(_runtime.is_run_active() == false and _runtime.get_phase() == _phase_idle, \
		"runtime idle after manual end_run")
	_check(_count_category("MERCENARY") == 5 and _count_category("ENEMY") == 9, \
		"manual cleanup records no death")
	_check(_run_outcomes == [_outcome_victory, _outcome_defeat, _outcome_victory, _outcome_defeat], \
		"run_outcome emitted exactly once per resolved run (V, D, V, D)")

	# phase 전이 히스토리: 모든 run DEPLOYMENT->COMBAT->RESOLVED->IDLE.
	var expected_tos: Array = []
	for _i in 4:
		expected_tos.append_array([_phase_deployment, _phase_combat, _phase_resolved, _phase_idle])
	_check(_phase_changed_to == expected_tos, \
		"observed phase transitions DEPLOYMENT->COMBAT->RESOLVED->IDLE per run")

	var merc_source_uids: Array = []
	for record in _ledger.get_all_records():
		if record.get_category() == "MERCENARY":
			merc_source_uids.append(record.source_uid)
	_check(_sorted(merc_source_uids) == ["v4003_m1", "v4003_m2", "v4003_m3", "v4003_m4", "v4003_m5"], \
		"MERCENARY deaths have distinct source_uids")
	_done("final")


func _reprepare(ids: Array, label: String) -> void:
	_check(_prep_manager.clear_preparation(DUNGEON_ID), "clear preparation (%s)" % label)
	_check(_prep_manager.create_preparation(DUNGEON_ID), "recreate preparation (%s)" % label)
	for id in ids:
		_check(_prep_manager.add_member(DUNGEON_ID, id)["ok"], "re-add %s (%s)" % [id, label])


func _count_category(category: String) -> int:
	var n := 0
	for record in _ledger.get_all_records():
		if record.get_category() == category:
			n += 1
	return n


func _count_source(source_uid: String) -> int:
	var n := 0
	for record in _ledger.get_all_records():
		if record.source_uid == source_uid:
			n += 1
	return n


func _sorted(values: Array) -> Array:
	var out := values.duplicate()
	out.sort()
	return out


func _kill_alive_enemies() -> void:
	var to_kill: Array = []
	for e in get_nodes_in_group("enemies_3d"):
		if e != null and is_instance_valid(e) and e.get("alive") == true:
			to_kill.append(e)
	for e in to_kill:
		if is_instance_valid(e):
			e.take_damage(999999)


func _kill_alive_party() -> void:
	for a in _runtime.get_alive_party_actor_nodes():
		if a != null and is_instance_valid(a):
			a.take_damage(999999)


func _finish() -> void:
	_check(_stages_done == EXPECTED_STAGES, \
		"every test stage ran to completion (%s)" % str(_stages_done))
	var passed := _checks - _failures
	print("V4003_ASSERTIONS=%d/%d" % [passed, _checks])
	print("V4003_RESULT=" + ("PASS" if _failures == 0 else "FAIL"))
	quit(0 if _failures == 0 else 1)


func _initialize() -> void:
	pass
