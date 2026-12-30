extends RefCounted
class_name MercenaryData

## TASK-014-1 최소 MercenaryData.
## 고용된 용병의 데이터를 월드 전투 Actor와 분리해 보관하는 데이터 클래스.
## 미소환/미배치 상태에서는 Roster에만 존재하고 월드 전투 Actor는 생성하지 않는다.
## 실제 NIGHT Actor spawn / DAY despawn 라이프사이클은 TASK-014-2에서 다룬다.
## level / combat stats는 prototype 값이며 영구 Save/Load는 구현하지 않는다.

## 2026-11-05: 궁수·마법사(원거리) 추가. 기존 값(SWORDSMAN=0)은 그대로 둔다.
## 2026-11-21 사용자: 외형에 맞는 직업으로 → 전사(도끼)·창병·도적·힐러 추가. 저장 값이 바뀌지 않게 뒤에 붙인다.
enum MercClass { SWORDSMAN, ARCHER, MAGE, WARRIOR, LANCER, ROGUE, HEALER }
enum DefenseZone { NONE, NORTH, EAST, SOUTH, WEST }

const CLASS_NAMES := {
	MercClass.SWORDSMAN: "SWORDSMAN",
	MercClass.ARCHER: "ARCHER",
	MercClass.MAGE: "MAGE",
	MercClass.WARRIOR: "WARRIOR",
	MercClass.LANCER: "LANCER",
	MercClass.ROGUE: "ROGUE",
	MercClass.HEALER: "HEALER",
}
const CLASS_NAMES_KO := {
	MercClass.SWORDSMAN: "검사",
	MercClass.ARCHER: "궁수",
	MercClass.MAGE: "마법사",
	MercClass.WARRIOR: "전사",
	MercClass.LANCER: "창병",
	MercClass.ROGUE: "도적",
	MercClass.HEALER: "힐러",
}
## 직업별 체력·공격 간격 배율(검사 기준, 프로토타입 값). 원거리 체력 배율(MercCandidates.RANGED_HP)과 따로 곱한다.
## 전사: 단단하고 느리게 크게 친다 / 창병: 조금 단단 / 도적: 약하지만 빠르게 친다.
const CLASS_HP := {MercClass.WARRIOR: 1.15, MercClass.LANCER: 1.05, MercClass.ROGUE: 0.85}
const CLASS_INTERVAL := {MercClass.WARRIOR: 1.2, MercClass.ROGUE: 0.75, MercClass.HEALER: 1.2}
## 힐러: 공격 대신 사거리 안에서 가장 많이 다친 아군을 공격력 x HEAL_POWER만큼 치료한다(다친 아군이 없으면 약한 마력탄).
const HEAL_POWER := 1.5


## 멀리서 싸우는 직업(궁수·마법사·힐러): 뒤에 서고 사거리가 길다.
static func class_is_ranged(c: int) -> bool:
	return c == MercClass.ARCHER or c == MercClass.MAGE or c == MercClass.HEALER


## 감시탑에 올려 쏠 수 있는 직업(궁수·마법사). 힐러는 탑에 올리지 않는다.
static func class_is_shooter(c: int) -> bool:
	return c == MercClass.ARCHER or c == MercClass.MAGE


static func class_hp(c: int, base_hp: int, ranged_ratio: float) -> int:
	return roundi(base_hp * float(CLASS_HP.get(c, 1.0)) * (ranged_ratio if class_is_ranged(c) else 1.0))


func is_ranged() -> bool:
	return class_is_ranged(merc_class)


func is_shooter() -> bool:
	return class_is_shooter(merc_class)


func get_class_name_ko() -> String:
	return CLASS_NAMES_KO.get(merc_class, "검사")

const DEFENSE_NAMES := {
	DefenseZone.NONE: "NONE",
	DefenseZone.NORTH: "NORTH",
	DefenseZone.EAST: "EAST",
	DefenseZone.SOUTH: "SOUTH",
	DefenseZone.WEST: "WEST",
}

var id: String = ""
var display_name: String = ""
var merc_class: MercClass = MercClass.SWORDSMAN
var level: int = 1
var max_hp: int = 100
var attack_damage: int = 10
var attack_interval: float = 1.0
var move_speed: float = 120.0
var alive := true
var defense_zone: DefenseZone = DefenseZone.NONE

## TASK-021-3 Mercenary 별도 Potion slot.
## battle start 전에 장착하는 Potion slot(potion_id + count)이다. TASK-021-2의
## PotionData 정의만 받으며, 실제 자동 소비/효과 적용은 MercenaryPotionService가
## 수행한다. Food와 별도 계층이며 영구 Save/Load는 구현하지 않는다(기존 data 계약).
var potion_slot_id: String = ""
var potion_slot_count: int = 0


func _init(p_id: String = "", p_name: String = "", p_class: MercClass = MercClass.SWORDSMAN) -> void:
	id = p_id
	display_name = p_name
	merc_class = p_class
	attack_interval = 1.0 * float(CLASS_INTERVAL.get(p_class, 1.0))


func get_class_name() -> String:
	return CLASS_NAMES.get(merc_class, "?")


func get_defense_name() -> String:
	return DEFENSE_NAMES.get(defense_zone, "?")


func set_defense_zone(zone: DefenseZone) -> void:
	if zone >= DefenseZone.NONE and zone <= DefenseZone.WEST:
		defense_zone = zone


func get_defense_zone() -> DefenseZone:
	return defense_zone


## TASK-021-3: Potion slot에 포션을 장착한다. 알려진 potion_id와 양수 count만
## 받아들인다. battle start 전에 장착하는 것을 전제로 한다(전투 중 재장착은 아님).
func equip_potion(potion_id: String, count: int) -> bool:
	if not PotionData.can_equip(potion_id, merc_class == MercClass.MAGE):
		return false
	potion_slot_id = potion_id
	potion_slot_count = maxi(0, count)
	return true


## TASK-021-3: Potion slot 장착을 해제한다.
func unequip_potion() -> void:
	potion_slot_id = ""
	potion_slot_count = 0


func get_potion_slot_id() -> String:
	return potion_slot_id


func get_potion_slot_count() -> int:
	return potion_slot_count


## TASK-021-3: Potion slot에 장착된 포션이 있는지.
func has_potion_slot() -> bool:
	return potion_slot_id != "" and potion_slot_count > 0
