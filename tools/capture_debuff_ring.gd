extends SceneTree

## 2026-12-10 몬스터 약화 고리 캡처: 밤 풀밭에 용병 3명 — 왼쪽은 떠도는 망령 곁(공포, 회청색), 가운데는 응시자에게 노출(보라), 오른쪽은 아무것도 없음.

const OUT := "D:/game-art/monsters_round3_20261210"


func _initialize() -> void:
	call_deferred("_run")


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
	var looks := [["r0", "m1_bastard"], ["r1", "f1_tsundere"], ["r2", "rustcloak_swordsman"]]
	for s in looks:
		var m := MercenaryData.new(s[0], s[0], MercenaryData.MercClass.SWORDSMAN)
		m.set_defense_zone(MercenaryData.DefenseZone.WEST)
		MercSprite3D.assign_look(s[0], s[1])
		mercs.add_mercenary(m)
	main.get_node("MercenaryHireSync3D")._sync()
	for i in 10:
		await process_frame
	time.advance(time.get_phase_duration() + 0.1)
	for i in 10:
		await process_frame
	for e in get_nodes_in_group("enemies_3d"):
		e.queue_free()
	var center := Vector3(-60, 0, 45)
	var actors := []
	for i in looks.size():
		var a: Node3D = roster3d.get_actor(looks[i][0])
		a.set_physics_process(false)
		a.global_position = center + Vector3(-6 + i * 6, 0, 0)
		actors.append(a)
	var world := get_first_node_in_group("world3d")
	var wraith: EnemyActor3D = load("res://scenes/enemy_3d.tscn").instantiate()
	wraith.setup("cap_ring_wraith", "Raider", "west")
	wraith.sprite_look = "wandering_wraith"
	MonsterRoles3D.apply(wraith, MonsterRoles3D.role_for("wandering_wraith", "common"))
	world.add_child(wraith)
	wraith.global_position = actors[0].global_position + Vector3(-2.5, 0, -0.5)
	wraith.set_physics_process(false)
	var watcher: EnemyActor3D = load("res://scenes/enemy_3d.tscn").instantiate()
	watcher.setup("cap_ring_watcher", "Raider", "west")
	watcher.sprite_look = "the_watcher"
	MonsterRoles3D.apply(watcher, MonsterRoles3D.role_for("the_watcher", "common"))
	world.add_child(watcher)
	watcher.global_position = actors[1].global_position + Vector3(0, 0, -5)
	watcher.set_physics_process(false)
	var camera := main.get_node("CameraController3D")
	for k in 30:
		wraith._tick_role(0.016)
		actors[1].set_meta("exposed_until", Time.get_ticks_msec() + 5000)
		for a in actors:
			a._tick_debuff_ring(true)
		camera.focus_area(center + Vector3(0, 0, -2), Vector2(18, 10))
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OUT + "/debuff_ring.png")
	print("CAPTURE_DONE")
	quit(0)
