extends SceneTree

var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
	print(("PASS: " if value else "FAIL: ") + message)

func _frames(count: int) -> void:
	for i in count:
		await process_frame

func _run() -> void:
	root.get_node("GameTime").set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _frames(30)
	var world := main.get_node("World3D")
	var portal: Node3D = world.get_node("WorldContent3D/DistantPortal")
	_check(world.find_children("DistantPortal", "Node3D", true, false).size() == 1, "single portal source; near-town duplicate removed")
	var spawner := main.get_node("FirstEncounterSpawner3D")
	var start: Vector3 = spawner.get_spawn_world_point("west", world)
	print("PORTAL_POSITION=%s SPAWN_POSITION=%s" % [portal.global_position, start])
	_check(start.x < -500, "west spawn moved into outer defensive approach")
	# 2026-11-13: 포탈을 맵 서쪽 끝의 거대한 문으로 옮겼다(출현 지점 서쪽 240).
	_check(absf(portal.global_position.x - start.x + 240) < .01 and absf(portal.global_position.z - start.z) < .01, "portal and actual spawn remain aligned")
	var map_script = load("res://scripts/minimap_3d.gd")
	# 2026-11-15: 포탈은 맵 경계 밖(서쪽 끝 너머)에 서 있다. 미니맵에는 적이 나오는 지점이 들어 있어야 한다.
	_check(map_script.VIEW.has_point(Vector2(start.x, start.z)), "minimap includes the actual enemy spawn")
	var gates := get_nodes_in_group("gates_3d")
	var gate: Node = gates[0]
	gate.set_closed()
	await process_frame
	_check(_gate_state(gate) == 100, "gate starts in intact Blender state")
	gate.take_damage(60)
	_check(gate.current_hp == 140 and _gate_state(gate) == 70, "gate actual HP drives 70 percent state")
	gate.take_damage(80)
	_check(gate.current_hp == 60 and _gate_state(gate) == 30, "gate actual HP drives 30 percent state")
	gate.take_damage(60)
	_check(gate.is_breached() and _gate_state(gate) == 0, "breached gate retains visible rubble")
	_check(gate.get_node_or_null("CollisionShape3D") == null, "breach keeps existing passable collision contract")
	var wall: Node = load("res://scenes/wall_3d.tscn").instantiate()
	world.add_child(wall)
	for damage in [0, 60, 80, 60]:
		wall.take_damage(damage)
		var expected: int = {200: 100, 140: 70, 60: 30, 0: 0}[wall.current_hp]
		_check(wall.get_node("DamagePresentation").damage_state == expected, "wall HP drives Blender state %d" % expected)
	_check(wall.get_node_or_null("CollisionShape3D") == null, "destroyed wall no longer blocks physics or nav bake")
	# 2027-01-02: 핵심 건물 다섯은 새 도시 모델 한 벌이다. 체력이 줄어도 모델은 그대로 보인다.
	for building in get_nodes_in_group("core_buildings_3d"):
		building.set_visual_integrity(0.3)
		_check(building.get_node("Visual").visible and building.get_node_or_null("DamagePresentation") == null, "%s keeps its town model when damaged" % building.name)
		building.set_visual_integrity(1.0)
	var buildings := []
	for role in ["lumberyard", "quarry", "farm"]:
		var building: Node = load("res://scenes/%s_3d.tscn" % role).instantiate()
		world.add_child(building)
		buildings.append(building)
	await _frames(3)
	for building in buildings:
		var presentation: Node = building.get_node_or_null("DamagePresentation")
		_check(presentation != null, "%s has damage presentation" % building.name)
		if presentation == null:
			continue
		for state in [100, 70, 30, 0]:
			building.set_visual_integrity(float(state) / 100)
			_check(presentation.damage_state == state, "%s visual integrity state %d" % [presentation.role, state])
			_check(building.get_node("Visual").visible == (state == 100), "original and damaged visuals never overlap")
		building.set_visual_integrity(1.0)
	var catalog: Array = main.get_node("BuildingPlacement3D").get_building_catalog()
	# 2026-11-04: 생산·방어 5종 + 마을 건설(민가·흙길·돌길·옮기기)과 둘레 성벽 구간(TownBuilder3D).
	# 2026-11-05: 감시탑 추가.
	# 2026-11-13: 광산은 짓지 않는다(채석장을 눌러 운영) → 10종.
	# 2026-11-17: 돌 성벽(건축 길드 Lv.3) 추가 → 11종.
	# 2026-11-23: 횃불대 → 12종. 2026-11-29: 성벽 위 바리스타 → 13종.
	_check(catalog.size() == 13, "thirteen functional build entries exposed (%d)" % catalog.size())
	_check(catalog.all(func(entry): return entry.complete), "every catalog entry has a working placement rule")
	_check(catalog.filter(func(entry): return entry.asset_name in ["lumberyard", "quarry", "farm", "wall", "gate"]).all(func(entry): return not entry.cost.is_empty()), "production and defense costs come from actual placement rules")
	_check(catalog.all(func(entry): return entry.asset_name not in ["Characters", "Castle_Roof_1"]), "test character and roof props absent")
	print("BUILDING_DAMAGE_ASSERTIONS=%d/%d" % [checks - failures, checks])
	print("BUILDING_DAMAGE_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)


## 마을 성문(v2, 2026-11-08)은 자기 모델 단계를 쓰고, 그 밖의 성문은 공용 파손 모델을 쓴다.
func _gate_state(gate: Node) -> int:
	if gate.has_method("get_house_state"):
		return gate.get_house_state()
	return gate.get_node("DamagePresentation").damage_state
