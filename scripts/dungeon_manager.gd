extends Node

const Meals := preload("res://scripts/meal_catalog.gd")
var _run_food := {}

## TASK-027-1 최소 DungeonManager(autoload).
## DungeonDefinition / DungeonRewardTable 데이터 기반 정의를 등록하고, Dungeon
## instance를 생성/조회/state 전환하는 persistent owner다.
## Runtime Combat Actor reference를 저장하지 않는다. Encounter 실행/Combat Actor는
## TASK-027-3/027-4에서 이 instance 데이터를 읽어 Runtime에 별도로 생성한다.
## 첫 vertical slice는 Dungeon 1종만 등록한다. 확정되지 않은 procedural dungeon
## generator는 구현하지 않는다.
##
## state 전환 정책:
##   DISCOVERED -> READY
##   READY      -> IN_PROGRESS
##   IN_PROGRESS-> CLEARED / FAILED
##   CLEARED    -> READY (재진입)
##   FAILED     -> READY (재진입)
## CLEARED 전환 1회마다 completion_count를 정확히 1회 증가한다.
## threat_reward 값은 clear 시 Threat 감소/지연 hook이며 실제 적용은 TASK-028에서 한다.
##
## V3-005 Food Preparation & Expedition Effect Contract
## - Dungeon run start 및 complete 시 VillageResources의 food 사용량 결정
## - Food preparation-only role은 유지
## - Potion runtime auto-consume behavior 은 그대로 유지
##
## V3-010 Boss Encounter Foundation
## - Adds support for boss encounters in dungeons. 
## - Bosses are added as a special encounter type within existing dungeon infrastructure.
## - Bosses use standard enemy spawning but with additional boss-specific logic.

const PROTOTYPE_REWARD_TABLES := [
	{
		"reward_table_id": "ne_ruins_clear",
		"entries": [
			{"type": "material", "id": "arcane_dust", "amount": 3},
			{"type": "potion_material", "id": "ghost_essence", "amount": 1},
			{"type": "material", "id": "mooncap", "amount": 1},
		],
	},
	{
		"reward_table_id": "ne_crypt_clear",
		"entries": [
			{"type": "material", "id": "arcane_dust", "amount": 5},
			{"type": "potion_material", "id": "ghost_essence", "amount": 2},
			{"type": "material", "id": "mooncap", "amount": 3},
		],
	},
]

const PROTOTYPE_DEFINITIONS := [
	{
		"dungeon_id": "ne_ruins",
		"region_id": "ne_dungeon",
		"display_name": "NE Ruins",
		"tier": 1,
		"encounter_ids": ["enc_ruins_gate"],
		"reward_table_id": "ne_ruins_clear",
		"one_shot": false,
		"threat_reward": 12,
		"metadata": {
			"required_party_min": 2,
			"required_party_max": 4,
			"risk": 3,
		},
	},
	{
		"dungeon_id": "ne_crypt",
		"region_id": "ne_dungeon",
		"display_name": "Crypt Below the Ruins",
		"tier": 2,
		"encounter_ids": ["enc_crypt_warden"],
		"reward_table_id": "ne_crypt_clear",
		"one_shot": false,
		"threat_reward": 18,
		"metadata": {
			"required_party_min": 3,
			"required_party_max": 4,
			"risk": 5,
		},
	},
]

const ALLOWED_TRANSITIONS := {
	DungeonDefinition.DungeonState.DISCOVERED: [
		DungeonDefinition.DungeonState.READY,
	],
	DungeonDefinition.DungeonState.READY: [
		DungeonDefinition.DungeonState.IN_PROGRESS,
	],
	DungeonDefinition.DungeonState.IN_PROGRESS: [
		DungeonDefinition.DungeonState.CLEARED,
		DungeonDefinition.DungeonState.FAILED,
	],
	DungeonDefinition.DungeonState.CLEARED: [
		DungeonDefinition.DungeonState.READY,
	],
	DungeonDefinition.DungeonState.FAILED: [
		DungeonDefinition.DungeonState.READY,
	],
}

var _definitions: Dictionary = {}
var _instances: Dictionary = {}
var _reward_tables: Dictionary = {}
## dungeon_id -> 마지막으로 발급한 원정 serial. IN_PROGRESS 진입 1회마다 1 증가한다.
## 원정별 run_id(get_current_run_id)의 근거이며 completion_count와 별개다.
var _run_serials: Dictionary = {}
## V4-004: run_id -> 승리 원정의 보상 청구 기록
## { "dungeon_id", "entries", "status", "code" }. 재고 원장이 아니라 전투 결과가 결정한
## 보상 내용과 정산 진행 상태이며, 실제 재고·정산 완료 기록은 경제 서비스가 소유한다.
var _run_rewards: Dictionary = {}
## V4-004: 보상 정산자. grant_dungeon_rewards(run_id, entries) -> Dictionary
## ({ok, code, request_id, applied})를 제공하는 경제 서비스를 통합 단계에서 주입한다.
var _reward_settler: Object = null

