extends SceneTree

## 카르딘 흑철의 검귀 캡처(2026-12-06): 흑철참 → 평타+잔상 → 처형(살육 본능) → 만인의 참수 순서로 직접 일으키며 0.12초마다 찍는다(AI는 대치만 해서).

const OUT := "D:/game-art/mercs_ai/pixellab/south_walk_fix_20261202/ingame"


func _initialize() -> void:
	call_deferred("_run")


var focus: Node3D = null


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png("%s/kardin_%s.png" % [OUT, name])
	if focus != null:   # 란 주변만 잘라 크게
		var cam := root.get_viewport().get_camera_3d()
		var k := float(img.get_width()) / float(root.get_visible_rect().size.x)
		var p := cam.unproject_position(focus.global_position + Vector3.UP * 3.0) * k
		var r := Rect2i(int(p.x) - 360, int(p.y) - 300, 720, 560).intersection(Rect2i(Vector2i.ZERO, img.get_size()))
		var c := img.get_region(r)
		c.resize(c.get_width() * 2, c.get_height() * 2, Image.INTERPOLATE_NEAREST)
		c.save_png("%s/kardin_zoom_%s.png" % [OUT, name])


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
	var m := MercenaryData.new("sel", "카르딘", MercenaryData.MercClass.WARRIOR)
	m.set_meta("grade", "legendary")
	m.level = 10
	m.set_defense_zone(MercenaryData.DefenseZone.WEST)
	MercSprite3D.assign_look("sel", "kardin_blade")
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
	for i in goblins.size():   # 오른쪽에 한 줄(흑철참) + 둘레
		goblins[i].max_hp = 3000
		goblins[i].current_hp = 3000
		goblins[i].global_position = a.global_position + (Vector3(4.0 + i * 2.2, 0, 0.3) if i < 4 else Vector3(cos(i), 0, sin(i)) * 3.2)
	var E := ElementSkills3D
	for k in 64:
		await create_timer(0.12).timeout
		var live := goblins.filter(func(g): return is_instance_valid(g) and g.alive)
		if k == 2:   # 흑철참
			a.attack_performed.emit(live[0])
			KardinBlade3D.wave(E.SKILLS.c_wave, a.global_position, dmg, 3.0, a.get_parent(), a)
		if k in [14, 18]:   # 평타 + 검귀의 잔상
			var t: Node3D = live[live.size() - 1]
			a.attack_performed.emit(t)
			t.take_damage(dmg)
			VfxPlayer3D.play("hit_spark", ImmortalKnight3D.body_center(t, 3.0), t.get_parent())
			KardinBlade3D.after_basic(a, t, dmg, true)
		if k == 26:   # 처형: 약한 적 즉사 → 살육 본능
			var t: Node3D = live[live.size() - 2]
			t.current_hp = 300
			a.attack_performed.emit(t)
			print("EXEC ", KardinBlade3D.execute(E.SKILLS.c_execute, a.global_position, dmg, 6.0, a.get_parent(), a), " dmg ", dmg, " near ", RangedSkills3D.enemies_in_range(get_root().get_tree() if false else a.get_tree(), a.global_position, 6.0).size(), " t ", t.current_hp, "/", t.max_hp)
		if k == 38:   # 만인의 참수: 둘레 적 체력을 낮춰 처치마다 이어지게
			for g in live:
				g.current_hp = 8
			KardinBlade3D.behead(E.SKILLS.c_behead, a.global_position, dmg, 3.0, a.get_parent(), a)
		camera.focus_area(a.global_position + Vector3(3, 0, 0), Vector2(16, 10))
		await _shot("%02d" % k)
		var fxn := {}
		for v in get_nodes_in_group("vfx_players_3d"):
			if str(v.effect_name).begins_with("kardin_") and v.visible:
				fxn[v.effect_name] = int(fxn.get(v.effect_name, 0)) + 1
		print("frame ", k, " live=", live.size(), " skill=", a.get("last_skill"), " fx=", fxn)
	print("CAPTURE_DONE")
	quit(0)
