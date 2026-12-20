extends RefCounted
class_name MonsterRoles3D

## 몬스터 역할 AI 1단계 (2026-11-05 사용자 결정: LLM 없이 FSM + 역할별 판단 + 이후 집단 전술).
## 외형(MonsterSprite3D.LOOKS)마다 역할을 하나 정하고, 역할이 능력치 배율과 공격 대상 우선순위를 바꾼다.
## 판단 자체는 EnemyActor3D가 한다(이 파일은 데이터와 점수 함수만).
##
## | 외형 | 역할 | 행동 |
## | 고블린 전사·해골 전사·보스 | 돌격병 | 가장 가까운 용병·성문·건물을 친다(기존 행동) |
## | 고블린 궁수 | 원거리 | 멀리 멈춰 서서 화살을 쏜다 |
## | 늑대·거대 거미 | 암살자 | 빠르다. 넓게 살펴 약한 원거리 정예(궁수·마법사)·다친 용병을 골라 추격한다 |
## | 구울 | 광전사 | 체력이 줄수록 빠르고 세진다(분노 표시) |
## | 오염 슬라임 | 공성병 | 용병보다 성벽·건물·성문을 먼저 노리고, 건물에 큰 피해 |
## | 오크 방패병 | 호위병 | 단단하다(받는 피해 감소). 곁의 공성병·원거리를 노리는 용병을 먼저 막는다 |
## | 2026-12-06 리자드맨 창병·썩은 리자드맨·부패 멧돼지 / 투창병·화염 임프 / 임프·썩은 임프·기생 사냥개 | 돌격병 / 원거리 / 암살자 | 위와 같음 |
## | 트롤(정예) | 지휘관 | 1단계는 돌격병처럼 싸운다. 무리 지휘는 2단계 |
## | 2026-12-09 떠도는 망령 | 교란병 | 돌격병처럼 오며 곁의 용병 공격력을 떨어뜨린다(공포 오라) |
## | 2026-12-09 응시자 | 지원병 | 원거리처럼 멀리서 노려보고, 맞은 용병은 잠시 받는 피해가 늘어난다(약점 노출) |

## 교란병·지원병은 끝에 붙인다(정수값이 적 저장 role에 실리므로 앞 순서를 바꾸지 않는다).
enum Role { CHARGER, RANGED, ASSASSIN, BERSERKER, SIEGE, GUARD, COMMANDER, BOSS, DISRUPTOR, SUPPORT }

const NAMES_KO := {
	Role.CHARGER: "돌격병", Role.RANGED: "원거리", Role.ASSASSIN: "암살자", Role.BERSERKER: "광전사",
	Role.SIEGE: "공성병", Role.GUARD: "호위병", Role.COMMANDER: "지휘관", Role.BOSS: "보스",
	Role.DISRUPTOR: "교란병", Role.SUPPORT: "지원병",
}

const LOOK_ROLE := {
	"goblin_warrior": Role.CHARGER,
	"skeleton_warrior": Role.CHARGER,
	"goblin_archer": Role.RANGED,
	"wolf": Role.ASSASSIN,
	"giant_spider": Role.ASSASSIN,
	"ghoul": Role.BERSERKER,
	"corrupted_slime": Role.SIEGE,
	"orc_shieldbearer": Role.GUARD,
	"lizardman_spearman": Role.CHARGER,
	"rotten_lizardman": Role.CHARGER,
	"dire_boar": Role.CHARGER,
	"lizardman_javelin": Role.RANGED,
	"flame_imp": Role.RANGED,
	"imp": Role.ASSASSIN,
	"rotten_imp": Role.ASSASSIN,
	"parasite_hound": Role.ASSASSIN,
	"dead_kobold": Role.SIEGE,
	"rot_beetle": Role.GUARD,
	"hollow_armor": Role.GUARD,
	"starved_gnoll": Role.BERSERKER,
	"rift_stalker": Role.ASSASSIN,
	# 2026-12-09 ChatGPT 라인업 일반 13·18(새 기능 몬스터, 수치는 초안)
	"wandering_wraith": Role.DISRUPTOR,
	"the_watcher": Role.SUPPORT,
	# 정예: 지휘관(무리 대장)은 트롤·전쟁군주, 나머지는 강한 단독 역할
	"rotten_minotaur": Role.CHARGER,
	"wallbreaker": Role.SIEGE,
	"headless_knight": Role.GUARD,
	"lizardman_warlord": Role.COMMANDER,
	"rift_gargoyle": Role.ASSASSIN,  # 2026-12-09 라인업 정예 06(도약은 나중에)
	"funeral_bellkeeper": Role.COMMANDER,  # 2026-12-10 라인업 정예 09: 무리 대장 + 넓은 공포 오라(DREAD_LOOKS)
	"giant_troll": Role.COMMANDER,
	"ragged_flesh_golem": Role.BOSS,
	"crawling_flesh_mass": Role.BOSS,
}