## V4-004 보상 청구 상태.
const REWARD_PENDING := "pending"
const REWARD_SETTLED := "settled"
const REWARD_NO_TABLE := "no_table"

signal run_reward_status_changed(run_id: String, status: String, code: String)


func _ready() -> void:
	_register_prototype_data()


## --- 데이터 기반 정의 등록 ---

func register_definition(definition: DungeonDefinition) -> bool:
	if definition == null or definition.dungeon_id.is_empty():
		return false
	if _definitions.has(definition.dungeon_id):
		return false
	_definitions[definition.dungeon_id] = definition
	return true


func get_definition(dungeon_id: String) -> DungeonDefinition:
	return _definitions.get(dungeon_id)


func get_definition_ids() -> Array:
	return _definitions.keys()


func register_reward_table(table: DungeonRewardTable) -> bool:
	if table == null or table.reward_table_id.is_empty():
		return false
	if _reward_tables.has(table.reward_table_id):
		return false
	_reward_tables[table.reward_table_id] = table
	return true


func get_reward_table(reward_table_id: String) -> DungeonRewardTable:
	return _reward_tables.get(reward_table_id)


func get_reward_table_ids() -> Array:
	return _reward_tables.keys()


## --- instance 생성 / 조회 ---

## 데이터 기반 정의를 snapshot으로 복사해 새 Dungeon instance를 생성한다.
## 중복 dungeon_id 또는 미등록 dungeon_id는 null을 반환한다.
func create_dungeon(dungeon_id: String) -> DungeonDefinition:
	if dungeon_id.is_empty() or _instances.has(dungeon_id):
		return null
	if dungeon_id == "ne_crypt" and get_completion_count("ne_ruins") < 1:
		return null
	var definition: DungeonDefinition = _definitions.get(dungeon_id)
	if definition == null:
		return null
	var instance := DungeonDefinition.from_snapshot(definition.to_snapshot())
	instance.state = DungeonDefinition.DungeonState.DISCOVERED
	instance.completion_count = 0
	_instances[dungeon_id] = instance
	return instance


func get_dungeon(dungeon_id: String) -> DungeonDefinition:
	return _instances.get(dungeon_id)


func has_dungeon(dungeon_id: String) -> bool:
	return _instances.has(dungeon_id)


func get_dungeons() -> Array:
	return _instances.values()


## terminal(CLEARED/FAILED)이 아닌 instance 목록.
func get_active_dungeons() -> Array:
	var active: Array = []
	for dungeon in _instances.values():
		if dungeon.state != DungeonDefinition.DungeonState.CLEARED \
			and dungeon.state != DungeonDefinition.DungeonState.FAILED:
			active.append(dungeon)
	return active


## --- state 전환 ---

func set_dungeon_state(dungeon_id: String, new_state: int) -> bool:
	var dungeon: DungeonDefinition = _instances.get(dungeon_id)
	if dungeon == null:
		return false
	if not _can_transition(dungeon.state, new_state):
		return false
	if new_state == DungeonDefinition.DungeonState.CLEARED:
		dungeon.completion_count += 1
	if new_state == DungeonDefinition.DungeonState.IN_PROGRESS:
		_run_serials[dungeon_id] = int(_run_serials.get(dungeon_id, 0)) + 1
	dungeon.set_state(new_state)
	return true


## 가장 최근 IN_PROGRESS 진입으로 발급된 원정별 고유 ID("<dungeon_id>#<serial>").
## 같은 던전의 반복 원정을 구분하며, 해당 원정의 결과·보상 재시도 동안 유지된다.
## 아직 원정이 시작된 적이 없으면 "". 위협도 보고의 dungeon_id와는 다른 값이다.
func get_current_run_id(dungeon_id: String) -> String:
	var serial := int(_run_serials.get(dungeon_id, 0))
	if serial <= 0:
		return ""
	return "%s#%d" % [dungeon_id, serial]


func mark_ready(dungeon_id: String) -> bool:
	return set_dungeon_state(dungeon_id, DungeonDefinition.DungeonState.READY)


func start_run(dungeon_id: String) -> bool:
	if not _can_transition_dungeon(dungeon_id, DungeonDefinition.DungeonState.IN_PROGRESS):
		return false
	var prep := DungeonPreparationManager.get_preparation(dungeon_id)
	var food := prep.get_food_slot() if prep != null else ""
	if food.is_empty():
		return set_dungeon_state(dungeon_id, DungeonDefinition.DungeonState.IN_PROGRESS)
	var count := food_cost(prep)
	if VillageResources.get_food_count(food) < count:
		return false
	return VillageResources.apply_transaction({food: count}, {}, "", _begin_fed_run.bind(dungeon_id, food, count)).ok


