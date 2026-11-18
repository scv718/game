extends RefCounted
class_name TrainingGround3D

## 훈련장(svc_training, 2026-11-18). 사용자 결정: 일반병은 최대 5개 부대, 훈련장을 올리면 부대당 인원이 늘어난다.
## 능력치(공격·체력) 강화는 장비점·잡화점이 맡고, 훈련장은 인원(나중에 병종 훈련)을 맡는다.
## - Lv.1: 부대당 6명(최대 30) · Lv.2: 8명(최대 40) · Lv.3: 10명(최대 50)
## 레벨은 훈련장 노드(그룹 service_buildings_3d, meta service_type = svc_training)의 meta "upgrade_level".
## 훈련장이 무너져도 이미 올린 인원은 유지(영구), 업그레이드만 멈춘다.

const NAME := "훈련장"
const SERVICE_TYPE := "svc_training"
const META_LEVEL := "upgrade_level"
const MAX_LEVEL := 3
const MAX_SQUADS := 5
const SQUAD_SIZES := {1: 6, 2: 8, 3: 10}
const LEVEL_COSTS := {2: {"gold": 50, "wood": 30}, 3: {"gold": 100, "wood": 40, "stone": 30}}


static func find(tree: SceneTree) -> Node3D:
	if tree == null:
		return null
	for node in tree.get_nodes_in_group("service_buildings_3d"):
		if is_instance_valid(node) and str(node.get_meta("service_type", "")) == SERVICE_TYPE:
			return node
	return null


static func is_ground(node: Variant) -> bool:
	return is_instance_valid(node) and node is Node and str((node as Node).get_meta("service_type", "")) == SERVICE_TYPE


static func level_of(node: Node) -> int:
	return int(node.get_meta(META_LEVEL, 1)) if node != null else 1


## 부대당 인원(훈련장이 없는 장면은 Lv.1 = 6명).
static func squad_size(tree: SceneTree) -> int:
	return int(SQUAD_SIZES.get(level_of(find(tree)), SQUAD_SIZES[1]))


## 일반병 최대 수 = 최대 부대 수 × 부대당 인원.
static func soldier_limit(tree: SceneTree) -> int:
	return MAX_SQUADS * squad_size(tree)


static func next_cost(node: Node) -> Dictionary:
	return LEVEL_COSTS.get(level_of(node) + 1, {})


static func upgrade_block(node: Node) -> String:
	if not is_ground(node):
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
