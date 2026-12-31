extends CharacterBody3D
class_name MercenaryActor3D

const VFX = preload("res://scripts/vfx_player_3d.gd")
const SKILL_FX := preload("res://scripts/vfx/skill_playback.gd")
const FIXED_SHOT := preload("res://scripts/fixed_shot_3d.gd")
const SNARE_AIM := preload("res://scripts/path_snare_aim_3d.gd")
const RETURN_FIRE := preload("res://scripts/return_fire_3d.gd")
const PRESSURE := preload("res://scripts/pressure_reversal_3d.gd")
const FRACTURE := preload("res://scripts/weakness_fracture_3d.gd")
const LOW_SMOKE := preload("res://scripts/low_smoke_3d.gd")
const RETREAT_WEDGE := preload("res://scripts/retreat_wedge_3d.gd")
const SIDESTEP := preload("res://scripts/sidestep_thrust_3d.gd")
const IRON_STANDARD := preload("res://scripts/iron_standard_3d.gd")
const BRACE := preload("res://scripts/brace_strike_3d.gd")
const COVER := preload("res://scripts/cover_uppercut_3d.gd")
const WEIGHT_BREAK := preload("res://scripts/weight_break_3d.gd")
const LEGEND := preload("res://scripts/legendary_kits_3d.gd")
const VFX_PROFILES = preload("res://scripts/mercenary_vfx_profiles_3d.gd")
const TRAITS := preload("res://scripts/merc_traits_3d.gd")
const GATHER := preload("res://scripts/vfx/skill_gather.gd")

## TASK-3D-CMB-001-1 Mercenary Actor3D.
## 기존 mercenary_actor.gd(CharacterBody2D)의 자동전투 FSM을 3D Runtime으로 이전한
## 신규 파일이다. 기존 2D mercenary_actor.gd / mercenary.tscn은 LOCK 12에 따라
## reference로 유지되며 이 파일이 대신하는 것은 3D World에서의 전투뿐이다.
##
## NIGHT spawn 위치(지정 방어 구역 Gate 안쪽 Rally Space / fallback RallyPoint)를
## defense_point로 삼아, 지정 구역 근처의 살아 있는 Enemy를 deterministic priority로
## 자동 탐색(ACQUIRE_TARGET) → 추격(MOVE_TO_TARGET) → 공격(ATTACK)한다. 과도하게
## 멀리 추격하면 defense_point로 복귀(RETURN_TO_DEFENSE_ZONE)하고, target이 죽거나
## 사라지면 새 target을 탐색한다. Enemy의 공격으로 HP가 0이 되면 사망(DEAD) 처리해
## MercenaryData.alive=false, 그룹 제외, Death Ledger 기록 후 월드에서 제거한다.
## Player는 절대 target/damage 대상이 되지 않는다(enemies_3d 그룹만 탐색).
##
## 3D 이동 계약(Foundation 001-5):
##   - NavigationAgent3D + NavigationPolicy3D.configure_agent만 사용(개별 튜닝 금지).
##   - gameplay 거리/사거리 판정은 전부 WorldCoords3D.distance_xz(XZ 평면).
##   - 상수는 2D px 값 * WorldCoords3D.PX_TO_UNIT 환산 그대로다(밸런스 불변).
##   - 이동 종료 규약은 judge_path_status(MOVING/ARRIVED/BLOCKED) 단일 경로.
##     BLOCKED(부분 경로 소진) 또는 stuck guard 발동 시 추격을 bounded하게 포기한다.
##     BLOCKED된 target은 CHASE_RETRY_COOLDOWN 동안 재탐색에서 제외해
##     "unreachable target 영구 chase lock"을 방지한다(cooldown 만료 후 1회 재시도).
##
## TASK-015-4/-5 전술 명령(REGROUP/RETREAT/set_defense_zone/focus target)과
## 우선순위(FOCUS > defense zone 자동 전투 > REGROUP/RETREAT/DEAD)는 2D와 동일하다.
## TASK-016-3 lethal death에만 DeathRecord를 정확히 1회 기록하며, record 생성은
## die() 내부 단일 경로에서만 수행한다. DAY cleanup/despawn은 die()를 거치지 않으므로
## record가 생성되지 않는다. death_position은 DeathRecord 스키마(Vector2)를 유지하기
## 위해 world XZ를 logical 좌표로 역변환해 저장한다(2D ledger와 동일 좌표 공간).
##
## visual hook: attack_performed / hit_taken / death_started signal과 placeholder
## 표현(hit flash, facing yaw)만 이 파일이 소유한다. 실제 mesh/animation 교체는
## VIS 도메인 소유이며 Visual child만 교체하면 된다.

enum MercState {
	IDLE,
	ACQUIRE_TARGET,
	MOVE_TO_TARGET,
	ATTACK,
	RETURN_TO_DEFENSE_ZONE,
	REGROUP,
	RETREAT,
	DEAD,
	## 2026-11-06 림월드식 징집: 플레이어 명령을 따르는 상태(DEAD 뒤에 둬 기존 상태 번호를 지킨다).
	DRAFTED,
	## 2026-11-21 성벽 위(WallRampart3D): 자리에 서서 쏜다. 움직이지 않는다.
	ON_WALL,
}

## 2026-11-21: 26px(3.25) → 32px(4.0). 아군 간격 2.6·적과 간격 2.2 때문에 3.25 안에는 2~3명만 들어가 나머지가 맴돌기만 했다.
const ATTACK_RANGE := 32.0 * WorldCoords3D.PX_TO_UNIT
const CHASE_RETURN_DISTANCE := 180.0 * WorldCoords3D.PX_TO_UNIT
## 나를 노리는 적에게는 방어 구역 한계를 이만큼 더 늘려 반격한다(원거리 적이 한계 밖에서 일방적으로 쏘지 않게).
const RETALIATE_EXTRA := 10.0
## 2026-11-15: 방어 구역에서 멀어도 자기 둘레 이 거리 안의 적은 스스로 공격하러 간다(유닛).
const SIGHT_RANGE := 26.0
## 자기 둘레 적을 쫓을 때 방어 구역에서 벗어날 수 있는 최대 거리(유닛).
const SIGHT_LEASH := 48.0
const REACH_DISTANCE := 12.0 * WorldCoords3D.PX_TO_UNIT
const STUCK_TIMEOUT := 2.0
## focus 추격 중 목표에 도달하지 못하면(stuck) 영구 chase를 방지하기 위해
## 이 시간 동안 이동이 없으면 focus를 해제한다(2D와 동일 감각).
const FOCUS_STUCK_TIMEOUT := 2.0
## BLOCKED/unreachable target의 재탐색 제외 시간. cooldown 내에는 다른 target을
## 찾고, 없으면 IDLE로 유지한다(재추격 무한루프 금지).
const CHASE_RETRY_COOLDOWN := 2.5

var merc_data: MercenaryData = null
var current_hp: int = 0
var alive := true
var state: MercState = MercState.IDLE
var defense_point := Vector3.ZERO
## TASK-023-2 Global Morale Bonus Hook 승수. MoraleBonusHook이 총 사기로부터 유도해
## 적용한다(기본 1.0 = 보너스 없음). base stat(merc_data.attack_damage)은 절대
## 변조하지 않고 _get_attack_damage()에서 읽을 때만 곱한다(영구 변조 금지).
var morale_multiplier: float = 1.0
var expedition_attack_multiplier := 1.0
## 2026-11-17 버프 물약(원정 전투 시작 시): 공격력 배율, 받는 피해 배율.
var potion_attack_multiplier := 1.0
var potion_damage_taken_multiplier := 1.0
## 2026-12-24 밤 식사(night_prep_3d.gd feed): 마을에서 싸우는 그날 밤만. merc_data는 건드리지 않아 망령에게 옮겨 가지 않는다.
var meal_attack_multiplier := 1.0
var meal_damage_taken_multiplier := 1.0
var meal_effects := {}
const MealBenefits := preload("res://scripts/meal_benefits.gd")
## 2026-11-18 부대 전술(SquadTactics3D): 돌격 버프(이동·공격 배율, 남은 시간), 보호막(막을 피해량, 남은 시간).
var tactic_speed_multiplier := 1.0
var tactic_attack_multiplier := 1.0
var tactic_buff_left := 0.0
var tactic_shield := 0
var tactic_shield_left := 0.0
## 2026-11-18 룬: 작동하는 룬 효과 세기(Runes3D.effects_for). 정예·부대장은 본인 룬, 부대원은 부대장 룬의 절반.
var rune_fx := {}
## 2026-12-24 특성(merc_traits_3d.gd). 부대원은 비어 있다.
var traits := {}
var expedition_potion_use: Callable

signal attack_performed(target: Node)
signal hit_taken(amount: int)
signal death_started(mercenary: Node)

var _target: Node = null
var _attack_cd := 0.0
## 2026-12-01 속성 스킬: 스킬별 남은 쿨타임, 마지막으로 쓴 스킬 이름.
var _skill_cds := {}
var _fixed_aim: FIXED_SHOT.Aim
var _snare_aim: SNARE_AIM
var _return_aim: RETURN_FIRE
var _aim_interrupted := false
var _pressure: PRESSURE
var _weight_aim: WEIGHT_BREAK
var _brace_guard: BRACE
var _pressure_interrupted := false
var _post_order: Dictionary
var _wedge: RETREAT_WEDGE
var _smoke_aim: LOW_SMOKE
var _sidestep: SIDESTEP
var last_skill := ""
## 2026-12-16 검사 기술 동작 중 남은 초(SwordArts3D가 정한다). 그동안 AI가 위치·방향을 건드리지 않는다.
var art_lock := 0.0
var _stuck_timer := 0.0
var _last_move_pos := Vector3.ZERO
var _retreat_point := Vector3.ZERO
## 전술 Focus Target. 플레이어가 선택한 우선 target(살아 있는 Enemy).
var _focus_target: Node = null
var _focus_stuck_timer := 0.0
var _last_focus_pos := Vector3.ZERO
## 최근 도달 불가(BLOCKED/stuck)로 포기한 target과 cooldown. cooldown 중에는
## _resolve_priority_target이 이 target을 건너뛴다(focus는 예외 없이 해제).
var _unreachable_target: Node = null
var _unreachable_cooldown := 0.0
var _hit_flash_left := 0.0
## nav agent에 마지막으로 설정한 목적지. 바뀔 때만 대입 + 즉시 path 갱신한다.
## "미설정" 판정은 _has_nav_dest로 한다. 세계 원점(safe rally)도 유효한 목적지이므로
## Vector3.ZERO를 미설정 센티널로 쓰면 첫 이동 명령이 무시되어 RETREAT가 영구
## 정지한다(001-2 리뷰 버그).
var _nav_dest := Vector3.ZERO
var _has_nav_dest := false

## ── 징집 지휘 (UnitCommand3D, 2026-11-06 사용자 요청: 스타크래프트식 선택 + 림월드 수준 전투) ──
## 징집되면 스스로 쫓아다니지 않고 명령받은 자리를 지킨다.
## - 원거리(궁수·마법사): 자유 사격이 켜져 있으면 사거리 안의 적을 쏜다(서서 쏜다, 움직이며 쏘지 않는다).
## - 근접: 지정한 자리 둘레의 적을 상대하고, 적이 없으면 자리로 돌아온다.
## - 우클릭 적 = 그 적을 쫓아가 공격. 우클릭 땅 = 그 자리로 이동해 지킨다.
## 징집을 풀면 원래 방어 구역 자동 전투로 돌아간다.
var drafted := false
## 징집 이동의 도착 정밀도(유닛).
const DRAFT_PRECISION := 0.4
## 2026-11-21 사용자: '근처에 적이 있어도 잘 안 때린다'. 지킴(징집) 중인 근접 유닛은 자리에서 이 거리 안에 들어온 적에게
## 나가 싸우고, 적이 없으면 자리로 돌아온다(전에는 3.25 안에 붙은 적만 쳐서 대형 뒷줄은 구경만 했다).
const DRAFT_ENGAGE := 9.0
var _draft_arrived := true
var fire_at_will := true
var _order_target: Node = null
var _zone_point := Vector3.ZERO

## TASK-014-6 사망 처리에서 재사용(2D 계약 동일).
signal died(mercenary: Node)

## TASK-021-3: 이번 전투(밤)에서 Potion을 이미 소비했는지. alive Actor는 밤마다
## spawn되므로 이 flag는 전투 단위로 자연 리셋되어 동일 조건에서 multi-consume을
## 방지한다. pause/2x 무관하게 상태(trigger/HP)만으로 결정해 deterministic.
const Brews = preload("res://scripts/potion_reactions.gd")
var expedition_bottles: Array = []
var _potion_consumed := false
## PixelLab 8방향 스프라이트(시트가 없으면 null). model_look을 비우면 용병 id로 외형을 고른다.
var model_look := ""
var _vfx_look := ""
var _sprite: AnimatedSprite3D = null
const MORA_MODEL := "res://assets/production/ai_mercs/models/mora.glb"
var _mora_animation: AnimationPlayer
var _militia: MilitiaDisplay3D = null
var _model3d: MercModel3D = null   # 2026-12-19 Tripo 3D 용병(모델이 있는 외형만)
var _potion_service = null

@onready var _nav_agent: NavigationAgent3D = $NavigationAgent3D
@onready var _visual: Node3D = $Visual
@onready var _body_mesh: MeshInstance3D = $Visual/BodyVisual


