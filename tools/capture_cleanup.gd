extends SceneTree

## 소품 정리 확인 캡처(2026-11-22): 상자·통·수레, 숲속 외딴집, 서쪽 전선 말뚝·깃발·천막이 사라졌는지.

const OUT := "D:/game-art/ui_review_20261121"


func _initialize() -> void:
	call_deferred("_run")


func _shot(name: String) -> void:
	for i in 25:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/cleanup_%s.png" % [OUT, name])


func _run() -> void:
	root.size = Vector2i(1280, 720)
	DisplayServer.window_set_size(root.size)
	root.get_node("GameTime").set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 60:
		await process_frame
	var camera := main.get_node("CameraController3D")
	for spot in [["plaza", Vector3(0, 0, 0)], ["north_gate", Vector3(-42, 0, -80)], ["farm", Vector3(105, 0, 150)], ["front", Vector3(-215, 0, 0)], ["frontline", Vector3(-420, 0, 30)], ["camp", Vector3(-128, 0, 0)], ["camp_south", Vector3(-128, 0, 70)], ["north_gate2", Vector3(0, 0, -100)], ["royal_road", Vector3(220, 0, 15)], ["farm2", Vector3(30, 0, 170)], ["north_rocks", Vector3(138, 0, -640)]]:
		camera.focus_area(spot[1], Vector2(90, 50))
		await _shot(spot[0])
	var left := {}
	for n in main.find_children("*", "", true, false):
		var k := str(n.get_meta("town_kind", ""))
		if k in ["crates", "barrels", "cart"]:
			left[k] = left.get(k, 0) + 1
	print("PROPS_LEFT ", left)
	print("CAPTURE_DONE")
	quit(0)
