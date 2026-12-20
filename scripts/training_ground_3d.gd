extends RefCounted
class_name TrainingGround3D

## 훈련장(svc_training, 2026-11-18). 사용자 결정: 일반병은 최대 5개 부대, 훈련장을 올리면 부대당 인원이 늘어난다.
## 능력치(공격·체력) 강화는 장비점·잡화점이 맡고, 훈련장은 인원(나중에 병종 훈련)을 맡는다.
## 2026-12-12 사용자 결정: 일반병 상한은 민가 수가 아니라 훈련장 레벨만 따른다(SquadCapacity.soldier_cap).
## - Lv.1~5: 부대당 2/4/6/8/10명(최대 10/20/30/40/50). Lv.1은 예전 시작 민가 6채(12명)와 비슷하게 맞췄다.
## 레벨마다 마당 소품이 늘어 겉모습이 달라진다(refresh_look).
## 레벨은 훈련장 노드(그룹 service_buildings_3d, meta service_type = svc_training)의 meta "upgrade_level".
## 훈련장이 무너져도 이미 올린 인원은 유지(영구), 업그레이드만 멈춘다.

const NAME := "훈련장"
const SERVICE_TYPE := "svc_training"
const META_LEVEL := "upgrade_level"
const MAX_LEVEL := 5
const MAX_SQUADS := 5
const SQUAD_SIZES := {1: 2, 2: 4, 3: 6, 4: 8, 5: 10}
const LEVEL_COSTS := {2: {"gold": 40, "wood": 25}, 3: {"gold": 70, "wood": 35, "stone": 15},
	4: {"gold": 100, "wood": 40, "stone": 30}, 5: {"gold": 150, "wood": 60, "stone": 50}}
const LOOK_NODE := "TrainingLevelLook"
const LEVEL_DETAILS := [
	preload("res://assets/production/capital/drill2.res"),
	preload("res://assets/production/capital/drill3.res"),
	preload("res://assets/production/capital/drill4.res"),
	preload("res://assets/production/capital/drill5.res"),
]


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


## 부대당 인원(훈련장이 없는 장면은 Lv.1 = 2명).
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
	refresh_look(node)
	return true


## 레벨별 마당 소품(누적, 충돌 없음). 좌표는 TrainingDrill3D와 같은 모델 로컬 Blender (x, y) → (x, 높이, -y).
## 연습 병사 자리(가운데 줄)를 비켜 가장자리에만 둔다.
## Lv.2 뒤쪽 깃발 · Lv.3 무기걸이 · Lv.4 옆 울타리와 앞 깃발 · Lv.5 화로와 금빛 지휘 깃발.
static func refresh_look(node: Node) -> void:
	var old := node.get_node_or_null(LOOK_NODE)
	if old != null:
		old.free()
	var level := level_of(node)
	if level <= 1:
		return
	var look := Node3D.new()
	look.name = LOOK_NODE
	node.add_child(look)
	# Each layer is in world units. The service root retains the original GLB scale.
	look.scale = Vector3.ONE / node.scale
	for i in mini(level - 1, LEVEL_DETAILS.size()):
		var model := BuildingDressing3D.add_detail(look, LEVEL_DETAILS[i])
		model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
