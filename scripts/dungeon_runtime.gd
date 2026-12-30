extends Node
class_name DungeonRuntime

## TASK-027-3 Dungeon Runtime Scene / Actor Lifecycle.
## Dungeon Encounter 최소 Runtime arena(dungeon_arena_3d.tscn)를 진입 시(load) /
## 종료 시(unload) 동적으로 인스턴스화하고, arena에서 Party(MercenaryActor3D)와
## Enemy(EnemyActor3D)를 spawn / cleanup하는 lifecycle controller다.
##
## - 기존 3D Combat Actor(MercenaryActor3D/EnemyActor3D)와 Navigation3D
##   (NavigationManager3D, dungeon arena 내 1 region)를 재사용한다.
## - arena는 dungeon entry 때만 로드되므로 평상시(Overworld DAY/NIGHT) 트리의
##   Foundation 단일 NavigationRegion3D 불변식(정확히 1개)을 깨지 않는다.
## - Party는 persistent Mercenary identity(MercenaryData)로만 spawn하며, spawn 시
##   진행 중인 encounter에 동일 identity actor가 있으면 중복 생성하지 않는다.
## - encounter 종료(end_run) 시 살아 있는 Party를 roster data로 복귀하고 arena를
##   포함한 Runtime node 전체를 queue_free로 정리(cleanup). queue_free 직접 사용이므로
##   die()를 거치지 않아 Death Ledger death를 기록하지 않는다.
## - dungeon scene/arena는 첫 vertical slice 1종만 사용한다. procedural room
##   generator / Player Avatar / 신규 Combat Framework는 구현하지 않는다.
## - Party member id authoritative source는 DungeonPreparationManager preparation과
##   동일한 /root/MercenaryRoster(autoload)다. depart()로 IN_PROGRESS가 된 dungeon만
##   begin_run을 허용한다.

const ARENA_SCENE := "res://scenes/dungeon_arena_3d.tscn"
const MERCENARY_SCENE := "res://scenes/mercenary_3d.tscn"
const ENEMY_SCENE := "res://scenes/enemy_3d.tscn"

## 첫 vertical slice Encounter 정의(encounter_id 기반, data-driven).
## 밸런스 수치는 prototype이며 DESIGN_TUNING.
const ENCOUNTERS := {
	"enc_ruins_gate": {
		"enemies": [
			{"type": "폐허의 해골병", "id": "Ruins Guard", "count": 2, "look": "skeleton_warrior", "hp": 52, "damage": 6, "interval": 1.25},
			{"type": "폐허의 방패병", "id": "Ruins Guard", "count": 1, "look": "orc_shieldbearer", "hp": 76, "damage": 8, "interval": 1.4},
		],
	},
	"enc_crypt_warden": {
		"enemies": [
			{"type": "묘실의 해골병", "count": 2, "look": "skeleton_warrior", "hp": 60, "damage": 7, "interval": 1.2},
			{"type": "묘실의 방패병", "count": 1, "look": "orc_shieldbearer", "hp": 88, "damage": 9, "interval": 1.4},
			{"type": "묘실 수호자", "count": 1, "look": "giant_troll", "hp": 125, "damage": 13, "interval": 1.55},
		],
	},
}

## party spawn 행 / enemy spawn 행의 arena local world XZ 기준 위치.
const PARTY_START := Vector3(0, 0, 12)
const ENEMY_START := Vector3(0, 0, -12)
## 같은 행에 겹치지 않도록 결정적 소량 offset.
const SPAWN_SPACING := 2.0

## encounter 진군 라인(encounter rally). 파티가 이 지점을 결집 앵커로 삼고 전진해
## 기존 자동전투 AI로 교전한다(TASK-027-4). ENEMY_START 근처이므로 적이 자동전투
## 획득 범위(MercenaryActor3D.CHASE_RETURN_DISTANCE≈22.5u) 안에 들어온다.
## 새 Defense Zone/전투 런타임을 만들지 않고 기존 defense_point(내부 앵커)만
## 옮기므로 Overworld capture zone/Defense Zone UI와 충돌하지 않는다.
const ENCOUNTER_RALLY := ENEMY_START + Vector3(0, 0, 14)

## arena를 마을과 겹치지 않는 별도 공간에 둔다. world 지면(1536u, ±768)과 경계 밖이라
## 마을 지면·건물·밤 방어 전투와 겹치지 않는다. 위 spawn/rally 상수는 arena local 좌표이며
## 외부에는 _arena_point()로 변환한 world 좌표만 노출한다.
const ARENA_ORIGIN := Vector3(0, 0, WorldCoords3D.WORLD_HALF_UNITS + 400)

