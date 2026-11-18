extends SceneTree

## 룬 캡처(2026-11-18): 룬 공방 건물·창, 용병 창 룬 칸, 밤 전투 오오라(불·바람 / 수증기 / 모래폭풍 / 부대원 옅은 고리 / 룬 망령).

const OUT := "D:/game-art/ui_review_20261118"


func _initialize() -> void:
	call_deferred("_run")


func _shot(name: String, frames := 20) -> void:
	for i in frames:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/rune_%s.png" % [OUT, name])


func _merc(id: String, name: String, cls: int, grade: String, look: String, runes: String) -> MercenaryData:
	var m := MercenaryData.new(id, name, cls)
	m.set_meta("grade", grade)
	m.max_hp = 400
	m.attack_damage = 30
	if runes != "":
		m.set_meta("runes", runes)
	if look != "":
		MercSprite3D.assign_look(id, look)
	return m


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	root.size = Vector2i(1280, 720)
	DisplayServer.window_set_size(root.size)
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 40:
		await process_frame
	var res := root.get_node("VillageResources")
	for id in ["gold", "stone", "wood"]:
		res.add(id, 1000)
	res.add("arcane_dust", 10)
	for id in ["fire", "water", "wind", "earth"]:
		res.add(Runes3D.res_key(id), 2)
	res.add("rune_known_steam", 1)
	var camera := main.get_node("CameraController3D")
	var hud := get_first_node_in_group("command_hud_3d")
	var smith := Runes3D.find_smith(self)
	smith.set_meta(Runes3D.META_LEVEL, 2)
	camera.focus_area(smith.global_position, Vector2(34, 19))
	hud._building_selected(smith.find_child("Interact", true, false))
	await _shot("workshop_day")
	print("CTX pos=", hud.context_panel.position, " min=", hud.context_panel.get_combined_minimum_size(), " size=", hud.context_panel.size, " vp=", root.get_visible_rect().size)
	for c in hud.context.get_children():
		print("  ", c.name, " ", c.get_class(), " min=", c.get_combined_minimum_size(), " vis=", c.visible)
	hud.close_context()

	# 용병 창: 룬 칸
	var roster := root.get_node("MercenaryRoster")
	var hero := _merc("cap_rune_hero", "검사 카엘", MercenaryData.MercClass.SWORDSMAN, "legendary", "iron_vanguard", "fire,water")
	roster.add_mercenary(hero)
	for i in 3:
		await process_frame
	hud.selected_id = hero.id
	hud._refresh_context()
	await _shot("merc_window")
	hud.close_context()

	# 밤: 오오라
	time.advance(time.get_phase_duration() + 0.1)
	for i in 10:
		await process_frame
	var world := get_first_node_in_group("world3d")
	var scene: PackedScene = load("res://scenes/mercenary_3d.tscn")
	var center: Vector3 = smith.global_position + Vector3(16, 0, 6)
	var setups := [
		["cap_r1", "불·바람", MercenaryData.MercClass.SWORDSMAN, "fire,wind", Vector3(-8, 0, -5), "crimson_berserker"],
		["cap_r2", "수증기", MercenaryData.MercClass.MAGE, "steam", Vector3(-1, 0, -5), "greatstaff_mage"],
		["cap_r3", "모래폭풍", MercenaryData.MercClass.ARCHER, "wind,earth", Vector3(6, 0, -5), "beastkin_archer"],
	]
	for s in setups:
		var a: MercenaryActor3D = scene.instantiate()
		a.merc_data = _merc(s[0], s[1], s[2], "epic", s[5], s[3])
		world.add_child(a)
		a.global_position = center + s[4]
		a.set_physics_process(false)
	for k in 3:
		var soldier: MercenaryActor3D = scene.instantiate()
		soldier.merc_data = _merc("cap_sol%d" % k, "창병", MercenaryData.MercClass.SWORDSMAN, "common", SquadRoster3D.soldier_look(false), "")
		soldier.model_look = SquadRoster3D.soldier_look(false)
		soldier.add_to_group("squad_actors_3d")
		world.add_child(soldier)
		soldier.global_position = center + Vector3(-8 + k * 4.0, 0, 5.0)
		soldier.set_physics_process(false)
		soldier.apply_squad_runes(["fire"])
	var ghost: GhostActor3D = load("res://scenes/ghost_3d.tscn").instantiate()
	ghost.setup_ghost("cap_ghost", "망령 카엘", "west", "", "cap_ghost_src")
	ghost.merc_look = MercSprite3D.look_for("cap_rune_hero")
	ghost.apply_runes("fire,earth")
	world.add_child(ghost)
	ghost.global_position = center + Vector3(9, 0, 5.0)
	ghost.set_physics_process(false)
	print("SMOKE ", ghost.get_node("RuneAura").get_children().map(func(k): return [k.name, k.get_class(), k.get("emitting")]))
	print("GHOST ids=", ghost.rune_ids, " fx=", ghost.rune_fx, " kids=", ghost.get_children().map(func(k): return k.name))
	camera.focus_area(center + Vector3(1, 0, 0), Vector2(20, 11))
	await create_timer(2.2).timeout
	await _shot("auras_night", 4)
	for n in get_nodes_in_group("mercenaries_3d") + [ghost]:
		var au = n.get_node_or_null("RuneAura")
		print("AURA ", n.name, " ", au != null, " ", (au._rings.size() if au else -1), " ", (au.global_position if au else Vector3.ZERO), " vis=", (au.is_visible_in_tree() if au else false))
	print("CAPTURE_DONE")
	quit(0)
