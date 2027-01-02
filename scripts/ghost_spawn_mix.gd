extends Node
class_name GhostSpawnMix

## TASK-025-2 Ghost Spawn Mix Integration.
## DeathLedger의 PENDING eligible record를 Ghost 후보 FIFO 큐로 관리하고, NIGHT spawn
## 시 기존 Wave/Threat spawn(FirstEncounterSpawner3D)에 Ghost를 섞어 넣는다.
##
## - configurable insertion policy: max_ghosts_per_night(기본 1)로 조정 가능한 삽입
##   정책을 사용한다. 단 아군(MERCENARY) 기록은 상한 없이 다음 밤에 전부 나온다(2026-11-17). exact ratio가 없으므로 hardcoded random system을 만들지 않는다.
## - Ghost는 일반 enemy spawn budget(count)을 점유한다(기존 설계 우선): spawner가
##   regular count에서 mix가 소비한 수만큼 차감한다.
## - same candidate once only: candidate는 1회만 spawn되고, 성공 spawn 후에는 소비되어
##   다음 NIGHT에 재삽입되지 않는다(원본 record RESOLVED 처리와 함께).
## - spawn failure recovery: spawn 실패 시 candidate를 잃지 않고 큐 앞으로 복원한다.
##
## main_3d.tscn의 scene node로 배치되며 "ghost_spawn_mix" 그룹으로 spawner가 조회한다.
## 별도 거대 WaveManager를 만들지 않고 기존 spawn 경로를 최소 확장한다.

signal ghost_spawned(record_id: String)
signal ghost_spawn_failed(record_id: String)

@export var max_ghosts_per_night := 1
## Ghost Actor scene 경로. 테스트에서 spawn failure recovery를 유도하기 위해 조정 가능.
@export var ghost_scene := "res://scenes/ghost_3d.tscn"

var _queue: Array[String] = []
var _spawned_ghosts: Array[Node] = []
var _ghosts_this_night := 0


func _ready() -> void:
	add_to_group("ghost_spawn_mix")
	var gt := get_node_or_null("/root/GameTime")
	if gt != null and not gt.phase_changed.is_connected(_on_phase_changed):
		gt.phase_changed.connect(_on_phase_changed)


## 오늘 밤 나올 망령·적·용병의 3D 모델을 낮 동안 하나씩 뒤에서 읽어 둔다(2026-12-23). 밤이 되는 순간 한꺼번에 읽으면 몇 초 멈춘다.
## 못 읽은 것은 나올 때 읽으므로 동작은 같다. 밤이 지나면 놓아 준다.
const WARM_CHECK := 1.0
var _warm_left := WARM_CHECK
var _warming := ""
var _warm := {}
var _warm_queue: Array = []
var _warm_done := ""   # 읽기로 한 밤 구성


func _process(delta: float) -> void:
	if GameTime.get_phase() != GameTime.Phase.DAY:
		return
	if _warming != "":
		if ResourceLoader.load_threaded_get_status(_warming) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return
		_warm[_warming] = ResourceLoader.load_threaded_get(_warming)
		_warming = ""
		_warm_left = 0.0
	_warm_left -= delta
	if _warm_left > 0.0:
		return
	_warm_left = WARM_CHECK
	if _warm_queue.is_empty():
		_list_night()
	if _warm_queue.is_empty():
		return
	var path: String = _warm_queue.pop_back()
	if ResourceLoader.load_threaded_request(path) == OK:
		_warming = path


## 밤 구성이 바뀌었을 때만 읽을 목록을 새로 만든다(목록 만들기만 약 20ms라 매번 하지 않는다). 안 쓰게 된 것은 놓아 준다.
func _list_night() -> void:
	var ledger := _ledger()
	if ledger == null:
		return
	var pending: Array = ledger.get_pending_records()
	var mercs := _night_mercs()
	var night := str([GameTime.get_day_number(), pending.size(), mercs.map(func(m): return [m.id, MercSwords3D.borrowed(m)])])
	if night == _warm_done:
		return
	_warm_done = night
	var paths := GhostActor3D.model_paths(pending) + _night_paths(mercs)
	for path in _warm.keys():
		if not paths.has(path):
			_warm.erase(path)
	_warm_queue = paths.filter(func(path): return not _warm.has(path))


