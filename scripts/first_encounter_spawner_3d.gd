extends Node
class_name FirstEncounterSpawner3D

## TASK-3D-CMB-001-2 Tactical Command World3D Wiring - 첫 NIGHT 조우 Spawner 3D.
## 기존 first_encounter_spawner.gd(Node autoload)의 spawn/despawn 계약을 3D Runtime용으로
## 이전한 신규 파일이다. 기존 2D first_encounter_spawner.gd는 LOCK 12에 따라 무수정으로
## 유지되며 이 파일이 대신하는 것은 3D World의 EnemyActor3D spawn뿐이다.
##
## - NIGHT 시작 시 한 방향(SpawnCandidate)에서 configurable 수량의 일반 근접
##   EnemyActor3D를 world XZ 좌표에 spawn하고, DAY 복귀 시 전부 despawn한다.
## - SpawnCandidate/Approach Route/Main Road/village core는 전부 WorldMap logical
##   상수(읽기 전용 참조)를 WorldCoords3D.to_world_xz / polyline_to_world로 XZ 해석한다.
##   MapLayout/Keep이 3D 월드에 wiring되어 있으면 그것을 우선한다(INT 대비).
## - 같은 NIGHT에 중복 spawn/반복 NIGHT duplicate 없음(2D 계약 동일).
## - 사망한 Enemy는 died signal로 추적에서 즉시 제거해 freed reference가
##   반복 NIGHT cycle에 남지 않는다.

const ENEMY_SCENE := "res://scenes/enemy_3d.tscn"

const DEFAULT_DIRECTION := "west"
const DEFAULT_COUNT := 3

const DIRECTIONS := ["north", "west"]

## 마을 안쪽(중심 방향) 단위 벡터. 기존 2D DIRECTION_AXIS(logical Vector2)와 동일한
## 해석을 WorldCoords3D 관계(x, y) -> (x, z)로 옮긴 표다(spawn 지점보다 안쪽
## waypoint 선별에 사용).
const DIRECTION_AXIS_XZ := {
	"north": Vector3(0.0, 0.0, 1.0),
	"south": Vector3(0.0, 0.0, -1.0),
	"east": Vector3(-1.0, 0.0, 0.0),
	"west": Vector3(1.0, 0.0, 0.0),
}

const TOWN_GATE_SCRIPT := preload("res://scripts/town_gate_3d.gd")

var direction := DEFAULT_DIRECTION
var count := DEFAULT_COUNT

var _night_active := false
var _enemies: Array[Node] = []

signal encounter_changed(direction: String, count: int)


func _ready() -> void:
	GameTime.phase_changed.connect(_on_phase_changed)


## NIGHT 시작 시 spawn, DAY 복귀 시 despawn.
## TASK-024-2: WaveManager가 이번 NIGHT을 wave night로 결정했을 때만 spawn한다.
## WaveManager가 없거나(독립 테스트 등) wave night이 아니면 spawn하지 않는다.
func _on_phase_changed(phase: int, _day_number: int) -> void:
	if phase == GameTime.Phase.NIGHT:
		if _is_wave_night():
			if spawn_encounter() > 0:
				_close_town_gates()
	else:
		despawn_encounter()
		_reopen_town_gates()


## 습격 밤에는 열린 마을 성문을 닫아 적이 성문부터 부수고 들어오게 한다.
## 플레이어는 지휘로 다시 열 수 있다. 낮이 오면 이 스크립트가 닫은 성문만 다시 연다.
var _closed_gates: Array[Node] = []

func _close_town_gates() -> void:
	for gate in get_tree().get_nodes_in_group("gates_3d"):
		if gate.get_script() != TOWN_GATE_SCRIPT or not gate.is_open():
			continue
		gate.set_open(false)
		_closed_gates.append(gate)


func _reopen_town_gates() -> void:
	for gate in _closed_gates:
		if is_instance_valid(gate) and gate.is_closed():
			gate.set_open(true)
	_closed_gates.clear()


## TASK-024-2: WaveManager.is_wave_night() 조회. WaveManager가 없으면 기존처럼 매 NIGHT
## spawn하도록 true로 유지한다(레거시/독립 테스트 호환).
func _is_wave_night() -> bool:
	var wave_mgr := get_tree().root.get_node_or_null("WaveManager")
	if wave_mgr == null or not wave_mgr.has_method("is_wave_night"):
		return true
	return wave_mgr.is_wave_night()


func set_direction(value: String) -> void:
	if value in DIRECTIONS and value != direction:
		direction = value
		encounter_changed.emit(direction, count)


