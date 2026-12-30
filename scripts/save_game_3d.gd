extends Node
class_name SaveGame3D

## 저장/불러오기 (2026-11-05).
##
## 규칙
## - 낮에만 저장한다(밤 전투 중의 적·투사체·임시 상태는 저장하지 않는다). 매일 아침 자동 저장.
## - 슬롯: "auto"(아침 자동), "manual"(ESC 메뉴). 파일은 user://saves/<slot>.json.
## - 불러오기는 게임을 다시 띄운 뒤(깨끗한 autoload 상태) 새 월드 위에 저장 내용을 덮어쓴다.
##   다시 띄울 때 읽을 슬롯 이름은 user://saves/pending_load.txt에 남긴다.
##
## 담는 것
## - 시간(일차·낮 경과), 자원·창고 한도, 여관 레벨, 위협도·웨이브
## - 용병(정예·기본 병사) / 일꾼(배치한 생산 건물 포함) / 부대
## - 사망 기록부(망령 대기 포함), 던전 상태·원정 준비, 지역 탐험, 대륙의 길과 나가 있는 상단
## - 월드: 처음부터 있던 건물의 위치·체력·업그레이드(옮긴 성·성벽 포함),
##   플레이어가 지은 건물(민가·성벽 구간·생산 시설·벽·성문)과 길
##
## - 아침에 남은 적(맵 위)과 포탈 안에서 다음 밤을 기다리는 적(FirstEncounterSpawner3D.to_snapshot, "enemies")
##
## 담지 않는 것: 나무 벌목 상태, 낮의 일꾼 이동 위치, 시간 배율, 카메라 위치.

const DIR := "user://saves"
const PENDING_PATH := "user://saves/pending_load.txt"
const VERSION := 1
const WorldRoads := preload("res://scripts/world_roads.gd")
const NightPrep := preload("res://scripts/night_prep_3d.gd")
const ROOT_GROUPS := ["core_buildings_3d", "movable_3d", "buildings_3d", "walls_3d", "houses_3d", "gates_3d", "torch_posts_3d"]
const SIEGE_GROUPS := ["buildings_3d", "service_buildings_3d", "walls_3d", "houses_3d", "town_wall_segments_3d", "torch_posts_3d", "watch_towers_3d"]

signal saved(slot: String)
signal loaded(slot: String)
signal world_ready

var _baseline: Array = []
var _ready_done := false
var last_error := ""


func _ready() -> void:
	name = "SaveGame3D"
	add_to_group("save_game_3d")
	process_mode = Node.PROCESS_MODE_ALWAYS
	_time().phase_changed.connect(_on_phase_changed)
	_init_world.call_deferred()


func _init_world() -> void:
	# 성벽·마을 채움·부대 명단이 만들어진 다음에 시작 건물 목록을 고정한다.
	for i in 3:
		await get_tree().process_frame
	_baseline = _collect_roots()
	_ready_done = true
	var pending := take_pending_load()
	if pending != "":
		if not load_slot_now(pending):
			push_warning("SaveGame3D: load failed: " + last_error)
	world_ready.emit()


func is_ready() -> bool:
	return _ready_done


# ── 슬롯·파일 ────────────────────────────────────────────────

static func slot_path(slot: String) -> String:
	return "%s/%s.json" % [DIR, slot]


# 교체 중 종료돼 본 파일이 없는 경우에만 직전 정상본을 읽는다. .tmp는 읽지 않는다.
static func _read_path(slot: String) -> String:
	var path := slot_path(slot)
	return path if FileAccess.file_exists(path) else path + ".bak"


static func has_slot(slot: String) -> bool:
	return FileAccess.file_exists(_read_path(slot))


## 슬롯 요약(메뉴 표시용): {day, saved_at} 또는 {}.
static func slot_info(slot: String) -> Dictionary:
	var data := read_slot(slot)
	if data.is_empty():
		return {}
	return {"day": int(data.get("day", 1)), "saved_at": str(data.get("saved_at", ""))}


static func read_slot(slot: String) -> Dictionary:
	if not has_slot(slot):
		return {}
	var text := FileAccess.get_file_as_string(_read_path(slot))
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	var data: Variant = JSON.to_native(parsed)
	return data if typeof(data) == TYPE_DICTIONARY else {}


static func has_pending_load() -> bool:
	return FileAccess.file_exists(PENDING_PATH)


## Choose the perimeter before colliders, navigation and indexed wall slots
## are built. Older saves retain their complete, editable original town.
static func use_district_layout() -> bool:
	if not has_pending_load():
		return true
	var slot := FileAccess.get_file_as_string(PENDING_PATH).strip_edges()
	var data := read_slot(slot)
	return data.is_empty() or data.get("world", {}).get("districts", false)


static func take_pending_load() -> String:
	if not has_pending_load():
		return ""
	var slot := FileAccess.get_file_as_string(PENDING_PATH).strip_edges()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PENDING_PATH))
	return slot