func _ready() -> void:
	add_to_group("mercenaries_3d")
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	if merc_data != null:
		current_hp = merc_data.max_hp
		# 2026-11-23 원정 패널티 1 / 2026-11-24 부상 이어짐: 다친 체력 그대로 밤을 맞는다(MercCare3D).
		if merc_data.has_meta(MercCare3D.WOUND_HP):
			current_hp = clampi(int(merc_data.get_meta(MercCare3D.WOUND_HP)), 1, merc_data.max_hp)
	if defense_point == Vector3.ZERO:
		defense_point = global_position
	NavigationPolicy3D.configure_agent(_nav_agent)
	# hit flash가 인스턴스 단위로 동작하려면 scene 공유 material을 복제해 쓴다.
	_body_mesh.set_surface_override_material(
		0, _body_mesh.mesh.surface_get_material(0).duplicate())
	# 밤 전투 가독성: 어둠에서도 보이는 발밑 팀 색 원판(NIGHT에만 표시).
	TeamMarker3D.attach(self, TeamMarker3D.ALLY_COLOR)
	# 캡슐 placeholder 대신 도트 스프라이트(캡슐은 숨김, 계약 유지). 시트가 없으면 기존 low-poly 용병.
	var look: String = model_look if model_look != "" else MercSprite3D.look_for(merc_data.id if merc_data != null else String(name))
	_vfx_look = look
	_militia = MilitiaDisplay3D.attach(_visual, _body_mesh, look)
	if look == "s2_tempest_witch" and not MercModel3D.has_look(look) and merc_data != null and merc_data.merc_class == MercenaryData.MercClass.MAGE:
		_mora_animation = _attach_mora_model()
	if _militia == null and _mora_animation == null:
		_model3d = MercModel3D.attach(_visual, _body_mesh, look, MercSwords3D.borrowed(merc_data))
	if _militia == null and _mora_animation == null and _model3d == null:
		_sprite = MercSprite3D.attach(_visual, _body_mesh, look)
		if _sprite == null:
			ActorModel3D.attach(_visual, _body_mesh, ActorModel3D.MERC)
	TRAITS.start(self)
	attack_performed.connect(_on_attack_visual)
	refresh_runes()
	var prep := get_tree().get_first_node_in_group("night_prep")
	if prep != null:
		prep.feed(self)


func _attach_mora_model() -> AnimationPlayer:
	var pivot := ActorModel3D.attach(_visual, null, MORA_MODEL)
	if pivot == null:
		return null
	var player := pivot.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if player == null or not (player.has_animation(&"idle") and player.has_animation(&"walk") and player.has_animation(&"cast")):
		_visual.remove_child(pivot)
		pivot.queue_free()
		return null
	for child in pivot.find_children("*", "MeshInstance3D", true, false):
		var part := child as MeshInstance3D
		for surface in part.get_surface_override_material_count():
			var material := part.get_surface_override_material(surface) as StandardMaterial3D
			if material != null and (part.mesh.surface_get_format(surface) & Mesh.ARRAY_FORMAT_COLOR) != 0:
				material.vertex_color_use_as_albedo = true
				material.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT
				material.albedo_color = Color(1.35, 1.35, 1.35)
	player.get_animation(&"idle").loop_mode = Animation.LOOP_LINEAR
	player.get_animation(&"walk").loop_mode = Animation.LOOP_LINEAR
	player.play(&"idle")
	_body_mesh.hide()
	return player


## 병사 몸동작은 그림일 뿐이다. 한 화면에 물리 틱이 몰리면(많으면 여덟 번) 첫 틱만 바로 옮기고 나머지는 그리기 전에 한 번에 옮긴다(2026-12-25).
var _militia_delta := 0.0
var _militia_frame := -1


func _process(_delta: float) -> void:
	if _militia == null or _militia_delta <= 0.0:
		return
	var moving := alive and state != MercState.DEAD
	var aim := _target as Node3D if moving and is_instance_valid(_target) else null
	_militia.advance(Vector2(velocity.x, velocity.z).length() if moving else 0.0, _militia_delta, _attack_cd + _militia_delta, _get_attack_interval(), aim, _attack_range(aim))
	_militia_delta = 0.0


const IDLE_SCAN := 0.15
var _idle_scan_left := 0.0


func _physics_process(delta: float) -> void:
	if _weight_aim != null or (merc_data != null and merc_data.merc_class == MercenaryData.MercClass.WARRIOR \
			and is_instance_valid(_target) and _target is EnemyActor3D and _target.is_charging()):
		WEIGHT_BREAK.anticipate(self)
	if _return_aim != null and (not alive or on_wall or art_lock > 0.0 or (not drafted and state != MercState.ATTACK) \
			or (drafted and is_instance_valid(_order_target) and _order_target != _target) \
			or _target_invalid() or not _in_attack_range() or _target.get_instance_id() != _return_aim.target_id):
		_return_aim = null
	if _snare_aim != null and (not alive or on_wall or art_lock > 0.0 or (not drafted and state != MercState.ATTACK) \
			or (drafted and is_instance_valid(_order_target) and _order_target != _target) \
			or _target_invalid() or not _in_attack_range() or (drafted and not _draft_arrived and _order_target == null)):
		_cancel_snare_aim()
	if _pressure != null and (art_lock > 0.0 or (not drafted and state != MercState.ATTACK) \
			or (drafted and is_instance_valid(_order_target) and _order_target != _target) \
			or _target_invalid() or not _pressure.valid(self)):
		_cancel_pressure()
	if _pressure_interrupted and (not alive or on_wall or (not drafted and state == MercState.IDLE)):
		_pressure_interrupted = false
	if _fixed_aim != null and (not _fixed_aim.tracks(_target) or not alive or on_wall or art_lock > 0.0 \
			or (not drafted and state != MercState.ATTACK)):
		_cancel_fixed_aim()
	if _aim_interrupted and (on_wall or not alive or (not drafted and state == MercState.IDLE)):
		_aim_interrupted = false  # 한 차례의 대체 공격을 다음 교전까지 미루지 않는다.
	# 스프라이트는 직전 프레임 이동 속도와 바라보는 방향으로 맞춘다.
	var moving := alive and state != MercState.DEAD
	var speed := Vector2(velocity.x, velocity.z).length() if moving else 0.0
	if _militia != null:
		if _militia_frame == Engine.get_process_frames():
			_militia_delta += delta   # _process에서 한 번에
		else:
			_militia_frame = Engine.get_process_frames()
			var aim := _target as Node3D if moving and is_instance_valid(_target) else null
			_militia.advance(speed, delta, _attack_cd, _get_attack_interval(), aim, _attack_range(aim))
	elif _model3d != null:
		_model3d.update(speed, delta)
	elif _mora_animation == null:
		MercSprite3D.update(_sprite, MercSprite3D.facing_from_yaw(_visual.rotation.y), speed)
	elif _mora_animation.current_animation != &"cast":
		var clip := &"walk" if speed > MercSprite3D.MOVE_THRESHOLD else &"idle"
		_mora_animation.speed_scale = clampf(speed / 14.0, 0.55, 1.65) if clip == &"walk" else 1.0
		if _mora_animation.current_animation != clip:
			_mora_animation.play(clip, 0.10)
	_tick_debuff_ring(moving)
	if not alive or state == MercState.DEAD:
		velocity = Vector3.ZERO
		return
	_tick_auto_potion()
	Runes3D.Combat.tick(self, delta)
	if ElementSkills3D.is_stunned(self):   # 망령의 서리 룬에 얼었다
		velocity = Vector3.ZERO
		return
	_tick_tactics(delta)
	_attack_cd = maxf(0.0, _attack_cd - delta * (1.3 if get_meta("rune_state", {}).has("brew_frenzy") else 1.0) * (1.0 - float(get_meta("rune_state", {}).get("chill", 0))))
	ElementSkills3D.tick(_skill_cds, delta)
	Arsenal3D.keep_idle(self, merc_data)   # 란: 등 뒤 무기고(다른 용병은 바로 돌아간다)
	ImmortalKnight3D.tick(self, delta)   # 발테르: 갑주 재생·그림(다른 용병은 바로 돌아간다)
	_unreachable_cooldown = maxf(0.0, _unreachable_cooldown - delta)
	_tick_hit_flash(delta)
	TRAITS.tick(self, delta)
	if _sidestep != null and _sidestep.advance(delta):
		return
	if art_lock > 0.0:
		art_lock -= delta
		velocity = Vector3.ZERO
		return
	if TRAITS.busy(self, delta):
		return
	if on_wall:
		_tick_wall(delta)
		return
	if drafted:
		if _draft_arrived and _try_order_at_post():
			return
		_tick_drafted(delta)
		return
	match state:
		MercState.IDLE:
			velocity = Vector3.ZERO
			# 2026-11-24 성능: 싸울 적이 없을 때 매 물리 틱마다 모든 적(240마리)을 훑던 것을 IDLE_SCAN초마다로.
			_idle_scan_left -= delta
			if _idle_scan_left <= 0.0:
				if _try_order_at_post():
					return
				_idle_scan_left = IDLE_SCAN * randf_range(0.8, 1.2)
				_acquire_target()
			# 2026-11-23: 싸울 적이 없는데 자리에서 멀리 나와 있으면 자리로 돌아간다(전에는 그 자리에 멈춰 섰다).
			_gateway_idle = _gateway_idle + delta if _in_gateway() else 0.0
			if state == MercState.IDLE and (WorldCoords3D.distance_xz(global_position, defense_point) > RETURN_CROWDED or _gateway_idle > 1.0):
				_gateway_idle = 0.0
				_state_to(MercState.RETURN_TO_DEFENSE_ZONE)
		MercState.ACQUIRE_TARGET:
			_acquire_target()
		MercState.MOVE_TO_TARGET:
			_tick_chase(delta)
		MercState.ATTACK:
			_tick_attack(delta)
		MercState.RETURN_TO_DEFENSE_ZONE:
			_tick_return(delta)
		MercState.REGROUP:
			_tick_regroup(delta)
		MercState.RETREAT:
			_tick_retreat(delta)
		MercState.DEAD:
			velocity = Vector3.ZERO


## target을 획득한다. 우선순위는 FOCUS TARGET > defense zone 자동 전투다.
## 유효한 focus target이 있으면 그것을 우선 target으로 삼고, 없거나 invalid
## (사망/freed/unreachable cooldown)면 기존 defense zone 자동 전투로 되돌아간다.
func _acquire_target() -> void:
	_state_to(MercState.ACQUIRE_TARGET)
	if _focus_target_invalid():
		_focus_target = null
		_focus_stuck_timer = 0.0
	_target = _resolve_priority_target()
	if _target != null:
		_state_to(MercState.MOVE_TO_TARGET)
	else:
		_state_to(MercState.IDLE)


## 우선 순위에 따른 target 후보 결정. focus target이 살아 있고 유효하면 우선하고,
## 아니면 defense zone 자동 전투(CHASE_RETURN_DISTANCE 이내에서 defense_point에
## 가장 가까운 Enemy)를 선택한다. unreachable cooldown 중인 target은 건너뛴다.
func _resolve_priority_target() -> Node:
	if _focus_target != null and is_instance_valid(_focus_target) \
			and _focus_target.get("alive") != false \
			and not _waiting_for_landing(_focus_target) \
			and not _focus_unreachable():
		return _focus_target
	var best: Node = null
	var best_score := INF
	# 2026-11-24 성능: 적 전체 대신 방어 구역(한계+반격 여유)·내 시야 둘레의 적만 본다(EnemyGrid3D). 아래 다른 탐색도 같음.
	var sight := maxf(TRAITS.sight(self), _attack_range())
	var around := CHASE_RETURN_DISTANCE + RETALIATE_EXTRA
	if is_instance_valid(hold_gate):
		around = RESERVE_REACH if reserve else maxf(around, _attack_range() + HOLD_STEP)
	for e in EnemyGrid3D.near_either(get_tree(), defense_point, around, global_position, sight):
		if not is_instance_valid(e):
			continue
		if e.get("alive") == false:
			continue
		if e == _unreachable_target and _unreachable_cooldown > 0.0:
			continue
		if not _can_reach(e):
			continue
		var dist_from_zone: float = WorldCoords3D.distance_xz(e.global_position, defense_point)
		# 나를 공격하는 적(원거리 몬스터 등)은 방어 구역 한계보다 조금 멀어도 상대한다(2026-11-05).
		var leash := CHASE_RETURN_DISTANCE + (RETALIATE_EXTRA if e.get("_target") == self else 0.0)
		var dist_from_me: float = WorldCoords3D.distance_xz(e.global_position, global_position)
		# 2026-11-15: 구역 밖이라도 내 둘레(SIGHT_RANGE)에 들어온 적은 상대한다(구역에서 SIGHT_LEASH까지).
		var near_me := dist_from_me <= sight and dist_from_zone <= SIGHT_LEASH
		# 2026-11-23: 나를 때리고 있는 적은 구역 한계와 상관없이 맞선다(멀리 끌려 나가 맞기만 하던 문제).
		var hitting_me: bool = e.get("_target") == self and dist_from_me <= SIGHT_RANGE
		if (not _hold_allows(e)) if is_instance_valid(hold_gate) else (dist_from_zone > leash and not near_me and not hitting_me):
			continue
		var score := _target_score(e, minf(dist_from_zone, dist_from_me))
		if score < best_score:
			best_score = score
			best = e
	return best if best != null or not helps else _ally_fight()


## ── 2026-12-26 밤 자리 지키기와 돕기 ──────────────────────────────────
## 밤에 진지에 세운 용병·병사만 쓴다(hold_at). 플레이어가 지점을 찍어 보내면 풀리고, 던전과 성벽 위 사수는 처음부터 없다.
const HOLD_OUT := 10.0      # 열린 문 밖으로 나가 칠 적의 한계(문 가운데에서)
const HOLD_HELP_OUT := 18.0 # 문밖에서 아군을 쏘는 적을 함께 치러 나가는 한계
const HOLD_STEP := 6.0      # 원거리가 자리에서 나와도 되는 거리
const HOLD_PUSHED := 12.0   # 적이 문에서 이만큼 안으로 들어오면 앞줄이 뚫린 것: 예비가 나선다
const RESERVE_REACH := 60.0
const HOLD_SLACK := 3.0     # 이미 쫓는 적은 이만큼 더 봐준다(한계에서 오락가락하지 않게)
const HELP_ALLY := 24.0     # 이 안의 아군이 싸우거나 맞으면 돕는다
const HELP_LEASH := 36.0    # 돕더라도 자리에서 이 안의 적까지만
var hold_gate: Gate3D = null
var reserve := false
var helps := false


## 밤 자리를 맡긴다. gate가 없으면(전방·군사 구역·광장) 예전 거리 규칙에 돕기만 더한다.
func hold_at(gate: Gate3D, as_reserve := false) -> void:
	hold_gate = gate
	reserve = gate != null and as_reserve
	helps = true