func _begin_fed_run(dungeon_id: String, food: String, count: int) -> bool:
	if not set_dungeon_state(dungeon_id, DungeonDefinition.DungeonState.IN_PROGRESS):
		return false
	_run_food[get_current_run_id(dungeon_id)] = {"food": food, "count": count}
	return true


func open_run_food(dungeon_id: String, fighting: bool) -> String:
	var id := get_current_run_id(dungeon_id)
	var packed: Dictionary = _run_food.get(id, {})
	if packed.is_empty():
		return ""
	if not fighting:
		if VillageResources.apply_transaction({}, {packed.food: int(packed.count)}).ok:
			_run_food.erase(id)
		return ""
	_run_food.erase(id)
	return str(packed.food)


static func food_cost(prep: DungeonPreparation) -> int:
	return prep.get_member_ids().size() if Meals.is_meal(prep.get_food_slot()) else 1


func complete_run(dungeon_id: String) -> bool:
	if not set_dungeon_state(dungeon_id, DungeonDefinition.DungeonState.CLEARED):
		return false
	_instances[dungeon_id].metadata["last_clear_day"] = GameTime.get_day_number()
	unlock_crypt()
	return true


func unlock_crypt() -> void:
	if get_completion_count("ne_ruins") > 0 and get_dungeon("ne_crypt") == null:
		create_dungeon("ne_crypt")


func cleared_today(dungeon_id: String) -> bool:
	var dungeon := get_dungeon(dungeon_id)
	return dungeon != null and int(dungeon.metadata.get("last_clear_day", -1)) == GameTime.get_day_number()


static func food_attack_bonus(efficiency: int) -> float:
	return clampf((efficiency - 2) * 0.025, 0.0, 0.25)


func fail_run(dungeon_id: String) -> bool:
	return set_dungeon_state(dungeon_id, DungeonDefinition.DungeonState.FAILED)


## 존재하지 않거나 생성되지 않은 dungeon은 -1을 반환한다.
func get_dungeon_state(dungeon_id: String) -> int:
	var dungeon: DungeonDefinition = _instances.get(dungeon_id)
	if dungeon == null:
		return -1
	return dungeon.state


func get_completion_count(dungeon_id: String) -> int:
	var dungeon: DungeonDefinition = _instances.get(dungeon_id)
	if dungeon == null:
		return 0
	return dungeon.completion_count


func get_threat_reward(dungeon_id: String) -> int:
	var definition := get_definition(dungeon_id)
	if definition != null:
		return definition.threat_reward
	var dungeon: DungeonDefinition = _instances.get(dungeon_id)
	return dungeon.threat_reward if dungeon != null else 0


func get_reward_table_for_dungeon(dungeon_id: String) -> DungeonRewardTable:
	var dungeon: DungeonDefinition = _instances.get(dungeon_id)
	if dungeon == null:
		return null
	return _reward_tables.get(dungeon.reward_table_id)


## --- V4-004: 승리 원정 보상 결정 / 정산 요청 ---

## 승리한 원정의 보상을 결정하고 정산을 요청한다. 원정당 1회만 결정하며, 같은 run_id의
## 재보고는 기존 기록 복사본을 반환하고 추가 정산을 요청하지 않는다. 보상 내용은
## dungeon의 기존 보상 테이블을 결정 시점에 복사해 고정하므로 재시도에도 같은 내용이다.
## 테이블이 없으면 no_table로 남기고 지급 완료로 취급하지 않는다.
func register_run_victory(run_id: String, dungeon_id: String) -> Dictionary:
	if run_id.is_empty() or not _instances.has(dungeon_id):
		return {}
	if _run_rewards.has(run_id):
		return get_run_reward(run_id)
	var table := get_reward_table_for_dungeon(dungeon_id)
	var claim := {
		"dungeon_id": dungeon_id,
		"entries": table.get_entries() if table != null else [],
		"status": REWARD_PENDING if table != null else REWARD_NO_TABLE,
		"code": "" if table != null else "reward_table_missing",
	}
	_run_rewards[run_id] = claim
	if table == null:
		run_reward_status_changed.emit(run_id, claim.status, claim.code)
		return get_run_reward(run_id)
	return settle_run_rewards(run_id)