func _night_mercs() -> Array:
	return MercenaryRoster.get_alive().filter(func(m): return SquadRoster3D.deploys(get_tree(), m.id))


func _night_paths(mercs: Array) -> Array:
	var looks := {SquadRoster3D.soldier_look(false): true, SquadRoster3D.soldier_look(true): true}
	for m: MercenaryData in mercs:
		looks[MercSprite3D.look_for(m.id)] = true
		looks[MercSwords3D.borrowed(m)] = true
	var spawner := get_tree().get_first_node_in_group("first_encounter_spawner_3d")
	var foes: Dictionary = spawner.next_looks() if spawner != null else {}
	# 왼쪽 적 목록이 쓰는 작은 그림(시트)도 함께. 밤 첫머리에 하나씩 읽느라 20~45ms 멈췄다(2026-12-25)
	return GhostActor3D.look_paths(looks, foes) + foes.keys().filter(MonsterSprite3D.has_look).map(MonsterSprite3D.sheet_path)


func _on_phase_changed(phase: int, _day_number: int) -> void:
	if phase != GameTime.Phase.NIGHT:
		_despawn_ghosts()


## DAY 복귀 시 spawn한 Ghost를 전부 despawn한다. queue_free 직접 호출이므로 record
## 상태를 바꾸지 않는다(cleanup은 RESOLVED 처리되지 않음). 반복 호출은 멱등.
func _despawn_ghosts() -> void:
	for g in _spawned_ghosts:
		if is_instance_valid(g):
			if g.alive and g.is_inside_tree():
				g.leave_half()
			g.queue_free()
	_spawned_ghosts.clear()


## NIGHT spawn 시 spawner가 호출한다. eligible candidate를 Ghost Actor로 spawn하고,
## 소비한 budget 수(ghost 수)를 반환해 spawner가 regular count에서 차감하게 한다.
func spawn_ghost_mix(world: Node, spawn_point: Vector3, waypoints: Array, core: Vector3, direction: String, small_gate: Array = []) -> int:
	if GameTime.get_phase() != GameTime.Phase.NIGHT:
		return 0
	_refresh_queue()
	_ghosts_this_night = 0
	var spawned := 0
	# 2026-11-17 (사용자 결정: "죽으면 다음 웨이브 때 포탈에서 적으로 나온다"): 아군(병사·정예·용병) 기록은
	# 다음 밤에 전부 망령으로 나온다. max_ghosts_per_night 상한은 몬스터(추후 던전) 기록에만 적용한다.
	var allies: Array[String] = []
	var others: Array[String] = []
	for id in _queue:
		var rec := _get_record(id)
		if rec != null and rec.source_kind == DeathRecord.SourceKind.MERCENARY:
			allies.append(id)
		else:
			others.append(id)
	_queue = allies + others
	var attempts := allies.size() + mini(max_ghosts_per_night, others.size())
	while attempts > 0 and _queue.size() > 0:
		attempts -= 1
		var record_id := _queue[0]
		_queue.pop_front()
		var record := _get_record(record_id)
		if record == null:
			continue
		if not _mark_active(record_id):
			continue
		var ghost := _try_spawn(record, world, spawn_point, waypoints if small_gate.is_empty() or FirstEncounterSpawner3D.gate_for(spawned) == "west" else small_gate, core, direction, spawned)
		if ghost == null:
			# spawn failure recovery: candidate를 잃지 않고 큐 앞으로 복원한다.
			_mark_pending(record_id)
			_queue.push_front(record_id)
			ghost_spawn_failed.emit(record_id)
			continue
		_spawned_ghosts.append(ghost)
		_ghosts_this_night += 1
		spawned += 1
		ghost_spawned.emit(record_id)
		if not ghost.traits.is_empty():
			ghost.TRAITS.tell(get_tree(), "%s의 망령: %s" % [ghost.display_name, ghost.TRAITS.names(ghost.TRAITS.parse(String(record.get_metadata().get("traits", ""))).keys())], true)
	return spawned


