extends SceneTree

## V4-004 Dungeon Reward / Threat Reporting / Return Loop 검증.
## 실제 depart -> run_started -> begin_run 경로와 died 신호 자동 해소(V4-003)를 사용한다.
## evaluate_outcome()을 직접 호출하지 않는다.
## - run1 VICTORY(정산자 없음): 원정 ID ne_ruins#1로 기존 보상 테이블 내용이 1회 결정되고
##   economy_unavailable로 pending 유지. VillageResources 재고는 변하지 않는다(무단 지급 없음).
##   위협도는 기존 dungeon_id 키로 1회 적용, 생존자 복귀.
## - 정산자 주입(테스트 기록용 double): 첫 요청 실패(capacity_exceeded)는 pending 유지,
##   같은 run_id·같은 내용 재시도 성공 시 settled. 재보고/재정산은 추가 요청 없음.
## - run2: CLEARED 상태에서 mark_ready 호출 없이 production depart로 재진입 -> 새 원정 ID
##   ne_ruins#2로 다시 1회 정산 요청. completion 2, 위협도 적용 목록은 기존 정책대로 1개.
## - 실제 경제 서비스(res://scripts/village_economy.gd)가 이 소스에 있을 때만 run3/run4에서
##   VillageResources 재고 +3/+1이 원정마다 정확히 1회 반영됨을 검증한다. 없으면
##   V4004_REAL_ECONOMY=NOT_RUN을 출력하며 그 검증을 PASS로 세지 않는다.
## - 마지막 run DEFEAT: 보상 청구 없음. 보상 테이블이 없는 던전은 no_table로 남는다.
## - 모든 stage 끝 도달을 확인한다. TIMEOUT/FAIL은 종료 코드 1.

const DUNGEON_ID := "ne_ruins"
const DYNAMIC_RUNTIME_SCRIPT := "res://scripts/dungeon_runtime.gd"
const ECONOMY_SCRIPT := "res://scripts/village_economy.gd"
const SETTLE_FRAMES := 3
const RESOLVE_FRAMES := 2
const FLUSH_FRAMES := 10
const MAX_FRAMES := 900
const EXPECTED_ENTRIES := [
	{"type": "material", "id": "arcane_dust", "amount": 3},
	{"type": "potion_material", "id": "ghost_essence", "amount": 1},
	{"type": "material", "id": "mooncap", "amount": 1},
]


## 정산 요청을 기록하는 테스트 double. 다음 응답 코드를 지정할 수 있다.
class RecordingSettler extends RefCounted:
	var calls: Array = []
	var next_ok := true
	var next_code := "committed"

	func grant_dungeon_rewards(run_id: String, entries: Array) -> Dictionary:
		calls.append({"run_id": run_id, "entries": entries.duplicate(true)})
		return {"ok": next_ok, "code": next_code, "request_id": run_id, "applied": next_ok}


var _frame := 0
var _failures := 0
var _checks := 0
var _stage := 0
var _wait_until := 0
var _stages_done: Array = []
var _expected_stages: Array = []

var _runtime: Node = null
var _dm: Node = null
var _prep: Node = null
var _roster: Node = null
var _wave: Node = null
var _vr: Node = null
var _settler := RecordingSettler.new()
var _economy: Variant = null
var _real_economy_present := false
var _stock_before := {}
var _outcomes: Array = []


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if cond:
		print("PASS: " + msg)
	else:
		print("FAIL: " + msg)
		_failures += 1


func _done(stage_name: String) -> void:
	_stages_done.append(stage_name)


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame > MAX_FRAMES:
		print("V4004_ASSERTIONS=%d/%d" % [_checks - _failures, _checks])
		print("V4004_RESULT=TIMEOUT")
		quit(1)
		return true
	if _frame < _wait_until or _frame < SETTLE_FRAMES:
		return false
	var steps: Array = _steps()
	if _stage >= steps.size():
		_finish()
		return true
	var wait: int = (steps[_stage] as Callable).call()
	_wait_until = _frame + wait
	_stage += 1
	return false


func _steps() -> Array:
	var steps: Array = [_setup, _start_victory.bind(1), _check_run1_pending, _settle_with_double,
		_start_victory.bind(2), _check_run2_settled]
	if _real_economy_present:
		steps.append_array([_use_real_economy, _start_victory.bind(3), _check_real_stock.bind(3, 1),
			_start_victory.bind(4), _check_real_stock.bind(4, 2)])
	steps.append_array([_start_defeat, _check_defeat_no_reward, _check_missing_table])
	return steps


