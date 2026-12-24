extends RefCounted
class_name Smithy3D

## 대장간(2026-11-20, 사용자: "대장간도 가운데 작업대 누르면 제작, 점원 누르면 업그레이드").
## 설계 문서: "장비점 = 완제품 구매·판매, 대장간 = 제작·강화·수리". 장비 아이템 체계가 아직 없으므로 첫 단계로
## 고용한 용병의 무기·방어구를 강화한다(능력치가 영구로 오른다). 모루(작업대) = 강화, 점원 = 대장간 업그레이드.
## - 무기 강화: 단계마다 공격력 +2.  방어구 강화: 단계마다 체력 +15.
## - 강화 단계 상한 = 대장간 레벨(Lv.1 → 1단계, Lv.3 → 3단계).
## - 단계 비용: 골드 30·석재 10 × 다음 단계.
## 보관: MercenaryData meta "smith_weapon" / "smith_armor"(저장에 실림), 대장간 레벨은 건물 meta "upgrade_level"(저장에 실림).

const TYPE := "svc_smithy"
const NAME := "대장간"
const META_LEVEL := "upgrade_level"
const MAX_LEVEL := 3
const LEVEL_COSTS := {2: {"gold": 80, "stone": 30, "wood": 20}, 3: {"gold": 160, "stone": 60}}
const LEVEL_EFFECTS := {1: "강화 1단계까지", 2: "강화 2단계까지", 3: "강화 3단계까지"}
const PARTS := {
	"weapon": {"name": "무기 강화", "meta": "smith_weapon", "per": 2, "stat": "공격력"},
	"armor": {"name": "방어구 강화", "meta": "smith_armor", "per": 15, "stat": "체력"},
}


static func find(tree: SceneTree) -> Node3D:
	if tree == null:
		return null
	for node in tree.get_nodes_in_group("service_buildings_3d"):
		if is_instance_valid(node) and str(node.get_meta("service_type", "")) == TYPE:
			return node
	return null


static func is_smithy(node: Variant) -> bool:
	# 건물 앞 간판도 같은 service_type 메타를 달고 있다. 간판까지 세면 저장할 때 레벨이 1로 덮인다.
	return is_instance_valid(node) and node is Node and node.is_in_group("service_buildings_3d") and str((node as Node).get_meta("service_type", "")) == TYPE


static func level(tree: SceneTree) -> int:
	var s := find(tree)
	return int(s.get_meta(META_LEVEL, 1)) if s != null else 1


static func next_cost(tree: SceneTree) -> Dictionary:
	return LEVEL_COSTS.get(level(tree) + 1, {})


static func _cost_block(tree: SceneTree, cost: Dictionary) -> String:
	var res := tree.root.get_node_or_null("VillageResources")
	for k in cost:
		if res == null or res.get_amount(k) < int(cost[k]):
			return "재료 부족"
	return ""


static func _pay(tree: SceneTree, cost: Dictionary) -> void:
	var res := tree.root.get_node("VillageResources")
	for k in cost:
		res.spend(k, int(cost[k]))


static func upgrade_block(tree: SceneTree) -> String:
	var s := find(tree)
	if s == null:
		return "대장간이 없습니다"
	if SiegeTarget3D.is_destroyed(s):
		return "무너진 대장간"
	if level(tree) >= MAX_LEVEL:
		return "최고 레벨"
	return _cost_block(tree, next_cost(tree))


static func upgrade(tree: SceneTree) -> bool:
	if upgrade_block(tree) != "":
		return false
	_pay(tree, next_cost(tree))
	find(tree).set_meta(META_LEVEL, level(tree) + 1)
	return true


static func stage_of(m: MercenaryData, part: String) -> int:
	return int(m.get_meta(str(PARTS[part].meta), 0)) if m != null else 0


static func enhance_cost(m: MercenaryData, part: String) -> Dictionary:
	var next := stage_of(m, part) + 1
	return {"gold": 30 * next, "stone": 10 * next}


## 강화할 수 없으면 이유, 할 수 있으면 "".
static func enhance_block(tree: SceneTree, m: MercenaryData, part: String) -> String:
	var s := find(tree)
	if s == null:
		return "대장간이 없습니다"
	if SiegeTarget3D.is_destroyed(s):
		return "무너진 대장간"
	if m == null or not m.alive:
		return "용병이 없습니다"
	var stage := stage_of(m, part)
	if stage >= MAX_LEVEL:
		return "최고 단계"
	if stage >= level(tree):
		return "대장간 Lv.%d 필요" % (stage + 1)
	return _cost_block(tree, enhance_cost(m, part))


static func enhance(tree: SceneTree, m: MercenaryData, part: String) -> bool:
	if enhance_block(tree, m, part) != "":
		return false
	_pay(tree, enhance_cost(m, part))
	m.set_meta(str(PARTS[part].meta), stage_of(m, part) + 1)
	if part == "weapon":
		m.attack_damage += int(PARTS.weapon.per)
	else:
		m.max_hp += int(PARTS.armor.per)
	return true
