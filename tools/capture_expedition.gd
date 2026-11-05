extends SceneTree

## 원정 준비 창 캡처: 던전 발견 + 용병 4명 + 식량·물약 재고, 2명 편성 상태.

const OUT := "D:/game-art/ui_review_20261104"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	root.size = Vector2i(1280, 720)
	DisplayServer.window_set_size(root.size)
	root.get_node("GameTime").set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 40:
		await process_frame
	root.get_node("DungeonManager").create_dungeon("ne_ruins")
	var roster := root.get_node("MercenaryRoster")
	var names := [["exp_1", "검사 레온", "rare"], ["exp_2", "창병 한나", "common"], ["exp_3", "기사 브란", "epic"], ["exp_4", "용병 칼", "common"]]
	for n in names:
		var m := MercenaryData.new(n[0], n[1], MercenaryData.MercClass.SWORDSMAN)
		m.set_meta("grade", n[2])
		roster.add_mercenary(m)
	var res := root.get_node("VillageResources")
	res.add_food("stew", 3)
	res.add_food("meat", 5)
	res.add("potion:healing_potion", 4)
	var ui := get_first_node_in_group("dungeon_preparation_ui")
	ui.open_dungeon("ne_ruins")
	ui.toggle_member("exp_1")
	await _shot(ui, "expedition_one")
	ui.toggle_member("exp_3")
	ui.select_food("stew")
	ui._change_potions(1)
	ui._change_potions(1)
	await _shot(ui, "expedition_ready")
	print("CAPTURE_DONE")
	quit(0)


func _shot(_ui: Node, name: String) -> void:
	for i in 20:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/win_%s.png" % [OUT, name])
