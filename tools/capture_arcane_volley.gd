extends SceneTree

## 란 황금 무기고 캡처(2026-12-04): 밤에 Lv10 레전더리 란과 적 7명(제자리)을 두고, 란이 스스로 싸우는 모습을 찍는다.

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
	var center := Vector3(-60, 0, 30)
	var a: Node3D = roster3d.get_actor("ran")
	a.global_position = center
	a.current_hp = 99999
	var camera := main.get_node("CameraController3D")
	camera.focus_area(center + Vector3(5, 0, 0), Vector2(16, 10))
	var world := get_first_node_in_group("world3d")
	for off in [Vector3(9, 0, -3), Vector3(10, 0, 0), Vector3(9, 0, 3), Vector3(12, 0, -1), Vector3(12, 0, 2), Vector3(8, 0, 5), Vector3(8, 0, -5)]:
		var e: EnemyActor3D = load("res://scenes/enemy_3d.tscn").instantiate()
		e.setup("cap_gob_%d_%d" % [int(off.x), int(off.z)], "Raider", "west")
		e.sprite_look = "goblin_warrior"
		world.add_child(e)
		e.global_position = center + off
		e.current_hp = 3000
	focus = a
	for i in 120:
		await physics_frame
	await create_timer(3.0).timeout   # 란이 자기 자리(서문)에 선다
	var goblins := get_nodes_in_group("enemies_3d")
	for i in goblins.size():
		goblins[i].global_position = a.global_position + Vector3(9 + (i % 3) * 1.5, 0, -4 + i * 1.4)
	for k in 16:
		await create_timer(0.3).timeout
		camera.focus_area(a.global_position, Vector2(16, 10))
		await _shot("%d" % k)
		var guns := main.find_children("*", "Sprite3D", true, false).filter(func(n): return n.texture == ArcaneVolley3D.MUSKET and n.is_visible_in_tree())
		var by := {}
		for g in guns:
			var key := str(g.get_parent().name)
			by[key] = int(by.get(key, 0)) + 1
		print("frame ", k, " skill=", a.get("last_skill"), " busy=", Arsenal3D.busy(a), " guns=", by)
	print("CAPTURE_DONE")
	quit(0)