var _dungeon_id := ""
var _active := false
## 현재 로드된 dungeon arena node(Node3D).
var _arena: Node = null
## party actor: mercenary_id -> MercenaryActor3D
var _party_actors: Dictionary = {}
## enemy actor 목록(EnemyActor3D)
var _enemy_actors: Array[Node] = []
## encounter 종료(end_run) 시 alive 상태로 roster 복귀된 party identity 목록.
var _returned_alive_ids: Array = []

## V4-002: 현재 run phase. 미활성(run 없음)이면 IDLE.
var _phase: RunPhase = RunPhase.IDLE
## V4-003: 마지막으로 해소된 outcome(초기 NONE). evaluate_outcome() 성공 1회만 갱신.
var _last_outcome: Outcome = Outcome.NONE
## V4-003: 진행 중 run에서 해소가 일어났는지 run당 정확히 1회 가드(2차 호출 ""));
## begin_run 시작 시(또는 이전 해소 완료 시) NONE으로 리셋된다.
var _resolved_outcome: Outcome = Outcome.NONE
## 진행 중 원정의 고유 ID(DungeonManager.get_current_run_id). begin_run에서 고정된다.
var _run_id := ""
## 마지막으로 종료된 원정의 ID. end_run 후에도 유지되어 결과 후속 처리에 쓰인다.
var _last_run_id := ""
## 전투 사망 후 결과 판정이 이번 프레임 끝에 예약되어 있는지(중복 예약 방지).
var _outcome_check_queued := false
var _arena_nav_map := RID()
var _packed_regular := {}
var _packed_potions: Array = []
var _food_attack_multiplier := 1.0
var _meal_effects := {}
const Meals := preload("res://scripts/meal_catalog.gd")
var _auto_retreat := false
var _retreating := false

signal encounter_started(dungeon_id: String)
signal encounter_ended(dungeon_id: String)
## V4-002: run phase 전이 신호(from, to). begin_run 성공 시
## IDLE→DEPLOYMENT→(alive enemy 존재 시)COMBAT으로 진행하고, end_run 시
## RESOLVED→(cleanup)→IDLE로 마무리한다.
signal phase_changed(from: int, to: int)
## V4-003: 정확한 전투 결과 해소 신호(outcome, dungeon_id). end_run cleanup 전에
## run당 정확히 1회 emit된다.
signal run_outcome(outcome: int, dungeon_id: String)

## V4-002: dungeon run phase machine. IDLE은 미활성(진행 중 run 없음)을 의미하고,
## begin_run 성공 시 DEPLOYMENT로 진입한 뒤 alive enemy가 있으면 COMBAT으로 전이한다.
## end_run 시 RESOLVED로 전이해 해소 상태가 관찰되는 순간을 보장한 뒤 IDLE로 복귀한다.
enum RunPhase { IDLE, DEPLOYMENT, COMBAT, RESOLVED }

const RUN_PHASE_NAMES := {
	RunPhase.IDLE: "IDLE",
	RunPhase.DEPLOYMENT: "DEPLOYMENT",
	RunPhase.COMBAT: "COMBAT",
	RunPhase.RESOLVED: "RESOLVED",
}

## V4-003: dungeon combat outcome. evaluate_outcome()이 단일 source of truth로
## VICTORY/DEFEAT를 판정하고 run당 정확히 1회 해소(resolution)한다.
enum Outcome { NONE, VICTORY, DEFEAT, RETREAT }

const OUTCOME_NAMES := {
	Outcome.NONE: "NONE",
	Outcome.VICTORY: "VICTORY",
	Outcome.DEFEAT: "DEFEAT",
	Outcome.RETREAT: "RETREAT",
}


func _ready() -> void:
	add_to_group("dungeon_runtime")
	var preparation_manager := get_node_or_null("/root/DungeonPreparationManager")
	if preparation_manager != null and preparation_manager.has_signal("run_started"):
		var callback := Callable(self, "begin_run")
		if not preparation_manager.run_started.is_connected(callback):
			preparation_manager.run_started.connect(callback)


func is_run_active() -> bool:
	return _active


func is_retreating() -> bool:
	return _retreating


func get_packed_potion_count() -> int:
	return _packed_potions.size()


func _physics_process(_delta: float) -> void:
	if not _active or _resolved_outcome != Outcome.NONE or not (_auto_retreat or _retreating):
		return
	var party := _alive_party_actors()
	if party.is_empty():
		return
	if _retreating:
		var exit := get_retreat_safe_rally()
		if party.all(func(actor): return WorldCoords3D.distance_xz(actor.global_position, exit) <= 2.0):
			_resolve_run(Outcome.RETREAT)
	elif _auto_retreat and party.any(func(actor): return actor.current_hp * 4 <= actor.merc_data.max_hp):
		apply_tactical_command(TacticalCommandUI.Command.RETREAT)