## 저장할 수 없으면 이유, 할 수 있으면 "".
func save_block_reason() -> String:
	if not _ready_done:
		return "아직 준비 중"
	if _time().get_phase() != _time().Phase.DAY:
		return "낮에만 저장할 수 있습니다"
	var expedition := get_tree().get_first_node_in_group("dungeon_runtime")
	if expedition != null and expedition.is_run_active():
		return "원정대가 귀환하면 저장할 수 있습니다"
	var node_expedition := get_node_or_null("/root/DungeonExpedition")
	if node_expedition != null and node_expedition.is_active():
		return "원정대가 귀환하면 저장할 수 있습니다"
	var keep := _keep()
	if keep != null and not keep.alive:
		return "성이 무너졌습니다"
	return ""


func save_slot(slot: String) -> bool:
	last_error = save_block_reason()
	if last_error != "":
		return false
	var data := capture()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	# 옆에 다 쓴 뒤 바꿔 끼운다. 쓰는 도중 꺼져도 앞 저장이 남는다.
	var draft := slot_path(slot) + ".tmp"
	var file := FileAccess.open(draft, FileAccess.WRITE)
	var written: bool = file != null and file.store_string(JSON.stringify(JSON.from_native(data), "\t"))
	if file != null:
		file.flush()
		written = written and file.get_error() == OK
		file.close()
	if not written or not _commit_draft(slot):
		last_error = "파일을 쓸 수 없습니다"
		return false
	saved.emit(slot)
	return true


# 기존 파일을 바로 덮지 않는다. 교체 도중 실패해도 슬롯에는 직전 저장이 남는다.
static func _commit_draft(slot: String) -> bool:
	var path := ProjectSettings.globalize_path(slot_path(slot))
	var backup := path + ".bak"
	if FileAccess.file_exists(path) and DirAccess.rename_absolute(path, backup) != OK:
		return false
	if DirAccess.rename_absolute(path + ".tmp", path) != OK:
		if FileAccess.file_exists(backup):
			DirAccess.rename_absolute(backup, path)
		return false
	if FileAccess.file_exists(backup):
		DirAccess.remove_absolute(backup)
	return true


