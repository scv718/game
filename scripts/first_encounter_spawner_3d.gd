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
## 바깥 방벽 관문 위치(무리 행군 레인용).
const FRONTIER := preload("res://scripts/frontier_3d.gd")

var direction := DEFAULT_DIRECTION
var count := DEFAULT_COUNT

var _night_active := false
var _enemies: Array[Node] = []

signal encounter_changed(direction: String, count: int)
signal wave_outline_changed(world_width: float)
var _outline_width := 0.0


func _ready() -> void:
	add_to_group("first_encounter_spawner_3d")
	GameTime.phase_changed.connect(_on_phase_changed)


## NIGHT 시작 시 spawn, DAY 복귀 시 despawn.
## TASK-024-2: WaveManager가 이번 NIGHT을 wave night로 결정했을 때만 spawn한다.
## WaveManager가 없거나(독립 테스트 등) wave night이 아니면 spawn하지 않는다.
func _on_phase_changed(phase: int, _day_number: int) -> void:
	_sync_wave_outline()
	if phase == GameTime.Phase.NIGHT:
		if _is_wave_night():
			if spawn_encounter() > 0:
				_close_town_gates()
		_release_carried()
	else:
		carry_over_to_day()


# ── 남은 적은 아침에도 남는다(2026-11-24 사용자: "하룻밤 지나도 적이 남아 있으면 계속 있어야 한다,
## 그 상태로 밤 되면 몬스터도 쌓이는 거고") ─────────────────────────────
## 아침이 와도 맵 위의 살아 있는 적은 그대로 남아 싸운다. 아직 포탈 안에서 기다리던 고비는 다음 밤 시작에 함께 쏟아진다.
## 남은 적이 있는 동안은 성문을 다시 열지 않고, 용병·부대도 마을로 돌아가지 않는다(MercenaryRoster3D·SquadRoster3D).
## 낮에 마지막 남은 적이 죽으면 lingering_cleared를 보낸다.
signal lingering_cleared
var _carry_hold: Array = []


## 아침: 적을 지우지 않고 남긴다. 남은(맵 위) 적 수를 돌려준다.
func carry_over_to_day() -> int:
	_place_all()
	for surge in _surge_wait.keys():
		for e in _surge_wait[surge]:
			if is_instance_valid(e) and e.alive:
				_carry_hold.append(e)
	_surge_wait.clear()
	_surge_released = 0
	_night_active = false
	_enemies = _enemies.filter(func(e): return is_instance_valid(e) and e.alive)
	var left := lingering_count()
	if left > 0:
		_hud_event("적이 물러가지 않았습니다 — 남은 적 %d" % left, true)
	else:
		_reopen_town_gates()
	return left


## 맵 위에서 싸우는(포탈 안에서 기다리지 않는) 살아 있는 적 수. 이번 밤 첫 고비인데 아직 세울 차례가 안 온 적도 센다.
func lingering_count() -> int:
	var n := 0
	for e in _enemies:
		if is_instance_valid(e) and e.alive and (e.is_in_group("enemies_3d") or e.get_parent() == null and int(e.get_meta("surge", 0)) == 0):
			n += 1
	return n


## 낮인데 맵 위에 적이 남아 있는가.
func has_lingering() -> bool:
	return GameTime.get_phase() != GameTime.Phase.NIGHT and lingering_count() > 0


## ── 저장/불러오기(SaveGame3D, 낮에만 저장) ─────────────────────────────
## 맵 위에 남은 적("field")과 포탈 안에서 다음 밤을 기다리는 적("carried")의 체력·위치·남은 길·역할·능력치.
## 담지 않는 것: 경직·둔화·화상 같은 잠깐 상태, 표적, 벽 위에 올라선 상태(다시 오름), 무리 대열 자리(복원 때 다시 묶음).
func to_snapshot() -> Dictionary:
	var field: Array = []
	for e in _enemies:
		if is_instance_valid(e) and e.alive and e.is_in_group("enemies_3d"):
			field.append(_enemy_entry(e))
	var carried: Array = []
	for e in _carry_hold:
		if is_instance_valid(e) and e.alive:
			carried.append(_enemy_entry(e))
	if field.is_empty() and carried.is_empty():
		return {}
	# 습격 때문에 닫아 둔 성문(적이 다 죽으면 다시 연다). 낮에 플레이어가 연 성문은 빠진다.
	var closed: Array = []
	for gate in _closed_gates:
		if is_instance_valid(gate) and gate.is_closed():
			closed.append([gate.global_position.x, gate.global_position.z])
	return {"field": field, "carried": carried, "closed_gates": closed}


