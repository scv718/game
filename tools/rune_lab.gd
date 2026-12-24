extends SceneTree

## 룬 시험장(개발용, 2026-12-23). 이 스크립트로 실행할 때만 뜨고 보통 게임에는 나오지 않는다.
## 룬을 바로 끼우고 스킬 속성을 고르고 적을 불러 본다. 사용법: D:/game-art/rune-full-20261223/룬시험장.bat 을 두 번 누른다.
## 직접 실행: godot --path . -s tools/rune_lab.gd [-- --check=<그림 폴더>]   (--check는 단추를 스스로 눌러 보고 끝난다)
## 저장 파일을 건드리지 않게 .bat이 저장 폴더(APPDATA)를 따로 둔다.

const Config := preload("res://scripts/rune_config_3d.gd")
const HEROES := {
	"검사": ["iron_vanguard", MercenaryData.MercClass.SWORDSMAN], "번개": ["moon_selene", MercenaryData.MercClass.MAGE],
	"불": ["f1_tsundere", MercenaryData.MercClass.MAGE], "물": ["greatstaff_mage", MercenaryData.MercClass.MAGE],
	"얼음": ["temple_healer", MercenaryData.MercClass.MAGE], "바람": ["dusk_cartographer", MercenaryData.MercClass.MAGE],
	"대지": ["battle_medic", MercenaryData.MercClass.MAGE], "치료사": ["battle_medic", MercenaryData.MercClass.HEALER],
}
var world: Node
var center: Vector3
var hero: MercenaryActor3D
var friend: MercenaryActor3D
var who := "번개"
var runes: Array = []
var info: Label
var count := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var check := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--check="):
			check = arg.get_slice("=", 1)
	root.size = Vector2i(1600, 900)
	DisplayServer.window_set_size(root.size)
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 40:
		await process_frame
	time.advance(time.get_phase_duration() + 0.1)
	world = get_first_node_in_group("world3d")
	center = Runes3D.find_smith(self).global_position + Vector3(16, 0, 6)
	main.get_node("CameraController3D").focus_area(center, Vector2(26, 15))
	_panel()
	_hero()
	if check != "":
		await _check(check)


func _panel() -> void:
	var layer := CanvasLayer.new()
	layer.name = "RuneLab"
	layer.layer = 90
	root.add_child(layer)
	var box := PanelContainer.new()
	box.position = Vector2(12, 90)
	layer.add_child(box)
	var rows := VBoxContainer.new()
	rows.custom_minimum_size.x = 430
	box.add_child(rows)
	_row(rows, "룬 시험장: 용병", HEROES.keys(), 4, func(name):
		who = name
		_hero())
	var names := {}
	for id in Runes3D.DEFS:
		names[Runes3D.short_name(id)] = id
	_row(rows, "룬(누르면 끼우고 다시 누르면 뺀다, 셋까지. 먼저 누른 룬이 스킬에 붙는다)", names.keys(), 6, func(name):
		if runes.has(names[name]):
			runes.erase(names[name])
		elif runes.size() < 3:
			runes.append(names[name])
		_hero())
	_row(rows, "적", ["떼", "정예", "보스", "적 치우기"], 4, _foes)
	_row(rows, "그 밖", ["스킬 바로 쓰기", "아군 다치게", "새 기능 켜고 끄기", "룬 공방 열기"], 4, _etc)
	info = Label.new()
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rows.add_child(info)


func _row(rows: Node, title: String, names: Array, columns: int, action: Callable) -> void:
	var label := Label.new()
	label.text = title
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rows.add_child(label)
	var grid := GridContainer.new()
	grid.columns = columns
	rows.add_child(grid)
	for name: String in names:
		var b := Button.new()
		b.name = "Lab_" + name.replace(" ", "_")
		b.text = name
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(func(): action.call(name))
		grid.add_child(b)


func _actor(id: String, look: String, cls: int, runes_text: String, at: Vector3) -> MercenaryActor3D:
	var m := MercenaryData.new(id, "시험 용병", cls)
	m.set_meta("grade", "legendary")
	m.set_meta("runes", runes_text)
	m.level = 10
	m.max_hp = 2000
	m.attack_damage = 30
	MercSprite3D.assign_look(id, look)
	var a: MercenaryActor3D = load("res://scenes/mercenary_3d.tscn").instantiate()
	a.merc_data = m
	a.model_look = look
	world.add_child(a)
	a.global_position = at
	a.defense_point = at
	return a