## 이번 NIGHT에 mix가 spawn한 ghost 수(남은 사망 여부와 무관).
func get_spawned_count() -> int:
	return _ghosts_this_night


## 현재 살아 있는 spawn된 Ghost 수.
func get_alive_ghost_count() -> int:
	var n := 0
	for g in _spawned_ghosts:
		if is_instance_valid(g) and g.get("alive") != false:
			n += 1
	return n


## PENDING eligible record를 FIFO 큐로 보강한다. 이미 큐에 있는 id / ghost record는
## 추가하지 않는다. DeathLedger가 duplicate/ghost/cleanup을 원천 차단하므로 candidate
## 중복이 생기지 않는다.
func _refresh_queue() -> void:
	var ledger := _ledger()
	if ledger == null:
		return
	for record in ledger.get_pending_records():
		if record.is_ghost:
			continue
		if record.record_id in _queue:
			continue
		_queue.append(record.record_id)


func _get_record(record_id: String) -> DeathRecord:
	var ledger := _ledger()
	if ledger == null:
		return null
	return ledger.get_record(record_id)


func _mark_active(record_id: String) -> bool:
	var ledger := _ledger()
	return ledger != null and ledger.mark_active(record_id)


func _mark_pending(record_id: String) -> bool:
	var ledger := _ledger()
	return ledger != null and ledger.mark_pending(record_id)


func _try_spawn(record: DeathRecord, world: Node, spawn_point: Vector3, waypoints: Array, core: Vector3, direction: String, index: int) -> Node:
	var scene: PackedScene = load(ghost_scene)
	if scene == null:
		return null
	var ghost := scene.instantiate() as GhostActor3D
	if ghost == null:
		return null
	ghost.setup_ghost(
		"ghost_" + record.record_id, record.display_name, direction,
		record.record_id, record.source_uid)
	ghost.merc_look = String(record.get_metadata().get("sprite_look", ""))
	ghost.apply_living_attack(record.get_metadata())
	ghost.max_hp = maxi(1, record.max_hp)
	ghost.current_hp = ghost.max_hp
	ghost.attack_damage = record.attack_damage
	ghost.attack_interval = record.attack_interval
	ghost.move_speed = _resolve_move_speed(record.move_speed)
	ghost.apply_runes(String(record.get_metadata().get("runes", "")), String(record.get_metadata().get("active_runes", "")))
	ghost.TRAITS.haunt(ghost, String(record.get_metadata().get("traits", "")))
	ghost.position = spawn_point + _spawn_offset(index)
	world.add_child(ghost)
	ghost.set_route(waypoints, core)
	var defense_core := world.get_node_or_null("Keep")
	if defense_core is Node3D and defense_core.has_method("is_defense_target"):
		ghost.set_core_target(defense_core)
	return ghost


## 원본 move_speed가 0(미기록)이면 기본 Enemy 속도로 대체한다.
func _resolve_move_speed(move_speed: float) -> float:
	if move_speed > 0.0:
		return move_speed * WorldCoords3D.PX_TO_UNIT
	return 90.0 * WorldCoords3D.PX_TO_UNIT


## 같은 지점에 겹쳐 spawn되지 않도록 결정적 소량 offset(XZ, Y 고정).
func _spawn_offset(index: int) -> Vector3:
	var col := index % 3 - 1
	var row := index / 3
	return Vector3(col * WorldCoords3D.GRID_CELL_UNITS, 0.0, row * WorldCoords3D.GRID_CELL_UNITS)


func _ledger() -> Node:
	return get_node_or_null("/root/DeathLedger")

