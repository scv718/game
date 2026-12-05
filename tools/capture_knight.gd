extends SceneTree

## 발테르 불멸의 기사 캡처(2026-12-06): 밤에 Lv10 레전더리 발테르를 고블린이 둘러싸게 두고 0.12초마다 찍는다. 중간에 체력을 거의 0으로 내려 불멸을 본다.

const OUT := "D:/game-art/mercs_ai/pixellab/south_walk_fix_20261202/ingame"


func _initialize() -> void:
	call_deferred("_run")


var focus: Node3D = null


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png("%s/knight_%s.png" % [OUT, name])
	if focus != null:   # 란 주변만 잘라 크게
		var cam := root.get_viewport().get_camera_3d()
		var k := float(img.get_width()) / float(root.get_visible_rect().size.x)
		var p := cam.unproject_position(focus.global_position + Vector3.UP * 3.0) * k
		var r := Rect2i(int(p.x) - 360, int(p.y) - 300, 720, 560).intersection(Rect2i(Vector2i.ZERO, img.get_size()))
		var c := img.get_region(r)
		c.resize(c.get_width() * 2, c.get_height() * 2, Image.INTERPOLATE_NEAREST)
		c.save_png("%s/knight_zoom_%s.png" % [OUT, name])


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
	var m := MercenaryData.new("sel", "발테르", MercenaryData.MercClass.WARRIOR)
	m.set_meta("grade", "legendary")
	m.level = 10
	m.set_defense_zone(MercenaryData.DefenseZone.WEST)
	MercSprite3D.assign_look("sel", "immortal_knight")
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
	for i in goblins.size():   # 빙 둘러싸게
		var ang := TAU * i / goblins.size()
		goblins[i].global_position = a.global_position + Vector3(cos(ang), 0, sin(ang)) * 8.0
		goblins[i].attack_damage = 14
	for r in get_nodes_in_group("cap_ranged"):
		r.queue_free()
	a._skill_cds.clear()
	a.merc_data.max_hp = 400   # 캡처만: 순간들이 차례로 보이게
	a.set_meta(ImmortalKnight3D.SHIELD_META, 120.0)
	a.current_hp = a.merc_data.max_hp
	a.set_physics_process(false)   # 화면을 고정하고 순간들을 직접 일으킨다(AI가 대치만 해서)
	for g in goblins:
		g.set_physics_process(false)
	var ally: Node3D = null
	for mm in get_nodes_in_group("mercenaries_3d"):   # 아군 하나만 남기고 경비병은 치운다(화면 정리)
		if mm != a:
			if ally == null:
				ally = mm
			elif OS.get_environment("ALLIES") == "":
				mm.queue_free()
	if ally != null:
		ally.set_physics_process(false)
		ally.global_position = a.global_position + Vector3(-3.0, 0, 1.0)
	var dmg: int = a._get_attack_damage()
	if OS.get_environment("ALLIES") != "":   # 갑주 범위 확인: 아군을 발테르 둘레에 세우고 몇 장만
		var others := get_nodes_in_group("mercenaries_3d").filter(func(mm): return mm != a)
		for i in others.size():
			others[i].set_physics_process(false)
			var ang := PI * 0.15 + PI * 0.7 * i / maxf(1.0, others.size() - 1)
			others[i].global_position = a.global_position + Vector3(cos(ang), 0, sin(ang)) * (5.0 if OS.get_environment("ALLIES") != "wide" else 11.0)
		for k in 4:
			for i in 3:
				ImmortalKnight3D.tick(a, 0.05)
				await process_frame
			camera.focus_area(a.global_position, Vector2(16, 10))
			await _shot("allies_%d" % k)
		for mm in others:
			if float(mm.get_meta(ImmortalKnight3D.SHIELD_META, 0.0)) < 1.0:
				print("NOSHIELD ", mm.name, " alive=", mm.get("alive"), " data=", mm.merc_data != null, " until=", mm.get_meta(ImmortalKnight3D.ALLY_UNTIL_META, -1), " now=", Time.get_ticks_msec(), " max=", mm.merc_data.max_hp if mm.merc_data else -1, " in_tree=", mm.is_inside_tree(), " d=", WorldCoords3D.distance_xz(mm.global_position, a.global_position))
		var ln = others[0].find_child("MercSprite", true, false).get_node_or_null(ImmortalKnight3D.ALLY_AURA_NAME)
		print("LINE ", ln != null, " vis=", ln.visible if ln else false, " tex=", ln.texture if ln else null, " shield=", others[0].get_meta(ImmortalKnight3D.SHIELD_META, -1))
		if OS.get_environment("ALLIES") == "wide":
			focus = others[0]
			camera.focus_area(others[0].global_position, Vector2(8, 5))
			for i in 3:
				ImmortalKnight3D.tick(a, 0.05)
				await process_frame
			await _shot("ally_close")
		print("allies ", others.size(), " shielded ", others.filter(func(mm): return float(mm.get_meta(ImmortalKnight3D.SHIELD_META, 0.0)) >= 1.0).size())
		print("CAPTURE_DONE")
		quit(0)
		return
	for k in 64:
		await create_timer(0.12).timeout
		ImmortalKnight3D.tick(a, 0.12)
		if k in [2, 4, 6, 26, 28, 30]:   # 둘러싼 고블린이 한꺼번에 친다 → 갑주가 받다가 깨지면 반격
			for g in goblins:
				a.take_damage(5)
		if k == 16:   # 대지 분쇄
			a.attack_performed.emit(goblins[0])
			var far_smash: Dictionary = ElementSkills3D.SKILLS.k_smash.duplicate()
			far_smash.reach = 9.0   # 캡처만: 고블린을 8 밖에 둬서
			ImmortalKnight3D.smash(far_smash, a.merc_data, a.global_position, dmg, 9.0, a.get_parent())
		if k == 20 and ally != null:   # 기사의 맹세: 아군이 맞으면 일부를 대신 받는다
			ally.take_damage(20)
		if k == 36:   # 불멸: 치명상
			a.set_meta(ImmortalKnight3D.SHIELD_META, 0.0)
			a.current_hp = 3
			a.take_damage(50)
		if k in [42, 50]:   # 불멸 중 평타 = 광역 참격
			a.attack_performed.emit(goblins[0])
			ImmortalKnight3D.undying_sweep(a, dmg)
		camera.focus_area(a.global_position, Vector2(16, 10))
		await _shot("%02d" % k)
		var fxn := {}
		for v in get_nodes_in_group("vfx_players_3d"):
			if str(v.effect_name).begins_with("knight_") and v.visible:
				fxn[v.effect_name] = int(fxn.get(v.effect_name, 0)) + 1
		if not is_instance_valid(a):
			break
		if k == 1:
			var cam := root.get_viewport().get_camera_3d()
			var au: Node3D = a.get_node_or_null(ImmortalKnight3D.AURA_NAME)
			print("DBG feet ", cam.unproject_position(a.global_position), " head ", cam.unproject_position(a.global_position + Vector3.UP * 8.0), " aura ", cam.unproject_position(au.global_position) if au else "none", " sprite ", cam.unproject_position(a.find_child("MercSprite", true, false).global_position))
		print("frame ", k, " hp=", a.current_hp, " shield=", int(ImmortalKnight3D.shield(a)), " skill=", a.get("last_skill"), " fx=", fxn)
	print("CAPTURE_DONE")
	quit(0)
