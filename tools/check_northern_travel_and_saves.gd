extends SceneTree

const APPROACH := Vector3(-18, 0, -310)
const NORTH_EDGE := Vector3(-18, 0, -1147)
const RIDGE_AUDIT_MASK := 1 << 30
const MAX_TRAVEL_FRAMES := 11000
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var save_script := load("res://scripts/save_game_3d.gd") as GDScript
	if FileAccess.file_exists(save_script.PENDING_PATH):
		push_error("A pending game load already exists; the audit will not consume it.")
		quit(2)
		return
	var clock := root.get_node("GameTime")
	clock.set_auto_advance(false)
	var main := (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	root.add_child(main)
	current_scene = main
	var world := get_first_node_in_group("world3d")
	var navigation := get_first_node_in_group("navigation_3d")
	var ridge := get_first_node_in_group("terrain_footprints_3d") as StaticBody3D
	var nav_map: RID = navigation.get_navigation_map()
	for frame in 1800:
		if NavigationServer3D.map_get_iteration_id(nav_map) > 0 and NavigationServer3D.map_get_closest_point(nav_map, APPROACH).distance_to(APPROACH) < 1.0:
			break
		await physics_frame
	if not navigation.is_target_reachable(APPROACH, NORTH_EDGE):
		push_error("The baked route is not ready or the northern edge is unreachable.")
		quit(3)
		return

	var merc_data := MercenaryData.new("north_travel_test", "North travel")
	var merc := (load("res://scenes/mercenary_3d.tscn") as PackedScene).instantiate() as CharacterBody3D
	merc.merc_data = merc_data
	merc.position = APPROACH
	world.add_child(merc)
	print("TRAVEL mercenary starting at ", merc.global_position)
	merc.order_move(NORTH_EDGE)
	await _observe("mercenary", [merc], NORTH_EDGE, ridge, true)
	merc.queue_free()
	await physics_frame

	var spawner := main.get_node("FirstEncounterSpawner3D")
	var enemies: Array[CharacterBody3D] = []
	var route := spawner.build_route_waypoints("north", NORTH_EDGE, world) as Array
	var may_spawn_north := false
	for wave in range(1, 21):
		for entry in spawner.wave_plan(wave):
			may_spawn_north = may_spawn_north or entry.dir == "north"
	print("WAVE_PLAN north in waves 1-20=", may_spawn_north)
	var enemy_scene := load("res://scenes/enemy_3d.tscn") as PackedScene
	for i in range(6):
		var enemy := spawner._make_enemy(enemy_scene, "common", "north", i) as CharacterBody3D
		var offset := spawner.mob_slot(i, 6, "north") as Vector3
		var start := NORTH_EDGE + offset
		start.z = maxf(start.z, NORTH_EDGE.z)
		enemy.role = MonsterRoles3D.Role.COMMANDER if i == 2 else MonsterRoles3D.Role.CHARGER
		enemy.records_death = false
		enemy.position = start
		world.add_child(enemy)
		var lane: float = offset.dot(spawner._lateral("north"))
		var march: Array = spawner.lane_route(spawner._mob_waypoints("north", NORTH_EDGE, route), NORTH_EDGE, lane, spawner.gate_lane_caps())
		march = march.filter(func(p: Vector3): return p.z < APPROACH.z)
		enemy.set_route(march, APPROACH + Vector3(lane, 0, 28))
		enemies.append(enemy)
	var packs: Array = spawner._form_pack(enemies)
	print("WAVE_FORMATION packs=", packs.size(), " troops=", enemies.size())
	failures += int(packs.size() != 1 or packs[0].members.size() != 5)
	await _observe("north_enemy_pack", enemies, APPROACH, ridge, false)
	for enemy in enemies:
		enemy.queue_free()
	await physics_frame
	if not await _audit_saves(ridge, get_first_node_in_group("save_game_3d")):
		failures += 1
	print("FOLLOWUP_RESULT failures=", failures)
	quit(int(failures > 0))


func _observe(label: String, actors: Array, destination: Vector3, ridge: StaticBody3D, northbound: bool) -> void:
	var stats: Array[Dictionary] = []
	for actor: CharacterBody3D in actors:
		stats.append({"start": actor.global_position, "sample": actor.global_position,
			"arrival": -1, "ridge_hits": 0, "first_hit": Vector3.INF, "longest_stop": 0, "stopped": 0})
	for frame in MAX_TRAVEL_FRAMES:
		await physics_frame
		var done := true
		for i in actors.size():
			var actor := actors[i] as CharacterBody3D
			var stat := stats[i]
			if stat.arrival >= 0:
				continue
			var position_now := actor.global_position
			for j in actor.get_slide_collision_count():
				if actor.get_slide_collision(j).get_collider() == ridge:
					stat.ridge_hits += 1
					if stat.first_hit == Vector3.INF:
						stat.first_hit = position_now
			if frame % 60 == 0:
				stat.stopped = stat.stopped + 1 if position_now.distance_to(stat.sample) < 0.10 else 0
				stat.longest_stop = maxi(stat.longest_stop, stat.stopped)
				stat.sample = position_now
			var on_end_line := position_now.z <= destination.z + 1.6 if northbound else position_now.z >= destination.z - 1.6
			if on_end_line:
				stat.arrival = frame
			else:
				done = false
		if done:
			break
	for i in actors.size():
		var stat := stats[i]
		print("TRAVEL ", label, "[", i, "] start=", stat.start, " end=", actors[i].global_position,
			" arrival_frame=", stat.arrival, " ridge_slide_hits=", stat.ridge_hits,
			" first_hit=", stat.first_hit, " stop_seconds=", stat.longest_stop)
		failures += int(stat.arrival < 0 or stat.ridge_hits > 0 or stat.longest_stop >= 5)


func _audit_saves(ridge: StaticBody3D, service: Node) -> bool:
	var save_dir := ProjectSettings.globalize_path("user://saves")
	if not OS.get_cmdline_user_args().is_empty():
		save_dir = OS.get_cmdline_user_args()[0]
	var filenames := DirAccess.get_files_at(save_dir)
	var ridge_layer := ridge.collision_layer
	ridge.collision_layer = RIDGE_AUDIT_MASK
	await physics_frame
	await physics_frame
	var space := ridge.get_world_3d().direct_space_state
	var fill: Node3D = service._fill()
	var town_kinds: Dictionary = fill.get_script().KINDS
	var empty_cores: Array[Rect2] = []
	var audited_slots := 0
	for filename in filenames:
		if not filename.ends_with(".json"):
			continue
		var path := save_dir.path_join(filename)
		var data = JSON.to_native(JSON.parse_string(FileAccess.get_file_as_string(path)))
		if not data is Dictionary or not data.get("world") is Dictionary:
			print("SAVE_INVALID ", filename)
			failures += 1
			continue
		var examined := 0
		var unknown := 0
		var overlaps: Array[String] = []
		var baseline: Array = service._baseline
		for entry: Dictionary in data.world.get("baseline", []):
			if entry.get("removed", false):
				continue
			var kind := String(entry.get("kind", ""))
			var index := int(entry.get("i", -1))
			var reference: Node3D
			if index >= 0 and index < baseline.size() and service._kind_of(baseline[index]) == kind:
				reference = baseline[index]
			else:
				for candidate: Node3D in baseline:
					if service._kind_of(candidate) == kind:
						reference = candidate
						break
			var reconstructed := false
			if reference == null and town_kinds.has(kind):
				var before := fill.get_child_count()
				if fill._place(kind, entry.xf.origin, entry.xf.basis.get_euler().y, empty_cores, true, false, true):
					for child_index in range(before, fill.get_child_count()):
						var candidate := fill.get_child(child_index) as Node3D
						if candidate != null and candidate.get_meta("town_kind", "") == kind:
							reference = candidate
							reconstructed = true
							break
			if reference == null:
				print("SAVE_UNKNOWN ", filename, " baseline[", index, "] ", kind, " at ", entry.xf.origin)
				unknown += 1
				continue
			examined += 1
			if _overlap(space, reference, entry.xf):
				overlaps.append("baseline[%d] %s at %s" % [index, kind, entry.xf.origin])
			if reconstructed:
				reference.queue_free()
		for entry: Dictionary in data.world.get("built", []):
			var built := service._rebuild(entry) as Node3D
			if built == null:
				print("SAVE_UNKNOWN ", filename, " built ", entry.get("type"), " at ", entry.xf.origin)
				unknown += 1
				continue
			examined += 1
			if _overlap(space, built, entry.xf):
				overlaps.append("built %s at %s" % [entry.get("type"), entry.xf.origin])
			built.queue_free()
		audited_slots += 1
		failures += unknown
		print("SAVE ", filename, " examined=", examined, " unknown=", unknown, " overlaps=", overlaps)
	ridge.collision_layer = ridge_layer
	print("SAVE_TOTAL audited_slots=", audited_slots)
	return audited_slots > 0


func _overlap(space: PhysicsDirectSpaceState3D, building: Node3D, saved_transform: Transform3D) -> bool:
	var adjusted := saved_transform * building.global_transform.affine_inverse()
	for shape: CollisionShape3D in building.find_children("*", "CollisionShape3D", true, false):
		if shape.disabled or shape.shape == null or not shape.get_parent() is StaticBody3D:
			continue
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = shape.shape
		query.transform = adjusted * shape.global_transform
		if query.shape is ConcavePolygonShape3D:
			var envelope: AABB = (query.transform * query.shape.get_debug_mesh().get_aabb())
			var box := BoxShape3D.new()
			box.size = envelope.size.max(Vector3.ONE * 0.01)
			query.shape = box
			query.transform = Transform3D(Basis.IDENTITY, envelope.get_center())
		query.collision_mask = RIDGE_AUDIT_MASK
		if not space.intersect_shape(query, 1).is_empty():
			return true
	return false