func get_dungeon_id() -> String:
	return _dungeon_id


func get_arena() -> Node:
	return _arena


## V4-002: 현재 run phase(RunPhase.IDLE 등, int).
func get_phase() -> int:
	return _phase


## V4-002: 현재 run phase 이름("IDLE"/"DEPLOYMENT"/"COMBAT"/"RESOLVED").
func get_phase_name() -> String:
	return RUN_PHASE_NAMES.get(_phase, "?")


## V4-003: 마지막으로 해소된 outcome(Outcome.NONE/VICTORY/DEFEAT, int).
## 미해결 수동 end_run 후에도 NONE을 유지한다.
func get_last_outcome() -> int:
	return _last_outcome


## V4-003: 마지막으로 해소된 outcome 이름("NONE"/"VICTORY"/"DEFEAT").
func get_last_outcome_name() -> String:
	return OUTCOME_NAMES.get(_last_outcome, "?")


## --- encounter lifecycle ---

## dungeon encounter를 시작한다. dungeon arena scene을 로드하고 preparation 파티를
## persistent identity로, dungeon 정의의 encounter_ids를 data-driven으로 Enemy를
## spawn한다. dungeon이 IN_PROGRESS가 아니거나 파티가 비어 있으면 시작하지 않는다.
## clean하게 시작되면 encounter_started를 emit하고 true를 반환한다.
func begin_run(dungeon_id: String) -> bool:
	if _active:
		return false
	var dungeon: DungeonDefinition = DungeonManager.get_dungeon(dungeon_id)
	if dungeon == null:
		return false
	if dungeon.get_state() != DungeonDefinition.DungeonState.IN_PROGRESS:
		return false
	var prep := DungeonPreparationManager.get_preparation(dungeon_id)
	if prep == null:
		DungeonManager.open_run_food(dungeon_id, false)
		return false
	var member_ids := prep.get_member_ids()
	if member_ids.is_empty():
		DungeonManager.open_run_food(dungeon_id, false)
		return false
	var scene: PackedScene = load(ARENA_SCENE)
	if scene == null:
		DungeonManager.open_run_food(dungeon_id, false)
		return false
	_run_id = DungeonManager.get_current_run_id(dungeon_id)
	_returned_alive_ids = []
	_arena = scene.instantiate()
	# nav bake·actor 배치가 world 좌표로 처리되도록 tree 진입 전에 위치를 정한다.
	(_arena as Node3D).position = ARENA_ORIGIN
	add_child(_arena)
	if dungeon.tier > 1:
		for light_name in ["WestGlow", "EastGlow"]:
			var brazier_glow := _arena.get_node(light_name) as OmniLight3D
			brazier_glow.light_color = Color(0.57, 0.43, 1.0)
	_arena_nav_map = _arena.get_node("NavigationManager3D").get_navigation_map()
	if not _pack_bottles(prep.get_potion_slots()):
		DungeonManager.open_run_food(dungeon_id, false)
		_cleanup_arena()
		_run_id = ""
		return false
	_food_attack_multiplier = 1.0
	_meal_effects.clear()
	_auto_retreat = bool(prep.get_metadata().get("auto_retreat", false))
	_retreating = false
	if spawn_party(member_ids) > 0:
		spawn_enemies_for_dungeon(dungeon_id)
	if _party_actors.is_empty():
		_return_bottles()
		# 파티가 전혀 spawn되지 않으면(전원 dead 등) 실패로 간주하고 rollback.
		_cleanup_arena()
		_run_id = ""
		DungeonManager.open_run_food(dungeon_id, false)
		return false
	# TASK-027-4: 파티를 encounter rally로 진군시켜 기존 auto combat으로 교전시킨다.
	_activate_encounter_advance()
	_dungeon_id = dungeon_id
	_active = true
	_resolved_outcome = Outcome.NONE
	# V4-002: IDLE→DEPLOYMENT→(alive enemy 존재 시)COMBAT. 해소 후 대상이 남아
	# evaluate_outcome()으로 결정되는 순간(RESOLVED)이 정확히 1회 오도록 한다.
	_set_phase(RunPhase.DEPLOYMENT)
	if get_alive_enemy_count() > 0:
		var food := DungeonManager.open_run_food(dungeon_id, true)
		_meal_effects = Meals.effects(food)
		if _meal_effects.is_empty():
			_food_attack_multiplier += DungeonManager.food_attack_bonus(VillageResources.get_food_efficiency(food))
		for actor in _party_actors.values():
			actor.expedition_attack_multiplier = _food_attack_multiplier
			actor.meal_effects = _meal_effects.duplicate()
		_apply_battle_start_potions()
		_set_phase(RunPhase.COMBAT)
	else:
		DungeonManager.open_run_food(dungeon_id, false)
	encounter_started.emit(dungeon_id)
	# 적이 하나도 spawn되지 않은 run도 판정 경로를 거치게 한다(미해소 방치 방지).
	_queue_outcome_check()
	return true


