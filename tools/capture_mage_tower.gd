extends SceneTree

## 마력탑 캡처(2026-12-11): 낮(빈 탑 + 마법사 배치 창), 밤(구슬이 범위 공격), 무너진 탑을 찍는다.

const OUT := "D:/game-art/mage_tower/review"


func _initialize() -> void:
	call_deferred("_run")


func _shot(name: String, frames := 20) -> void:
	for i in frames:
		await process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(OUT)
	root.get_texture().get_image().save_png("%s/mage_tower_%s.png" % [OUT, name])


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
	var res := root.get_node("VillageResources")
	res.add("wood", 200)
	res.add("stone", 200)
	# 서쪽 감시탑 옆 군사 구역에 마력탑 한 채 + 비교용 감시탑
	var builder: Node = get_first_node_in_group("town_builder_3d")
	var spot := FortressLayout3D.spread3(Vector3(-176, 0, -78))
	builder.begin("mage_tower")
	builder.update_preview(spot)
	builder.click_at(spot)
	builder.cancel()
	var tower: MageTower3D = WatchTower3D.towers(self).filter(func(t): return t is MageTower3D)[0]
	var focus := tower.global_position
	var camera := main.get_node("CameraController3D")
	camera.focus_area(focus + Vector3(-6, 0, -6), Vector2(30, 17))
	await _shot("day_empty")
	var mage := MercenaryData.new("cap_mage", "마법사 엘", MercenaryData.MercClass.MAGE)
	mage.set_meta("grade", "rare")
	mage.attack_damage = 20
	MercSprite3D.assigned_looks["cap_mage"] = "greatstaff_mage"
	root.get_node("MercenaryRoster").add_mercenary(mage)
	tower.station_elite("cap_mage")
	var hud := get_first_node_in_group("command_hud_3d")
	if hud != null:
		hud.selected_building = tower
		hud._refresh_context()
	await _shot("day_window")
	if hud != null:
		hud.close_context()
	time.advance(time.get_phase_duration() + 0.1)
	var world := get_first_node_in_group("world3d")
	for i in 7:
		var e: EnemyActor3D = load("res://scenes/enemy_3d.tscn").instantiate()
		e.setup("cap_e%d" % i, "cap_e%d" % i, "west")
		e.records_death = false
		e.max_hp = 5000
		e.current_hp = 5000
		world.add_child(e)
		e.global_position = focus + Vector3(-16.0 + randf_range(-2.5, 2.5), 0, 4.0 + randf_range(-2.5, 2.5))
		e.set_physics_process(false)
	for i in 200:
		await physics_frame
	camera.focus_area(focus + Vector3(-6, 0, -6), Vector2(30, 17))
	tower._elite_cd = 0.0
	for i in 8:
		await physics_frame
	await _shot("night_fire", 1)
	SiegeTarget3D.damage(tower, 99999)
	await _shot("ruined")
	print("MAGE_TOWER_CAPTURE done elite=", tower.elite_id)
	quit(0)
