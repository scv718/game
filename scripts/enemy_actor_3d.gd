extends CharacterBody3D
class_name EnemyActor3D

const VFX = preload("res://scripts/vfx_player_3d.gd")
const SPECIALS := preload("res://scripts/monster_skills_3d.gd")
const RETURN_FIRE := preload("res://scripts/return_fire_3d.gd")
const RETURN_FIRE_DELAY := preload("res://scripts/return_fire_delay_3d.gd")
const COVER := preload("res://scripts/cover_uppercut_3d.gd")
const TRAITS := preload("res://scripts/merc_traits_3d.gd")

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
## 2026-11-18 룬: 룬을 가진 적(룬을 가져온 망령)의 효과 세기. 비어 있으면 아무 일도 없다.
var rune_fx := {}
var traits := {}   # 망령만 채운다(생전 특성, merc_traits_3d.gd)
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
var _shadow_decoy: Node3D
var _shadow_lock: SceneTreeTimer
var _pressure_shift: Node
var _weight_shift: Node
var _return_fire_delay: RETURN_FIRE_DELAY
var _uppercut: COVER
var _eclipse_rates: Dictionary
var _eclipse_rate := 1.0
var _gate_target: Node = null
var _structure_target: Node3D = null
## 처음 값을 적마다 흩어 둔다(한 웨이브가 같은 프레임에 일제히 훑지 않게, 2026-11-16 성능).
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
var _hit_flash_base_tint := Color.WHITE
var _damage_source: Node3D
## 외형 전용(전투 stat 무관): AI 몬스터 id. add_child 전에 Spawner가 설정한다.
var model_id: String = ""
## 외형과 저장 데이터가 공유하는 MonsterSprite3D.LOOKS ID. 모델이 없으면 기존 시트를 쓴다.
var sprite_look: String = ""
var _sprite: AnimatedSprite3D = null
var _monster_model: MonsterModel3D
var _specials: SPECIALS
var _walk_player: AnimationPlayer = null
var _model_height := 1.8

## ── 역할 AI (MonsterRoles3D, 2026-11-05) ──
## -1이면 역할 없음(기존 근접 행동 그대로: 테스트 fixture·던전 적).
var role := -1
## 받는 피해 배율(호위병 0.7).
var armor := 1.0
var _armor_exposure: SceneTreeTimer
## 성벽·건물·성문에 주는 피해 배율(공성병 2.5).
var siege_multiplier := 1.0
## 용병·거점 공격 거리(원거리는 멀리서 쏜다).
var attack_range := ATTACK_RANGE
## 2026-11-21 성벽을 기어오르는 몬스터(WallClimber3D). 스포너가 add_child 전에 켠다.
var can_climb := false
## 성벽 위에 올라와 있는가(WallClimber3D가 켜고 끈다). 땅의 근접 용병은 닿지 못한다.
var on_wall := false
var _climber: WallClimber3D = null
## 원거리 공격 탄 색(망령은 살아 있을 때의 화살·마력탄 색을 쓴다).
var shot_color := Color(0.85, 0.75, 0.45)
var _base_speed := -1.0
var _base_damage := 0
var _base_interval := 0.0
var _enraged := false
var _intent: Label3D = null
var _intent_left := 0.0
## 원거리 대치: 표적이 다가오지 않은 채 쏘기만 한 시간. STANDOFF_LIMIT를 넘으면 그 표적을 잠시 무시하고 진격한다
## (성문 안쪽처럼 서로 닿을 수 없는 자리에서 밤새 대치하지 않게).
const STANDOFF_LIMIT := 6.0
const STANDOFF_IGNORE := 10.0
var _standoff := 0.0
var _standoff_dist := INF
var _standoff_target: Node = null
var _ignored := {}

## ── 집단 전술 (MonsterPack3D, 2단계) ──
var pack: MonsterPack3D = null
## 무리 안 순번(-1 = 지휘관).
var pack_slot := -1
var _charge_left := 0.0
var _charge_speed := 1.0
var _charge_damage := 1.0
var _panic_left := 0.0
var _fleeing := false
var _spawn_point := Vector3.INF
var _hit_recent := 0.0
var _follow_dest := Vector3.INF
var _flee_point := Vector3.ZERO
const FLEE_DISTANCE := 25.0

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
	_marker = TeamMarker3D.attach(self, TeamMarker3D.ENEMY_COLOR)
	_monster_model = _attach_monster_model()
	_specials = SPECIALS.attach(self)
	if _specials != null:
		attack_performed.connect(func(_target_node): _specials.did_basic_attack = true)
	if _monster_model == null:
		_sprite = _attach_sprite()
	else:
		_model_height = _monster_model.display_height
	if _monster_model != null or _sprite != null or _has_figure():
		attack_performed.connect(_on_attack_visual)
	elif model_id != "" and ResourceLoader.exists(ActorModel3D.ai_monster_path(model_id)):
		_walk_player = ActorModel3D.attach_ai_monster(_visual, _body_mesh, model_id)
		_model_height = ActorModel3D.AI_HEIGHT.get(model_id, 1.8)
	else:
		ActorModel3D.attach(_visual, _body_mesh, ActorModel3D.RAIDER)
	NavigationServer3D.map_changed.connect(_on_navigation_map_changed)
	if can_climb:
		_climber = WallClimber3D.new(self)
		add_child(_climber)


func _attach_monster_model() -> MonsterModel3D:
	if is_in_group("ghosts_3d"):
		return null
	return MonsterModel3D.attach(_visual, _body_mesh, sprite_look)


## 도트 외형 붙이기. 망령(GhostActor3D)은 죽은 아군의 망령 시트로 바꾼다.
func _attach_sprite() -> AnimatedSprite3D:
	if sprite_look == "":
		return null
	return MonsterSprite3D.attach(_visual, _body_mesh, sprite_look)


## 망령(GhostActor3D)이 용병·병사 3D 모델을 직접 세웠는가.
func _has_figure() -> bool:
	return false


func _on_attack_visual(target: Node) -> void:
	if is_instance_valid(target) and target is Node3D:
		if _monster_model != null:
			var siege := state in [EnemyState.GATE_ATTACK, EnemyState.CORE_ATTACK, EnemyState.STRUCTURE_ATTACK]
			_monster_model.play_attack(attack_interval, siege)
		else:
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
	if _spawn_point == Vector3.INF:
		_spawn_point = global_position
	state = EnemyState.MOVE

func set_core_target(core: Node3D) -> void:
	_core_target = core
	if alive and is_instance_valid(core) and state == EnemyState.HOLD:
		_has_nav_dest = false
		state = EnemyState.MOVE


func apply_armor_exposure(seconds: float) -> void:
	if not alive or armor >= 1.0 or seconds <= 0.0:
		return
	if _armor_exposure != null and _armor_exposure.time_left > 0.0:
		_armor_exposure.time_left = maxf(_armor_exposure.time_left, seconds)
	else:
		_armor_exposure = get_tree().create_timer(seconds, false)


## HP 감소 처리. 0 이하가 되면 사망한다.
func take_rune_damage(amount: int) -> void:
	_receive_hp(amount)


func take_direct_brew_hit(amount: int, attacker: MercenaryActor3D, skill: bool) -> void:
	var previous := _damage_source
	_damage_source = attacker
	_resolve_damage(amount, true, skill)
	_damage_source = previous


func take_damage(amount: int) -> void:
	_resolve_damage(amount, false, false)


func _resolve_damage(amount: int, direct: bool, skill: bool) -> void:
	var source := _damage_source
	_damage_source = null
	if not alive or amount <= 0:
		return
	set_meta("rune_missed", false)
	# A delayed, attributed melee hit can arrive after the caster chose a
	# grounded target. Reject it before the hit can trigger rune effects.
	if is_airborne() and source is MercenaryActor3D and not source._can_reach(self):
		set_meta("rune_missed", true)
		return
	if Runes3D.Combat.dodge(self):
		set_meta("rune_missed", true)
		return
	if _specials != null:
		amount = _specials.filter_hit(amount, source)
	var before := current_hp
	if direct and amount > 0:
		amount = Runes3D.Combat.Brews.outgoing(source, self, amount, skill)
	_damage_source = source   # 껍질이 깨질 때 때린 쪽을 안다
	_receive_hp(amount)
	if direct and current_hp < before and is_instance_valid(source):
		Runes3D.Combat.Brews.landed(source, self, not skill)
	_damage_source = null


func take_damage_from(amount: int, source: Node3D) -> void:
	var previous := _damage_source
	_damage_source = source
	take_damage(amount)
	_damage_source = previous


func _receive_hp(amount: int) -> void:
	var source := _damage_source
	_damage_source = null
	if not alive or amount <= 0:
		return
	if armor != 1.0:
		var armor_factor := lerpf(armor, 1.0, 0.65) if _armor_exposure != null and _armor_exposure.time_left > 0.0 else armor
		amount = maxi(1, int(round(amount * armor_factor)))
	amount = TRAITS.hit(self, amount, source)
	amount = Runes3D.Combat.absorb(self, amount, source)
	if amount <= 0:
		return
	current_hp = maxi(0, current_hp - amount)
	TRAITS.wounded(self, amount, source)
	_hit_recent = 1.5
	_apply_hit_visual()
	hit_taken.emit(amount)
	if current_hp <= 0:
		TRAITS.felled(source, self)
		die()


## 사망 처리. alive=false, 그룹 제외, Death Ledger 기록, died signal 후 월드에서
## 제거한다. DAY cleanup/despawn은 queue_free를 직접 사용해 die()를 거치지 않으므로
## record가 생성되지 않는다(cleanup record 없음 보장).
func die() -> void:
	if not alive:
		return
	alive = false
	if _specials != null:
		_specials.dispose()
	remove_from_group("enemies_3d")
	death_started.emit(self)
	_apply_death_visual()
	_record_death()
	if ElementSkills3D.PRO.legacy:
		VFX.play("critical_burst", global_position + Vector3.UP * 1.5, get_parent())
	else:   # 2026-12-26 작고 짧은 전용 그림(많이 죽는 밤에 화면을 덮지 않게)
		ElementSkills3D.FOE_FALL.play(get_parent(), global_position, _sprite_height())
	died.emit(self)
	queue_free()


func _exit_tree() -> void:
	if _specials != null:
		_specials.dispose()


## 2026-11-17 (사용자 결정): 포탈에서 나오는 웨이브 몬스터는 망령 기록 대상이 아니다. 망령으로 돌아오는 몬스터는
## 추후 던전에서 죽은 몬스터뿐이다. 웨이브 스포너(FirstEncounterSpawner3D)가 false로 둔다.
var records_death := true


## 사망 시점의 Enemy 정체성/전투 stat snapshot으로 DeathRecord를 생성한다.
## 각 Actor의 독립 source_uid(enemy_id)를 쓰므로 같은 type의 개체도 서로 다른
## 죽음으로 기록된다. temporary combat state(target/FSM/gate target)는 저장하지 않는다.
func _record_death() -> void:
	if not records_death:
		return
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


## ── 포탈에서 넘어오기(2026-11-16) ──
## 균열에서 막 나온 적: 어두운 보라 실루엣에서 EMERGE_SECONDS 동안 제 색으로 돌아온다(나온 자리에 보라 번쩍임).
const EMERGE_SECONDS := 0.6
const EMERGE_COLOR := Color(0.16, 0.06, 0.26)
var _emerge_left := 0.0


