extends Interactable3D
class_name ServiceInteractable3D

## 마을 시설(TownFill3D가 세운 생산·지원 시설) 클릭 진입점. 기능은 기존 도메인 화면에 위임한다.
## - 주방 → 물자 패널 요리 구역, 연금술 공방 → 포션 구역, 교역소 → 거래 구역(village_supply_ui.open_section)
## - 원정대 회관 → 원정 준비(expedition_ui, 2026-11-23 노드 지도 원정), 추모관·기록소 → 사망 기록부(death_ledger_view)
## 연결 화면이 없는 시설(대장간·창고·훈련장·치료소·공병소)은 선택되지 않는다(호버 설명만 "준비 중").

const TARGETS := {
	"svc_kitchen": ["village_supply_ui", "cooking"],
	"svc_alchemy": ["village_supply_ui", "alchemy"],
	"svc_trading": ["village_supply_ui", "trade"],
	"svc_expedition": ["expedition_ui", ""],
	"svc_memorial": ["death_ledger_view", ""],
	## 2026-11-24: 치료소(병상 회복)·목욕탕(피로 풀기) = CareUI3D.
	"svc_infirmary": ["care_ui", "infirmary"],
	"svc_bathhouse": ["care_ui", "bath"],
	## 2026-11-17: 건축 길드(옛 공병소)는 별도 화면 없이 선택 창(레벨·업그레이드)만 띄운다.
	"svc_engineer": ["", ""],
	## 2026-11-18: 훈련장도 선택 창(레벨·업그레이드)만 띄운다.
	"svc_training": ["", ""],
	"svc_runesmith": ["", ""],
	## 2026-11-20: 대장간 = 가게 내부(모루 강화·점원 업그레이드).
	"svc_smithy": ["", ""],
	## 2027-01-02: 네 길드는 이름만 보여 준다(기능은 나중에).
	"guild_fighters": ["", ""], "guild_mages": ["", ""], "guild_hunters": ["", ""], "guild_shadows": ["", ""],
}
## 2026-11-20 가게 내부 화면으로 들어가는 시설(ShopInteriorUI: 가운데 작업대 + 점원).
const INTERIOR := ["svc_alchemy", "svc_smithy", "svc_runesmith", "svc_kitchen", "svc_trading"]

var service_type := ""


static func has_target(kind: String) -> bool:
	return TARGETS.has(kind)


func can_interact() -> bool:
	return TARGETS.has(service_type)


func interact(_interactor: Node) -> Variant:
	if not TARGETS.has(service_type):
		return null
	if service_type in INTERIOR and ShopInteriorUI.has_shop(service_type):
		return ShopInteriorUI.open_in(get_tree(), service_type)
	var target: Array = TARGETS[service_type]
	if String(target[0]) == "":
		return null
	var ui := get_tree().get_first_node_in_group(String(target[0]))
	if ui == null:
		return null
	if String(target[1]) != "" and ui.has_method("open_section"):
		ui.open_section(String(target[1]))
	elif ui.has_method("open"):
		ui.open()
	return ui
