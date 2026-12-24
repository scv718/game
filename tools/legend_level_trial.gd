extends SceneTree

## 스킬 단계 시험 실행(2026-12-23, 네브·녹시아). 실제 게임의 고용 목록과 저장은 건드리지 않는다.
## 직접 해 보기: D:/game-art/legendary-chars-20261223/skills/스킬레벨_시험.bat (저장 폴더를 따로 쓴다)
## 비교 전투: --headless --fixed-fps 60 ... -- sim <반복> <neb|noxia>:<old|new>:<레벨>:<단계 또는 -> ...
## 화면 캡처: ... -- shots <폴더>
const MERC := preload("res://scenes/mercenary_3d.tscn")
const ENEMY := preload("res://scenes/enemy_3d.tscn")
const RANKS := preload("res://scripts/skill_ranks_3d.gd")
const Style := preload("res://scripts/board_style.gd")
const Kit := preload("res://scripts/window_kit.gd")
const C := MercenaryData.MercClass
const ROLE := MonsterRoles3D.Role
const ART := "D:/game-art/legendary-chars-20261223/skills/trial/"
const HEROES := {
	"neb": {"name": "네브", "class": C.ROGUE, "look": "legend_neb", "model": "dagger_shadow_scout"},
	"noxia": {"name": "녹시아", "class": C.MAGE, "look": "legend_noxia", "model": "moon_selene"},
}
const N := Vector3.LEFT
const R := Vector3.FORWARD
const LIMIT := 75.0


## 지금 게임의 방식: 2단계 수치 그대로, 레벨 1·3·5·7·10에 한 칸씩 열린다.
class OldWay extends MercenaryActor3D:
	func _ground_skill_slots() -> Array:
		var out: Array = []
		var ids: Array = RANKS.kit_of(merc_data)
		for i in ids.size():
			if merc_data.level >= ElementSkills3D.UNLOCK_LEVELS[i]:
				out.append({"id": ids[i], "def": ElementSkills3D.SKILLS[ids[i]], "unlock": ElementSkills3D.UNLOCK_LEVELS[i]})
		return out


## 누가 준 피해인지 센다. 출처 없이 들어오는 피해는 네브의 상처와 녹시아의 바늘·실·봉합뿐이다(룬 없이 싸운다).
class Foe extends EnemyActor3D:
	static var dealt := {}
	var _by := ""

	func take_damage_from(amount: int, source: Node3D) -> void:
		var before := _by
		_by = source.merc_data.id if source is MercenaryActor3D else ""
		super(amount, source)
		_by = before

	func take_rune_damage(amount: int) -> void:
		var before := _by
		_by = "trial_neb" if get_meta(&"legend_wound", false) else "trial_noxia"
		super(amount)
		_by = before

	func _receive_hp(amount: int) -> void:
		var before := current_hp
		super(amount)
		var who := _by if _by != "" else "trial_noxia"
		dealt[who] = int(dealt.get(who, 0)) + maxi(0, before - current_hp)


var game: Node3D
var clock: Node
var anchor: Vector3
var field: Node3D
var data := {}
var old_way := false
var team: Array = []
var foes: Array = []
var waves: Array = []
var casts := {}
var seen := {}
var elapsed := 0.0
var fighting := false
var picked := {"neb": true, "noxia": true}
var layer: CanvasLayer
var book: Control
var bar: PanelContainer
var result: Label
var history: Array[String] = []
var controls := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	# 실제 저장 폴더에서는 켜지 않는다.
	if not OS.get_user_data_dir().contains("trial-data"):
		push_error("시험용 저장 폴더가 아닙니다. 스킬레벨_시험.bat으로 실행하세요: " + OS.get_user_data_dir())
		quit(2)
		return
	clock = root.get_node("GameTime")
	clock.set_auto_advance(false)
	game = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	for i in 24:
		await process_frame
	var gate: Node3D
	for g in get_nodes_in_group("gates_3d"):
		if gate == null or g.global_position.x < gate.global_position.x:
			gate = g
	anchor = gate.global_position + N * 46.0
	game.get_node("FirstEncounterSpawner3D").despawn_encounter()
	for old in root.find_children("*", "CanvasLayer", true, false):
		if not old.name.contains("Pixel"):
			old.hide()
			old.process_mode = Node.PROCESS_MODE_DISABLED
	var roster := root.get_node("MercenaryRoster")
	roster._mercenaries.clear()
	for who in HEROES:
		data[who] = _hero_data(who)
		roster._mercenaries.append(data[who])
	root.get_node("VillageResources").add("gold", 300)
	physics_frame.connect(_tick)
	if not args.is_empty() and args[0] == "sim":
		await _sim(args)
		return
	_screen()
	if not args.is_empty() and args[0] == "shots":
		await _shots(args[1])


