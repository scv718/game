extends SceneTree

## 방어벽 단계 비교 캡처(2026-12-11): 서문 앞에 목책 Lv1 · 강화 목책 Lv2 · 돌 성벽 Lv3 줄을 나란히 세운다.
## 줄마다 성한 것 2칸(이어 붙임) + 반파 1칸 + 무너짐 1칸. 실행: godot --path . -s tools/capture_wall_tiers.gd -- <out_dir> <tag>

var _out := "D:/game-art/defense_upgrade_20261211"
var _tag := "after"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	if args.size() > 1:
		_tag = args[1]
	call_deferred("_run")


func _shot(name: String) -> void:
	for i in 20:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s_%s.png" % [_out, _tag, name])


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
	var parent: Node = world.find_child("TownWall3D", true, false)
	if parent == null:
		parent = world
	# 서문 바깥 풀밭: 위에서부터 Lv1 / Lv2 / Lv3 가로 줄(4칸, 끝끼리 이어 붙임) + 줄 끝에서 꺾이는 세로 1칸
	for tier in 3:
		for k in 5:
			var piece := TownWall3D.make_segment("palisade", FortressLayout3D.BUILDING_SCALE, 12.0)
			piece.set_meta(SiegeTarget3D.META_PLAYER_WALL, true)
			parent.add_child(piece)
			var z := -62.0 + tier * 22.0
			if k < 4:
				piece.global_transform = Transform3D(Basis.IDENTITY, Vector3(-216 + k * 12, 0, z))
			else:
				piece.global_transform = Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(-222 - 0.0, 0, z + 6))
			if tier == 1:
				piece.set_meta(SiegeTarget3D.META_REINFORCED, true)
				piece.set_meta(SiegeTarget3D.META_MAX, SiegeTarget3D.REINFORCED_WALL_HP)
				TownWall3D.mark_reinforced(piece)
			elif tier == 2:
				TownWall3D.restyle_segment(piece, "fortress")
				piece.set_meta(SiegeTarget3D.META_MAX, SiegeTarget3D.WALL_SEGMENT_HP)
			var mx := SiegeTarget3D.max_hp(piece)
			if k == 2:
				SiegeTarget3D.damage(piece, int(mx * 0.6))
			elif k == 3:
				SiegeTarget3D.damage(piece, mx * 10)
	var camera := main.get_node("CameraController3D")
	for i in 30:
		await process_frame
	camera.focus_area(Vector3(-196, 0, -38), Vector2(36, 30))
	await _shot("day")
	camera.focus_area(Vector3(-204, 0, -40), Vector2(16, 12))
	await _shot("day_zoom")
	# 건설 미리보기: Lv1 줄 오른쪽 끝에 이어 붙이는 청사진
	root.get_node("VillageResources").add("wood", 100)
	var builder = get_first_node_in_group("town_builder_3d")
	builder.begin("town_wall")
	camera.focus_area(Vector3(-180, 0, -56), Vector2(22, 14))
	for i in 10:
		await process_frame
	builder._mouse = root.get_viewport().get_camera_3d().unproject_position(Vector3(-166, 0, -62))
	builder.update_preview(Vector3(-166, 0, -62))
	await _shot("preview")
	builder.cancel()
	time.advance(time.get_phase_duration() + 0.1)
	for i in 30:
		await process_frame
	camera.focus_area(Vector3(-196, 0, -38), Vector2(36, 30))
	await _shot("night")
	print("CAPTURE_DONE")
	quit(0)