func _enemy_entry(e: EnemyActor3D) -> Dictionary:
	var p := e.ground_position()
	var entry := {
		"id": e.enemy_id, "name": e.display_name, "dir": e.direction,
		"tier": str(e.get_meta("tier", "common")), "surge": int(e.get_meta("surge", 0)), "climber": e.can_climb,
		"gate": str(e.get_meta("route_gate", "west")), "look": e.sprite_look, "model": e.model_id, "role": e.role,
		"hp": e.current_hp, "max_hp": e.max_hp, "damage": e.attack_damage, "speed": e.move_speed,
		"interval": e.attack_interval, "armor": e.armor, "siege": e.siege_multiplier, "range": e.attack_range,
		"pos": [p.x, p.y, p.z], "route": e._waypoints.map(func(w: Vector3): return [w.x, w.z]),
	}
	if e._specials != null:
		entry["specials"] = e._specials.snapshot()
	return entry


## 불러오기: 지금 추적 중인 적을 지우고 저장한 적을 다시 세운다. 맵 위 적이 있으면 성문을 닫는다
## (용병·부대 재출전은 SaveGame3D가 한다). 빈 사전(옛 저장)이면 지우기만 한다. 다시 세운 수를 돌려준다.
func from_snapshot(data: Dictionary) -> int:
	despawn_encounter()
	_closed_gates.clear()   # 성문 상태는 월드 저장이 이미 되돌렸다
	for e in _carry_hold:
		if is_instance_valid(e):
			e.queue_free()
	_carry_hold.clear()
	var world := get_tree().get_first_node_in_group("world3d")
	var scene: PackedScene = load(ENEMY_SCENE)
	if world == null or scene == null:
		return 0
	var keep := world.get_node_or_null("Keep")
	var core := get_village_core(world)
	var groups := {}
	for carried in [false, true]:
		for entry in data.get("carried" if carried else "field", []):
			var e := _restore_enemy(scene, entry)
			e.position = Vector3(float(entry.pos[0]), float(entry.pos[1]), float(entry.pos[2]))
			world.add_child(e)
			_track_wave_model(e)
			e.current_hp = clampi(int(entry.hp), 1, e.max_hp)   # _ready가 max_hp로 채우므로 넣은 뒤에
			if e._specials != null and entry.get("specials") is Dictionary:
				e._specials.restore(entry.specials)
			var route: Array[Vector3] = []
			for w in entry.get("route", []):
				route.append(Vector3(float(w[0]), 0.0, float(w[1])))
			e.set_route(route, core)
			if keep is Node3D and keep.has_method("is_defense_target"):
				e.set_core_target(keep)
			e.died.connect(_on_enemy_died)
			_enemies.append(e)
			if carried:
				_conceal(e)
				_carry_hold.append(e)
			var key := "%s:%s" % [carried, _pack_key(e)]
			if not groups.has(key):
				groups[key] = []
			groups[key].append(e)
	for key in groups:
		_form_pack(groups[key])
	if lingering_count() > 0:
		if data.has("closed_gates"):
			# 성문 열림·닫힘은 월드 저장(gate_open)이 이미 되돌렸다. 여기선 적이 다 죽으면 다시 열 성문만 기억한다.
			for gate in get_tree().get_nodes_in_group("gates_3d"):
				if gate.get_script() == TOWN_GATE_SCRIPT and gate.is_closed() and (data.closed_gates as Array).any(
						func(p): return Vector2(float(p[0]), float(p[1])).distance_to(Vector2(gate.global_position.x, gate.global_position.z)) < 1.0):
					_closed_gates.append(gate)
		else:
			_close_town_gates()
	else:
		# 이미 돌던 월드에 덮어쓸 때: 출전을 미뤄 둔 용병·부대를 정리한다.
		lingering_cleared.emit()
	return _enemies.size()


func _restore_enemy(scene: PackedScene, entry: Dictionary) -> EnemyActor3D:
	var e := scene.instantiate() as EnemyActor3D
	e.setup(str(entry.id), str(entry.name), str(entry.dir))
	e.sprite_look = str(entry.get("look", ""))
	e.model_id = str(entry.get("model", ""))
	e.can_climb = bool(entry.get("climber", false))
	e.max_hp = int(entry.max_hp)
	e.attack_damage = int(entry.damage)
	e.move_speed = float(entry.speed)
	e.attack_interval = float(entry.interval)
	e.armor = float(entry.get("armor", 1.0))
	e.siege_multiplier = float(entry.get("siege", 1.0))
	e.attack_range = float(entry.get("range", e.attack_range))
	e.role = int(entry.get("role", -1))
	if e.role >= 0:
		e.set_meta("role", e.role)
	e.set_meta("tier", str(entry.get("tier", "common")))
	e.set_meta("surge", int(entry.get("surge", 0)))
	e.set_meta("route_gate", str(entry.get("gate", "west")))
	if e.can_climb:
		e.set_meta("climber", true)
	e.records_death = false
	return e


