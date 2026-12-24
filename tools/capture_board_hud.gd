extends SceneTree

## 시간판 HUD 검수 캡처(2026-12-22). 실제 main_3d 장면을 띄워 PNG로 저장한다. 헤드리스로는 그림이 나오지 않는다.
## 사용: Godot --audio-driver Dummy --path . -s res://tools/capture_board_hud.gd -- 폴더 가로 세로 장면...
## 장면: town build worker dusk post squad night fight

var main: Node
var ui: Control
var out := ""
var size := Vector2i(1920, 1080)


func _initialize() -> void:
	_run.call_deferred()


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _shot(shot_name: String) -> void:
	ui._refresh()
	await _frames(6)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s_%d.png" % [out, shot_name, size.x])
	print("CAPTURED ", shot_name, " camera ", main.get_node("CameraController3D").position)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0]
	size = Vector2i(int(args[1]), int(args[2]))
	var want := args.slice(3)
	# 사용자 화면을 덮지 않게 저장된 전체화면 설정을 이번 실행에서만 끈다(저장하지 않는다).
	root.get_node("GameSettings").fullscreen = false
	root.get_node("GameSettings").confine_mouse = false
	root.get_node("GameSettings").apply_display()
	root.content_scale_size = Vector2i.ZERO
	root.size = size
	root.position = Vector2i(10000, 10000)
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	main = load("res://scenes/main_3d.tscn").instantiate()
	main.get_node("CameraController3D").edge_scroll_enabled = false
	root.add_child(main)
	current_scene = main
	await _frames(20)
	ui = get_first_node_in_group("command_hud_3d")
	print("SIZE ", root.size, " ", ui.get_viewport_rect().size, " k ", ui.k)
	var looks := ["m2_veteran", "fortress_guardian", "shortwand_elven_mage", "navy_musketeer", "moon_selene", "crossbow_ranger", "iron_vanguard"]
	root.get_node("InnCapacity")._level = 4   # 검수용: 용병 일곱을 바로 받는다
	for i in looks.size():
		MercSprite3D.assign_look(looks[i], looks[i])
		var merc := MercenaryData.new()
		merc.id = looks[i]
		merc.display_name = ["가렛", "하준", "제나", "란", "셀레나", "세오", "칼렌"][i]
		merc.level = [6, 5, 4, 8, 6, 3, 2][i]
		merc.set_meta("grade", ["rare", "rare", "rare", "legendary", "unique", "common", "common"][i])
		merc.set_defense_zone(MercenaryData.DefenseZone.WEST)
		root.get_node("MercenaryRoster").add_mercenary(merc)
	var resources := root.get_node("VillageResources")
	resources.add("gold", 300)
	resources.add("wood", 90)
	resources.add("stone", 60)
	await _frames(60)
	var squads := get_first_node_in_group("squad_roster_3d")
	squads.assign_elite(squads.squads[0].id, "crossbow_ranger")
	squads.assign_elite(squads.squads[1].id, "iron_vanguard")
	squads.set_post(squads.squads[1].id, "front")
	squads.set_post(squads.squads[3].id, "square")
	DefensePosts3D.assign_merc(self, "m2_veteran", "front")
	DefensePosts3D.assign_merc(self, "shortwand_elven_mage", "camp")
	if "town" in want:
		await _shot("town")
	if "build" in want:
		ui.toggle_build()
		await _shot("build")
		ui.toggle_build()
	if "worker" in want:
		var hall: Array = ui.Shelf.sites(self)
		for site in hall:
			ui.fill_site(site)
		ui.fill_site(hall[0])
		ui.drop_worker(root.get_node("WorkerRoster").get_workers_for_workplace(hall[0])[0], null)
		if not hall.is_empty():
			ui.select_structure(hall[0])
		await _shot("worker")
		ui.close_context()
	if "dusk" in want:
		time.advance(time.get_phase_duration() * 0.8)
		for i in 2:
			var dead := DeathRecord.new("")
			dead.source_uid = "capture_dead_%d" % i
			dead.source_kind = DeathRecord.SourceKind.MERCENARY
			dead.display_name = "검수 전사자 %d" % i
			dead.death_day = 1
			root.get_node("DeathLedger").record_death(dead.to_snapshot())
		await _shot("dusk")
	if "post" in want or "squad" in want:
		ui.toggle_elites()
		await _frames(90)
		await _shot("post")
		if "squad" in want and squads.squads.size() > 0:
			ui._select_squad(squads.squads[0].id)
			await _shot("squad")
			ui._select_slot(0)
			await _shot("elite")
	if "night" in want or "fight" in want:
		time.advance(time.get_phase_duration() + 0.1)
		await _frames(80)
		if "night" in want:
			await _shot("night")
		if "fight" in want:
			ui._select_squad(squads.squads[0].id)
			time.set_auto_advance(true)
			await _frames(900)
			await _shot("fight")
	print("CAPTURE_DONE")
	quit(0)
