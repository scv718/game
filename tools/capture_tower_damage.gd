extends SceneTree

## 2026-11-25: 감시탑 파손 모델(100/70/30/0)이 원래 자리·크기에 맞게 바뀌는지 캡처.

const OUT := "D:/game-art/ui_review_20261125"


func _initialize() -> void:
	call_deferred("_run")


func _shot(name: String) -> void:
	for i in 40:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/tower_damage_%s.png" % [OUT, name])
	print("saved ", name)


func _run() -> void:
	root.size = Vector2i(1280, 720)
	DisplayServer.window_set_size(root.size)
	root.get_node("GameTime").set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 60:
		await process_frame
	var tower: WatchTower3D = WatchTower3D.towers(self)[0]
	tower.add_soldier()
	var camera := main.get_node("CameraController3D")
	camera.position = Vector3(tower.global_position.x, 0.0, tower.global_position.z)
	if camera.has_method("set_zoom"):
		camera.set_zoom(0.6)
	await _shot("100")
	SiegeTarget3D.damage(tower, 100)
	await _shot("70")
	SiegeTarget3D.damage(tower, 100)
	await _shot("30")
	SiegeTarget3D.damage(tower, 100)
	await _shot("0")
	quit()
