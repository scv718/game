## Run offscreen with --position 5000,5000 --script tools/capture_dungeon_depths.gd -- OUTPUT_DIR 1 2 ...
## Use a disposable APPDATA. This runs sample battles with the current roster of enemies.
extends SceneTree

const Room := preload("res://scripts/dungeon_room_3d.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	root.size = Vector2i(1600,900)
	DisplayServer.window_set_size(root.size)
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	time._elapsed = 30.0
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 46:
		await process_frame
	var roster := root.get_node("MercenaryRoster")
	var dm := root.get_node("DungeonManager")
	var ex := root.get_node("DungeonExpedition")
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		push_error("Expected output directory followed by depths")
		quit(1)
		return
	var kind := "ne_ruins"
	dm.create_dungeon("ne_ruins")
	var ui := get_first_node_in_group("expedition_ui")
	ex.set_auto_explore(false)
	ex.begin_draft(kind)
	for unit in [["w2_spark_girl","유나",MercenaryData.MercClass.MAGE],["rose_sash_duelist","로제",MercenaryData.MercClass.SWORDSMAN],["m3_knight","세오",MercenaryData.MercClass.SWORDSMAN],["temple_healer","에린",MercenaryData.MercClass.HEALER]]:
		var m := MercenaryData.new("room_"+unit[0],unit[1],unit[2])
		m.max_hp = 260
		m.attack_damage = 15
		m.level = 6
		m.set_meta("grade","unique")
		roster.add_mercenary(m)
		MercSprite3D.assign_look(m.id,unit[0])
		ex.draft_add(m.id)
	if ex.depart() != "":
		quit(1)
		return
	ex._rng.seed = 9191
	ex.map = DungeonNodeMap.generate(ex._rng.randi(),kind == "ne_ruins")
	ex.step(20.5)
	for raw in args.slice(1):
		var depth := int(raw)
		var path := Room.depth_mesh(depth)
		if path.is_empty() or not ResourceLoader.exists(path):
			push_error("Missing room %s" % raw)
			quit(1)
			return
		ex.dungeon_id = "ne_crypt" if depth in [6,7,8,9,10,15,30,35,40,45] else "ne_ruins"
		ex.current_node = -1
		ex.state = ex.State.CHOOSING
		ex.visited.clear()
		var id: int = ex.choices()[0]
		ex.map.nodes[id].type = DungeonNodeMap.BOSS if depth % 5 == 0 else (DungeonNodeMap.ELITE if depth % 5 == 4 else DungeonNodeMap.BATTLE)
		ex.map.nodes[id]["depth"] = depth
		ex._rng.seed = 1411 + depth
		if not ex.enter_node(id):
			quit(2)
			return
		ui.open()
		for i in 9:
			await process_frame
		var stage = ui.find_child("BattleStage",true,false)
		if stage == null or not ui._title.text.contains("%d층 — %s" % [depth, Room.depth_name(depth)]) or stage._arena._shell.get_child(0).mesh.resource_path != path:
			push_error("Wrong stage for %s" % raw)
			quit(3)
			return
		ex.step(1.35)
		for i in 10:
			await process_frame
		await RenderingServer.frame_post_draw
		var target := args[0].path_join("floor_%02d" % depth)
		var scene: Image = stage._arena.get_viewport().get_texture().get_image()
		if scene.save_png(target+"_room.png") != OK or root.get_texture().get_image().save_png(target+".png") != OK:
			quit(4)
			return
		print("CHECK ",ui._title.text," ",path)
		ui.close()
		await process_frame
	quit()