## 문을 지키는 동안 이 적을 상대해도 되는가. slack > 0은 이미 쫓는 중이거나 아군이 맞고 있는 적.
func _hold_allows(e: Node, slack := 0.0) -> bool:
	var home := WorldCoords3D.distance_xz(e.global_position, defense_point) - slack
	var from_me := WorldCoords3D.distance_xz(e.global_position, global_position)
	var near_me := from_me <= SIGHT_RANGE
	if e.get("_target") == self and near_me:
		return home <= (RESERVE_REACH if reserve else CHASE_RETURN_DISTANCE) + RETALIATE_EXTRA
	var at := hold_gate.to_local(e.global_position)
	if at.z < 0.0:
		if merc_data != null and merc_data.is_ranged() and home <= _attack_range(e) + HOLD_STEP:
			return true
		return not reserve and not hold_gate.is_closed() and Vector2(at.x, at.z).length() <= (HOLD_HELP_OUT if slack > 0.0 else HOLD_OUT)
	if home <= CHASE_RETURN_DISTANCE or from_me <= CLOSE_THREAT:   # 성 안에서 바로 옆의 적은 자리가 멀어도 지나치지 않는다
		return true
	if reserve:
		return home <= RESERVE_REACH and (at.z >= HOLD_PUSHED or slack > 0.0)
	return home <= HELP_LEASH and (near_me or slack > 0.0)


## 문길(문밖, 통로, 그 안쪽 가운데)에 서 있으면 문이 닫힐 때 끼고 길도 막는다. 1초 넘게 서 있으면 자리로 간다.
var _gateway_idle := 0.0


func _in_gateway() -> bool:
	if not is_instance_valid(hold_gate):
		return false
	var at := hold_gate.to_local(global_position)
	var half := hold_gate.get_footprint_size().x * WorldCoords3D.PX_TO_UNIT * 0.5 if at.z < 4.5 else DefensePosts3D.HOLD_LANE * 0.5
	return at.z < 0.0 or (at.z < 18.0 and absf(at.x) < half)


## 내 상대가 없을 때: 둘레 아군이 싸우는 적·아군을 때리는 적. 이미 끝낼 만큼 맡은 적은 빼서 한곳에 몰리지 않는다.
func _ally_fight() -> Node:
	var best: Node = null
	var best_d := INF
	for e in EnemyGrid3D.near(get_tree(), global_position, HELP_LEASH):
		var d := WorldCoords3D.distance_xz(e.global_position, global_position)
		if d >= best_d or not _can_reach(e) or (e == _unreachable_target and _unreachable_cooldown > 0.0) \
				or WorldCoords3D.distance_xz(e.global_position, defense_point) > HELP_LEASH \
				or (is_instance_valid(hold_gate) and not _hold_allows(e, HOLD_SLACK)) \
				or int(_claimed_damage().get(e, 0)) >= int(e.current_hp):
			continue
		var allies: Array = _claimers.get(e, []).duplicate()
		allies.append(e.get("_target"))
		if allies.any(func(m): return is_instance_valid(m) and m != self and m is MercenaryActor3D and m.alive and not m.on_wall \
				and WorldCoords3D.distance_xz(m.global_position, global_position) <= HELP_ALLY):
			best = e
			best_d = d
	return best


## ── 2026-11-23 아군 AI: 표적 나누기·위협 우선 ─────────────────────────
## 관찰(tools/ai_audit.gd): 거의 죽은 적 하나에 4명 이상이 몰리는 낭비가 웨이브당 14~30회.
## 표적 점수(낮을수록 먼저) = 거리 + 몰림 벌점 − 위협 가점.
## - 몰림: 이미 그 적을 노리는 아군의 한 방 피해 합이 남은 체력 이상이면 OVERKILL_PENALTY(다른 적으로 간다).
## - 위협: 성문·성벽·거점을 치는 적, 성벽을 오르거나 올라온 적, 아군을 노리는 적, 적 원거리.
const OVERKILL_PENALTY := 14.0
const THREAT_SIEGE := 6.0
const THREAT_CLIMB := 8.0
const THREAT_HUNTING := 4.0
const THREAT_RANGED := 2.0
const DARK_PENALTY := 3.0
static var _claim_frame := -1
static var _claims := {}
static var _claimers := {}   # 적 -> 그 적을 노리는 아군들


## 지금 표적을 다른 아군이 이미 끝낼 만큼 노리고 있으면(나를 노리는 적은 빼고) RETARGET_CHECK마다 더 나은 표적으로 바꾼다.
const RETARGET_CHECK := 0.5
var _retarget_cd := 0.0


func _retarget_if_covered(delta: float) -> bool:
	_retarget_cd -= delta
	if _retarget_cd > 0.0 or _target == _focus_target:
		return false
	_retarget_cd = RETARGET_CHECK
	if _target.get("_target") == self:
		return false
	var others := int(_claimed_damage().get(_target, 0)) - _get_attack_damage()
	if others < int(_target.get("current_hp")):
		return false
	var better := _resolve_priority_target()
	if better != null and better != _target:
		_target = better
		_state_to(MercState.MOVE_TO_TARGET)
		return true
	return false


## 이번 물리 프레임에 아군이 노리는 적별 한 방 피해 합(프레임마다 한 번만 센다).
func _claimed_damage() -> Dictionary:
	var frame := Engine.get_physics_frames()
	if frame != _claim_frame:
		_claim_frame = frame
		_claims = {}
		_claimers = {}
		for m in get_tree().get_nodes_in_group("mercenaries_3d"):
			if not is_instance_valid(m) or m.get("alive") == false:
				continue
			var t = m.get("_target")
			if t != null and is_instance_valid(t):
				_claims[t] = int(_claims.get(t, 0)) + int(m._get_attack_damage())
				_claimers.get_or_add(t, []).append(m)
	return _claims


func _target_score(e: Node, base: float) -> float:
	var score := base
	var claimed := int(_claimed_damage().get(e, 0))
	if e == _target:
		claimed -= _get_attack_damage()
	var hp = e.get("current_hp")
	if hp != null and claimed >= int(hp):
		score += OVERKILL_PENALTY
	var st = e.get("state")
	if st == EnemyActor3D.EnemyState.GATE_ATTACK or st == EnemyActor3D.EnemyState.STRUCTURE_ATTACK or st == EnemyActor3D.EnemyState.CORE_ATTACK:
		score -= THREAT_SIEGE
	if e.get("on_wall") == true or (e as Node3D).global_position.y > 2.0:
		score -= THREAT_CLIMB
	var et = e.get("_target")
	if et != null and is_instance_valid(et) and et.is_in_group("mercenaries_3d"):
		score -= THREAT_HUNTING
	var er = e.get("attack_range")
	if er != null and float(er) > EnemyActor3D.ATTACK_RANGE:
		score -= THREAT_RANGED
	# 2026-11-23: 밤에는 불빛 안의 적을 먼저 쏜다(어둠 속 적은 잘 안 보인다).
	if NightLight3D.is_dark(e):
		score += DARK_PENALTY
	return score + TRAITS.bias(self, e)


func _tick_chase(delta: float) -> void:
	if _target_invalid():
		_acquire_target()
		return
	if _retarget_if_covered(delta):
		return
	if _in_attack_range():
		_state_to(MercState.ATTACK)
		return
	# focus target을 추격 중이면 defense zone 거리 제한을 우선 대상에서 제외하고,
	# 도달 불가능(BLOCKED/stuck)이면 영구 chase 없이 focus를 해제하고 기본 AI로
	# 복귀한다. 일반 target은 defense_point 기반 복귀 한계를 유지한다.
	if _target == _focus_target:
		if _focus_chase_stuck(delta):
			_focus_target = null
			_focus_stuck_timer = 0.0
			_acquire_target()
			return
	elif is_instance_valid(hold_gate):
		if not _hold_allows(_target, HOLD_SLACK):
			_state_to(MercState.RETURN_TO_DEFENSE_ZONE)
			return
	elif WorldCoords3D.distance_xz(global_position, defense_point) > maxf(SIGHT_LEASH, CHASE_RETURN_DISTANCE 			+ (RETALIATE_EXTRA if _target.get("_target") == self else 0.0)):
		_state_to(MercState.RETURN_TO_DEFENSE_ZONE)
		return
	if not _move_towards(_approach_point(), delta):
		_mark_target_unreachable()
		_acquire_target()


## ── 2026-12-20 둘러싸기: 근접 여럿이 적의 한가운데로 달려가 한쪽에 겹쳐 붙던 문제 ──
## 적 둘레에서 내가 온 쪽부터 좌우로 SLOT_STEP씩 벌려 빈 자리를 맡는다. 적 뒤(무리 속)로는 돌아가지 않는다.
const SLOT_RADIUS := ATTACK_RANGE - REACH_DISTANCE - 0.1  # 이동은 REACH_DISTANCE 앞에서 멈추므로 거기서도 사거리 안이어야 한다
const SLOT_OUTER := ATTACK_RANGE + 1.0  # 먼저 사거리 바로 밖의 제 방향으로 간다(곧장 가면 자리에 닿기 전에 사거리에 걸려 멈춘다)
const SLOT_STEP := PI / 4.0
const SLOT_ORDER := [0, 1, -1, 2, -2]
var _slot_target: Node = null
var _slot_angle := 0.0


func _approach_point() -> Vector3:
	var center: Vector3 = _target.global_position
	if merc_data != null and merc_data.is_ranged():
		return center
	if _slot_target != _target:
		_slot_target = _target
		_slot_angle = _free_slot_angle(center)
	var side := Vector3(cos(_slot_angle), 0.0, sin(_slot_angle))
	var point := center + side * SLOT_OUTER
	if WorldCoords3D.distance_xz(global_position, point) <= REACH_DISTANCE + 0.5 \
			or WorldCoords3D.distance_xz(global_position, center) < SLOT_OUTER:
		point = center + side * SLOT_RADIUS
	# 자리가 벽·건물에 걸리면 예전처럼 적에게 곧장 간다.
	if not _nav_dest_is(point):
		var near := NavigationServer3D.map_get_closest_point(_nav_agent.get_navigation_map(), point)
		if WorldCoords3D.distance_xz(near, point) > 0.75:
			return center
	return point


func _free_slot_angle(center: Vector3) -> float:
	var mine := atan2(global_position.z - center.z, global_position.x - center.x)
	var taken: Array[float] = []
	for m in get_tree().get_nodes_in_group("mercenaries_3d"):
		if m != self and m is MercenaryActor3D and m.alive and m._target == _target and m._slot_target == _target:
			taken.append(m._slot_angle)
	for step in SLOT_ORDER:
		var angle: float = mine + step * SLOT_STEP
		if taken.all(func(other): return absf(angle_difference(angle, other)) > SLOT_STEP * 0.9):
			return angle
	return mine


func _tick_attack(delta: float) -> void:
	if _target_invalid():
		_acquire_target()
		return
	if _retarget_if_covered(delta):
		return
	if not _in_attack_range():
		_state_to(MercState.MOVE_TO_TARGET)
		return
	velocity = Vector3.ZERO
	_face_towards(_target.global_position, delta)
	_attack_step()


## 준비 동작의 마지막에만 무기에 빛을 모은다. 공격 시점은 모델의 release 표식이 정한다.
func _prepare_attack_vfx(turn_slots: Array) -> void:
	var lead := _model3d.time_to_release()
	if lead <= 0.0:
		return
	if is_instance_valid(_target):
		_face_towards(_target.global_position, 1.0)
	if _vfx_look == "crossbow_ranger" and _attack_cd > 0.0 and ElementSkills3D.SIEGE_WEDGE.aim(self, _ground_skill_slots(), lead) != null:
		return
	if not on_wall and merc_data != null and merc_data.merc_class == MercenaryData.MercClass.ARCHER \
			and _snare_aim == null and _fixed_aim == null and get_tree().has_group(RETURN_FIRE.REPORTS):
		if _return_aim == null:
			_return_aim = RETURN_FIRE.begin(self, _ground_skill_slots() if _attack_cd > 0.0 else turn_slots)
		if _return_aim != null and _return_aim.valid(self):
			_face_towards(_return_aim.report.shooter.global_position, 1.0)
			return
	if lead <= 0.24 and not on_wall and merc_data != null and merc_data.merc_class == MercenaryData.MercClass.WARRIOR:
		# 대기가 남은 리그는 공격 차례 전부터 준비한다. 그 틱에는 아직 선별한 칸이 없다.
		if _attack_cd > 0.0:
			turn_slots = IRON_STANDARD.usable_slots(self, _ground_skill_slots())
		if WEIGHT_BREAK.preferred(self, turn_slots, lead) != null or BRACE.prepare(self, turn_slots, lead) \
				or COVER.preferred(self, turn_slots, lead) != null:
			return
	if merc_data != null and merc_data.merc_class == MercenaryData.MercClass.MAGE \
			and SKILL_FX.Lightning.Chain.gather(self, lead):
		return  # 라이트닝 체인만의 모으기(2026-12-25)
	if merc_data != null and merc_data.is_ranged() and GATHER.begin(self, lead):
		return  # 화염구·관통 화살의 모으기(2026-12-25)
	if lead > 0.16:
		return
	if merc_data and merc_data.is_ranged():
		SKILL_FX.focus(_model3d, "heal" if _vfx_look == "grove_herbalist" else ElementSkills3D.element_of_look(_vfx_look))
	else:
		SKILL_FX.Blade.trace(self, lead)


## 시험 인스턴스는 이 조회만 바꾼다. 본편은 실제로 열린 칸을 사용한다.
func _ground_skill_slots() -> Array:
	return ElementSkills3D.unlocked(merc_data) if ElementSkills3D.casts_on_ground(merc_data) else []


