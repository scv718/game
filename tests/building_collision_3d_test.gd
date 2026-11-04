extends SceneTree

var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	root.get_node("GameTime").set_auto_advance(false)
	var world: Node3D = load("res://scenes/world3d.tscn").instantiate()
	root.add_child(world)
	var index := 0
	for role in ["lumberyard", "quarry", "farm"]:
		var building: Node3D = load("res://scenes/%s_3d.tscn" % role).instantiate()
		building.position = Vector3(index * 40, 0, 100)
		world.add_child(building)
		await physics_frame
		await physics_frame
		var enemy: CharacterBody3D = load("res://scenes/enemy_3d.tscn").instantiate()
		world.add_child(enemy)
		enemy.set_physics_process(false)
		await physics_frame
		var faces := PackedVector3Array()
		for mesh in building.get_node("Visual/ArtModel").find_children("*", "MeshInstance3D", true, false):
			if mesh.mesh == null:
				continue
			for vertex in mesh.mesh.get_faces():
				faces.append(mesh.global_transform * vertex)
		var missed := 0
		var rays := 0
		var sweeps := 0
		for offset in [-2.5, -1.0, 0.0, 1.0, 2.5]:
			for direction in [Vector3.RIGHT, Vector3.BACK]:
				var across: Vector3 = Vector3.BACK if direction == Vector3.RIGHT else Vector3.RIGHT
				var center: Vector3 = building.global_position + Vector3.UP + across * offset
				var start: Vector3 = center - direction * 12
				var end: Vector3 = center + direction * 12
				var nearest := INF
				for triangle in range(0, faces.size(), 3):
					var point = Geometry3D.segment_intersects_triangle(start, end, faces[triangle], faces[triangle + 1], faces[triangle + 2])
					if point != null:
						nearest = minf(nearest, start.distance_to(point))
				if nearest == INF:
					continue
				rays += 1
				var query := PhysicsRayQueryParameters3D.create(start, end, CollisionLayers3D.BUILDING)
				var hit := world.get_world_3d().direct_space_state.intersect_ray(query)
				if hit.is_empty() or start.distance_to(hit.position) > nearest + .02:
					missed += 1
				var pose := enemy.global_transform
				pose.origin = start - Vector3.UP
				if not enemy.test_move(pose, end - start):
					sweeps += 1
		checks += 1
		if missed > 0 or rays == 0:
			failures += 1
		print("%s: %s visible wall rays=%d missing collision=%d" % ["PASS" if missed == 0 and rays > 0 else "FAIL", role, rays, missed])
		checks += 1
		if sweeps > 0 or rays == 0:
			failures += 1
		print("%s: %s existing enemy body blocked at every sampled exterior" % ["PASS" if sweeps == 0 and rays > 0 else "FAIL", role])
		enemy.queue_free()
		index += 1
	print("BUILDING_COLLISION_ASSERTIONS=%d/%d" % [checks - failures, checks])
	print("BUILDING_COLLISION_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
