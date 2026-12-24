extends SceneTree

## 내부 창 검수 캡처(2026-12-23). 실제 main_3d 장면에서 창을 하나씩 열어 PNG로 저장한다. 헤드리스로는 그림이 나오지 않는다.
## 사용: Godot --audio-driver Dummy --path . -s res://tools/capture_window_rooms.gd -- 폴더 가로 세로 창...
## 창: merc inn kitchen market alchemy smithy forge rune squad squad_night ledger map letters care options tavern prep

var main: Node
var ui: Control
var out := ""
var size := Vector2i(1600, 900)


func _initialize() -> void:
	_run.call_deferred()


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _shot(shot_name: String) -> void:
	await _frames(8)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s_%d.png" % [out, shot_name, size.x])
	print("CAPTURED ", shot_name)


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
	for entry in [["gold", 300], ["wood", 90], ["stone", 60], ["meat", 3], ["crop", 5], ["apple", 4], ["herb", 2], ["arcane_dust", 3]]:
		resources.add(entry[0], entry[1])
	await _frames(40)
	var squads := get_first_node_in_group("squad_roster_3d")
	squads.assign_elite(squads.squads[0].id, "crossbow_ranger")
	squads.assign_elite(squads.squads[1].id, "iron_vanguard")
	squads.set_post(squads.squads[1].id, "front")
	var ledger := root.get_node("DeathLedger")
	for i in 6:
		var dead := DeathRecord.new("")
		dead.source_uid = "capture_dead_%d" % i
		dead.source_kind = DeathRecord.SourceKind.MERCENARY if i < 4 else DeathRecord.SourceKind.ENEMY
		dead.display_name = ["도윤", "루카", "이브", "로웬", "고블린", "늑대"][i]
		dead.death_day = 1 + i / 2
		ledger.record_death(dead.to_snapshot())
	for w in want:
		match w:
			"merc":
				var book: Control = load("res://scripts/merc_detail_window_3d.gd").open_in(self, "m2_veteran")
				await _shot(w)
				book.close()
			"inn":
				var inn: Control = get_first_node_in_group("inn_roster_ui")
				inn.open() if inn.has_method("open") else inn.toggle()
				await _shot(w)
				inn.close()
			"kitchen", "market", "alchemy", "smithy", "forge", "rune":
				var kind: String = {"kitchen": "svc_kitchen", "market": "svc_trading", "alchemy": "svc_alchemy", "smithy": "svc_smithy", "forge": "svc_smithy", "rune": "svc_runesmith"}[w]
				var shop: Control = load("res://scripts/shop_interior_ui.gd").open_in(self, kind)
				await _frames(3)
				if w in ["alchemy", "forge", "rune"]:
					shop.use_station()
				await _shot(w)
				shop.close()
			"squad", "squad_night":
				if w == "squad_night":
					time.advance(time.get_phase_duration() + 0.1)
					await _frames(40)
				ui.toggle_squad_window()
				await _shot(w)
				ui.toggle_squad_window()
			"ledger":
				var view: Control = get_first_node_in_group("death_ledger_view")
				view.open()
				await _shot(w)
				view.close()
			"map":
				var map: Control = get_first_node_in_group("world_map_overlay")
				map.open()
				map.select_region(root.get_node("ExplorationManager").get_regions()[0].region_id)
				await _shot(w)
				map.close()
			"care", "options", "tavern", "prep":   # 모양을 새로 짜지 않고 색만 맞춘 창
				var node: Node
				if w == "tavern":
					node = load("res://scripts/tavern_interior_ui.gd").open_in(self)
				else:
					node = get_first_node_in_group({"care": "care_ui", "options": "options_menu", "prep": "dungeon_preparation_ui"}[w])
					node.open()
				await _shot(w)
				node.close()
			"letters":
				var letters: CanvasLayer = load("res://scripts/kingdom_letters_ui_3d.gd").open_in(self)
				await _shot(w)
				letters.close()
	print("CAPTURE_DONE")
	quit(0)
