extends SceneTree

## 통합 검증(마을 시설 연결): 실제 res://scenes/main_3d.tscn 안의 생산·지원 시설이 기능 화면을 연다.
## - TownFill3D가 시설 11종을 service_buildings_3d 그룹으로 세운다.
## - 주방 → 물자 패널 요리 구역(포션 행 숨김), 연금술 공방 → 포션 구역(요리 행 숨김), 교역소 → 거래 탭.
## - 원정대 회관 → 원정 준비 화면, 추모관 → 사망 기록부. 연결 화면이 없는 시설은 상호작용하지 않는다.
## - 식료품점(open)은 전체 구역으로 되돌아간다.
## - 기본 가격표가 주입되어 교역소에서 실제 판매가 VillageResources에 반영된다(목재 10 판매 → 골드 +20).

const MAIN_SCENE := "res://scenes/main_3d.tscn"
const EXPECTED := 26
const MAX_FRAMES := 600

var _frame := 0
var _checks := 0
var _failures := 0
var _main: Node = null
var _done := false


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if cond:
		print("PASS: " + msg)
	else:
		print("FAIL: " + msg)
		_failures += 1


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame == 1:
		root.get_node("GameTime").set_auto_advance(false)
		root.get_node("ThreatSystem").set_auto_grow(false)
		_main = (load(MAIN_SCENE) as PackedScene).instantiate()
		root.add_child(_main)
		current_scene = _main
	elif _frame == 30:
		_run()
	if _done or _frame > MAX_FRAMES:
		if not _done:
			print("VILLAGE_FACILITY_RESULT=TIMEOUT")
		print("VILLAGE_FACILITY_ASSERTIONS=%d/%d" % [_checks - _failures, EXPECTED])
		var ok := _done and _failures == 0 and _checks == EXPECTED
		print("VILLAGE_FACILITY_RESULT=%s" % ("PASS" if ok else "FAIL"))
		quit(0 if ok else 1)
		return true
	return false


func _service(kind: String) -> Node3D:
	for n in get_nodes_in_group("service_buildings_3d"):
		if n.get_meta("service_type", "") == kind:
			return n
	return null


func _interact(kind: String) -> Variant:
	var n := _service(kind)
	if n == null:
		return null
	var area := n.get_node_or_null("Interact") as Interactable3D
	if area == null or not area.can_interact():
		return null
	return area.interact(null)


func _visible_rows(panel: Node, field: String) -> int:
	var count := 0
	for row in (panel.get(field) as Dictionary).values():
		if (row["row"] as Control).visible:
			count += 1
	return count