## 원래 추적·방어 명령은 그대로 두고 이번 발의 무기만 사수에게 돌린다.
func _return_fire_turn(slots: Array) -> bool:
	if _return_aim == null:
		_return_aim = RETURN_FIRE.begin(self, slots)
	if _return_aim == null or not slots.has(_return_aim.slot) or not _return_aim.valid(self):
		return false
	var foe := _return_aim.report.shooter
	_face_towards(foe.global_position, 1.0)
	if _model3d != null and _model3d.has_strikes():
		if not _model3d.ready_to_strike(_target, _attack_cd, _get_attack_interval()):
			return true
		_model3d._upright()
	var power := maxi(1, roundi(_get_attack_damage() * (1.0 - float(get_meta("rune_state", {}).get("weaken", 0)))))
	var cast := ElementSkills3D._try_cast_slots([_return_aim.slot], merc_data, _skill_cds, global_position,
			power, _attack_range(foe), get_parent(), self, foe)
	if cast.is_empty():
		return false
	_return_aim = null
	last_skill = cast
	_attack_cd = Runes3D.Combat.next_wait(self, _get_attack_interval())
	attack_performed.emit(foe)
	return true


func _cancel_snare_aim() -> void:
	_snare_aim.clear()
	_snare_aim = null
	if _model3d != null:
		_model3d.cancel_aim_shot()


func _release_path_snare(def: Dictionary, damage: int) -> bool:
	return _snare_aim != null and _snare_aim.release(self, def, damage)


func _snare_turn(slots: Array) -> bool:
	if _snare_aim == null:
		_snare_aim = SNARE_AIM.begin(self, slots)
		if _snare_aim == null:
			return false
	if not slots.has(_snare_aim.slot) or not _snare_aim.advance(self):
		_cancel_snare_aim()
		return false
	if _snare_aim.left > 0.0:
		return true
	var cast := ElementSkills3D._try_cast_slots([_snare_aim.slot], merc_data, _skill_cds, global_position,
		_get_attack_damage(), _attack_range(), get_parent(), self, _snare_aim.foe)
	if cast.is_empty():
		_cancel_snare_aim()
		return false
	_snare_aim.clear()
	last_skill = cast
	_attack_cd = _get_attack_interval()
	attack_performed.emit(_snare_aim.foe)
	_snare_aim = null
	return true


func _cancel_fixed_aim() -> void:
	if _fixed_aim != null:
		_fixed_aim.clear()
		_fixed_aim = null
		_aim_interrupted = true
		if _model3d != null:
			_model3d.cancel_aim_shot()


## 조준하는 동안 공격 차례를 보류한다. 도중에 표적을 잃으면 사선이 열린 적에게 평타 한 발만 허용한다.
func _fixed_shot_turn(slots: Array) -> bool:
	var slot := FIXED_SHOT.next_slot(slots, _skill_cds)
	if slot.is_empty():
		_cancel_fixed_aim()
		_aim_interrupted = false
		return false
	var reach := _attack_range(_target)
	var clear := FIXED_SHOT.clear_target(global_position, _target, reach)
	if not clear or (_fixed_aim != null and not _fixed_aim.tracks(_target)):
		_cancel_fixed_aim()
	if not clear:
		var other := FIXED_SHOT.visible_enemy(self, _attack_range())
		if other == null:
			_aim_interrupted = false
			return true  # 같은 장애물을 향해 평타를 쏘지 않는다.
		_target = other
		reach = _attack_range(other)
	if _aim_interrupted:
		_face_towards(_target.global_position, 1.0)
		return false
	if _fixed_aim == null:
		_fixed_aim = FIXED_SHOT.Aim.new(self, _target, float(slot.def.windup))
	if _fixed_aim.preparing(self, _target):
		return true
	_fixed_aim.clear()
	_fixed_aim = null
	var cast := ElementSkills3D._try_cast_slots([slot], merc_data, _skill_cds, global_position,
		_get_attack_damage(), reach, get_parent(), self, _target)
	if cast.is_empty():
		return false
	last_skill = cast
	_attack_cd = _get_attack_interval()
	attack_performed.emit(_target)
	return true


func _cancel_pressure() -> void:
	_pressure.clear()
	_pressure = null
	_pressure_interrupted = true
	if _model3d != null:
		_model3d.cancel_aim_shot()


func _land_pressure_reversal(def: Dictionary, damage: int) -> int:
	if _pressure == null or _pressure.slot.def != def:
		return 0
	return _pressure.land(self, damage)


func _pressure_turn(slots: Array) -> bool:
	if _pressure_interrupted:
		return false
	if _pressure == null:
		_pressure = PRESSURE.begin(self, slots, _skill_cds)
		if _pressure == null:
			return false
	if _pressure.preparing(self):
		return true
	var aim := _pressure.ally.global_position
	var hit_target := _pressure.first
	var cast := ElementSkills3D._try_cast_slots([_pressure.slot], merc_data, _skill_cds, global_position,
		_get_attack_damage(), _attack_range(), get_parent(), self, hit_target)
	if cast.is_empty():
		_cancel_pressure()
		return false
	_pressure.clear()
	_pressure = null
	last_skill = cast
	_attack_cd = _get_attack_interval()
	attack_performed.emit(hit_target)
	_face_towards(aim, 1.0)
	return true


## 방어 자리의 전사와 도적은 직접 칠 적이 없어도 동료를 지원할 수 있다.
## 추격이나 이동 명령이 있으면 기존 명령 처리를 따른다.
func _try_order_at_post() -> bool:
	if _attack_cd > 0.0 or merc_data == null or merc_data.merc_class not in [MercenaryData.MercClass.WARRIOR, MercenaryData.MercClass.ROGUE]:
		return false
	if is_instance_valid(_target) or is_instance_valid(_order_target) or is_instance_valid(_focus_target):
		return false
	if not velocity.is_zero_approx():
		return false
	if merc_data.merc_class == MercenaryData.MercClass.ROGUE:
		var slots := _ground_skill_slots()
		_post_order = LOW_SMOKE.at_post(self, slots)
		if _post_order.is_empty() and not is_instance_valid(_smoke_aim):
			_post_order = RETREAT_WEDGE.at_post(self, slots)
	else:
		_post_order = IRON_STANDARD.at_post(self, _ground_skill_slots())
	if _post_order.is_empty():
		return false
	_attack_step()
	_post_order = {}
	return _attack_cd > 0.0 or is_instance_valid(_wedge) or is_instance_valid(_smoke_aim) or (_model3d != null and _model3d.time_to_release() > 0.0)


## 대상이 사거리 내에 있을 때 준비 자세를 시작하고 release에서 공격한다.
func _attack_step() -> void:
	if not _post_order.is_empty():
		if _post_order.def.kind == LOW_SMOKE.KIND:
			LOW_SMOKE.take_turn(self, [_post_order], true)
			return
		if _post_order.def.kind == RETREAT_WEDGE.KIND:
			RETREAT_WEDGE.take_turn(self, [_post_order], true)
			return
		if _model3d != null and _model3d.has_strikes() and not _model3d.ready_to_strike(self, _attack_cd, _get_attack_interval()):
			return
		var command := ElementSkills3D._try_cast_slots([_post_order], merc_data, _skill_cds, global_position,
				_get_attack_damage(), _attack_range(), get_parent(), self)
		if not command.is_empty():
			last_skill = command
			_attack_cd = _get_attack_interval()
			attack_performed.emit(null)
		return
	var turn_slots: Array
	var needs_sight := false
	if _attack_cd <= 0.0 and not on_wall and merc_data != null:
		if merc_data.merc_class == MercenaryData.MercClass.ARCHER:
			turn_slots = _ground_skill_slots()
			var has_reply := _return_aim != null or turn_slots.any(func(s): return s.def.get("kind") == "return_fire")
			if has_reply:
				if _fixed_aim == null and _snare_aim == null and _return_fire_turn(turn_slots):
					return
				_return_aim = null
				turn_slots = turn_slots.filter(func(s): return s.def.get("kind") != "return_fire")
			var has_snare := _snare_aim != null or turn_slots.any(func(s): return s.def.get("kind") == "path_snare")
			if has_snare:
				if _fixed_aim == null and _snare_turn(turn_slots):
					return
				# 조준이 무효면 같은 공격 차례의 다음 조준 기술도 허용한다.
				turn_slots = turn_slots.filter(func(s): return s.def.get("kind") != "path_snare")
			if _fixed_shot_turn(turn_slots):
				return
			needs_sight = has_snare or has_reply
		elif merc_data.merc_class == MercenaryData.MercClass.ROGUE:
			turn_slots = _ground_skill_slots()
			if LOW_SMOKE.take_turn(self, turn_slots, false):
				return
			if RETREAT_WEDGE.take_turn(self, turn_slots, false):
				return
			# 옆걸음을 못 해도 열린 사선에서만 원래 공격으로 돌아간다.
			if turn_slots.any(func(s): return s.def.get("kind") == SIDESTEP.KIND) and not SIDESTEP.open_attack(self, _target):
				return
		elif merc_data.merc_class == MercenaryData.MercClass.WARRIOR:
			turn_slots = IRON_STANDARD.usable_slots(self, _ground_skill_slots())
			if _pressure_turn(turn_slots):
				return
	elif _attack_cd <= 0.0 and on_wall and merc_data != null and merc_data.merc_class == MercenaryData.MercClass.ARCHER:
		turn_slots = _ground_skill_slots()
	if _vfx_look == "crossbow_ranger" and turn_slots.any(func(s): return s.id == ElementSkills3D.SIEGE_WEDGE.ID):
		if ElementSkills3D.SIEGE_WEDGE.take_turn(self, turn_slots):
			return
		needs_sight = not on_wall
	# 조준 취소 또는 대열 미충족으로 넘어가는 평타에도 같은 사선을 쓴다.
	if needs_sight or turn_slots.any(func(s): return s.def.get("kind") == "volley_cordon"):
		var visible_target := SNARE_AIM.fallback_target(self)
		if visible_target == null:
			return
		if visible_target != _target:
			_target = visible_target
			_face_towards(_target.global_position, 1.0)
	if _model3d != null and _model3d.has_strikes():
		if not _model3d.ready_to_strike(_target, _attack_cd, _get_attack_interval()):
			_prepare_attack_vfx(turn_slots)
			return
		# 표식과 같은 틱에 상대가 돌아서면 원래 공격 동작으로 접촉한다.
		if _weight_aim == null and _model3d._player.current_animation.begins_with(BRACE.POSE.PREFIX):
			BRACE.prepare(self, turn_slots, 0.0)
	if _attack_cd <= 0.0:
		var fallback := _aim_interrupted
		_aim_interrupted = false
		_pressure_interrupted = false
		var hit_target: Node = _target
		if merc_data != null and merc_data.merc_class == MercenaryData.MercClass.ROGUE and not on_wall:
			var opening := FRACTURE.preferred(self, turn_slots, _skill_cds)
			if opening != null:
				hit_target = opening
		elif not fallback and not turn_slots.is_empty() and merc_data.merc_class == MercenaryData.MercClass.WARRIOR:
			var charging := WEIGHT_BREAK.preferred(self, turn_slots, 0.0)
			if charging != null:
				hit_target = charging
			elif WEIGHT_BREAK.blocked_fallback(self, turn_slots):
				return  # 타격 직전에 막힌 표적에게 대체 평타가 벽을 뚫고 들어가지 않는다.
			else:
				var attacker := COVER.preferred(self, turn_slots, 0.0)
				if attacker != null:
					hit_target = attacker
		var attack_effect := VFX_PROFILES.attack_for(_vfx_look)
		var impact_position: Vector3 = hit_target.global_position + Vector3.UP * VFX_PROFILES.impact_height(attack_effect)
		var attack_direction: Vector3 = hit_target.global_position - global_position
		var dmg := _get_attack_damage()
		_attack_cd = Runes3D.Combat.next_wait(self, _get_attack_interval())
		# 2026-12-04 란(마총술사, 고유 스킬 캐릭터): 스킬 먼저, 없으면 본인이 총을 쏘고 무기고 총들이 뒤따라 쏜다.
		dmg = maxi(1, roundi(dmg * (1.0 - float(get_meta("rune_state", {}).get("weaken", 0)))))
		var has_unique_kit := merc_data != null and ElementSkills3D.LOOK_SKILLS.has(MercSprite3D.look_for(merc_data.id))
		if has_unique_kit:
			var skill_name := ElementSkills3D.try_cast(merc_data, _skill_cds, global_position, dmg, _attack_range(), get_parent(), self)
			if skill_name != "":
				last_skill = skill_name
				if _model3d != null:
					_model3d.resolve_arsenal(skill_name)
				attack_performed.emit(_target)   # 스킬 쓸 때만 지휘(사격) 동작
				return
			var salvo := Runes3D.Combat.action(self, false)
			if Arsenal3D.fire(merc_data, global_position, dmg, _attack_range(), get_parent(), self, salvo):
				_attack_cd = _get_attack_interval() * Arsenal3D.rate(merc_data)
				if _model3d != null:
					_model3d.resolve_arsenal("")
				attack_performed.emit(_target)
				ArcaneVolley3D.hand_shot(self, hit_target, func(t: Node3D, _i: int): _land_hit(t, dmg, "", attack_direction, salvo))
				return
		attack_performed.emit(hit_target)
		if merc_data != null and merc_data.merc_class == MercenaryData.MercClass.HEALER and _try_heal(dmg):
			return
		if not fallback and not has_unique_kit and (not turn_slots.is_empty() or ElementSkills3D.casts_on_ground(merc_data)):
			# 쿨타임이 끝난 높은 칸부터 평타 대신 사용. 검사 기술은 현재 근접 표적을 향한다.
			var melee_kit := merc_data.merc_class in [MercenaryData.MercClass.LANCER, MercenaryData.MercClass.SWORDSMAN, MercenaryData.MercClass.WARRIOR, MercenaryData.MercClass.ROGUE]
			var weapon_target: Node3D = hit_target as Node3D if melee_kit else null
			var skill_reach := _attack_range() + (ATTACK_HOLD_MARGIN if weapon_target != null else 0.0)
			var slots := turn_slots if not turn_slots.is_empty() else _ground_skill_slots()
			var cast := ElementSkills3D._try_cast_slots(slots, merc_data, _skill_cds, global_position, dmg, skill_reach, get_parent(), self, weapon_target)
			if cast != "":
				last_skill = cast
				return
			if melee_kit and _model3d != null:
				_model3d.resolve_selected("", 0.0)
		if merc_data != null and ElementSkills3D.has_unlocked(merc_data, "s_cut"):   # 2026-12-06 셀레나 공간 절단(평타 강화)
			dmg = VoidSpace3D.cut_damage(hit_target, dmg)
			attack_effect = "void_cut"
		if attack_effect == "void_cut":
			# 2026-12-06 사용자: 셀레나 공간 절단은 날아가는 구슬 없이 적 자리의 공간이 바로 베인다(지팡이 휘두르는 칸에 맞춤).
			if _model3d != null and _model3d.released_now():
				_land_hit(hit_target, dmg, attack_effect, attack_direction)
			else:
				get_tree().create_timer(VoidSpace3D.CUT_DELAY).timeout.connect(_land_hit.bind(hit_target, dmg, attack_effect, attack_direction))
			return
		dmg = maxi(1, roundi(dmg * LEGEND.might(self, hit_target)))   # 레전더리 후보의 1번 칸(하르나·네브·오르빈)
		if merc_data != null and merc_data.is_ranged():
			# 2026-11-19: 화살·마력 구슬이 눈에 보이게 날아가고, 맞는 순간에 피해가 들어간다.
			var color: Color = RangedSkills3D.SHOT_COLORS.get(merc_data.merc_class, Color.WHITE)
			var from := global_position + Vector3.UP * 1.2
			var flight: float
			if _militia != null and _militia.archer:
				flight = RangedSkills3D.flight_time(from, impact_position, false)
				_militia.release_arrow(get_parent(), SKILL_FX.Contact.body(hit_target), flight, hit_target as Node3D)
			elif _model3d != null or _mora_animation != null:
				var magic := merc_data.merc_class == MercenaryData.MercClass.MAGE
				flight = RangedSkills3D.flight_time(from, impact_position, magic)
				var src := SKILL_FX.Contact.source(self, from, attack_direction.normalized())
				var style := ElementSkills3D.element_of_look(_vfx_look) if magic else "arrow"
				SKILL_FX.Projectile.fly(get_parent(), src, SKILL_FX.Contact.body(hit_target), flight, style, 0.68, hit_target, 0.15, 3.0, self)
			else:
				flight = RangedSkills3D.orb(from, impact_position, get_parent(), color) if merc_data.merc_class == MercenaryData.MercClass.MAGE \
					else RangedSkills3D.shot(from, impact_position, get_parent(), color)
			get_tree().create_timer(flight, false).timeout.connect(_land_hit.bind(hit_target, dmg, attack_effect, attack_direction))
			return
		if ImmortalKnight3D.undying_active(self):   # 발테르 불멸 중: 평타가 주변 광역 참격
			ImmortalKnight3D.undying_sweep(self, dmg)
			return
		dmg = KardinBlade3D.basic_damage(self, dmg)   # 2026-12-06 카르딘 살육 본능: 처치 뒤 다음 평타 강화
		var was_alive: bool = hit_target.get("alive") == true
		if hit_target.has_method("take_damage"):
			_land_melee_basic(hit_target, dmg)
		if _model3d != null:
			SKILL_FX.Blade.trace(self, minf(_attack_cd, 0.53))
			if is_instance_valid(hit_target) and hit_target.is_inside_tree():
				var point := SKILL_FX.Contact.impact(hit_target)
				var ink := SKILL_FX.Contact.steel_for(self)
				if _vfx_look in ["polearm_lancer", "rose_sash_duelist", "night_courier"]:
					SKILL_FX.Blade.thrust(get_parent(), point, ink, attack_direction, 0.76)
				else:
					var angle := -0.36 if attack_direction.dot(SKILL_FX.Geo.view(self).x) >= 0.0 else 0.36
					SKILL_FX.Blade.cut(get_parent(), point, ink, angle, 0.72)
		elif _militia != null:
			SKILL_FX.Contact.burst(get_parent(), _militia.spear_impact(hit_target as Node3D), "steel", 0.52)
		else:
			VFX.play(attack_effect, impact_position, get_parent(), 1, attack_direction)
		KardinBlade3D.after_basic(self, hit_target, dmg, was_alive)   # 처치 확인 + 검귀의 잔상


