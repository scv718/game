extends SceneTree

## 감시탑 캡처: 한 탑엔 레전더리 마법사, 다른 탑엔 일반병 1명을 올리고 낮(창)·밤(사격) 모습을 찍는다.

const OUT := "D:/game-art/ui_review_20261104"


func _initialize() -> void:
	call_deferred("_run")


func _shot(name: String) -> void:
	for i in 20:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/win_%s.png" % [OUT, name])


func _run() -> void:
	root.size = Vector2i(1280, 720)
	DisplayServer.window_set_size(root.size)
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 40:
		await process_frame
	var mage := MercenaryData.new("cap_mage", "마법사 엘", MercenaryData.MercClass.MAGE)
	mage.set_meta("grade", "legendary")
	MercSprite3D.assign_look("cap_mage", "greatstaff_mage")
	root.get_node("MercenaryRoster").add_mercenary(mage)
	var archer := MercenaryData.new("cap_archer", "궁수 리아", MercenaryData.MercClass.ARCHER)
	archer.set_meta("grade", "rare")
	MercSprite3D.assign_look("cap_archer", "crossbow_ranger")
	root.get_node("MercenaryRoster").add_mercenary(archer)
	var tower: WatchTower3D = WatchTower3D.towers(self)[1]
	tower.station_elite("cap_mage")
	var camera := main.get_node("CameraController3D")
	camera.focus_area(tower.global_position + Vector3(4, 0, 0), Vector2(36, 20))
	var hud := get_first_node_in_group("command_hud_3d")
	hud._building_selected(tower.get_node("Interact"))
	await _shot("tower_day")
	print("DAY_CTX pos=", hud.context_panel.position, " min=", hud.context_panel.get_combined_minimum_size(), " vis=", hud.context_panel.visible)
	# 다른 탑: 정예 고르기 목록
	var other: WatchTower3D = WatchTower3D.towers(self)[0]
	other.add_soldier()
	hud._building_selected(other.get_node("Interact"))
	await _shot("tower_pick")
	hud.close_context()
	time.advance(time.get_phase_duration() + 0.1)
	var top := tower.top_position()
	for i in 6:
		var enemy: Node3D = (load("res://scenes/enemy_3d.tscn") as PackedScene).instantiate()
		enemy.setup("cap_enemy_%d" % i, "Raider", "west")
		get_first_node_in_group("world3d").add_child(enemy)
		enemy.global_position = Vector3(top.x + 7.0 + i * 0.8, 0, top.z - 2.0 + (i % 3))
		enemy.max_hp = 900
		enemy.current_hp = 900
		enemy.set_physics_process(false)
	camera.focus_area(tower.global_position + Vector3(6, 0, 0), Vector2(36, 20))
	for i in 3:
		await process_frame
	await _shot("tower_night")
	print("LAST_SKILL=", tower.last_skill)
	print("CAPTURE_DONE")
	quit(0)