## 용병이나 룬을 바꿀 때마다 새로 세운다.
func _hero() -> void:
	for old in [hero, friend]:
		if is_instance_valid(old):
			old.remove_from_group("mercenaries_3d")
			old.queue_free()
	count += 1
	hero = _actor("lab_%d" % count, HEROES[who][0], HEROES[who][1], ",".join(PackedStringArray(runes)), center + Vector3(0, 0, 6))
	friend = _actor("lab_friend_%d" % count, "iron_vanguard", MercenaryData.MercClass.SWORDSMAN, "", center + Vector3(-3, 0, 9))
	_tell()


func _tell() -> void:
	var used := Runes3D.active(self, hero.merc_data)
	info.text = "새 기능(반응·새 룬 10종): %s\n끼운 룬: %s\n%s\n%s" % ["켬" if Config.on else "끔",
		", ".join(PackedStringArray(runes.map(Runes3D.short_name))) if not runes.is_empty() else "없음",
		Runes3D.skill_line(self, hero.merc_data), Runes3D.describe(used) if not used.is_empty() else ""]


func _foes(kind: String) -> void:
	if kind == "적 치우기":
		for e in get_nodes_in_group("enemies_3d"):
			e.remove_from_group("enemies_3d")
			e.queue_free()
		EnemyGrid3D.invalidate()
		return
	for i in (8 if kind == "떼" else 1):
		count += 1
		var e: EnemyActor3D = load("res://scenes/enemy_3d.tscn").instantiate()
		e.setup("lab_foe_%d" % count, "시험 적", "east")
		e.records_death = false
		e.max_hp = {"떼": 600, "정예": 3000, "보스": 12000}[kind]
		e.attack_damage = {"떼": 9, "정예": 20, "보스": 36}[kind]
		if kind != "떼":
			e.set_meta("tier", "elite" if kind == "정예" else "boss")
		e.sprite_look = ["goblin_warrior", "skeleton_warrior"][i % 2] if kind == "떼" else "orc_shieldbearer"
		world.add_child(e)
		e.current_hp = e.max_hp
		e.global_position = center + Vector3(-3.0 + 2.0 * (i % 4), 0, -8.0 - 2.0 * (i / 4))
		e.set_route([hero.global_position], hero.global_position)
	EnemyGrid3D.invalidate()


func _etc(what: String) -> void:
	match what:
		"스킬 바로 쓰기":
			hero._skill_cds.clear()
		"아군 다치게":
			for a in [hero, friend]:
				if is_instance_valid(a):
					a.current_hp = int(a.merc_data.max_hp * 0.4)
		"새 기능 켜고 끄기":
			Config.on = not Config.on
			_hero()
		"룬 공방 열기":
			Runes3D.find_smith(self).set_meta(Runes3D.META_LEVEL, 3)
			var res := root.get_node("VillageResources")
			for id in ["gold", "stone", "runebloom", "arcane_dust"]:
				res.add(id, 5000)
			for id in Runes3D.DEFS:
				res.add("rune_" + id, 5)
			load("res://scripts/shop_interior_ui.gd").open_in(self, Runes3D.SMITH_TYPE)


## 단추를 스스로 눌러 보고 그림을 남긴다.
func _check(out: String) -> void:
	DirAccess.make_dir_recursive_absolute(out)
	var press := func(name: String): root.get_node("RuneLab").find_child("Lab_" + name, true, false).pressed.emit()
	for name in ["번개", "안개", "뇌우", "떼"]:
		press.call(name)
	await create_timer(4.0).timeout
	print("LAB hero=%s runes=%s foes=%d hurt=%s" % [who, runes, get_nodes_in_group("enemies_3d").size(), get_nodes_in_group("enemies_3d").any(func(e): return e.current_hp < e.max_hp)])
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out + "/lab.png")
	press.call("새_기능_켜고_끄기")
	print("LAB off=%s live=%s" % [not Config.on, Runes3D.active(self, hero.merc_data)])
	press.call("새_기능_켜고_끄기")
	press.call("룬_공방_열기")
	await create_timer(1.2).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out + "/lab_shop.png")
	print("LAB_DONE")
	quit(0)