func _hero_data(who: String) -> MercenaryData:
	var h: Dictionary = HEROES[who]
	var stats: Array = MercCandidates.GRADE_STATS.legendary
	var d := MercenaryData.new("trial_" + who, h.name, h.class)
	d.max_hp = MercenaryData.class_hp(h.class, stats[0], MercCandidates.RANGED_HP)
	d.attack_damage = stats[1]
	d.set_meta("grade", "legendary")
	d.set_defense_zone(MercenaryData.DefenseZone.WEST)
	MercSprite3D.assign_look(d.id, h.look)
	return d


# ── 전투 ─────────────────────────────────────────────────────

func _pt(x: float, z: float) -> Vector3:
	return anchor + R * x + N * z


func _stand(d: MercenaryData, look: String, at: Vector3, old := false) -> MercenaryActor3D:
	var a := MERC.instantiate()
	if old:
		a.set_script(OldWay)
	a.merc_data = d
	a.model_look = look
	a.position = at
	field.add_child(a)
	a.defense_point = at
	team.append(a)
	return a


func _ally(id: String, role: int, look: String, at: Vector3) -> void:
	var stats: Array = MercCandidates.GRADE_STATS.unique
	var d := MercenaryData.new("trial_ally_" + id, id, role)
	d.max_hp = MercenaryData.class_hp(role, stats[0], MercCandidates.RANGED_HP)
	d.attack_damage = stats[1]
	d.set_defense_zone(MercenaryData.DefenseZone.WEST)
	MercSprite3D.assign_look(d.id, "legend_trial")
	_stand(d, look, at)


## 좌우 두 갈래로 오는 네 무리. 동료 넷은 유니크 등급 능력치. 능력치는 실제 웨이브의 일반·정예 그대로고, 무리마다 후열을 쫓는 암살자가 섞인다.
func start(heroes: Array) -> void:
	stop()
	field = Node3D.new()
	game.add_child(field)
	for x in [-4.5, 4.5]:
		_ally("검사%d" % x, C.SWORDSMAN, "rustcloak_swordsman", _pt(x, 0))
	_ally("궁수", C.ARCHER, "crossbow_ranger", _pt(5, -8))
	_ally("힐러", C.HEALER, "grove_herbalist", _pt(0, -10))
	for who in heroes:
		data[who].alive = true
		_stand(data[who], HEROES[who].model, _pt(0, 0) if who == "neb" else _pt(-6, -7), old_way)
	Foe.dealt = {}
	casts = {}
	seen = {}
	elapsed = 0.0
	waves = [0.0, 9.0, 18.0, 27.0]
	fighting = true


func stop() -> void:
	fighting = false
	team.clear()
	foes.clear()
	if is_instance_valid(field):
		field.free()


func _wave() -> void:
	var stats: Dictionary = game.get_node("FirstEncounterSpawner3D").TIER_STATS
	for i in 14:
		var side := -1.0 if i % 2 == 0 else 1.0
		var tier := "elite" if i >= 13 else "common"
		var e := ENEMY.instantiate()
		e.set_script(Foe)
		e.position = _pt(side * (13.0 + (i / 2) % 3 * 1.8) + randf_range(-0.5, 0.5), 11.0 + (i / 6) * 2.6 + randf_range(-0.5, 0.5))
		e.sprite_look = "hollow_armor" if tier == "elite" else "skeleton_warrior"
		e.records_death = false
		e.max_hp = stats[tier].hp
		e.attack_damage = stats[tier].damage
		e.move_speed *= stats[tier].speed
		e.attack_interval = stats[tier].get("interval", 1.0)
		e.set_meta("tier", tier)
		MonsterRoles3D.apply(e, ROLE.ASSASSIN if i in [2, 3, 6, 7] else ROLE.CHARGER)
		field.add_child(e)
		e.set_route([_pt(0, 1)], anchor - N * 14.0)
		foes.append(e)
	EnemyGrid3D.invalidate()


