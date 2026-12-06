extends SceneTree

## 몬스터 한 종 게임 안 정지 캡처(2026-12-06): 풀밭에 용병 2명과 몬스터(LOOK, 등급 TIER)를 붙여 세우고 몬스터가 공격하는 순간을 찍는다.
## LOOK=headless_knight TIER=elite

const OUT := "D:/game-art/mercs_ai/pixellab/monsters_20261206/ingame"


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
	time.advance(time.get_phase_duration() + 0.1)
	for i in 10:
		await process_frame
	for e in get_nodes_in_group("enemies_3d"):
		e.queue_free()
	var look := OS.get_environment("LOOK")
	var tier := OS.get_environment("TIER") if OS.get_environment("TIER") != "" else "common"
	var center := Vector3(-60, 0, 45)
	var e: EnemyActor3D = load("res://scenes/enemy_3d.tscn").instantiate()
	e.setup("pose_" + look, "Raider", "west")
	e.sprite_look = look
	e.set_meta("tier", tier)
	get_first_node_in_group("world3d").add_child(e)
	e.global_position = center
	e.set_physics_process(false)
	var cam := main.get_node("CameraController3D")
	cam.focus_area(center, Vector2(12, 7))
	for i in 10:
		await process_frame
	var sprite: AnimatedSprite3D = e.find_child("*", true, false) as AnimatedSprite3D
	for n in e.find_children("*", "AnimatedSprite3D", true, false):
		sprite = n
	var dirs := ["south", "south-east", "east"]
	for k in dirs.size():
		sprite.play(StringName("walk_" + dirs[k]))
		await create_timer(0.25).timeout
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/pose_%s_walk_%s.png" % [OUT, look, dirs[k]])
		sprite.play(StringName("attack_" + dirs[k]))
		await create_timer(0.3).timeout
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/pose_%s_attack_%s.png" % [OUT, look, dirs[k]])
	print("CAPTURE_DONE")
	quit(0)
