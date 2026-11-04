extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	root.get_node("GameTime").set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await process_frame
	for role in ["lumberyard", "quarry", "farm"]:
		var building: Node3D = load("res://scenes/%s_3d.tscn" % role).instantiate()
		main.get_node("World3D").add_child(building)
		_audit(building, role)
	for building in get_nodes_in_group("core_buildings_3d"):
		_audit(building, building.get_core_type())
	quit()

func _audit(building: Node3D, role: String) -> void:
	var shape: CollisionShape3D = building.get_node("CollisionShape3D")
	print("BODY %s COLLISION=%s CENTER=%s" % [role, shape.shape.size, shape.position])
	for mesh in building.get_node("Visual").find_children("*", "MeshInstance3D", true, false):
		if not mesh.is_visible_in_tree() or mesh.mesh == null:
			continue
		var xf: Transform3D = building.global_transform.affine_inverse() * mesh.global_transform
		var bounds := AABB()
		var found := false
		for point in mesh.mesh.get_faces():
			var v: Vector3 = xf * point
			if v.y < .25 or v.y > 2.0:
				continue
			bounds = bounds.expand(v) if found else AABB(v, Vector3.ZERO)
			found = true
		if found:
			print("  MESH=%s LOW_GEOMETRY=%s" % [mesh.name, bounds])