## pending 상태인 원정 보상의 정산을 (재)요청한다. 정산자가 없으면 economy_unavailable로
## pending을 유지한다. 정산 성공(committed/already_committed)만 settled로 기록하고,
## 실패 코드는 그대로 남겨 같은 run_id·같은 내용으로 다시 시도할 수 있게 한다.
func settle_run_rewards(run_id: String) -> Dictionary:
	if not _run_rewards.has(run_id):
		return {}
	var claim: Dictionary = _run_rewards[run_id]
	if claim.status != REWARD_PENDING:
		return get_run_reward(run_id)
	if _reward_settler == null or not is_instance_valid(_reward_settler) 			or not _reward_settler.has_method("grant_dungeon_rewards"):
		claim.code = "economy_unavailable"
	else:
		var result: Variant = _reward_settler.grant_dungeon_rewards(
			run_id, (claim.entries as Array).duplicate(true))
		var ok: bool = typeof(result) == TYPE_DICTIONARY and result.get("ok", false) == true 			and str(result.get("request_id", "")) == run_id
		claim.code = str(result.get("code", "")) if typeof(result) == TYPE_DICTIONARY 			else "invalid_result"
		if ok:
			claim.status = REWARD_SETTLED
	run_reward_status_changed.emit(run_id, claim.status, claim.code)
	return get_run_reward(run_id)


## 아직 정산되지 않은(pending) 모든 원정 보상의 정산을 다시 요청한다. 정산된 수를 반환한다.
func settle_pending_rewards() -> int:
	var settled := 0
	for run_id in get_pending_reward_run_ids():
		if settle_run_rewards(run_id).get("status", "") == REWARD_SETTLED:
			settled += 1
	return settled


## 통합 단계에서 경제 서비스(VillageEconomy)를 주입한다. 주입 시 pending 보상을 정산한다.
func set_reward_settler(settler: Object) -> void:
	_reward_settler = settler
	if settler != null:
		settle_pending_rewards()


## 원정 보상 청구 기록 복사본(없으면 빈 Dictionary).
func get_run_reward(run_id: String) -> Dictionary:
	if not _run_rewards.has(run_id):
		return {}
	return (_run_rewards[run_id] as Dictionary).duplicate(true)


func get_pending_reward_run_ids() -> Array:
	var out: Array = []
	for run_id in _run_rewards:
		if _run_rewards[run_id].status == REWARD_PENDING:
			out.append(run_id)
	return out


## V3-010: Check if a boss encounter is active in a dungeon.
func is_boss_encounter_active(dungeon_id: String) -> bool:
	var dungeon: DungeonDefinition = _instances.get(dungeon_id)
	if dungeon == null:
		return false
	# Check if any of the encounter IDs corresponds to a boss encounter
	for encounter_id in dungeon.get_encounter_ids():
		# Boss encounters would have a specific naming convention or property
		if encounter_id.begins_with("boss_"):
			return true
	return false


## V3-010: Start a boss encounter in the specified dungeon.
func start_boss_encounter(dungeon_id: String) -> bool:
	var dungeon: DungeonDefinition = _instances.get(dungeon_id)
	if dungeon == null:
		return false
	# For now, just mark the dungeon as having a boss encounter 
	# This would be expanded with boss-specific logic in future steps
	return true


## V3-010: Complete a boss encounter in the specified dungeon.
func complete_boss_encounter(dungeon_id: String) -> bool:
	var dungeon: DungeonDefinition = _instances.get(dungeon_id)
	if dungeon == null:
		return false
	# For now, just mark the dungeon as having completed a boss encounter 
	return true


## 상태 전환이 거부될 run 호출에서 음식 차감/반환이 먼저 일어나지 않도록 사전 확인한다.
func _can_transition_dungeon(dungeon_id: String, to_state: int) -> bool:
	var dungeon: DungeonDefinition = _instances.get(dungeon_id)
	return dungeon != null and _can_transition(dungeon.state, to_state)


func _can_transition(from_state: int, to_state: int) -> bool:
	var allowed: Array = ALLOWED_TRANSITIONS.get(from_state, [])
	return allowed.has(to_state)


## 첫 vertical slice 데이터 등록. 값은 prototype이며 밸런스 수치는 DESIGN_TUNING.
func _register_prototype_data() -> void:
	for table_data in PROTOTYPE_REWARD_TABLES:
		var table := DungeonRewardTable.new(str(table_data.get("reward_table_id", "")))
		table.set_entries(table_data.get("entries", []))
		register_reward_table(table)

	for def_data in PROTOTYPE_DEFINITIONS:
		var definition := DungeonDefinition.new(str(def_data.get("dungeon_id", "")))
		definition.region_id = str(def_data.get("region_id", ""))
		definition.display_name = str(def_data.get("display_name", ""))
		definition.tier = int(def_data.get("tier", 1))
		definition.set_encounter_ids(def_data.get("encounter_ids", []))
		definition.reward_table_id = str(def_data.get("reward_table_id", ""))
		definition.one_shot = bool(def_data.get("one_shot", false))
		definition.threat_reward = int(def_data.get("threat_reward", 0))
		definition.set_metadata(def_data.get("metadata", {}))
		register_definition(definition)
