extends Node
class_name VillageServices3D

## 통합 단계: 마을 경제·장비 서비스의 세션 수명 소유자.
## - INTERFACES 9절: VillageEconomy는 기존 VillageResources를 주입해 생성한다(새 autoload 없음).
## - INTERFACES 10절: EquipmentInventory는 세션당 하나를 생성해 필요한 서비스에 주입한다.
## - V4-004: DungeonManager의 보상 정산자로 경제 서비스를 연결한다. 연결 즉시 미정산 원정을 재요청한다.
## - 물자 패널은 VillageResources와 기본 가격표(DEFAULT_TRADE_PRICES)로 구성한다. 시장(옛 교역소)에서 사고팔 수 있다.
##   2026-10-28: 마을팀(Codex) 작업을 이어받아 첫 기본 단가를 정했다(밸런스 미검증, 이 표만 고치면 된다).
##   판매가는 구매가보다 낮다(되팔기 차익 없음). 시작 골드는 0이라 첫 거래는 판매부터다.

## 시작 물자: 건설 비용(벌목장·채석장·농장 목재 10, 성벽 2, 성문 5)을 되살렸으므로 첫 벌목장을 지을
## 목재를 메인 게임 시작 때 한 번 지급한다(없으면 목재 0에서 아무것도 못 짓는 교착). 2D·단위 테스트 장면은 0 그대로.
const STARTING_STOCK := {"wood": 30}

const DEFAULT_TRADE_PRICES := {
	"wood": {"buy": 4, "sell": 2},
	"stone": {"buy": 5, "sell": 2},
	"crop": {"buy": 3, "sell": 1},
	"meat": {"buy": 6, "sell": 3},
	"herb": {"buy": 6, "sell": 3},
	# 2026-11-17: 연금술 재료는 시장에서 산다(사용자 결정). 유령 정수는 던전 전용.
	"mooncap": {"buy": 12, "sell": 5},
	"arcane_dust": {"buy": 20, "sell": 8},
}

var economy: VillageEconomy = null
var equipment_inventory: EquipmentInventory = null


func _ready() -> void:
	add_to_group("village_services")
	economy = VillageEconomy.new(VillageResources)
	_grant_starting_stock()
	equipment_inventory = EquipmentInventory.new()
	equipment_inventory.name = "EquipmentInventory"
	add_child(equipment_inventory)
	equipment_inventory.add_to_group("equipment_inventory")
	DungeonManager.set_reward_settler(economy)
	var supply_ui := get_tree().get_first_node_in_group("village_supply_ui")
	if supply_ui != null and supply_ui.has_method("configure"):
		supply_ui.configure(VillageResources, DEFAULT_TRADE_PRICES.merged(Runes3D.market_prices()))  # 룬 재료는 시장 조건(Runes3D.market_block)에 따라 보인다


## 새 게임(재고가 비어 있을 때)에만 지급한다. 장면을 다시 열거나 이미 자원이 있으면 더하지 않는다.
func _grant_starting_stock() -> void:
	for resource_id in STARTING_STOCK:
		if VillageResources.get_amount(resource_id) > 0:
			return
	for resource_id in STARTING_STOCK:
		VillageResources.add(resource_id, int(STARTING_STOCK[resource_id]))


func _exit_tree() -> void:
	# 다음 main scene 수명의 경제 서비스와 섞이지 않도록 정산자 연결을 해제한다.
	# 미정산 보상 기록은 DungeonManager에 pending으로 남는다.
	if DungeonManager != null and DungeonManager.has_method("set_reward_settler"):
		DungeonManager.set_reward_settler(null)


func get_economy() -> VillageEconomy:
	return economy


func get_equipment_inventory() -> EquipmentInventory:
	return equipment_inventory
