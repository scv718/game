extends SceneTree

## 2026-11-17 연금술 길드: 업그레이드할 때마다 만들 수 있는 물약이 늘고 효과가 오른다.
## 버프 물약(힘·철갑)은 원정 전투가 시작될 때 파티원이 한 병씩 마신다.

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


func _run() -> void:
	root.get_node("GameTime").set_auto_advance(false)
	var res := root.get_node("VillageResources")
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _frames(60)
	for id in ["gold", "herb", "stone", "mooncap", "arcane_dust", "ghost_essence"]:
		res.add(id, 200)
	var guild := AlchemyGuild3D.find(self)
	_check(guild != null and AlchemyGuild3D.level_of(guild) == 1, "the town has an alchemists' guild at Lv.1")
	var crafter := PotionCraftService.new(res)
	_check(crafter.craft("healing_potion").ok, "Lv.1 brews healing potions")
	_check(crafter.craft("greater_healing_potion").reason == "guild_locked" and crafter.craft("strength_draught").reason == "guild_locked", "greater healing and strength draughts need Lv.2")
	var service := MercenaryPotionService.new(res)
	var heal := PotionData.get_definition("healing_potion")
	_check(service.effect_amount(heal) == 30, "Lv.1 healing amount 30")

	# 물자 창(연금술 구역): 길드 줄 + 잠긴 물약
	var ui := get_first_node_in_group("village_supply_ui")
	ui.open_section("alchemy")
	ui._refresh()
	ui._mode_buttons["길드 성장"].pressed.emit()
	var guild_btn: Button = ui.find_child("AlchemyGuildUpgrade", true, false)
	_check(guild_btn != null and not guild_btn.disabled and ui._guild_row.row.visible, "the alchemy panel shows the guild upgrade")
	_check(ui._potion_rows["strength_draught"].button.disabled and String(ui._potion_rows["strength_draught"].label.text).contains("잠김"), "locked potions show why")
	# 길드 상점: 물약 팔기(레벨마다 늘어남). 재료는 길드에 없고 시장에서 산다.
	_check(ui.find_child("GuildShop_buy_herb", true, false) == null and ui.find_child("GuildShop_buy_mooncap", true, false) == null, "the guild does not sell ingredients")
	ui._mode_buttons["물약 판매"].pressed.emit()
	var heal_sell: Button = ui.find_child("GuildShop_sell_healing_potion", true, false)
	var strength_sell: Button = ui.find_child("GuildShop_sell_strength_draught", true, false)
	_check(strength_sell != null and strength_sell.disabled, "selling strength draughts waits for Lv.2")
	var gold0: int = res.get_amount("gold")
	var heal0: int = crafter.get_stock("healing_potion")
	heal_sell.pressed.emit()
	_check(crafter.get_stock("healing_potion") == heal0 - 1 and res.get_amount("gold") == gold0 + 10, "selling a healing potion pays 10 gold")
	var prices: Dictionary = ui._economy.get_trade_prices()
	_check(prices.has("herb") and prices.has("mooncap") and prices.has("arcane_dust") and not prices.has("ghost_essence"), "the market sells herbs, mooncaps and arcane dust (ghost essence stays dungeon-only)")
	ui.open_section("trade")
	_check(ui._menu._title.text.begins_with("시장"), "the trading post is now the market (%s)" % ui._menu._title.text)
	ui.open_section("alchemy")
	ui._mode_buttons["길드 성장"].pressed.emit()
	guild_btn.pressed.emit()
	_check(AlchemyGuild3D.level_of(guild) == 2, "guild upgraded to Lv.2 from the panel")
	ui._refresh()
	crafter.craft("strength_draught")
	ui._refresh()
	_check(not strength_sell.disabled and AlchemyGuild3D.shop_trade(self, AlchemyGuild3D.SHOP[2], "sell"), "Lv.2 lets the guild buy strength draughts")
	_check(AlchemyGuild3D.shop_block(self, AlchemyGuild3D.SHOP[3], "sell") == "연금술 길드 Lv.3 필요", "iron skin tonic sales wait for Lv.3")
	_check(crafter.craft("greater_healing_potion").ok and crafter.craft("strength_draught").ok, "Lv.2 unlocks greater healing and strength draughts")
	_check(crafter.craft("iron_skin_tonic").reason == "guild_locked", "iron skin tonic still needs Lv.3")
	_check(service.effect_amount(heal) == 35, "Lv.2 boosts potion effects +15%% (heal %d)" % service.effect_amount(heal))
	_check(AlchemyGuild3D.upgrade(guild) and AlchemyGuild3D.level_of(guild) == 3, "guild Lv.3")
	_check(crafter.craft("iron_skin_tonic").ok, "Lv.3 unlocks the iron skin tonic")
	_check(service.effect_amount(heal) == 39 and service.effect_amount(PotionData.get_definition("strength_draught")) == 26, "Lv.3 boosts effects +30%")
	_check(AlchemyGuild3D.upgrade_block(guild) == "최고 레벨", "Lv.3 is the top level")

	# 원정 전투 시작: 버프 물약을 파티원에게 한 병씩
	var runtime = get_first_node_in_group("dungeon_runtime")
	var a: MercenaryActor3D = load("res://scenes/mercenary_3d.tscn").instantiate()
	a.merc_data = MercenaryData.new("alch_a", "가")
	var b: MercenaryActor3D = load("res://scenes/mercenary_3d.tscn").instantiate()
	b.merc_data = MercenaryData.new("alch_b", "나")
	main.add_child(a)
	main.add_child(b)
	await _frames(2)
	var base_attack := a._get_attack_damage()
	runtime._party_actors = {"alch_a": a, "alch_b": b}
	var strength_before: int = crafter.get_stock("strength_draught")
	res.add("potion:healing_potion", 1)
	_check(runtime._pack_bottles(["strength_draught", "iron_skin_tonic", "healing_potion"]), "departure reserves bottles")
	_check(crafter.get_stock("strength_draught") == strength_before - 1, "reserved at departure")
	runtime._apply_battle_start_potions()
	_check(runtime._packed_potions == ["healing_potion"], "buff draughts are drunk at battle start; healing stays packed")
	_check(crafter.get_stock("strength_draught") == strength_before - 1, "no second debit at battle start")
	_check(a._get_attack_damage() == roundi(base_attack * 1.2), "fixed strength at Lv.3")
	var hp0: int = b.current_hp
	b.take_damage(20)
	var taken := hp0 - b.current_hp
	_check(taken == 16, "the iron skin tonic reduces damage taken (20 → %d)" % taken)
	runtime._return_bottles()
	runtime._party_actors = {}

	# 저장·불러오기: 길드 레벨
	var saver := get_first_node_in_group("save_game_3d")
	_check(saver.save_slot("alchemy_test"), "save")
	main.queue_free()
	await _frames(2)
	var main_b: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main_b)
	current_scene = main_b
	await _frames(60)
	saver = get_first_node_in_group("save_game_3d")
	_check(saver.load_slot_now("alchemy_test"), "load")
	await _frames(20)
	_check(AlchemyGuild3D.level_of(AlchemyGuild3D.find(self)) == 3, "the guild level survives save/load")
	print("ALCHEMY_GUILD_ASSERTIONS=%d/%d" % [checks - failures, checks])
	print("ALCHEMY_GUILD_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
