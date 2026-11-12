extends SceneTree

## 내비 비용 분해: 지오메트리 파싱 / 동기 bake / navmesh 크기 / 경로 질의 1회 비용.

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 60:
		await process_frame
	var nav: NavigationManager3D = get_first_node_in_group("navigation_3d")
	var root_node: Node = nav._resolve_parse_root()
	var mesh: NavigationMesh = nav._make_nav_mesh()
	var src := NavigationMeshSourceGeometryData3D.new()
	var t0 := Time.get_ticks_usec()
	NavigationServer3D.parse_source_geometry_data(mesh, src, root_node)
	var t1 := Time.get_ticks_usec()
	print("NAV parse_ms=%.1f verts=%d" % [(t1 - t0) / 1000.0, src.get_vertices().size() / 3])
	var cur: NavigationMesh = nav.get_nav_region().navigation_mesh
	print("NAV polygons=%d vertices=%d cell=%.3f" % [cur.get_polygon_count(), cur.vertices.size(), cur.cell_size])
	var map := nav.get_navigation_map()
	for i in 30:
		await physics_frame
	var pairs := [[Vector3(-300, 0, 0), Vector3(40, 0, 0)], [Vector3(-120, 0, 30), Vector3(60, 0, -10)], [Vector3(0, 0, -300), Vector3(40, 0, 0)], [Vector3(-60, 0, 0), Vector3(-30, 0, 5)], [Vector3(-300, 0, 0), Vector3(900, 0, 900)], [Vector3(-200, 0, 10), Vector3(55, 0, 0)]]
	for p in pairs:
		var a := Time.get_ticks_usec()
		var path := NavigationServer3D.map_get_path(map, p[0], p[1], true)
		print("NAV path %s->%s ms=%.2f points=%d" % [p[0], p[1], (Time.get_ticks_usec() - a) / 1000.0, path.size()])
	var counts := {}
	for n in root_node.find_children("*", "CollisionObject3D", true, false):
		var k: String = n.get_class() + ("/" + n.get_parent().name.rstrip("0123456789") if n.get_parent() != null else "")
		counts[k] = counts.get(k, 0) + 1
	var keys := counts.keys()
	keys.sort_custom(func(x, y): return counts[x] > counts[y])
	print("NAV colliders top: ", keys.slice(0, 12).map(func(k): return "%s=%d" % [k, counts[k]]))
	quit(0)
