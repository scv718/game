extends SceneTree

## 용병 특성 캡처와 짧은 영상(2026-12-24). 실제 main_3d 장면에서 찍는다. 헤드리스로는 그림이 나오지 않는다.
## 사용: Godot --audio-driver Dummy --fixed-fps 60 --path . -s res://tools/capture_traits.gd -- 폴더 가로 세로 장면...
## 장면: board tavern merc naming morning ghost ledger care care_hidden / 영상: v_guard v_coward v_sleep v_thief v_proud

const T := preload("res://scripts/merc_traits_3d.gd")
const FIELD := Vector3(-58, 0, 98)   # 마을 안 북서쪽 빈 풀밭. 화면 위 = 서쪽이라 장면의 x는 화면 왼쪽으로 돌려 놓는다

var main: Node
var world: Node3D
var roster: Node
var time: Node
var res: Node
var cam: Node
var out := ""
var size := Vector2i(1600, 900)
var _n := 0


func _initialize() -> void:
	_run.call_deferred()


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _shot(shot_name: String, wait := 10) -> void:
	await _frames(wait)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s_%d.png" % [out, shot_name, size.x])
	print("CAPTURED ", shot_name)


func _film(shot_name: String, seconds: float, at := {}) -> void:
	DirAccess.make_dir_recursive_absolute("%s/%s" % [out, shot_name])
	for i in int(seconds * 30.0):
		if at.has(i):
			at[i].call()
		await _frames(2)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg("%s/%s/%04d.jpg" % [out, shot_name, i], 0.9)
	print("FILMED ", shot_name)


func _at(v: Vector3) -> Vector3:
	return FIELD + Vector3(v.z, 0, -v.x)


func _merc(look: String, name_ko: String, cls: int, grade: String, born: String, gained := "", level := 4) -> MercenaryData:
	var m := MercenaryData.new("cap_" + look, name_ko, cls)
	m.level = level
	m.max_hp = 160
	m.attack_damage = 18
	m.set_meta("grade", grade)
	m.set_meta(T.BORN, born)
	if gained != "":
		m.set_meta(T.GAINED, gained)
	m.set_defense_zone(MercenaryData.DefenseZone.WEST)
	MercSprite3D.assign_look(m.id, look)
	return m


func _actor(m: MercenaryData, at: Vector3) -> MercenaryActor3D:
	var a: MercenaryActor3D = load("res://scenes/mercenary_3d.tscn").instantiate()
	a.merc_data = m
	a.position = _at(at)
	a.defense_point = _at(at)
	world.add_child(a)
	return a


func _foe(look: String, at: Vector3, hp := 400, tier := "common") -> EnemyActor3D:
	_n += 1
	var e: EnemyActor3D = load("res://scenes/enemy_3d.tscn").instantiate()
	e.setup("cap_foe_%d" % _n, "적", "west")
	e.records_death = false
	e.max_hp = hp
	e.current_hp = hp
	e.sprite_look = look
	e.set_meta("tier", tier)
	e.position = _at(at)
	world.add_child(e)
	_march(e)
	return e


func _march(e: EnemyActor3D) -> void:
	e.set_route([], _at(Vector3(12, 0, 0)))
	e.state = EnemyActor3D.EnemyState.MOVE


func _ghost(look: String, name_ko: String, raw: String, at: Vector3, hp := 300) -> GhostActor3D:
	_n += 1
	var g: GhostActor3D = load("res://scenes/ghost_3d.tscn").instantiate()
	g.setup_ghost("cap_ghost_%d" % _n, name_ko, "west", "", "cap_src_%d" % _n)
	g.merc_look = look
	g.max_hp = hp
	g.attack_damage = 6
	T.haunt(g, raw)
	g.position = _at(at)
	world.add_child(g)
	_march(g)
	return g