## 밤 시작: 지난밤 포탈 안에 남은 적을 이번 밤 첫 고비로 내보낸다(습격 없는 밤이면 바로).
func _release_carried() -> void:
	var carried := _carry_hold.filter(func(e): return is_instance_valid(e) and e.alive)
	_carry_hold.clear()
	if carried.is_empty():
		return
	if not _surge_wait.has(0):
		_surge_wait[0] = []
	_surge_wait[0].append_array(carried)
	if not _night_active:
		_release_surge(0)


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
		var routes := {"west": waypoints, "small": build_route_waypoints(dir, spawn_world_point, world, "small")}
		var tiers: Array = by_dir[dir]
		# TASK-025-2: 망령은 주 방향(서쪽) 예산을 쓴다. Threat/Wave 판정이 NIGHT 유일한 결정자다.
		if dir == direction:
			var mix := get_tree().get_first_node_in_group("ghost_spawn_mix")
			if mix != null and mix.has_method("spawn_ghost_mix"):
				ghost_count = mix.spawn_ghost_mix(world, spawn_world_point, waypoints, core, dir, routes["small"])
			for k in mini(ghost_count, tiers.size()):
				tiers.pop_back()
		var dir_enemies: Array = []
		var jobs: Array[Callable] = []
		# 실제 웨이브(규모 늘리기 켜짐)에서만 고비·벽타기를 쓴다. 고정 수 테스트 웨이브는 그대로(한 번에 모두).
		var real_wave: bool = dir == direction and (force_wave_scaling or (wave_scaling and get_tree().get_script() == null))
		var surge_of: Array = surge_plan(tiers) if real_wave else []
		var climbers_left: int = climber_count(maxi(1, wave)) if real_wave else 0
		# 벽타기는 뒤 고비부터 채운다(첫 고비는 성문으로 오는 무리).
		var climb_order: Array = range(tiers.size())
		if real_wave:
			climb_order.sort_custom(func(a, b): return int(surge_of[a]) > int(surge_of[b]) or (int(surge_of[a]) == int(surge_of[b]) and a < b))
		var made := {}
		for i in tiers.size():
			made[i] = _make_enemy(scene, String(tiers[i]), dir, i)
		for i in climb_order:
			var cand: EnemyActor3D = made[i]
			if climbers_left > 0 and cand != null and String(tiers[i]) == "common" and (not roles_enabled or int(cand.role) == MonsterRoles3D.Role.CHARGER):
				make_climber(cand)
				climbers_left -= 1
		var gates := gates_for(surge_of if real_wave else tiers.map(func(_t): return 0))
		for i in tiers.size():
			var enemy: EnemyActor3D = made[i]
			if enemy == null:
				continue
			var gate_id: String = gates[i] if dir == "west" else "small"
			enemy.set_meta("route_gate", gate_id)
			var slot := mob_slot(i, tiers.size(), dir)
			var portal_pos := portal_exit_point(dir, i, tiers.size(), spawn_world_point)
			enemy.position = portal_pos if portal_pos != Vector3.INF else spawn_world_point + slot
			enemy.move_speed *= 1.0 + _mob_rng(i, 7) * MOB_SPEED_JITTER
			# 2026-11-17: 포탈 웨이브 몬스터의 죽음은 사망 기록부(망령)에 남기지 않는다(던전 몬스터만 기록).
			enemy.records_death = false
			if real_wave:
				enemy.set_meta("surge", int(surge_of[i]))
			var route := lane_route(_mob_waypoints(dir, spawn_world_point, routes[gate_id]), spawn_world_point,
				slot.dot(_lateral(dir)), gate_lane_caps())
			jobs.append(_place.bind(enemy, world, route, core, defense_core, portal_pos != Vector3.INF))
			# 전투로 사망한 Enemy를 _enemies에서 즉시 제거해 이전 Enemy reference 누수가
			# 반복 NIGHT cycle에 남지 않게 한다(2D 계약 동일).
			enemy.died.connect(_on_enemy_died)
			_enemies.append(enemy)
			dir_enemies.append(enemy)
			spawned += 1
			if real_wave and int(surge_of[i]) > 0:
				if not _surge_wait.has(int(surge_of[i])):
					_surge_wait[int(surge_of[i])] = []
				_surge_wait[int(surge_of[i])].append(enemy)
		# 무리(지휘관)는 같은 고비, 같은 문으로 가는 적끼리만 묶는다(포탈 안에서 기다리는 지휘관을 따라 멈춰 서지 않게).
		var by_surge := {}
		for k in dir_enemies.size():
			var sg := _pack_key(dir_enemies[k])
			if not by_surge.has(sg):
				by_surge[sg] = []
			by_surge[sg].append(dir_enemies[k])
		for sg in by_surge:
			jobs.append(_form_pack.bind(by_surge[sg]))
		_placing.append_array(jobs)
		if not real_wave:
			_place_all()
	_night_active = true
	_surge_clock = 0.0
	_surge_released = 1 if not _surge_wait.is_empty() else 0
	_surge_warned = {}
	return spawned + ghost_count