func _tick() -> void:
	if not fighting or paused:
		return
	elapsed += 1.0 / Engine.physics_ticks_per_second * Engine.time_scale
	while not waves.is_empty() and elapsed >= waves[0]:
		waves.pop_front()
		_wave()
	for a in team:
		if not is_instance_valid(a):
			continue
		for id in a._skill_cds:
			var key: String = a.merc_data.id + "/" + id
			if a._skill_cds[id] > float(seen.get(key, 0.0)) + 1.0:
				casts[key] = int(casts.get(key, 0)) + 1
			seen[key] = a._skill_cds[id]
	var left := foes.filter(func(e): return is_instance_valid(e) and e.alive).size()
	var standing := team.filter(func(a): return is_instance_valid(a) and a.alive).size()
	if standing == 0 or elapsed >= LIMIT or (left == 0 and waves.is_empty()):
		fighting = false
		_finished(left, standing)


func _team_hp() -> float:
	var now := 0.0
	for a in team:
		if is_instance_valid(a) and a.alive:
			now += float(a.current_hp) / a.merc_data.max_hp
	return now / team.size()


# ── 비교 전투 ────────────────────────────────────────────────

func _sim(args: PackedStringArray) -> void:
	for job in args.slice(2):
		var part := job.split(":")
		var who := part[0]
		old_way = part[1] == "old"
		data[who].level = int(part[2])
		data[who].remove_meta(RANKS.META)
		if part[3] != "-":
			data[who].set_meta(RANKS.META, part[3])
			if "".join(RANKS.ranks(data[who]).map(str)) != part[3]:
				push_error("찍을 수 없는 단계: " + job)
				continue
		for i in int(args[1]):
			seed(1000 + i)
			start([who])
			while fighting:
				await physics_frame
			print("SIM ", JSON.stringify({"job": job, "seed": i, "time": snappedf(elapsed, 0.1),
				"damage": Foe.dealt.get("trial_" + who, 0), "hp": snappedf(_team_hp(), 0.001), "fallen": team.filter(func(a): return not is_instance_valid(a) or not a.alive).size(),
				"left": foes.filter(func(e): return is_instance_valid(e) and e.alive).size(), "casts": casts}))
			stop()
			for f in 20:
				await physics_frame
	quit()


# ── 화면 ─────────────────────────────────────────────────────

func _screen() -> void:
	root.title = "스킬 단계 시험 (네브, 녹시아)"
	for who in HEROES:   # 모델이 없으므로 확정된 그림을 장부에 쓴다
		var image := Image.load_from_file(ART + who + ".png")
		var figure := ImageTexture.create_from_image(image)
		Kit._figures[HEROES[who].look] = figure
		Kit._figures[HEROES[who].model] = figure
		var face := AtlasTexture.new()
		face.atlas = ImageTexture.create_from_image(Image.load_from_file(ART + who + "_face.png"))
		face.region = Rect2(Vector2.ZERO, face.atlas.get_size())
		Style._faces[HEROES[who].look] = face
		Style._faces[HEROES[who].model] = face
	var camera := get_first_node_in_group("camera_controller_3d")
	camera.focus_area(anchor + N * 1.5, Vector2(22, 12))
	layer = CanvasLayer.new()
	layer.layer = 90
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	root.add_child(layer)
	bar = PanelContainer.new()
	bar.theme = Kit.theme(Kit.ROOM, Kit.scale_for(root.get_visible_rect().size))
	bar.add_theme_stylebox_override("panel", Style.flat(Kit.SHEET, 14))
	layer.add_child(bar)
	bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var column := VBoxContainer.new()
	bar.add_child(column)
	var row := HBoxContainer.new()
	column.add_child(row)
	for who in HEROES:
		controls[who] = _button(row, HEROES[who].name, func():
			picked[who] = not picked[who]
			_update())
		controls[who].toggle_mode = true
	for step in [-1, 1]:
		controls[step] = _button(row, "레벨 -1" if step < 0 else "레벨 +1", _level.bind(step))
	controls.level = Kit.label(row, "", "Head")
	controls.book = _button(row, "기술 찍기", open_book)
	controls.go = _button(row, "전투 시작", func():
		start(picked.keys().filter(func(w): return picked[w]))
		_update())
	controls.go.theme_type_variation = "Primary"
	controls.speed = _button(row, "2배속", func():
		clock.set_time_scale(1.0 if clock.get_time_scale() > 1.0 else 2.0)
		_update())
	controls.speed.toggle_mode = true
	result = Kit.label(column, "기술을 찍고 전투를 시작하세요. 같은 적이 네 번 몰려옵니다. 이 창의 결과는 실제 저장에 남지 않습니다.", "", true)
	book = load("res://scripts/merc_detail_window_3d.gd").new()
	layer.add_child(book)
	for tab in book._tabs.get_children():
		if tab.name in ["Tab_map", "Tab_letters"]:
			tab.hide()
	book.visibility_changed.connect(func(): bar.visible = not book.visible)
	_update()