## 한 평타의 보너스만 합산해 반올림과 적의 방어·회피를 한 번 거친다.
## 룬과 검귀의 후속타는 호출부의 원래 피해를 그대로 받는다.
func _land_melee_basic(enemy: Node, amount: int) -> void:
	if _waiting_for_landing(enemy):
		return
	var mark := enemy.get_node_or_null(FRACTURE.MARK) as FRACTURE
	var order := get_node_or_null(IRON_STANDARD.ORDER) as IRON_STANDARD
	var marked := mark != null and amount > 0 and mark.reserve_basic(self)
	var ordered := order != null and amount > 0 and order.reserve_basic(enemy)
	if not marked and not ordered:
		Runes3D.Combat.direct(Runes3D.Combat.action(self, false), enemy, amount, null, Callable(), self)
		return
	var multiplier := mark.multiplier if marked else 1.0
	if ordered:
		multiplier += order.bonus
	var hp: int = enemy.current_hp
	var action := Runes3D.Combat.action(self, false)
	Runes3D.Combat.direct(action, enemy, roundi(amount * multiplier), null, Callable(), self)
	var damaged: bool = is_instance_valid(enemy) and enemy.current_hp < hp
	if marked and is_instance_valid(mark) and mark.is_inside_tree():
		mark.finish_basic(damaged)
	if ordered and is_instance_valid(order) and order.is_inside_tree():
		order.finish_basic(enemy if is_instance_valid(enemy) else null, damaged)


## 힐러(2026-11-21): 사거리 안에서 체력 비율이 가장 낮은 다친 아군을 공격력 x HEAL_POWER만큼 치료한다.
## 치료할 아군이 없으면 false(그때는 약한 마력탄으로 적을 친다).
func _try_heal(power: int) -> bool:
	var reach := _attack_range()
	var best: Node = null
	var best_ratio := 1.0
	for m in get_tree().get_nodes_in_group("mercenaries_3d"):
		if not is_instance_valid(m) or not m.get("alive") or m.get("merc_data") == null:
			continue
		var max_hp: int = int(m.merc_data.max_hp)
		var ratio := float(m.current_hp) / float(maxi(1, max_hp))
		if ratio < best_ratio and WorldCoords3D.distance_xz(global_position, m.global_position) <= reach:
			best_ratio = ratio
			best = m
	if best == null:
		return false
	var amount := maxi(1, roundi(power * MercenaryData.HEAL_POWER))
	var color: Color = RangedSkills3D.SHOT_COLORS.get(MercenaryData.MercClass.HEALER, Color.GREEN)
	# 에린의 꽃술은 시전 신호다. 치유 구슬은 몸에서 출발한다.
	if _vfx_look == "grove_herbalist" and _model3d != null and _model3d.has_strikes():
		SKILL_FX.Contact.burst(get_parent(), _model3d.focus_position(), "heal", 0.39)
	Runes3D.Combat.engage(self)
	var flight := RangedSkills3D.orb(global_position + Vector3.UP * 1.2, best.global_position + Vector3.UP * 1.0, get_parent(), color)
	get_tree().create_timer(flight).timeout.connect(_land_heal.bind(best, amount))
	return true


func _land_heal(ally: Variant, amount: int) -> void:
	if not is_instance_valid(ally) or not ally.is_inside_tree() or ally.is_queued_for_deletion():
		return
	if not ally.get("alive") or ally.get("merc_data") == null:
		return
	ally.current_hp = mini(int(ally.merc_data.max_hp), int(ally.current_hp) + amount)
	if ally.has_signal("healed"):
		ally.emit_signal("healed", amount)
	Runes3D.Combat.Reactions.healed(self, ally, amount)


## 원거리 투사체가 닿았을 때: 대상이 아직 살아 있으면 피해·룬 효과·타격 이펙트.
## 2026-11-24: 날아가는 사이 표적이 사라지면 타입 붙은 인자(Node)로 넘길 때 오류가 났다 → Variant로 받고 먼저 확인.
func _land_hit(hit_target: Variant, dmg: int, attack_effect: String, attack_direction: Vector3, salvo := {}) -> void:
	if not is_instance_valid(hit_target) or hit_target.get("alive") == false or not (hit_target is Node3D):
		return
	if hit_target.has_method("take_damage"):
		Runes3D.Combat.direct(Runes3D.Combat.action(self, false) if salvo.is_empty() else salvo, hit_target, dmg, null, Callable(), self)
		if is_instance_valid(hit_target):
			LEGEND.basic_landed(self, hit_target, dmg)   # 녹시아 달그늘 바늘
	if not is_instance_valid(hit_target) or not hit_target.is_inside_tree():
		return
	if attack_effect.is_empty():
		return  # 란의 손에 든 총은 ArcaneVolley3D가 이미 적중 불꽃을 그렸다.
	var parent := (hit_target as Node3D).get_parent()
	if attack_effect == "void_cut":   # 셀레나 절단: 공용 타격 불꽃과 적 그림에 묻히지 않게 위에 그린다
		ElementSkills3D._fx(attack_effect, (hit_target as Node3D).global_position + Vector3.UP * 4.0 * WorldCoords3D.ACTOR_SCALE, parent)   # 크게 키워서 몸통 높이로
		return
	if _militia != null:
		SKILL_FX.Contact.burst(parent, SKILL_FX.Contact.body(hit_target), "steel", 0.48)
	elif _model3d != null or _mora_animation != null:
		var style := ElementSkills3D.element_of_look(_vfx_look)
		SKILL_FX.Contact.burst(parent, SKILL_FX.Contact.impact(hit_target), style if not style.is_empty() else "sun", 0.53)
	else:
		VFX.play(attack_effect, (hit_target as Node3D).global_position + Vector3.UP * VFX_PROFILES.impact_height(attack_effect), parent, 1, attack_direction)


func _tick_return(delta: float) -> void:
	if _arrived_near(defense_point, delta):
		_acquire_target()
		return
	if _threat_near():
		_acquire_target()
		if _target != null:
			return
		_state_to(MercState.RETURN_TO_DEFENSE_ZONE)
	if not _move_towards(defense_point, delta):
		velocity = Vector3.ZERO
		_acquire_target()


## REGROUP 상태. 현재 방어 구역 rally(anchor)로 복귀한다. 이동 중에는 새 target을
## 획득하지 않고(잠시 억제), 도착하면 일반 방어 AI(재탐색)로 복귀한다.
func _tick_regroup(delta: float) -> void:
	if attack_moving:
		# 공격 이동: 가는 길에 둘레의 적을 만나면 싸운다(이긴 뒤에는 지정 지점을 지킨다).
		for e in EnemyGrid3D.near(get_tree(), global_position, SIGHT_RANGE):
			if is_instance_valid(e) and e.get("alive") != false \
					and WorldCoords3D.distance_xz(e.global_position, global_position) <= SIGHT_RANGE:
				attack_moving = false
				_acquire_target()
				return
	if _arrived_near(defense_point, delta):
		attack_moving = false
		_acquire_target()
		return
	# 맞고 있거나 바로 옆에 적이 있으면 집결 중에도 반격한다(공격 이동이 아니면 집결 지점은 그대로).
	if _threat_near():
		_acquire_target()
		if _target != null:
			return
		_state_to(MercState.REGROUP)
	if not _move_towards(defense_point, delta):
		_acquire_target()


## RETREAT 상태. 중앙 Village/safe rally로 후퇴한다. 이동 중/도착 후에도 공격하지
## 않고 target도 획득하지 않는다(공격 중지). 도착 후 HOLD. 무적이 아니므로 도중
## 적의 공격으로 사망할 수 있다.
func _tick_retreat(delta: float) -> void:
	if NavigationPolicy3D.reached_xz(global_position, _retreat_point, REACH_DISTANCE):
		velocity = Vector3.ZERO
		return
	if not _move_towards(_retreat_point, delta):
		velocity = Vector3.ZERO


## 공통 지면 이동 step. dest에 도달(reach tolerance)하면 true, 경로 소진(BLOCKED)
## 또는 stuck guard로 진행 포기 시 false를 반환한다. 호출부는 false를 받으면
## 재시도 루프를 만들지 않고 bounded하게 상태를 전환해야 한다(001-5 규약).
func _move_towards(dest: Vector3, delta: float) -> bool:
	if not _nav_dest_is(dest):
		_begin_move(dest)
	if NavigationPolicy3D.reached_xz(global_position, dest, REACH_DISTANCE):
		velocity = Vector3.ZERO
		return true
	var status := NavigationPolicy3D.judge_path_status(_nav_agent, global_position, dest)
	if status == NavigationPolicy3D.PathStatus.ARRIVED:
		velocity = Vector3.ZERO
		return true
	if status == NavigationPolicy3D.PathStatus.BLOCKED:
		velocity = Vector3.ZERO
		# 문을 열자마자 내보내면 닫힌 지도로 찾은 길이 문 앞에서 끝난다. 포기하지 말고 새 지도로 다시 찾는다.
		if NavigationPolicy3D.path_outdated(_nav_query_ms):
			if Time.get_ticks_msec() - _nav_query_ms >= 500:
				_begin_move(dest)
			return true
		return false
	if _check_stuck(delta):
		velocity = Vector3.ZERO
		return false
	velocity = NavigationPolicy3D.path_follow_velocity_xz(
		global_position, _nav_agent, _get_move_speed())
	_face_velocity(delta)
	move_and_slide()
	return true


## 새 목적지 시작. target_position 설정 직후 get_next_path_position으로 path를
## 즉시 갱신해 첫 frame의 stale finished 상태로 BLOCKED 오판하는 것을 막는다.
func _begin_move(dest: Vector3) -> bool:
	_has_nav_dest = true
	_nav_dest = dest
	_stuck_timer = 0.0
	_last_move_pos = global_position
	_nav_query_ms = Time.get_ticks_msec()
	_nav_agent.target_position = dest
	_nav_agent.get_next_path_position()
	return true


