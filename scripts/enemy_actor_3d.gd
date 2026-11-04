extends CharacterBody3D
class_name EnemyActor3D

const VFX = preload("res://scripts/vfx_player_3d.gd")

## TASK-3D-CMB-001-1 첫 일반 근접 Enemy Actor3D.
## 기존 enemy_actor.gd(CharacterBody2D)의 이동/교전/Gate Breach FSM을 3D Runtime으로
## 이전한 신규 파일이다. 기존 2D enemy_actor.gd / enemy.tscn은 LOCK 12에 따라
## reference로 유지되며 이 파일이 대신하는 것은 3D World에서의 전투뿐이다.
##
## Spawner가 NIGHT 시작에 SpawnCandidate에서 spawn하고 DAY 복귀 시 despawn한다.
## 이동은 road/approach waypoint를 따라 마을 쪽으로 접근하며, 공격 range 안의
## 살아 있는 Mercenary가 있으면 교전을 우선하고(Enemy가 직접 Mercenary HP를 감소),
## 가까운 CLOSED 성문은 GATE_ATTACK으로 파괴한다(BREACHED/OPEN 성문은 통과).
## Player는 절대 target이 되지 않는다(mercenaries_3d 그룹만 탐색).
##
## 3D 이동 계약(Foundation 001-5):
##   - NavigationAgent3D + NavigationPolicy3D.configure_agent만 사용.
##   - gameplay 거리/사거리 판정은 전부 WorldCoords3D.distance_xz.
##   - 상수는 2D px 값 * PX_TO_UNIT 환산 그대로다(밸런스 불변).
##   - 이동 종료 규약 judge_path_status. BLOCKED/stuck 시 waypoint route는 다음
##     waypoint로 bounded skip, 최종 목표면 HOLD로 종료한다(영구 MOVE stall 금지).
##
## 사망 기록/청소: 실제 combat damage로 HP 0 이하가 된 lethal 사망에만 ENEMY
## DeathRecord를 정확히 1회 기록한다(die() 단일 경로). DAY cleanup/despawn은
## queue_free를 직접 사용해 die()를 거치지 않으므로 record가 생성되지 않는다.
## death_position은 world XZ를 logical 좌표로 역변환해 저장한다(Vector2 스키마 유지).
##
## Gate 계약: BLD 도메인의 3D 성문은 "gates_3d" 그룹 + is_closed()/take_damage()
## duck-typing 계약으로 연결된다(2D gate.gd 계약과 동일, INTEGRATION_NOTE_CMB 참고).

enum EnemyState { MOVE, HOLD, ATTACK, GATE_ATTACK, CORE_ATTACK, STRUCTURE_ATTACK }

## 진격로 옆 건물·성벽을 공성 대상으로 잡는 감지 거리(건물 외곽까지, world unit).
## 거점에 닿기 전에 지나가는 시설부터 부수게 한다(SiegeTarget3D).
const SIEGE_SCAN_RANGE := 6.0
const SIEGE_SCAN_INTERVAL := 0.3

const REACH_DISTANCE := 12.0 * WorldCoords3D.PX_TO_UNIT
const STUCK_TIMEOUT := 2.0
const ATTACK_RANGE := 26.0 * WorldCoords3D.PX_TO_UNIT
## CLOSED 성문을 공격으로 전환하는 감지 거리(2D 40px 환산).
const GATE_ATTACK_RANGE := 40.0 * WorldCoords3D.PX_TO_UNIT
const ENTRY_AXES := {
	"west": Vector3.RIGHT, "east": Vector3.LEFT,
	"north": Vector3.BACK, "south": Vector3.FORWARD,
}

var enemy_id: String = ""
var display_name: String = ""
var direction := "north"
var max_hp: int = 60
var current_hp: int = 60
var move_speed: float = 90.0 * WorldCoords3D.PX_TO_UNIT
var attack_damage: int = 8
var attack_interval: float = 1.0
var alive := true

var state: EnemyState = EnemyState.HOLD

signal attack_performed(target: Node)
signal hit_taken(amount: int)
signal death_started(enemy: Node)

