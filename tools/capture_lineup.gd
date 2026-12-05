extends SceneTree

## 전체 캐릭터 비교 캡처(2026-12-05): 풀밭(-60,45)에 정면으로 줄 세워 찍는다. 숙소 정원 때문에 BATCH(0..7)로 4명씩.
## 화면 위치를 "LBL 외형 x y"로 찍어 두면 tools 밖 파이썬이 이름표를 붙인다.

const OUT := "D:/game-art/mercs_ai/pixellab/south_walk_fix_20261202/ingame"
const PER := 4   # 숙소 정원(밤에 월드에 나오는 수)이 4


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	root.size = Vector2i(1600, 900)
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
	var batch := int(OS.get_environment("BATCH"))
	var looks: Array = MercSprite3D.LOOKS.slice(batch * PER, batch * PER + PER)
	for i in looks.size():
		var m := MercenaryData.new("lu%d" % i, str(looks[i]), MercenaryData.MercClass.SWORDSMAN)
		m.set_defense_zone(MercenaryData.DefenseZone.WEST)
		MercSprite3D.assign_look(m.id, looks[i])
		mercs.add_mercenary(m)
	main.get_node("MercenaryHireSync3D")._sync()
	for i in 10:
		await process_frame
	time.advance(time.get_phase_duration() + 0.1)   # 용병은 밤에만 월드에 나온다
	for i in 10:
		await process_frame
	for e in get_nodes_in_group("enemies_3d"):
		e.queue_free()
	var center := Vector3(-60, 0, 45)
	var actors := []
	for i in looks.size():
		var a: Node3D = roster3d.get_actor("lu%d" % i)
		if a == null:
			print("MISSING ", looks[i])
			continue
		a.set_physics_process(false)
		a.global_position = center + Vector3((i - 1.5) * 4.5, 0, 0)
		a.get_node("Visual").rotation.y = PI   # 정면(남)
		MercSprite3D.update(a.find_child("MercSprite", true, false), MercSprite3D.facing_from_yaw(PI), 0.0)
		actors.append([a, looks[i]])
	main.get_node("CameraController3D").focus_area(center, Vector2(10, 5))
	for i in 40:
		for p in actors:
			Arsenal3D.keep_idle(p[0], p[0].merc_data)   # 물리를 꺼 둬서 직접 부른다
		await process_frame
	await RenderingServer.frame_post_draw
	var cam := root.get_viewport().get_camera_3d()
	var img := root.get_texture().get_image()
	var k := float(img.get_width()) / float(root.get_visible_rect().size.x)
	for p in actors:
		var s: Vector2 = cam.unproject_position(p[0].global_position) * k
		print("LBL %s %d %d" % [p[1], int(s.x), int(s.y)])
	img.save_png("%s/lineup_%d.png" % [OUT, batch])
	print("CAPTURE_DONE")
	quit(0)
