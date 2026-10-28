extends Node
class_name VillageServices3D

## 통합 단계: 마을 경제·장비 서비스의 세션 수명 소유자.
## - INTERFACES 9절: VillageEconomy는 기존 VillageResources를 주입해 생성한다(새 autoload 없음).
## - INTERFACES 10절: EquipmentInventory는 세션당 하나를 생성해 필요한 서비스에 주입한다.
## - V4-004: DungeonManager의 보상 정산자로 경제 서비스를 연결한다. 연결 즉시 미정산 원정을 재요청한다.
## - 물자 패널은 VillageResources와 기본 가격표(DEFAULT_TRADE_PRICES)로 구성한다. 교역소에서 사고팔 수 있다.
##   2026-10-28: 마을팀(Codex) 작업을 이어받아 첫 기본 단가를 정했다(밸런스 미검증, 이 표만 고치면 된다).
##   판매가는 구매가보다 낮다(되팔기 차익 없음). 시작 골드는 0이라 첫 거래는 판매부터다.

const DEFAULT_TRADE_PRICES := {
	"wood": {"buy": 4, "sell": 2},
	"stone": {"buy": 5, "sell": 2},
	"crop": {"buy": 3, "sell": 1},
	"meat": {"buy": 6, "sell": 3},
	"herb": {"buy": 6, "sell": 3},
}

var economy: VillageEconomy = null
var equipment_inventory: EquipmentInventory = null


func _ready() -> void:
	add_to_group("village_services")
	economy = VillageEconomy.new(VillageResources)
	equipment_inventory = EquipmentInventory.new()
	equipment_inventory.name = "EquipmentInventory"
	add_child(equipment_inventory)
	equipment_inventory.add_to_group("equipment_inventory")
	DungeonManager.set_reward_settler(economy)
	var supply_ui := get_tree().get_first_node_in_group("village_supply_ui")
	if supply_ui != null and supply_ui.has_method("configure"):
		supply_ui.configure(VillageResources, DEFAULT_TRADE_PRICES)


func _exit_tree() -> void:
	# 다음 main scene 수명의 경제 서비스와 섞이지 않도록 정산자 연결을 해제한다.
	# 미정산 보상 기록은 DungeonManager에 pending으로 남는다.
	if DungeonManager != null and DungeonManager.has_method("set_reward_settler"):
		DungeonManager.set_reward_settler(null)


func get_economy() -> VillageEconomy:
	return economy


func get_equipment_inventory() -> EquipmentInventory:
	return equipment_inventory
