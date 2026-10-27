extends SceneTree

## 같은 용병이 마을 NIGHT 방어 Actor와 던전 arena Actor로 동시에 존재하지 않는지 검증.
## - NIGHT에 방어 구역이 있는 용병은 마을 Actor로 spawn된다.
## - 밤에 던전으로 출발하면 마을 Actor가 사망 기록 없이 정리되고 arena Actor 1개만 남는다.
## - 원정 진행 중 다음 NIGHT에는 마을에 다시 spawn되지 않는다.
## - 원정이 끝나면(VICTORY 자동 해소) 다음 NIGHT에 마을 방어로 복귀한다.
## 모든 stage 끝 도달을 확인하며 FAIL/TIMEOUT은 종료 코드 1.

const DUNGEON_ID := "ne_ruins"
const MAX_FRAMES := 400
const EXPECTED_STAGES := ["night_spawn", "depart_at_night", "next_night_on_run", "resolve",
	"night_after_return"]

var _frame := 0
var _failures := 0
var _checks := 0
var _stage := 0
var _wait_until := 0
var _stages_done: Array = []

var _game_time: Node = null
var _ledger: Node = null
var _roster: Node = null
var _prep: Node = null
var _roster3d: Node = null
var _runtime: Node = null


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if cond:
		print("PASS: " + msg)
	else:
		print("FAIL: " + msg)
		_failures += 1


func _initialize() -> void:
	var world_scene: Node = (load("res://scenes/world3d.tscn") as PackedScene).instantiate()
	root.add_child(world_scene)
	world_scene.add_child(load("res://scripts/navigation_manager_3d.gd").new())
	_roster3d = load("res://scripts/mercenary_roster_3d.gd").new()
	root.add_child(_roster3d)
	_runtime = load("res://scripts/dungeon_runtime.gd").new()
	root.add_child(_runtime)


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame > MAX_FRAMES:
		print("DUNGEON_VILLAGE_ACTOR_ASSERTIONS=%d/%d" % [_checks - _failures, _checks])
		print("DUNGEON_VILLAGE_ACTOR_RESULT=TIMEOUT")
		quit(1)
		return true
	if _frame < 8 or _frame < _wait_until:
		return false
	match _stage:
		0:
			_night_spawn()
		1:
			_depart_at_night()
		2:
			_next_night_on_run()
		3:
			_resolve()
		4:
			_night_after_return()
		_:
			_finish()
			return true
	_stage += 1
	_wait_until = _frame + 5
	return false


func _force_phase(target_phase: int) -> void:
	for _i in 60:
		if _game_time.get_phase() == target_phase:
			return
		_game_time.advance(0.5)


func _actors_for(id: String) -> int:
	var n := 0
	for a in get_nodes_in_group("mercenaries_3d"):
		if is_instance_valid(a) and not a.is_queued_for_deletion() and a.merc_data != null \
				and a.merc_data.id == id:
			n += 1
	return n


func _merc_records() -> int:
	var n := 0
	for r in _ledger.get_all_records():
		if r.get_category() == "MERCENARY":
			n += 1
	return n


func _night_spawn() -> void:
	_game_time = root.get_node("GameTime")
	_ledger = root.get_node("DeathLedger")
	_roster = root.get_node("MercenaryRoster")
	_prep = root.get_node("DungeonPreparationManager")
	_game_time.set_auto_advance(false)
	_game_time.set_durations(3.0, 1.0)
	for id in ["dva_m1", "dva_m2"]:
		var m := MercenaryData.new(id, id, MercenaryData.MercClass.SWORDSMAN)
		m.defense_zone = MercenaryData.DefenseZone.NORTH
		_check(_roster.add_mercenary(m) and _roster3d.add_mercenary(m), \
			"shared mercenary data registered in both rosters: " + id)
	_force_phase(GameTime.Phase.DAY)
	_force_phase(GameTime.Phase.NIGHT)
	_check(_actors_for("dva_m1") == 1 and _actors_for("dva_m2") == 1, \
		"defenders spawned once each in the village at night")
	_stages_done.append("night_spawn")


func _depart_at_night() -> void:
	_check(_prep.create_preparation(DUNGEON_ID), "create preparation")
	for id in ["dva_m1", "dva_m2"]:
		_prep.add_member(DUNGEON_ID, id)
	_check(_prep.depart(DUNGEON_ID).get("ok", false) and _runtime.is_run_active(), \
		"party departs at night")
	_check(_actors_for("dva_m1") == 1 and _actors_for("dva_m2") == 1, \
		"each departed mercenary has exactly one actor (arena), village actor released")
	_check(_roster3d.get_actor("dva_m1") == null, "village roster no longer tracks the actor")
	_check(_runtime.get_party_actor("dva_m1") != null, "arena actor exists for dva_m1")
	_stages_done.append("depart_at_night")


func _next_night_on_run() -> void:
	_check(_merc_records() == 0, "releasing the village actor recorded no death")
	_force_phase(GameTime.Phase.DAY)
	_force_phase(GameTime.Phase.NIGHT)
	_check(_runtime.is_run_active(), "run still active on the next night")
	_check(_roster3d.get_actor("dva_m1") == null and _actors_for("dva_m1") == 1, \
		"mercenary on a dungeon run is not spawned in the village")
	_stages_done.append("next_night_on_run")


func _resolve() -> void:
	for e in get_nodes_in_group("enemies_3d"):
		if is_instance_valid(e) and e.get("alive") == true:
			e.take_damage(999999)
	_stages_done.append("resolve")


func _night_after_return() -> void:
	_check(not _runtime.is_run_active() and _runtime.get_last_outcome_name() == "VICTORY", \
		"run resolved and party returned")
	_force_phase(GameTime.Phase.DAY)
	_force_phase(GameTime.Phase.NIGHT)
	_check(_actors_for("dva_m1") == 1 and _roster3d.get_actor("dva_m1") != null, \
		"returned mercenary defends the village again on the next night")
	_check(_merc_records() == 0, "no mercenary death recorded during the whole cycle")
	_stages_done.append("night_after_return")


func _finish() -> void:
	_check(_stages_done == EXPECTED_STAGES, "every stage ran (%s)" % str(_stages_done))
	print("DUNGEON_VILLAGE_ACTOR_ASSERTIONS=%d/%d" % [_checks - _failures, _checks])
	print("DUNGEON_VILLAGE_ACTOR_RESULT=" + ("PASS" if _failures == 0 else "FAIL"))
	quit(0 if _failures == 0 else 1)
