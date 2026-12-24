extends SceneTree

## 룬 화면 캡처(2026-12-23). dungeon = 던전 전투창에서 룬마다 한 장, "lightning+f"나 react = 반응, ui = 공방 제단·도감·점원·용병 창·지휘 화면.
## godot --path . --position 5000,5000 -s tools/capture_rune_screens.gd -- <출력 폴더> <dungeon|ui> [룬,룬...]
const Stage := preload("res://scripts/dungeon_battle_stage.gd")
var out := ""
var fired := false


func _initialize() -> void:
	call_deferred("_run")


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(name: String) -> void:
	await _frames(4)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(1280, 720)
	DisplayServer.window_set_size(root.size)
	root.get_node("GameTime").set_auto_advance(false)
	if args[1] == "dungeon":
		await _dungeon((Runes3D.Config.REACTIONS.keys() if args[2] == "react" else Array(args[2].split(","))) if args.size() > 2 else Runes3D.DEFS.keys())
	else:
		await _ui()
	print("CAPTURE_DONE")
	quit(0)


func _dungeon(ids: Array) -> void:
	var types: Dictionary = root.get_node("DungeonExpedition").ENEMY_TYPES
	var kinds := ["skeleton", "shield"] if ids[0] in ["ef", "aw"] else ["skeleton"]   # 방패지기는 대신 맞기 자리 확인용
	var looks := ["iron_vanguard", "crossbow_ranger"]
	for id in ids:
		var party := []
		for i in 2:
			MercSprite3D.assign_look("rs%d" % i, looks[i])
			party.append({"merc_id": "rs%d" % i, "name": ["카엘", "세오"][i], "hp": 3000, "max_hp": 3000, "dmg": 60, "interval": 1.0, "ranged": i == 1, "healer": false,
				"front": i == 0, "potions": [], "runes": [id.split("+")[-1]] if i == 0 else [],
				"skills": [{"id": "s", "name": "스킬", "element": id.split("+")[0], "power": 1.5, "cooldown": 9.0, "cd": 0.3, "targets": 3, "stun": 0.0, "slow": [], "burn": [], "kind": "area", "radius": 3.0}] if "+" in id and i == 0 else []})
		var foes := []
		for i in 4:
			var t: Dictionary = types[kinds[i % kinds.size()]].duplicate(true)
			t.merge({"hp": 4000, "dmg": 8, "kind": kinds[i % kinds.size()]}, true)
			foes.append(t)
		var battle := DungeonPanelBattle.new()
		battle.setup(party, foes, 7)
		var stage := Stage.new()
		root.add_child(stage)
		stage.set_anchors_preset(Control.PRESET_FULL_RECT)
		stage.setup(battle)
		stage.size = Vector2(1280, 420)
		await create_timer(0.6).timeout
		fired = false
		if id in ["spring", "wind+w"]:
			battle.party[1].hp = 1500
		battle.rune_fired.connect(func(key, _s, _t): fired = fired or not "+" in id or key == id)
		for step in 70:
			battle.step(0.1)
			await create_timer(0.1).timeout
			if fired or (id in ["e", "fw"] and step > 14) or (id == "ee" and step > 30):
				break
		await create_timer(0.12).timeout
		await _shot(id)
		stage.queue_free()
		await _frames(3)


func _ui() -> void:
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _frames(50)
	var res := root.get_node("VillageResources")
	var smith := Runes3D.find_smith(self)
	smith.set_meta(Runes3D.META_LEVEL, 3)
	for e in [["gold", 600], ["rune_f", 2], ["rune_w", 2], ["rune_a", 1], ["rune_e", 1], ["rune_fw", 1], ["rune_known_fw", 1], ["rune_known_ff", 1], ["rune_ff", 1], ["rune_ww", 1], ["rune_eruption", 1], ["rune_volt", 1], ["rune_storm", 1]]:
		res.add(e[0], e[1])
	var shop: Node = load("res://scripts/shop_interior_ui.gd").open_in(self, Runes3D.SMITH_TYPE)
	await create_timer(1.0).timeout
	for step in [["empty", []], ["known", ["f", "w"]], ["unknown", ["f", "e"]], ["left", ["f", "w", "a"]], ["opened", ["f", "w", "eruption"]], ["no_mix", ["f", "f", "w", "w"]], ["split", ["volt"]]]:
		shop._altar.assign(step[1])
		shop._altar_made = ""
		shop._show_rune_altar()
		await create_timer(0.7).timeout
		await _shot("altar_" + step[0])
		if step[0] == "opened":   # 한 번 누르면 확인을 묻는다
			for b in shop.find_children("*", "Button", true, false):
				if b.text.begins_with("합치기"):
					b.pressed.emit()
					break
			await create_timer(0.3).timeout
			await _shot("altar_opened_asked")
	for page in ["f", "="]:
		shop._codex_page = page
		shop._show_rune_codex()
		await _shot("codex_" + ("even" if page == "=" else page))
	shop._show_rune_counter()
	await _shot("counter")
	shop.close()
	await _frames(10)
	var hero := MercenaryData.new("rs_hero", "카엘", MercenaryData.MercClass.SWORDSMAN)
	hero.set_meta("grade", "epic")
	hero.set_meta("runes", "volt,f")
	root.get_node("MercenaryRoster").add_mercenary(hero)
	MercSprite3D.assign_look(hero.id, "iron_vanguard")
	var detail: Node = load("res://scripts/merc_detail_window_3d.gd").open_in(self, hero.id)
	await create_timer(0.6).timeout
	await _shot("merc")
	detail.queue_free()
	var hud := get_first_node_in_group("command_hud_3d")
	hud.select_structure(smith)
	await _shot("hud")
