extends SceneTree

## 란 무기고 방향 캡처(2026-12-04): 란을 세워 두고 남·동·북·서를 보게 돌려 마법진이 등 뒤 문처럼 따라오는지 찍는다.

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
		var r := Rect2i(int(p.x) - 260, int(p.y) - 260, 520, 520).intersection(Rect2i(Vector2i.ZERO, img.get_size()))
		var c := img.get_region(r)
		c.resize(c.get_width() * 2, c.get_height() * 2, Image.INTERPOLATE_NEAREST)
		c.save_png("%s/arcane_zoom_%s.png" % [OUT, name])


func _run() -> void:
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
	var center := Vector3(-60, 0, 45)   # 2026-12-05 건물 없는 풀밭
	var a: Node3D = roster3d.get_actor("ran")
	a.global_position = center
	a.current_hp = 99999
	var camera := main.get_node("CameraController3D")
	camera.focus_area(center + Vector3(5, 0, 0), Vector2(16, 10))
	for e in get_nodes_in_group("enemies_3d"):
		e.queue_free()
	await create_timer(1.0).timeout
	a.set_physics_process(false)
	focus = a
	camera.focus_area(a.global_position, Vector2(10, 6))
	var sprite: AnimatedSprite3D = a.find_child("MercSprite", true, false)
	for d in [["south", PI], ["east", -PI / 2], ["north", 0.0], ["west", PI / 2]]:   # yaw: -Z가 정면
		a.get_node("Visual").rotation.y = d[1]
		MercSprite3D.update(sprite, MercSprite3D.facing_from_yaw(d[1]), 0.0)
		for i in 40:
			Arsenal3D.keep_idle(a, a.merc_data)   # 물리를 꺼 둬서 직접 부른다
			await process_frame
		var idle_n := Arsenal3D.idle_of(a)
		if idle_n != null:
			for c in idle_n.get_children():
				print(d[0], " ", c.name, " pos=", c.position, " vis=", c.visible, " scale=", c.scale)
		await _shot("face_" + d[0])
	print("CAPTURE_DONE")
	quit(0)
