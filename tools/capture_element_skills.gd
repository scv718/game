extends SceneTree

## 2026-12-01 속성 스킬 게임 안 확인: 적 무리 앞에서 스킬을 하나씩 써서 찍는다.
const OUT := "D:/game-art/element_skills_ingame_20261201"
const SKILLS := ["l_chain", "l_storm", "f_fireball", "f_meteor", "w_wave", "w_vortex", "i_spikes", "i_prison"]


func _initialize() -> void:
	call_deferred("_run")


func _shot(name: String, wait: int) -> void:
	await create_timer(wait / 60.0).timeout
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(OUT)
	root.get_texture().get_image().save_png("%s/%s.png" % [OUT, name])


func _run() -> void:
	root.size = Vector2i(1280, 720)
	DisplayServer.window_set_size(root.size)
	root.get_node("GameTime").set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 60:
		await process_frame
	var origin := Vector3(-75, 0, 44)
	var witch := (load("res://scenes/mercenary_3d.tscn") as PackedScene).instantiate() as MercenaryActor3D
	witch.model_look = "s2_tempest_witch"
	main.add_child(witch)
	witch.global_position = origin
	witch.set_physics_process(false)
	main.get_node("CameraController3D").focus_area(origin + Vector3(8, 0, 0), Vector2(30, 18))
	for sid in SKILLS:
		var foes: Array = []
		for i in 9:
			var e: Node3D = (load("res://scenes/enemy_3d.tscn") as PackedScene).instantiate()
			main.add_child(e)
			e.global_position = origin + Vector3(7 + (i % 3) * 1.6, 0, -2 + (i / 3) * 1.6)
			ElementSkills3D.stun(e, 60.0)
			e.max_hp = 99999
			e.current_hp = 99999
			foes.append(e)
		for i in 90:
			await process_frame
		main.get_node("CameraController3D").focus_area(origin + Vector3(8, 0, 0), Vector2(30, 18))
		for i in 10:
			await process_frame
		print(sid, " hits=", ElementSkills3D.cast(ElementSkills3D.SKILLS[sid], origin, 50, 15.0, main))
		await _shot(sid, 30)
		for e in foes:
			e.queue_free()
		await create_timer(2.0).timeout
	quit(0)
