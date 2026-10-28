extends Interactable3D
class_name ServiceInteractable3D

## 마을 시설(TownFill3D가 세운 생산·지원 시설) 클릭 진입점. 기능은 기존 도메인 화면에 위임한다.
## - 주방 → 물자 패널 요리 구역, 연금술 공방 → 포션 구역, 교역소 → 거래 구역(village_supply_ui.open_section)
## - 원정대 회관 → 원정 준비(dungeon_preparation_ui), 추모관·기록소 → 사망 기록부(death_ledger_view)
## 연결 화면이 없는 시설(대장간·창고·훈련장·치료소·공병소)은 선택되지 않는다(호버 설명만 "준비 중").

const TARGETS := {
	"svc_kitchen": ["village_supply_ui", "cooking"],
	"svc_alchemy": ["village_supply_ui", "alchemy"],
	"svc_trading": ["village_supply_ui", "trade"],
	"svc_expedition": ["dungeon_preparation_ui", ""],
	"svc_memorial": ["death_ledger_view", ""],
}

var service_type := ""


static func has_target(kind: String) -> bool:
	return TARGETS.has(kind)


func can_interact() -> bool:
	return TARGETS.has(service_type)


func interact(_interactor: Node) -> Variant:
	if not TARGETS.has(service_type):
		return null
	var target: Array = TARGETS[service_type]
	var ui := get_tree().get_first_node_in_group(String(target[0]))
	if ui == null:
		return null
	if String(target[1]) != "" and ui.has_method("open_section"):
		ui.open_section(String(target[1]))
	elif ui.has_method("open"):
		ui.open()
	return ui
