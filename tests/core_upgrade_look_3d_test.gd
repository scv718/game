extends SceneTree

## 성·여관·식료품점·장비점 업그레이드 외형(2026-12-11, 주점과 같은 방법 1).
## - 새 게임 Lv1 = 좁은 단층 모델 + 예약 땅(건설 검사에만 걸림, 처음부터 비어 있음).
## - Lv2 = 지금 모델, Lv3 = 별채·망루 모델 + 여러 칸 몸체(충돌·적이 노리는 범위), 길찾기 다시 굽기 후 몸체를 돌아간다.
## - 여관은 InnCapacity 레벨을 따른다.
## - 전부 Lv3 저장 → 새 월드 불러오기 → Lv3 모델·몸체. 기존 저장(auto/manual)도 불러와 예약 땅 겹침을 보고한다.

const SLOT := "test_core_upgrade_look"
const ART := "res://assets/production/hearth_village/"
const TYPES := ["keep", "inn", "grocery", "equipment"]
const LV3_BODIES := {"keep": 5, "inn": 3, "grocery": 3, "equipment": 3}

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


func _art(b: Node3D) -> String:
	var art := b.get_node_or_null("Visual/LowpolyBuilding")
	return art.scene_file_path if art != null else ""


func _bodies(b: Node3D) -> int:
	return 1 + b.get_children().filter(func(n): return n is CollisionShape3D and String(n.name).begins_with("LevelBody")).size()


func _hits(b: Node3D, rel: Vector2, mask: int) -> Array:
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.5, 4, 1.5)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.transform = Transform3D(Basis.IDENTITY, b.global_transform * Vector3(rel.x, 2, rel.y))
	q.collision_mask = mask
	return b.get_world_3d().direct_space_state.intersect_shape(q, 8).map(func(h): return h.collider)


## 예약 땅 안이지만 지금 몸체 밖인 빈 칸(건설 막힘·걷기 가능 확인용).
func _empty_lot_spot(b: Node3D) -> Vector2:
	var lot: Rect2 = b.RESERVED_LOT[b.get_core_type()]
	var bodies: Array = b.LEVEL_BODY[b.get_core_type()][1]
	for fx in [0.9, 0.1, 0.5]:
		for fz in [0.1, 0.9, 0.5]:
			var p := lot.position + lot.size * Vector2(fx, fz)
			if bodies.all(func(r): return not r.grow(1.5).has_point(p)):
				return p
	return lot.get_center()


func _upgrade(b: Node3D, res: Node) -> bool:
	for id in ["wood", "stone", "gold"]:
		res.add(id, 300)
	return CoreUpgrades.upgrade(b)


func _wait_bake(nav: Node) -> bool:
	var done := [false]
	var cb := func(): done[0] = true
	nav.navigation_baked.connect(cb)
	for i in 20 * 60:
		await physics_frame
		if done[0]:
			break
	nav.navigation_baked.disconnect(cb)
	# 굽기 결과가 길찾기 지도에 실리는 데(비동기 맵 갱신) 수십 프레임 걸린다. 지도 갱신 번호가 바뀔 때까지.
	var map: RID = (current_scene as Node).get_viewport().world_3d.navigation_map
	var iter := NavigationServer3D.map_get_iteration_id(map)
	for i in 10 * 60:
		await physics_frame
		if NavigationServer3D.map_get_iteration_id(map) != iter:
			break
	for i in 5:
		await physics_frame
	return done[0]


## 몸체 앞(+Z)에서 뒤(-Z)로 가는 길: 끝이 목표에 닿고, 길 위 어느 점도 Lv3 몸체 안을 지나지 않는다.
func _path_ok(b: Node3D) -> String:
	var lot: Rect2 = b.RESERVED_LOT[b.get_core_type()]
	var from := b.global_transform * Vector3(lot.get_center().x, 0, lot.end.y + 3.0)
	var to := b.global_transform * Vector3(lot.get_center().x, 0, lot.position.y - 3.0)
	var map: RID = b.get_world_3d().navigation_map
	var path := NavigationServer3D.map_get_path(map, from, to, true)
	if path.is_empty():
		return "no path"
	if WorldCoords3D.distance_xz(path[path.size() - 1], to) > 1.5:
		return "path ends %.1f short" % WorldCoords3D.distance_xz(path[path.size() - 1], to)
	var inv := b.global_transform.affine_inverse()
	for i in path.size() - 1:
		for t in 10:
			var p: Vector3 = inv * path[i].lerp(path[i + 1], t / 10.0)
			for r in b.LEVEL_BODY[b.get_core_type()][3]:
				if (r as Rect2).grow(-0.4).has_point(Vector2(p.x, p.z)):
					return "path crosses body %s at %s" % [r, Vector2(p.x, p.z)]
	return ""