## 경로를 다시 계산할지(2026-11-08 끊김 수정). 쫓는 표적처럼 목적지가 매 프레임 조금씩 움직여도
## 길찾기 질의(큰 맵에서 약 2ms)를 매 물리 프레임 하지 않는다. REPATH_DISTANCE 넘게 옮겨졌거나,
## 예전 목적지까지 경로를 다 갔는데 실제 목적지가 달라졌을 때만 다시 계산한다.
## 성문이 무너진 순간 30명 넘게 동시에 쫓으며 물리 한 번에 80ms가 걸려 수 초 멈추던 원인.
const REPATH_DISTANCE := 1.5
const REPATH_MIN_MS := 300
var _nav_query_ms := 0


func _nav_dest_is(dest: Vector3) -> bool:
	if not _has_nav_dest:
		return false
	if _nav_dest == dest:
		return true
	if WorldCoords3D.distance_xz(_nav_dest, dest) > REPATH_DISTANCE:
		return false
	# 예전 목적지까지 다 갔으면 새로 찾되, 0.3초에 한 번까지만(닿을 수 없는 목적지에서 매 프레임 재질의 방지).
	return not (_nav_agent.is_navigation_finished() and Time.get_ticks_msec() - _nav_query_ms >= REPATH_MIN_MS)


## Enemy 공격 등으로부터 HP를 감소시킨다. 0 이하가 되면 사망 처리한다.
## Player는 공격 대상이 아니므로 이 경로로 피격되지 않는다.
func take_rune_damage(amount: int) -> void:
	_receive_damage(amount, null, false)


func take_damage(amount: int) -> void:
	_receive_damage(amount, null)


func _receive_damage(amount: int, melee_attacker: EnemyActor3D, direct := true) -> void:
	if not alive or amount <= 0:
		return
	if direct:
		_receive_direct(amount, melee_attacker, null)
	else:
		_receive_hp(amount, melee_attacker, null, {"direct": false})


## 공격 출처는 이 타격의 인자로만 넘긴다. 피격 신호에서 재진입한 룬·다른 사격과 공유하지 않는다.
func _receive_direct(amount: int, melee_attacker: EnemyActor3D, shooter: EnemyActor3D, tags := {}) -> void:
	set_meta("rune_missed", false)
	if Runes3D.Combat.dodge(self):
		set_meta("rune_missed", true)
		return
	_receive_hp(amount, melee_attacker, shooter, tags)


func _receive_hp(amount: int, melee_attacker: EnemyActor3D, shooter: EnemyActor3D = null, tags := {}) -> void:
	if not alive or amount <= 0:
		return
	amount = roundi(amount * MonsterRoles3D.expose_multiplier(self))   # 2026-12-09 응시자 약점 노출
	var by: EnemyActor3D = melee_attacker if melee_attacker != null else shooter
	amount = TRAITS.hit(self, amount, by)
	if shooter != null:
		tags = tags.merged({"projectile": true})
	amount = Brews.incoming(self, amount, tags)
	amount = Runes3D.Combat.absorb(self, amount, by)
	if amount <= 0:
		return
	if tactic_shield > 0:
		var absorbed := mini(tactic_shield, amount)
		tactic_shield -= absorbed
		amount -= absorbed
		if amount <= 0:
			return
	amount = ImmortalKnight3D.on_damage(self, amount)   # 2026-12-06 발테르 갑주·불멸 / 다른 용병은 기사의 맹세
	if amount <= 0:
		return
	if melee_attacker != null and _brace_guard != null:
		amount = _brace_guard.reduce(melee_attacker, amount)
	if shooter != null:
		amount = LOW_SMOKE.Field.incoming(self, shooter, amount)
	current_hp = maxi(0, current_hp - amount)
	TRAITS.wounded(self, amount, by)
	_apply_hit_visual()
	hit_taken.emit(amount)
	if current_hp <= 0:
		TRAITS.felled(by, self)
		die()


## 사망 처리. MercenaryData.alive=false 반영, 그룹 제외, Death Ledger 기록,
## died signal 후 월드에서 제거. DAY cleanup/despawn은 queue_free를 직접 사용해
## die()를 거치지 않으므로 record가 생성되지 않는다(cleanup record 없음 보장).
func die() -> void:
	if not alive or state == MercState.DEAD:
		return
	_cancel_sidestep()
	set_meta("death_runes", ",".join(PackedStringArray(Runes3D.active(get_tree(), merc_data))))
	alive = false
	state = MercState.DEAD
	if merc_data != null:
		merc_data.alive = false
	remove_from_group("mercenaries_3d")
	death_started.emit(self)
	_apply_death_visual()
	_record_death()
	died.emit(self)
	queue_free()


## 사망 시점의 MercenaryData 정체성/전투 stat snapshot으로 DeathRecord를 생성한다.
## Actor/Node reference가 아닌 순수 snapshot만 DeathLedger에 저장하며, source_uid는
## display_name과 독립(용병 고유 id)이므로 이름이 같은 다른 용병도 서로 다른 죽음으로
## 기록된다. GameTime/DeathLedger autoload는 NodePath로 런타임 조회해 --script 테스트
## 초기 compile 시 미등록 문제를 회피한다(2D와 동일 패턴).
func _record_death() -> void:
	if merc_data == null:
		return
	var record := DeathRecord.new("")
	record.source_uid = merc_data.id
	record.source_kind = DeathRecord.SourceKind.MERCENARY
	record.display_name = merc_data.display_name
	record.class_or_type = merc_data.get_class_name()
	record.level = merc_data.level
	record.max_hp = merc_data.max_hp
	record.attack_damage = merc_data.attack_damage
	record.attack_interval = merc_data.attack_interval
	record.move_speed = merc_data.move_speed
	record.death_day = _current_death_day()
	record.death_phase = _current_death_phase()
	record.death_position = WorldCoords3D.to_logical(global_position)
	# 2026-11-17: 망령이 같은 생김새(보라 균열 망령 시트)로 돌아오도록 외형을 남긴다.
	# 공격 방식도 살아 있을 때와 같게(원거리·사거리·화살 색).
	var ranged := merc_data.is_ranged()
	record.set_metadata({
		"sprite_look": _vfx_look,
		"ranged": ranged,
		"attack_range": _attack_range(),
		"shot_color": (RangedSkills3D.SHOT_COLORS.get(merc_data.merc_class, Color.WHITE) as Color).to_html(),
		# 2026-11-18 룬: 망령이 룬을 가지고 돌아온다(잡으면 떨군다). 죽은 용병에게서는 떼어 낸다.
		"active_runes": get_meta("death_runes", ""),
		"runes": ",".join(PackedStringArray(Runes3D.strip(merc_data))),
		"traits": TRAITS.raw_of(merc_data),   # 망령이 생전 특성을 물려받는다
	})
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


## 2026-11-23 사용자: "계속 부르르르 떨면서 아군 용병 ai 고장".
## 적이 사거리 경계에서 조금씩 움직이면 공격(멈춤) ↔ 추격(한 걸음)이 매 프레임 바뀌어 떨었다
## (ai_audit 3웨이브 성문: 아군 16명 중 9명, 1초 안 상태 왕복 약 1,170회).
## 한 번 사거리에 들어온 표적은 ATTACK_HOLD_MARGIN만큼 더 멀어질 때까지 계속 공격 거리로 본다.
const ATTACK_HOLD_MARGIN := 1.2
const ATTACK_HOLD_MARGIN_RANGED := 2.0
var _in_range_target: Node = null


func _in_attack_range() -> bool:
	if _target == null or not is_instance_valid(_target) or _waiting_for_landing(_target):
		_in_range_target = null
		return false
	var reach := _attack_range(_target)
	if _target == _in_range_target:
		reach += ATTACK_HOLD_MARGIN_RANGED if merc_data != null and merc_data.is_ranged() else ATTACK_HOLD_MARGIN
	var ok := WorldCoords3D.distance_xz(global_position, _target.global_position) <= reach
	_in_range_target = _target if ok else null
	return ok


## 궁수·마법사는 멀리서 쏜다(RangedSkills3D.RANGE). 그 외는 근접 사거리.
## 2026-11-23: 밤에 불빛 밖(어둠 속)에 있는 적 e에게는 사거리가 NightLight3D.DARK_RANGE배로 준다.
func _attack_range(e: Node = null) -> float:
	if merc_data != null and merc_data.is_ranged():
		var r := RangedSkills3D.range_for(merc_data.merc_class) + (WallRampart3D.RANGE_BONUS if on_wall else 0.0)
		return r * NightLight3D.DARK_RANGE if not traits.has("night_eyes") and NightLight3D.is_dark(e) else r
	return ATTACK_RANGE


# ── 성벽 위(2026-11-21) ──────────────────────────────────────
var on_wall := false
var _wall_segment: Node3D = null
var _wall_saved_layers := Vector2i.ZERO


## 성벽 위 자리에 오른다(원거리만). 충돌을 끄고 그 자리에 선 채로 쏜다.
func mount_wall(pos: Vector3, segment: Node3D) -> void:
	if not alive:
		return
	hold_gate = null
	helps = false
	if drafted:
		set_drafted(false)
	if not on_wall:
		_wall_saved_layers = Vector2i(collision_layer, collision_mask)
	on_wall = true
	_wall_segment = segment
	collision_layer = 0
	collision_mask = 0
	velocity = Vector3.ZERO
	_target = null
	_has_nav_dest = false
	global_position = pos
	_wall_slot = pos
	defense_point = Vector3(pos.x, 0.0, pos.z)
	add_to_group(WallRampart3D.GROUP)
	_state_to(MercState.ON_WALL)


## 성벽에서 내려와 안쪽 땅에 선다(구간이 무너졌거나 다른 명령을 받았을 때).
func leave_wall() -> void:
	if not on_wall:
		return
	on_wall = false
	remove_from_group(WallRampart3D.GROUP)
	collision_layer = _wall_saved_layers.x
	collision_mask = _wall_saved_layers.y
	var down := Vector3(global_position.x, 0.0, global_position.z)
	if _wall_segment != null and is_instance_valid(_wall_segment):
		# 안쪽(구간의 +Z)으로 성벽 두께만큼 내려선다.
		var inward := _wall_segment.global_transform.basis.z.normalized()
		down += Vector3(inward.x, 0.0, inward.z) * 4.0
	global_position = down
	defense_point = down
	_wall_segment = null
	_target = null
	_has_nav_dest = false
	_acquire_target()


## 성벽 위 근접이 자리를 떠나 막으러 가는 거리(성벽을 따라).
const WALL_GUARD := 12.0
var _wall_slot := Vector3.ZERO


func _tick_wall(delta: float) -> void:
	velocity = Vector3.ZERO
	if not WallRampart3D.can_climb(_wall_segment):
		leave_wall()
		return
	if _target_invalid() or not _wall_target_ok(_target):
		_target = _wall_auto_target()
	elif merc_data != null and merc_data.is_ranged():
		# 표적 나누기: 이미 다른 아군이 끝낼 적이면 성벽 위에서도 다른 적으로 바꾼다.
		_retarget_cd -= delta
		if _retarget_cd <= 0.0:
			_retarget_cd = RETARGET_CHECK
			if _target.get("_target") != self and int(_claimed_damage().get(_target, 0)) - _get_attack_damage() >= int(_target.get("current_hp")):
				var alt := _wall_auto_target()
				if alt != null:
					_target = alt
	if _target == null:
		# 근접은 싸우러 나갔다가 자리로 돌아온다(성벽 위 직선 이동)
		_wall_walk(_wall_slot, delta)
		return
	if _in_attack_range():
		_face_towards(_target.global_position, delta)
		_attack_step()
		return
	if merc_data != null and merc_data.is_ranged():
		return
	_wall_walk(_target.global_position, delta)


func _wall_walk(dest: Vector3, delta: float) -> void:
	var step := Vector3(dest.x - global_position.x, 0.0, dest.z - global_position.z)
	if step.length() <= 0.15:
		return
	var move := step.normalized() * minf(step.length(), _get_move_speed() * delta)
	global_position += move
	velocity = move / maxf(delta, 0.001)
	_face_velocity(delta)


func _wall_target_ok(e: Node) -> bool:
	if e == null or not is_instance_valid(e) or e.get("alive") == false:
		return false
	if merc_data != null and merc_data.is_ranged():
		return WorldCoords3D.distance_xz(global_position, e.global_position) <= _attack_range(e)
	return e.get("on_wall") == true and WorldCoords3D.distance_xz(_wall_slot, e.global_position) <= WALL_GUARD


## 성벽 위 표적: 성벽에 올라온 적이 먼저. 원거리는 그다음 사거리 안의 땅 적, 근접은 성벽 위 적만(WALL_GUARD 안).
func _wall_auto_target() -> Node:
	var ranged := merc_data != null and merc_data.is_ranged()
	var best: Node = null
	var best_score := INF
	for e in (EnemyGrid3D.near(get_tree(), global_position, _attack_range() + 1.0) if ranged else EnemyGrid3D.near(get_tree(), _wall_slot, WALL_GUARD)):
		if not is_instance_valid(e) or e.get("alive") == false:
			continue
		var climbing: bool = e.get("on_wall") == true or (e as Node3D).global_position.y > 2.0
		var d := WorldCoords3D.distance_xz(global_position, e.global_position)
		if ranged:
			if d > _attack_range(e):
				continue
		elif not (e.get("on_wall") == true and WorldCoords3D.distance_xz(_wall_slot, e.global_position) <= WALL_GUARD):
			continue
		var score := _target_score(e, d) - (100.0 if climbing else 0.0)
		if score < best_score:
			best_score = score
			best = e
	return best


## TASK-021-3: 전투 중 살아 있는 상태에서 Potion 자동 소비를 시도한다(2D 계약 동일).
## 조건(HP_BELOW_RATIO)을 만족하면 1회 소비하고 현재 HP에 effect를 적용한 뒤
## _potion_consumed를 true로 두어 동일 조건에서 multi-consume을 방지한다.
## dead이면 _physics_process가 이 호출에 도달하지 않고, service도 alive false를
## 거부한다. VillageResources autoload는 NodePath로 런타임 조회한다(2D 패턴 동일).
func drink_event(id: String, before := false) -> bool:
	if not alive or current_hp <= 0 or merc_data == null or not merc_data.alive:
		return false
	if not get_meta("squad_leader", true) or merc_data.id.begins_with("wall_guard_"):
		return false
	var away := expedition_potion_use.is_valid()
	if away:
		if _potion_consumed or not expedition_bottles.has(id):
			return false
	elif not merc_data.has_potion_slot() or merc_data.potion_slot_id != id:
		return false
	if not PotionData.can_equip(id, merc_data.merc_class == MercenaryData.MercClass.MAGE):
		return false
	if not before and Brews.incapacitated(self):
		return false
	if away:
		expedition_bottles.erase(id)
	else:
		var clock := get_node("/root/GameTime")
		var day: int = clock.get_day_number()
		if clock.get_phase() != clock.Phase.NIGHT or merc_data.get_meta("last_village_potion_day", -1) == day:
			return false
		if not get_node("/root/VillageResources").spend("potion:" + id, 1):
			return false
		merc_data.potion_slot_count -= 1
		merc_data.set_meta("last_village_potion_day", day)
	_potion_consumed = true
	SoundBank.play(self, "potion_drink", global_position)
	return true


