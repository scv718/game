extends RefCounted
class_name EngineerWorks3D

## 건축 길드(2026-11-17, 원래 공병소 svc_engineer 자리). 방어시설 발전 단계를 연다.
## 사용자 결정(ChatGPT 의견 반영, "건축길드로"):
## - 기본 건설(민가·목책·흙길·돌길·벌목장·농장·감시탑·옮기기)은 길드와 관계없이 항상 가능.
## - 길드 레벨로 푼 것은 **영구 해금**. 길드가 무너지면 길드 업그레이드(연구)만 멈춘다.
## - 단계: Lv.1 목책 → Lv.2 강화 목책(목책 체력 200→300) → Lv.3 석공 기술(돌 성벽).
##   돌 성벽은 중후반 목표: 길드 Lv.3 + 채석장에 광부가 있어 석재를 생산 중이어야 한다.
## - 돌 성벽은 상위 호환이 아니다: 짓기·수리가 훨씬 비싸고(석재), 무너지면 다시 세우기도 비싸다. 목책은 싸고 빨리 복구.
## 길드 노드: 그룹 service_buildings_3d, meta service_type = svc_engineer(옛 저장 호환을 위해 내부 이름 유지).
## 레벨은 meta "upgrade_level".

const QUARRY_SITE := preload("res://scripts/medieval_quarry_site_3d.gd")
const NAME := "건축 길드"
const SERVICE_TYPE := "svc_engineer"
const META_LEVEL := "upgrade_level"
const MAX_LEVEL := 3
const REINFORCE_LEVEL := 2
const STONE_WALL_LEVEL := 3
const LEVEL_COSTS := {2: {"wood": 40, "stone": 10}, 3: {"wood": 60, "stone": 60}}
const EFFECTS := {2: "강화 목책: 목책을 체력 300으로 보강", 3: "석공 기술: 돌 성벽 짓기 · 목책을 돌 성벽으로 (채석장 광부 필요)"}
## 건설 항목별 필요한 길드 레벨(적지 않은 항목은 조건 없음).
const BUILD_LEVEL := {"stone_wall": STONE_WALL_LEVEL, "gravity_orb": STONE_WALL_LEVEL, "rupture_orb": STONE_WALL_LEVEL}


static func find(tree: SceneTree) -> Node3D:
	if tree == null:
		return null
	for node in tree.get_nodes_in_group("service_buildings_3d"):
		if is_instance_valid(node) and str(node.get_meta("service_type", "")) == SERVICE_TYPE:
			return node
	return null


## 해제된 노드가 와도 안전하게(HUD의 selected_building이 이미 지워졌을 수 있다).
static func is_engineer(node: Variant) -> bool:
	# 건물 앞 간판도 같은 service_type 메타를 달고 있다. 간판까지 세면 저장할 때 레벨이 1로 덮인다.
	return is_instance_valid(node) and node is Node and node.is_in_group("service_buildings_3d") and str((node as Node).get_meta("service_type", "")) == SERVICE_TYPE


static func level_of(node: Node) -> int:
	return int(node.get_meta(META_LEVEL, 1)) if node != null else 0


static func guild_level(tree: SceneTree) -> int:
	var works := find(tree)
	return level_of(works) if works != null else 0


## 채석장에 광부가 있어 석재를 생산 중인가.
static func stone_production(tree: SceneTree) -> bool:
	if tree == null:
		return false
	for q in tree.get_nodes_in_group("site_quarry_3d"):
		if is_instance_valid(q) and q is Workplace3D and not QUARRY_SITE.miners_of(q).is_empty():
			return true
	return false


## 건설 항목(item)을 지금 지을 수 없는 이유("" = 가능). 길드가 무너져도 해금은 유지.
static func build_block(tree: SceneTree, item: String) -> String:
	if not BUILD_LEVEL.has(item):
		return ""
	var need := int(BUILD_LEVEL[item])
	if guild_level(tree) < need:
		return "%s Lv.%d 필요" % [NAME, need]
	if item in ["stone_wall", "gravity_orb", "rupture_orb"] and not stone_production(tree):
		return "채석장에 광부가 있어야 합니다"
	return ""


static func stone_block(tree: SceneTree) -> String:
	return build_block(tree, "stone_wall")


static func stone_unlocked(tree: SceneTree) -> bool:
	return stone_block(tree) == ""


static func reinforce_block(tree: SceneTree) -> String:
	return "" if guild_level(tree) >= REINFORCE_LEVEL else "%s Lv.%d 필요" % [NAME, REINFORCE_LEVEL]


static func next_cost(node: Node) -> Dictionary:
	return LEVEL_COSTS.get(level_of(node) + 1, {})


static func upgrade_block(node: Node) -> String:
	if not is_engineer(node):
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
