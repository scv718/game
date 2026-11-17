extends SceneTree
## 채석장 창 캡처: 광부 1명 고용한 상태로 채석장을 선택해 찍는다. 결과: D:/game-art/quarry_pit/ingame_window.png
const SITE := preload("res://scripts/medieval_quarry_site_3d.gd")
func _initialize(): call_deferred("_run")
func _run():
	root.size = Vector2i(1600, 900)
	root.get_node("GameTime").set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main); current_scene = main
	for i in 150: await process_frame
	var q: Quarry3D = get_first_node_in_group("site_quarry_3d")
	root.get_node("VillageResources").add("gold", 100)
	SITE.hire(q)
	var cam := get_first_node_in_group("camera_controller_3d")
	cam.focus_area(q.global_position + Vector3(-6, 0, 0), Vector2(110, 62))
	var hud := get_first_node_in_group("command_hud_3d")
	hud.selected_building = q
	hud._refresh_context()
	for i in 200: await process_frame
	await RenderingServer.frame_post_draw
	print("CAPTURE=", root.get_texture().get_image().save_png("D:/game-art/quarry_pit/ingame_window.png"))
	quit(0)