func emerge() -> void:
	_emerge_left = EMERGE_SECONDS
	_apply_emerge()
	if is_inside_tree():
		VFX.play("debuff_effect", global_position + Vector3.UP * 1.2, get_parent())


func is_emerging() -> bool:
	return _emerge_left > 0.0


func _apply_emerge() -> void:
	var k := 1.0 - clampf(_emerge_left / EMERGE_SECONDS, 0.0, 1.0)   # 0 = 막 나옴, 1 = 다 나옴
	_set_visual_tint(EMERGE_COLOR.lerp(Color.WHITE, k))


const CALM_SLICE := 3
## 마을(거점)에서 FAR_MARCH 넘게 떨어진 행군은 6틱에 한 번(초당 10번)만 판단한다.
const CALM_SLICE_FAR := 6
const FAR_MARCH := 150.0
var _far_march := false
## 사이 틱에 더 갈 수 있는 거리. 판단 틱에 '다음 길목 점·경유지까지 남은 거리'로 정하고, 부딪혀 속도가 깎였으면 0.
## - 길목 점을 지나쳐 버리면 판단 틱에 되돌아오느라 그 점 둘레를 맴돌며 멈췄다(서쪽 x=-890 근처).
## - 장애물(나무·바위·건물)에 부딪히는 중이면 매 틱 충돌 이동으로 비켜 간다.
var _fast_room := 0.0
## 직전 판단 틱에 무언가에 부딪혀 속도가 깎였는가. 그러면 사이 틱에도 충돌 이동(move_and_slide)만 하고 판단은 건너뛴다.
var _bumping := false
## 길 그물이 바뀐 뒤 아직 새 길을 못 받았는가(_on_navigation_map_changed).
var _nav_stale := false
var _slice := randi() % CALM_SLICE_FAR
var _slice_debt := 0.0


func _physics_process(delta: float) -> void:
	if not alive:
		return
	if _hit_flash_left > 0.0:
		_tick_hit_flash(delta)
	# 2026-12-01 속성 스킬 경직(ElementSkills3D.stun): 그동안 제자리.
	if has_meta("stun_until") and Time.get_ticks_msec() < int(get_meta("stun_until")):
		velocity = Vector3.ZERO
		Runes3D.Combat.tick(self, delta)
		if _specials != null:
			_specials.interrupt()
			_specials.tick(delta, false)
		if _monster_model != null:
			_update_visual_motion(delta)
		return
	# 2026-11-24 성능(동시 300마리 이상): 판단(표적 고르기·길찾기·공격)은 CALM_SLICE 틱에 한 번만(적마다 엇갈려, 초당 20번),
	# 사이 틱에는 직전 속도로 움직이기만 한다(공격 중이면 그대로 서 있음). 건너뛴 시간은 다음 판단 틱에 더해
	# 공격 간격·타이머가 그대로 유지된다(초당 피해 같음). 마을에서 멀리 떨어진 행군은 6틱에 한 번.
	# - 이동은 다음 길목 점·경유지까지 남은 거리(_fast_room) 안에서만: 지나쳐 버리면 그 점 둘레를 맴돌며 멈췄다.
	# - 부딪히는 중이면(_bumping) 사이 틱에도 충돌 이동, 아니면 자리만 옮긴다(충돌 계산 생략).
	# - 벽타기·무리·막 나온 적·맞아 번쩍이는 적은 매 틱 판단.
	var release := _return_fire_delay != null and state == EnemyState.ATTACK and _return_fire_delay.release_tick == Engine.get_physics_frames()
	if not release and (_specials == null or _specials.active == "") and _emerge_left <= 0.0 and _hit_flash_left <= 0.0 and _climber == null and pack == null \
			and (Engine.get_physics_frames() + _slice) % (CALM_SLICE_FAR if _far_march and state == EnemyState.MOVE else CALM_SLICE) != 0 \
			and (state != EnemyState.MOVE or _fast_room > 0.0):
		_slice_debt += delta
		if state == EnemyState.MOVE:
			if _bumping:
				move_and_slide()
				var real := get_real_velocity()
				_fast_room -= Vector2(real.x, real.z).length() * delta
			else:
				var step := Vector3(velocity.x, 0.0, velocity.z) * delta
				_fast_room -= step.length()
				global_position += step
		elif Vector2(velocity.x, velocity.z).length_squared() > 0.01:
			move_and_slide()
		return
	delta += _slice_debt
	_slice_debt = 0.0
	_far_march = is_instance_valid(_core_target) and WorldCoords3D.distance_xz(global_position, _core_target.global_position) > FAR_MARCH
	if _emerge_left > 0.0:
		_emerge_left = maxf(0.0, _emerge_left - delta)
		_apply_emerge()
	Runes3D.Combat.tick(self, delta)
	_attack_cd = maxf(0.0, _attack_cd - delta * (1.0 - float(get_meta("rune_state", {}).get("chill", 0))))
	_tick_role(delta)
	_tick_light(delta)
	if _specials != null and _specials.tick(delta, not release and not is_emerging()):
		return
	if _climber != null and _eclipse_rate > 0.0 and (_climber.phase in [WallClimber3D.Phase.CLIMB, WallClimber3D.Phase.TOP] or state != EnemyState.ATTACK) and _climber.tick(delta):
		_update_visual_motion(delta)
		return
	if _tick_pack(delta):
		_update_visual_motion(delta)
		return
	# 2026-11-24 성능: 길 그물이 다시 구워지면(건물 파괴 등) 모든 길찾기 에이전트가 다음 호출 때 한꺼번에 길을 새로 찾아
	# 300마리면 0.5초가량 멈췄다. 행군 중인 적은 길찾기 몫(REPATH_BUDGET)을 받을 때까지 에이전트를 건드리지 않고
	# 지금 속도로 (충돌하며) 계속 걷는다.
	if _nav_stale and state == EnemyState.MOVE:
		if not _take_repath_budget():
			move_and_slide()
			_fast_room = 0.0
			_update_visual_motion(delta)
			return
		_nav_stale = false
	match state:
		EnemyState.MOVE:
			_tick_move(delta)
		EnemyState.HOLD:
			_tick_hold(delta)
		EnemyState.ATTACK:
			_tick_attack(delta)
		EnemyState.GATE_ATTACK:
			_tick_gate_attack(delta)
		EnemyState.CORE_ATTACK:
			_tick_core_attack(delta)
		EnemyState.STRUCTURE_ATTACK:
			_tick_structure_attack(delta)
	_fast_room = 0.0
	if state == EnemyState.MOVE and not _nav_stale:
		var want := Vector2(velocity.x, velocity.z).length()
		var got := get_real_velocity()
		if want > 0.1:
			_bumping = Vector2(got.x, got.z).length() < want * 0.9
			# 길찾기 점은 에이전트가 PATH_DESIRED 안에 들면 다음 점으로 넘기고, 경유지·틈 출구는 REACH 안에 들어야 넘긴다.
			var room := WorldCoords3D.distance_xz(global_position, _nav_agent.get_next_path_position()) - NavigationPolicy3D.PATH_DESIRED_DISTANCE_UNITS
			if not _waypoints.is_empty():
				room = minf(room, WorldCoords3D.distance_xz(global_position, _waypoints[0]) - REACH_DISTANCE)
			if _gap_left > 0.0:
				room = minf(room, WorldCoords3D.distance_xz(global_position, _gap_exit) - REACH_DISTANCE)
			_fast_room = room - 0.1
	_update_visual_motion(delta)


## 2026-11-24 성능: 스프라이트 방향(8방향)·걷기 여부가 그대로면 애니메이션 갱신을 건너뛴다.
var _vis_key := -1


func _update_visual_motion(delta: float) -> void:
	var spd := Vector2(velocity.x, velocity.z).length()
	if _monster_model != null:
		var climb := 0.0
		if _climber != null and _climber.is_climbing():
			climb = minf(_climber.progress / 0.12, (1.0 - _climber.progress) / 0.30)
			climb = clampf(climb, 0.0, 1.0)
		_monster_model.queue_motion(delta, spd, climb)
		return
	if _walk_player != null:
		ActorModel3D.update_walk(_walk_player, spd, _model_height)
	if _sprite == null:
		return
	var key := (posmod(roundi(_visual.rotation.y / (TAU / 8.0)), 8) << 1) | (1 if spd > MonsterSprite3D.MOVE_THRESHOLD else 0)
	if key == _vis_key and _sprite.is_playing() and not String(_sprite.animation).begins_with("attack_"):
		return
	_vis_key = key
	MonsterSprite3D.update(_sprite, MercSprite3D.facing_from_yaw(_visual.rotation.y), spd)


func _tick_move(delta: float) -> void:
	# 공성병: 용병보다 건물·성벽을 먼저 노린다(붙어서 때리는 용병만 상대).
	if role == MonsterRoles3D.Role.SIEGE:
		var first := _find_siege_target(delta)
		if first != null:
			_structure_target = first
			state = EnemyState.STRUCTURE_ATTACK
			_show_intent("!", Color(1.0, 0.6, 0.15))
			return
	# 2026-11-23: 암살자는 밤에 근처의 타는 횃불대를 먼저 꺼뜨린다(어둠 속으로 숨어 들어온다).
	if role == MonsterRoles3D.Role.ASSASSIN:
		var torch := _snuff_target(delta)
		if torch != null:
			_structure_target = torch
			_has_nav_dest = false
			state = EnemyState.STRUCTURE_ATTACK
			_show_intent("!", Color(1.0, 0.8, 0.35))
			return
	# 2026-11-16 성능: 40유닛 안에 용병·닫힌 성문이 없는 '한가한 행군' 중에는 용병·성문 탐색을
	# CALM_SCAN(0.25초)마다만 한다. 이 거리 밖에서는 0.25초 안에 교전·성문 거리로 들어올 수 없어 행동은 같다.
	_calm_left -= delta
	_calm_check_left -= delta
	var calm := _calm_left > 0.0 and _hit_recent <= 0.0
	if not calm and _calm_check_left <= 0.0:
		# 교전 근처라 한가하지 않으면 한가함 확인도 CALM_SCAN마다만 다시 한다(그동안은 매 프레임 정상 탐색).
		_calm_check_left = CALM_SCAN * randf_range(0.8, 1.2)
		if _is_calm():
			_calm_left = _calm_check_left
	if calm:
		_tick_move_route(delta)
		return
	# 공격 range 안에 살아 있는 Mercenary가 있으면 교전을 우선한다(역할별로 고르는 법이 다르다).
	var merc := _pick_merc_target()
	if merc != null:
		if role == MonsterRoles3D.Role.ASSASSIN and merc != _target:
			_show_intent("!", Color(1.0, 0.2, 0.2))
		_target = merc
		state = EnemyState.ATTACK
		return
	# 가까운 CLOSED 성문이 있으면 정지해 공격한다(OPEN/BREACHED 성문은 통과).
	var gate := _find_closed_gate()
	if gate != null:
		_gate_target = gate
		state = EnemyState.GATE_ATTACK
		return
	var spill := _overflow_target(delta)
	if spill != null:
		_structure_target = spill
		_has_nav_dest = false
		state = EnemyState.STRUCTURE_ATTACK
		_show_intent("!", Color(1.0, 0.6, 0.15))
		return
	_tick_move_route(delta)


