extends SceneTree

## 가게 NPC·낮 성문 경비(TownNpcs3D, 2026-11-19).
## 가게 그림이 있는 시설마다 정면 앞(건물 부지 밖)에 NPC 하나, 마을 성문마다 창병 둘. 낮에만 보이고 충돌체가 없다.

var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
	print(("PASS: " if value else "FAIL: ") + message)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _frames(60)
	var npcs: TownNpcs3D = get_first_node_in_group("town_npcs_3d")
	_check(npcs != null, "town NPCs are part of the main scene")
	var with_art := 0
	var kinds := {}
	for b in get_nodes_in_group("service_buildings_3d"):
		var kind := String(b.get_meta("service_type", ""))
		if ResourceLoader.exists(TownNpcs3D.shop_path(kind)) and not kinds.has(kind):
			kinds[kind] = b
	with_art = kinds.size()
	_check(with_art >= 10, "shop art exists for most services (%d)" % with_art)
	_check(npcs.shopkeepers.size() == with_art, "one shopkeeper per service with art (%d/%d)" % [npcs.shopkeepers.size(), with_art])
	var outside := 0
	var near := 0
	for n in npcs.shopkeepers:
		var b: Node3D = kinds.get(String(n.get_meta("service_type")))
		var foot: Vector2 = b.get_meta("footprint")
		var rect := Rect2(Vector2(b.global_position.x, b.global_position.z) - foot / 2.0, foot)
		var p := Vector2(n.global_position.x, n.global_position.z)
		if not rect.has_point(p):
			outside += 1
		if p.distance_to(Vector2(b.global_position.x, b.global_position.z)) < maxf(foot.x, foot.y):
			near += 1
	_check(outside == npcs.shopkeepers.size(), "shopkeepers stand outside the building (%d)" % outside)
	_check(near == npcs.shopkeepers.size(), "shopkeepers stand right by their shop (%d)" % near)
	_check(npcs.shopkeepers.all(func(n): return n.find_children("*", "Sprite3D", true, false).size() == 1), "every shopkeeper has one still sprite")
	_check(npcs.guards.size() == FortressLayout3D.TOWN_GATES.size() * 2, "two spear guards per town gate (%d)" % npcs.guards.size())
	var gate_ok := npcs.guards.all(func(g):
		return FortressLayout3D.TOWN_GATES.any(func(t): return Vector2(g.global_position.x, g.global_position.z).distance_to(t) < 16.0))
	_check(gate_ok, "guards stand at the gates")
	_check(npcs.guards.all(func(g): return g.find_children("*", "AnimatedSprite3D", true, false).size() == 1), "guards wear the spearman sprite")
	# 카메라 쪽 간판: 정면이 동·서인 시설(대장간·건축 길드·룬 공방·창고·시장)마다 하나, 건물 부지 밖 정면 쪽
	_check(npcs.signs.size() == TownNpcs3D.SIGNS.size(), "one camera-facing sign per sideways shop (%d)" % npcs.signs.size())
	var sign_ok := npcs.signs.all(func(n):
		var b: Node3D = kinds.get(String(n.get_meta("service_type")))
		if b == null:
			return false
		var foot: Vector2 = b.get_meta("footprint")
		var rect := Rect2(Vector2(b.global_position.x, b.global_position.z) - foot / 2.0, foot)
		var p := Vector2(n.global_position.x, n.global_position.z)
		return not rect.has_point(p) and rect.grow(3.0).has_point(p))
	_check(sign_ok, "signs stand just outside their shop")
	_check(TownNpcs3D.sign_spot("svc_alchemy").is_empty(), "camera-facing shops get no extra sign")
	var all: Array = npcs.shopkeepers + npcs.guards
	_check(all.all(func(n): return n.visible), "shopkeepers and guards are out by day")
	_check(all.all(func(n): return n.find_children("*", "CollisionObject3D", true, false).is_empty()), "no collision on NPCs")
	time.advance(time.get_phase_duration() + 0.1)
	await _frames(3)
	_check(all.all(func(n): return not n.visible), "they go inside at night")
	time.advance(time.get_phase_duration() + 0.1)
	await _frames(3)
	_check(all.all(func(n): return n.visible), "they come back the next day")
	print("TOWN_NPCS checks=%d failures=%d" % [checks, failures])
	print("TOWN_NPCS_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(1 if failures > 0 else 0)
