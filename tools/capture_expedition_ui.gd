extends SceneTree

## 던전 원정 창 캡처(2026-11-23): 준비 · 지도 · 노드 진행 · 노드 결과 · HUD 카드 · 귀환 결과.
## 시안 D:/game-art/dungeon_ui_20261123/dungeon_ui_mock.png 과 비교용.

const OUT := "D:/game-art/dungeon_ui_20261123"


func _initialize() -> void:
	call_deferred("_run")


func _shot(name: String, frames: int = 20) -> void:
	for k in frames:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [OUT, name])
	print("SHOT ", name)


func _run() -> void:
	root.size = Vector2i(1280, 720)
	DisplayServer.window_set_size(root.size)
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	time._elapsed = 30.0
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 60:
		await process_frame
	var roster := root.get_node("MercenaryRoster")
	var res := root.get_node("VillageResources")
	var dm := root.get_node("DungeonManager")
	var ex := root.get_node("DungeonExpedition")
	dm.create_dungeon("ne_ruins")
	var mercs: Array = roster.get_alive()
	var extra := [["merc_cap_a", "카일", MercenaryData.MercClass.SWORDSMAN], ["merc_cap_b", "유나", MercenaryData.MercClass.MAGE], ["merc_cap_c", "에린", MercenaryData.MercClass.HEALER], ["merc_cap_d", "비앙", MercenaryData.MercClass.ARCHER], ["merc_cap_e", "제나", MercenaryData.MercClass.WARRIOR]]
	for x in extra:
		if mercs.size() >= 6:
			break
		var m := MercenaryData.new(x[0], x[1], x[2])
		m.max_hp = 160
		m.attack_damage = 22
		m.set_meta("grade", ["common", "rare", "unique"][mercs.size() % 3])
		roster.add_mercenary(m)
		mercs = roster.get_alive()
	res.add_food("meal_cooked_meat", 3)
	res.add_food("meal_hearty_stew", 2)
	res.add("potion:healing_potion", 4)
	res.add("potion:strength_draught", 1)
	var ui := get_first_node_in_group("expedition_ui")
	ex.begin_draft("ne_ruins")
	var ids: Array = ex.idle_mercenaries().map(func(m): return m.id)
	for i in mini(3, ids.size()):
		ex.draft_add(ids[i])
	var dm_ids: Array = ex.draft_members().map(func(x): return x.id)
	if dm_ids.size() > 0:
		ex.draft_cycle_food(dm_ids[0])
		ex.draft_cycle_potion(dm_ids[0], 0)
	if dm_ids.size() > 1:
		ex.draft_cycle_food(dm_ids[1])
		ex.draft_cycle_potion(dm_ids[1], 0)
		ex.draft_cycle_potion(dm_ids[1], 1)
	ui.open()
	await _shot("cap_1_prep")

	ex.depart()
	ex.step(20.5)
	ex.enter_node(ex.choices()[0])
	for k in 200:
		if ex.state != ex.State.IN_NODE:
			break
		ex.step(0.5)
	ex.continue_on()
	ui.open()
	await _shot("cap_2_map")

	# 전투 노드를 골라 들어간다(없으면 이벤트를 넘기고 다음 갈림길에서 다시 찾는다).
	for tries in 4:
		var pick: int = ex.choices()[0]
		for c in ex.choices():
			if ex.map.node_type(c) in [DungeonNodeMap.BATTLE, DungeonNodeMap.ELITE]:
				pick = c
		ex.enter_node(pick)
		if ex.battle != null:
			break
		for k in 40:
			if ex.state != ex.State.IN_NODE:
				break
			ex.step(0.5)
		ex.continue_on()
	for k in 14:
		ex.step(0.5)
	await _shot("cap_3_node_battle")
	for k in 200:
		if ex.state != ex.State.IN_NODE:
			break
		ex.step(0.5)
	await _shot("cap_4_node_done")

	ui.close()
	await _shot("cap_5_hud_card")

	ex.return_home()
	ex.step(21.0)
	ui.open()
	await _shot("cap_6_result")
	print("CAPTURE_DONE")
	quit(0)
