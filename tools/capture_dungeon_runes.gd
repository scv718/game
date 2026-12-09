extends SceneTree

## 룬 ↔ 던전 캡처(2026-12-09): 보스 노드 룬 획득 → 귀환 결과 → 용병 상세 룬 탭(보관·장착) → 다음 원정 전투 로그의 룬 효과 → 룬 공방 제단.

const OUT := "D:/game-art/rune_dungeon_20261209"


func _initialize() -> void:
	call_deferred("_run")


func _shot(name: String, frames: int = 20) -> void:
	for k in frames:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [OUT, name])
	print("SHOT ", name)


func _resolve(ex: Node) -> void:
	for k in 240:
		if ex.state != ex.State.IN_NODE:
			return
		ex.step(0.5)


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	root.size = Vector2i(1280, 720)
	DisplayServer.window_set_size(root.size)
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	time._elapsed = 10.0
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 60:
		await process_frame
	var roster := root.get_node("MercenaryRoster")
	var res := root.get_node("VillageResources")
	var dm := root.get_node("DungeonManager")
	var ex := root.get_node("DungeonExpedition")
	ex.set_auto_explore(false)
	dm.create_dungeon("ne_ruins")
	var hero := MercenaryData.new("cap_rune_kael", "카엘", MercenaryData.MercClass.SWORDSMAN)
	hero.set_meta("grade", "epic")
	hero.max_hp = 3000
	hero.attack_damage = 260
	roster.add_mercenary(hero)
	MercSprite3D.assign_look(hero.id, "iron_vanguard")
	var ui := get_first_node_in_group("expedition_ui")

	# 1) 원정: 보스까지 가서 룬을 얻는다.
	ex.begin_draft("ne_ruins")
	ex.draft_add(hero.id)
	ex.set_retreat_ratio(0.0)
	ex.depart()
	ex.step(20.5)
	var guard := 0
	while not ex.boss_cleared and guard < 12:
		guard += 1
		if ex.state == ex.State.NODE_DONE:
			ex.continue_on()
		if ex.state == ex.State.CHOOSING:
			ex.enter_node(ex.choices()[0])
		_resolve(ex)
	ui.open()
	await _shot("1_boss_rune_loot")
	ex.step(21.0)  # 창이 열려 있으면 귀환 결과로 바뀐다.
	await _shot("2_return_result")
	ui.close()

	# 2) 용병 상세 룬 탭: 던전에서 가져온 룬이 보관함에 있다 → 장착.
	time._phase = time.Phase.DAY
	time.phase_changed.emit(time.Phase.DAY, 2)
	time._elapsed = 10.0
	await process_frame
	var got := ""
	for id in Runes3D.stock(self):
		got = id
	print("RUNE_FROM_DUNGEON ", got, " stock=", Runes3D.stock(self))
	var detail: Node = load("res://scripts/merc_detail_window_3d.gd").open_in(self, hero.id)
	detail._tabs.current_tab = 2
	await _shot("3_detail_stock")
	var result: Dictionary = Runes3D.equip(self, hero, got, false)
	print("EQUIP ", result, " equipped=", Runes3D.equipped(hero))
	detail._refresh()
	detail._tabs.current_tab = 2
	await _shot("4_detail_equipped")
	detail.queue_free()

	# 3) 다음 원정: 낀 룬이 패널 전투에서 작동한다.
	ex.begin_draft("ne_crypt")
	ex.draft_add(hero.id)
	print("DEPART2 ", ex.depart())
	ex.step(20.5)
	ex.enter_node(ex.choices()[0])
	ui.open()
	for k in 16:
		ex.step(0.5)
	await _shot("5_rune_in_dungeon_battle")
	_resolve(ex)
	ui.open()
	await _shot("6_node_done_log")
	for l in ex.node_log:
		print("LOG ", l.kind, " ", l.text)
	ui.close()

	# 4) 룬 공방 제단(새 아이콘).
	for id in ["gold", "stone"]:
		res.add(id, 500)
	res.add("arcane_dust", 5)
	var smith := Runes3D.find_smith(self)
	if smith != null:
		smith.set_meta(Runes3D.META_LEVEL, 2)
		res.add("rune_known_steam", 1)
		var shop: Node = load("res://scripts/shop_interior_ui.gd").open_in(self, Runes3D.SMITH_TYPE)
		if shop != null:
			shop._show_rune_altar()
			await _shot("7_runesmith_altar")
	print("CAPTURE_DONE")
	quit(0)