## encounter를 종료한다. 살아 있는 Party actor의 persistent identity를 roster
## data로 복귀하고(roster는 이미 data를 보유), Runtime Actor를 포함한 dungeon
## arena 전체를 queue_free로 정리한다. queue_free 직접 사용이므로 DeathRecord를
## 만들지 않는다. 반복 호출은 멱등이며, 그동안 정리된 actor 수를 반환한다.
func end_run() -> int:
	if not _active:
		return 0
	# V4-002: non-IDLE run 종료 시 RESOLVED로 전이해 "해소 종료" 상태가 cleanup 전에
	# 관찰되도록 한다(이미 RESOLVED면 중복 emit하지 않는다).
	if _phase != RunPhase.RESOLVED:
		_set_phase(RunPhase.RESOLVED)
	var removed := 0
	for member_id in _party_actors.keys():
		var actor: Variant = _party_actors[member_id]
		if actor != null and is_instance_valid(actor):
			if actor.get("alive") != false:
				_returned_alive_ids.append(member_id)
			removed += 1
	_party_actors.clear()
	removed += _enemy_actors.size()
	_enemy_actors.clear()
	_return_bottles()
	_arena_nav_map = RID()
	_retreating = false
	_active = false
	_dungeon_id = ""
	_last_run_id = _run_id
	_run_id = ""
	_cleanup_arena()
	encounter_ended.emit("")
	if GameTime.get_phase() == GameTime.Phase.NIGHT:
		var roster := get_tree().get_first_node_in_group("mercenary_roster_3d")
		if roster != null:
			roster.spawn_night_actors()
	# V4-002: cleanup 후 IDLE로 복귀(다음 run 재진입 허용).
	_set_phase(RunPhase.IDLE)
	return removed


## --- V4-003: exact dungeon combat outcome ---

## 현재 run의 정확한 전투 결과를 실측해 문자열로 반환한다. 해소가 발생하면 run당
## 정확히 1회 DungeonManager/WaveManager에 결과를 반영하고 end_run 정리를 수행한다.
## 반환: "VICTORY" | "DEFEAT" | ""(미해소/미판정). 조건 우선순위:
##  1) enemies 전멸(or 없음) && party alive >= 1 → "VICTORY"
##  2) party 전멸                              → "DEFEAT"
##  3) 양쪽 생존(대치 중)                      → ""
## DEPLOYMENT/COMBAT에서만 판정/해소하며, run당 정확히 1회만 해소한다(2차 호출 "").
func evaluate_outcome() -> String:
	if not _active:
		return ""
	if _phase != RunPhase.DEPLOYMENT and _phase != RunPhase.COMBAT:
		return ""
	if _resolved_outcome != Outcome.NONE:
		return ""
	var enemies_alive := get_alive_enemy_count()
	var party_alive := get_alive_party_count()
	if enemies_alive == 0 and party_alive > 0:
		_resolve_run(Outcome.VICTORY)
		return "VICTORY"
	if party_alive == 0:
		_resolve_run(Outcome.DEFEAT)
		return "DEFEAT"
	return ""


## 해소 순서(고정): dungeon 상태 반영(complete/fail_run) → WaveManager 결과 보고 →
## (VICTORY만) 원정 보상 결정·정산 요청 → last_outcome 갱신 → run_outcome emit(end_run cleanup 전) → RESOLVED 전이 → end_run.
## run당 정확히 1회(_resolved_outcome 가드)만 실행된다.
func _resolve_run(outcome: int) -> void:
	_resolved_outcome = outcome
	var dungeon_id := _dungeon_id
	match outcome:
		Outcome.VICTORY:
			DungeonManager.complete_run(dungeon_id)
			WaveManager.report_dungeon_result(WaveManager.DUNGEON_CLEARED, dungeon_id, DungeonManager.get_threat_reward(dungeon_id), 0)
			# V4-004: 보상은 원정별 run_id로 1회 결정·정산 요청한다(위협도 키와 별개).
			DungeonManager.register_run_victory(_run_id, dungeon_id)
			# 2026-11-18 룬: 던전을 깨면 기본 룬 하나를 얻는다(보상 표와 별개, 마을 보관함으로).
			var rune: String = Runes3D.BASE[absi(hash(_run_id)) % Runes3D.BASE.size()]
			VillageResources.apply_transaction({}, {Runes3D.res_key(rune): 1}, "dungeon_rune:" + _run_id)
		Outcome.DEFEAT:
			DungeonManager.fail_run(dungeon_id)
			WaveManager.report_dungeon_result(WaveManager.DUNGEON_FAILED, dungeon_id)
		Outcome.RETREAT:
			DungeonManager.fail_run(dungeon_id)
			WaveManager.report_dungeon_result(WaveManager.DUNGEON_RETREAT, dungeon_id)
		_:
			# 방어적: 알 수 없는 outcome은 해소하지 않는다.
			_resolved_outcome = Outcome.NONE
			return
	_last_outcome = outcome
	run_outcome.emit(_last_outcome, dungeon_id)
	_set_phase(RunPhase.RESOLVED)
	end_run()