func get_direction() -> String:
	return direction


func set_count(value: int) -> void:
	var v := maxi(1, value)
	if v != count:
		count = v
		encounter_changed.emit(direction, count)


func get_count() -> int:
	return count


## NIGHT spawn. 이미 이번 NIGHT에 spawn했으면(또는 DAY면) 아무것도 하지 않아
## DAY 오작동 spawn / 반복 NIGHT duplicate를 방지한다(2D 계약 동일).
func spawn_encounter() -> int:
	if GameTime.get_phase() != GameTime.Phase.NIGHT:
		return 0
	if _night_active:
		return 0
	var world := get_tree().get_first_node_in_group("world3d")
	if world == null or not is_instance_valid(world):
		return 0
	var defense_core := world.get_node_or_null("Keep")
	if defense_core != null and defense_core.has_method("is_defense_target") and not defense_core.is_defense_target():
		return 0
	var scene: PackedScene = load(ENEMY_SCENE)
	if scene == null:
		return 0
	var core := get_village_core(world)
	var wave_mgr := get_tree().root.get_node_or_null("WaveManager")
	var wave: int = wave_mgr.get_wave_index() if wave_mgr != null else 1
	var plan := wave_plan(maxi(1, wave))
	_role_wave = maxi(1, wave)
	var by_dir := {}
	for entry in plan:
		if not by_dir.has(entry.dir):
			by_dir[entry.dir] = []
		by_dir[entry.dir].append(entry.tier)
	var spawned := 0
	var ghost_count := 0
	for dir in by_dir:
		var spawn_world_point := get_spawn_world_point(dir, world)
		var waypoints := build_route_waypoints(dir, spawn_world_point, world)
		var tiers: Array = by_dir[dir]
		# TASK-025-2: 망령은 주 방향(서쪽) 예산을 쓴다. Threat/Wave 판정이 NIGHT 유일한 결정자다.
		if dir == direction:
			var mix := get_tree().get_first_node_in_group("ghost_spawn_mix")
			if mix != null and mix.has_method("spawn_ghost_mix"):
				ghost_count = mix.spawn_ghost_mix(world, spawn_world_point, waypoints, core, dir)
			for k in mini(ghost_count, tiers.size()):
				tiers.pop_back()
		var dir_enemies: Array = []
		for i in tiers.size():
			var enemy := _make_enemy(scene, String(tiers[i]), dir, i)
			if enemy == null:
				continue
			enemy.position = spawn_world_point + _spawn_offset(i)
			world.add_child(enemy)
			enemy.set_route(waypoints, core)
			if defense_core is Node3D and defense_core.has_method("is_defense_target"):
				enemy.set_core_target(defense_core)
			# 전투로 사망한 Enemy를 _enemies에서 즉시 제거해 이전 Enemy reference 누수가
			# 반복 NIGHT cycle에 남지 않게 한다(2D 계약 동일).
			enemy.died.connect(_on_enemy_died)
			_enemies.append(enemy)
			dir_enemies.append(enemy)
			spawned += 1
		_form_pack(dir_enemies)
	_night_active = true
	return spawned + ghost_count


## 집단 전술(MonsterPack3D): 이 방향에 지휘관(정예 트롤)이 있으면 같은 방향 몬스터를 무리로 묶는다.
## 보스는 무리에 넣지 않는다(따로 움직인다). 지휘관이 둘 이상이면 몬스터를 번갈아 나눠 맡는다.
## 지휘관 하나당 MAX_MEMBERS까지만 묶고 나머지는 각자 움직인다.
func _form_pack(dir_enemies: Array) -> Array:
	if not roles_enabled:
		return []
	var leaders := dir_enemies.filter(func(e): return e.role == MonsterRoles3D.Role.COMMANDER)
	if leaders.is_empty():
		return []
	var followers := dir_enemies.filter(func(e): return e.role != MonsterRoles3D.Role.COMMANDER and e.role != MonsterRoles3D.Role.BOSS)
	var packs: Array = []
	for k in leaders.size():
		var share: Array = []
		for i in followers.size():
			if i % leaders.size() == k and share.size() < MonsterPack3D.MAX_MEMBERS:
				share.append(followers[i])
		packs.append(MonsterPack3D.form(leaders[k], share))
	return packs


## DAY 복귀 시 spawn한 Enemy를 전부 despawn한다. queue_free 직접 호출이므로
## DeathRecord를 만들지 않는다. 반복 호출은 멱등.
func despawn_encounter() -> int:
	var removed := 0
	for e in _enemies:
		if is_instance_valid(e):
			e.queue_free()
			removed += 1
	_enemies.clear()
	_night_active = false
	return removed