var _waypoints: Array[Vector3] = []
var _final_target := Vector3.ZERO
var _core_target: Node3D
var _has_final := false
var _stuck_timer := 0.0
var _last_move_pos := Vector3.ZERO
var _target: Node = null
var _gate_target: Node = null
var _structure_target: Node3D = null
var _siege_scan_cd := 0.0
## 접근에 실패한 공성 대상(다시 고르지 않는다).
var _siege_skip := {}
## false면 일반 건물을 공격하지 않는다(기존 fixture·던전 적 호환).
var siege_enabled := true
var _attack_cd := 0.0
var _nav_dest := Vector3.ZERO
## _nav_dest가 실제로 설정된 적이 있는지. 세계 원점도 유효한 목적지일 수 있으므로
## Vector3.ZERO를 미설정 센티널로 쓸 수 없다(mercenary_actor_3d와 동일 규약).
var _has_nav_dest := false
var _hit_flash_left := 0.0
## 외형 전용(전투 stat 무관): AI 몬스터 id. add_child 전에 Spawner가 설정한다.
var model_id: String = ""
## 외형 전용: PixelLab 도트 몬스터 id(MonsterSprite3D.LOOKS). 비우거나 시트가 없으면 model_id의 AI 3D 몬스터를 쓴다.
var sprite_look: String = ""
var _sprite: AnimatedSprite3D = null
var _walk_player: AnimationPlayer = null
var _model_height := 1.8

@onready var _nav_agent: NavigationAgent3D = $NavigationAgent3D
@onready var _visual: Node3D = $Visual
@onready var _body_mesh: MeshInstance3D = $Visual/BodyVisual

## TASK-014-3: 사망 시 emit(2D 계약 동일).
signal died(enemy: Node)


func _ready() -> void:
	add_to_group("enemies_3d")
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	current_hp = max_hp
	NavigationPolicy3D.configure_agent(_nav_agent)
	_body_mesh.set_surface_override_material(
		0, _body_mesh.mesh.surface_get_material(0).duplicate())
	# 밤 전투 가독성: 어둠에서도 보이는 발밑 팀 색 원판(NIGHT에만 표시).
	TeamMarker3D.attach(self, TeamMarker3D.ENEMY_COLOR)
	# 캡슐 placeholder 대신 캐릭터 모델(캡슐은 숨김, 계약 유지). Spawner가 sprite_look을 주면 도트 몬스터,
	# model_id를 주면 AI 3D 몬스터 외형 + 걷기 동작, 아니면(또는 로드 실패 시) 기존 low-poly raider.
	if sprite_look != "":
		_sprite = MonsterSprite3D.attach(_visual, _body_mesh, sprite_look)
	if _sprite != null:
		attack_performed.connect(_on_attack_visual)
	elif model_id != "" and ResourceLoader.exists(ActorModel3D.ai_monster_path(model_id)):
		_walk_player = ActorModel3D.attach_ai_monster(_visual, _body_mesh, model_id)
		_model_height = ActorModel3D.AI_HEIGHT.get(model_id, 1.8)
	else:
		ActorModel3D.attach(_visual, _body_mesh, ActorModel3D.RAIDER)
	NavigationServer3D.map_changed.connect(_on_navigation_map_changed)


func _on_attack_visual(target: Node) -> void:
	if is_instance_valid(target) and target is Node3D:
		MonsterSprite3D.play_attack(_sprite, target.global_position - global_position, attack_interval)


## Spawner가 식별 정보/방향을 설정한다.
func setup(p_id: String, p_name: String, p_direction: String) -> void:
	enemy_id = p_id
	display_name = p_name
	direction = p_direction


## Spawner가 road waypoint 경로와 최종 목표(Village Core)를 설정한다.
## 현재 위치에서 이미 지나친(도달 거리 내) waypoint는 건너뛴다.
func set_route(waypoints: Array, final_target: Vector3) -> void:
	_waypoints.clear()
	for p in waypoints:
		var v := Vector3(p)
		if WorldCoords3D.distance_xz(global_position, v) <= REACH_DISTANCE:
			continue
		_waypoints.append(v)
	_final_target = final_target
	_has_final = true
	state = EnemyState.MOVE

func set_core_target(core: Node3D) -> void:
	_core_target = core
	if alive and is_instance_valid(core) and state == EnemyState.HOLD:
		_has_nav_dest = false
		state = EnemyState.MOVE


