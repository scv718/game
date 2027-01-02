extends SceneTree

## 성·여관·식료품점·장비점 업그레이드 (2027-01-02 새 도시: 겉모습은 레벨과 상관없이 하나, 효과와 저장은 그대로).
## - 새 게임 Lv1 → 2 → 3: 레벨·비용·먼지 효과가 나고, 모델과 충돌 상자는 그대로다.
## - Lv3 저장 → 새 월드 불러오기 → Lv3, 더 올릴 수 없음.

const SLOT := "test_core_upgrade_look"
const TYPES := ["keep", "inn", "grocery", "equipment"]
const COSTS := {"tavern": ["wood", "gold"], "grocery": ["wood", "gold"], "equipment": ["wood", "stone"], "keep": ["wood", "stone"], "inn": ["wood"]}

var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
	print(("PASS: " if ok else "FAIL: ") + label)


func _boot() -> Node:
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 30:
		await process_frame
	var service: Node = get_first_node_in_group("save_game_3d")
	while service == null or not service.is_ready():
		await process_frame
		service = get_first_node_in_group("save_game_3d")
	return main


func _core(main: Node, type: String) -> Node3D:
	for b in get_nodes_in_group("core_buildings_3d"):
		if is_instance_valid(b) and not b.is_queued_for_deletion() and main.is_ancestor_of(b) and b.get_core_type() == type:
			return b
	return null


func _meshes(b: Node3D) -> Array:
	return b.get_node("Visual").find_children("*", "MeshInstance3D", true, false).map(func(m): return m.mesh).filter(func(m): return m != null)


func _boxes(b: Node3D) -> Array:
	return b.get_children().filter(func(n): return n is CollisionShape3D).map(func(n): return [n.position, n.shape.size])


func _run() -> void:
	root.get_node("GameTime").set_auto_advance(false)
	root.get_node("ThreatSystem").set_auto_grow(false)
	var res := root.get_node("VillageResources")
	var inn_cap := root.get_node("InnCapacity")
	inn_cap._level = 1
	# CoreUpgrades를 바로 쓰면 자동 로드 이름보다 먼저 컴파일된다.
	var upgrades: GDScript = load("res://scripts/core_upgrades.gd")
	var main_a: Node = await _boot()
	await physics_frame
	for type in TYPES:
		var b := _core(main_a, type)
		var look := _meshes(b)
		var boxes := _boxes(b)
		_check(not look.is_empty() and not boxes.is_empty(), "%s has its town model and %d collision boxes" % [type, boxes.size()])
		_check(upgrades.level_of(b) == 1, "%s starts at Lv1" % type)
		for level in [2, 3]:
			for id in COSTS[type]:
				res.add(id, 300)
			var before: int = res.get_amount(COSTS[type][0])
			var cost: int = upgrades.next_cost(b)[COSTS[type][0]]
			_check(upgrades.upgrade(b), "%s Lv%d" % [type, level])
			_check(upgrades.level_of(b) == level and res.get_amount(COSTS[type][0]) == before - cost, "%s level %d, cost paid" % [type, level])
			_check(b.find_children("UpgradeBurst", "CPUParticles3D", true, false).size() > 0, "%s upgrade burst plays" % type)
			_check(_meshes(b).filter(func(m): return not m is QuadMesh) == look.filter(func(m): return not m is QuadMesh) and _boxes(b) == boxes, "%s Lv%d keeps the model and boxes" % [type, level])
		_check(upgrades.next_cost(b).is_empty(), "%s max level" % type)
	if "keep" in TYPES:
		_check(_core(main_a, "keep").max_hp == 800, "keep gains 200 HP per level")
	var service: Node = get_first_node_in_group("save_game_3d")
	_check(service.save_slot(SLOT), "save with all Lv3")
	main_a.queue_free()
	await process_frame

	inn_cap._level = 1
	var main_b: Node = await _boot()
	_check(upgrades.level_of(_core(main_b, TYPES[0])) == 1, "fresh world starts at Lv1")
	service = get_first_node_in_group("save_game_3d")
	_check(service.load_slot_now(SLOT), "slot loads into a fresh world")
	await process_frame
	for type in TYPES:
		_check(upgrades.level_of(_core(main_b, type)) == 3, "%s level 3 restored" % type)
		_check(upgrades.next_cost(_core(main_b, type)).is_empty(), "%s max level after load" % type)

	inn_cap._level = 1
	print("core_upgrade_look_3d_test: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)