func _tick_auto_potion() -> void:
	if merc_data == null or not alive or current_hp <= 0 or not get_meta("squad_leader", true) or merc_data.id.begins_with("wall_guard_"):
		return
	if not expedition_potion_use.is_valid() and not merc_data.has_potion_slot():
		return
	if Brews.incapacitated(self):
		return
	Brews.retry(self)
	if get_meta("rune_state", {}).has("heal_block"):
		return
	var result: Dictionary
	if expedition_potion_use.is_valid():
		if _potion_consumed:
			return
		result = expedition_potion_use.call(current_hp, merc_data.max_hp)
	else:
		if not merc_data.has_potion_slot():
			return
		var clock := get_node_or_null("/root/GameTime")
		if clock == null or clock.get_phase() != clock.Phase.NIGHT:
			return
		# 같은 밤 재소환과 다음 밤까지 남는 배우 모두 용병의 마지막 사용일로 판정한다.
		var day: int = clock.get_day_number()
		_potion_consumed = int(merc_data.get_meta("last_village_potion_day", -1)) == day
		if _potion_consumed:
			return
		result = _try_personal_potion()
		if result.get("ok") == true:
			merc_data.set_meta("last_village_potion_day", day)
	if result.get("ok") == true:
		current_hp = int(result.get("new_hp", current_hp))
		_potion_consumed = true
		VFX.play(VFX_PROFILES.heal_for(_vfx_look), global_position, get_parent())
		SoundBank.play(self, "potion_drink", global_position)


func _try_personal_potion() -> Dictionary:
	if _potion_service == null:
		var service_script: GDScript = load("res://scripts/mercenary_potion_service.gd") as GDScript
		if service_script == null:
			return {}
		var res: Node = get_node_or_null("/root/VillageResources")
		_potion_service = service_script.new(res)
	return _potion_service.auto_consume(merc_data, current_hp, _potion_consumed)


func _target_invalid() -> bool:
	if _target == null or not is_instance_valid(_target):
		return true
	if _target.get("alive") == false:
		return true
	return not _can_reach(_target)


func _waiting_for_landing(e: Node) -> bool:
	return e is EnemyActor3D and e.is_airborne() and (merc_data == null or not merc_data.is_ranged())


## 2026-11-21 성벽 기어오르기: 벽을 오르는 중이거나 성벽 위에 있는 적은 원거리나 성벽 위 근접만 닿는다.
func _can_reach(e: Node) -> bool:
	if merc_data != null and merc_data.is_ranged():
		return true
	if e is EnemyActor3D and e.is_airborne():
		return false
	var high: bool = e.get("on_wall") == true or (e as Node3D).global_position.y > 2.0
	if not high:
		return not on_wall
	return on_wall and e.get("on_wall") == true


func _focus_target_invalid() -> bool:
	if _focus_target == null or not is_instance_valid(_focus_target):
		return true
	if _focus_target.get("alive") == false:
		return true
	return false


## focus target이 unreachable cooldown 중인지.
func _focus_unreachable() -> bool:
	return _focus_target == _unreachable_target and _unreachable_cooldown > 0.0


func _focus_chase_stuck(delta: float) -> bool:
	if WorldCoords3D.distance_xz(global_position, _last_focus_pos) \
			< NavigationPolicy3D.STUCK_MOVE_EPSILON_UNITS:
		_focus_stuck_timer += delta
		return _focus_stuck_timer >= FOCUS_STUCK_TIMEOUT
	_last_focus_pos = global_position
	_focus_stuck_timer = 0.0
	return false


func _mark_target_unreachable() -> void:
	_unreachable_target = _target
	_unreachable_cooldown = CHASE_RETRY_COOLDOWN
	if _target == _focus_target:
		_focus_target = null
		_focus_stuck_timer = 0.0


func _check_stuck(delta: float) -> bool:
	if WorldCoords3D.distance_xz(global_position, _last_move_pos) \
			< NavigationPolicy3D.STUCK_MOVE_EPSILON_UNITS:
		_stuck_timer += delta
		return _stuck_timer >= STUCK_TIMEOUT
	_last_move_pos = global_position
	_stuck_timer = 0.0
	return false


## 이동 방향(-Z forward 관례)으로 Visual child의 yaw를 부드럽게 맞춘다.
## root를 회전시키지 않으므로 nav/collision 볼륨은 영향받지 않는다.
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
	if _militia != null:
		_militia.set_flash(true)
	if _model3d != null:
		_model3d.set_flash(true)
	# 방패병은 붉은 번쩍임 대신 막기 그림(흰 효과)을 쓴다.
	if not MercSprite3D.play_block(_sprite, MercSprite3D.facing_from_yaw(_visual.rotation.y)):
		MercSprite3D.set_flash(_sprite, true)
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
		if _militia != null:
			_militia.set_flash(false)
		if _model3d != null:
			_model3d.set_flash(false)
		MercSprite3D.set_flash(_sprite, false)


func _on_attack_visual(attack_target: Node) -> void:
	if _militia != null and is_instance_valid(attack_target) and attack_target is Node3D:
		_militia.strike(attack_target as Node3D, _get_attack_interval())
		_militia_delta = 0.0   # 쏘는(찌르는) 순간의 자세를 한 화면은 보여 준다
		return
	if _snare_aim != null and _snare_aim.left <= 0.0:
		# 신호에는 선두를 유지하고 모델의 사격 방향은 발사 때 고정한 지점에 맞춘다.
		attack_target = get_node_or_null(^"PathSnare")
	# 직전 이동 방향으로 사격·검광이 나가지 않게 첫 프레임에 모델의 회전을 끝낸다.
	if (_model3d != null or _mora_animation != null) and is_instance_valid(attack_target) and attack_target is Node3D:
		_face_towards(attack_target.global_position, 1.0)
	if _mora_animation != null:
		_mora_animation.speed_scale = 1.0
		_mora_animation.play(&"cast", 0.04)
		_mora_animation.seek(0.0, true)
		return
	if _model3d != null:
		if not _model3d.released_now():
			_model3d.play_immediate_hit(_get_attack_interval())
		return
	var facing := MercSprite3D.facing_from_yaw(_visual.rotation.y)
	if is_instance_valid(attack_target) and attack_target is Node3D:
		var offset: Vector3 = attack_target.global_position - global_position
		if Vector2(offset.x, offset.z).length_squared() > 0.0001:
			facing = offset
	MercSprite3D.play_attack(_sprite, facing)


## death visual placeholder(월드 제거 직전 1회). VIS 교체 지점.
func _apply_death_visual() -> void:
	_visual.visible = false
	if ElementSkills3D.PRO.legacy:
		VFX.play("critical_burst", global_position + Vector3.UP * 1.5, get_parent())
	else:   # 2026-12-26 놓치지 않게 하늘로 오르는 빛기둥. 병사는 작게
		ElementSkills3D.MARKS.ally_fall(get_parent(), global_position, 1.0 if _militia == null else 0.85)


func _cancel_sidestep() -> void:
	if _sidestep != null:
		_sidestep.finish(true)


func _state_to(new_state: MercState) -> void:
	if state != new_state:
		_cancel_sidestep()
		state = new_state
		_approach_best = INF
		_approach_timer = 0.0


## 2026-11-21 사용자: "원거리만 남으면 아예 인식 못 한다"(스크린샷: 한 점에 뭉친 병사들이 맞기만 함).
## 원인: 부대원 모두 같은 집결 지점을 받으면 간격 유지(UnitSpacing3D) 때문에 한 명만 도착하고 나머지는
## RETURN/REGROUP 상태로 영영 '가는 중'이라 적을 찾지 않았다.
## - 복귀·집결 중에도 나를 때리는 적(SIGHT_RANGE 안)이나 CLOSE_THREAT 안의 적이 있으면 싸운다(공격 이동이 아닌 집결 포함).
## - 지점 RETURN_LOOSE 안에서 APPROACH_PATIENCE초 동안 더 다가가지 못하면(자리 다툼) 도착한 것으로 본다.
const CLOSE_THREAT := 8.0
const RETURN_LOOSE := 5.0
## 자리 근처가 붐벼(아군·성문 앞 혼잡) 더 못 다가가면 이 거리 안이면 도착으로 본다.
const RETURN_CROWDED := 12.0
const APPROACH_PATIENCE := 1.2
var _approach_best := INF
var _approach_timer := 0.0


func _threat_near() -> bool:
	for e in EnemyGrid3D.near(get_tree(), global_position, maxf(CLOSE_THREAT, SIGHT_RANGE)):
		if not is_instance_valid(e) or e.get("alive") == false:
			continue
		var d := WorldCoords3D.distance_xz(e.global_position, global_position)
		if d <= CLOSE_THREAT or (d <= SIGHT_RANGE and e.get("_target") == self):
			return true
	return false


## 지점에 (거의) 닿았는가: 정확히 닿았거나, 가까이서 더 못 다가가는 중(다른 유닛이 자리를 차지).
func _arrived_near(point: Vector3, delta: float) -> bool:
	var d := WorldCoords3D.distance_xz(global_position, point)
	if d <= REACH_DISTANCE:
		return true
	if d < _approach_best - 0.3:
		_approach_best = d
		_approach_timer = 0.0
		return false
	_approach_timer += delta
	return (d <= RETURN_LOOSE and _approach_timer >= APPROACH_PATIENCE) or (d <= RETURN_CROWDED and _approach_timer >= APPROACH_PATIENCE * 2.0)


## 2026-12-10 몬스터 약화 표시: 발밑 고리(선택 고리보다 바깥). 공포(공격력 감소) 회청색, 약점 노출(받는 피해 증가) 보라. 둘 다면 보라.
var _debuff_ring: MeshInstance3D = null
const DREAD_RING := Color(0.55, 0.68, 0.85)
const EXPOSE_RING := Color(0.78, 0.35, 1.0)


func _tick_debuff_ring(show: bool) -> void:
	var exposed := show and MonsterRoles3D.expose_multiplier(self) > 1.0
	var afraid := show and MonsterRoles3D.dread_multiplier(self) < 1.0
	if not exposed and not afraid:
		if _debuff_ring != null:
			_debuff_ring.visible = false
		return
	if _debuff_ring == null:
		_debuff_ring = MeshInstance3D.new()
		_debuff_ring.name = "DebuffRing"
		var mesh := TorusMesh.new()
		mesh.inner_radius = 0.95
		mesh.outer_radius = 1.3
		mesh.rings = 24
		_debuff_ring.mesh = mesh
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_debuff_ring.material_override = mat
		_debuff_ring.position = Vector3(0, 0.07, 0)
		_debuff_ring.scale = Vector3(1.0, 0.15, 1.0)
		_debuff_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_debuff_ring)
	(_debuff_ring.material_override as StandardMaterial3D).albedo_color = EXPOSE_RING if exposed else DREAD_RING
	_debuff_ring.visible = true


func is_debuff_ring_visible() -> bool:
	return _debuff_ring != null and _debuff_ring.visible


func _get_attack_damage() -> int:
	var base := (merc_data.attack_damage if merc_data != null else 0) * float(traits.get("_power", 1.0))
	var buffs := meal_effects.duplicate()
	buffs["attack"] = maxf(float(buffs.get("attack", 0.0)), maxf(expedition_attack_multiplier, meal_attack_multiplier) - 1.0)
	var arrows := merc_data != null and merc_data.merc_class == MercenaryData.MercClass.ARCHER
	var bonus := 0.2 if get_meta("rune_state", {}).has("brew_strength") else potion_attack_multiplier - 1.0
	var supply := MealBenefits.attack_multiplier(buffs, arrows, bonus)
	return roundi(float(base) * morale_multiplier * supply * tactic_attack_multiplier * MonsterRoles3D.dread_multiplier(self))


## 본인이 낀 룬으로 효과·오오라를 다시 맞춘다(장착이 바뀌면 Runes3D가 부른다).
func refresh_runes() -> void:
	var list := Runes3D.active(get_tree(), merc_data)
	if list.is_empty() and has_meta("squad_rune_source"):
		return
	rune_fx = Runes3D.effects_for(list)
	if is_inside_tree():
		RuneAura3D.apply(self, list)


## 부대원: 부대장의 룬을 절반 세기로 받는다(옅은 오오라).
func apply_squad_runes(leader_runes: Array) -> void:
	set_meta("squad_rune_source", true)
	leader_runes = leader_runes.filter(func(id): return not id in Runes3D.Config.LEADER_ONLY)
	rune_fx = Runes3D.effects_for(leader_runes, Runes3D.SQUAD_SHARE)
	if is_inside_tree():
		RuneAura3D.apply(self, leader_runes, true)


func apply_tactic_buff(speed_mult: float, attack_mult: float, seconds: float) -> void:
	tactic_speed_multiplier = speed_mult
	tactic_attack_multiplier = attack_mult
	tactic_buff_left = seconds


func apply_tactic_shield(amount: int, seconds: float) -> void:
	tactic_shield = maxi(tactic_shield, amount)
	tactic_shield_left = seconds
	VFX.play(VFX_PROFILES.heal_for(_vfx_look), global_position, get_parent())


func _tick_tactics(delta: float) -> void:
	if tactic_buff_left > 0.0:
		tactic_buff_left -= delta
		if tactic_buff_left <= 0.0:
			tactic_speed_multiplier = 1.0
			tactic_attack_multiplier = 1.0
	if tactic_shield_left > 0.0:
		tactic_shield_left -= delta
		if tactic_shield_left <= 0.0:
			tactic_shield = 0


