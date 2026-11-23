extends SceneTree

## 가게 내부(2026-11-20): 시설을 누르면 내부 화면, 가운데 작업대를 누르면 만드는 창, 점원을 누르면 업그레이드·구매.
## 연금술 길드(플라스크=제조 / 점원=판매·성장), 대장간(모루=강화 / 점원=업그레이드), 룬 공방(제단=새기기·합성 / 점원=업그레이드),
## 주방·시장·식료품점(점원=주 기능). 낮엔 시간이 멈추고 나가면 다시 흐른다.

var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
	print(("PASS: " if condition else "FAIL: ") + message)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _service(kind: String) -> Node3D:
	for n in get_nodes_in_group("service_buildings_3d"):
		if str(n.get_meta("service_type", "")) == kind:
			return n
	return null


func _run() -> void:
	root.size = Vector2i(1280, 720)
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _frames(40)
	var res := root.get_node("VillageResources")
	res.add("gold", 2000)
	res.add("stone", 500)
	res.add("wood", 200)
	res.add("arcane_dust", 20)
	var supply := get_first_node_in_group("village_supply_ui")
	# 모든 가게에 배경·점원이 있다
	for kind in ShopInteriorUI.SHOPS:
		_check(ShopInteriorUI.has_shop(kind), "%s has an interior picture" % kind)
	for kind in ["svc_alchemy", "svc_smithy", "svc_runesmith", "svc_kitchen", "svc_trading"]:
		var ui: Variant = _service(kind).get_node("Interact").interact(null)
		await _frames(2)
		_check(ui is ShopInteriorUI and ui.visible and ui.kind == kind, "clicking %s enters its interior" % kind)
		_check(ui._keeper.size.y > 10 and ui._keeper_sprite.texture != null, "%s has a clerk behind the counter" % kind)
		var r: Rect2 = ui.bg_rect()
		if ui._station.visible:
			_check(r.grow(4).encloses(ui._station.get_rect()), "%s work station sits inside the picture" % kind)
		ui.close()
	var shop := ShopInteriorUI.open_in(self, "svc_alchemy")
	_check(is_zero_approx(time.get_time_scale()), "time stops inside a shop by day")
	shop.use_station()
	_check(supply.visible and supply.get_section() == "alchemy" and supply._mode_buttons["제조"].visible and not supply._mode_buttons["길드 성장"].visible, "the alchemy flask opens potion crafting")
	supply.close()
	shop.talk_to_keeper()
	_check(supply.visible and supply._mode_buttons["길드 성장"].visible and not supply._mode_buttons["제조"].visible, "the alchemy clerk sells potions and grows the guild")
	supply.close()
	shop.close()
	_check(is_equal_approx(time.get_time_scale(), 1.0), "leaving the shop resumes time")
	# 대장간: 모루 = 강화, 점원 = 업그레이드
	var merc := MercenaryData.new("forge_test", "강화 시험", MercenaryData.MercClass.SWORDSMAN)
	root.get_node("MercenaryRoster").add_mercenary(merc)
	shop = ShopInteriorUI.open_in(self, "svc_smithy")
	shop.use_station()
	await _frames(2)
	var weapon: Button = shop.find_child("Forge_forge_test_weapon", true, false)
	_check(weapon != null and not weapon.disabled, "the anvil lists hired mercenaries to enhance")
	var atk := merc.attack_damage
	weapon.pressed.emit()
	await _frames(2)
	_check(merc.attack_damage == atk + 2 and Smithy3D.stage_of(merc, "weapon") == 1, "weapon enhancement adds +2 attack")
	var again: Button = shop.find_child("Forge_forge_test_weapon", true, false)
	_check(again != null and again.disabled and again.text.contains("Lv.2"), "the next stage needs a higher smithy level (%s)" % (again.text if again != null else ""))
	shop.talk_to_keeper()
	await _frames(2)
	(shop.find_child("SmithyUpgrade", true, false) as Button).pressed.emit()
	_check(Smithy3D.level(self) == 2, "the smithy clerk upgrades the smithy")
	var hp := merc.max_hp
	_check(Smithy3D.enhance(self, merc, "armor") and merc.max_hp == hp + 15, "armor enhancement adds +15 hp")
	shop.close()
	# 룬 공방: 제단 = 새기기, 점원 = 업그레이드
	shop = ShopInteriorUI.open_in(self, "svc_runesmith")
	shop.use_station()
	await _frames(2)
	var carve: Button = shop.find_child("Carve_fire", true, false)
	_check(carve != null and not carve.disabled, "the rune altar can carve runes")
	carve.pressed.emit()
	_check(int(Runes3D.stock(self).get("fire", 0)) == 1, "carving at the altar stores a fire rune")
	shop.talk_to_keeper()
	await _frames(2)
	_check(shop.find_child("RunesmithUpgrade", true, false) != null, "the rune clerk offers the upgrade")
	shop.close()
	# 시장·식료품점: 점원 = 사고팔기
	shop = ShopInteriorUI.open_in(self, "svc_trading")
	_check(not shop._station.visible, "the market has no work station")
	shop.talk_to_keeper()
	_check(supply.visible and supply.get_section() == "trade", "the market clerk opens trading")
	supply.close()
	shop.close()
	print("SHOP_INTERIOR_ASSERTIONS=%d/%d" % [checks - failures, checks])
	print("SHOP_INTERIOR_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
