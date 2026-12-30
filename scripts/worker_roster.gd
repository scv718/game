extends Node

## TASK-011-2 최소 Worker Roster 기반.
## 고용된 WorkerData를 월드와 독립적으로 보관한다.
## 미배치 WorkerData는 이 Roster에만 존재하며 월드 Worker Actor는 생성하지 않는다.
## 같은 WorkerData가 동시에 두 workplace에 배치될 수 없도록 보장한다.
## freed workplace에 대한 안전한 정리를 제공한다. 영구 Save/Load는 구현하지 않는다.

## TASK-009: Add worker capacity functions
func get_worker_capacity() -> int:
	return InnCapacity.get_worker_capacity()

func get_current_workers() -> Array[WorkerData]:
	return _workers.duplicate()

var _workers: Array[WorkerData] = []
var _actors: Dictionary = {}

signal workers_changed


## TASK-022-2: 여관 주민 보유 한도(roster capacity)를 강제한다.
## InnCapacity의 데이터 기반 용량을 초과하면 고용을 거부한다.
func add_worker(worker: WorkerData) -> bool:
	if worker == null or not worker is WorkerData:
		return false
	if get_worker(worker.id) != null:
		return false
	# 2026-11-15: 채석장·벌목장 일꾼(site_)은 여관이 아니라 민가 자리를 쓴다(SquadCapacity).
	if not String(worker.id).begins_with("site_") and get_count() >= InnCapacity.get_worker_capacity():
		return false
	_workers.append(worker)
	workers_changed.emit()
	return true


func remove_worker(worker: WorkerData) -> bool:
	if worker == null or not _workers.has(worker):
		return false
	if worker.is_assigned():
		unassign(worker)
	worker._clear_assignment()
	_workers.erase(worker)
	workers_changed.emit()
	return true


func get_worker(worker_id: String) -> WorkerData:
	for w in _workers:
		if w.id == worker_id:
			return w
	return null


func get_workers() -> Array[WorkerData]:
	return _workers.duplicate()


func get_unassigned() -> Array[WorkerData]:
	var out: Array[WorkerData] = []
	for w in _workers:
		if not w.is_assigned():
			out.append(w)
	return out


func get_count() -> int:
	return _workers.size()


func get_assigned_count() -> int:
	var n := 0
	for w in _workers:
		if w.is_assigned():
			n += 1
	return n


func get_workers_for_workplace(workplace: Object) -> Array[WorkerData]:
	var out: Array[WorkerData] = []
	for w in _workers:
		if w.is_assigned() and w.get_workplace() == workplace:
			out.append(w)
	return out


## TASK-025: Worker를 특정 workplace에 배치한다.
## Worker의 인스턴스는 assign_worker 메서드의 첫 번째 인자이며, 배치될 시설은 두 번째 인자이다.
## 이미 배치된 Worker 혹은 다른 장소에 배치된 Worker는 재배치를 허용하지 않으며,
## 같은 workplace에 중복 배치 또한 허용하지 않는다. 배치가 성공하면 workplace가
## spawn_worker_actor() 메서드를 지원하는 경우 해당 시설에서 실제 Worker Actor를 생성하고
## Actor 수/월드 Actor를 추적한다.
func assign_worker(worker: WorkerData, workplace: Object) -> bool:
	return assign(worker, workplace)


## WorkerData를 workplace에 배치한다. 이미 배치된 Worker는 다른 workplace에
## 재배치할 수 없고, 같은 workplace에 중복 배치할 수도 없다.
## Workplace(slot capacity를 가진 시설)인 경우 가득 찬 시설에는 추가 배치를 거부한다.
## TASK-011-5: 배치가 성공하면 workplace가 spawn_worker_actor를 지원하는 경우
## 해당 시설에서 실제 Worker Actor를 생성하고 Actor 수/월드 Actor를 추적한다.
func assign(worker: WorkerData, workplace: Object) -> bool:
	if worker == null or workplace == null or not is_instance_valid(workplace):
		return false
	if not _workers.has(worker):
		return false
	if worker.is_assigned():
		return false
	var pending = _actors.get(worker.id)
	if pending != null and is_instance_valid(pending):
		return false
	if workplace.has_method("get_slot_capacity"):
		var cap: int = workplace.get_slot_capacity()
		if get_workers_for_workplace(workplace).size() >= cap:
			return false
	if not worker._set_assignment(workplace):
		return false
	if not _spawn_actor(worker, workplace):
		worker._clear_assignment()
		return false
	workers_changed.emit()
	return true