# ── 나눠 세우기(2026-12-24) ─────────────────
## 실제 웨이브(120~240마리)를 한 프레임에 월드에 넣으면 화면이 0.5~0.9초 멈춘다. 누가 어디서 어느 고비에 나오는지는
## 밤이 되는 순간 모두 정하고(_enemies·_surge_wait에도 바로 들어간다), 월드에 넣는 일만 순서대로 프레임마다 조금씩 한다.
const PLACE_USEC := 4000   # 한 프레임에 쓰는 시간. 넘어도 적어도 하나는 세운다
var _placing: Array[Callable] = []


func _track_wave_model(enemy: EnemyActor3D) -> void:
	var model := enemy._monster_model
	if model != null:
		wave_outline_changed.connect(model.set_wave_outline)
		model.set_wave_outline(_outline_width)


## 직교 카메라의 세로 가시 범위로 1.5px를 환산한다. 줌 보간의 미세한 변화에는 재질을 갱신하지 않는다.
func _sync_wave_outline() -> void:
	var width := 0.0
	if GameTime.get_phase() == GameTime.Phase.NIGHT:
		var viewport := get_viewport()
		var camera := viewport.get_camera_3d()
		if camera != null:
			width = 1.5 * camera.size / maxf(viewport.get_visible_rect().size.y, 1.0)
	if absf(width - _outline_width) <= width * 0.01:
		return
	_outline_width = width
	wave_outline_changed.emit(width)


func _process(_delta: float) -> void:
	if not _enemies.is_empty():
		_sync_wave_outline()
	if _placing.is_empty():
		return
	var start := Time.get_ticks_usec()
	# 첫 고비를 다 세우면 서두를 까닭이 없다(다음 고비는 45초 뒤). 그때부터는 한 프레임에 하나씩만 세운다.
	var budget := PLACE_USEC if _enemies.any(func(e): return is_instance_valid(e) and e.get_parent() == null and int(e.get_meta("surge", 0)) == 0) else 0
	while not _placing.is_empty():
		_placing.pop_front().call()
		if Time.get_ticks_usec() - start >= budget:
			return


## 남은 적을 지금 모두 세운다(아침이 왔거나, 고비를 내보내거나, 작은 웨이브일 때).
func _place_all() -> void:
	while not _placing.is_empty():
		_placing.pop_front().call()


func _place(enemy: EnemyActor3D, world: Node, route: Array[Vector3], core: Vector3, defense_core: Variant, from_portal: bool) -> void:
	world.add_child(enemy)
	_track_wave_model(enemy)
	enemy.set_route(route, core)
	if is_instance_valid(defense_core) and defense_core is Node3D and defense_core.has_method("is_defense_target"):
		enemy.set_core_target(defense_core)
	if from_portal and enemy.has_method("emerge"):
		enemy.emerge()
	if int(enemy.get_meta("surge", 0)) > 0:
		_conceal(enemy)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:   # 세우기 전에 장면이 닫히면 월드 밖의 적은 아무도 지우지 않는다
		for e in _enemies:
			if is_instance_valid(e) and e.get_parent() == null:
				e.free()


# ── 고비(2026-11-21 사용자: "긴박한 느낌이 안 듦") ─────────────────
## 실제 웨이브는 한 번에 몰려오지 않고 세 번의 고비로 나뉜다. 고비 2·3은 포탈 안에서 기다리다
## SURGE_TIMES에 쏟아져 나오고, SURGE_WARN초 전에 뿔나팔과 경고가 울린다. 마지막 고비에 정예·보스가 온다.
const SURGE_TIMES := [0.0, 45.0, 90.0]
const SURGE_SHARE := [0.33, 0.33, 0.34]   # 2026-11-24: 고비마다 같은 큰 무리(전엔 0.3/0.3/0.4)
const SURGE_WARN := 8.0
var _surge_clock := 0.0
## 고비 번호 → 기다리는 적들
var _surge_wait := {}
var _surge_released := 0
var _surge_warned := {}
signal surge_released(index: int, count: int)


## tiers(앞쪽이 보스·정예)의 각 적이 몇 번째 고비(0~2)에 나오는가. 정예·보스는 마지막 고비.
func surge_plan(tiers: Array) -> Array:
	var commons: Array = []
	for i in tiers.size():
		if String(tiers[i]) == "common":
			commons.append(i)
	var out: Array = []
	out.resize(tiers.size())
	for i in tiers.size():
		out[i] = SURGE_TIMES.size() - 1
	var edges: Array = []
	var acc := 0.0
	for k in SURGE_SHARE.size():
		acc += float(SURGE_SHARE[k])
		edges.append(int(round(acc * commons.size())))
	for c in commons.size():
		var k := 0
		while k < edges.size() - 1 and c >= int(edges[k]):
			k += 1
		out[commons[c]] = k
	return out


## 포탈 안에서 기다리게 숨긴다(보이지 않음·충돌 없음·enemies_3d 밖). _release_surge가 되돌린다.
func _conceal(enemy: EnemyActor3D) -> void:
	enemy.visible = false
	enemy.set_physics_process(false)
	enemy.set_meta("surge_layers", Vector2i(enemy.collision_layer, enemy.collision_mask))
	enemy.collision_layer = 0
	enemy.collision_mask = 0
	enemy.remove_from_group("enemies_3d")