## 능력치 배율과 행동 수치. range는 용병·거점 공격 거리(유닛, 0 = 기본 근접).
## 2026-11-23: 원거리 7 → 13(성벽 위 궁수 사거리 24와 너무 벌어져 성벽 위를 거의 못 노렸다).
const STATS := {
	Role.CHARGER: {"hp": 1.0, "damage": 1.0, "speed": 1.0, "range": 0.0, "interval": 1.0, "armor": 1.0, "siege": 1.0},
	Role.RANGED: {"hp": 0.7, "damage": 0.7, "speed": 0.95, "range": 13.0, "interval": 1.4, "armor": 1.0, "siege": 1.0},
	Role.ASSASSIN: {"hp": 0.75, "damage": 1.25, "speed": 1.4, "range": 0.0, "interval": 0.9, "armor": 1.0, "siege": 0.5},
	Role.BERSERKER: {"hp": 1.15, "damage": 1.0, "speed": 1.0, "range": 0.0, "interval": 1.0, "armor": 1.0, "siege": 1.0},
	Role.SIEGE: {"hp": 1.25, "damage": 1.0, "speed": 0.85, "range": 0.0, "interval": 1.1, "armor": 1.0, "siege": 2.5},
	Role.GUARD: {"hp": 1.4, "damage": 0.8, "speed": 0.85, "range": 0.0, "interval": 1.1, "armor": 0.75, "siege": 0.8},
	Role.COMMANDER: {"hp": 1.0, "damage": 1.0, "speed": 1.0, "range": 0.0, "interval": 1.0, "armor": 0.85, "siege": 1.0},
	Role.BOSS: {"hp": 1.0, "damage": 1.0, "speed": 1.0, "range": 0.0, "interval": 1.0, "armor": 1.0, "siege": 1.0},
	# 2026-12-09 초안: 교란병은 직접 피해보다 오라가 몫, 지원병은 약하게 쏘는 대신 약점 노출로 다른 적 피해를 키운다.
	Role.DISRUPTOR: {"hp": 1.1, "damage": 0.7, "speed": 0.9, "range": 0.0, "interval": 1.1, "armor": 1.0, "siege": 0.8},
	Role.SUPPORT: {"hp": 0.8, "damage": 0.5, "speed": 0.9, "range": 11.0, "interval": 1.6, "armor": 1.0, "siege": 0.5},
}

## 역할이 처음 나오는 웨이브(앞 웨이브는 단순하게, 차츰 다양하게).
const UNLOCK_WAVE := {
	Role.CHARGER: 1, Role.RANGED: 1, Role.SIEGE: 2, Role.GUARD: 3, Role.ASSASSIN: 4, Role.BERSERKER: 5,
	Role.COMMANDER: 1, Role.BOSS: 1,
	Role.DISRUPTOR: 6, Role.SUPPORT: 7,  # 2026-12-09 초안: 라인업의 중반·후반 등장
}
## 역할 해금보다 늦게 나오는 외형(2026-12-10 초안: 라인업 등장 시기 — 가고일 중반, 종지기 후반).
const LOOK_UNLOCK_WAVE := {"rift_gargoyle": 5, "funeral_bellkeeper": 8}