func _field(half := Vector2(9, 15)) -> void:
	for group in ["mercenaries_3d", "enemies_3d"]:
		for n in get_nodes_in_group(group):
			n.queue_free()
	if time.get_phase() != time.Phase.NIGHT:
		time.advance(time.get_phase_duration() + 0.1)
		await _frames(30)
		for group in ["mercenaries_3d", "enemies_3d"]:
			for n in get_nodes_in_group(group):
				n.queue_free()
	cam.focus_area(FIELD, half)
	await _frames(90)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0]
	size = Vector2i(int(args[1]), int(args[2]))
	root.get_node("GameSettings").fullscreen = false
	root.get_node("GameSettings").confine_mouse = false
	root.get_node("GameSettings").apply_display()
	root.content_scale_size = Vector2i.ZERO
	root.size = size
	root.position = Vector2i(10000, 10000)
	time = root.get_node("GameTime")
	time.set_auto_advance(false)
	main = load("res://scenes/main_3d.tscn").instantiate()
	cam = main.get_node("CameraController3D")
	cam.edge_scroll_enabled = false
	root.add_child(main)
	current_scene = main
	await _frames(20)
	world = get_first_node_in_group("world3d")
	roster = root.get_node("MercenaryRoster")
	res = root.get_node("VillageResources")
	root.get_node("InnCapacity")._level = 4
	var C := MercenaryData.MercClass
	for m in [_merc("m2_veteran", "가렛", C.SWORDSMAN, "rare", "guardian,conspicuous", "last_stand,coward", 6), _merc("fortress_guardian", "하준", C.WARRIOR, "rare", "tough,brawler"),
			_merc("shortwand_elven_mage", "제나", C.MAGE, "rare", "quick_heal,clumsy", "ghost_fear"), _merc("crossbow_ranger", "세오", C.ARCHER, "common", "hunter_eye,rapid", "arrogant", 3),
			_merc("iron_vanguard", "칼렌", C.LANCER, "common", "brave,glutton", "reckless,fire_fear", 2)]:
		roster.add_mercenary(m)
	for entry in [["gold", 420], ["wood", 90], ["stone", 60], ["meat", 3], ["crop", 5], ["apple", 4]]:
		res.add(entry[0], entry[1])
	await _frames(40)
	for w in args.slice(3):
		match w:
			"board":
				var ui: Node = get_first_node_in_group("recruitment_ui")
				ui.open()
				await _shot(w, 60)
				ui.close()
			"tavern":
				var ui: Node = load("res://scripts/tavern_interior_ui.gd").open_in(self)
				await _frames(60)
				var today := MercCandidates.today(self)
				ui.select(str(today[0].id))
				await _shot(w, 60)
				ui.close()
			"merc", "naming":
				var book: Node = load("res://scripts/merc_detail_window_3d.gd").open_in(self, "cap_m2_veteran")
				await _frames(10)
				if w == "naming":
					book._start_naming()
				await _shot(w, 40)
				if w == "naming":
					book._name_edit.text = "가나다라마바사아"
					book._finish_naming(true)
					await _shot("renamed", 20)
				book.close()
			"morning":
				roster.get_mercenary("cap_fortress_guardian").set_meta(T.EVENTS, "brink,boss")
				var day := 1
				while T.gained(roster.get_mercenary("cap_fortress_guardian")).is_empty():
					roster.get_mercenary("cap_fortress_guardian").set_meta(T.EVENTS, "brink,boss")
					T.morning(self, roster.get_mercenaries(), day)
					day += 1
				await _shot(w)
			"ledger":
				var ledger := root.get_node("DeathLedger")
				var kinds := [["도윤", "m3_knight", "tough,bloodthirst,last_stand,coward"], ["루카", "m1_lighter", "night_eyes,careful"], ["이브", "moon_selene", ""]]
				for i in kinds.size():
					var dead := DeathRecord.new("")
					dead.source_uid = "cap_dead_%d" % i
					dead.source_kind = DeathRecord.SourceKind.MERCENARY
					dead.display_name = kinds[i][0]
					dead.death_day = 1
					dead.metadata = {"look": kinds[i][1], "traits": kinds[i][2]}
					ledger.record_death(dead.to_snapshot())
				var view: Node = get_first_node_in_group("death_ledger_view")
				view.open()
				view._select(ledger.get_all_records()[0].record_id)
				await _shot(w, 30)
				view.close()
			"care_hidden", "care":
				if w == "care":
					res.add(T.TEAR, 2)
					T.start_cure(self, roster.get_mercenary("cap_iron_vanguard"), "fire_fear")
				var ui: Node = get_first_node_in_group("care_ui")
				ui.open_section("infirmary")
				if w == "care":
					ui._curing = true
					ui._rebuild()
				await _shot(w, 30)
				ui.close()
			"ghost":
				await _field(Vector2(6, 10))
				_actor(_merc("m3_knight", "도윤", C.SWORDSMAN, "common", "tough,sticky"), Vector3(6, 0, 1))
				for g in [_ghost("m2_veteran", "검은늑대", "tough,bloodthirst,last_stand,coward", Vector3(-5, 0, -2)), _ghost("crossbow_ranger", "세오", "hunter_eye,rapid", Vector3(-3, 0, 3))]:
					g.set_physics_process(false)
				T.tell(self, "검은늑대의 망령: %s" % T.names(["tough", "bloodthirst", "last_stand", "coward"]), true)
				await _shot(w, 30)
			"v_guard":
				await _field()
				var a := _actor(_merc("shortwand_elven_mage", "제나", C.MAGE, "rare", "quick_heal,sticky"), Vector3(1, 0, 0))
				a.current_hp = 40
				a.merc_data.attack_damage = 2
				var g := _actor(_merc("fortress_guardian", "하준", C.WARRIOR, "rare", "guardian,sticky"), Vector3(3, 0, 3))
				g.merc_data.attack_damage = 4
				for z in [-1.5, 0.5]:
					var e := _foe("goblin_warrior", Vector3(-6, 0, z), 500)
					e.attack_damage = 8
				await _film(w, 7.0)
			"v_coward":
				await _field(Vector2(10, 18))
				var c := _actor(_merc("m2_veteran", "가렛", C.SWORDSMAN, "rare", "quick_heal,sticky", "coward"), Vector3(-4, 0, 0))
				c.current_hp = 90
				var h := _actor(_merc("fortress_guardian", "하준", C.WARRIOR, "rare", "tough,sticky"), Vector3(-4, 0, 4))
				h.merc_data.attack_damage = 6
				for z in [-1.5, 4.0]:
					_foe("goblin_warrior", Vector3(-9, 0, z), 260).attack_damage = 11
				await _film(w, 11.0)
			"v_sleep":
				await _field()
				var s := _actor(_merc("iron_vanguard", "칼렌", C.LANCER, "common", "brave,sleepyhead"), Vector3(5, 0, 2))
				s.traits["_nap"] = 60.0
				_actor(_merc("m2_veteran", "가렛", C.SWORDSMAN, "rare", "quick_heal,sticky"), Vector3(3, 0, -3))
				_foe("goblin_warrior", Vector3(-9, 0, -2), 400).attack_damage = 3
				await _film(w, 7.0, {120: func(): s.order_move(_at(Vector3(-3, 0, 3)))})
			"v_thief":
				await _field(Vector2(14, 25))
				var thief := _ghost("m2_veteran", "검은늑대", "glutton,sticky", Vector3(-7, 0, 9), 380)
				thief.attack_damage = 4
				_actor(_merc("m3_knight", "도윤", C.SWORDSMAN, "common", "tough,sticky"), Vector3(-1, 0, 9))
				_actor(_merc("crossbow_ranger", "세오", C.ARCHER, "common", "quick_heal,sticky"), Vector3(5, 0, 6)).merc_data.attack_damage = 30
				await _film(w, 11.0)
			"v_proud":
				await _field(Vector2(10, 18))
				_foe("goblin_warrior", Vector3(-3, 0, -3), 300).attack_damage = 4
				var big := _foe("lizardman_warlord", Vector3(-13, 0, 2), 1200, "elite")
				big.set_physics_process(false)
				_actor(_merc("m2_veteran", "가렛", C.SWORDSMAN, "rare", "tough,sticky", "arrogant"), Vector3(7, 0, 0))
				_actor(_merc("m3_knight", "도윤", C.SWORDSMAN, "common", "tough,sticky"), Vector3(7, 0, -4))
				await _film(w, 6.0)
	print("CAPTURE_DONE")
	quit(0)
