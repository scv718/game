extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	root.get_node("GameTime").set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	var farm: Node3D = load("res://scenes/farm_3d.tscn").instantiate()
	farm.position = Vector3(-30, 0, 150)
	main.get_node("World3D").add_child(farm)
	var nav := main.get_node("World3D/NavigationManager3D")
	nav.rebuild_navigation()
	for i in 4:
		await physics_frame
	var map: RID = nav.get_navigation_map()
	print("FARM_NAV_POLYGONS=", nav.get_nav_region().navigation_mesh.get_polygon_count())
	for mask in [CollisionLayers3D.GROUND, CollisionLayers3D.MASK_ACTOR_SOLID]:
		var mesh: NavigationMesh = nav._make_nav_mesh()
		mesh.geometry_collision_mask = mask
		var source := NavigationMeshSourceGeometryData3D.new()
		NavigationServer3D.parse_source_geometry_data(mesh, source, main.get_node("World3D"))
		var bounds := AABB()
		var vertices: PackedFloat32Array = source.get_vertices()
		for i in range(0, vertices.size(), 3):
			bounds = bounds.expand(Vector3(vertices[i], vertices[i + 1], vertices[i + 2]))
		print("PARSE_MASK=", mask, " vertices=", vertices.size(), " bounds=", bounds)
		NavigationServer3D.bake_from_source_geometry_data(mesh, source)
		print("BAKE_MASK=", mask, " polygons=", mesh.get_polygon_count())
	for point_name in ["SpawnPoint", "WorkPoint", "WorkPoint2", "DepositPoint"]:
		var p: Vector3 = farm.get_node(point_name).global_position
		print(point_name, " point=", p, " closest=", NavigationServer3D.map_get_closest_point(map, p), " path=", NavigationServer3D.map_get_path(map, farm.get_node("SpawnPoint").global_position, p, true))
	quit()