func _run() -> void:
	var kinds := {}
	for n in get_nodes_in_group("service_buildings_3d"):
		kinds[n.get_meta("service_type", "")] = true
	_check(kinds.size() == 12 and kinds.has("svc_runesmith"), "TownFill3D raises 12 facility kinds (%d)" % kinds.size())
	for k in ["svc_kitchen", "svc_alchemy", "svc_trading", "svc_expedition", "svc_memorial"]:
		_check(_service(k) != null and _service(k).get_node_or_null("Interact") is ServiceInteractable3D,
			"%s has a click area" % k)
	# 2026-11-20: 대장간도 가게 내부로 들어간다(모루 강화·점원 업그레이드).
	var smithy := _service("svc_smithy")
	_check(smithy != null and smithy.get_node_or_null("Interact") is ServiceInteractable3D, "the smithy now has a click area")
	var shop: Variant = _interact("svc_smithy")
	_check(shop is ShopInteriorUI and shop.visible and shop.kind == "svc_smithy", "clicking the smithy enters its interior")
	shop.close()

	var panel := get_first_node_in_group("village_supply_ui")
	# 2026-11-20 가게 내부: 시설을 누르면 내부 화면, 작업대(솥·플라스크)나 점원을 누르면 물자 창
	_interact("svc_kitchen").use_station()
	_check(panel.visible and panel.get_section() == "cooking", "kitchen opens the supply panel at cooking")
	_check(_visible_rows(panel, "_recipe_rows") > 0 and _visible_rows(panel, "_potion_rows") == 0,
		"kitchen shows recipes only")
	panel.close()
	var alchemy_shop: ShopInteriorUI = _interact("svc_alchemy")
	alchemy_shop.use_station()
	_check(panel.visible and panel.get_section() == "alchemy", "alchemy workshop opens the potion section")
	_check(_visible_rows(panel, "_potion_rows") > 0 and _visible_rows(panel, "_recipe_rows") == 0,
		"alchemy workshop shows potions only")
	_check(panel._mode_buttons["제조"].visible and not panel._mode_buttons["길드 성장"].visible, "the flask opens crafting only")
	panel.close()
	alchemy_shop.talk_to_keeper()
	_check(panel.visible and not panel._mode_buttons["제조"].visible and panel._mode_buttons["길드 성장"].visible and panel._mode_buttons["물약 판매"].visible, "the clerk opens selling and guild growth")
	panel.close()
	alchemy_shop.close()
	_interact("svc_trading").talk_to_keeper()
	var tabs: TabContainer = panel.get("_tabs")
	_check(panel.visible and panel.get_section() == "trade" and tabs.current_tab == 1,
		"trading post opens the trade tab")
	_check(not (panel.get("_trade_rows") as Dictionary).is_empty(), "default price table lists tradable goods")

	# 실제 판매: 목재 10 → 골드 +20(판매가 2)
	var res := root.get_node("VillageResources")
	res.add("wood", 10)
	var gold_before: int = res.get_amount("gold")
	var wood_before: int = res.get_amount("wood")
	var economy: RefCounted = panel.get("_economy")
	_check(economy.get_resource_price("wood", "sell") == 2, "wood sells for 2 gold")
	var sold: Dictionary = economy.sell_resource("facility_test_sell", "wood", 10)
	_check(bool(sold.get("ok", false)),
		"selling succeeds")
	_check(res.get_amount("gold") == gold_before + 20 and res.get_amount("wood") == wood_before - 10,
		"sale settles in VillageResources (gold +20, wood -10)")
	panel.close()
	panel.open()
	_check(panel.get_section() == "" and _visible_rows(panel, "_recipe_rows") > 0 \
			and _visible_rows(panel, "_potion_rows") > 0, "management shortcut restores the full panel")
	panel.close()

	for building in get_nodes_in_group("core_buildings_3d"):
		if building.get_core_type() == "grocery":
			building.get_node("Interact").interact(null)
			ShopInteriorUI.find(self).talk_to_keeper()
			break
	_check(panel.get_section() == "grocery" and panel._shelf.has_node("Product_meat") and not panel._shelf.has_node("Product_wood"), "grocery offers priced food ingredients")
	panel.close()

	if ShopInteriorUI.find(self) != null:
		ShopInteriorUI.find(self).close()
	var prep: Variant = _interact("svc_expedition")
	# 2026-11-23: 원정대 회관은 노드 지도 원정 창(ExpeditionUI3D)을 연다.
	_check(prep != null and prep.is_in_group("expedition_ui"), "expedition hall opens expedition prep")
	if prep != null and prep.has_method("close"):
		prep.close()
	# 2026-11-24: 치료소·목욕탕은 CareUI3D를 연다.
	var care_ui: Variant = _interact("svc_infirmary")
	_check(care_ui != null and care_ui.is_in_group("care_ui") and care_ui.section() == "infirmary", "infirmary opens the care window")
	care_ui = _interact("svc_bathhouse")
	_check(care_ui != null and care_ui.is_in_group("care_ui") and care_ui.section() == "bath", "bathhouse opens the bath window")
	if care_ui != null:
		care_ui.close()
	if prep != null and prep.has_method("close"):
		prep.close()
	var ledger: Variant = _interact("svc_memorial")
	_check(ledger != null and ledger.is_in_group("death_ledger_view") and ledger.visible,
		"memorial opens the death ledger")
	if ledger != null and ledger.has_method("close"):
		ledger.close()
	_check(not get_root().get_tree().paused, "facility screens leave the game unpaused after closing")
	_done = true