## 진격: 공성 대상 확인(자체 0.3초 주기) → 길목 → 거점. 한가한 행군 중에는 지나는 성문도 캐시한 값을 쓴다.
func _tick_move_route(delta: float) -> void:
	if is_instance_valid(_weight_shift):
		velocity = Vector3.ZERO
		return
	if _tick_gap_walk(delta):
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
		if _core_target.get_defense_distance(global_position) <= attack_range:
			state = EnemyState.CORE_ATTACK
			return
		dest = _core_target.get_defense_attack_point(global_position)
	var route_gate: Node3D = _route_gate_cache if _calm_left > 0.0 and is_instance_valid(_route_gate_cache) and _route_gate_cache.is_closed() else _find_route_gate(dest)
	# 향하던 성문이 방금 열리거나 부서졌다: 길 지도는 1초쯤 늦으므로 다른 문으로 돌아가지 말고 곧장 지나간다.
	if route_gate == null and is_instance_valid(_route_gate_cache) and _route_gate_cache.is_open() \
			and WorldCoords3D.distance_xz(global_position, _route_gate_cache.global_position) <= BREACH_GROUP_RADIUS:
		_start_gap_walk(_route_gate_cache)
		_route_gate_cache = null
		return
	_route_gate_cache = route_gate
	if route_gate != null:
		dest = route_gate.global_position
	# 성문으로 가는 길이어도 목책이 막고 있으면 부술지 판단한다.
	if _breach_check(dest, delta):
		return
	if not _move_towards(dest, delta):
		# BLOCKED/stuck: 남은 waypoint가 있으면 다음 목표로 bounded skip하고,
		# 최종 목표에 막힌 것이면 영구 재시도 없이 HOLD로 종료한다.
		if _waypoints.size() > 0 and _has_nav_dest and _nav_dest == _waypoints[0]:
			_waypoints.pop_front()
			return
		velocity = Vector3.ZERO
		state = EnemyState.HOLD


## 공통 지면 이동 step. 도달 시 true, 경로 소진(BLOCKED)/stuck 포기 시 false.
const REPATH_DISTANCE := 1.5
const REPATH_MIN_MS := 1000   # 2026-11-24 성능: 길 끝에 닿았는데 도착 못 했을 때 다시 찾는 간격(300ms → 1초)
const REPATH_FAR_SHARE := 0.2
const REPATH_GAP_MS := 150
## 길찾기는 물리 틱마다 모든 적을 합쳐 REPATH_BUDGET번까지만(길 그물 폴리곤 2.5만 개라 한 번에 약 1.4ms).
## 못 받은 적은 기존 길을 그대로 따라가다 다음 판단 틱에 다시 신청한다.
const REPATH_BUDGET := 3
static var _repath_tick := -1
static var _repath_used := 0


static func _take_repath_budget() -> bool:
	var tick := Engine.get_physics_frames()
	if tick != _repath_tick:
		_repath_tick = tick
		_repath_used = 0
	if _repath_used >= REPATH_BUDGET:
		return false
	_repath_used += 1
	return true
var _nav_query_ms := 0


const CALM_RADIUS := 40.0
const MARCH_BOOST := 1.5   # 2026-11-24 사용자: "적이 슈마허도 아니고 존나 빨리 온다" → 2.2에서 1.5(포탈→성벽 약 57초)
const CALM_SCAN := 0.25
var _calm_left := 0.0
var _calm_check_left := 0.0
var _route_gate_cache: Node3D = null


## 한가한 행군인가: CALM_RADIUS 안에 살아 있는 용병도, 닫힌 성문도 없다.
## (가장 넓은 교전 탐색은 암살자 HUNT_GIVE_UP 32유닛, 호위병은 동료 12 + 가로막기 7 = 19유닛)
func _is_calm() -> bool:
	var here := global_position
	for m in get_tree().get_nodes_in_group("mercenaries_3d"):
		var p: Vector3 = m.global_position
		var dx := here.x - p.x
		var dz := here.z - p.z
		if sqrt(dx * dx + dz * dz) <= CALM_RADIUS and m.get("alive") != false:
			return false
	for g in get_tree().get_nodes_in_group("gates_3d"):
		if is_instance_valid(g) and g.has_method("is_closed") and g.is_closed() 				and WorldCoords3D.distance_xz(global_position, g.global_position) <= CALM_RADIUS:
			return false
	return true


## Flight starts before the body clears the wall-climber height threshold.
func is_airborne() -> bool:
	return _specials != null and _specials.active == "Pounce" \
		and (_specials.descent != null or (_specials.elapsed > SPECIALS.Flight.LIFT and _specials.elapsed < SPECIALS.Flight.LAND))


## A saved encounter resumes on foot. Keep horizontal progress and the true floor.
func ground_position() -> Vector3:
	var p := global_position
	if is_airborne():
		p.y = _specials._origin.y
	return p


func is_eclipse_bound() -> bool:
	return _eclipse_rate <= 0.0


## 이속값을 덮어쓰지 않는다. 여러 봉합과 기존 감속이 끝나는 순서가 달라도 각자 해제된다.
func set_eclipse_rate(source: int, factor: float) -> void:
	if factor >= 1.0:
		_eclipse_rates.erase(source)
	else:
		_eclipse_rates[source] = maxf(0.0, factor)
	var next := 1.0
	for rate: float in _eclipse_rates.values():
		next = minf(next, rate)
	if next == _eclipse_rate:
		return
	if _eclipse_rate > 0.0:
		velocity *= next / _eclipse_rate
	_eclipse_rate = next
	_fast_room = 0.0


func _move_towards(dest: Vector3, delta: float) -> bool:
	if _eclipse_rate <= 0.0 or is_instance_valid(_weight_shift):
		velocity = Vector3.ZERO
		return true
	# 목적지가 조금씩 움직여도(쫓는 표적·건물 공격 지점) 매 프레임 다시 길찾기하지 않는다(2026-11-08 끊김 수정).
	# 2026-11-24 성능: 거점 공격 지점처럼 내 위치에 따라 조금씩 바뀌는 목적지 때문에 거의 매 판단마다 길을 새로 찾았다
	# (240마리 교전에서 판단 틱 시간의 절반). 멀리 있을 땐 남은 거리의 REPATH_FAR_SHARE보다 크게 바뀔 때만,
	# 그것도 REPATH_GAP_MS 간격 이상으로만 다시 찾는다. 가까워질수록 문턱이 작아져 도착 정확도는 같다.
	var now_ms := Time.get_ticks_msec()
	var need_path := not _has_nav_dest or (_nav_dest != dest and ((WorldCoords3D.distance_xz(_nav_dest, dest) > maxf(REPATH_DISTANCE, WorldCoords3D.distance_xz(global_position, dest) * REPATH_FAR_SHARE) and now_ms - _nav_query_ms >= REPATH_GAP_MS) 			or (_nav_agent.is_navigation_finished() and now_ms - _nav_query_ms >= REPATH_MIN_MS))) 
	if need_path and not _take_repath_budget():
		need_path = false
		if not _has_nav_dest:
			# 이번 틱 길찾기 몫을 못 받았고 따라갈 길도 아직 없다: 지금 속도로 움직이고 다음 판단 틱에 다시 신청.
			move_and_slide()
			return true
	if need_path:
		_nav_query_ms = Time.get_ticks_msec()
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
	# 2026-11-21 행군: 둘레에 용병·성문이 없는 한가한 행군 중에는 MARCH_BOOST배로 달려온다(포탈→성벽 85초 → 약 35초).
	# 무리(지휘관 pack)는 지휘관의 한가함을 함께 따른다(지휘관·무리원이 같이 빨라져 대열이 흩어지지 않는다).
	# 2026-11-23: 전에는 무리를 빼서, 마지막 고비의 트롤 무리가 새벽까지 전장에 닿지 못했다.
	var calm_lead: Node = pack.leader if pack != null and is_instance_valid(pack.leader) else self
	var speed := move_speed * (MARCH_BOOST if calm_lead.get("_calm_left") > 0.0 and calm_lead.get("_hit_recent") <= 0.0 else 1.0)
	velocity = NavigationPolicy3D.path_follow_velocity_xz(global_position, _nav_agent, speed * _eclipse_rate)
	_face_velocity(delta)
	move_and_slide()
	return true


const OPEN_GATE_PULL := 60.0


func _find_route_gate(dest: Vector3, closed_only := true) -> Node3D:
	var axis: Vector3 = ENTRY_AXES.get(direction, Vector3.ZERO)
	var nearest: Node3D = null
	var nearest_distance := INF
	var here_in := FortressLayout3D.inside_town(Vector2(global_position.x, global_position.z))
	var dest_in := FortressLayout3D.inside_town(Vector2(dest.x, dest.z))
	for candidate in get_tree().get_nodes_in_group("gates_3d"):
		var gate := candidate as Gate3D
		if gate == null:
			continue
		if gate.has_method("is_outside"):
			# 도시의 문: 가장 가까운 문으로 간다. 열렸거나 뚫린 문은 OPEN_GATE_PULL만큼 가깝게 친다.
			if dest_in and gate.is_outside(global_position, here_in) and not gate.is_outside(dest, true):
				var d := WorldCoords3D.distance_xz(global_position, gate.global_position) - (0.0 if gate.is_closed() else OPEN_GATE_PULL)
				if d < nearest_distance:
					nearest = gate
					nearest_distance = d
			continue
		if (closed_only and not gate.is_closed()) or gate.get_direction() != direction:
			continue
		if (global_position - gate.global_position).dot(axis) >= 0.0 or (dest - gate.global_position).dot(axis) <= 0.0:
			continue
		var distance := WorldCoords3D.distance_xz(global_position, gate.global_position)
		if distance < nearest_distance:
			nearest = gate
			nearest_distance = distance
	return null if closed_only and nearest != null and not (nearest as Gate3D).is_closed() else nearest


func _on_navigation_map_changed(map: RID) -> void:
	if map != _nav_agent.get_navigation_map():
		return
	_has_nav_dest = false
	_nav_stale = true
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
	var best_dist := attack_range
	var here := global_position
	for m in get_tree().get_nodes_in_group("mercenaries_3d"):
		var p: Vector3 = m.global_position
		var dx := here.x - p.x
		var dz := here.z - p.z
		var d := sqrt(dx * dx + dz * dz)
		# 근접은 사거리 밖의 용병을 고르지 않는다(원거리는 아래의 예외가 있어 끝까지 본다).
		if d > attack_range and attack_range <= ATTACK_RANGE:
			continue
		if m.get("alive") == false or not _can_hit(m):
			continue
		if d <= attack_range:
			d = maxf(0.0, d - TRAITS.lure(m, self))
		# 2026-11-23: 원거리는 성벽 위 용병을 먼저 노린다(같은 사거리 안이면 RANGED_WALL_BIAS만큼 가깝게 친다).
		if attack_range > ATTACK_RANGE and m.get("on_wall") == true:
			d = maxf(0.0, d - RANGED_WALL_BIAS)
		# 2026-11-23 사용자: 자기를 노리고 달려드는 용병은 무엇보다 먼저 쏜다(성 밖에 근접을 내보낼 이유).
		if attack_range > ATTACK_RANGE and _is_hunting_me(m):
			d = -1.0
		if d <= best_dist:
			# 원거리는 성벽·건물·성문 너머로 쏘지 않고, 대치 끝에 놓아준 표적은 잠시 다시 고르지 않는다.
			if attack_range > ATTACK_RANGE and (_ignored.has(m.get_instance_id()) or not _has_line_of_fire(m)):
				continue
			best_dist = d
			best = m
	return best