## HP 감소 처리. 0 이하가 되면 사망한다.
func take_damage(amount: int) -> void:
	if not alive or amount <= 0:
		return
	current_hp = maxi(0, current_hp - amount)
	_apply_hit_visual()
	hit_taken.emit(amount)
	VFX.play("hit_spark", global_position + Vector3.UP * 2.5, get_parent())
	if current_hp <= 0:
		die()


## 사망 처리. alive=false, 그룹 제외, Death Ledger 기록, died signal 후 월드에서
## 제거한다. DAY cleanup/despawn은 queue_free를 직접 사용해 die()를 거치지 않으므로
## record가 생성되지 않는다(cleanup record 없음 보장).
func die() -> void:
	if not alive:
		return
	alive = false
	remove_from_group("enemies_3d")
	death_started.emit(self)
	_apply_death_visual()
	_record_death()
	VFX.play("critical_burst", global_position + Vector3.UP * 1.5, get_parent())
	died.emit(self)
	queue_free()


## 사망 시점의 Enemy 정체성/전투 stat snapshot으로 DeathRecord를 생성한다.
## 각 Actor의 독립 source_uid(enemy_id)를 쓰므로 같은 type의 개체도 서로 다른
## 죽음으로 기록된다. temporary combat state(target/FSM/gate target)는 저장하지 않는다.
func _record_death() -> void:
	var record := DeathRecord.new("")
	record.source_uid = enemy_id
	record.source_kind = DeathRecord.SourceKind.ENEMY
	record.display_name = display_name
	record.class_or_type = display_name
	record.level = 1
	record.max_hp = max_hp
	record.attack_damage = attack_damage
	record.attack_interval = attack_interval
	# DeathRecord 스키마는 logical px/s를 보관한다(2D enemy와 ghost death 동일).
	# actor 내부 move_speed는 world units이므로 역변환해 저장한다.
	record.move_speed = move_speed / WorldCoords3D.PX_TO_UNIT
	record.death_day = _current_death_day()
	record.death_phase = _current_death_phase()
	record.death_position = WorldCoords3D.to_logical(global_position)
	var ledger: Node = get_node_or_null("/root/DeathLedger")
	if ledger != null:
		ledger.record_death(record.to_snapshot())


func _current_death_day() -> int:
	var gt: Node = get_node_or_null("/root/GameTime")
	return gt.get_day_number() if gt != null else 1


func _current_death_phase() -> int:
	var gt: Node = get_node_or_null("/root/GameTime")
	if gt != null and gt.get_phase() == DeathRecord.DeathPhase.NIGHT:
		return DeathRecord.DeathPhase.NIGHT
	return DeathRecord.DeathPhase.DAY


func _physics_process(delta: float) -> void:
	if not alive:
		return
	_attack_cd = maxf(0.0, _attack_cd - delta)
	_tick_hit_flash(delta)
	match state:
		EnemyState.MOVE:
			_tick_move(delta)
		EnemyState.HOLD:
			velocity = Vector3.ZERO
		EnemyState.ATTACK:
			_tick_attack(delta)
		EnemyState.GATE_ATTACK:
			_tick_gate_attack(delta)
		EnemyState.CORE_ATTACK:
			_tick_core_attack(delta)
		EnemyState.STRUCTURE_ATTACK:
			_tick_structure_attack(delta)
	ActorModel3D.update_walk(_walk_player, Vector2(velocity.x, velocity.z).length(), _model_height)
	MonsterSprite3D.update(_sprite, MercSprite3D.facing_from_yaw(_visual.rotation.y),
		Vector2(velocity.x, velocity.z).length())


