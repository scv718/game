extends SceneTree

## 2026-12-01 새 용병 8명 게임 안 확인: 기존 용병(카일) 옆에 줄 세워 크기·발 위치·공격 칸 잘림을 본다.
const OUT := "D:/game-art/new_mercs_ingame_20261201"
const LOOKS := ["rustcloak_swordsman", "m1_bastard", "m2_veteran", "m3_knight", "f2_wanderer", "w2_spark_girl", "s2_tempest_witch", "f1_tsundere", "m1_lighter"]


func _initialize() -> void:
	call_deferred("_run")


func _shot(name: String) -> void:
	for i in 20:
		await process_frame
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
	var sprites: Array = []
	for i in LOOKS.size():
		var m := (load("res://scenes/mercenary_3d.tscn") as PackedScene).instantiate() as MercenaryActor3D
		m.model_look = LOOKS[i]
		main.add_child(m)
		m.global_position = Vector3(-75 + i * 5.0, 0, 44)
		m.set_physics_process(false)
		sprites.append(m._sprite)
	var cam := main.get_node("CameraController3D")
	cam.focus_area(Vector3(-55, 0, 44), Vector2(52, 30))
	for s in sprites:
		s.play(&"idle_south")
	await _shot("idle")
	for s in sprites:
		s.play(&"attack_south"); s.pause(); s.frame = 3
	await _shot("attack_f3")
	for s in sprites:
		s.play(&"walk_east"); s.pause(); s.frame = 2
	await _shot("walk_east")
	quit(0)