## 전투로 사망한 Enemy를 _enemies 추적에서 제거한다(died signal 동기 호출).
func _on_enemy_died(enemy: Node) -> void:
	_enemies.erase(enemy)


## 현재 spawn된 살아 있는 Enemy 수.
func get_enemy_count() -> int:
	var n := 0
	for e in _enemies:
		var enemy := e as EnemyActor3D
		if enemy != null and is_instance_valid(enemy) and enemy.alive:
			n += 1
	return n


func get_enemies() -> Array[Node]:
	var out: Array[Node] = []
	for e in _enemies:
		if is_instance_valid(e):
			out.append(e)
	return out


func is_night_active() -> bool:
	return _night_active


## SpawnCandidate의 world XZ 좌표. 3D 월드에 MapLayout이 있으면 그 조회 결과를,
## 없으면 WorldMap.SPAWN_CANDIDATES 상수를 XZ 해석해 반환한다(읽기 전용 참조).
func get_spawn_world_point(dir: String, world: Node) -> Vector3:
	var layout := world.get_node_or_null("MapLayout")
	if layout != null and layout.has_method("get_spawn_candidate"):
		return WorldCoords3D.to_world_xz(layout.get_spawn_candidate(dir))
	return WorldCoords3D.to_world_xz(
		WorldMap.SPAWN_CANDIDATES.get(dir, WorldMap.SETTLEMENT_CENTER))


## Main Road waypoint(world XZ) 중 spawn 지점보다 마을 쪽에 있는 지점만 선택해
## road 접근 경로를 만든다. Spawn 지점보다 바깥(맵 가장자리 방향) 지점은 제외한다.
## logical 폴리라인은 WorldCoords3D.polyline_to_world 단일 소스로 변환한다.
func build_route_waypoints(dir: String, start: Vector3, world: Node) -> Array[Vector3]:
	var waypoints: Array[Vector3] = []
	var road_points := get_main_road_points(dir, world)
	if road_points.is_empty():
		return waypoints
	road_points.reverse()
	var axis: Vector3 = DIRECTION_AXIS_XZ.get(dir, Vector3.ZERO)
	for v in road_points:
		if (v - start).dot(axis) > 0.0:
			waypoints.append(v)
	return waypoints


## Main Road 폴리라인의 world XZ 변환값. 3D 월드에 MapLayout이 있으면 그 조회 결과를,
## 없으면 WorldMap.MAIN_ROADS 상수를 polyline_to_world로 변환한다.
func get_main_road_points(dir: String, world: Node) -> PackedVector3Array:
	var layout := world.get_node_or_null("MapLayout")
	if layout != null and layout.has_method("get_main_road"):
		return WorldCoords3D.polyline_to_world(layout.get_main_road(dir))
	if WorldMap.MAIN_ROADS.has(dir):
		return WorldCoords3D.polyline_to_world(WorldMap.MAIN_ROADS[dir])
	return PackedVector3Array()


## village core(거점/정착지 중심) 목표 world XZ 좌표. Keep이 있으면 그 위치,
## 없으면 clearing 중심(SETTLEMENT_CENTER의 XZ)이다(2D fallback 순서 동일).
func get_village_core(world: Node) -> Vector3:
	var keep := world.get_node_or_null("Keep") as Node3D
	if keep != null:
		return WorldCoords3D.flatten(keep.global_position)
	var layout := world.get_node_or_null("MapLayout")
	if layout != null and layout.has_method("get_clearing_rect"):
		return WorldCoords3D.to_world_xz(layout.get_clearing_rect().get_center())
	return WorldCoords3D.to_world_xz(WorldMap.SETTLEMENT_CENTER)


## 같은 지점에 겹쳐 spawn되지 않도록 결정적 소량 offset. 기존 16px grid 간격을
## GRID_CELL_UNITS(=2 unit)로 환산해 적용한다(XZ 평면, Y 고정).
func _spawn_offset(i: int) -> Vector3:
	# 20마리 이상이 한 줄로 길게 늘어서지 않게 5열로 모은다(가운데 정렬).
	var col := i % 5 - 2
	var row := i / 5
	return Vector3(
		col * WorldCoords3D.GRID_CELL_UNITS, 0.0, row * WorldCoords3D.GRID_CELL_UNITS)


