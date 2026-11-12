extends SceneTree

## 몬스터 무리 캡처: 트롤 지휘관 + 무리 6마리가 서문 앞에 모였다가(...) 돌격(!!!)하는 모습.

const OUT := "D:/game-art/ui_review_20261104"
var world: Node3D
var keep: Node3D
var spawner: Node


func _initialize() -> void:
	call_deferred("_run")


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [OUT, name])


func _monster(look: String, tier: String, pos: Vector3) -> EnemyActor3D:
	var e: EnemyActor3D = load("res://scenes/enemy_3d.tscn").instantiate()
	var stats: Dictionary = spawner.TIER_STATS[tier]
	e.setup("cap_%s_%d" % [look, Time.get_ticks_usec()], String(stats.name), "west")
	e.max_hp = int(stats.hp)
	e.current_hp = e.max_hp
	e.attack_damage = int(stats.damage)
	e.move_speed *= float(stats.speed)
	e.sprite_look = look
	MonsterRoles3D.apply(e, MonsterRoles3D.role_for(look, tier))
	world.add_child(e)
	e.global_position = pos
	var start: Vector3 = spawner.get_spawn_world_point("west", world)
	e.set_route(spawner.build_route_waypoints("west", start, world).filter(func(p): return p.x > pos.x + 2.0), keep.global_position)
	e.set_core_target(keep)
	return e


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
	world = get_first_node_in_group("world3d")
	spawner = main.get_node("FirstEncounterSpawner3D")
	for b in get_nodes_in_group("core_buildings_3d"):
		if b.get_core_type() == "keep":
			keep = b
	time.advance(time.get_phase_duration() + 0.1)
	for i in 10:
		await process_frame
	for e in get_nodes_in_group("enemies_3d"):
		e.queue_free()
	var at := Vector3(-150, 0, 0)
	var leader := _monster("giant_troll", "elite", at)
	var members: Array = []
	var looks := ["goblin_warrior", "skeleton_warrior", "goblin_archer", "corrupted_slime", "orc_shieldbearer", "goblin_warrior"]
	for i in looks.size():
		members.append(_monster(looks[i], "common", at + Vector3(-3.0 - (i / 3) * 2.5, 0, (i % 3) * 3.0 - 3.0)))
	var pack := MonsterPack3D.form(leader, members)
	var camera := main.get_node("CameraController3D")
	camera.focus_area(Vector3(-122, 0, 0), Vector2(26, 14))
	for i in 600:
		await physics_frame
		if pack.stage == MonsterPack3D.Stage.RALLY:
			break
	for i in 45:
		await physics_frame
	await _shot("monster_pack_rally")
	var pc: Camera3D = get_first_node_in_group("pixel_view_3d").get_render_camera() if get_first_node_in_group("pixel_view_3d") != null else root.get_camera_3d()
	print("CAM basis z=", pc.global_transform.basis.z, " y=", pc.global_transform.basis.y, " troll screen=", pc.unproject_position(leader.global_position), " up5=", pc.unproject_position(leader.global_position + Vector3(0,5,0)), " n5=", pc.unproject_position(leader.global_position + Vector3(0,0,-5)))
	for i in 720:
		await physics_frame
		if pack.stage == MonsterPack3D.Stage.CHARGE:
			break
	for i in 4:
		await physics_frame
	camera.focus_area(leader.global_position + Vector3(6, 0, 0), Vector2(26, 14))
	for i in 4:
		await physics_frame
	await _shot("monster_pack_charge")
	print("CAPTURE_DONE stage=", pack.stage)
	quit(0)