func _setup() -> int:
	_dm = root.get_node_or_null("DungeonManager")
	_prep = root.get_node_or_null("DungeonPreparationManager")
	_roster = root.get_node_or_null("MercenaryRoster")
	_wave = root.get_node_or_null("WaveManager")
	_vr = root.get_node_or_null("VillageResources")
	_check(_dm != null and _prep != null and _roster != null and _wave != null and _vr != null, \
		"autoloads present")
	var game_time := root.get_node_or_null("GameTime")
	if game_time != null and game_time.has_method("set_auto_advance"):
		game_time.set_auto_advance(false)
	var threat := root.get_node_or_null("ThreatSystem")
	if threat != null and threat.has_method("set_auto_grow"):
		threat.set_auto_grow(false)
	_wave.reset()
	_real_economy_present = ResourceLoader.exists(ECONOMY_SCRIPT)
	_expected_stages = ["setup", "victory_1", "run1_pending", "settle_double", "victory_2",
		"run2_settled"]
	if _real_economy_present:
		_expected_stages.append_array(["real_economy", "victory_3", "stock_3", "victory_4",
			"stock_4"])
	_expected_stages.append_array(["defeat", "defeat_no_reward", "missing_table"])

	_runtime = (load(DYNAMIC_RUNTIME_SCRIPT) as GDScript).new()
	root.add_child(_runtime)
	_runtime.run_outcome.connect(func(o: int, _d: String) -> void: _outcomes.append(o))
	_check(_prep.create_preparation(DUNGEON_ID), "create preparation")
	for id in ["v4004_m1", "v4004_m2"]:
		_check(_roster.add_mercenary(MercenaryData.new(id, id, \
			MercenaryData.MercClass.SWORDSMAN)), "roster add " + id)
		_check(_prep.add_member(DUNGEON_ID, id)["ok"], "prep add " + id)
	for rid in ["arcane_dust", "ghost_essence"]:
		_stock_before[rid] = _vr.get_amount(rid)
	_done("setup")
	return 0


func _start_victory(n: int) -> int:
	root.get_node("GameTime")._day_number = n
	var dep: Dictionary = _prep.depart(DUNGEON_ID)
	_check(dep.get("ok", false), "run %d departs via production depart (no mark_ready call)" % n)
	_check(_runtime.get_run_id() == "ne_ruins#%d" % n, "run %d id is ne_ruins#%d" % [n, n])
	_check(_dm.get_run_reward("ne_ruins#%d" % n).is_empty(), "no reward claim before victory")
	for e in get_nodes_in_group("enemies_3d"):
		if is_instance_valid(e) and e.get("alive") == true:
			e.take_damage(999999)
	_done("victory_%d" % n)
	return RESOLVE_FRAMES


func _check_resolved_victory(n: int) -> void:
	_check(not _runtime.is_run_active() and _runtime.get_last_outcome_name() == "VICTORY", \
		"run %d auto-resolved VICTORY" % n)
	_check(_dm.get_completion_count(DUNGEON_ID) == n, "completion_count %d" % n)
	var returned: Array = _runtime.get_returned_alive_ids()
	returned.sort()
	_check(returned == ["v4004_m1", "v4004_m2"], "run %d survivors returned" % n)
	_check(_roster.get_mercenary("v4004_m1").alive and _roster.get_mercenary("v4004_m2").alive, \
		"run %d survivors alive in roster" % n)
	_check(_wave.is_dungeon_clear_applied(DUNGEON_ID), "threat clear applied under dungeon_id")
	_check((_wave.get_wave_snapshot().get("applied_dungeon_clears", []) as Array).size() == 1, \
		"threat dedupe policy unchanged (one applied dungeon_id)")
	_check(not _wave.is_dungeon_clear_applied("ne_ruins#%d" % n), \
		"reward run id is not used as the threat key")


func _check_run1_pending() -> int:
	_check_resolved_victory(1)
	var claim: Dictionary = _dm.get_run_reward("ne_ruins#1")
	_check(claim.get("status") == "pending" and claim.get("code") == "economy_unavailable", \
		"without an economy settler the reward stays pending (%s/%s)" \
		% [claim.get("status"), claim.get("code")])
	_check(claim.get("entries") == EXPECTED_ENTRIES, "claim uses the existing reward table entries")
	_check(_dm.get_pending_reward_run_ids() == ["ne_ruins#1"], "run 1 listed as unsettled")
	_check(_vr.get_amount("arcane_dust") == _stock_before["arcane_dust"] \
		and _vr.get_amount("ghost_essence") == _stock_before["ghost_essence"], \
		"no stock granted without the economy service (no silent add)")
	_done("run1_pending")
	return FLUSH_FRAMES