## ── 웨이브 규모와 적 등급 (2026-11-05 밸런스) ────────────────────────
## 실제 게임(테스트 SceneTree 스크립트가 아닌 실행)에서는 웨이브마다 커진다. 테스트는 count(기본 3) 고정.
var wave_scaling := true
## 몬스터 역할 AI(MonsterRoles3D). 외형마다 역할을 주고, 역할은 웨이브가 지나며 하나씩 풀린다.
var roles_enabled := true
var _role_wave := 1
## 밸런스 시뮬레이션처럼 테스트 하네스에서도 웨이브 규모를 키우고 싶을 때 켠다.
var force_wave_scaling := false
const TIER_STATS := {
	# 웨이브가 20마리로 늘면서 일반 몬스터를 떼로 몰려오는 약한 적으로 바꿨다(이전 hp 60 · 공격 8).
	"common": {"hp": 20, "damage": 3, "speed": 1.0, "name": "Raider"},
	"elite": {"hp": 260, "damage": 15, "speed": 0.8, "name": "Elite"},
	"boss": {"hp": 1000, "damage": 30, "speed": 0.7, "name": "Boss"},
}


## 웨이브 규모(2026-11-06 사용자 요청 "1웨이브라도 적어도 20마리"): 1웨이브 WAVE_BASE마리,
## 웨이브마다 +WAVE_STEP(최대 WAVE_MAX). 수가 늘어난 만큼 일반 몬스터 하나하나는 약하게(TIER_STATS).
const WAVE_BASE := 20
const WAVE_STEP := 3
const WAVE_MAX := 60


## [{dir, tier}] 이번 웨이브의 적 구성. 1웨이브 20마리, 웨이브마다 +3(최대 60), 3웨이브부터 정예,
## 10웨이브마다 보스 1, 5웨이브부터 약 30%가 북쪽에서 온다.
func wave_plan(wave: int) -> Array:
	var scaling := force_wave_scaling or (wave_scaling and get_tree().get_script() == null)
	var total := mini(WAVE_MAX, WAVE_BASE + WAVE_STEP * (wave - 1)) if scaling else count
	var elites := 0 if not scaling or wave < 3 else 1 + (wave - 3) / 3
	var bosses := 1 if scaling and wave >= 10 and wave % 10 == 0 else 0
	var north := int(round(total * 0.3)) if scaling and wave >= 5 else 0
	var tiers: Array = []
	for i in bosses:
		tiers.append("boss")
	for i in mini(elites, total - bosses):
		tiers.append("elite")
	while tiers.size() < total:
		tiers.append("common")
	var plan: Array = []
	for i in tiers.size():
		plan.append({"dir": "north" if i >= tiers.size() - north else direction, "tier": tiers[i]})
	return plan


func _make_enemy(scene: PackedScene, tier: String, dir: String, i: int) -> EnemyActor3D:
	var enemy := scene.instantiate() as EnemyActor3D
	if enemy == null:
		return null
	var stats: Dictionary = TIER_STATS.get(tier, TIER_STATS["common"])
	# DeathLedger는 source_uid로 중복 사망을 막으므로 NIGHT마다 다른 id를 쓴다.
	enemy.setup("enemy_d%d_%s_%s_%d" % [GameTime.get_day_number(), dir, tier, i], String(stats.name), dir)
	enemy.max_hp = int(stats.hp)
	enemy.current_hp = enemy.max_hp
	enemy.attack_damage = int(stats.damage)
	enemy.move_speed *= float(stats.speed)
	enemy.set_meta("tier", tier)
	var pool := MonsterSprite3D.pool(tier)
	if pool.is_empty():
		pool = MonsterSprite3D.pool("common")
	if roles_enabled:
		# 아직 안 풀린 역할의 외형은 빼고 고른다(1웨이브는 돌격병·원거리뿐).
		var open := pool.filter(func(look): return MonsterRoles3D.unlocked(MonsterRoles3D.role_for(look, tier), _role_wave))
		if not open.is_empty():
			pool = open
	var look_index := GameTime.get_day_number() * 3 + i
	if not pool.is_empty():
		enemy.sprite_look = pool[look_index % pool.size()]
	else:
		enemy.model_id = ActorModel3D.AI_COMMON[look_index % ActorModel3D.AI_COMMON.size()]
	if roles_enabled:
		var role := MonsterRoles3D.role_for(enemy.sprite_look, tier)
		MonsterRoles3D.apply(enemy, role)
		enemy.display_name = "%s(%s)" % [enemy.display_name, MonsterRoles3D.name_ko(role)]
	return enemy