## 2026-11-21 성벽 위 유닛(on_wall)은 원거리 적만 노린다. 근접은 닿지 못한다(사다리병은 나중).
func _can_hit(m: Node) -> bool:
	# A grounded gargoyle must resume the gate assault instead of pursuing a
	# garrison member through the closed door after its approach flight.
	if _specials != null and sprite_look == "rift_gargoyle":
		return m.get("on_wall") != true and WorldCoords3D.distance_xz(global_position, m.global_position) <= MonsterRoles3D.HUNT_GIVE_UP \
			and _has_line_of_fire(m)
	return attack_range > ATTACK_RANGE or m.get("on_wall") != true


## 원거리 사선: 성벽·건물·성문이 가로막지 않는가.
func _has_line_of_fire(target: Node3D) -> bool:
	if not is_inside_tree():
		return true
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 1.2, target.global_position + Vector3.UP * 1.2,
		CollisionLayers3D.BUILDING | CollisionLayers3D.WALL | CollisionLayers3D.GATE)
	# 2026-11-23: 성벽 위 표적은 서 있는 구간 자체가 사선을 막지 않는다(성가퀴 위로 쏜다).
	var seg = target.get("_wall_segment")
	if target.get("on_wall") == true and seg != null and is_instance_valid(seg) and seg is CollisionObject3D:
		query.exclude = [(seg as CollisionObject3D).get_rid()]
	return space.intersect_ray(query).is_empty()


func pressure_target() -> Node3D:
	if not alive or is_queued_for_deletion() or not is_inside_tree() or state != EnemyState.ATTACK:
		return null
	if str(get_meta("tier", "common")) != "common" or is_in_group("ghosts_3d") or attack_range > ATTACK_RANGE or attack_range <= 0.0:
		return null
	if role not in [-1, MonsterRoles3D.Role.CHARGER, MonsterRoles3D.Role.ASSASSIN,
			MonsterRoles3D.Role.BERSERKER, MonsterRoles3D.Role.GUARD, MonsterRoles3D.Role.DISRUPTOR]:
		return null
	if on_wall or global_position.y > 2.0 or is_emerging() or is_instance_valid(_shadow_decoy):
		return null
	if _climber != null and _climber.phase in [WallClimber3D.Phase.CLIMB, WallClimber3D.Phase.TOP]:
		return null
	if _panic_left > 0.0 or (pack != null and pack.is_marching()) or ElementSkills3D.is_stunned(self):
		return null
	if _target_invalid() or not _target.is_inside_tree() or _target.is_queued_for_deletion() or not _target.is_in_group("mercenaries_3d"):
		return null
	if _target.get("alive") != true or _target.global_position.y > 2.0 or WorldCoords3D.distance_xz(global_position, _target.global_position) > attack_range:
		return null
	return _target as Node3D


## ATTACK에는 근접 추격과 실제 타격이 함께 들어 있다. 이동 중인 후열 추격만 허용한다.
func decoy_pursuit_target() -> Node3D:
	if not alive or is_queued_for_deletion() or state != EnemyState.ATTACK or _attack_cd > 0.0:
		return null
	if is_instance_valid(_shadow_decoy) or (_shadow_lock != null and _shadow_lock.time_left > 0.0):
		return null
	if str(get_meta("tier", "common")) != "common" or attack_range > ATTACK_RANGE:
		return null
	if role not in [MonsterRoles3D.Role.CHARGER, MonsterRoles3D.Role.ASSASSIN, MonsterRoles3D.Role.GUARD,
			MonsterRoles3D.Role.BERSERKER, MonsterRoles3D.Role.DISRUPTOR]:
		return null
	if _target_invalid() or not _target.is_in_group("mercenaries_3d") or _target.is_queued_for_deletion():
		return null
	if on_wall or global_position.y > 2.0 or _target.global_position.y > 2.0 or is_emerging():
		return null
	if _panic_left > 0.0 or _charge_left > 0.0 or (pack != null and pack.is_marching()):
		return null
	if _climber != null and _climber.phase in [WallClimber3D.Phase.CLIMB, WallClimber3D.Phase.TOP]:
		return null
	if has_meta("stun_until") and Time.get_ticks_msec() < int(get_meta("stun_until")):
		return null
	var data := _target.get("merc_data") as MercenaryData
	if data == null or not data.is_ranged():
		return null
	var to_prey: Vector3 = (_target.global_position - global_position).slide(Vector3.UP)
	var dist := to_prey.length()
	if dist <= attack_range or dist > decoy_chase_limit() or velocity.dot(to_prey) <= 0.0:
		return null
	return _target as Node3D


## 신기루 룬에 속을 수 있는가: 땅에서 용병을 노리고 싸우는 중이고, 다른 허상을 쫓지 않는다.
func can_be_lured() -> bool:
	return alive and state == EnemyState.ATTACK and not _target_invalid() and _target.is_in_group("mercenaries_3d") \
		and not is_instance_valid(_shadow_decoy) and not on_wall and not is_emerging() and (_specials == null or _specials.active == "") \
		and (_climber == null or not _climber.phase in [WallClimber3D.Phase.CLIMB, WallClimber3D.Phase.TOP])


func decoy_chase_limit() -> float:
	return MonsterRoles3D.HUNT_GIVE_UP if _chases() else (AGGRO_GIVE_UP if _aggro else 0.0)


## 원래 표적과 거점·경유지를 그대로 두고, 길찾기 목적지만 한 번씩 갱신한다.
func follow_shadow(decoy: Node3D, lockout: float) -> void:
	_shadow_decoy = decoy
	_shadow_lock = get_tree().create_timer(lockout, false, true)
	_has_nav_dest = false
	velocity = Vector3.ZERO


func release_shadow(decoy: Node3D) -> void:
	if _shadow_decoy == decoy:
		_shadow_decoy = null
		_has_nav_dest = false
		velocity = Vector3.ZERO


## 정지 상태에서 interval 단위로 target(Mercenary)을 공격한다. target이 죽거나
## attack range 밖으로 멀어지면 기존 접근(route)으로 복귀한다.
func _tick_attack(delta: float) -> void:
	if _is_ranged():
		_ranged_self_defense(delta)
	if _target_invalid():
		_target = null
		_aggro = false
		state = EnemyState.MOVE
		return
	if is_instance_valid(_shadow_decoy):
		# 허상에 겹치거나 공격하지 않고 근접 사거리에서 멈춘다.
		if WorldCoords3D.distance_xz(global_position, _shadow_decoy.global_position) <= attack_range:
			velocity = Vector3.ZERO
			return
		if _move_towards(_shadow_decoy.global_position, delta):
			return
		release_shadow(_shadow_decoy)
	var dist := WorldCoords3D.distance_xz(global_position, _target.global_position)
	if dist > attack_range:
		# 암살자·호위병은 표적을 쫓아간다(너무 멀어지면 포기). 나머지는 기존처럼 조금만 버틴다.
		if (_chases() and dist <= MonsterRoles3D.HUNT_GIVE_UP) or (_aggro and dist <= AGGRO_GIVE_UP):
			if is_instance_valid(_pressure_shift):
				# 밀리는 동안 역방향 추격 이동만 보류한다. 사거리 안의 공격과 공격 주기는 그대로 둔다.
				velocity = Vector3.ZERO
				_face_towards(_target.global_position, delta)
				return
			if not _move_towards(_target.global_position, delta):
				_target = null
				state = EnemyState.MOVE
			return
		if dist > attack_range * 1.5:
			_target = null
			state = EnemyState.MOVE
			return
	if _is_ranged() and _ranged_standoff(dist, delta):
		return
	velocity = Vector3.ZERO
	_face_towards(_target.global_position, delta)
	if _attack_cd <= 0.0:
		if _is_ranged():
			if role == MonsterRoles3D.Role.RANGED and _return_fire_delay != null and _return_fire_delay.defer_shot():
				return
			RangedSkills3D.shot(global_position + Vector3.UP * 1.2, _target.global_position + Vector3.UP, get_parent(), shot_color)
			if VoidSpace3D.veil_blocks(_target, global_position):   # 2026-12-06 셀레나 허수의 장막: 이 한 발은 지워진다
				attack_performed.emit(_target)
				_attack_cd = attack_interval
				return
		var hit_target: Node = _target
		var transfer := _uppercut
		if transfer != null and attack_damage > 0 and not _is_ranged() and role != MonsterRoles3D.Role.SIEGE:
			hit_target = transfer.take(self)
		var covered := hit_target != _target
		if hit_target.has_method("take_damage"):
			var melee := hit_target is MercenaryActor3D and not _is_ranged()
			var receipt := Callable()
			if role == MonsterRoles3D.Role.RANGED and hit_target is MercenaryActor3D:
				receipt = RETURN_FIRE.record.bind(self, hit_target)
			Runes3D.Combat.direct(Runes3D.Combat.action(self, false), hit_target, attack_damage,
					self if melee else null, receipt, self if hit_target is MercenaryActor3D and not melee and not receipt.is_valid() else null, self if receipt.is_valid() else null)
			if covered:
				transfer.react(self)
		if role == MonsterRoles3D.Role.SUPPORT:   # 2026-12-09 응시자: 맞은 용병은 잠시 받는 피해가 늘어난다
			hit_target.set_meta("exposed_until", Time.get_ticks_msec() + int(MonsterRoles3D.EXPOSE_SECONDS * 1000.0))
		attack_performed.emit(hit_target if covered else _target)
		_attack_cd = attack_interval


func _target_invalid() -> bool:
	if _target == null or not is_instance_valid(_target):
		return true
	if _target.get("alive") == false:
		return true
	return not _can_hit(_target)

func _tick_core_attack(delta: float) -> void:
	if not is_instance_valid(_core_target) or not _core_target.is_defense_target():
		velocity = Vector3.ZERO
		state = EnemyState.HOLD
		return
	var merc := _pick_merc_target()
	if merc != null:
		_target = merc
		state = EnemyState.ATTACK
		return
	if _core_target.get_defense_distance(global_position) > attack_range * 1.5:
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
	# 2026-11-16 성능: 다음 탐색 간격을 ±30% 흩어 한 웨이브가 같은 프레임에 일제히 훑지 않게 한다.
	# (첫 탐색은 바로 한다. 늦추면 공성병이 옆 용병부터 붙잡는다.)
	_siege_scan_cd = SIEGE_SCAN_INTERVAL * randf_range(0.7, 1.3)
	return SiegeTarget3D.nearest(get_tree(), global_position,
		MonsterRoles3D.SIEGE_SCAN if role == MonsterRoles3D.Role.SIEGE else SIEGE_SCAN_RANGE, _siege_skip)