func _button(parent: Node, text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(action)
	parent.add_child(b)
	return b


func open_book() -> void:
	stop()
	for who in data:
		data[who].alive = true   # 쓰러졌어도 시험에서는 다시 싸운다
	book.open("trial_neb" if picked.neb else "trial_noxia")
	_update()


func _level(step: int) -> void:
	for who in data:
		data[who].level = clampi(data[who].level + step, 1, ElementSkills3D.MAX_LEVEL)
		if "".join(RANKS.ranks(data[who]).map(str)) != str(data[who].get_meta(RANKS.META, "11111")):
			data[who].remove_meta(RANKS.META)   # 레벨을 내려 점수가 모자라면 처음부터 다시 찍는다
	_update()


func _update() -> void:
	for who in HEROES:
		controls[who].set_pressed_no_signal(picked[who])
	controls.level.text = "레벨 %d" % data.neb.level
	controls[-1].disabled = fighting or data.neb.level <= 1
	controls[1].disabled = fighting or data.neb.level >= ElementSkills3D.MAX_LEVEL
	controls.go.disabled = not picked.values().has(true)
	controls.go.text = "처음부터 다시" if fighting else "전투 시작"
	controls.speed.set_pressed_no_signal(clock.get_time_scale() > 1.0)


func _finished(left: int, standing: int) -> void:
	if layer == null:
		return
	var parts: Array[String] = ["%s, %d초, 아군 체력 %d%%, 쓰러진 아군 %d명" % ["승리" if left == 0 else "패배" if standing == 0 else "시간 끝", roundi(elapsed), roundi(_team_hp() * 100.0), team.size() - standing]]
	for who in HEROES:
		if not picked[who]:
			continue
		var used: Array[String] = []
		for id in RANKS.kit_of(data[who]):
			if casts.has("trial_%s/%s" % [who, id]):
				used.append("%s %d번" % [ElementSkills3D.SKILLS[id].name, casts["trial_%s/%s" % [who, id]]])
		parts.append("%s 레벨 %d [%s] 피해 %d (%s)" % [HEROES[who].name, data[who].level, "-".join(RANKS.ranks(data[who]).map(str)), Foe.dealt.get("trial_" + who, 0), ", ".join(used)])
	history.push_front("\n    ".join(parts))
	result.text = "\n".join(history.slice(0, 2))   # 지난 판과 나란히 비교한다
	_update()


# ── 캡처 ─────────────────────────────────────────────────────

func _shot(path: String) -> void:
	for i in 12:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(path, 0.92)


func _shots(folder: String) -> void:
	for i in 60:
		await process_frame
	await _shot(folder + "/start.jpg")
	_level(4)
	open_book()
	await _shot(folder + "/book_lv5.jpg")
	_level(5)
	for id in ["neb", "noxia"]:
		RANKS.auto(data[id])
		book.select("trial_" + id)
		await _shot(folder + "/book_%s_lv10.jpg" % id)
	book.close()
	controls.go.pressed.emit()
	var next := 60
	var frame := 0
	while fighting:
		await process_frame
		frame += 1
		if frame == next:
			await _shot(folder + "/fight_%04d.jpg" % frame)
			next += 30
	await _shot(folder + "/result.jpg")
	print("SHOTS DONE ", result.text)
	quit()
