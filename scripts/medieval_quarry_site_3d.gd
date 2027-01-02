extends Node3D

# ── 채석장 = 누르는 시설(2026-11-13 사용자 결정) ─────────────────────
# 광산 건물을 따로 짓지 않는다. 채석장에 보이지 않는 작업장(Quarry3D)이 처음부터 붙어 있고,
# 채석장을 누르면 뜨는 창에서 광부를 고용하고 단계를 올린다.
const WORKPLACE_SCENE := preload("res://scenes/quarry_3d.tscn")
const LEVEL_WORKERS := [2, 4, 6]
const UPGRADE_COSTS := [{"wood": 30, "stone": 20}, {"wood": 60, "stone": 50}]
const HIRE_COST := {"gold": 20}
const META_LEVEL := "site_level"
const RES_NAMES := {"wood": "목재", "stone": "석재", "gold": "골드"}


static func make_workplace(parent: Node3D, deposit: Node3D) -> Quarry3D:
	var q := WORKPLACE_SCENE.instantiate() as Quarry3D
	q.name = "SiteQuarry"
	q.set_meta("site_quarry", true)
	q.set_meta("work_site", "quarry")
	q.set_meta(META_LEVEL, 1)
	q.position = deposit.position
	q.collision_layer = 0
	parent.add_child(q)
	# 적의 공격 대상·저장 대상(지은 건물)에서 뺀다. 저장은 save_game_3d가 따로 챙긴다.
	q.remove_from_group("buildings_3d")
	q.add_to_group("site_quarry_3d")
	q.add_to_group("work_sites_3d")
	(q.get_node("CollisionShape3D") as CollisionShape3D).disabled = true
	q.max_workers = LEVEL_WORKERS[0]
	# 작업 지점은 암벽 앞에 놓고, 수레가 놓인 마당 남쪽은 피한다.
	var spots := {"MiningPoint": Vector3(3.9, 0, -4.55), "WorkPoint": Vector3(1.6, 0, -3.68), "WorkPoint2": Vector3(-4.0, 0, -3.48),
		"WorkPoint3": Vector3(6.1, 0, -3.65), "WorkPoint4": Vector3(-7.7, 0, -3.03), "WorkPoint5": Vector3(9.3, 0, -3.38),
		"WorkPoint6": Vector3(3.8, 0, -3.22), "SpawnPoint": Vector3(-19.0, 0, -4.9)}
	for label in spots:
		var m := q.get_node_or_null(label) as Marker3D
		if m == null:
			m = Marker3D.new()
			m.name = label
			q.add_child(m)
		m.position = spots[label]
	# 채석장 어디를 눌러도 선택되게 누르는 범위를 채석장 크기로 넓힌다.
	var box := BoxShape3D.new()
	box.size = Vector3(48.0, 14.0, 34.0)
	var area_shape := q.get_node("Interact/CollisionShape3D") as CollisionShape3D
	area_shape.shape = box
	area_shape.position = Vector3(-1.0, 5.5, -1.0)
	(q.get_node("Interact") as Interactable3D).prompt = "채석장 관리"
	if deposit.has_method("occupy") and deposit.occupy(q):
		q.bind_deposit(deposit)
	return q


static func level_of(q: Node) -> int:
	return clampi(int(q.get_meta(META_LEVEL, 1)), 1, LEVEL_WORKERS.size())


static func set_level(q: Workplace3D, level: int) -> void:
	if q.get_meta("work_site", "") == "wild_herb":
		return
	level = clampi(level, 1, LEVEL_WORKERS.size())
	q.set_meta(META_LEVEL, level)
	q.max_workers = LEVEL_WORKERS[level - 1]
	q.workers_changed.emit(q.get_filled_slots(), q.get_slot_capacity())


static func miners_of(q: Workplace3D) -> Array:
	return q.get_node("/root/WorkerRoster").get_workers_for_workplace(q)


static func _short(q: Node, cost: Dictionary) -> String:
	var res := q.get_node("/root/VillageResources")
	for id in cost:
		if res.get_amount(id) < int(cost[id]):
			return "%s 부족" % RES_NAMES.get(id, id)
	return ""


static func _is_day(q: Node) -> bool:
	var time := q.get_node("/root/GameTime")
	return time.get_phase() == time.Phase.DAY


