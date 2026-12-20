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
	var npcs = get_first_node_in_group("town_npcs_3d")
	_check(npcs != null, "town NPCs are part of the main scene")
	var kinds := {}
	for b in get_nodes_in_group("service_buildings_3d"):
		kinds[String(b.get_meta("service_type", ""))] = b
	_check(not kinds.is_empty(), "service buildings are present")
	_check(get_nodes_in_group("shopkeepers_3d").is_empty() and main.find_children("Shopkeeper_*", "", true, false).is_empty(), "no stationary NPCs outside service buildings")
	var interiors = load("res://scripts/shop_interior_ui.gd")
	for kind in interiors.SHOPS:
		_check(ResourceLoader.exists(interiors.KEEPER_DIR + str(interiors.SHOPS[kind][2]) + ".png"), "%s has front-facing clerk art" % kind)
	_check(npcs.guards.size() == FortressLayout3D.TOWN_GATES.size() * 2, "two spear guards per town gate (%d)" % npcs.guards.size())
	var gate_ok: bool = npcs.guards.all(func(g):
		return FortressLayout3D.TOWN_GATES.any(func(t): return Vector2(g.global_position.x, g.global_position.z).distance_to(t) < 16.0))
	_check(gate_ok, "guards stand at the gates")
	_check(npcs.guards.all(func(g):
		var model := g.find_child("MilitiaDisplay", true, false) as MilitiaDisplay3D
		return model != null and not model.archer and model.shield != null and model.player.current_animation == "idle" and g.find_children("*", "AnimatedSprite3D", true, false).is_empty()), "each gate guard carries a spear and shield with no duplicate sprite")
	# 카메라 쪽 간판: 정면이 동·서인 시설(대장간·건축 길드·룬 공방·창고·시장)마다 하나, 건물 부지 밖 정면 쪽
	_check(npcs.signs.size() == npcs.SIGNS.size(), "one camera-facing sign per sideways shop (%d)" % npcs.signs.size())
	var sign_ok: bool = npcs.signs.all(func(n):
		var b: Node3D = kinds.get(String(n.get_meta("service_type")))
		if b == null:
			return false
		var foot: Vector2 = b.get_meta("footprint")
		var rect := Rect2(Vector2(b.global_position.x, b.global_position.z) - foot / 2.0, foot)
		var p := Vector2(n.global_position.x, n.global_position.z)
		return not rect.has_point(p) and rect.grow(3.0).has_point(p))
	_check(sign_ok, "signs stand just outside their shop")
	_check(npcs.sign_spot("svc_alchemy").is_empty(), "camera-facing shops get no extra sign")
	var yard := get_first_node_in_group("training_drill_3d") as TrainingDrill3D
	_check(yard != null and yard.drillers.size() == yard.SPEAR_SPOTS.size() + yard.BOW_SPOTS.size(), "all training positions have a soldier")
	if yard != null:
		_check(yard.drillers.all(func(row): return row.model != null and row.model.archer == row.archer and row.sprite == null), "one matching 3D figure per training position")
		_check(yard.drillers.all(func(row): return row.node.find_children("*", "CollisionObject3D", true, false).is_empty()), "training figures have no combat colliders")
	var all: Array = npcs.guards
	_check(all.all(func(n): return n.visible), "guards are out by day")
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


