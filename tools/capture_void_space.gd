extends SceneTree

## 셀레나 공간 마법 캡처(2026-12-06): 밤에 Lv10 레전더리 셀레나와 넓게 퍼진 적 8명을 두고, 스스로 싸우는 모습을 0.25초마다 찍는다.

const OUT := "D:/game-art/mercs_ai/pixellab/south_walk_fix_20261202/ingame"


func _initialize() -> void:
	call_deferred("_run")


var focus: Node3D = null


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png("%s/void_%s.png" % [OUT, name])
	if focus != null:   # 란 주변만 잘라 크게
		var cam := root.get_viewport().get_camera_3d()
		var k := float(img.get_width()) / float(root.get_visible_rect().size.x)
		var p := cam.unproject_position(focus.global_position + Vector3.UP * 3.0) * k
		var r := Rect2i(int(p.x) - 200, int(p.y) - 300, 820, 560).intersection(Rect2i(Vector2i.ZERO, img.get_size()))
		var c := img.get_region(r)
		c.resize(c.get_width() * 2, c.get_height() * 2, Image.INTERPOLATE_NEAREST)
		c.save_png("%s/void_zoom_%s.png" % [OUT, name])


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
	var m := MercenaryData.new("sel", "셀레나", MercenaryData.MercClass.MAGE)
	m.set_meta("grade", "legendary")
	m.level = 10
	m.set_defense_zone(MercenaryData.DefenseZone.WEST)
	MercSprite3D.assign_look("sel", "moon_selene")
	if OS.get_environment("RUNES") != "":   # 룬 연계 확인용(예: RUNES=fire,wind,earth)
		m.set_meta("runes", OS.get_environment("RUNES"))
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
	var a: Node3D = roster3d.get_actor("sel")
	a.global_position = center
	a.current_hp = 99999
	var camera := main.get_node("CameraController3D")
	camera.focus_area(center + Vector3(5, 0, 0), Vector2(16, 10))
	var world := get_first_node_in_group("world3d")
	for off in [Vector3(9, 0, -3), Vector3(10, 0, 0), Vector3(9, 0, 3), Vector3(12, 0, -1), Vector3(12, 0, 2), Vector3(8, 0, 5), Vector3(8, 0, -5), Vector3(13, 0, 6)]:
		var e: EnemyActor3D = load("res://scenes/enemy_3d.tscn").instantiate()
		e.setup("cap_gob_%d_%d" % [int(off.x), int(off.z)], "Raider", "west")
		e.sprite_look = "goblin_warrior"
		world.add_child(e)
		e.global_position = center + off
		e.current_hp = 3000
	for k in 3:   # 원거리 적(허수의 장막 확인)
		var r: EnemyActor3D = load("res://scenes/enemy_3d.tscn").instantiate()
		r.setup("cap_archer_%d" % k, "Raider", "west")
		r.sprite_look = "goblin_archer" if ResourceLoader.exists("res://assets/production/monsters/goblin_archer.png") else "goblin_warrior"
		world.add_child(r)
		MonsterRoles3D.apply(r, MonsterRoles3D.Role.RANGED)
		r.global_position = center + Vector3(16, 0, -4 + k * 4)
		r.current_hp = 3000
		r.add_to_group("cap_ranged")
	focus = a
	for i in 120:
		await physics_frame
	await create_timer(3.0).timeout   # 란이 자기 자리(서문)에 선다
	var goblins := get_nodes_in_group("enemies_3d").filter(func(g): return not g.is_in_group("cap_ranged"))
	for i in goblins.size():
		goblins[i].global_position = a.global_position + Vector3(7 + (i % 3) * 3.0, 0, -8 + i * 2.3)   # 넓게 퍼뜨림(압축 확인)
	for r in get_nodes_in_group("cap_ranged"):
		r.global_position = a.global_position + Vector3(15, 0, -4 + 4 * get_nodes_in_group("cap_ranged").find(r))
	a._skill_cds.clear()   # 자리 잡는 동안 쓴 스킬을 다시 쓰게
	for k in 48:
		await create_timer(0.12).timeout
		if k == 28 or k == 36:   # 허수의 장막 그림 확인: 원거리 적 한 발을 셀레나 옆 아군에게
			var shooter: Node3D = get_nodes_in_group("cap_ranged")[0]
			var ally: Node3D = a
			for mm in get_nodes_in_group("mercenaries_3d"):
				if mm != a and WorldCoords3D.distance_xz(mm.global_position, a.global_position) < 5.0:
					ally = mm
					break
			RangedSkills3D.shot(shooter.global_position + Vector3.UP * 1.2, ally.global_position + Vector3.UP, shooter.get_parent(), Color.WHITE)
			a.remove_meta(VoidSpace3D.VEIL_READY_META) if a.has_meta(VoidSpace3D.VEIL_READY_META) else null
			print("veil ", VoidSpace3D.veil_blocks(ally, shooter.global_position))
		camera.focus_area(a.global_position + Vector3(6, 0, 0), Vector2(18, 11))
		await _shot("%02d" % k)
		var fxn := {}
		for v in get_nodes_in_group("vfx_players_3d"):
			if str(v.effect_name).begins_with("void_"):
				fxn[v.effect_name] = int(fxn.get(v.effect_name, 0)) + 1
		print("frame ", k, " fx=", fxn, " skill=", a.get("last_skill"), " stunned=", goblins.filter(func(g): return is_instance_valid(g) and ElementSkills3D.is_stunned(g)).size())
	print("CAPTURE_DONE")
	quit(0)