## 시설 종류별 표시 이름·일꾼(2026-11-15: 벌목장도 같은 방식으로 운영)
const SITE_INFO := {
	"wild_herb": {"title": "약초 채집", "worker": "채집꾼", "job": WorkerData.Job.LUMBERJACK, "prefix": "site_gatherer"},
	"quarry": {"title": "채석장", "worker": "광부", "job": WorkerData.Job.MINER, "prefix": "site_miner"},
	"lumber": {"title": "벌목장", "worker": "벌목꾼", "job": WorkerData.Job.LUMBERJACK, "prefix": "site_lumberjack"},
}


static func info_of(q: Node) -> Dictionary:
	return SITE_INFO.get(str(q.get_meta("work_site", "quarry")), SITE_INFO["quarry"])


## 민가 여유: 민가 1채당 2명을 시설 일꾼이 쓴다(2026-12-12: 일반병은 훈련장 상한을 따로 쓴다).
static func spare_housing(q: Node) -> int:
	return SquadCapacity.spare_housing(q.get_tree())


## 일꾼을 고용할 수 없으면 이유, 할 수 있으면 "".
static func hire_block_reason(q: Workplace3D) -> String:
	if not _is_day(q):
		return "낮에만 고용"
	if miners_of(q).size() >= q.get_slot_capacity():
		return "자리가 없음 (업그레이드로 늘림)"
	if spare_housing(q) <= 0:
		return "민가가 부족합니다 (민가 1채당 %d명)" % SquadCapacity.RESIDENTS_PER_HOUSE
	return _short(q, HIRE_COST)


static func hire(q: Workplace3D) -> bool:
	if hire_block_reason(q) != "":
		return false
	var info := info_of(q)
	var roster := q.get_node("/root/WorkerRoster")
	var n := 1
	while roster.get_worker("%s_%d" % [info.prefix, n]) != null:
		n += 1
	var worker := WorkerData.new("%s_%d" % [info.prefix, n], "%s %d" % [info.worker, n], info.job)
	if not roster.add_worker(worker):
		return false
	if not roster.assign(worker, q):
		roster.remove_worker(worker)
		return false
	var res := q.get_node("/root/VillageResources")
	for id in HIRE_COST:
		res.spend(id, int(HIRE_COST[id]))
	SoundBank.play(q, "hire_worker")
	return true


## 새 게임 기본 일꾼(2026-11-19): 비용·낮·민가 조건 없이 시설에 한 명을 넣는다.
static func grant_starter(q: Workplace3D) -> bool:
	if q == null or not q.has_available_slot():
		return false
	var info := info_of(q)
	var roster := q.get_node("/root/WorkerRoster")
	var id := "%s_1" % info.prefix
	if roster.get_worker(id) != null:
		return false
	var worker := WorkerData.new(id, "%s 1" % info.worker, info.job)
	if not roster.add_worker(worker):
		return false
	if not roster.assign(worker, q):
		roster.remove_worker(worker)
		return false
	return true


static func dismiss(q: Workplace3D, worker: WorkerData) -> bool:
	return q.get_node("/root/WorkerRoster").remove_worker(worker)


static func next_cost(q: Node) -> Dictionary:
	if q.get_meta("work_site", "") == "wild_herb":
		return {}
	var level := level_of(q)
	return UPGRADE_COSTS[level - 1] if level < LEVEL_WORKERS.size() else {}


static func upgrade_block_reason(q: Node) -> String:
	var cost := next_cost(q)
	if cost.is_empty():
		return "최고 단계"
	if not _is_day(q):
		return "낮에만 업그레이드"
	return _short(q, cost)


static func upgrade(q: Workplace3D) -> bool:
	if upgrade_block_reason(q) != "":
		return false
	var res := q.get_node("/root/VillageResources")
	var cost := next_cost(q)
	for id in cost:
		res.spend(id, int(cost[id]))
	set_level(q, level_of(q) + 1)
	return true


## 저장·불러오기용: 종류("quarry"/"lumber")로 시설을 찾는다.
static func find_site(tree: SceneTree, kind: String) -> Workplace3D:
	for n in tree.get_nodes_in_group("work_sites_3d"):
		if str(n.get_meta("work_site", "")) == kind:
			return n as Workplace3D
	return null