## 공성 대상에 붙어 interval 단위로 공격한다. 용병이 오면 교전을 우선하고,
## 대상이 무너지거나 접근에 실패하면 진격(route)으로 돌아간다.
func _tick_structure_attack(delta: float) -> void:
	if is_instance_valid(_structure_target) and _structure_target.is_in_group(SiegeTarget3D.WALL_SEGMENT_GROUP) 			and SiegeTarget3D.is_destroyed(_structure_target):
		_start_gap_walk(_structure_target)
	if _structure_target == null or not SiegeTarget3D.is_target(_structure_target):
		_structure_target = null
		state = EnemyState.MOVE
		return
	var merc := _find_nearby_mercenary() if role != MonsterRoles3D.Role.SIEGE else null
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
		elif not moving or arrived or reach > _structure_reach_limit():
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
		var damage := roundi(attack_damage * siege_multiplier)
		var destroyed := ElementSkills3D.SIEGE_WEDGE.submit(self, target, damage) if has_meta(ElementSkills3D.SIEGE_WEDGE.MARK) else SiegeTarget3D.damage(target, damage)
		if destroyed:
			if target.is_in_group(SiegeTarget3D.WALL_SEGMENT_GROUP):
				_start_gap_walk(target)
			_structure_target = null
			_has_nav_dest = false
			state = EnemyState.MOVE


## 공성 대상까지 걸어가도 되는 최대 거리. 부수기로 정한 성벽 구간은 멀리서도 찾아간다.
func _structure_reach_limit() -> float:
	if is_instance_valid(_structure_target) and _structure_target.is_in_group(TorchPost3D.GROUP):
		return SNUFF_SCAN + 4.0
	if is_instance_valid(_structure_target) and _structure_target.is_in_group(SiegeTarget3D.WALL_SEGMENT_GROUP):
		return BREACH_SCAN + 6.0
	return (MonsterRoles3D.SIEGE_SCAN if role == MonsterRoles3D.Role.SIEGE else SIEGE_SCAN_RANGE) * 2.0


## ── 우회 vs 부수기 (2026-11-17) ──────────────────────────────
## 성벽으로 미로를 만들어도 무한정 돌게 되지 않는다. 길찾기 경로가 직선보다 많이 길면,
## 직선 앞을 막은 성벽 구간을 "부수는 시간(체력 ÷ 근처 무리의 공성 피해)"과 "돌아가는 시간"을 비교해 짧은 쪽을 고른다.
## 그래서 미로가 벌 수 있는 시간은 가장 얇은 벽 한 겹을 부수는 시간을 넘지 못한다.
const BREACH_CHECK := 1.0
const BREACH_MIN_DETOUR := 12.0
const BREACH_SCAN := 40.0
const BREACH_GROUP_RADIUS := 12.0
const BREACH_GROUP_MAX := 12
var _breach_cd := 0.0
## 벽을 뚫은 뒤에는 길찾기 맵이 다시 구워질 때까지(수 초) 기다리지 않고 구멍으로 곧장 걸어 나간다.
const GAP_WALK_SECONDS := 6.0
const GAP_EXIT := 6.0
var _gap_left := 0.0
var _gap_exit := Vector3.ZERO


## ── 2026-11-23 길 막힘 대응(사용자: 목책으로 막았을 때 적이 굳는다) ───────────
## 실험(성문 앞을 목책으로 완전히 막음): 길이 끊긴 적이 HOLD로 굳음 148회, 뚫은 구멍으로 걸어 나가다 막힘 128회, 무리원 끼임.
## - HOLD: HOLD_RETHINK마다 다시 판단. 거점 쪽 직선을 막는 성벽·목책이 있으면 부수러 가고, 없으면 가까운(거점 쪽) 구간을, 그것도 없으면 다시 길을 찾는다.
## - 구멍 통과(gap walk): GAP_STUCK초 동안 거의 못 움직이면 그만두고 길찾기로 돌아간다.
## - 무리원: 대형 자리로 PACK_STUCK초 넘게 못 가면 무리에서 빠져 혼자 움직인다.
const HOLD_RETHINK := 1.5
const HOLD_BLOCK_SCAN := 30.0
const GAP_STUCK := 1.0
const PACK_STUCK := 1.5
const PACK_STUCK_SAMPLES := 4
var _hold_cd := 0.0
var _gap_last := Vector3.INF
var _gap_still := 0.0
var _pack_anchor := Vector3.ZERO
var _pack_stuck_n := 0
var _pack_still := 0.0


func _tick_hold(delta: float) -> void:
	velocity = Vector3.ZERO
	if not is_instance_valid(_core_target) or not _core_target.is_defense_target():
		return
	_hold_cd -= delta
	if _hold_cd > 0.0:
		return
	_hold_cd = HOLD_RETHINK * randf_range(0.8, 1.2)
	var dest: Vector3 = _core_target.get_defense_attack_point(global_position)
	var wall := _blocking_wall(dest) if siege_enabled else null
	if wall == null and siege_enabled:
		wall = _nearest_blocker(dest)
	if wall != null:
		_structure_target = wall
		_siege_skip.erase(wall.get_instance_id())
		_has_nav_dest = false
		state = EnemyState.STRUCTURE_ATTACK
		_show_intent("!", Color(1.0, 0.6, 0.15))
		return
	_has_nav_dest = false
	state = EnemyState.MOVE


## 거점 쪽에 있는 가장 가까운 성벽·목책 구간(HOLD_BLOCK_SCAN 안).
func _nearest_blocker(dest: Vector3) -> Node3D:
	var to_core := WorldCoords3D.flatten(dest) - WorldCoords3D.flatten(global_position)
	var best: Node3D = null
	var best_d := HOLD_BLOCK_SCAN
	for seg in get_tree().get_nodes_in_group(SiegeTarget3D.WALL_SEGMENT_GROUP):
		var n := seg as Node3D
		if n == null or not n.is_inside_tree() or not SiegeTarget3D.is_target(n):
			continue
		var off := WorldCoords3D.flatten(n.global_position) - WorldCoords3D.flatten(global_position)
		if off.dot(to_core) <= 0.0:
			continue
		var d := WorldCoords3D.distance_xz(global_position, n.global_position)
		if d < best_d:
			best_d = d
			best = n
	return best


func _start_gap_walk(wall: Node3D) -> void:
	var center := WorldCoords3D.flatten(SiegeTarget3D.bounds(wall).get_center())
	var dir := center - WorldCoords3D.flatten(global_position)
	dir.y = 0.0
	if dir.length() < 0.1:
		return
	_gap_exit = wall.exit_point(global_position) if wall.has_method("exit_point") else center + dir.normalized() * GAP_EXIT
	_gap_left = GAP_WALK_SECONDS
	_structure_target = null
	_has_nav_dest = false
	state = EnemyState.MOVE


func _tick_gap_walk(delta: float) -> bool:
	if _gap_left <= 0.0:
		return false
	if _eclipse_rate <= 0.0:
		velocity = Vector3.ZERO
		return true
	_gap_left -= delta
	if _gap_last != Vector3.INF and global_position.distance_to(_gap_last) < 0.05:
		_gap_still += delta
		if _gap_still >= GAP_STUCK:
			_gap_left = 0.0
			_gap_still = 0.0
			_gap_last = Vector3.INF
			_has_nav_dest = false
			return false
	else:
		_gap_still = 0.0
	_gap_last = global_position
	if WorldCoords3D.distance_xz(global_position, _gap_exit) <= REACH_DISTANCE:
		_gap_left = 0.0
		_has_nav_dest = false
		return false
	velocity = NavigationPolicy3D.velocity_towards_xz(global_position, _gap_exit, move_speed * _eclipse_rate)
	_face_velocity(delta)
	move_and_slide()
	return true


func _breach_check(dest: Vector3, delta: float) -> bool:
	_breach_cd -= delta
	if _breach_cd > 0.0 or not siege_enabled:
		return false
	_breach_cd = BREACH_CHECK * randf_range(0.7, 1.3)
	if not _has_nav_dest or _nav_dest != dest:
		return false
	var straight := WorldCoords3D.distance_xz(global_position, dest)
	var walk := _remaining_path_length(dest)
	var detour := walk - straight
	if detour < FRONTAL_MIN_DETOUR:
		return false
	var front := _blocking_wall(dest)
	var wall: Node3D = null
	# 규칙 1: 성향 있는 몬스터는 바로 앞을 막은 목책을 돌아가지 않고 부순다.
	if front != null and _is_frontal_breaker() and SiegeTarget3D.is_palisade(front) and _last_block_dist <= FRONTAL_RANGE:
		wall = front
	else:
		# 근처 동료가 이미 부수는 구간이 있으면 같은 곳을 함께 부순다(무리가 흩어져 여러 곳을 긁지 않게).
		wall = _ally_breach_target()
		if wall == null:
			wall = front
		if wall == null:
			return false
		# 규칙 2: 돌아가는 틈에 줄이 서 있으면 기다리는 시간도 돌아가는 비용에 더한다.
		var queue_time := _gap_queue_time(wall)
		if detour < BREACH_MIN_DETOUR and queue_time < QUEUE_MIN_WAIT:
			return false
		var detour_time := detour / maxf(move_speed, 0.1) + queue_time
		var break_time := float(SiegeTarget3D.current_hp(wall)) / maxf(_group_siege_dps(), 0.1)
		if break_time >= detour_time:
			return false
	_structure_target = wall
	_has_nav_dest = false
	state = EnemyState.STRUCTURE_ATTACK
	_show_intent("!", Color(1.0, 0.6, 0.15))
	return true


## ── 2026-11-23 열린 목책도 부수는 선택지(사용자: 양쪽 길이 열려 있어도 "굳이" 부수는 적이 있어야 한다) ──
## 규칙 1: 공성병·광전사·지휘관·보스는 FRONTAL_RANGE 안에서 앞길을 막은 목책을 돌아가지 않는다.
## 규칙 2: 돌아가는 경로에서 목책에 가장 가까운 지점(=끝 틈)에 느리게 움직이는 적이 몰려 있으면
##        한 마리당 QUEUE_SEC_PER초를 기다리는 시간으로 더해 부수기와 비교한다.
const FRONTAL_RANGE := 10.0
const FRONTAL_MIN_DETOUR := 2.0
const QUEUE_RADIUS := 6.0
const QUEUE_SEC_PER := 0.6
const QUEUE_MIN_WAIT := 3.0
const QUEUE_PATH_SCAN := 40.0
var _last_block_dist := INF


func _is_frontal_breaker() -> bool:
	return role == MonsterRoles3D.Role.SIEGE or role == MonsterRoles3D.Role.BERSERKER \
		or role == MonsterRoles3D.Role.COMMANDER or role == MonsterRoles3D.Role.BOSS


