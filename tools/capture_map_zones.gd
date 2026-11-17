extends SceneTree

## 맵 구역 캡처(2026-11-08): 오염지대·포탈·북쪽 산맥·북부 균열·던전·석재 지대·왕도·남쪽 생산 지대·야생지·전경.
## 사용: godot --path . -s res://tools/capture_map_zones.gd -- <tag>   결과: D:/game-art/map_zones_review/

const OUT := "D:/game-art/map_zones_review"
const SPOTS := [
	["corruption", Vector3(-960, 0, -220), Vector2(150, 84)],
	["portal", Vector3(-1030, 0, 18), Vector2(170, 96)],
	["north_range", Vector3(-250, 0, -640), Vector2(260, 146)],
	["portal_wide", Vector3(-1010, 0, -90), Vector2(560, 315)],
	["portal_play", Vector3(-1060, 0, -60), Vector2(300, 169)],
	["portal_user", Vector3(-1400, 0, -40), Vector2(1140, 890)],
	["west_full", Vector3(-1450, 0, -40), Vector2(1800, 1012)],
	["north_portal", Vector3(-18, 0, -1000), Vector2(440, 248)],
	["west_meadow", Vector3(-320, 0, 10), Vector2(170, 96)],
	["west_gate", Vector3(-840, 0, 18), Vector2(110, 62)],
	["front_line", Vector3(-640, 0, 18), Vector2(170, 96)],
	["north_gate", Vector3(-18, 0, -650), Vector2(110, 62)],
	["dungeon", Vector3(501, 0, -614), Vector2(110, 62)],
	["stone_zone", Vector3(284, 0, 142), Vector2(110, 62)],
	["royal_road", Vector3(280, 0, 10), Vector2(170, 96)],
	["south_belt", Vector3(0, 0, 180), Vector2(170, 96)],
	["south_wilds", Vector3(95, 0, 600), Vector2(260, 146)],
	["village_wide", Vector3(0, 0, 20), Vector2(620, 349)],
	["lumber_camp", Vector3(-132, 0, 168), Vector2(120, 68)],
	["lumber_wide", Vector3(-90, 0, 150), Vector2(330, 186)],
	["overview", Vector3(-150, 0, -50), Vector2(1500, 844)],
]


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var tag: String = OS.get_cmdline_user_args()[0] if not OS.get_cmdline_user_args().is_empty() else "now"
	root.size = Vector2i(1600, 900)
	DisplayServer.window_set_size(root.size)
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 60:
		await process_frame
	var cam := get_first_node_in_group("camera_controller_3d")
	DirAccess.make_dir_recursive_absolute(OUT)
	var zones := get_first_node_in_group("natural_world_3d").get_node_or_null("MapZones3D")
	print("ZONES placed=", zones.placed if zones != null else -1)
	var only: PackedStringArray = OS.get_cmdline_user_args()[1].split(",") if OS.get_cmdline_user_args().size() > 1 else PackedStringArray()
	for s in SPOTS:
		if not only.is_empty() and not only.has(s[0]):
			continue
		cam.focus_area(s[1], s[2])
		for i in 300:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/%s_%s.png" % [OUT, tag, s[0]])
	print("CAPTURE_DONE")
	quit(0)