## 전투 사망(died) 직후 결과 판정을 이번 프레임 끝으로 예약한다. 같은 프레임의 다른
## 피해·사망이 모두 반영된 상태에서 evaluate_outcome()을 1회 실행하며, 해소 가드로
## 이미 해소된 run에는 영향이 없다. 실제 게임에서 결과를 확정하는 production 경로다.
func _queue_outcome_check() -> void:
	if _outcome_check_queued:
		return
	_outcome_check_queued = true
	_run_queued_outcome_check.call_deferred()


func _run_queued_outcome_check() -> void:
	_outcome_check_queued = false
	evaluate_outcome()


## phase 전이 helper: 불필요한 중복 emit을 방지한다(변경 시에만 phase_changed emit).
func _set_phase(to: int) -> void:
	if _phase == to:
		return
	var from := _phase
	_phase = to
	phase_changed.emit(from, to)


## --- spawn ---

## V3-010: Spawn a boss enemy for the dungeon.
func spawn_boss_for_dungeon(dungeon_id: String) -> int:
	if _arena == null or not is_instance_valid(_arena):
		return 0
	var dungeon := DungeonManager.get_dungeon(dungeon_id)
	if dungeon == null:
		return 0
	var scene: PackedScene = load(ENEMY_SCENE)
	if scene == null:
		return 0
	
	# For now, just spawn a single boss - future expansion can add multiple bosses or more complex logic
	var enemy := scene.instantiate() as EnemyActor3D
	if enemy == null:
		return 0
		
	# Boss type naming convention - use "Boss" prefix to identify boss enemies
	enemy.setup("boss_%s" % _run_id_or(dungeon_id), "Boss", "north")
	enemy.position = ENEMY_START + _spawn_offset(0) # Spawn at the first offset position
	_arena.add_child(enemy)
	_use_arena_navigation(enemy)
	enemy.died.connect(_on_enemy_died)
	_enemy_actors.append(enemy)
	
	return 1


## V3-010: Check if a boss spawn is needed for this dungeon.
func needs_boss_spawn(dungeon_id: String) -> bool:
	var dungeon := DungeonManager.get_dungeon(dungeon_id)
	if dungeon == null:
		return false
	# For now, assume all dungeon encounters with boss_ prefix need boss spawns
	for encounter_id in dungeon.get_encounter_ids():
		if encounter_id.begins_with("boss_"):
			return true
	return false


## party member id 목록을 persistent Mercenary identity로 spawn한다. 이미 진행 중인
## encounter에 동일 identity actor가 있으면 중복 spawn하지 않는다. 실제로 spawn된
## actor 수를 반환한다.
func spawn_party(member_ids: Array) -> int:
	if _arena == null or not is_instance_valid(_arena):
		return 0
	var roster: Node = get_node_or_null("/root/MercenaryRoster")
	var village_roster: Node = get_tree().get_first_node_in_group("mercenary_roster_3d")
	var scene: PackedScene = load(MERCENARY_SCENE)
	if scene == null:
		return 0
	var spawned := 0
	for i in member_ids.size():
		var member_id: String = str(member_ids[i])
		if _party_actors.has(member_id):
			# 동일 identity 중복 spawn 차단(Overworld/Dungeon 동시 이중 생성 방지).
			continue
		var mercenary: MercenaryData = null
		if roster != null:
			mercenary = roster.get_mercenary(member_id)
		if mercenary == null:
			continue
		if not mercenary.alive:
			# dead member는 spawn하지 않는다.
			continue
		var actor := scene.instantiate() as MercenaryActor3D
		if actor == null:
			continue
		# 밤에 출발하면 마을 방어 Actor가 남아 같은 용병이 두 곳에 존재하므로 정리한다.
		if village_roster != null and village_roster.has_method("despawn_actor"):
			village_roster.despawn_actor(member_id)
		actor.merc_data = mercenary
		actor.position = PARTY_START + _spawn_offset(i)
		if mercenary.is_ranged():
			actor.position.z += 3.0
		actor.defense_point = _arena_point(actor.position)
		actor.expedition_potion_use = _use_packed_potion
		actor.expedition_bottles = _packed_potions
		_arena.add_child(actor)
		_use_arena_navigation(actor)
		# 전투로 사망한 Actor는 추적에서 즉시 제거해 freed reference가 cleanup에
		# 남지 않게 한다(died signal 동기 처리).
		actor.died.connect(_on_party_actor_died.bind(member_id))
		_party_actors[member_id] = actor
		spawned += 1
	return spawned


