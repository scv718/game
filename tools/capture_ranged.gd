extends SceneTree

## 원거리 캡처(2026-11-19): 궁수·마법사가 늘어난 사거리에서 쏘는 화살·마력 구슬이 날아가는 중간 모습.

const OUT := "D:/game-art/ui_review_20261118"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	root.size = Vector2i(1280, 720)
	DisplayServer.window_set_size(root.size)
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 40:
		await process_frame
	time.advance(time.get_phase_duration() + 0.1)
	for i in 10:
		await process_frame
	var world := get_first_node_in_group("world3d")
	var smith := Runes3D.find_smith(self)
	var base: Vector3 = smith.global_position + Vector3(10, 0, 10)
	var scene: PackedScene = load("res://scenes/mercenary_3d.tscn")
	var shooters: Array = []
	for s in [["cap_ra", MercenaryData.MercClass.ARCHER, "crossbow_ranger", Vector3(0, 0, -3)], ["cap_rm", MercenaryData.MercClass.MAGE, "greatstaff_mage", Vector3(0, 0, 4)]]:
		var m := MercenaryData.new(s[0], s[0], s[1])
		MercSprite3D.assign_look(s[0], s[2])
		var a: MercenaryActor3D = scene.instantiate()
		a.merc_data = m
		world.add_child(a)
		a.global_position = base + s[3]
		a.set_physics_process(false)
		shooters.append(a)
	var foes: Array = []
	for k in 2:
		var e: EnemyActor3D = load("res://scenes/enemy_3d.tscn").instantiate()
		e.setup("cap_rf%d" % k, "적", "west")
		e.records_death = false
		e.max_hp = 9999
		world.add_child(e)
		e.global_position = base + Vector3(19 if k == 0 else 16.5, 0, -3 if k == 0 else 4)
		e.current_hp = 9999
		e.set_physics_process(false)
		foes.append(e)
	var camera := main.get_node("CameraController3D")
	camera.focus_area(base + Vector3(9, 0, 0), Vector2(16, 9))
	for i in 10:
		await process_frame
	for k in 2:
		shooters[k]._target = foes[k]
		shooters[k]._attack_cd = 0.0
		shooters[k]._attack_step()
	await create_timer(0.3).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/ranged_flight.png" % OUT)
	print("CAPTURE_DONE")
	quit(0)