## 버프 물약 효과(PotionData.EffectType, 퍼센트).
func apply_potion_buff(effect_type: int, amount: int) -> void:
	if effect_type == PotionData.EffectType.ATTACK_BUFF:
		potion_attack_multiplier = 1.0 + amount / 100.0
	elif effect_type == PotionData.EffectType.ARMOR_BUFF:
		potion_damage_taken_multiplier = maxf(0.1, 1.0 - amount / 100.0)
	VFX.play(VFX_PROFILES.heal_for(_vfx_look), global_position, get_parent())


## TASK-023-2 MoraleBonusHook이 최신 승수를 반영할 때 호출한다. hook 없이 직접
## 주입할 수도 있어 기본값 1.0(보너스 없음)을 유지한다.
func set_morale_multiplier(value: float) -> void:
	morale_multiplier = value


func get_morale_multiplier() -> float:
	return morale_multiplier


func _get_attack_interval() -> float:
	return (merc_data.attack_interval if merc_data != null else 1.0) * float(traits.get("_wait", 1.0)) / _fatigue()


## 2026-11-23 원정 패널티 2: 피로(노드 3개 넘게 탐험하면 그날 밤 공격·이동 속도가 느려진다).
func _fatigue() -> float:
	if merc_data == null or not merc_data.has_meta("night_fatigue"):
		return 1.0
	var factor := clampf(float(merc_data.get_meta("night_fatigue")), 0.3, 1.0)
	return Brews.Meal.fatigue_multiplier(factor, meal_effects, 0.5 if get_meta("rune_state", {}).has("brew_vigor") else 0.0)


func meal_spell_cooldown(seconds: float) -> float:
	if merc_data == null or merc_data.merc_class != MercenaryData.MercClass.MAGE:
		return seconds
	return MealBenefits.spell_cooldown(seconds, meal_effects)


func _get_move_speed() -> float:
	# MercenaryData.move_speed는 logical px/s(2D 데이터 계약). 3D world에서는
	# PX_TO_UNIT 환산값만 사용한다(비율 불변 = 밸런스 불변).
	var residue_speed := (0.75 if has_meta("monster_residue_slow") else 1.0) * float(traits.get("_speed", 1.0))
	return (merc_data.move_speed if merc_data != null else 0.0) * WorldCoords3D.PX_TO_UNIT * tactic_speed_multiplier * Runes3D.Combat.pace(self) * _fatigue() * residue_speed


func get_mercenary_id() -> String:
	return merc_data.id if merc_data != null else ""


func get_defense_zone() -> int:
	return merc_data.defense_zone if merc_data != null else MercenaryData.DefenseZone.NONE


## REGROUP 명령. 현재 지정 방어 구역 rally(anchor)로 복귀한다. 이동 중 target
## 획득은 REGROUP 상태가 억제하므로, 도착 후 일반 방어 AI(재탐색)로 복귀한다.
func regroup() -> void:
	if not alive or state == MercState.DEAD:
		return
	leave_wall()
	_target = null
	_state_to(MercState.REGROUP)


## 지점 집결(2026-11-05): 플레이어가 클릭한 곳을 새 방어 지점으로 삼아 그리로 간다.
## 가는 동안은 적을 잡지 않고(REGROUP), 도착하면 그 자리 둘레에서 싸운다. 다음 밤엔 구역 자리로 돌아간다.
## 2026-11-15: 공격 이동 중(지정 지점으로 가며 만나는 적과 싸움).
var attack_moving := false


func attack_move_to(point: Vector3) -> void:
	move_to_point(point)
	attack_moving = alive


func move_to_point(point: Vector3) -> void:
	if not alive or state == MercState.DEAD:
		return
	hold_gate = null
	helps = false
	leave_wall()
	attack_moving = false
	set_drafted(false)
	defense_point = Vector3(point.x, global_position.y, point.z)
	_target = null
	_state_to(MercState.REGROUP)


## RETREAT 명령. 중앙 Village/safe rally로 후퇴한다. 공격을 중지하고 target을
## 놓으며 도착 후 HOLD한다. 무적이 아니므로 후퇴 중에도 적의 공격으로 사망할 수 있다.
func retreat(safe_point: Vector3) -> void:
	if not alive or state == MercState.DEAD:
		return
	if _brace_guard != null:
		_brace_guard.clear()
	leave_wall()
	set_drafted(false)
	attack_moving = false
	_retreat_point = safe_point
	_target = null
	_state_to(MercState.RETREAT)


## 전술 명령으로 방어 구역/앵커(rally)를 실시간 변경한다. 새 defense_point로 nav
## 이동한다(teleport 금지). 현재 target이 새 구역과 무관하거나 너무 멀면 disengage
## (_target 클리어)하고 새 구역으로 복귀한다. REGROUP/RETREAT 중이면 새 방어 명령으로
## 일반 방어 AI로 복귀한다. stale target/permanent chase 없이 전환한다.
func set_defense_zone(zone: int, new_rally: Vector3) -> void:
	if merc_data != null:
		merc_data.set_defense_zone(zone)
	leave_wall()
	hold_gate = null   # 새 자리를 준 쪽이 hold_at으로 다시 맡긴다
	helps = false
	defense_point = new_rally
	if not alive or state == MercState.DEAD:
		return
	if state == MercState.REGROUP or state == MercState.RETREAT:
		_target = null
		if NavigationPolicy3D.reached_xz(global_position, defense_point, REACH_DISTANCE):
			_state_to(MercState.ACQUIRE_TARGET)
		else:
			_state_to(MercState.RETURN_TO_DEFENSE_ZONE)
		return
	if _target_invalid() or _target_far_from_zone():
		_target = null
		if not NavigationPolicy3D.reached_xz(global_position, defense_point, REACH_DISTANCE):
			_state_to(MercState.RETURN_TO_DEFENSE_ZONE)
		else:
			_state_to(MercState.ACQUIRE_TARGET)
	else:
		_state_to(MercState.ACQUIRE_TARGET)


## 현재 target이 새 defense_point(구역)로부터 CHASE_RETURN_DISTANCE보다 멀면
## "새 구역과 무관/너무 멀다"로 판정한다.
func _target_far_from_zone() -> bool:
	if _target == null or not is_instance_valid(_target):
		return true
	return WorldCoords3D.distance_xz(_target.global_position, defense_point) \
		> CHASE_RETURN_DISTANCE


func get_state() -> int:
	return state


func get_target() -> Node:
	return _target


## 전술 Focus Target 지정. 유효한 살아 있는 Enemy를 우선 target으로 삼는다.
## RETREAT/REGROUP/DEAD 상태에서는 즉시 전환하지 않고 해당 상태가 끝난 뒤
## 재탐색 시 focus를 우선 target으로 선택한다.
func set_focus_target(enemy: Node) -> void:
	if not alive or state == MercState.DEAD:
		return
	if enemy == null or not is_instance_valid(enemy) or enemy.get("alive") == false:
		clear_focus_target()
		return
	_focus_target = enemy
	_focus_stuck_timer = 0.0
	_last_focus_pos = global_position
	if state == MercState.RETREAT or state == MercState.REGROUP:
		return
	_acquire_target()


## focus target 해제. 현재 target이 focus였다면 놓고 기본 AI로 복귀한다.
func clear_focus_target() -> void:
	_focus_target = null
	_focus_stuck_timer = 0.0
	if state == MercState.MOVE_TO_TARGET or state == MercState.ATTACK \
			or state == MercState.ACQUIRE_TARGET:
		_acquire_target()


func get_focus_target() -> Node:
	return _focus_target


func is_focusing() -> bool:
	return _focus_target != null and is_instance_valid(_focus_target) \
		and _target == _focus_target


func get_retreat_point() -> Vector3:
	return _retreat_point


# ── 징집 지휘 ────────────────────────────────────────────

func set_drafted(on: bool) -> void:
	if on == drafted or not alive:
		return
	_cancel_sidestep()
	if on:
		leave_wall()
	drafted = on
	_order_target = null
	_target = null
	_has_nav_dest = false
	if on:
		_zone_point = defense_point
		defense_point = global_position
		_draft_arrived = true
		_state_to(MercState.DRAFTED)
	else:
		defense_point = _zone_point
		_acquire_target()
	drafted_changed.emit(drafted)


signal drafted_changed(on: bool)


## 그 자리로 가서 지킨다(징집되지 않았으면 징집한다).
func order_move(point: Vector3) -> void:
	if not alive:
		return
	_cancel_sidestep()
	set_drafted(true)
	defense_point = Vector3(point.x, global_position.y, point.z)
	_settle_best = INF
	_settle_timer = 0.0
	_draft_arrived = false
	_order_target = null
	_target = null
	_has_nav_dest = false


## 그 적을 쫓아가 공격한다(죽거나 놓치면 그 자리에서 지킨다).
func order_attack(enemy: Node) -> void:
	if not alive or enemy == null or not is_instance_valid(enemy):
		return
	_cancel_sidestep()
	set_drafted(true)
	_order_target = enemy
	_has_nav_dest = false


## 정지: 지금 자리에서 지킨다.
func order_hold() -> void:
	if not alive:
		return
	_cancel_sidestep()
	set_drafted(true)
	defense_point = global_position
	_order_target = null
	_target = null
	_has_nav_dest = false


func set_fire_at_will(on: bool) -> void:
	fire_at_will = on


func get_order_target() -> Node:
	return _order_target if _order_target != null and is_instance_valid(_order_target) else null


func _tick_drafted(delta: float) -> void:
	# 1) 공격 명령: 그 적만 쫓아가 친다.
	if _order_target != null:
		if not is_instance_valid(_order_target) or _order_target.get("alive") == false:
			_order_target = null
			defense_point = global_position
		elif _waiting_for_landing(_order_target):
			# Keep the direct order, but neither swing nor path to an aerial point.
			_target = null
			velocity = Vector3.ZERO
			return
		else:
			_target = _order_target
			if _in_attack_range():
				velocity = Vector3.ZERO
				_face_towards(_target.global_position, delta)
				_attack_step()
			elif not _move_towards(_approach_point(), delta):
				# 닿을 수 없으면 명령을 버리고 그 자리를 지킨다.
				_order_target = null
				defense_point = global_position
			return
	# 2) 이동 명령: 가는 길에는 이동을 우선하고, 대형 자리에 접근하면 그 자리의 적에 대응한다.
	if not _draft_arrived:
		if WorldCoords3D.distance_xz(global_position, defense_point) <= RETURN_LOOSE:
			_target = _drafted_auto_target()
		if _target == null:
			_draft_arrived = _settle_drafted_position(delta)
			return
		_draft_arrived = true
	# 3) 자리 지키기: 원거리는 사거리 안 자유 사격, 근접은 자리 둘레(DRAFT_ENGAGE)에 들어온 적에게 나가 싸운다.
	if _target_invalid() or not _drafted_target_ok(_target):
		_target = _drafted_auto_target()
	if _target != null:
		_settle_best = INF
		_settle_timer = 0.0
		if _in_attack_range():
			velocity = Vector3.ZERO
			_face_towards(_target.global_position, delta)
			_attack_step()
			return
		if _move_towards(_approach_point(), delta):
			return
		_mark_target_unreachable()
		_target = null
	# 4) 싸울 적이 없으면 자리로 돌아간다.
	_settle_drafted_position(delta)


func _settle_drafted_position(delta: float) -> bool:
	var rest := defense_point - global_position
	rest.y = 0.0
	var distance := rest.length()
	if distance <= DRAFT_PRECISION:
		_settle_best = INF
		_settle_timer = 0.0
		velocity = Vector3.ZERO
		return true
	if distance <= RETURN_LOOSE:
		if distance < _settle_best - 0.05:
			_settle_best = distance
			_settle_timer = 0.0
		else:
			_settle_timer += delta
	else:
		_settle_best = INF
		_settle_timer = 0.0
	if _settle_timer < DRAFT_SETTLE:
		if distance > REACH_DISTANCE:
			if _move_towards(defense_point, delta):
				return false
		else:
			velocity = rest.normalized() * minf(_get_move_speed(), distance / maxf(delta, 0.001))
			_face_velocity(delta)
			move_and_slide()
			return false
	defense_point = global_position
	_settle_best = INF
	_settle_timer = 0.0
	velocity = Vector3.ZERO
	return true


const DRAFT_SETTLE := 0.5
var _settle_best := INF
var _settle_timer := 0.0


## 지킴 중에 계속 상대해도 되는 적인가(원거리: 사거리 안, 근접: 자리 둘레 안).
func _drafted_target_ok(e: Node) -> bool:
	if e == null or not is_instance_valid(e) or e.get("alive") == false:
		return false
	if merc_data != null and merc_data.is_ranged():
		return fire_at_will and WorldCoords3D.distance_xz(global_position, e.global_position) <= _attack_range(e)
	return WorldCoords3D.distance_xz(defense_point, e.global_position) <= DRAFT_ENGAGE + _attack_range()


## 징집 상태에서 서서 칠 수 있는 적: 공격 거리 안에서 가장 가까운 적. 원거리는 자유 사격이 꺼져 있으면 쏘지 않는다.
func _drafted_auto_target() -> Node:
	var ranged := merc_data != null and merc_data.is_ranged()
	if ranged and not fire_at_will:
		return null
	var best: Node = null
	var best_d := INF
	for e in (EnemyGrid3D.near(get_tree(), global_position, _attack_range() + 1.0) if ranged else EnemyGrid3D.near(get_tree(), defense_point, DRAFT_ENGAGE)):
		if not is_instance_valid(e) or e.get("alive") == false:
			continue
		if e == _unreachable_target and _unreachable_cooldown > 0.0:
			continue
		if not _can_reach(e):
			continue
		var d := WorldCoords3D.distance_xz(global_position, e.global_position)
		var ok := d <= _attack_range(e) if ranged else WorldCoords3D.distance_xz(defense_point, e.global_position) <= DRAFT_ENGAGE
		var sc := _target_score(e, d)
		if ok and sc < best_d:
			best_d = sc
			best = e
	return best