func _settle_with_double() -> int:
	_settler.next_ok = false
	_settler.next_code = "capacity_exceeded"
	_dm.set_reward_settler(_settler)
	_check(_settler.calls.size() == 1 and _settler.calls[0]["run_id"] == "ne_ruins#1" \
		and _settler.calls[0]["entries"] == EXPECTED_ENTRIES, \
		"injecting the settler requests run 1 settlement once with the run id")
	var claim: Dictionary = _dm.get_run_reward("ne_ruins#1")
	_check(claim.get("status") == "pending" and claim.get("code") == "capacity_exceeded", \
		"failed settlement stays pending with the failure code")
	_settler.next_ok = true
	_settler.next_code = "committed"
	claim = _dm.settle_run_rewards("ne_ruins#1")
	_check(claim.get("status") == "settled" and claim.get("code") == "committed", \
		"retry with the same run id settles")
	_check(_settler.calls.size() == 2 and _settler.calls[1] == _settler.calls[0], \
		"retry sends the same run id and the same entries")
	_dm.register_run_victory("ne_ruins#1", DUNGEON_ID)
	_dm.settle_run_rewards("ne_ruins#1")
	_check(_settler.calls.size() == 2, "re-reporting a settled run requests nothing more")
	_check(_dm.get_pending_reward_run_ids().is_empty(), "no unsettled runs remain")
	_done("settle_double")
	return 0


func _check_run2_settled() -> int:
	_check_resolved_victory(2)
	_check(_settler.calls.size() == 3 and _settler.calls[2]["run_id"] == "ne_ruins#2", \
		"second victory requests settlement once under a new run id")
	_check(_dm.get_run_reward("ne_ruins#2").get("status") == "settled", "run 2 reward settled")
	_check(_outcomes.size() == 2, "one run_outcome per resolved run")
	_done("run2_settled")
	return FLUSH_FRAMES


func _use_real_economy() -> int:
	_economy = (load(ECONOMY_SCRIPT) as GDScript).new(_vr)
	_dm.set_reward_settler(_economy)
	for rid in ["arcane_dust", "ghost_essence"]:
		_stock_before[rid] = _vr.get_amount(rid)
	_check(true, "real VillageEconomy injected as reward settler")
	_done("real_economy")
	return 0


func _check_real_stock(n: int, wins: int) -> int:
	_check_resolved_victory(n)
	var claim: Dictionary = _dm.get_run_reward("ne_ruins#%d" % n)
	_check(claim.get("status") == "settled" and claim.get("code") == "committed", \
		"run %d settled by real economy (%s)" % [n, claim.get("code")])
	_check(_vr.get_amount("arcane_dust") == _stock_before["arcane_dust"] + 3 * wins \
		and _vr.get_amount("ghost_essence") == _stock_before["ghost_essence"] + wins, \
		"real stock +3 arcane_dust / +1 ghost_essence per victory (%d wins)" % wins)
	var again: Dictionary = _economy.grant_dungeon_rewards("ne_ruins#%d" % n, EXPECTED_ENTRIES)
	_check(again.get("code") == "already_committed" and again.get("applied") == false, \
		"same run id re-report is already_committed")
	_check(_vr.get_amount("arcane_dust") == _stock_before["arcane_dust"] + 3 * wins, \
		"re-report adds no stock")
	_done("stock_%d" % n)
	return FLUSH_FRAMES


func _start_defeat() -> int:
	root.get_node("GameTime")._day_number += 1
	var dep: Dictionary = _prep.depart(DUNGEON_ID)
	_check(dep.get("ok", false), "defeat run departs")
	for a in _runtime.get_alive_party_actor_nodes():
		a.take_damage(999999)
	_done("defeat")
	return RESOLVE_FRAMES


func _check_defeat_no_reward() -> int:
	var run_id: String = _runtime.get_last_run_id()
	_check(_runtime.get_last_outcome_name() == "DEFEAT", "defeat auto-resolved")
	_check(_dm.get_run_reward(run_id).is_empty(), "defeat run %s has no reward claim" % run_id)
	_check(_dm.get_pending_reward_run_ids().is_empty(), "defeat leaves no pending reward")
	_check(_runtime.get_returned_alive_ids().is_empty(), "dead party is not returned")
	_done("defeat_no_reward")
	return 0


func _check_missing_table() -> int:
	var definition := DungeonDefinition.new("v4004_no_table")
	definition.reward_table_id = "v4004_missing_table"
	_check(_dm.register_definition(definition) and _dm.create_dungeon("v4004_no_table") != null, \
		"fixture dungeon without a reward table")
	var calls := _settler.calls.size()
	var claim: Dictionary = _dm.register_run_victory("v4004_no_table#1", "v4004_no_table")
	_check(claim.get("status") == "no_table" and claim.get("code") == "reward_table_missing", \
		"missing reward table is recorded, not reported as granted")
	_check(_settler.calls.size() == calls, "missing table requests no settlement")
	_check(_dm.register_run_victory("", DUNGEON_ID).is_empty(), "empty run id is rejected")
	_done("missing_table")
	return 0


func _finish() -> void:
	_check(_stages_done == _expected_stages, "every stage ran to completion (%s)" % str(_stages_done))
	print("V4004_REAL_ECONOMY=" + ("RUN" if _real_economy_present else "NOT_RUN"))
	print("V4004_ASSERTIONS=%d/%d" % [_checks - _failures, _checks])
	print("V4004_RESULT=" + ("PASS" if _failures == 0 else "FAIL"))
	quit(0 if _failures == 0 else 1)
