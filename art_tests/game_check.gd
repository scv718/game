extends SceneTree

## 실제 main_3d를 그대로 띄워(코드 변경 반영) 낮/밤 화면과 프레임 시간을 확인한다. 검수용, 커밋하지 않음.

const OUT := "C:/Users/skfnx/AppData/Local/Temp/claude/F--/75c67411-2a94-4371-81ce-923b8ac80d6e/scratchpad/game_check/"
const WIN := Vector2i(1600, 900)

var _main: Node
var _frame := 0
var _step := 0
var _wait := 0
var _t0 := 0
var _samples: Array = []
var _sampling := false


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	DisplayServer.window_set_size(WIN)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	root.size = WIN


func _process(_d: float) -> bool:
	_frame += 1
	var now := Time.get_ticks_usec()
	if _sampling and _t0 > 0:
		_samples.append(now - _t0)
	_t0 = now
	if _frame < _wait:
		return false
	match _step:
		0:
			root.get_node("GameTime").set_auto_advance(false)
			root.get_node("ThreatSystem").set_auto_grow(false)
			_main = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
			root.add_child(_main)
			current_scene = _main
			_next(150)
		1:
			var ctrl := _main.get_node("CameraController3D")
			print("DAY pitch=%.1f zoom_target=%.2f cam_size=%.1f" % [ctrl.pitch_degrees, ctrl.get_zoom_target(), ctrl.get_camera().size])
			_shot("day")
			var nav := _main.get_node("World3D/NavigationManager3D")
			for sp in [Vector3(-25, 0, -180), Vector3(25, 0, 180), Vector3(180, 0, -25), Vector3(-180, 0, 25)]:
				var path := NavigationServer3D.map_get_path(nav.get_navigation_map(), sp, Vector3(1.5, 0, 1), true)
				var end_ok: bool = path.size() > 0 and path[path.size() - 1].distance_to(Vector3(1.5, 0, 1)) < 1.5
				var through := "none"
				for q in path:
					if absf(absf(q.x) - 36.0) < 2.0 and absf(q.z) < 3.0 or absf(absf(q.z) - 36.0) < 2.0 and absf(q.x) < 3.0:
						through = "gate"
				print("NAV from %s reach_plaza=%s pts=%d crossing=%s" % [sp, end_ok, path.size(), through])
			var nm: NavigationMesh = nav.get_nav_region().navigation_mesh
			var mp: RID = nav.get_navigation_map()
			print("NAVMAP active=%s iter=%d regions=%d same_as_world=%s cell=%.3f" % [NavigationServer3D.map_is_active(mp), NavigationServer3D.map_get_iteration_id(mp), NavigationServer3D.map_get_regions(mp).size(), mp == _main.get_viewport().world_3d.navigation_map, NavigationServer3D.map_get_cell_size(mp)])
			print("NAVREGION map=%s enabled=%s cell=%.3f" % [nav.get_nav_region().get_navigation_map() == mp, nav.get_nav_region().enabled, nav.get_nav_region().navigation_mesh.cell_size])
			print("CLOSEST %s" % NavigationServer3D.map_get_closest_point(mp, Vector3(10, 0, -20)))
			print("NAVMESH polys=%d verts=%d" % [nm.get_polygon_count() if nm else -1, nm.vertices.size() if nm else -1])
			for pair in [[Vector3(10, 0, -20), Vector3(1.5, 0, 1)], [Vector3(-60, 0, -60), Vector3(-60, 0, 60)], [Vector3(-60, 0, 0), Vector3(1.5, 0, 1)]]:
				var pp := NavigationServer3D.map_get_path(nav.get_navigation_map(), pair[0], pair[1], true)
				print("NAVPAIR %s -> %s pts=%d end=%s" % [pair[0], pair[1], pp.size(), pp[pp.size() - 1] if pp.size() else "-"])
			var fill: Node = root.find_child("TownFill3D", true, false)
			print("TOWN placed=%d skipped=%d district_houses=%d wall_segments=%d" % [fill.get_placed_count(), fill.get_skipped_count(), fill.get_district_house_count(), root.find_child("TownWall3D", true, false).get_segment_count()])
			_start_sampling()
			_next(240)
		2:
			_report("pixel_on")
			_main.get_node("PixelView3D").set_enabled(false)
			_next(30)
		3:
			_start_sampling()
			_next(240)
		4:
			_report("pixel_off")
			_shot("day_pixel_off")
			_main.get_node("PixelView3D").set_enabled(true)
			var gt := root.get_node("GameTime")
			gt.advance(gt.get_phase_duration() - gt.get_phase_elapsed() + 0.5)
			_next(300)
		5:
			var ctrl := _main.get_node("CameraController3D")
			print("NIGHT phase=%s pitch=%.1f zoom_target=%.2f" % [root.get_node("GameTime").get_phase_name(), ctrl.pitch_degrees, ctrl.get_zoom_target()])
			var markers := 0
			for a in get_nodes_in_group("enemies_3d") + get_nodes_in_group("mercenaries_3d"):
				var m = a.get_node_or_null("TeamMarker")
				if m != null and m.visible:
					markers += 1
			print("NIGHT units=%d visible_markers=%d" % [get_nodes_in_group("enemies_3d").size() + get_nodes_in_group("mercenaries_3d").size(), markers])
			var lit := 0
			for d in root.find_children("BuildingDressing", "", true, false):
				if d.is_night_lit():
					lit += 1
			var models := root.find_children("ArtModel", "", true, false).size()
			var tiles: Node = root.find_child("GroundTiles3D", true, false)
			print("NIGHT lit_buildings=%d art_models=%d ground_tiles=%d" % [lit, models, tiles.get_tile_count() if tiles else -1])
			_shot("night")
			var actors := get_nodes_in_group("mercenaries_3d") + get_nodes_in_group("enemies_3d")
			if not actors.is_empty():
				ctrl.focus_area((actors[0] as Node3D).global_position, Vector2(5, 4))
			_next(120)
		6:
			for a in get_nodes_in_group("mercenaries_3d") + get_nodes_in_group("enemies_3d"):
				print("UNIT %s at %s" % [a.name, (a as Node3D).global_position])
			_shot("units_night")
			_next(1)
		_:
			quit(0)
			return true
	return false


func _next(n: int) -> void:
	_step += 1
	_wait = _frame + n


func _start_sampling() -> void:
	_samples.clear()
	_sampling = true


func _report(tag: String) -> void:
	_sampling = false
	var s := _samples.duplicate()
	s.sort()
	var total := 0
	for v in s:
		total += v
	var avg := float(total) / maxf(s.size(), 1) / 1000.0
	print("PERF %s frames=%d avg_ms=%.2f p95_ms=%.2f fps=%.0f" % [tag, s.size(), avg, float(s[int(s.size() * 0.95)]) / 1000.0, 1000.0 / avg])


func _shot(name: String) -> void:
	root.get_viewport().get_texture().get_image().save_png(OUT + name + ".png")
	print("SHOT ", name)