func _release_surge(surge: int) -> int:
	# 지난밤에서 넘어온 적은 이미 서 있으므로, 이 고비에 아직 못 세운 적이 있을 때만 서두른다.
	if _surge_wait.get(surge, []).any(func(e): return is_instance_valid(e) and e.get_parent() == null):
		_place_all()
	var n := 0
	for e in _surge_wait.get(surge, []):
		if not is_instance_valid(e) or not e.alive:
			continue
		var layers: Vector2i = e.get_meta("surge_layers", Vector2i(e.collision_layer, e.collision_mask))
		e.collision_layer = layers.x
		e.collision_mask = layers.y
		e.add_to_group("enemies_3d")
		e.visible = true
		e.set_physics_process(true)
		if e.has_method("emerge"):
			e.emerge()
		n += 1
	_surge_wait.erase(surge)
	_surge_released = maxi(_surge_released, surge + 1)
	surge_released.emit(surge, n)
	_hud_event("%d차 습격! 적 %d" % [surge + 1, n], true)
	return n


func _physics_process(delta: float) -> void:
	if not _night_active or _surge_wait.is_empty():
		return
	_surge_clock += delta
	for surge in _surge_wait.keys():
		var t := float(SURGE_TIMES[surge])
		if _surge_clock >= t - SURGE_WARN and not _surge_warned.has(surge):
			_surge_warned[surge] = true
			_hud_event("뿔나팔 — %d초 뒤 %d차 습격 (적 %d)" % [int(SURGE_WARN), surge + 1, _surge_wait[surge].size()], true)
			var snd := get_tree().get_first_node_in_group("sound_events_3d")
			if snd != null and snd.has_method("_play"):
				snd._play("event_wave_horn")
		if _surge_clock >= t:
			_release_surge(surge)


## 기다리는 고비를 지금 바로 내보낸다(테스트·시뮬레이션용).
func release_next_surge() -> int:
	var keys := _surge_wait.keys()
	if keys.is_empty():
		return 0
	keys.sort()
	return _release_surge(int(keys[0]))


## HUD용: {surge: 지금까지 나온 고비 수, total, waiting: 아직 포탈 안의 적 수, next_in: 다음 고비까지 초(-1 = 없음)}
func surge_status() -> Dictionary:
	var waiting := 0
	var next_in := -1.0
	for surge in _surge_wait:
		waiting += (_surge_wait[surge] as Array).filter(func(e): return is_instance_valid(e) and e.alive).size()
		var left := float(SURGE_TIMES[surge]) - _surge_clock
		if next_in < 0.0 or left < next_in:
			next_in = maxf(0.0, left)
	return {"surge": _surge_released, "total": SURGE_TIMES.size() if _surge_released > 0 else 0, "waiting": waiting, "next_in": next_in}


func _hud_event(text: String, urgent: bool) -> void:
	var hud := get_tree().get_first_node_in_group("command_hud_3d")
	if hud != null and hud.has_method("_event"):
		hud._event(text, urgent)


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
	_placing.clear()
	_surge_wait.clear()
	_surge_released = 0
	_night_active = false
	return removed


## 전투로 사망한 Enemy를 _enemies 추적에서 제거한다(died signal 동기 호출).
func _on_enemy_died(enemy: Node) -> void:
	_enemies.erase(enemy)
	if not _night_active and GameTime.get_phase() != GameTime.Phase.NIGHT and lingering_count() == 0:
		_reopen_town_gates()
		_hud_event("남은 적을 모두 물리쳤습니다", false)
		lingering_cleared.emit()


## 현재 spawn된 살아 있는 Enemy 수.
func get_enemy_count() -> int:
	var n := 0
	for e in _enemies:
		if is_instance_valid(e) and e is EnemyActor3D and e.alive:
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


## k번째 적이 갈 문. 앞에서부터 어디서 끊어도 정문 몫이 MAIN_GATE_SHARE에 가장 가깝다.
static func gate_for(k: int) -> String:
	return "west" if roundi((k + 1) * FortressLayout3D.MAIN_GATE_SHARE) > roundi(k * FortressLayout3D.MAIN_GATE_SHARE) else "small"


## 적마다 갈 문. surges = 적마다의 고비 번호, 고비마다 처음부터 다시 세어 같은 비율로 가른다.
static func gates_for(surges: Array) -> Array:
	var order := {}
	return surges.map(func(part):
		order[part] = int(order.get(part, -1)) + 1
		return gate_for(order[part]))