## dungeon 정의의 encounter_ids를 합쳐 EnemyActor3D를 spawn한다. 실제로 spawn된
## enemy 수를 반환한다. Enemy는 encounter 지점에 HOLD로 서 있고, 진행 중인 Party가
## 공격 range 안으로 오면 기존 자동전투 AI로 교전한다(이동 경로는 TASK-027-4).
func spawn_enemies_for_dungeon(dungeon_id: String) -> int:
	if _arena == null or not is_instance_valid(_arena):
		return 0
	var dungeon := DungeonManager.get_dungeon(dungeon_id)
	if dungeon == null:
		return 0
	var scene: PackedScene = load(ENEMY_SCENE)
	if scene == null:
		return 0
	var idx := 0
	for enemy_desc in _collect_enemies(dungeon.get_encounter_ids()):
		var etype := str(enemy_desc.get("type", "Enemy"))
		var enemy_id := str(enemy_desc.get("id", enemy_desc.get("look", etype)))
		for i in int(enemy_desc.get("count", 0)):
			var enemy := scene.instantiate() as EnemyActor3D
			if enemy == null:
				break
			# DeathLedger는 source_uid로 중복 사망을 막으므로, 반복 원정의 적도 서로 다른
			# 죽음으로 기록되도록 원정 ID를 포함한 고유 id를 쓴다.
			enemy.setup("%s/enc_%s_%d" % [_run_id_or(dungeon_id), enemy_id, idx], etype, "north")
			enemy.position = ENEMY_START + _spawn_offset(idx)
			enemy.sprite_look = str(enemy_desc.get("look", ""))
			enemy.max_hp = int(enemy_desc.get("hp", enemy.max_hp))
			enemy.attack_damage = int(enemy_desc.get("damage", enemy.attack_damage))
			enemy.attack_interval = float(enemy_desc.get("interval", enemy.attack_interval))
			enemy.move_speed *= 0.55
			enemy.siege_enabled = false
			_arena.add_child(enemy)
			_use_arena_navigation(enemy)
			enemy.set_route([], _arena_point(PARTY_START + _spawn_offset(idx)))
			enemy.died.connect(_on_enemy_died)
			_enemy_actors.append(enemy)
			idx += 1
	return idx


func _use_arena_navigation(actor: Node) -> void:
	var agent := actor.get_node("NavigationAgent3D") as NavigationAgent3D
	if _arena_nav_map.is_valid():
		agent.set_navigation_map(_arena_nav_map)


## 2026-11-17 버프 물약: 챙겨 간 버프 물약을 전투 시작 때 파티원에게 한 병씩 먹인다(같은 종류는 아직 안 마신 사람부터).
func _pack_bottles(bottles: Array) -> bool:
	if not _packed_potions.is_empty():
		return false
	var need := {}
	for pid in bottles:
		var key := PotionCraftService.STOCK_PREFIX + str(pid)
		need[key] = int(need.get(key, 0)) + 1
	var regular := PotionCraftService.packed_regular(VillageResources, need)
	if not need.is_empty() and not VillageResources.apply_transaction(need, {}).ok:
		return false
	_packed_regular = regular
	_packed_potions.assign(bottles)
	return true


func _apply_battle_start_potions() -> void:
	var drank := {}
	var keep: Array = []
	for potion_id in _packed_potions:
		var data := PotionData.get_definition(str(potion_id))
		if data == null or data.trigger_type != PotionData.TriggerType.BATTLE_START:
			keep.append(potion_id)
			continue
		var target: MercenaryActor3D = null
		for member_id in _party_actors:
			var actor: MercenaryActor3D = _party_actors[member_id]
			if is_instance_valid(actor) and actor.alive and not drank.has(member_id):
				target = actor
				drank[member_id] = true
				break
		if target == null:
			keep.append(potion_id)
			continue
		target.apply_potion_buff(data.effect_type, data.effect_amount)
		target._potion_consumed = true
	_packed_potions.assign(keep)


