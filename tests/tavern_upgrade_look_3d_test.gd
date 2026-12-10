extends SceneTree

## 주점 업그레이드 외형(2026-12-10, 방법 1: Lv3 크기 땅을 처음부터 예약하고 단계마다 덩치가 커진다).
## - 새 게임 Lv1 = 판잣집 모델, 몸체 상자는 판잣집 크기, 예약 땅은 건설 검사에만 걸린다(걷기 X).
## - Lv1→2→3 업그레이드 때 모델·몸체 상자(Lv3는 여러 칸)·적이 노리는 범위가 바뀐다.
## - 예약 땅 안에 다른 건물이 있으면 Lv3 업그레이드만 "부지에 건물 있음"으로 막는다(건물은 그대로).
## - 레벨 3 저장 → 새 월드에 불러오기 → Lv3 모델·몸체로 나온다.

const SLOT := "test_tavern_upgrade_look"
const ART_DIR := "res://assets/production/lowpoly_hero/"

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


func _tavern(main: Node) -> Node3D:
	for b in get_nodes_in_group("core_buildings_3d"):
		if is_instance_valid(b) and not b.is_queued_for_deletion() and main.is_ancestor_of(b) and b.get_core_type() == "tavern":
			return b
	return null


func _art(tavern: Node3D) -> String:
	var art := tavern.get_node_or_null("Visual/LowpolyBuilding")
	return art.scene_file_path if art != null else ""


func _body_size(tavern: Node3D) -> Vector2:
	var s: Vector3 = (tavern.get_node("CollisionShape3D").shape as BoxShape3D).size
	return Vector2(s.x, s.z)


func _extra_bodies(tavern: Node3D) -> int:
	return tavern.get_children().filter(func(n): return n is CollisionShape3D and String(n.name).begins_with("LevelBody")).size()


func _solid_colliders(tavern: Node3D) -> int:
	return tavern.find_children("SolidCollision", "StaticBody3D", true, false).size()


## 주점 기준 (x, z)에 작은 상자를 놓아 건설 검사 mask에 걸리는 것들의 이름.
func _placement_hits(tavern: Node3D, rel: Vector2) -> Array:
	var shape := BoxShape3D.new()
	shape.size = Vector3(2, 4, 2)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.transform = Transform3D(Basis.IDENTITY, tavern.global_position + Vector3(rel.x, 2, rel.y))
	q.collision_mask = CollisionLayers3D.MASK_PLACEMENT_BLOCKERS
	return tavern.get_world_3d().direct_space_state.intersect_shape(q, 8).map(func(h): return String(h.collider.name))


func _upgrade(tavern: Node3D, res: Node) -> bool:
	res.add("wood", 200)
	res.add("gold", 200)
	return CoreUpgrades.upgrade(tavern)