## 돌아가는 틈 앞에서 기다려야 할 시간(초).
func _gap_queue_time(wall: Node3D) -> float:
	var path := _nav_agent.get_current_navigation_path()
	if path.is_empty():
		return 0.0
	var center := WorldCoords3D.flatten(SiegeTarget3D.bounds(wall).get_center())
	var i := clampi(_nav_agent.get_current_navigation_path_index(), 0, path.size() - 1)
	var gap := Vector3.INF
	var best := INF
	var walked := WorldCoords3D.distance_xz(global_position, path[i])
	for k in range(i, path.size()):
		if k > i:
			walked += WorldCoords3D.distance_xz(path[k - 1], path[k])
		if walked > QUEUE_PATH_SCAN:
			break
		var d := WorldCoords3D.distance_xz(path[k], center)
		if d < best:
			best = d
			gap = path[k]
	if gap == Vector3.INF:
		return 0.0
	var n := 0
	for e in EnemyGrid3D.near(get_tree(), gap, QUEUE_RADIUS):
		if e == self or not is_instance_valid(e) or e.get("alive") == false:
			continue
		if WorldCoords3D.distance_xz(gap, e.global_position) > QUEUE_RADIUS:
			continue
		var v: Vector3 = e.velocity
		if Vector2(v.x, v.z).length() < float(e.move_speed) * 0.4:
			n += 1
	return float(n) * QUEUE_SEC_PER


## ── 횃불 끄기 (2026-11-23) ──
## 암살자는 밤에 SNUFF_SCAN 안의 타는 횃불대를 노린다(가장 가까운 것). 꺼지면 다시 원래 일로 돌아간다.
const SNUFF_SCAN := 18.0
const SNUFF_CHECK := 0.5
var _snuff_cd := 0.0


func _snuff_target(delta: float) -> Node3D:
	if not siege_enabled or not is_instance_valid(_core_target):
		return null
	_snuff_cd -= delta
	if _snuff_cd > 0.0:
		return null
	_snuff_cd = SNUFF_CHECK * randf_range(0.8, 1.2)
	if not NightLight3D.is_night(get_tree()):
		return null
	var best: Node3D = null
	var best_d := SNUFF_SCAN
	for t in get_tree().get_nodes_in_group(TorchPost3D.GROUP):
		var torch := t as TorchPost3D
		if torch == null or not torch.is_burning() or _siege_skip.has(torch.get_instance_id()):
			continue
		var d := WorldCoords3D.distance_xz(global_position, torch.global_position)
		if d < best_d:
			best_d = d
			best = torch
	return best


## 남은 길찾기 경로 길이. 목적지에 닿지 못하는 경로(완전히 막힘)면 INF.
func _remaining_path_length(dest: Vector3) -> float:
	var path := _nav_agent.get_current_navigation_path()
	if path.is_empty():
		return INF
	if WorldCoords3D.distance_xz(path[path.size() - 1], dest) > 3.0:
		return INF
	var i := clampi(_nav_agent.get_current_navigation_path_index(), 0, path.size() - 1)
	var total := WorldCoords3D.distance_xz(global_position, path[i])
	for k in range(i, path.size() - 1):
		total += WorldCoords3D.distance_xz(path[k], path[k + 1])
	return total


## 근처(BREACH_SCAN 안) 동료가 부수고 있는 성벽 구간.
func _ally_breach_target() -> Node3D:
	for e in EnemyGrid3D.near(get_tree(), global_position, BREACH_SCAN):
		if e == self or not is_instance_valid(e) or e.get("alive") == false:
			continue
		var t: Node3D = e.get("_structure_target")
		if t == null or not is_instance_valid(t) or not t.is_in_group(SiegeTarget3D.WALL_SEGMENT_GROUP) or not SiegeTarget3D.is_target(t):
			continue
		if WorldCoords3D.distance_xz(global_position, e.global_position) <= BREACH_SCAN:
			return t
	return null


## 목적지 쪽 직선(BREACH_SCAN 안)을 막는 첫 성벽 구간. 다른 건물이 먼저 막으면 null.
func _blocking_wall(dest: Vector3) -> Node3D:
	var space := get_world_3d().direct_space_state
	var from := global_position + Vector3.UP * 1.0
	var to_dir := WorldCoords3D.flatten(dest) - WorldCoords3D.flatten(global_position)
	var to := from + to_dir.normalized() * minf(BREACH_SCAN, to_dir.length())
	var query := PhysicsRayQueryParameters3D.create(from, to, CollisionLayers3D.BUILDING)
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return null
	_last_block_dist = WorldCoords3D.distance_xz(global_position, hit.position)
	var node := hit.collider as Node3D
	while node != null and not node.is_in_group(SiegeTarget3D.WALL_SEGMENT_GROUP):
		node = node.get_parent() as Node3D
	if node == null or not SiegeTarget3D.is_target(node):
		return null
	return node


## 근처(BREACH_GROUP_RADIUS) 적 무리가 함께 벽을 때리는 초당 피해(최대 BREACH_GROUP_MAX마리).
func _group_siege_dps() -> float:
	var dps: Array[float] = []
	for e in EnemyGrid3D.near(get_tree(), global_position, BREACH_GROUP_RADIUS):
		if not is_instance_valid(e) or e.get("alive") == false:
			continue
		if WorldCoords3D.distance_xz(global_position, e.global_position) > BREACH_GROUP_RADIUS:
			continue
		dps.append(float(e.attack_damage) * float(e.siege_multiplier) / maxf(float(e.attack_interval), 0.1))
	dps.sort()
	dps.reverse()
	var total := 0.0
	for k in mini(dps.size(), BREACH_GROUP_MAX):
		total += dps[k]
	return total


func get_structure_target() -> Node3D:
	return _structure_target


func special_structure_target() -> Node3D:
	var target: Node3D
	match state:
		EnemyState.GATE_ATTACK:
			target = _gate_target as Node3D
		EnemyState.CORE_ATTACK:
			target = _core_target
		EnemyState.STRUCTURE_ATTACK:
			target = _structure_target
	return target if special_structure_distance(target) < INF else null


func special_structure_distance(target: Node3D) -> float:
	if not siege_enabled or not is_instance_valid(target) or target.is_queued_for_deletion():
		return INF
	if target == _gate_target and not _gate_invalid():
		var distance := WorldCoords3D.distance_xz(global_position, target.global_position)
		return distance if distance <= GATE_ATTACK_RANGE else INF
	if target == _core_target and target.is_defense_target():
		var distance: float = target.get_defense_distance(global_position)
		return distance if distance <= attack_range * 1.5 else INF
	if SiegeTarget3D.is_target(target):
		var distance := SiegeTarget3D.distance(target, global_position)
		return distance if distance <= ATTACK_RANGE else INF
	return INF


func hit_special_structure(target: Node3D, multiplier: float, hp_cap: float) -> void:
	if special_structure_distance(target) == INF:
		return
	var direct := target == _gate_target or target == _core_target
	var hp: int = target.max_hp if direct else SiegeTarget3D.max_hp(target)
	var base_damage := attack_damage * (1.0 if target == _core_target else siege_multiplier)
	var damage := mini(roundi(base_damage * multiplier), floori(hp * hp_cap))
	var contact := target.global_position if direct else SiegeTarget3D.attack_point(target, global_position)
	play_special_feedback("skill_earth", "ground_slam", Vector3(contact.x, global_position.y, contact.z))
	if direct:
		target.take_damage(damage)
	elif SiegeTarget3D.damage(target, damage):
		if target.is_in_group(SiegeTarget3D.WALL_SEGMENT_GROUP):
			_start_gap_walk(target)
		_structure_target = null
		_has_nav_dest = false
		state = EnemyState.MOVE


func begin_special_motion(id: String) -> void:
	if _monster_model != null:
		_monster_model.begin_special(id)


func update_special_motion(id: String, elapsed: float) -> void:
	if _monster_model != null:
		_monster_model.update_special(id, elapsed)


func end_special_motion() -> void:
	if is_instance_valid(_monster_model):
		_monster_model.end_special()
	_intent_left = 0.0
	if is_instance_valid(_intent):
		_intent.hide()


func play_special_feedback(sound: String, effect: String, at: Vector3) -> void:
	var audio := get_node_or_null("/root/AudioManager")
	if audio != null and not sound.is_empty():
		audio.play_id(sound, at)
	if not effect.is_empty():
		VFX.play(effect, at, get_parent())


func mark_special_phase_two(show_intent: bool) -> void:
	if _monster_model != null:
		_monster_model.phase_two = true
	if show_intent:
		show_special_intent("2단계", Color(1.0, 0.58, 0.47), 0.85)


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
			var damage := roundi(attack_damage * siege_multiplier)
			if has_meta(ElementSkills3D.SIEGE_WEDGE.MARK):
				ElementSkills3D.SIEGE_WEDGE.submit(self, _gate_target, damage)
			else:
				_gate_target.take_damage(damage)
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
	if _sprite != null and _hit_flash_left <= 0.0:
		_hit_flash_base_tint = _sprite.modulate
	var mat := _body_mesh.get_surface_override_material(0)
	if mat is StandardMaterial3D:
		(mat as StandardMaterial3D).emission_enabled = true
		(mat as StandardMaterial3D).emission = Color(0.9, 0.15, 0.1)
	ActorModel3D.set_flash(_visual, true)
	MonsterSprite3D.set_flash(_sprite, true)
	if _monster_model != null:
		_monster_model.set_flash(true)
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
		if _sprite != null:
			_sprite.modulate = _hit_flash_base_tint
		if _monster_model != null:
			_monster_model.set_flash(false)


## death visual placeholder(월드 제거 직전 1회). VIS 교체 지점.
func _apply_death_visual() -> void:
	_visual.visible = false


## 테스트/디버그용 현재 공격 중인 성문 조회.
func get_gate_target() -> Node:
	return _gate_target


# ── 역할 AI ──────────────────────────────────────────────

## 역할별 용병 표적 고르기. 역할이 없으면 기존(공격 거리 안의 가장 가까운 용병).
func _pick_merc_target() -> Node:
	match role:
		MonsterRoles3D.Role.ASSASSIN:
			# 넓게 살펴 원거리 정예·다친 용병을 고른다. 지금 쫓는 표적이 살아 있으면 계속 쫓는다.
			if not _target_invalid() and WorldCoords3D.distance_xz(global_position, _target.global_position) <= MonsterRoles3D.HUNT_GIVE_UP:
				return _target
			var best: Node = null
			var best_score := -INF
			for m in get_tree().get_nodes_in_group("mercenaries_3d"):
				if not is_instance_valid(m) or m.get("alive") == false or not _can_hit(m):
					continue
				if WorldCoords3D.distance_xz(global_position, m.global_position) > MonsterRoles3D.HUNT_RANGE:
					continue
				var score := MonsterRoles3D.hunt_score(m, global_position)
				if score > best_score:
					best_score = score
					best = m
			return best
		MonsterRoles3D.Role.GUARD:
			# 곁의 공성병·원거리 동료에게 다가오는 용병을 먼저 막는다.
			var ward := _guard_ward()
			if ward != null:
				var threat: Node = null
				var threat_dist := MonsterRoles3D.GUARD_INTERCEPT
				for m in get_tree().get_nodes_in_group("mercenaries_3d"):
					if not is_instance_valid(m) or m.get("alive") == false or not _can_hit(m):
						continue
					var d := WorldCoords3D.distance_xz(ward.global_position, m.global_position)
					if d <= threat_dist:
						threat_dist = d
						threat = m
				if threat != null:
					return threat
	var close := _find_nearby_mercenary()
	if close != null:
		return close
	return _aggro_mercenary()