func _return_bottles() -> void:
	if _packed_potions.is_empty():
		return
	var credit := {}
	PotionCraftService.add_returns(credit, _packed_potions, _packed_regular)
	if VillageResources.apply_transaction({}, credit).ok:
		_packed_potions.clear()
		_packed_regular.clear()


func _use_packed_potion(current_hp: int, max_hp: int) -> Dictionary:
	if current_hp <= 0 or current_hp * 10 > max_hp * 3:
		return {}
	for i in _packed_potions.size():
		var data := PotionData.get_definition(str(_packed_potions[i]))
		if data != null and data.effect_type == PotionData.EffectType.HEAL:
			_packed_potions.remove_at(i)
			return {"ok": true, "new_hp": mini(max_hp, current_hp + data.effect_amount)}
	return {}


func _collect_enemies(encounter_ids: Array) -> Array:
	var out: Array = []
	for encounter_id in encounter_ids:
		var conf: Dictionary = ENCOUNTERS.get(str(encounter_id), {})
		for entry in conf.get("enemies", []):
			out.append(entry)
	return out


## --- TASK-027-4: encounter auto combat + tactical commands ---

## encounter 진군 지점(rally)을 반환한다. 파티 auto combat 앵커이자 REGROUP 복귀 지점.
func get_encounter_rally() -> Vector3:
	return _arena_point(ENCOUNTER_RALLY)


## dungeon 파티 후퇴 시 모이는 안전 지점(rally). dungeon 진입 행(PARTY_START)을
## Overworld Village/safe rally와 분리해 사용한다(내부 안전 지점, Overworld 충돌 없음).
func get_retreat_safe_rally() -> Vector3:
	return _arena_point(Vector3(0, 0, 24))


## arena 중심의 world 좌표(카메라 등 외부 연결용).
func get_arena_center() -> Vector3:
	return ARENA_ORIGIN


## arena local 좌표 -> world 좌표.
func _arena_point(local_point: Vector3) -> Vector3:
	return ARENA_ORIGIN + local_point


## begin_run 성공 시 파티를 encounter 진군 상태로 전환한다(TASK-027-4).
## 기존 Mercenary auto combat(획득/추격/공격/death 처리)만으로 교전시키기 위해
## 각 party actor의 defense_point(내부 앵커)를 encounter rally로 옮겨 인접 enemy를
## 획득하게 한다. 새 전투 런타임/Defense Zone은 만들지 않는다. Player는 직접
## target이 되지 않는다(기존 enemies_3d/mercenaries_3d 획득 규칙 유지).
func _activate_encounter_advance() -> void:
	for actor: Variant in _party_actors.values():
		if actor == null or not is_instance_valid(actor):
			continue
		if actor.get("alive") == false:
			continue
		actor.defense_point = get_encounter_rally()


## dungeon 파티에 전술 명령을 적용한다(TASK-027-4). 기존 TacticalCommandUI.Command를
## 재사용하고 dungeon에서 의미 있는 명령(REGROUP/RETREAT/FOCUS_TARGET)만 처리한다.
## 대상은 dungeon 파티 actor(mercenaries_3d group)뿐이므로 Overworld roster3D/
## TacticalCommandUI 상태와 충돌하지 않는다. 활성 run 중이 아니면 no-op.
func apply_tactical_command(command: int, _arg: Variant = null) -> void:
	if not _active or _retreating:
		return
	match command:
		TacticalCommandUI.Command.REGROUP:
			for a in _alive_party_actors():
				(a as MercenaryActor3D).regroup()
		TacticalCommandUI.Command.RETREAT:
			_retreating = true
			var safe := get_retreat_safe_rally()
			for a in _alive_party_actors():
				(a as MercenaryActor3D).retreat(safe)
		TacticalCommandUI.Command.FOCUS_TARGET:
			_toggle_focus_target()


## dungeon 파티의 FOCUS_TARGET 토글. 유효한 살아 있는 enemy가 없으면(freed/death)
## 즉시 clear한다(영구 stale focus 금지). 이미 특정 enemy에 focus 중이면 해제하고,
## 아니면 가장 가까운 살아 있는 enemy에 일괄 focus를 지정한다.
func _toggle_focus_target() -> void:
	var target := _nearest_alive_enemy()
	if target == null:
		for a in _alive_party_actors():
			(a as MercenaryActor3D).clear_focus_target()
		return
	if _any_party_focusing():
		for a in _alive_party_actors():
			(a as MercenaryActor3D).clear_focus_target()
		return
	for a in _alive_party_actors():
		(a as MercenaryActor3D).set_focus_target(target)


