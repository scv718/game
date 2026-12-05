extends SceneTree

## 란 사격 캡처(2026-12-04): 건물 없는 풀밭에 세우고 무기고 평타를 0.1초마다 찍는다. 위치는 환경변수 POS="x,z", WIDE=1이면 넓게만 찍는다.

const OUT := "D:/game-art/mercs_ai/pixellab/south_walk_fix_20261202/ingame"


func _initialize() -> void:
	call_deferred("_run")


var focus: Node3D = null


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png("%s/arcane_%s.png" % [OUT, name])
	if focus != null:   # 란 주변만 잘라 크게
		var cam := root.get_viewport().get_camera_3d()
		var k := float(img.get_width()) / float(root.get_visible_rect().size.x)
		var p := cam.unproject_position(focus.global_position + Vector3.UP * 3.0) * k
		var r := Rect2i(int(p.x) - 260, int(p.y) - 260, 620, 520).intersection(Rect2i(Vector2i.ZERO, img.get_size()))
		var c := img.get_region(r)
		c.resize(c.get_width() * 2, c.get_height() * 2, Image.INTERPOLATE_NEAREST)
		c.save_png("%s/arcane_zoom_%s.png" % [OUT, name])


func _run() -> void:
	if OS.get_environment("LAYOUT") != "":
		ArcaneVolley3D.LAYOUT = OS.get_environment("LAYOUT")
	root.size = Vector2i(1280, 720)
	DisplayServer.window_set_size(root.size)
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	root.get_node("ThreatSystem").set_auto_grow(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 40:
		await process_frame
	var mercs := root.get_node("MercenaryRoster")
	var roster3d: Node = get_first_node_in_group("mercenary_roster_3d")
	for m in mercs.get_mercenaries().duplicate():
		mercs.remove_mercenary(m)
	for m in roster3d.get_mercenaries().duplicate():
		roster3d.remove_mercenary(m)
	var m := MercenaryData.new("ran", "란", MercenaryData.MercClass.ARCHER)
	m.set_meta("grade", "legendary")
	m.level = 10
	m.set_defense_zone(MercenaryData.DefenseZone.WEST)
	MercSprite3D.assign_look("ran", "navy_musketeer")
	mercs.add_mercenary(m)
	main.get_node("MercenaryHireSync3D")._sync()
	for i in 10:
		await process_frame
	time.advance(time.get_phase_duration() + 0.1)
	for i in 10:
		await process_frame
	for e in get_nodes_in_group("enemies_3d"):
		e.queue_free()
	var xz := OS.get_environment("POS").split(",")
	var center := Vector3(float(xz[0]), 0, float(xz[1]))
	var a: Node3D = roster3d.get_actor("ran")
	a.global_position = center
	a.current_hp = 99999
	var camera := main.get_node("CameraController3D")
	await create_timer(0.5).timeout
	a.set_physics_process(false)
	print("DBG settled y ", a.global_position.y)
	a.global_position = Vector3(center.x, a.global_position.y, center.z)   # 높이는 물리가 잡은 땅 높이 그대로(0으로 두면 땅에 묻힌다)
	if OS.get_environment("WIDE") == "1":
		camera.focus_area(center, Vector2(30, 18))
		for i in 10:
			await process_frame
		await _shot("open_wide_%d_%d" % [int(center.x), int(center.z)])
		quit(0)
		return
	focus = a
	camera.focus_area(a.global_position + Vector3(3, 0, 0), Vector2(12, 7))
	var sprite: AnimatedSprite3D = a.find_child("MercSprite", true, false)
	a.get_node("Visual").rotation.y = -PI / 2   # 동쪽(적 쪽)을 본다
	MercSprite3D.update(sprite, MercSprite3D.facing_from_yaw(-PI / 2), 0.0)
	for i in 40:
		Arsenal3D.keep_idle(a, a.merc_data)   # 물리를 꺼 둬서 직접 부른다
		await process_frame
	await _shot("open_idle")
	if OS.get_environment("DBG") != "":
		var ci: Node3D = Arsenal3D.idle_of(a).get_node("Circle")
		var q := PhysicsRayQueryParameters3D.create(a.global_position + Vector3.UP * 50, a.global_position + Vector3.DOWN * 50)
		print("DBG actor ", a.global_position, " circle ", ci.global_position, " scale ", ci.scale, " ground ", a.get_world_3d().direct_space_state.intersect_ray(q).get("position"), " sprite ", sprite.global_position)
	var targets := []
	for off in [Vector3(8, 0, -1.5), Vector3(8.5, 0, 1.5)]:
		var e: EnemyActor3D = load("res://scenes/enemy_3d.tscn").instantiate()
		e.setup("cap_target_%d" % targets.size(), "Raider", "west")
		e.sprite_look = "goblin_warrior"
		get_first_node_in_group("world3d").add_child(e)
		e.global_position = a.global_position + off
		e.current_hp = 99999
		e.set_physics_process(false)
		targets.append(e)
	await process_frame
	if OS.get_environment("GIF") != "":   # 움짤용: 0.05초마다 찍고 두 번 연달아 쏜다
		var tag := OS.get_environment("GIF")
		for k in 56:
			if k == 6 or k == 26:
				Arsenal3D.fire(a.merc_data, a.global_position, 10, 20.0, a.get_parent(), a)
				a.attack_performed.emit(targets[0])
				ArcaneVolley3D.hand_shot(a, targets[0], func(_t, _i): pass)
			await create_timer(0.05).timeout
			Arsenal3D.keep_idle(a, a.merc_data)
			await _shot("gif_%s_%02d" % [tag, k])
		print("CAPTURE_DONE")
		quit(0)
		return
	Arsenal3D.fire(a.merc_data, a.global_position, 10, 20.0, a.get_parent(), a)
	a.attack_performed.emit(targets[0])   # _attack_step과 같은 순서: 본인 공격 동작 + 본인 사격
	ArcaneVolley3D.hand_shot(a, targets[0], func(_t, _i): pass)
	for k in 6:
		await create_timer(0.1).timeout
		Arsenal3D.keep_idle(a, a.merc_data)
		await _shot("open_%d" % k)
	print("CAPTURE_DONE")
	quit(0)