func _tick_move(delta: float) -> void:
	# 공격 range 안에 살아 있는 Mercenary가 있으면 교전을 우선한다.
	var merc := _find_nearby_mercenary()
	if merc != null:
		_target = merc
		state = EnemyState.ATTACK
		return
	# 가까운 CLOSED 성문이 있으면 정지해 공격한다(OPEN/BREACHED 성문은 통과).
	var gate := _find_closed_gate()
	if gate != null:
		_gate_target = gate
		state = EnemyState.GATE_ATTACK
		return
	# 진격로 옆 시설·성벽이 있으면 거점보다 먼저 부순다.
	var structure := _find_siege_target(delta)
	if structure != null:
		_structure_target = structure
		state = EnemyState.STRUCTURE_ATTACK
		return
	while not _waypoints.is_empty() and WorldCoords3D.distance_xz(global_position, _waypoints[0]) <= REACH_DISTANCE:
		_waypoints.pop_front()
		_has_nav_dest = false
	var dest := _current_dest()
	if _waypoints.is_empty() and is_instance_valid(_core_target):
		if not _core_target.is_defense_target():
			velocity = Vector3.ZERO
			state = EnemyState.HOLD
			return
		if _core_target.get_defense_distance(global_position) <= ATTACK_RANGE:
			state = EnemyState.CORE_ATTACK
			return
		dest = _core_target.get_defense_attack_point(global_position)
	var route_gate := _find_route_gate(dest)
	if route_gate != null:
		dest = route_gate.global_position
	if not _move_towards(dest, delta):
		# BLOCKED/stuck: 남은 waypoint가 있으면 다음 목표로 bounded skip하고,
		# 최종 목표에 막힌 것이면 영구 재시도 없이 HOLD로 종료한다.
		if _waypoints.size() > 0 and _has_nav_dest and _nav_dest == _waypoints[0]:
			_waypoints.pop_front()
			return
		velocity = Vector3.ZERO
		state = EnemyState.HOLD


## 공통 지면 이동 step. 도달 시 true, 경로 소진(BLOCKED)/stuck 포기 시 false.
func _move_towards(dest: Vector3, delta: float) -> bool:
	if not _has_nav_dest or _nav_dest != dest:
		_has_nav_dest = true
		_nav_dest = dest
		_stuck_timer = 0.0
		_last_move_pos = global_position
		_nav_agent.target_position = dest
		_nav_agent.get_next_path_position()
	if WorldCoords3D.distance_xz(global_position, dest) <= REACH_DISTANCE:
		velocity = Vector3.ZERO
		return true
	var status := NavigationPolicy3D.judge_path_status(_nav_agent, global_position, dest)
	if status == NavigationPolicy3D.PathStatus.ARRIVED:
		velocity = Vector3.ZERO
		return true
	if status == NavigationPolicy3D.PathStatus.BLOCKED:
		velocity = Vector3.ZERO
		return false
	if _check_stuck(delta):
		velocity = Vector3.ZERO
		return false
	velocity = NavigationPolicy3D.path_follow_velocity_xz(global_position, _nav_agent, move_speed)
	_face_velocity(delta)
	move_and_slide()
	return true


func _find_route_gate(dest: Vector3) -> Node3D:
	var axis: Vector3 = ENTRY_AXES.get(direction, Vector3.ZERO)
	var nearest: Node3D = null
	var nearest_distance := INF
	for candidate in get_tree().get_nodes_in_group("gates_3d"):
		var gate := candidate as Gate3D
		if gate == null or not gate.is_closed() or gate.get_direction() != direction:
			continue
		if (global_position - gate.global_position).dot(axis) >= 0.0 or (dest - gate.global_position).dot(axis) <= 0.0:
			continue
		var distance := WorldCoords3D.distance_xz(global_position, gate.global_position)
		if distance < nearest_distance:
			nearest = gate
			nearest_distance = distance
	return nearest


func _on_navigation_map_changed(map: RID) -> void:
	if map != _nav_agent.get_navigation_map():
		return
	_has_nav_dest = false
	if alive and _has_final and state == EnemyState.HOLD:
		state = EnemyState.MOVE


func _current_dest() -> Vector3:
	if _waypoints.size() > 0:
		return _waypoints[0]
	return _final_target


func _check_stuck(delta: float) -> bool:
	if WorldCoords3D.distance_xz(global_position, _last_move_pos) \
			< NavigationPolicy3D.STUCK_MOVE_EPSILON_UNITS:
		_stuck_timer += delta
		return _stuck_timer >= STUCK_TIMEOUT
	_last_move_pos = global_position
	_stuck_timer = 0.0
	return false


func get_enemy_id() -> String:
	return enemy_id


func get_direction() -> String:
	return direction