## 살아 있는 dungeon 파티 중 하나라도 focus target(enemy)을 보유 중인지.
func _any_party_focusing() -> bool:
	for a in _alive_party_actors():
		if (a as MercenaryActor3D).get_focus_target() != null:
			return true
	return false


## 살아 있는 dungeon 파티 actor 목록 공개 버전(검증용). freed/사망 제외.
func get_alive_party_actor_nodes() -> Array:
	return _alive_party_actors()


## 살아 있는 dungeon 파티 actor 목록(MercenaryActor3D만, freed/사망 제외).
func _alive_party_actors() -> Array:
	var out: Array = []
	for actor: Variant in _party_actors.values():
		if actor == null or not is_instance_valid(actor):
			continue
		if actor.get("alive") == false:
			continue
		if actor is MercenaryActor3D:
			out.append(actor)
	return out


## 살아 있는 enemy 중 가장 가까운 것(없으면 null). freed/사망은 제외한다.
func _nearest_alive_enemy() -> Node:
	var best: Node = null
	var best_dist := INF
	for e in _enemy_actors:
		if e == null or not is_instance_valid(e):
			continue
		if e.get("alive") == false:
			continue
		var d := WorldCoords3D.distance_xz(e.global_position, get_encounter_rally())
		if d < best_dist:
			best_dist = d
			best = e
	return best


## --- cleanup helpers ---

## dungeon arena 전체를 queue_free로 정리한다(단일 unload). actor는 arena의 자식이라
## 함께 해제되고, DeathRecord는 만들지 않는다. 파티 spawn rollback/end_run 양쪽에서 사용.
func _cleanup_arena() -> void:
	for member_id in _party_actors.keys():
		var actor: Variant = _party_actors[member_id]
		if actor != null and is_instance_valid(actor):
			actor.queue_free()
	_party_actors.clear()
	for e in _enemy_actors:
		if e != null and is_instance_valid(e):
			e.queue_free()
	_enemy_actors.clear()
	if _arena != null and is_instance_valid(_arena):
		_arena.queue_free()
	_arena = null


## --- query (테스트/검증 / 후속 태스크용) ---

## 현재 encounter 중인 party actor 수.
func get_party_count() -> int:
	return _party_actors.size()


## 현재 encounter 중인 enemy actor 수.
func get_enemy_count() -> int:
	var n := 0
	for e in _enemy_actors:
		if is_instance_valid(e):
			n += 1
	return n


## alive 상태의 party actor 수.
func get_alive_party_count() -> int:
	var n := 0
	for actor: Variant in _party_actors.values():
		if actor != null and is_instance_valid(actor) and actor.get("alive") != false:
			n += 1
	return n


## alive 상태의 enemy actor 수.
func get_alive_enemy_count() -> int:
	var n := 0
	for e in _enemy_actors:
		if is_instance_valid(e) and e.get("alive") != false:
			n += 1
	return n


## 특정 identity의 party actor를 반환한다. 없거나 freed면 null.
func get_party_actor(member_id: String) -> Node:
	var actor: Variant = _party_actors.get(member_id)
	if actor != null and is_instance_valid(actor):
		return actor
	return null


## 이 encounter에서 살아서 roster 복귀된 party identity 목록(검증용). begin_run마다
## 비워지므로 가장 최근 run의 생존 복귀자만 담는다. 복사본을 반환한다.
func get_returned_alive_ids() -> Array:
	return _returned_alive_ids.duplicate()


## 진행 중 원정의 고유 ID(없으면 "").
func get_run_id() -> String:
	return _run_id


## 마지막으로 종료된 원정의 고유 ID(없으면 "").
func get_last_run_id() -> String:
	return _last_run_id


func _run_id_or(fallback: String) -> String:
	return _run_id if not _run_id.is_empty() else fallback


func _spawn_offset(i: int) -> Vector3:
	var col := i % 3 - 1
	var row := i / 3
	return Vector3(col * SPAWN_SPACING, 0.0, row * SPAWN_SPACING)


## 전투로 사망한 party actor를 추적에서 즉시 제거한다(died signal 동기 처리).
func _on_party_actor_died(_actor: Node, member_id: String) -> void:
	_party_actors.erase(member_id)
	_queue_outcome_check()


## 전투로 사망한 enemy actor를 추적에서 즉시 제거한다(died signal 동기 처리).
func _on_enemy_died(enemy: Node) -> void:
	_enemy_actors.erase(enemy)
	_queue_outcome_check()