## 다음 습격이 두 앞문으로 갈리는 수 {"west": 정문, "small": 작은 문}. 출현과 같은 규칙이고, 망령은 빼고 센다.
func gate_forecast(wave: int) -> Dictionary:
	var tiers: Array = wave_plan(wave).filter(func(e): return e.dir == "west").map(func(e): return e.tier)
	var real := force_wave_scaling or (wave_scaling and get_tree().get_script() == null)
	var gates := gates_for(surge_plan(tiers) if real else tiers.map(func(_t): return 0))
	return {"west": gates.count("west"), "small": gates.count("small")}


static func _pack_key(e: Node) -> String:
	return "%d:%s" % [int(e.get_meta("surge", 0)), str(e.get_meta("route_gate", "west"))]


## 출현 지점에서 gate 문 안쪽까지의 길목(FortressLayout3D.enemy_route). 출현 지점보다 바깥 지점은 제외한다.
## 도시의 길이 없는 방향(동·남)은 Main Road를 그대로 쓴다.
func build_route_waypoints(dir: String, start: Vector3, world: Node, gate := "west") -> Array[Vector3]:
	var waypoints: Array[Vector3] = []
	var road_points := PackedVector3Array(FortressLayout3D.enemy_route(dir, gate))
	if road_points.is_empty():
		road_points = get_main_road_points(dir, world)
		road_points.reverse()
	if road_points.is_empty():
		return waypoints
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


## ── 무리 행군(2026-11-16 사용자: "일자로 쭉 한 라인으로 온다") ─────────────
## 모두 같은 길목 점을 밟으면 한 줄이 된다. 몬스터마다 출현 무리 안 자리(좌우 레인 + 앞뒤 깊이)를 주고,
## 길목 점도 그 레인만큼 진행 방향 옆으로 비켜 밟게 해 넓은 무리 그대로 몰려오게 한다.
## 속도도 조금씩 달라 발이 딱 맞는 행진처럼 보이지 않는다.
const MOB_HALF_WIDTH := 16.0     # 좌우 레인 폭의 절반(유닛). 2칸(4유닛) 몸집 기준 약 8열
const MOB_DEPTH := 22.0          # 앞뒤 깊이(유닛)
const MOB_SPEED_JITTER := 0.08   # 속도 ±8%


## 진행 방향의 옆 방향(XZ).
func _lateral(dir: String) -> Vector3:
	var axis: Vector3 = DIRECTION_AXIS_XZ.get(dir, Vector3(1, 0, 0))
	return Vector3(-axis.z, 0.0, axis.x)


## ── 포탈에서 넘어오기(2026-11-16) ──────────────────────────────
## 서쪽: 균열 그림이 화면에서 덮는 땅 줄(출현 줄 ±WEST_EXIT_BAND)에 고르게 흩어, 각 줄의 균열 오른쪽 가장자리
## 바로 바깥에서 나타난다(NaturalWorld3D.west_rift_exit). 북쪽: 균열 발밑 연못 앞. 그 외 방향·월드 없음은 INF(기존 출현).
const WEST_EXIT_BAND := 19.0
const EXIT_DEPTH := 28.0   # 균열 가장자리에서 바깥으로 흩는 폭(가장자리에 한 줄로 붙지 않게)


func portal_exit_point(dir: String, i: int, count: int, spawn: Vector3) -> Vector3:
	var world := get_tree().get_first_node_in_group("natural_world_3d") if is_inside_tree() else null
	if world == null:
		return Vector3.INF
	var n := maxi(1, count)
	var t := clampf((float(i) + 0.5 + _mob_rng(i, 3) * 0.4) / float(n), 0.0, 1.0)
	var p := Vector3.INF
	if dir == "west" and world.has_method("west_rift_exit"):
		p = world.west_rift_exit(spawn.z + lerpf(-WEST_EXIT_BAND, WEST_EXIT_BAND, t))
		if p != Vector3.INF:
			p.x = maxf(p.x, world.WALKABLE_WEST_X) + (_mob_rng(i, 4) * 0.5 + 0.5) * 4.0
	elif dir == "north" and world.has_method("north_rift_exit"):
		p = world.north_rift_exit(t)
		p.z += (_mob_rng(i, 4) * 0.5 + 0.5) * EXIT_DEPTH
	return p


## 결정적 의사난수(-1..1). 밤·번호·채널마다 다르지만 같은 입력이면 같은 값.
func _mob_rng(i: int, channel: int) -> float:
	var h := hash([GameTime.get_day_number() if is_inside_tree() else 0, i, channel])
	return float(h % 20001) / 10000.0 - 1.0


## i번째 몬스터의 출현 자리: 좌우 레인은 고르게 펼치고(무작위로 조금 흔듦), 깊이는 뒤쪽으로 흩는다.
func mob_slot(i: int, count: int, dir: String) -> Vector3:
	var axis: Vector3 = DIRECTION_AXIS_XZ.get(dir, Vector3(1, 0, 0))
	var n := maxi(1, count)
	var cols := mini(8, n)   # 적이 적으면 열 수를 줄여 그래도 폭 전체에 펼친다
	var lane := (float(i % cols) / float(cols - 1)) * 2.0 - 1.0 if cols > 1 else 0.0
	lane = clampf(lane + _mob_rng(i, 1) * 0.12, -1.0, 1.0)
	var depth := (float(i / cols) + 0.5 + _mob_rng(i, 2) * 0.45) / maxf(1.0, ceilf(float(n) / cols)) * MOB_DEPTH
	return _lateral(dir) * lane * MOB_HALF_WIDTH - axis * depth


