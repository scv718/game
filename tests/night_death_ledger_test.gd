extends SceneTree

## 반복 NIGHT 전투의 Death Ledger / Ghost 생명주기 검증.
## - NIGHT 1: 일반 적 3명 처치 -> ENEMY record 3건(서로 다른 source_uid).
## - NIGHT 2: 같은 spawner의 적 처치도 새 죽음으로 기록되어야 한다(이전 NIGHT id 재사용으로
##   duplicate guard에 버려지면 안 됨). NIGHT 1 record 1건이 Ghost로 돌아오고, Ghost 처치는
##   신규 record 없이 원본을 RESOLVED 처리한다.
## - NIGHT 3: RESOLVED 원본은 다시 나오지 않고 다른 PENDING record가 Ghost로 나온다.
## - 모든 record id/source_uid 고유, Ghost 사망이 record 수를 늘리지 않음.
## 모든 stage 끝 도달을 확인하며 FAIL/TIMEOUT은 종료 코드 1.
## 주의: -s 단독 기동이므로 autoload는 root.get_node로 접근한다.

const MAX_FRAMES := 600
const EXPECTED_STAGES := ["night1", "night2", "night2_ghost_killed", "night3"]

var _frame := 0
var _failures := 0
var _checks := 0
var _stage := 0
var _wait_until := 0
var _stages_done: Array = []

var _world: Node = null
var _game_time: Node = null
var _ledger: Node = null
var _spawner: Node = null
var _mix: Node = null
var _first_ghost_record := ""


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
	_world = world_scene
	_world.add_child(load("res://scripts/navigation_manager_3d.gd").new())
	root.add_child((load("res://scenes/camera_controller_3d.tscn") as PackedScene).instantiate())
	_spawner = load("res://scripts/first_encounter_spawner_3d.gd").new()
	_spawner.direction = "west"
	root.add_child(_spawner)
	_mix = load("res://scripts/ghost_spawn_mix.gd").new()
	root.add_child(_mix)


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame > MAX_FRAMES:
		print("NIGHT_LEDGER_ASSERTIONS=%d/%d" % [_checks - _failures, _checks])
		print("NIGHT_LEDGER_RESULT=TIMEOUT")
		quit(1)
		return true
	if _frame < 8 or _frame < _wait_until:
		return false
	match _stage:
		0:
			_night1()
		1:
			_night2()
		2:
			_night2_kill_ghost()
		3:
			_night3()
		_:
			_finish()
			return true
	_stage += 1
	_wait_until = _frame + 3
	return false


func _force_phase(target_phase: int) -> void:
	for _i in 60:
		if _game_time.get_phase() == target_phase:
			return
		_game_time.advance(0.5)


func _next_night() -> void:
	_force_phase(GameTime.Phase.DAY)
	_force_phase(GameTime.Phase.NIGHT)


func _regular_enemies() -> Array:
	var out: Array = []
	for e in get_nodes_in_group("enemies_3d"):
		if is_instance_valid(e) and e.get("alive") == true and not e.is_in_group("ghosts_3d"):
			out.append(e)
	return out


func _ghosts() -> Array:
	var out: Array = []
	for g in get_nodes_in_group("ghosts_3d"):
		if is_instance_valid(g) and g.get("alive") == true:
			out.append(g)
	return out


func _kill(nodes: Array) -> void:
	for n in nodes:
		if is_instance_valid(n):
			n.take_damage(999999)


func _record_count() -> int:
	return _ledger.get_all_records().size()


func _night1() -> void:
	_game_time = root.get_node("GameTime")
	_ledger = root.get_node("DeathLedger")
	_game_time.set_auto_advance(false)
	_game_time.set_durations(3.0, 1.0)
	var threat := root.get_node_or_null("ThreatSystem")
	if threat != null and threat.has_method("set_auto_grow"):
		threat.set_auto_grow(false)
	_check(_record_count() == 0, "ledger starts empty")
	_next_night()
	_check(_game_time.get_phase() == GameTime.Phase.NIGHT, "night 1 reached")
	var enemies := _regular_enemies()
	_check(enemies.size() == 3, "night 1 spawned 3 regular enemies (%d)" % enemies.size())
	_kill(enemies)
	_check(_record_count() == 3, "night 1 kills recorded (3)")
	_stages_done.append("night1")


func _night2() -> void:
	_next_night()
	_check(_game_time.get_phase() == GameTime.Phase.NIGHT and _game_time.get_day_number() == 2, \
		"night 2 reached")
	var ghosts := _ghosts()
	_check(ghosts.size() == 1, "one night-1 death returns as a ghost on night 2")
	if not ghosts.is_empty():
		_first_ghost_record = ghosts[0].source_record_id
	var enemies := _regular_enemies()
	_check(enemies.size() == 2, "ghost consumes one regular slot (2 regular)")
	_kill(enemies)
	_check(_record_count() == 5, "night 2 regular kills are new deaths (ledger 5, got %d)" \
		% _record_count())
	_stages_done.append("night2")


func _night2_kill_ghost() -> void:
	_kill(_ghosts())
	_check(_record_count() == 5, "ghost death creates no new record")
	var rec: DeathRecord = _ledger.get_record(_first_ghost_record)
	_check(rec != null and rec.status == DeathRecord.Status.RESOLVED, \
		"ghost death resolves its original record")
	_stages_done.append("night2_ghost_killed")


func _night3() -> void:
	_next_night()
	var ghosts := _ghosts()
	_check(ghosts.size() == 1, "a pending record returns as a ghost on night 3")
	_check(ghosts.size() == 1 and ghosts[0].source_record_id != _first_ghost_record, \
		"resolved record does not return a second time")
	var uids := {}
	var ids := {}
	for r in _ledger.get_all_records():
		uids[r.source_uid] = true
		ids[r.record_id] = true
	_check(uids.size() == _record_count() and ids.size() == _record_count(), \
		"all records have distinct source_uid and record_id")
	_stages_done.append("night3")


func _finish() -> void:
	_check(_stages_done == EXPECTED_STAGES, "every stage ran (%s)" % str(_stages_done))
	print("NIGHT_LEDGER_ASSERTIONS=%d/%d" % [_checks - _failures, _checks])
	print("NIGHT_LEDGER_RESULT=" + ("PASS" if _failures == 0 else "FAIL"))
	quit(0 if _failures == 0 else 1)