## ── 2026-11-23 적 AI 개선(사용자: "적 AI 먼저") ─────────────────────
## 관찰(tools/ai_audit.gd): 적은 시간의 95%+를 행군만 하고 용병 공격은 0~2%. 붙어 있는 용병만 쳐서 성 밖 아군을 지나쳤다.
## - 근접(공성병·벽타기 제외)은 AGGRO_RADIUS 안에서 시야가 트인(성벽·성문·건물 너머가 아닌) 용병에게 달려든다.
##   쫓다가 AGGRO_GIVE_UP보다 멀어지면 놓는다.
const AGGRO_RADIUS := 8.0
## 성문 앞이 붐비면(OVERFLOW_CROWD마리 이상) 성문에 못 붙은 적은 가까운 성벽·목책 구간(OVERFLOW_SCAN 안, 바깥쪽)을 부순다.
## 성문 한 곳만 막으면 되던 것을 성벽 전체로 압박을 넓힌다.
const OVERFLOW_GATE_NEAR := 18.0
const OVERFLOW_CROWD_RADIUS := 10.0
const OVERFLOW_CROWD := 8
const OVERFLOW_SCAN := 30.0
const OVERFLOW_CHECK := 1.0
var _overflow_cd := 0.0
const RANGED_WALL_BIAS := 4.0
const AGGRO_GIVE_UP := 14.0
var _aggro := false


## 문짝과 문 앞(front) 중 가까운 쪽까지의 거리.
static func _gate_distance(p: Vector3, gate: Node3D) -> float:
	var d := WorldCoords3D.distance_xz(p, gate.global_position)
	return minf(d, WorldCoords3D.distance_xz(p, gate.front())) if gate.has_method("front") else d


func _overflow_target(delta: float) -> Node3D:
	_overflow_cd -= delta
	if _overflow_cd > 0.0 or not siege_enabled or can_climb:
		return null
	_overflow_cd = OVERFLOW_CHECK * randf_range(0.7, 1.3)
	var gate: Node3D = null
	for g in get_tree().get_nodes_in_group("gates_3d"):
		if is_instance_valid(g) and g.has_method("is_closed") and g.is_closed() and _gate_distance(global_position, g) <= OVERFLOW_GATE_NEAR:
			gate = g
			break
	if gate == null:
		return null
	var crowd := 0
	# 문루가 깊은 성문은 통로 안(문짝)과 통로 앞 어느 쪽이든 붐비면 된다.
	var reach := OVERFLOW_CROWD_RADIUS + (WorldCoords3D.distance_xz(gate.front(), gate.global_position) if gate.has_method("front") else 0.0)
	for e in EnemyGrid3D.near(get_tree(), gate.global_position, reach):
		if is_instance_valid(e) and e.get("alive") != false and _gate_distance(e.global_position, gate) <= OVERFLOW_CROWD_RADIUS:
			crowd += 1
	if crowd < OVERFLOW_CROWD:
		return null
	var cands := []
	for seg in get_tree().get_nodes_in_group(SiegeTarget3D.WALL_SEGMENT_GROUP):
		var n := seg as Node3D
		if n == null or not n.is_inside_tree() or not SiegeTarget3D.is_target(n):
			continue
		var d := WorldCoords3D.distance_xz(global_position, n.global_position)
		if d > OVERFLOW_SCAN:
			continue
		var out := -n.global_transform.basis.z
		if (global_position - n.global_position).dot(out) < 0.5:
			continue
		cands.append([d, n])
	if cands.is_empty():
		return null
	cands.sort_custom(func(a, b): return a[0] < b[0])
	return cands[randi() % mini(3, cands.size())][1]


## 나를 표적으로 잡은 용병인가(쫓아오거나 때리는 중).
func _is_hunting_me(m: Node) -> bool:
	return m.has_method("get_target") and m.get_target() == self


## 원거리: 다른 표적을 쏘는 중에도 나를 노리고 달려드는 용병이 사거리에 들어오면 그쪽으로 바꾼다.
const SELF_DEFENSE_CHECK := 0.4
var _self_defense_cd := 0.0


func _ranged_self_defense(delta: float) -> void:
	_self_defense_cd -= delta
	if _self_defense_cd > 0.0:
		return
	_self_defense_cd = SELF_DEFENSE_CHECK
	if not _target_invalid() and _is_hunting_me(_target):
		return
	var best: Node = null
	var best_d := attack_range
	for m in get_tree().get_nodes_in_group("mercenaries_3d"):
		if not is_instance_valid(m) or m.get("alive") == false or not _is_hunting_me(m):
			continue
		var d := WorldCoords3D.distance_xz(global_position, m.global_position)
		if d <= best_d:
			best_d = d
			best = m
	if best != null:
		_target = best
		_ignored.erase(best.get_instance_id())
		_standoff_target = null


func _aggro_mercenary() -> Node:
	if attack_range > ATTACK_RANGE or role == MonsterRoles3D.Role.SIEGE or can_climb:
		return null
	var best: Node = null
	var best_d := AGGRO_RADIUS
	var here := global_position
	for m in get_tree().get_nodes_in_group("mercenaries_3d"):
		var p: Vector3 = m.global_position
		var dx := here.x - p.x
		var dz := here.z - p.z
		var d := sqrt(dx * dx + dz * dz)
		if d >= AGGRO_RADIUS + TRAITS.LURE_MAX or m.get("alive") == false or not _can_hit(m):
			continue
		d -= TRAITS.lure(m, self)
		if d < best_d and _has_line_of_fire(m):
			best_d = d
			best = m
	_aggro = best != null
	return best


## 호위병이 지킬 동료: GUARD_WARD_RANGE 안의 가장 가까운 공성병·원거리.
func _guard_ward() -> Node3D:
	var best: Node3D = null
	var best_dist := MonsterRoles3D.GUARD_WARD_RANGE
	for e in EnemyGrid3D.near(get_tree(), global_position, MonsterRoles3D.GUARD_WARD_RANGE):
		if e == self or not is_instance_valid(e) or not e.alive:
			continue
		if e.role != MonsterRoles3D.Role.SIEGE and not e._is_ranged():
			continue
		var d := WorldCoords3D.distance_xz(global_position, e.global_position)
		if d <= best_dist:
			best_dist = d
			best = e
	return best


## 원거리 대치 판정. 표적이 가려졌거나 STANDOFF_LIMIT 동안 다가오지 않으면 놓아주고 진격한다(true).
func _ranged_standoff(dist: float, delta: float) -> bool:
	if _standoff_target != _target:
		_standoff_target = _target
		_standoff = 0.0
		_standoff_dist = dist
	# 표적이 다가오거나, 다른 적과 싸우느라 바쁘면 대치가 아니다.
	var busy: bool = _target.has_method("get_target") and is_instance_valid(_target.get_target()) and _target.get_target() != self
	if dist < _standoff_dist - 1.0 or busy:
		_standoff_dist = minf(_standoff_dist, dist)
		_standoff = 0.0
	else:
		_standoff += delta
	if _standoff < STANDOFF_LIMIT and _has_line_of_fire(_target):
		return false
	_ignored[_target.get_instance_id()] = STANDOFF_IGNORE
	_target = null
	_standoff_target = null
	state = EnemyState.MOVE
	return true


## 멀리서 쏘는 역할(원거리·지원병): 대치·자기방어·탄 그림을 같이 쓴다.
func _is_ranged() -> bool:
	return role == MonsterRoles3D.Role.RANGED or role == MonsterRoles3D.Role.SUPPORT


## 2026-12-09 떠도는 망령·종지기 공포 오라: 반경 안 용병의 공격력을 잠깐 떨어뜨린다(판단 틱마다 갱신, 벗어나면 곧 풀림).
func _dread_aura(radius: float) -> void:
	var until := Time.get_ticks_msec() + int(MonsterRoles3D.DREAD_HOLD * 1000.0)
	for m in get_tree().get_nodes_in_group("mercenaries_3d"):
		if is_instance_valid(m) and m.get("alive") != false 				and WorldCoords3D.distance_xz(global_position, m.global_position) <= radius:
			m.set_meta("dread_until", maxi(until, int(m.get_meta("dread_until", 0))))


func _chases() -> bool:
	return role == MonsterRoles3D.Role.ASSASSIN or role == MonsterRoles3D.Role.GUARD


## 광전사 분노와 의도 표시 수명, 원거리 무시 목록.
func _tick_role(delta: float) -> void:
	for id in _ignored.keys():
		_ignored[id] -= delta
		if _ignored[id] <= 0.0:
			_ignored.erase(id)
	if _intent != null and _intent_left > 0.0:
		_intent_left -= delta
		if _intent_left <= 0.0:
			_intent.visible = false
	_hit_recent = maxf(0.0, _hit_recent - delta)
	# 역할·무리가 없는 적(기존 fixture·던전)은 능력치를 건드리지 않는다.
	if role < 0 and pack == null:
		if get_meta("rune_state", {}).has("weaken") or has_meta("rune_base_damage"):
			var original := int(get_meta("rune_base_damage", attack_damage))
			if get_meta("rune_state", {}).has("weaken"):
				set_meta("rune_base_damage", original)
				attack_damage = maxi(1, roundi(original * (1.0 - float(get_meta("rune_state").weaken))))
			else:
				attack_damage = original
				remove_meta("rune_base_damage")
		return
	var dread := MonsterRoles3D.dread_radius(role, sprite_look)
	if dread > 0.0:
		_dread_aura(dread)
	_apply_role_rates(delta)


func _apply_role_rates(delta: float) -> void:
	if _base_speed < 0.0:
		_base_speed = move_speed
		_base_damage = attack_damage
		_base_interval = attack_interval
	var ms := 1.0
	var md := 1.0
	var mi := 1.0
	var r := 0.0
	if role == MonsterRoles3D.Role.BERSERKER:
		r = MonsterRoles3D.rage(float(current_hp) / maxf(1.0, float(max_hp)))
		ms *= lerpf(1.0, MonsterRoles3D.RAGE_MAX.speed, r)
		md *= lerpf(1.0, MonsterRoles3D.RAGE_MAX.damage, r)
		mi *= lerpf(1.0, MonsterRoles3D.RAGE_MAX.interval, r)
		if r > 0.0 and not _enraged:
			_enraged = true
			_show_intent("!!", Color(1.0, 0.25, 0.1), 2.0)
			if _monster_model != null:
				_monster_model.play_enrage(attack_interval)
	if _charge_left > 0.0:
		_charge_left -= delta
		ms *= _charge_speed
		md *= _charge_damage
	if _panic_left > 0.0:
		_panic_left -= delta
		ms *= MonsterPack3D.PANIC_SPEED
		mi *= MonsterPack3D.PANIC_INTERVAL
		if _panic_left <= 0.0:
			_fleeing = false
			_has_nav_dest = false
			if state == EnemyState.HOLD:
				state = EnemyState.MOVE
	# 마법사 서리 감옥 둔화(RangedSkills3D._slow)도 함께 곱한다.
	if has_meta("base_move_speed"):
		ms *= float(get_meta("slow_factor", 0.5))
	move_speed = _base_speed * ms
	attack_damage = maxi(1, int(round(_base_damage * md * (1.0 - float(get_meta("rune_state", {}).get("weaken", 0))))))
	attack_interval = _base_interval * mi
	if (_sprite != null or _monster_model != null or _has_figure()) and _hit_flash_left <= 0.0 and _emerge_left <= 0.0:
		if _panic_left > 0.0:
			_set_visual_tint(Color(0.7, 0.7, 0.85) * _dark_tint())
		elif _charge_left > 0.0:
			_set_visual_tint(Color(1.0, 0.92, 0.7) * _dark_tint())
		else:
			_set_visual_tint(Color(1.0, 1.0 - r * 0.55, 1.0 - r * 0.55) * _dark_tint())


