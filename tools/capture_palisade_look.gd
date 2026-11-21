extends SceneTree

## 목책 가시성 캡처(2026-11-22): 서문 앞 플레이어 목책 줄을 낮·밤에.

const OUT := "D:/game-art/ui_review_20261121"


func _initialize() -> void:
	call_deferred("_run")


func _shot(name: String) -> void:
	for i in 20:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/palisade_%s.png" % [OUT, name])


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
	var world := get_first_node_in_group("world3d")
	var parent := world.find_child("TownWall3D", true, false)
	var pieces := []
	var wall_script = load("res://scripts/town_wall_3d.gd")
	var siege = load("res://scripts/siege_target_3d.gd")
	for k in 5:
		var piece = wall_script.make_segment("palisade", 1.5, 12.0)
		piece.set_meta("player_wall", true)
		(parent if parent != null else world).add_child(piece)
		piece.global_transform = Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(-112, 0, -24 + k * 12))
		pieces.append(piece)
	# 몇 개는 다치게
	siege.damage(pieces[1], 60)
	siege.damage(pieces[2], 140)
	siege.damage(pieces[3], 9999)
	var camera := main.get_node("CameraController3D")
	for i in 30:
		await process_frame
	camera.focus_area(Vector3(-104, 0, 0), Vector2(70, 40))
	await _shot("day")
	# 마우스 올리기 확인: 다친 목책(1번) 가운데를 가리키면 그 목책이 잡히고 설명이 뜬다
	var health = root.find_child("StructureHealth", true, false)
	var cam := root.get_viewport().get_camera_3d()
	var mid := cam.unproject_position(pieces[2].global_position + Vector3.UP * 2.2)
	health._mouse = mid
	health.set_process_input(false)
	var bars: Array = health.scan(mid)
	print("HOVER ", health.hovered == pieces[2], " bars=", bars.size())
	await _shot("hover")
	time.advance(time.get_phase_duration() + 0.1)
	for i in 30:
		await process_frame
	camera.focus_area(Vector3(-104, 0, 0), Vector2(70, 40))
	await _shot("night")
	print("CAPTURE_DONE")
	quit(0)
