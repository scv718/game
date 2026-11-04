extends SceneTree

const OUTPUT := "D:/game-art/ui_review_20261104"
var attacks := 0
var starting_positions: Dictionary = {}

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
	await _frames(30)
	root.get_node("VillageResources").add("wood", 50)
	root.get_node("InnCapacity").upgrade()
	for i in 5:
		var merc := MercenaryData.new()
		merc.id = "defense_review_%d" % i
		merc.display_name = ["카엘", "엘린", "브론", "세라", "로웬"][i]
		merc.set_defense_zone(MercenaryData.DefenseZone.WEST)
		root.get_node("MercenaryRoster").add_mercenary(merc)
	for gate in get_nodes_in_group("gates_3d"):
		gate.set_closed()
	time.advance(time.get_phase_duration() + .1)
	await _frames(10)
	var camera := main.get_node("CameraController3D")
	camera.focus_area(Vector3(-280, 0, 5), Vector2(340, 160))
	for enemy in get_nodes_in_group("enemies_3d"):
		starting_positions[enemy.get_instance_id()] = enemy.global_position
		enemy.attack_performed.connect(_attack)
	await _frames(150)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OUTPUT + "/expanded_approach_1280x720.png")
	await _frames(450)
	camera.focus_area(Vector3(-95, 0, 0), Vector2(150, 110))
	await _frames(1050)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OUTPUT + "/defense_live_1280x720.png")
	var moved := 0
	for enemy in get_nodes_in_group("enemies_3d"):
		if starting_positions.has(enemy.get_instance_id()) and enemy.global_position.distance_to(starting_positions[enemy.get_instance_id()]) > 100:
			moved += 1
	print("DEFENSE_APPROACH_MOVED=%d GATE_ATTACKS=%d" % [moved, attacks])
	print("DEFENSE_APPROACH_RESULT=" + ("PASS" if attacks > 0 else "FAIL"))
	quit(0 if attacks > 0 else 1)

func _frames(count: int) -> void:
	for i in count:
		await process_frame

func _attack(target: Node) -> void:
	if target is Gate3D:
		attacks += 1
