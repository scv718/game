extends RefCounted
class_name MercCare3D

## 용병 부상·피로 관리 (2026-11-24 사용자 결정).
## - "치료소 1번(부상 회복소)": 밤 전투·던전에서 깎인 체력이 다음 날로 이어진다.
##   아침마다 저절로 최대 체력의 MORNING_RECOVERY만 회복. 치료소 병상에 눕히면 빨리 낫는다.
##   병상에 누운 동안은 원정을 못 간다. 밤이 되면 모두 일어나 방어에 나선다.
## - "목욕탕에서 피로 없애기": 원정 피로(meta night_fatigue)를 목욕(BATH_TIME초, 무료 — 2026-11-24 사용자: "씻기에 돈 넣지 마")으로 푼다.
##   목욕 중에는 원정을 못 간다. 해 질 녘까지 다 못 씻으면 피로는 그대로 남는다.
## 상태는 모두 MercenaryData meta(저장에 그대로 실림):
##   wound_hp: 다친 지금 체력(없으면 가득), in_bed: 병상, bath_left: 남은 목욕 초, night_fatigue: 피로 배율.

const TRAITS := preload("res://scripts/merc_traits_3d.gd")
const WOUND_HP := "wound_hp"
const IN_BED := "in_bed"
const BATH_LEFT := "bath_left"
const FATIGUE := "night_fatigue"

const MORNING_RECOVERY := 0.3

const INFIRMARY := "svc_infirmary"
const BATHHOUSE := "svc_bathhouse"
const META_LEVEL := "upgrade_level"
const MAX_LEVEL := 3
## 병상 수와 1분(낮 60초)에 회복하는 최대 체력 비율.
const BEDS := {1: 2, 2: 3, 3: 4}
const HEAL_PER_MIN := {1: 0.5, 2: 0.65, 3: 0.8}
## 목욕탕 자리 수와 한 번 목욕 시간(초).
const BATHS := {1: 2, 2: 3, 3: 4}
const BATH_TIME := {1: 20.0, 2: 16.0, 3: 12.0}
const LEVEL_COSTS := {
	INFIRMARY: {2: {"gold": 40, "wood": 20}, 3: {"gold": 80, "stone": 20, "herb": 5}},
	BATHHOUSE: {2: {"gold": 40, "stone": 20}, 3: {"gold": 80, "stone": 30, "wood": 20}},
}
const NAMES := {INFIRMARY: "치료소", BATHHOUSE: "목욕탕"}


# ── 체력 ─────────────────────────────────────────────────────

static func hp(m: MercenaryData) -> int:
	if m == null:
		return 0
	return clampi(int(m.get_meta(WOUND_HP, m.max_hp)), 0, m.max_hp)


static func hp_ratio(m: MercenaryData) -> float:
	return float(hp(m)) / float(maxi(1, m.max_hp)) if m != null else 0.0


static func is_wounded(m: MercenaryData) -> bool:
	return m != null and m.alive and hp(m) < m.max_hp


static func set_hp(m: MercenaryData, value: int) -> void:
	if m == null:
		return
	if value >= m.max_hp:
		if m.has_meta(WOUND_HP):
			m.remove_meta(WOUND_HP)
	else:
		m.set_meta(WOUND_HP, maxi(1, value))


static func heal(m: MercenaryData, ratio: float) -> int:
	if not is_wounded(m):
		return 0
	var before := hp(m)
	set_hp(m, before + ceili(float(m.max_hp) * ratio))
	return hp(m) - before


## 아침: 다친 용병은 최대 체력의 30%를 저절로 회복한다.
static func morning_recover(mercs: Array) -> void:
	for m in mercs:
		heal(m, MORNING_RECOVERY)


# ── 피로 ─────────────────────────────────────────────────────

static func fatigue(m: MercenaryData) -> float:
	return clampf(float(m.get_meta(FATIGUE, 1.0)), 0.3, 1.0) if m != null else 1.0


static func is_fatigued(m: MercenaryData) -> bool:
	return m != null and m.alive and fatigue(m) < 1.0


# ── 시설 ─────────────────────────────────────────────────────

static func find(tree: SceneTree, kind: String) -> Node3D:
	if tree == null:
		return null
	for node in tree.get_nodes_in_group("service_buildings_3d"):
		if is_instance_valid(node) and str(node.get_meta("service_type", "")) == kind:
			return node
	return null


static func is_facility(node: Variant) -> bool:
	return is_instance_valid(node) and node is Node and str((node as Node).get_meta("service_type", "")) in [INFIRMARY, BATHHOUSE]


static func level_of(node: Node) -> int:
	return int(node.get_meta(META_LEVEL, 1)) if node != null else 1


static func level(tree: SceneTree, kind: String) -> int:
	return level_of(find(tree, kind))


static func usable(tree: SceneTree, kind: String) -> bool:
	var node := find(tree, kind)
	return node != null and not SiegeTarget3D.is_destroyed(node)


static func bed_count(tree: SceneTree) -> int:
	return int(BEDS.get(level(tree, INFIRMARY), 2))


static func bath_count(tree: SceneTree) -> int:
	return int(BATHS.get(level(tree, BATHHOUSE), 2))


static func next_cost(node: Node) -> Dictionary:
	if node == null:
		return {}
	return (LEVEL_COSTS.get(str(node.get_meta("service_type", "")), {}) as Dictionary).get(level_of(node) + 1, {})


static func upgrade_block(node: Node) -> String:
	if not is_facility(node):
		return "업그레이드 불가"
	if level_of(node) >= MAX_LEVEL:
		return "최고 레벨"
	if SiegeTarget3D.is_destroyed(node):
		return "먼저 고치세요"
	var res := node.get_node_or_null("/root/VillageResources")
	var cost := next_cost(node)
	for k in cost:
		if res == null or res.get_amount(k) < int(cost[k]):
			return "자원 부족"
	return ""


static func upgrade(node: Node) -> bool:
	if upgrade_block(node) != "":
		return false
	var res := node.get_node("/root/VillageResources")
	var cost := next_cost(node)
	for k in cost:
		res.spend(k, int(cost[k]))
	node.set_meta(META_LEVEL, level_of(node) + 1)
	return true


# ── 병상·목욕 자리 ───────────────────────────────────────────

static func in_bed(m: MercenaryData) -> bool:
	return m != null and bool(m.get_meta(IN_BED, false))


static func in_bath(m: MercenaryData) -> bool:
	return m != null and m.has_meta(BATH_LEFT)


static func patients(mercs: Array) -> Array:
	return mercs.filter(func(m): return m.alive and in_bed(m))


static func bathers(mercs: Array) -> Array:
	return mercs.filter(func(m): return m.alive and in_bath(m))


## 원정·감시탑 등에 못 가는 이유(병상·목욕). 없으면 "".
static func busy_reason(m: MercenaryData) -> String:
	if TRAITS.in_cure(m):
		return "치료받는 중입니다"
	if in_bed(m):
		return "치료소에 누워 있습니다"
	if in_bath(m):
		return "목욕 중입니다"
	return ""
