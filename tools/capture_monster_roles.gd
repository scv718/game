extends SceneTree

## 몬스터 역할 캡처: 서쪽 군사 구역에 검사·궁수와 역할별 몬스터를 붙여 밤 전투를 찍는다.

const OUT := "D:/game-art/ui_review_20261104"


func _initialize() -> void:
	call_deferred("_run")


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [OUT, name])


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
	var specs := [["cap_sword", "검사 칼", MercenaryData.MercClass.SWORDSMAN, "iron_vanguard"], ["cap_archer", "궁수 리아", MercenaryData.MercClass.ARCHER, "beastkin_archer"], ["cap_mage", "마법사 엘", MercenaryData.MercClass.MAGE, "greatstaff_mage"]]
	for s in specs:
		var m := MercenaryData.new(s[0], s[1], s[2])
		m.set_defense_zone(MercenaryData.DefenseZone.WEST)
		MercSprite3D.assign_look(s[0], s[3])
		mercs.add_mercenary(m)
	main.get_node("MercenaryHireSync3D")._sync()
	time.advance(time.get_phase_duration() + 0.1)
	for i in 10:
		await process_frame
	for e in get_nodes_in_group("enemies_3d"):
		e.queue_free()
	var roster: Node = get_first_node_in_group("mercenary_roster_3d")
	var center := Vector3(-60, 0, 30)
	var place := {"cap_sword": Vector3(0, 0, 0), "cap_archer": Vector3(9, 0, -2), "cap_mage": Vector3(9, 0, 3)}
	for id in place:
		var a: Node3D = roster.get_actor(id)
		if a != null:
			a.global_position = center + place[id]
	var world := get_first_node_in_group("world3d")
	var keep: Node = null
	for b in get_nodes_in_group("core_buildings_3d"):
		if b.get_core_type() == "keep":
			keep = b
	var layout := [["goblin_warrior", Vector3(-4, 0, -1)], ["skeleton_warrior", Vector3(-4, 0, 2)], ["goblin_archer", Vector3(-9, 0, 0)],
		["wolf", Vector3(-6, 0, 6)], ["giant_spider", Vector3(-7, 0, -6)], ["orc_shieldbearer", Vector3(-8, 0, 3)], ["ghoul", Vector3(-3, 0, -4)]]
	var ghoul: EnemyActor3D = null
	for entry in layout:
		var e: EnemyActor3D = load("res://scenes/enemy_3d.tscn").instantiate()
		e.setup("cap_%s" % entry[0], "Raider", "west")
		e.sprite_look = entry[0]
		MonsterRoles3D.apply(e, MonsterRoles3D.role_for(entry[0]))
		world.add_child(e)
		e.global_position = center + entry[1]
		if keep != null:
			e.set_core_target(keep)
		e.state = EnemyActor3D.EnemyState.MOVE
		if entry[0] == "ghoul":
			ghoul = e
	ghoul.current_hp = int(ghoul.max_hp * 0.3)
	var camera := main.get_node("CameraController3D")
	camera.focus_area(center + Vector3(1, 0, 0), Vector2(18, 10))
	for i in 25:
		await physics_frame
	await _shot("monster_roles_night")
	for e in get_nodes_in_group("enemies_3d"):
		print("INTENT ", e.sprite_look, " role=", e.role, " text=", e.get_intent_text(), " target=", e._target.name if e._target != null else "-", " state=", e.state)
	for i in 50:
		await physics_frame
	await _shot("monster_roles_night_b")
	print("CAPTURE_DONE")
	quit(0)