static func queue_load(slot: String) -> bool:
	if slot_info(slot).is_empty():
		return false
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	var file := FileAccess.open(PENDING_PATH, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(slot)
	file.close()
	return true


## 게임을 다시 띄워 슬롯을 불러온다(현재 진행은 사라진다).
func request_load(slot: String) -> bool:
	if not queue_load(slot):
		return false
	_time().set_time_scale(_time().TIME_SCALE_1X)
	OS.set_restart_on_exit(true, OS.get_cmdline_args())
	get_tree().quit()
	return true


## 지금 월드에 슬롯 내용을 바로 덮어쓴다(새로 띄운 직후 또는 테스트).
func load_slot_now(slot: String) -> bool:
	var data := read_slot(slot)
	if data.is_empty():
		last_error = "저장 파일이 없거나 읽을 수 없습니다"
		return false
	if bool(data.get("world", {}).get("districts", false)) != get_tree().has_group("town_districts_3d"):
		last_error = "다른 마을 배치의 저장입니다. 불러오기 메뉴에서 다시 여세요."
		return false
	apply(data)
	loaded.emit(slot)
	return true


func _on_phase_changed(phase: int, _day: int) -> void:
	# 아침 소집·세금이 끝난 뒤 저장한다. 테스트 실행(SceneTree 스크립트)에서는 사용자 저장을 건드리지 않는다.
	if phase == _time().Phase.DAY and get_tree().get_script() == null:
		_autosave.call_deferred()


func _autosave() -> void:
	save_slot("auto")


# ── 수집 ─────────────────────────────────────────────────────

func capture() -> Dictionary:
	_sync_deployed_hp()
	var time := _time()
	var res := _node("VillageResources")
	var data := {
		"version": VERSION,
		"saved_at": Time.get_datetime_string_from_system(false, true),
		"day": time.get_day_number(),
		"elapsed": time.get_phase_elapsed(),
		"resources": res._amounts.duplicate(true),
		"meal_history": res.known_meals(),
		"food_consumed_day": _node("PopulationConsumption").last_consumed_day,
		"capacities": res._capacities.duplicate(true),
		"inn_level": _node("InnCapacity").get_level(),
		"threat": _node("ThreatSystem").to_snapshot(),
		"wave": _node("WaveManager").to_snapshot(),
		"mercs": _capture_mercs(),
		"looks": MercSprite3D.assigned_looks.duplicate(),
		"merc_seed": MercCandidates.game_seed,
		"merc_grades": MercCandidates.hired_grades.duplicate(),
		"ledger": _capture_ledger(),
		"dungeons": _capture_dungeons(),
		"exploration": _capture_exploration(),
		"world_roads": WorldRoads.service(get_tree()).to_snapshot(),
		"night_prep": NightPrep.service(get_tree()).to_snapshot(),
		"letters": KingdomLetters.service(get_tree()).to_snapshot(),
		"market": _market().market_snapshot() if _market() != null else {},
	}
	var world := _capture_world()
	data["world"] = world
	data["workers"] = _capture_workers(world["built_nodes"])
	var site_quarry := get_tree().get_first_node_in_group("site_quarry_3d")
	data["quarry_level"] = int(site_quarry.get_meta("site_level", 1)) if site_quarry != null else 1
	var site_levels := {}
	for n in get_tree().get_nodes_in_group("work_sites_3d"):
		site_levels[str(n.get_meta("work_site", ""))] = int(n.get_meta("site_level", 1))
	data["site_levels"] = site_levels
	var meadow := preload("res://scripts/medieval_quarry_site_3d.gd").find_site(get_tree(), "wild_herb")
	if meadow != null:
		data["herb_meadow"] = meadow.snapshot()
	world.erase("built_nodes")
	data["squads"] = _capture_squads()
	var spawner := _spawner()
	if spawner != null:
		var enemies: Dictionary = spawner.to_snapshot()
		if not enemies.is_empty():
			data["enemies"] = enemies
	var roster3d := get_tree().get_first_node_in_group("mercenary_roster_3d")
	if roster3d != null and roster3d.has_retreat_point():
		data["retreat_point"] = [roster3d.retreat_point.x, roster3d.retreat_point.z]
	return data


## 남은 적과 싸우느라 낮에도 출전 중인 용병의 지금 체력을 부상 기록에 옮긴다(평소엔 해산할 때 옮김).
func _sync_deployed_hp() -> void:
	var roster3d := get_tree().get_first_node_in_group("mercenary_roster_3d")
	if roster3d == null:
		return
	for actor in roster3d._actors.values():
		if is_instance_valid(actor) and actor.alive and actor.merc_data != null:
			MercCare3D.set_hp(actor.merc_data, int(actor.current_hp))


static func _data_to_dict(obj: Object) -> Dictionary:
	var out := {}
	for prop in obj.get_property_list():
		if not (prop.usage & PROPERTY_USAGE_SCRIPT_VARIABLE):
			continue
		var key: String = prop.name
		if key.begins_with("_"):
			continue
		var value: Variant = obj.get(key)
		if typeof(value) in [TYPE_BOOL, TYPE_INT, TYPE_FLOAT, TYPE_STRING, TYPE_VECTOR2, TYPE_VECTOR3]:
			out[key] = value
	var meta := {}
	for key in obj.get_meta_list():
		var value: Variant = obj.get_meta(key)
		if typeof(value) in [TYPE_BOOL, TYPE_INT, TYPE_FLOAT, TYPE_STRING]:
			meta[str(key)] = value
	out["__meta"] = meta
	return out


static func _dict_to_data(obj: Object, data: Dictionary) -> Object:
	for key in data:
		if key == "__meta":
			continue
		if key in obj:
			obj.set(key, data[key])
	for key in data.get("__meta", {}):
		obj.set_meta(key, data["__meta"][key])
	return obj


func _capture_mercs() -> Array:
	var out: Array = []
	for m in _node("MercenaryRoster").get_mercenaries():
		out.append(_data_to_dict(m))
	return out


func _capture_ledger() -> Dictionary:
	var ledger := _node("DeathLedger")
	var records: Array = []
	for id in ledger._records:
		records.append(ledger._records[id].to_snapshot())
	return {"records": records, "next_id": ledger._next_id, "originals": ledger._original_mercenary_data.duplicate(true)}


func _capture_dungeons() -> Dictionary:
	var dm := _node("DungeonManager")
	var instances := {}
	for id in dm._instances:
		instances[id] = dm._instances[id].to_snapshot()
	var preps := {}
	var pm := _node("DungeonPreparationManager")
	for id in pm._preparations:
		preps[id] = pm._preparations[id].to_snapshot()
	return {"instances": instances, "run_serials": dm._run_serials.duplicate(true), "preparations": preps, "rewards": dm._run_rewards.duplicate(true)}


func _capture_exploration() -> Dictionary:
	var em := _node("ExplorationManager")
	var regions := {}
	for id in em._regions:
		regions[id] = em._regions[id].to_snapshot()
	return {"regions": regions, "progress": em._progress.duplicate(true)}


func _capture_squads() -> Dictionary:
	var roster := _squads()
	if roster == null:
		return {}
	var squads: Array = []
	for s in roster.squads:
		squads.append((s as Dictionary).duplicate())
	return {"squads": squads, "serial": roster._serial, "soldier_serial": roster._soldier_serial}


func _capture_workers(built_nodes: Array) -> Array:
	var out: Array = []
	for w in _node("WorkerRoster").get_workers():
		var entry := _data_to_dict(w)
		var wp: Object = w.get_workplace()
		entry["workplace"] = built_nodes.find(wp) if wp != null else -1
		# 2026-11-13: 맵에 처음부터 있는 채석장 작업장은 지은 건물 목록에 없으니 따로 표시한다
		entry["site_quarry"] = wp is Node and (wp as Node).has_meta("site_quarry")
		entry["site"] = str((wp as Node).get_meta("work_site", "")) if wp is Node else ""
		out.append(entry)
	return out


## 월드의 옮길 수 있는 건물 뿌리를 트리 순서로 모은다(같은 시작 월드면 같은 순서).
func _collect_roots() -> Array:
	var seen := {}
	var out: Array = []
	for group in ROOT_GROUPS:
		for node in get_tree().get_nodes_in_group(group):
			var root := _root_of(node)
			if root != null and not seen.has(root):
				seen[root] = true
				out.append(root)
	return out


static func _root_of(node: Node) -> Node3D:
	var found: Node3D = null
	while node != null and not node is Window:
		for group in ROOT_GROUPS:
			if node.is_in_group(group):
				found = node as Node3D
				break
		node = node.get_parent()
	return found


static func _kind_of(root: Node) -> String:
	if root.has_meta("town_kind"):
		return str(root.get_meta("town_kind"))
	if root.has_method("get_core_type"):
		return "core:" + root.get_core_type()
	if root.is_in_group("town_wall_segments_3d"):
		return "town_wall"
	if root.scene_file_path != "":
		return root.scene_file_path.get_file().get_basename()
	return root.get_class()


func _capture_world() -> Dictionary:
	var baseline: Array = []
	var known := {}
	for i in _baseline.size():
		var root: Node3D = _baseline[i]
		if not is_instance_valid(root) or not root.is_inside_tree():
			baseline.append({"i": i, "removed": true})
			continue
		known[root] = true
		var entry := {"i": i, "kind": _kind_of(root), "xf": root.global_transform, "state": _capture_state(root)}
		baseline.append(entry)
	var built: Array = []
	var built_nodes: Array = []
	for root in _collect_roots():
		if known.has(root):
			continue
		var entry := _built_spec(root)
		if entry.is_empty():
			continue
		entry["xf"] = root.global_transform
		entry["state"] = _capture_state(root)
		built.append(entry)
		built_nodes.append(root)
	var ground := _ground()
	return {
		"districts": get_tree().has_group("town_districts_3d"),
		"baseline_count": _baseline.size(),
		"baseline": baseline,
		"built": built,
		"built_nodes": built_nodes,
		"roads": ground.player_roads.duplicate(true) if ground != null else [],
	}


func _built_spec(root: Node3D) -> Dictionary:
	if root.is_in_group("houses_3d") and root.has_meta("town_kind"):
		return {"type": "house", "kind": str(root.get_meta("town_kind"))}
	if str(root.get_meta("town_kind", "")) in ["watchtower", "mage_tower"]:
		return {"type": "tower", "kind": str(root.get_meta("town_kind"))}
	if root.is_in_group(TorchPost3D.GROUP):
		return {"type": "torch"}
	if root.is_in_group("town_wall_segments_3d"):
		return {"type": "town_wall", "length": float(root.get_meta("wall_length", TownBuilder3D.WALL_LENGTH)), "style": str(root.get_meta("wall_style", TownBuilder3D.WALL_STYLE)), "reinforced": bool(root.get_meta(SiegeTarget3D.META_REINFORCED, false))}
	if root.scene_file_path != "":
		var spec := {"type": "scene", "scene": root.scene_file_path}
		if root is Gate3D:
			spec["dir"] = (root as Gate3D).direction
		return spec
	return {}


## 건물 하나의 체력·파괴·업그레이드 상태. 뿌리 아래 공성 대상은 상대 경로로 기록한다.
func _capture_state(root: Node3D) -> Dictionary:
	var state := {}
	if root is Farm3D:
		state["planting"] = root.crop_definition.id
	if root.has_method("get_core_type"):
		state["core"] = {"level": int(root.get_meta("upgrade_level", 1)), "max_hp": root.max_hp, "hp": root.current_hp}
	if root is Gate3D:
		state["gate_hp"] = (root as Gate3D).current_hp
		state["gate_open"] = (root as Gate3D).is_open()   # 낮에 플레이어가 열고 닫은 상태(2026-12-10)
	for node in [root] + root.find_children("*", "Node3D", true, false):
		if EngineerWorks3D.is_engineer(node):
			state["engineer_level"] = EngineerWorks3D.level_of(node)
		if AlchemyGuild3D.is_guild(node):
			state["alchemy_level"] = AlchemyGuild3D.level_of(node)
		if TrainingGround3D.is_ground(node):
			state["training_level"] = TrainingGround3D.level_of(node)
		if MercCare3D.is_facility(node):
			state["care_level"] = MercCare3D.level_of(node)
		if Runes3D.is_smith(node):
			state["runesmith_level"] = int(node.get_meta(Runes3D.META_LEVEL, 1))
		if Smithy3D.is_smithy(node):
			state["smithy_level"] = int(node.get_meta(Smithy3D.META_LEVEL, 1))
	var tower := root.get_node_or_null("WatchTower")
	if tower is WatchTower3D:
		state["tower"] = tower.to_snapshot()
	if root.has_node("GravityOrb"):
		state["gravity_orb"] = root.get_node("GravityOrb").to_snapshot()
	if root.get_node_or_null(Ballista3D.NODE_NAME) is Ballista3D:
		state["ballista"] = true
	var hp := {}
	for node in [root] + root.find_children("*", "Node3D", true, false):
		if not _is_siege_node(node) or node is Gate3D or node.has_method("get_core_type") and node.get_core_type() == "keep":
			continue
		var cur := SiegeTarget3D.current_hp(node)
		var mx := SiegeTarget3D.max_hp(node)
		if cur < mx or SiegeTarget3D.is_destroyed(node):
			hp[str(root.get_path_to(node))] = [cur, mx]
	if not hp.is_empty():
		state["hp"] = hp
	return state


static func _is_siege_node(node: Node) -> bool:
	if node.is_in_group("gravity_orbs_3d") or node.is_in_group("rupture_orbs_3d"):
		return true
	for group in SIEGE_GROUPS:
		if node.is_in_group(group):
			return true
	return false


# ── 복원 ─────────────────────────────────────────────────────

func apply(data: Dictionary) -> void:
	var runes := Runes3D.migrate_save(data)   # 옛 룬 이름표(2026-12-23 재기획 전)를 바꾼다
	var hud := get_tree().get_first_node_in_group("command_hud_3d")
	if runes.changed and hud != null:
		hud._event("룬이 새 규칙으로 바뀌었습니다" + (". 룬 %d개는 기본 룬으로 나눠 보관함에 넣었습니다" % runes.split if runes.split > 0 else ""), false)
	var time := _time()
	time._day_number = int(data.get("day", 1))
	time._phase = time.Phase.DAY
	time._elapsed = float(data.get("elapsed", 0.0))
	time.set_time_scale(time.TIME_SCALE_1X)

	var res := _node("VillageResources")
	res._amounts = (data.get("resources", {}) as Dictionary).duplicate(true)
	res.restore_meal_history(data.get("meal_history", []))
	_node("PopulationConsumption").last_consumed_day = int(data.get("food_consumed_day", time.get_day_number()))
	res._capacities = (data.get("capacities", {}) as Dictionary).duplicate(true)
	if res._amounts.has("food"):   # 2026-12-27 전에는 왕실 식량이 아무도 못 먹는 "food"로 들어왔다
		res._amounts["crop"] = int(res._amounts.get("crop", 0)) + int(res._amounts["food"])
		res._amounts.erase("food")
	for id in res._amounts:
		res.changed.emit(id, int(res._amounts[id]))

	var inn := _node("InnCapacity")
	inn._level = int(data.get("inn_level", 1))
	inn.level_changed.emit(inn._level, inn.get_worker_capacity(), inn.get_mercenary_capacity())
	_node("ThreatSystem").from_snapshot(data.get("threat", {}))
	_node("WaveManager").from_snapshot(data.get("wave", {}))

	MercSprite3D.assigned_looks = (data.get("looks", {}) as Dictionary).duplicate()
	MercCandidates.game_seed = int(data.get("merc_seed", 0))
	MercCandidates.hired_grades = (data.get("merc_grades", {}) as Dictionary).duplicate()
	_apply_mercs(data.get("mercs", []))
	_apply_ledger(data.get("ledger", {}))
	_apply_dungeons(data.get("dungeons", {}))
	_apply_exploration(data.get("exploration", {}))
	WorldRoads.service(get_tree()).from_snapshot(data.get("world_roads", {}))
	KingdomLetters.service(get_tree()).from_snapshot(data.get("letters", {}))
	if _market() != null:
		_market().restore_market(data.get("market", {}))
	var built_nodes := _apply_world(data.get("world", {}))
	var site_quarry := get_tree().get_first_node_in_group("site_quarry_3d")
	if site_quarry != null:
		preload("res://scripts/medieval_quarry_site_3d.gd").set_level(site_quarry, int(data.get("quarry_level", 1)))
	var levels: Dictionary = data.get("site_levels", {})
	for kind in levels:
		var site_node := preload("res://scripts/medieval_quarry_site_3d.gd").find_site(get_tree(), str(kind))
		if site_node != null:
			preload("res://scripts/medieval_quarry_site_3d.gd").set_level(site_node, int(levels[kind]))
	_apply_workers(data.get("workers", []), built_nodes)
	var meadow := preload("res://scripts/medieval_quarry_site_3d.gd").find_site(get_tree(), "wild_herb")
	if meadow != null:
		meadow.restore(data.get("herb_meadow", {}))
	# 아침까지 남은 적과 싸우던 저장이면 쓰러진 병사를 채우지 않는다. 적을 다 잡으면 그때 재편성한다.
	_apply_squads(data.get("squads", {}), not (data.get("enemies", {}) as Dictionary).get("field", []).is_empty())
	NightPrep.service(get_tree()).from_snapshot(data.get("night_prep", {}))
	_apply_enemies(data.get("enemies", {}))
	var roster3d := get_tree().get_first_node_in_group("mercenary_roster_3d")
	if roster3d != null:
		var rp: Array = data.get("retreat_point", [])
		if rp.size() == 2:
			roster3d.set_retreat_point(Vector3(float(rp[0]), 0.0, float(rp[1])))
		else:
			roster3d.clear_retreat_point()
	NavigationPolicy3D.request_rebuild_debounced(get_tree())


## 남은 적을 다시 세우고, 맵 위에 적이 있으면 아침처럼 용병·부대가 출전한 채 마지막 적이 죽을 때까지 싸운다
## (MercenaryRoster3D·SquadRoster3D의 남은 적 규칙과 같음). 옛 저장(키 없음)은 적 없이 시작한다.
func _apply_enemies(data: Dictionary) -> void:
	var spawner := _spawner()
	if spawner == null:
		return
	spawner.from_snapshot(data)
	if not spawner.has_lingering():
		return
	var roster3d := get_tree().get_first_node_in_group("mercenary_roster_3d")
	if roster3d != null:
		roster3d.spawn_night_actors()
		roster3d._defer_while_lingering(roster3d._end_of_battle)
	var squads := _squads()
	if squads != null:
		squads.spawn_night()
		if not spawner.lingering_cleared.is_connected(squads._end_of_battle):
			spawner.lingering_cleared.connect(squads._end_of_battle, CONNECT_ONE_SHOT)


func _apply_mercs(entries: Array) -> void:
	var roster := _node("MercenaryRoster")
	roster._mercenaries.clear()
	for entry in entries:
		roster._mercenaries.append(_dict_to_data(MercenaryData.new(), entry))
		MercCandidates.TRAITS.ensure(roster._mercenaries[-1])   # 특성이 없던 예전 저장
	roster.mercenaries_changed.emit()
	# 3D 명단은 같은 데이터를 참조한다(MercenaryHireSync3D와 같은 규약).
	var roster3d := get_tree().get_first_node_in_group("mercenary_roster_3d")
	if roster3d != null:
		roster3d._mercenaries.clear()
		for m in roster._mercenaries:
			roster3d._mercenaries.append(m)
		roster3d.mercenaries_changed.emit()


func _apply_ledger(data: Dictionary) -> void:
	var ledger := _node("DeathLedger")
	ledger._records.clear()
	for snap in data.get("records", []):
		var record := DeathRecord.from_snapshot(snap)
		ledger._records[record.record_id] = record
	ledger._next_id = int(data.get("next_id", ledger._records.size() + 1))
	ledger._original_mercenary_data = (data.get("originals", {}) as Dictionary).duplicate(true)


func _apply_dungeons(data: Dictionary) -> void:
	var dm := _node("DungeonManager")
	dm._instances.clear()
	var instances: Dictionary = data.get("instances", {})
	for id in instances:
		dm._instances[id] = DungeonDefinition.from_snapshot(instances[id])
		if dm._instances[id].get_state() == DungeonDefinition.DungeonState.IN_PROGRESS:
			dm.fail_run(id)
	dm._run_serials = (data.get("run_serials", {}) as Dictionary).duplicate(true)
	dm._run_rewards = (data.get("rewards", {}) as Dictionary).duplicate(true)
	dm.unlock_crypt()
	dm.settle_pending_rewards()
	var pm := _node("DungeonPreparationManager")
	pm._preparations.clear()
	var preps: Dictionary = data.get("preparations", {})
	for id in preps:
		pm._preparations[id] = DungeonPreparation.from_snapshot(preps[id])


func _apply_exploration(data: Dictionary) -> void:
	var em := _node("ExplorationManager")
	var regions: Dictionary = data.get("regions", {})
	for id in regions:
		em._regions[id] = ExplorationRegion.from_snapshot(regions[id])
	em._progress = (data.get("progress", {}) as Dictionary).duplicate(true)
	em.register_discovered_ruins()


func _apply_world(data: Dictionary) -> Array:
	# 시작 건물: 같은 순번·종류일 때만 위치·상태를 되돌린다.
	var baseline: Array = data.get("baseline", [])
	var fill := _fill()
	for entry in baseline:
		var i := int(entry.get("i", -1))
		if i < 0 or i >= _baseline.size() or not is_instance_valid(_baseline[i]):
			continue
		var root: Node3D = _baseline[i]
		if entry.get("removed", false):
			root.queue_free()
			continue
		if _kind_of(root) != str(entry.get("kind", "")):
			continue
		_place(root, entry)
		SiegeTarget3D.forget_bounds(root)
		_apply_state(root, entry.get("state", {}))
	# 플레이어가 지은 건물.
	var built_nodes: Array = []
	for entry in data.get("built", []):
		var node := _rebuild(entry)
		built_nodes.append(node)
		if node != null:
			_apply_state(node, entry.get("state", {}))
	var ground := _ground()
	if ground != null:
		ground.player_roads.clear()
		for road in data.get("roads", []):
			ground.add_road(road[0], road[1], float(road[2]), bool(road[3]))
	if fill != null:
		fill.refresh_aprons()
	for wall in get_tree().get_nodes_in_group("walls_3d"):
		if wall is Wall3D:
			wall.refresh_visual()
	return built_nodes


## 무너져 주저앉은 건물은 눌린 높이로 저장돼 있다. 새로 세운 건물의 높이를 지켜야 불러올 때마다 더 눌리지 않고, 고치면 제 높이로 선다.
static func _place(root: Node3D, entry: Dictionary) -> void:
	var tall := root.scale.y
	root.global_transform = entry["xf"]
	if int(entry.get("state", {}).get("hp", {}).get(".", [1])[0]) <= 0:
		root.scale.y = tall


func _rebuild(entry: Dictionary) -> Node3D:
	var xf: Transform3D = entry["xf"]
	var world := _world()
	match str(entry.get("type", "")):
		"house":
			var fill := _fill()
			if fill == null:
				return null
			var house: Node3D = fill.build_house_at(str(entry.get("kind", "house")), xf.origin, xf.basis.get_euler().y)
			if house != null:
				_place(house, entry)
			return house
		"tower":
			var fill := _fill()
			if fill == null:
				return null
			var tower: Node3D = fill.build_tower_at(xf.origin, xf.basis.get_euler().y, str(entry.get("kind", "watchtower")))
			if tower != null:
				_place(tower, entry)
			return tower
		"torch":
			var torch := TorchPost3D.new()
			world.add_child(torch)
			_place(torch, entry)
			return torch
		"town_wall":
			var style := str(entry.get("style", TownBuilder3D.WALL_STYLE))
			var piece := TownWall3D.make_segment(style if TownWall3D.STYLES.has(style) else TownBuilder3D.WALL_STYLE, FortressLayout3D.BUILDING_SCALE, float(entry.get("length", TownBuilder3D.WALL_LENGTH)))
			piece.name = "PlayerWallSegment"
			piece.set_meta(SiegeTarget3D.META_PLAYER_WALL, true)
			if bool(entry.get("reinforced", false)):
				piece.set_meta(SiegeTarget3D.META_REINFORCED, true)
				TownWall3D.mark_reinforced(piece)
			var parent := world.find_child("TownWall3D", true, false)
			(parent if parent != null else world).add_child(piece)
			_place(piece, entry)
			return piece
		"scene":
			var scene := load(str(entry.get("scene", ""))) as PackedScene
			if scene == null:
				return null
			var node := scene.instantiate() as Node3D
			if node is Gate3D and node.has_method("setup"):
				node.setup(str(entry.get("dir", "north")))
			world.add_child(node)
			_place(node, entry)
			if node is Quarry3D:
				_bind_quarry(node)
			return node
	return null


func _bind_quarry(quarry: Node3D) -> void:
	var best: Node = null
	var best_d := INF
	for deposit in get_tree().get_nodes_in_group("stone_deposits_3d"):
		var d := WorldCoords3D.distance_xz(deposit.global_position, quarry.global_position)
		if d < best_d:
			best_d = d
			best = deposit
	if best != null and best_d < 3.0 and not best.is_occupied() and best.occupy(quarry):
		quarry.bind_deposit(best)


func _apply_state(root: Node3D, state: Dictionary) -> void:
	if root is Farm3D:
		root.plant_crop(str(state.get("planting", "wheat")))
	if state.has("core"):
		var core: Dictionary = state["core"]
		root.set_upgrade_level(int(core.get("level", 1)))
		root.max_hp = int(core.get("max_hp", root.max_hp))
		root.current_hp = int(core.get("hp", root.max_hp))
		root.set_visual_integrity(float(root.current_hp) / maxf(root.max_hp, 1))
		root.health_changed.emit(root.current_hp, root.max_hp)
	if state.has("training_level"):
		for node in [root] + root.find_children("*", "Node3D", true, false):
			if TrainingGround3D.is_ground(node):
				node.set_meta(TrainingGround3D.META_LEVEL, int(state["training_level"]))
				TrainingGround3D.refresh_look(node)
	if state.has("care_level"):
		for node in [root] + root.find_children("*", "Node3D", true, false):
			if MercCare3D.is_facility(node):
				node.set_meta(MercCare3D.META_LEVEL, int(state["care_level"]))
	if state.has("runesmith_level"):
		for node in [root] + root.find_children("*", "Node3D", true, false):
			if Runes3D.is_smith(node):
				node.set_meta(Runes3D.META_LEVEL, int(state["runesmith_level"]))
	if state.has("smithy_level"):
		for node in [root] + root.find_children("*", "Node3D", true, false):
			if Smithy3D.is_smithy(node):
				node.set_meta(Smithy3D.META_LEVEL, int(state["smithy_level"]))
	if state.has("alchemy_level"):
		for node in [root] + root.find_children("*", "Node3D", true, false):
			if AlchemyGuild3D.is_guild(node):
				node.set_meta(AlchemyGuild3D.META_LEVEL, int(state["alchemy_level"]))
	if state.has("engineer_level"):
		for node in [root] + root.find_children("*", "Node3D", true, false):
			if EngineerWorks3D.is_engineer(node):
				node.set_meta(EngineerWorks3D.META_LEVEL, int(state["engineer_level"]))
	if state.has("gate_hp") and root is Gate3D:
		var gate := root as Gate3D
		gate.current_hp = int(state["gate_hp"])
		if gate.current_hp <= 0:
			gate.state = Gate3D.GateState.BREACHED   # breached 신호는 보내지 않는다. 방금 뚫린 것이 아니다
			gate._apply_state()
			gate.gate_state_changed.emit(gate, true)
		else:
			gate._sync_damage_visual()
			if state.has("gate_open"):   # 옛 저장은 키가 없어 시작 상태 그대로
				gate.set_open(bool(state["gate_open"]))
	var tower := root.get_node_or_null("WatchTower")
	if tower is WatchTower3D:
		tower.from_snapshot(state.get("tower", {}))
	if bool(state.get("ballista", false)) and root.is_in_group("town_wall_segments_3d"):
		Ballista3D.mount(root)
	elif state.has("gravity_orb") and root.is_in_group("town_wall_segments_3d"):
		var orb := TownBuilder3D.Rupture.new() if state.gravity_orb.get("type") == "rupture" else TownBuilder3D.Orb.new()
		root.add_child(orb)
		orb.from_snapshot(state.gravity_orb)
	var hp: Dictionary = state.get("hp", {})
	for path in hp:
		var node := root.get_node_or_null(NodePath(path)) as Node3D
		if node == null:
			continue
		_set_siege_hp(node, int(hp[path][0]), int(hp[path][1]))


static func _set_siege_hp(node: Node3D, hp: int, mx: int) -> void:
	if node is Wall3D:
		var wall := node as Wall3D
		wall.current_hp = clampi(hp, 0, wall.max_hp)
		var presentation := wall.get_node_or_null("DamagePresentation")
		if presentation != null:
			presentation.set_integrity(float(wall.current_hp) / maxf(wall.max_hp, 1))
		return
	node.set_meta(SiegeTarget3D.META_MAX, mx)
	node.set_meta(SiegeTarget3D.META_HP, hp)
	var has_states := node.has_method("set_visual_integrity") and node.get_node_or_null("DamagePresentation") != null
	if has_states:
		node.set_visual_integrity(float(hp) / maxf(mx, 1))
	if node.is_in_group(SiegeTarget3D.WALL_SEGMENT_GROUP):
		TownWall3D.show_damage(node, float(hp) / maxf(mx, 1))  # 기울기·부러진 말뚝도 저장된 체력대로
	if hp <= 0:
		node.set_meta(SiegeTarget3D.META_DOWN, true)
		SiegeTarget3D.dim_lights(node, true)
		if not has_states and not node.has_meta("siege_scale_y"):
			node.set_meta("siege_scale_y", node.scale.y)
			node.scale.y *= 0.35
		if node.is_in_group(SiegeTarget3D.WALL_SEGMENT_GROUP) and not node.has_meta("wall_shapes"):
			SiegeTarget3D.set_wall_solid(node, false)


func _apply_workers(entries: Array, built_nodes: Array) -> void:
	var roster := _node("WorkerRoster")
	for actor in roster._actors.values():
		if is_instance_valid(actor):
			actor.queue_free()
	roster._actors.clear()
	roster._workers.clear()
	var assignments: Array = []
	for entry in entries:
		var worker := _dict_to_data(WorkerData.new(), entry) as WorkerData
		roster._workers.append(worker)
		var index := int(entry.get("workplace", -1))
		if index >= 0 and index < built_nodes.size() and built_nodes[index] != null:
			assignments.append([worker, built_nodes[index]])
		elif str(entry.get("site", "")) != "" or bool(entry.get("site_quarry", false)):
			var kind := str(entry.get("site", "")) if str(entry.get("site", "")) != "" else "quarry"
			var site := preload("res://scripts/medieval_quarry_site_3d.gd").find_site(get_tree(), kind)
			if site != null:
				assignments.append([worker, site])
	roster.workers_changed.emit()
	for pair in assignments:
		roster.assign(pair[0], pair[1])


func _apply_squads(data: Dictionary, fighting := false) -> void:
	var roster := _squads()
	if roster == null or data.is_empty():
		return
	roster.squads.clear()
	for entry in data.get("squads", []):
		var e := entry as Dictionary
		# 2026-11-17 이전 저장의 고용 부대장(leader)은 없어진 개념이라 버린다. 부대 자리·방향은 남긴다.
		roster.squads.append({"id": String(e.get("id", "")), "name": String(e.get("name", "")),
			"zone": int(e.get("zone", MercenaryData.DefenseZone.WEST)), "soldiers": int(e.get("soldiers", 0)),
			"elite_id": String(e.get("elite_id", ""))})
		if String(e.get("post", "")) != "":
			roster.squads.back()["post"] = String(e.get("post", ""))
	roster._serial = int(data.get("serial", roster.squads.size()))
	roster._soldier_serial = int(data.get("soldier_serial", 0))
	if fighting:
		roster.squads_changed.emit()
	else:
		roster.muster()


# ── 노드 찾기 ────────────────────────────────────────────────

func _node(autoload: String) -> Node:
	return get_node("/root/" + autoload)


func _time() -> Node:
	return _node("GameTime")


func _world() -> Node:
	var world := get_tree().get_first_node_in_group("world3d")
	return world if world != null else get_tree().current_scene


func _fill() -> Node:
	return _world().find_child("TownFill3D", true, false)


func _ground() -> Node:
	return _world().find_child("GroundTiles3D", true, false)


func _keep() -> Node:
	for core in get_tree().get_nodes_in_group("core_buildings_3d"):
		if core.get_core_type() == "keep":
			return core
	return null


func _market() -> Node:
	return get_tree().get_first_node_in_group("village_services")


func _spawner() -> Node:
	return get_tree().get_first_node_in_group("first_encounter_spawner_3d")


func _squads() -> Node:
	return get_tree().get_first_node_in_group("squad_roster_3d")