## 공격 range 안의 살아 있는 Mercenary를 target으로 선택한다.
## Player는 절대 target이 되지 않는다(mercenaries_3d 그룹만 탐색).
func _find_nearby_mercenary() -> Node:
	var best: Node = null
	var best_dist := ATTACK_RANGE
	for m in get_tree().get_nodes_in_group("mercenaries_3d"):
		if not is_instance_valid(m):
			continue
		if m.get("alive") == false:
			continue
		var d := WorldCoords3D.distance_xz(global_position, m.global_position)
		if d <= best_dist:
			best_dist = d
			best = m
	return best


## 정지 상태에서 interval 단위로 target(Mercenary)을 공격한다. target이 죽거나
## attack range 밖으로 멀어지면 기존 접근(route)으로 복귀한다.
func _tick_attack(delta: float) -> void:
	if _target_invalid():
		_target = null
		state = EnemyState.MOVE
		return
	if WorldCoords3D.distance_xz(global_position, _target.global_position) \
			> ATTACK_RANGE * 1.5:
		_target = null
		state = EnemyState.MOVE
		return
	velocity = Vector3.ZERO
	_face_towards(_target.global_position, delta)
	if _attack_cd <= 0.0:
		if _target.has_method("take_damage"):
			_target.take_damage(attack_damage)
		attack_performed.emit(_target)
		_attack_cd = attack_interval


func _target_invalid() -> bool:
	if _target == null or not is_instance_valid(_target):
		return true
	if _target.get("alive") == false:
		return true
	return false

func _tick_core_attack(delta: float) -> void:
	if not is_instance_valid(_core_target) or not _core_target.is_defense_target():
		velocity = Vector3.ZERO
		state = EnemyState.HOLD
		return
	var merc := _find_nearby_mercenary()
	if merc != null:
		_target = merc
		state = EnemyState.ATTACK
		return
	if _core_target.get_defense_distance(global_position) > ATTACK_RANGE * 1.5:
		state = EnemyState.MOVE
		return
	velocity = Vector3.ZERO
	_face_towards(_core_target.global_position, delta)
	if _attack_cd <= 0:
		_core_target.take_damage(attack_damage)
		attack_performed.emit(_core_target)
		_attack_cd = attack_interval


## SIEGE_SCAN_RANGE 안의 가장 가까운 공성 대상(성벽·시설). 마을 침공 적(거점 목표가 있는 적)만 고른다.
func _find_siege_target(delta: float) -> Node3D:
	if not siege_enabled or not is_instance_valid(_core_target):
		return null
	_siege_scan_cd -= delta
	if _siege_scan_cd > 0.0:
		return null
	_siege_scan_cd = SIEGE_SCAN_INTERVAL
	var best: Node3D = null
	var best_dist := SIEGE_SCAN_RANGE
	for node in SiegeTarget3D.candidates(get_tree()):
		if _siege_skip.has(node.get_instance_id()):
			continue
		var d := SiegeTarget3D.distance(node, global_position)
		if d <= best_dist:
			best_dist = d
			best = node
	return best


## 공성 대상에 붙어 interval 단위로 공격한다. 용병이 오면 교전을 우선하고,
## 대상이 무너지거나 접근에 실패하면 진격(route)으로 돌아간다.
func _tick_structure_attack(delta: float) -> void:
	if _structure_target == null or not SiegeTarget3D.is_target(_structure_target):
		_structure_target = null
		state = EnemyState.MOVE
		return
	var merc := _find_nearby_mercenary()
	if merc != null:
		_target = merc
		state = EnemyState.ATTACK
		return
	var reach := SiegeTarget3D.distance(_structure_target, global_position)
	if reach > ATTACK_RANGE:
		var moving := _move_towards(SiegeTarget3D.attack_point(_structure_target, global_position), delta)
		# 길찾기가 도착(정지)했는데 외곽이 공격 거리 밖이면: 조금 멀면 그 자리에서 공격하고,
		# 더 멀면 이 건물을 건너뛴다(도착 상태로 영구 대기 금지).
		var arrived := moving and velocity.length_squared() < 0.0001
		if arrived and reach <= ATTACK_RANGE * 2.0:
			pass
		elif not moving or arrived or reach > SIEGE_SCAN_RANGE * 2.0:
			_siege_skip[_structure_target.get_instance_id()] = true
			_structure_target = null
			_has_nav_dest = false
			state = EnemyState.MOVE
			return
		else:
			return
	velocity = Vector3.ZERO
	_face_towards(_structure_target.global_position, delta)
	if _attack_cd <= 0.0:
		var target := _structure_target
		attack_performed.emit(target)
		_attack_cd = attack_interval
		if SiegeTarget3D.damage(target, attack_damage):
			_structure_target = null
			_has_nav_dest = false
			state = EnemyState.MOVE