## 암살자가 표적을 찾는 범위(유닛)와 추격을 포기하는 범위.
const HUNT_RANGE := 24.0
const HUNT_GIVE_UP := 32.0
## 호위병이 지킬 동료를 찾는 범위와, 그 동료에게 다가오는 용병을 막으러 나서는 범위.
const GUARD_WARD_RANGE := 12.0
const GUARD_INTERCEPT := 7.0
## 공성병이 건물을 찾는 범위(기본 6보다 넓다).
const SIEGE_SCAN := 14.0
## 2026-12-09 초안 수치. 교란병 공포: 반경 안 용병 공격력 배율(겹쳐도 한 번만), 매 판단 틱에 DREAD_HOLD초씩 갱신.
const DREAD_RADIUS := 6.0
const DREAD_ATTACK := 0.8
const DREAD_HOLD := 0.6
## 역할과 상관없이 공포 오라를 두르는 외형과 그 반경(종지기는 종소리라 더 넓다).
const DREAD_LOOKS := {"funeral_bellkeeper": 10.0}
## 지원병 약점 노출: 맞은 용병이 EXPOSE_SECONDS 동안 받는 피해 배율(겹쳐도 한 번만, 시간만 갱신).
const EXPOSE_TAKEN := 1.25
const EXPOSE_SECONDS := 5.0
## 광전사 분노: 체력 비율이 이 아래면 분노(배율 최대치는 체력 0에 가까울수록).
const RAGE_START := 0.6
const RAGE_MAX := {"damage": 1.8, "speed": 1.45, "interval": 0.6}


## 용병에 걸린 공포·약점 노출 배율(시간이 지나면 1.0). 메타 값은 Time.get_ticks_msec() 기준 끝나는 시각.
static func dread_multiplier(merc: Node) -> float:
	var toll := bool(merc.get_meta("rune_state", {}).get("monster_toll", false))
	var passive := Time.get_ticks_msec() < int(merc.get_meta("dread_until", 0))
	return DREAD_ATTACK if toll or passive else 1.0


static func expose_multiplier(merc: Node) -> float:
	return EXPOSE_TAKEN if merc.has_meta("exposed_until") and Time.get_ticks_msec() < int(merc.get_meta("exposed_until")) else 1.0


## 이 적의 공포 오라 반경(0 = 없음).
static func dread_radius(role: int, look: String) -> float:
	return float(DREAD_LOOKS.get(look, DREAD_RADIUS if role == Role.DISRUPTOR else 0.0))


static func role_for(look: String, tier: String = "common") -> int:
	if LOOK_ROLE.has(look):
		return LOOK_ROLE[look]
	return Role.BOSS if tier == "boss" else (Role.COMMANDER if tier == "elite" else Role.CHARGER)


static func name_ko(role: int) -> String:
	return NAMES_KO.get(role, "")


static func unlocked(role: int, wave: int) -> bool:
	return wave >= int(UNLOCK_WAVE.get(role, 1))


## 외형이 이 웨이브에 나올 수 있는가(역할 해금 + 외형별 해금).
static func look_unlocked(look: String, tier: String, wave: int) -> bool:
	return unlocked(role_for(look, tier), wave) and wave >= int(LOOK_UNLOCK_WAVE.get(look, 1))


## 스폰 직후(add_child 전) 능력치 배율과 역할을 적용한다.
static func apply(enemy: Node, role: int) -> void:
	var s: Dictionary = STATS.get(role, STATS[Role.CHARGER])
	enemy.role = role
	enemy.max_hp = maxi(1, int(round(enemy.max_hp * float(s.hp))))
	enemy.current_hp = enemy.max_hp
	enemy.attack_damage = maxi(1, int(round(enemy.attack_damage * float(s.damage))))
	enemy.move_speed *= float(s.speed)
	enemy.attack_interval *= float(s.interval)
	enemy.armor = float(s.armor)
	enemy.siege_multiplier = float(s.siege)
	if float(s.range) > 0.0:
		enemy.attack_range = float(s.range)
	enemy.set_meta("role", role)


## 암살자의 표적 점수: 원거리 정예(궁수·마법사)일수록, 다쳤을수록, 가까울수록 높다.
static func hunt_score(merc: Node, from: Vector3) -> float:
	var score := 0.0
	var data = merc.get("merc_data")
	if data != null and data.has_method("is_ranged") and data.is_ranged():
		score += 10.0
	var max_hp := 1.0
	if data != null:
		max_hp = maxf(1.0, float(data.max_hp))
	score += (1.0 - clampf(float(merc.get("current_hp")) / max_hp, 0.0, 1.0)) * 6.0
	score -= WorldCoords3D.distance_xz(from, merc.global_position) * 0.25
	return score


## 광전사 분노 정도 0~1(체력 비율 RAGE_START에서 0, 0에서 1).
static func rage(hp_ratio: float) -> float:
	return clampf((RAGE_START - hp_ratio) / RAGE_START, 0.0, 1.0)