## 바깥 방벽(Frontier3D) 관문을 지나는 방향이면 그 관문 한가운데를 첫 길목으로 넣는다.
## 없으면 첫 길목이 관문 너머라 모두 최단 경로로 같은 탑 모서리를 스쳐 한 줄이 된다.
func _mob_waypoints(dir: String, start: Vector3, waypoints: Array) -> Array:
	var out: Array = []
	var axis: Vector3 = DIRECTION_AXIS_XZ.get(dir, Vector3.ZERO)
	var gate := Vector3.INF
	if dir == "north":
		gate = Vector3(FRONTIER.NORTH_GATE_X, 0.0, FRONTIER.WALL_Z)
	if gate != Vector3.INF and (gate - start).dot(axis) > 0.0:
		out.append(gate)
		out.append(gate + axis * 30.0)   # 관문을 빠져나온 뒤에도 레인을 유지하도록 한 점 더
	for w in waypoints:
		if gate == Vector3.INF or (Vector3(w) - gate).dot(axis) > 30.0:
			out.append(w)
	return out


## 관문 근처 레인 제한: [중심, 통로 반폭]. 레인이 통로보다 넓으면 벽을 겨누게 되므로 이 안쪽으로 줄인다.
func gate_lane_caps() -> Array:
	var caps: Array = [
		[Vector3(FRONTIER.NORTH_GATE_X, 0.0, FRONTIER.WALL_Z), FRONTIER.GATE_HALF],
	]
	for g in FortressLayout3D.ENEMY_ROADS:
		var road: Array = FortressLayout3D.ENEMY_ROADS[g]
		for p in road[0].slice(1, -1):
			caps.append([Vector3(p.x, 0.0, p.y), float(road[1]) / 2.0])
		var at: Vector2 = FortressLayout3D.GATES[g].at
		caps.append([Vector3(at.x, 0.0, at.y), FortressLayout3D.gate_half_open(at)])
	return caps


## 길목 점을 진행 방향 옆으로 lane 유닛만큼 비킨 경로. 각 점의 진행 방향은 앞 점(처음엔 출현 지점)에서 그 점으로.
## caps의 관문 근처(40유닛 안) 점은 레인을 그 관문 통로 반폭 - 2 안으로 줄인다.
const GATE_CAP_RADIUS := 40.0


static func lane_route(waypoints: Array, start: Vector3, lane: float, caps: Array = []) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var prev := start
	for p in waypoints:
		var v := Vector3(p)
		var d := Vector3(v.x - prev.x, 0.0, v.z - prev.z)
		var l := lane
		for c in caps:
			if Vector2(v.x - c[0].x, v.z - c[0].z).length() < GATE_CAP_RADIUS:
				var half := maxf(0.0, float(c[1]) - 2.0)
				l = clampf(l, -half, half)
		if d.length() > 0.001:
			d = d.normalized()
			out.append(v + Vector3(-d.z, 0.0, d.x) * l)
		else:
			out.append(v)
		prev = v
	return out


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
	# 2026-11-16 사용자: "처음부터 저 정도만 나오니 김빠진다" → 1웨이브 20→40마리, 대신 hp 20→10(전체 체력 합 400 유지).
	# 마릿수가 2배라 웨이브 전체 공격량(마리 × 피해 ÷ 공격 간격)도 옛 수준(20×3=60)에 맞춘다: 40×2÷1.3 ≈ 62.
	# 2026-11-21 긴박감 조정: 시뮬레이션에서 1~3웨이브 아군 피해 0 → hp 10→22, 공격 2→3(고비로 나뉘어 한꺼번에 오지 않으므로).
	# 2026-11-24 사용자: "적이 너무 픽픽 죽는다" → hp 22→30(마릿수도 3배라 웨이브 전체 체력은 약 4배).
	"common": {"hp": 30, "damage": 3, "interval": 1.3, "speed": 1.0, "name": "Raider"},
	"elite": {"hp": 260, "damage": 15, "speed": 0.8, "name": "Elite"},
	"boss": {"hp": 1000, "damage": 30, "speed": 0.7, "name": "Boss"},
}