func _run() -> void:
	root.get_node("GameTime").set_auto_advance(false)
	var res := root.get_node("VillageResources")
	var main_a: Node = await _boot()
	var tavern := _tavern(main_a)
	_check(tavern != null, "tavern exists")
	await physics_frame

	# ── 새 게임 Lv1: 판잣집 + 예약 땅 ──
	_check(_art(tavern) == ART_DIR + "hearth_tavern_lv1.glb", "new game Lv1 shows the shack (%s)" % _art(tavern))
	_check(_body_size(tavern).is_equal_approx(Vector2(10.6, 7.6)), "Lv1 collision box is the shack (%s)" % _body_size(tavern))
	_check(_solid_colliders(tavern) == 0, "Lv1 yard props have no solid collision (walkable yard)")
	var lot := tavern.get_node_or_null("ReservedLot") as StaticBody3D
	_check(lot != null and lot.collision_layer == CollisionLayers3D.RESERVED_LOT, "reserved lot exists on its own layer")
	_check(lot != null and (lot.collision_layer & CollisionLayers3D.MASK_ACTOR_SOLID) == 0 and (lot.collision_layer & NavigationPolicy3D.BAKE_MASK) == 0,
		"reserved lot does not block walking or navigation bake")
	_check("ReservedLot" in _placement_hits(tavern, Vector2(-18, -12)), "building inside the lot (empty yard) is blocked")
	_check(not ("ReservedLot" in _placement_hits(tavern, Vector2(-30, -12))), "outside the lot is not blocked by it")
	var lv1_bounds: AABB = tavern.get_defense_bounds()
	_check(lv1_bounds.size.x < 12.0, "enemies target the shack, not the whole yard (%.1f)" % lv1_bounds.size.x)

	# ── Lv2: 지금 주점 ──
	_check(_upgrade(tavern, res), "upgrade to Lv2")
	await process_frame
	_check(_art(tavern) == ART_DIR + "hearth_tavern.glb", "Lv2 shows the current tavern (%s)" % _art(tavern))
	_check(_body_size(tavern).is_equal_approx(Vector2(19.5, 8.4)) and _extra_bodies(tavern) == 0, "Lv2 collision is the old tavern body")
	_check(tavern.find_children("UpgradeBurst", "CPUParticles3D", true, false).size() > 0, "upgrade dust/sparkle plays")
	_check(tavern.get_node("Visual").get_children().filter(func(n): return n.name == "LowpolyBuilding").size() == 1, "only one model after Lv2")

	# ── 예약 땅에 남의 건물이 있으면 Lv3만 막힌다(옛 저장 호환) ──
	var squatter := StaticBody3D.new()
	squatter.name = "OldSaveHouse"
	squatter.collision_layer = CollisionLayers3D.BUILDING
	var cs := CollisionShape3D.new()
	cs.shape = BoxShape3D.new()
	(cs.shape as BoxShape3D).size = Vector3(4, 3, 4)
	squatter.add_child(cs)
	main_a.add_child(squatter)
	squatter.global_position = tavern.global_position + Vector3(-18, 1.5, -12)
	res.add("wood", 200)
	res.add("gold", 200)
	await physics_frame
	await physics_frame
	_check(CoreUpgrades.block_reason(tavern) == "부지에 건물 있음", "Lv3 blocked while a building sits in the lot (%s)" % CoreUpgrades.block_reason(tavern))
	_check(is_instance_valid(squatter) and squatter.is_inside_tree(), "the building in the lot is not removed")
	squatter.free()
	await physics_frame
	_check(CoreUpgrades.block_reason(tavern) == "", "lot clear → Lv3 allowed (%s)" % CoreUpgrades.block_reason(tavern))

	# ── Lv3: L자 여관 + 망루 ──
	_check(_upgrade(tavern, res), "upgrade to Lv3")
	await process_frame
	_check(_art(tavern) == ART_DIR + "hearth_tavern_lv3.glb", "Lv3 model shown (%s)" % _art(tavern))
	_check(_extra_bodies(tavern) == 4, "Lv3 adds wing/link/tower/brewhouse collision boxes (%d)" % _extra_bodies(tavern))
	var lv3_bounds: AABB = tavern.get_defense_bounds()
	_check(lv3_bounds.position.x - tavern.global_position.x < -23.0, "Lv3 defense bounds include the left wing")
	var service: Node = get_first_node_in_group("save_game_3d")
	_check(service.save_slot(SLOT), "save at tavern Lv3")
	main_a.queue_free()
	await process_frame

	# ── 불러오기 ──
	var main_b: Node = await _boot()
	_check(_art(_tavern(main_b)) == ART_DIR + "hearth_tavern_lv1.glb", "fresh world starts at the Lv1 shack")
	service = get_first_node_in_group("save_game_3d")
	_check(service.load_slot_now(SLOT), "slot loads into a fresh world")
	await process_frame
	tavern = _tavern(main_b)
	_check(int(tavern.get_meta("upgrade_level", 1)) == 3, "level 3 restored")
	_check(_art(tavern) == ART_DIR + "hearth_tavern_lv3.glb", "Lv3 model after load (%s)" % _art(tavern))
	_check(_extra_bodies(tavern) == 4 and _body_size(tavern).is_equal_approx(Vector2(19.5, 8.4)), "Lv3 collision boxes after load")
	_check(CoreUpgrades.next_cost(tavern).is_empty(), "max level after load")

	print("tavern_upgrade_look_3d_test: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)