## ── 밤 어둠 (2026-11-23, NightLight3D) ──
## 불빛 밖의 적은 어둡게 흐려지고 발밑 표시가 꺼진다. lit는 아군 원거리 사거리 판단에도 쓴다.
const LIGHT_CHECK := 0.25
const DARK_TINT := Color(0.66, 0.64, 0.76)   # 2026-11-24 사용자: "맵은 밝은데 적만 존나 검은색" → 0.26에서 살짝 어둡게만
var lit := true
var _night := false
var _light_cd := 0.0
var _shade := 1.0
var _marker: Node3D = null


func _tick_light(delta: float) -> void:
	_light_cd -= delta
	if _light_cd <= 0.0:
		_light_cd = LIGHT_CHECK * randf_range(0.8, 1.2)
		_night = NightLight3D.is_night(get_tree())
		lit = not _night or NightLight3D.lit_at(get_tree(), global_position)
		if _marker != null and is_instance_valid(_marker):
			_marker.visible = _night and lit
	_shade = move_toward(_shade, 1.0 if lit else 0.0, delta * 4.0)
	if _hit_flash_left <= 0.0 and _emerge_left <= 0.0 and role < 0 and pack == null:
		_set_visual_tint(_dark_tint())


func _set_visual_tint(tint: Color) -> void:
	if _monster_model != null:
		_monster_model.set_tint(tint)
	elif _sprite != null:
		_sprite.modulate = tint


func _dark_tint() -> Color:
	return Color.WHITE.lerp(DARK_TINT, 1.0 - _shade)


func is_enraged() -> bool:
	return _enraged


## 머리 위에 잠깐 뜨는 의도 표시(암살자 표적 포착·공성 개시·광전사 분노).
func _show_intent(text: String, color: Color, seconds := 1.2, compact := false) -> void:
	if _intent == null:
		_intent = Label3D.new()
		_intent.name = "Intent"
		_intent.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		# 픽셀 렌더 후처리(PixelView3D 외곽선 패스)는 불투명 패스만 읽으므로 반투명 대신 알파 컷으로 그린다.
		_intent.alpha_cut = Label3D.ALPHA_CUT_DISCARD

		_intent.fixed_size = false
		_intent.font_size = 48
		_intent.outline_size = 10
		_intent.outline_modulate = Color(0.05, 0.03, 0.02)
		add_child(_intent)
	_intent.pixel_size = 0.026 if compact else 0.06
	_intent.position = Vector3.UP * (_sprite_height() + 1.0) if compact else Vector3(0, 3.0, -_sprite_height() - 0.6)
	_intent.text = text
	_intent.modulate = color
	_intent.visible = true
	_intent_left = seconds


func show_special_intent(text: String, color: Color, seconds: float) -> void:
	_show_intent(text, color, seconds, true)


func get_intent_text() -> String:
	return _intent.text if _intent != null and _intent.visible else ""


# ── 집단 전술 ────────────────────────────────────────────

## 무리 행동. 이번 프레임을 무리 쪽에서 처리했으면 true(평소 상태 처리를 건너뛴다).
func _tick_pack(delta: float) -> bool:
	# 혼란 중 달아나는 몬스터: 들어온 방향 반대로 FLEE_DISTANCE만큼 물러난다.
	if _panic_left > 0.0 and _fleeing:
		_target = null
		if not _move_towards(_flee_point, delta):
			velocity = Vector3.ZERO
		return true
	if pack == null or not pack.is_marching():
		return false
	if pack_slot < 0:
		return _tick_pack_leader(delta)
	return _tick_pack_member(delta)


## 지휘관: 평소처럼 길을 따라가다가 집결 지점에서 멈춰 무리를 기다린다.
func _tick_pack_leader(delta: float) -> bool:
	var engaged := state == EnemyState.ATTACK or _hit_recent > 0.0
	pack.tick_leader(delta, _near_rally_point(), engaged)
	if pack.stage == MonsterPack3D.Stage.RALLY and state == EnemyState.MOVE:
		var merc := _find_nearby_mercenary()
		if merc != null:
			_target = merc
			state = EnemyState.ATTACK
			return false
		velocity = Vector3.ZERO
		return true
	return false


## 무리: 지휘관 뒤 대형 자리로 따라간다. 공격 거리 안에 들어온 용병만 상대한다.
func _tick_pack_member(delta: float) -> bool:
	if state == EnemyState.ATTACK:
		return false
	var merc := _find_nearby_mercenary()
	if merc != null:
		_target = merc
		state = EnemyState.ATTACK
		return false
	# 봉합 중에도 사거리 안의 공격은 허용하되, 정지한 시간을 대형 이탈 판정에 더하지 않는다.
	if is_eclipse_bound():
		velocity = Vector3.ZERO
		return true
	var spot := pack.formation_point(pack_slot)
	if spot == Vector3.INF:
		return false
	# 지휘관이 지난 길목은 나도 지난 것으로 친다(무리가 깨진 뒤 출현 지점까지 되돌아가지 않게).
	while _waypoints.size() > pack.leader._waypoints.size():
		_waypoints.pop_front()
		_has_nav_dest = false
	state = EnemyState.MOVE
	if WorldCoords3D.distance_xz(global_position, spot) <= 1.0:
		velocity = Vector3.ZERO
		_face_towards(global_position + pack.leader.get_march_forward(), delta)
		return true
	# 대형 자리는 매 프레임 조금씩 움직이므로, 길찾기 목적지는 2.5유닛 넘게 벗어났을 때만 바꾼다
	# (매 프레임 바꾸면 경로 계산이 끝나기 전에 막힘 판정이 나서 제자리에 선다).
	if _follow_dest == Vector3.INF or WorldCoords3D.distance_xz(spot, _follow_dest) > 2.5:
		_follow_dest = spot
	if not _move_towards(_follow_dest, delta):
		# 길찾기가 실패하면 그 자리로 곧장 걸어간다(행군로는 트인 길이다).
		_has_nav_dest = false
		var to := spot - global_position
		to.y = 0.0
		velocity = to.normalized() * move_speed * _eclipse_rate
		_face_velocity(delta)
		move_and_slide()
	# 대형 자리로 못 가고 끼어 있으면(좁은 틈·목책) 무리에서 빠져 혼자 움직인다.
	# 간격 유지로 매 프레임 조금씩 밀리므로 0.5초 간격 표본으로 본다: 연속 PACK_STUCK_SAMPLES번 0.3 미만 이동 + 자리에서 3 넘게 떨어짐 → 끼임.
	_pack_still += delta
	if _pack_still >= 0.5:
		_pack_still = 0.0
		if WorldCoords3D.distance_xz(global_position, _pack_anchor) < 0.3 and WorldCoords3D.distance_xz(global_position, spot) > 3.0:
			_pack_stuck_n += 1
		else:
			_pack_stuck_n = 0
		_pack_anchor = global_position
		if _pack_stuck_n >= PACK_STUCK_SAMPLES:
			pack.members.erase(self)
			pack = null
			pack_slot = -1
			_pack_stuck_n = 0
			_has_nav_dest = false
			return false
	return true


## 집결 지점: 밖에서 본 닫힌 성문 RALLY_DIST 앞, 성문이 없으면 거점 RALLY_DIST + 10 앞.
func _near_rally_point() -> bool:
	for g in get_tree().get_nodes_in_group("gates_3d"):
		if not is_instance_valid(g) or not g.has_method("is_closed") or not g.is_closed():
			continue
		var at: Vector3 = g.global_position
		if g.has_method("front"):
			if not g.is_outside(global_position, FortressLayout3D.inside_town(Vector2(global_position.x, global_position.z))):
				continue
			at = g.front()
		elif g.has_method("get_direction") and g.get_direction() != direction:
			continue
		if WorldCoords3D.distance_xz(global_position, at) <= MonsterPack3D.RALLY_DIST:
			return true
	if is_instance_valid(_core_target) and _core_target.has_method("get_defense_distance"):
		return _core_target.get_defense_distance(global_position) <= MonsterPack3D.RALLY_DIST + 10.0
	return false


## 행군 방향(XZ 단위 벡터): 움직이는 중이면 속도 방향, 아니면 다음 목적지 쪽, 그것도 없으면 진입 방향.
func get_march_forward() -> Vector3:
	var v := Vector3(velocity.x, 0.0, velocity.z)
	if v.length_squared() > 0.01:
		return v.normalized()
	var to := _current_dest() - global_position
	to.y = 0.0
	if _has_final and to.length_squared() > 0.01:
		return to.normalized()
	return ENTRY_AXES.get(direction, Vector3.FORWARD)


func start_charge(seconds: float, speed_mult: float, damage_mult: float) -> void:
	if not alive:
		return
	_charge_left = seconds
	_charge_speed = speed_mult
	_charge_damage = damage_mult
	_has_nav_dest = false
	if state == EnemyState.HOLD:
		state = EnemyState.MOVE


func start_panic(seconds: float, flee: bool) -> void:
	if not alive:
		return
	_panic_left = seconds
	_fleeing = flee
	_flee_point = global_position - ENTRY_AXES.get(direction, Vector3.ZERO) * FLEE_DISTANCE
	_charge_left = 0.0
	_has_nav_dest = false
	if flee:
		_target = null
		state = EnemyState.MOVE
	_show_intent("?", Color(0.75, 0.78, 0.9), seconds)


func end_charge() -> void:
	if not is_charging():
		return
	_charge_left = 0.0
	_charge_speed = 1.0
	_charge_damage = 1.0
	if _base_speed >= 0.0:
		var prior := move_speed
		_apply_role_rates(0.0)
		if prior > 0.0:
			velocity *= move_speed / prior
	_fast_room = 0.0


func is_charging() -> bool:
	return _charge_left > 0.0


func is_panicked() -> bool:
	return _panic_left > 0.0


func is_fleeing() -> bool:
	return _panic_left > 0.0 and _fleeing


func show_pack_intent(text: String, color: Color, seconds: float) -> void:
	_show_intent(text, color, seconds)


## 돌격 함성: 지휘관 발밑 충격파(무리는 몸빛이 따뜻해지는 것으로 표시).
func play_war_cry() -> void:
	if not is_inside_tree():
		return
	VFX.play("ground_slam", global_position + Vector3.UP * 0.3, get_parent())


func arm_pack_special(source_pack: MonsterPack3D) -> bool:
	if _specials == null or sprite_look != "giant_troll":
		return false
	_specials.arm_pack(source_pack)
	return true


## 화면에 보이는 몸 높이(유닛). 카메라가 거의 내려다봐서 스프라이트 키가 화면 위쪽(-Z)으로 뻗는다.
func _sprite_height() -> float:
	if _sprite != null and _sprite.sprite_frames != null:
		var tex := _sprite.sprite_frames.get_frame_texture(_sprite.animation, 0)
		if tex != null:
			return tex.get_height() * _sprite.pixel_size * _visual.scale.y * 0.85
	return _model_height