## 웨이브 규모(2026-11-06 사용자 요청 "1웨이브라도 적어도 20마리"): 1웨이브 WAVE_BASE마리,
## 웨이브마다 +WAVE_STEP(최대 WAVE_MAX). 수가 늘어난 만큼 일반 몬스터 하나하나는 약하게(TIER_STATS).
## 2026-11-16: 규모는 크게, 위협은 그대로 — 40마리 시작, +5씩, 최대 120.
## 성능 측정(tools/perf_wave_size.gd, 1600x900 창, 행군 20초), 최적화(포탈 소리 탐색 캐시 + 한가한 행군 탐색 주기) 뒤:
## 80마리 79fps · 120마리 78~79fps(최악 1% 21~22ms) · 150마리 62fps(35ms).
## 2026-11-24 사용자: "3번 걸쳐 올 거면 120마리씩 3번 오는 게 낫지", "맵에 물량이 너무 없다" →
## 1웨이브 120(고비마다 40), 웨이브마다 +15, 최대 240(고비마다 80). 고비당 120(총 360)은 동시 마릿수 성능을
## 다른 프로그램 없이 다시 재 본 뒤에 올린다(11-24 측정: 다른 게임이 CPU 2.6코어를 쓰는 중 240마리 동시 약 22fps).
const WAVE_BASE := 120
const WAVE_STEP := 15
const WAVE_MAX := 240


## 2026-11-21 성벽을 기어오르는 몬스터(WallClimber3D, 방향 B 2단계): 1웨이브 CLIMBER_BASE마리, 웨이브마다 +1(최대 CLIMBER_MAX).
## 일반 돌격병 중에서 고르고, 외형은 거미(CLIMBER_LOOK). 벽을 오르는 동안 화살에 맞으므로 체력은 CLIMBER_HP배.
const CLIMBER_BASE := 3
const CLIMBER_MAX := 12
const CLIMBER_LOOK := "giant_spider"
const CLIMBER_HP := 3.0


func climber_count(wave: int) -> int:
	return mini(CLIMBER_MAX, CLIMBER_BASE + maxi(0, wave - 1))


func make_climber(enemy: EnemyActor3D) -> void:
	enemy.can_climb = true
	if MonsterSprite3D.has_look(CLIMBER_LOOK):
		enemy.sprite_look = CLIMBER_LOOK
		enemy.model_id = ""
	enemy.max_hp = int(round(enemy.max_hp * CLIMBER_HP))
	enemy.current_hp = enemy.max_hp
	enemy.display_name = "벽타기 거미"
	enemy.set_meta("climber", true)


## [{dir, tier}] 이번 웨이브의 적 구성. 1웨이브 40마리, 웨이브마다 +5(최대 120), 3웨이브부터 정예,
## 10웨이브마다 보스 1, 5웨이브부터 약 30%가 북쪽에서 온다.
func wave_plan(wave: int) -> Array:
	var scaling := force_wave_scaling or (wave_scaling and get_tree().get_script() == null)
	var total := mini(WAVE_MAX, WAVE_BASE + WAVE_STEP * (wave - 1)) if scaling else count
	var elites := 0 if not scaling or wave < 3 else 1 + (wave - 3) / 3
	var bosses := 1 if scaling and wave >= 10 and wave % 10 == 0 else 0
	# 2026-11-19: 북쪽 포탈 제거(FRONTIER.NORTH_PORTAL) → 모두 서쪽에서 온다.
	var north := int(round(total * 0.3)) if scaling and wave >= 5 and FRONTIER.NORTH_PORTAL else 0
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


func _look_for(tier: String, i: int, wave: int) -> String:
	var pool := MonsterSprite3D.pool(tier)
	if pool.is_empty():
		pool = MonsterSprite3D.pool("common")
	if roles_enabled:
		# 아직 안 풀린 역할의 외형은 빼고 고른다(1웨이브는 돌격병·원거리뿐).
		var open := pool.filter(func(look): return MonsterRoles3D.look_unlocked(look, tier, wave))
		if not open.is_empty():
			pool = open
	return "" if pool.is_empty() else pool[(GameTime.get_day_number() * 3 + i) % pool.size()]


## 다가오는 밤에 나올 적의 외형들(낮에 모델을 미리 읽어 두는 데 쓴다).
func next_looks() -> Dictionary:
	if WaveManager.get_nights_until_wave() > 1:
		return {}
	var wave := maxi(1, WaveManager.get_wave_index() + 1)
	var out := {CLIMBER_LOOK: true}
	var plan := wave_plan(wave)
	for i in plan.size():
		out[_look_for(plan[i].tier, i, wave)] = true
	return out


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
	enemy.attack_interval *= float(stats.get("interval", 1.0))
	enemy.set_meta("tier", tier)
	enemy.sprite_look = _look_for(tier, i, _role_wave)
	if enemy.sprite_look == "":
		enemy.model_id = ActorModel3D.AI_COMMON[(GameTime.get_day_number() * 3 + i) % ActorModel3D.AI_COMMON.size()]
	if roles_enabled:
		var role := MonsterRoles3D.role_for(enemy.sprite_look, tier)
		MonsterRoles3D.apply(enemy, role)
		enemy.display_name = "%s(%s)" % [enemy.display_name, MonsterRoles3D.name_ko(role)]
	return enemy