func get_structure_target() -> Node3D:
	return _structure_target


## GATE_ATTACK_RANGE 안에 있는 살아 있는 CLOSED 성문 중 가장 가까운 것을 반환한다.
## OPEN/BREACHED 성문은 통과하므로 제외하고, Wall은 직접 공격하지 않는다.
func _find_closed_gate() -> Node:
	var best: Node = null
	var best_dist := GATE_ATTACK_RANGE
	for g in get_tree().get_nodes_in_group("gates_3d"):
		if not is_instance_valid(g):
			continue
		if not g.has_method("is_closed") or not g.is_closed():
			continue
		var d := WorldCoords3D.distance_xz(global_position, g.global_position)
		if d <= best_dist:
			best_dist = d
			best = g
	return best


## CLOSED 성문을 정지해 interval 단위로 공격한다. 성문이 파괴(BREACHED)되거나
## OPEN되면(통로 개방) 기존 접근(route)으로 복귀해 마을 방향으로 진행한다.
## 공격 중에도 살아 있는 대상이므로 Mercenary가 교전할 수 있다.
func _tick_gate_attack(delta: float) -> void:
	if _gate_invalid():
		_gate_target = null
		state = EnemyState.MOVE
		return
	if WorldCoords3D.distance_xz(global_position, _gate_target.global_position) \
			> GATE_ATTACK_RANGE * 1.5:
		_gate_target = null
		state = EnemyState.MOVE
		return
	velocity = Vector3.ZERO
	_face_towards(_gate_target.global_position, delta)
	if _attack_cd <= 0.0:
		if _gate_target.has_method("take_damage"):
			_gate_target.take_damage(attack_damage)
		attack_performed.emit(_gate_target)
		_attack_cd = attack_interval


func _gate_invalid() -> bool:
	if _gate_target == null or not is_instance_valid(_gate_target):
		return true
	if _gate_target.has_method("is_closed") and not _gate_target.is_closed():
		return true
	return false


## 이동 방향(-Z forward 관례)으로 Visual child의 yaw를 부드럽게 맞춘다.
func _face_velocity(delta: float) -> void:
	if velocity.length_squared() < 0.0001:
		return
	_face_yaw(atan2(-velocity.x, -velocity.z), delta)


func _face_towards(dest: Vector3, delta: float) -> void:
	var offset := dest - global_position
	offset.y = 0.0
	if offset.length_squared() < 0.0001:
		return
	_face_yaw(atan2(-offset.x, -offset.z), delta)


func _face_yaw(desired: float, delta: float) -> void:
	_visual.rotation.y = lerp_angle(_visual.rotation.y, desired, minf(1.0, 10.0 * delta))


## hit flash placeholder. VIS가 실제 피격 표현으로 교체할 지점이다.
func _apply_hit_visual() -> void:
	var mat := _body_mesh.get_surface_override_material(0)
	if mat is StandardMaterial3D:
		(mat as StandardMaterial3D).emission_enabled = true
		(mat as StandardMaterial3D).emission = Color(0.9, 0.15, 0.1)
	ActorModel3D.set_flash(_visual, true)
	MonsterSprite3D.set_flash(_sprite, true)
	_hit_flash_left = 0.15


func _tick_hit_flash(delta: float) -> void:
	if _hit_flash_left <= 0.0:
		return
	_hit_flash_left -= delta
	if _hit_flash_left <= 0.0:
		var mat := _body_mesh.get_surface_override_material(0)
		if mat is StandardMaterial3D:
			(mat as StandardMaterial3D).emission_enabled = false
		ActorModel3D.set_flash(_visual, false)
		MonsterSprite3D.set_flash(_sprite, false)


## death visual placeholder(월드 제거 직전 1회). VIS 교체 지점.
func _apply_death_visual() -> void:
	_visual.visible = false


## 테스트/디버그용 현재 공격 중인 성문 조회.
func get_gate_target() -> Node:
	return _gate_target
