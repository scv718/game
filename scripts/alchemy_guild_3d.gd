extends RefCounted
class_name AlchemyGuild3D

## 연금술 길드(2026-11-17, 원래 연금술 공방 svc_alchemy 자리). 사용자: "연금술 길드에서 약재·버프 물약을 업그레이드.
## 업그레이드할 때마다 만들 수 있는 종류가 늘거나 효과가 오르게".
## - Lv.1: 치유 포션
## - Lv.2: 상급 치유 포션 · 힘의 물약(원정 전투 시작 시 공격력 증가) · 모든 포션 효과 +15%
## - Lv.3: 철갑 물약(원정 전투 시작 시 받는 피해 감소) · 모든 포션 효과 +30%
## 포션별 필요 레벨은 PotionData.DEFINITIONS의 "guild_level". 해금은 영구(길드가 무너지면 업그레이드만 멈춤).
## 길드 노드: 그룹 service_buildings_3d, meta service_type = svc_alchemy, 레벨은 meta "upgrade_level".

const NAME := "연금술 길드"
const SERVICE_TYPE := "svc_alchemy"
const META_LEVEL := "upgrade_level"
const MAX_LEVEL := 3
const LEVEL_COSTS := {2: {"gold": 40, "herb": 10}, 3: {"gold": 80, "herb": 20, "stone": 20}}
const EFFECT_MULT := {1: 1.0, 2: 1.15, 3: 1.3}
const EFFECTS := {2: "상급 치유 포션 · 힘의 물약 · 포션 효과 +15% · 새 물약 판매", 3: "철갑 물약 · 포션 효과 +30% · 새 물약 판매"}
## 길드 상점(2026-11-17, 사용자: "길드에서 파는 것과 테크 트리를 같이"). 레벨이 오르면 팔 수 있는 물약이 늘어난다.
## 재료(약초·달빛버섯·비전 가루)는 길드가 아니라 시장(svc_trading, VillageServices3D.DEFAULT_TRADE_PRICES)에서 산다(사용자 결정).
## id = 자원 id(포션은 "potion:" 접두), buy = 길드에서 사는 값(골드), sell = 길드에 파는 값(골드), 0이면 그 방향 없음.
## 유령 정수는 망령과 이어지는 재료라 던전 전용.
const SHOP := [
	{"id": "potion:healing_potion", "level": 1, "buy": 0, "sell": 10},
	{"id": "potion:greater_healing_potion", "level": 2, "buy": 0, "sell": 22},
	{"id": "potion:strength_draught", "level": 2, "buy": 0, "sell": 18},
	{"id": "potion:iron_skin_tonic", "level": 3, "buy": 0, "sell": 26},
]


static func shop_name(id: String) -> String:
	if id.begins_with("potion:"):
		var data := PotionData.get_definition(id.trim_prefix("potion:"))
		return data.display_name if data != null else id
	return {"herb": "약초", "mooncap": "달빛버섯", "arcane_dust": "비전 가루"}.get(id, id)


## 상점 거래를 막는 이유("" = 가능). direction = "buy"(길드에서 산다) | "sell"(길드에 판다)
static func shop_block(tree: SceneTree, entry: Dictionary, direction: String) -> String:
	if guild_level(tree) < int(entry.level):
		return "%s Lv.%d 필요" % [NAME, int(entry.level)]
	var price := int(entry.get(direction, 0))
	if price <= 0:
		return "거래 안 함"
	var res := tree.root.get_node_or_null("VillageResources") if tree != null else null
	if res == null:
		return "자원 없음"
	if direction == "buy" and res.get_amount("gold") < price:
		return "골드 부족"
	if direction == "sell" and res.get_amount(str(entry.id)) < 1:
		return "가진 것 없음"
	if direction == "sell" and str(entry.id).begins_with("potion:"):
		var reserved: int = res.get_amount("unsellable:" + str(entry.id).trim_prefix("potion:"))
		if res.get_amount(str(entry.id)) <= reserved:
			return "대체식 제조분은 판매 불가"
	var market := tree.get_first_node_in_group("village_services")
	if direction == "sell" and market != null and market.market_left() < price:
		return "오늘 시장 돈이 다 떨어짐"
	return ""


## 한 개 사고판다. 성공하면 true.
static func shop_trade(tree: SceneTree, entry: Dictionary, direction: String) -> bool:
	if shop_block(tree, entry, direction) != "":
		return false
	var res := tree.root.get_node("VillageResources")
	var price := int(entry[direction])
	var id := str(entry.id)
	var result: Dictionary
	if direction == "buy":
		result = res.apply_transaction({"gold": price}, {id: 1})
	else:
		var market := tree.get_first_node_in_group("village_services")
		result = res.apply_transaction({id: 1}, {"gold": price}, "", market.take_sale.bind(price) if market != null else Callable(), {"potion_sale": true})
	return bool(result.get("ok", false))


static func find(tree: SceneTree) -> Node3D:
	if tree == null:
		return null
	for node in tree.get_nodes_in_group("service_buildings_3d"):
		if is_instance_valid(node) and str(node.get_meta("service_type", "")) == SERVICE_TYPE:
			return node
	return null


static func is_guild(node: Variant) -> bool:
	return is_instance_valid(node) and node is Node and str((node as Node).get_meta("service_type", "")) == SERVICE_TYPE


static func level_of(node: Node) -> int:
	return int(node.get_meta(META_LEVEL, 1)) if node != null else 0


## 길드가 없는 장면(테스트·던전 단독)에서는 Lv.1로 본다.
static func guild_level(tree: SceneTree) -> int:
	var guild := find(tree)
	return level_of(guild) if guild != null else 1


static func effect_mult(tree: SceneTree) -> float:
	return float(EFFECT_MULT.get(guild_level(tree), 1.0))


## 포션을 만들 수 없는 이유(길드 레벨, "" = 가능).
static func potion_block(tree: SceneTree, potion_id: String) -> String:
	var need := PotionData.required_guild_level(potion_id)
	if guild_level(tree) < need:
		return "%s Lv.%d 필요" % [NAME, need]
	return ""


static func next_cost(node: Node) -> Dictionary:
	return LEVEL_COSTS.get(level_of(node) + 1, {})


static func upgrade_block(node: Node) -> String:
	if not is_guild(node):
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