func _run() -> void:
	root.get_node("GameTime").set_auto_advance(false)
	root.get_node("ThreatSystem").set_auto_grow(false)
	var res := root.get_node("VillageResources")
	var inn_cap := root.get_node("InnCapacity")
	inn_cap._level = 1
	var main_a: Node = await _boot()
	await physics_frame
	var nav: Node = get_first_node_in_group(NavigationPolicy3D.SERVICE_GROUP)

	# ── 새 게임 Lv1 ──
	for type in TYPES:
		var b := _core(main_a, type)
		_check(b != null, "%s exists" % type)
		_check(_art(b) == ART + "%s_lv1.glb" % type, "%s new game Lv1 model (%s)" % [type, _art(b)])
		_check(_bodies(b) == 1 and b.get_node("CollisionShape3D").shape.size.x < (BuildingDressing3D.BODY[type] as Rect2).size.x,
			"%s Lv1 body is narrower than Lv2" % type)
		_check(b.find_children("SolidCollision", "StaticBody3D", true, false).is_empty(), "%s Lv1 props have no solid collision" % type)
		var lot := b.get_node_or_null("ReservedLot") as StaticBody3D
		_check(lot != null and (lot.collision_layer & CollisionLayers3D.MASK_ACTOR_SOLID) == 0 and (lot.collision_layer & NavigationPolicy3D.BAKE_MASK) == 0,
			"%s reserved lot exists and does not block walking/nav bake" % type)
		_check(not b.lot_blocked(), "%s reserved lot is empty in a new game (Lv3 not blocked)" % type)
		var spot := _empty_lot_spot(b)
		_check(lot in _hits(b, spot, CollisionLayers3D.MASK_PLACEMENT_BLOCKERS), "%s building inside the empty lot %s is blocked" % [type, spot])
		_check(_hits(b, spot, CollisionLayers3D.MASK_ACTOR_SOLID & ~CollisionLayers3D.GROUND).is_empty(), "%s empty lot spot is walkable (no solid)" % type)
		var lot_r: Rect2 = b.RESERVED_LOT[type]
		_check(not (lot in _hits(b, Vector2(lot_r.end.x + 3, lot_r.get_center().y), CollisionLayers3D.MASK_PLACEMENT_BLOCKERS)), "%s outside the lot is not blocked by it" % type)

	# ── 예약 땅에 남의 건물(옛 저장) → Lv3만 막힘, 건물은 그대로 ──
	var g := _core(main_a, "grocery")
	_check(_upgrade(g, res), "grocery Lv2")
	var squatter := StaticBody3D.new()
	squatter.collision_layer = CollisionLayers3D.BUILDING
	var cs := CollisionShape3D.new()
	cs.shape = BoxShape3D.new()
	squatter.add_child(cs)
	main_a.add_child(squatter)
	var sq_pos := _empty_lot_spot(g)
	squatter.global_position = g.global_transform * Vector3(sq_pos.x, 1, sq_pos.y)
	await physics_frame
	await physics_frame
	_check(CoreUpgrades.block_reason(g) == "부지에 건물 있음", "grocery Lv3 blocked by a building in the lot (%s)" % CoreUpgrades.block_reason(g))
	squatter.free()
	await physics_frame

	# ── Lv2 → Lv3 ──
	for type in TYPES:
		var b := _core(main_a, type)
		if CoreUpgrades.level_of(b) < 2:
			_check(_upgrade(b, res), "%s Lv2" % type)
		await process_frame
		_check(_art(b) == b.LOWPOLY_ART[type], "%s Lv2 is the current model (%s)" % [type, _art(b)])
		_check(CoreUpgrades.block_reason(b) == "" or CoreUpgrades.block_reason(b).ends_with("부족"), "%s Lv3 allowed (%s)" % [type, CoreUpgrades.block_reason(b)])
		_check(_upgrade(b, res), "%s Lv3" % type)
		await process_frame
		_check(CoreUpgrades.level_of(b) == 3, "%s level 3" % type)
		_check(_art(b) == ART + "%s_lv3.glb" % type, "%s Lv3 model (%s)" % [type, _art(b)])
		_check(_bodies(b) == LV3_BODIES[type], "%s Lv3 collision boxes (%d)" % [type, _bodies(b)])
		_check(b.find_children("UpgradeBurst", "CPUParticles3D", true, false).size() > 0, "%s upgrade burst plays" % type)
		await physics_frame
		for r in b.LEVEL_BODY[type][3]:
			_check(b in _hits(b, (r as Rect2).get_center(), CollisionLayers3D.MASK_ACTOR_SOLID), "%s Lv3 body %s is solid" % [type, r])
		var bounds: AABB = b.get_defense_bounds()
		_check(bounds.size.x * bounds.size.z > (BuildingDressing3D.BODY[type] as Rect2).get_area() * 1.3,
			"%s Lv3 defense bounds grew (%.0f m²)" % [type, bounds.size.x * bounds.size.z])
	_check(await _wait_bake(nav), "navmesh rebaked after Lv3 upgrades")
	# 앞 굽기가 업그레이드 도중 시작됐을 수 있어, 발행이 멈춘 뒤 마지막 상태로 한 번 더 굽는다
	var issued: int = nav.nav_rebuild_count
	for i in 120:
		await physics_frame
	_check(nav.nav_rebuild_count == issued, "no more rebakes pending (%d)" % nav.nav_rebuild_count)
	nav.rebuild_navigation_debounced()
	_check(await _wait_bake(nav), "navmesh rebaked with every Lv3 body")
	for type in TYPES:
		var why := _path_ok(_core(main_a, type))
		_check(why == "", "%s path goes around the Lv3 body (%s)" % [type, why])

	var service: Node = get_first_node_in_group("save_game_3d")
	_check(service.save_slot(SLOT), "save with all Lv3")
	main_a.queue_free()
	await process_frame

	# ── 불러오기 ──
	inn_cap._level = 1
	var main_b: Node = await _boot()
	_check(_art(_core(main_b, "keep")) == ART + "keep_lv1.glb", "fresh world starts at Lv1")
	service = get_first_node_in_group("save_game_3d")
	_check(service.load_slot_now(SLOT), "slot loads into a fresh world")
	await process_frame
	for type in TYPES:
		var b := _core(main_b, type)
		_check(CoreUpgrades.level_of(b) == 3, "%s level 3 restored" % type)
		_check(_art(b) == ART + "%s_lv3.glb" % type, "%s Lv3 model after load (%s)" % [type, _art(b)])
		_check(_bodies(b) == LV3_BODIES[type], "%s Lv3 bodies after load" % type)
	main_b.queue_free()
	await process_frame

	# ── 기존 저장(이번 변경 전): 불러오기 되고, 예약 땅 겹침은 막기만 한다 ──
	for old in ["auto", "manual"]:
		if not FileAccess.file_exists("user://saves/%s.json" % old):
			continue
		inn_cap._level = 1
		var main_c: Node = await _boot()
		service = get_first_node_in_group("save_game_3d")
		_check(service.load_slot_now(old), "old save '%s' loads" % old)
		for i in 3:
			await physics_frame
		for type in TYPES:
			var b := _core(main_c, type)
			var lv: int = CoreUpgrades.level_of(b)
			var want: String = b.LOWPOLY_ART[type] if lv == 2 else ART + "%s_lv%d.glb" % [type, lv]
			_check(_art(b) == want, "old '%s' %s Lv%d shows its level model" % [old, type, lv])
			print("INFO old '%s' %s Lv%d lot_blocked=%s block_reason=%s" % [old, type, lv, b.lot_blocked(), CoreUpgrades.block_reason(b)])
		main_c.queue_free()
		await process_frame

	inn_cap._level = 1
	print("core_upgrade_look_3d_test: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)