## Transfer between production sites. Keep the old assignment until the new actor has a slot.
func move_to_site(worker: WorkerData, site: Workplace3D) -> bool:
	if not _workers.has(worker) or not is_instance_valid(site) or not site.has_meta("work_site"):
		return false
	var previous := worker.get_workplace() as Workplace3D
	if previous == site or not site.has_available_slot():
		return false
	var old_actor := get_actor(worker)
	if previous != null and not previous.has_meta("work_site"):
		return false
	var actor := site.spawn_worker_actor(worker)
	if not is_instance_valid(actor):
		return false
	worker._set_assignment(site)
	if site.get_meta("work_site", "") != "wild_herb":
		worker.job = WorkerData.Job.MINER if site is Quarry3D else WorkerData.Job.LUMBERJACK
	_actors[worker.id] = actor
	if previous != null and is_instance_valid(old_actor):
		previous.despawn_worker_actor(worker, old_actor, old_actor.queue_free)
	workers_changed.emit()
	return true


func unassign(worker: WorkerData) -> bool:
	if worker == null or not _workers.has(worker):
		return false
	if not worker.is_assigned():
		return false
	var workplace: Object = worker.get_workplace()
	var actor = _actors.get(worker.id)
	worker._clear_assignment()
	if actor != null and is_instance_valid(actor):
		_begin_actor_despawn(worker, actor, workplace)
	else:
		_actors.erase(worker.id)
	workers_changed.emit()
	return true


## TASK-011-5: 배치된 WorkerData에 연결된 Worker Actor를 조회한다. 미배치/미생성이면 null.
func get_actor(worker: WorkerData) -> Node:
	if worker == null:
		return null
	var actor = _actors.get(worker.id)
	if actor != null and is_instance_valid(actor):
		return actor
	return null


## 현재 월드에 존재하는 Worker Actor 수 (미배치 WorkerData는 제외).
func get_actor_count() -> int:
	var n := 0
	for actor in _actors.values():
		if is_instance_valid(actor):
			n += 1
	return n


func _spawn_actor(worker: WorkerData, workplace: Object) -> bool:
	if workplace != null and is_instance_valid(workplace) \
			and workplace.has_method("spawn_worker_actor"):
		var actor: Node = workplace.spawn_worker_actor(worker)
		if actor == null or not is_instance_valid(actor):
			return false
		_actors[worker.id] = actor
	return true


func _begin_actor_despawn(worker: WorkerData, actor: Node, workplace: Object) -> void:
	if workplace != null and is_instance_valid(workplace) \
			and workplace.has_method("despawn_worker_actor"):
		workplace.despawn_worker_actor(worker, actor, _on_actor_despawned.bind(worker.id, actor))
	elif actor.has_method("begin_despawn"):
		actor.begin_despawn(_on_actor_despawned.bind(worker.id, actor))
	else:
		_remove_actor_now(worker.id, actor)


func _on_actor_despawned(worker_id: String, retiring: Node) -> void:
	# A worker can take a new site job while the old actor returns its last load.
	if _actors.get(worker_id) == retiring:
		_actors.erase(worker_id)
	if is_instance_valid(retiring):
		retiring.queue_free()
	workers_changed.emit()


func _remove_actor_now(worker_id: String, actor: Node) -> void:
	_actors.erase(worker_id)
	if is_instance_valid(actor):
		actor.queue_free()


## freed workplace를 참조하는 모든 WorkerData를 Unassigned로 정리한다.
## TASK-011-5: workplace가 해제된 경우 해당 Actor도 월드에서 안전하게 제거한다.
func cleanup_freed_workplaces() -> int:
	var cleaned := 0
	for w in _workers:
		if w._assigned and not is_instance_valid(w._workplace):
			w._clear_assignment()
			var actor = _actors.get(w.id)
			if actor != null and is_instance_valid(actor):
				_remove_actor_now(w.id, actor)
			else:
				_actors.erase(w.id)
			cleaned += 1
	if cleaned > 0:
		workers_changed.emit()
	return cleaned
