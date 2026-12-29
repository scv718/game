extends Control

## 배치·전투 화면에 진지 깃발과 부대 위치, 적이 오는 길을 표시한다.

const Style := preload("res://scripts/board_style.gd")
var ui: Control
var k := 1.0
var flags := {}   # 진지 id → Button
var omen: Control
var marks: Control   # 부대 번호 깃발
var _mark_rows: Array = []
var _omen_key := ""
var _omen_rows: Array = []


func _init(hud: Control, unit: float) -> void:
	ui = hud
	k = unit
	name = "BoardTags"
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for post in DefensePosts3D.POSTS:
		if DefensePosts3D.is_main(post):
			_add_flag(post)
	marks = Control.new()
	marks.name = "SquadMarks"
	marks.hide()
	marks.z_index = -1  # 성벽에 마우스를 올렸을 때 체력 숫자를 가리지 않는다.
	marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	marks.draw.connect(_draw_marks)
	add_child(marks)
	move_child(marks, 0)
	omen = Control.new()
	omen.name = "RoadOmen"
	omen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	omen.draw.connect(_draw_omen)
	add_child(omen)


func refresh() -> void:
	for post in flags:
		flags[post].queue_redraw()
	_refresh_omen()


func _tag() -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	for state in ["normal", "hover", "pressed", "disabled"]:
		b.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	return b


func _text(on: Control, at: Vector2, text: String, points: float, color: Color, head := true, outline := 0) -> float:
	var font: Font = Style.head() if head else on.get_theme_default_font()
	if outline > 0:
		on.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, ui.fs(points), outline, Color(0, 0, 0, 0.75))
	on.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, ui.fs(points), color)
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, ui.fs(points)).x


# ── 진지 깃발 ─────────────────────────────────────────────

func _add_flag(post: String) -> void:
	var b := _tag()
	b.name = "Flag_" + post
	b.draw.connect(_draw_flag.bind(b, post))
	b.pressed.connect(func(): ui.post_pressed(post))
	b.set_drag_forwarding(Callable(), func(_at, data): return ui.can_station(data), func(_at, data): ui.station(data, post))
	b.tooltip_text = "%s\n초상이나 휘장을 끌어다 놓으면 이곳을 맡습니다" % DefensePosts3D.name_of(post)
	add_child(b)
	flags[post] = b


func _draw_flag(b: Button, post: String) -> void:
	var crew: Dictionary = ui.crew_of(post)
	var face := 30.0 * k
	var pad := 10.0 * k
	var wide := Style.head().get_string_size(DefensePosts3D.name_of(post), HORIZONTAL_ALIGNMENT_LEFT, -1, ui.fs(15)).x + pad * 3
	wide = maxf(wide, crew.elites.size() * (face + 3 * k) + pad * 3)
	wide = maxf(wide, crew.squads.size() * 43 * k + pad * 3)
	var tall := 28.0 * k
	if not crew.elites.is_empty():
		tall += face + 4 * k
	if not crew.squads.is_empty():
		tall += 25 * k
	if crew.note != "" or crew.elites.is_empty() and crew.squads.is_empty():
		tall += 18 * k
	tall += 6 * k
	b.size = Vector2(maxf(wide, 92 * k), tall)
	wide = b.size.x
	var fill := Color("7b2430")
	if Style.night:
		fill = Color("b8343a") if crew.under else Color("4a2b6d")
	elif ui.can_station(ui.picked()):
		fill = Color("c98a2c")
	if b.is_hovered():
		fill = fill.lightened(0.18)
	b.draw_colored_polygon([Vector2.ZERO, Vector2(wide, 0), Vector2(wide - 12 * k, tall / 2), Vector2(wide, tall), Vector2(0, tall)], fill)
	b.draw_rect(Rect2(0, 0, 5 * k, tall), Color("15131f") if Style.night else Color("3a2415"))
	var y := 20.0 * k
	_text(b, Vector2(pad + 3 * k, y), DefensePosts3D.name_of(post), 15, Style.BONE)
	y += 8 * k
	var x := pad + 3 * k
	for look in crew.elites:
		var picture := Style.portrait(look)
		b.draw_rect(Rect2(x, y, face, face), Color("3a405a"))
		if picture != null:
			b.draw_texture_rect(picture, Rect2(x, y, face, face), false)
		x += face + 3 * k
	if not crew.elites.is_empty():
		y += face + 4 * k
	x = pad + 3 * k
	for chip in crew.squads:   # [번호, 색, 인원]
		b.draw_rect(Rect2(x - 1, y - 1, 38 * k + 2, 20 * k + 2), Color("1c100a"))
		b.draw_rect(Rect2(x, y, 38 * k, 20 * k), chip[1])
		b.draw_rect(Rect2(x + 19 * k, y, 1, 20 * k), Color("1c100a", 0.5))
		_text(b, Vector2(x + 6 * k, y + 15 * k), str(chip[0]), 14, Color("1c100a"))
		_text(b, Vector2(x + 24 * k, y + 14.5 * k), str(chip[2]), 12, Color("1c100a"), false)
		x += 43 * k
	if not crew.squads.is_empty():
		y += 25 * k
	if crew.note != "":
		_text(b, Vector2(pad + 3 * k, y + 13 * k), crew.note, 12, Color("ffd9a0"), false)
	elif crew.elites.is_empty() and crew.squads.is_empty():
		_text(b, Vector2(pad + 3 * k, y + 13 * k), "비어 있음", 12, Color("ffd9a0"), false)


## 부대원 왼쪽 위에 꽂은 번호 깃발.
func _draw_marks() -> void:
	for row in _mark_rows:   # [번호, 색, 화면 위치]
		var p: Vector2 = row[2] - Vector2(30, 62) * k
		var ink := Color("1c100a")
		marks.draw_rect(Rect2(p.x, p.y, 3 * k, 44 * k), ink)
		var cloth := [p, p + Vector2(-24, 0) * k, p + Vector2(-18, 10) * k, p + Vector2(-24, 20) * k, p + Vector2(0, 20) * k]
		marks.draw_colored_polygon(cloth, row[1])
		marks.draw_polyline(cloth + [p], ink, 2 * k)
		_text(marks, p + Vector2(-14, 15) * k, str(row[0]), 14, ink)


# ── 적이 오는 길 ──────────────────────────────────────────

func _refresh_omen() -> void:
	var rows: Array = ui.raid_forecast()
	var key := str([GameTime.get_day_number(), rows.map(func(r): return [r[0], r[1]])])
	if key != _omen_key:
		_omen_key = key
		_omen_rows = rows
		omen.queue_redraw()


func _draw_omen() -> void:
	var total := 0
	for row in _omen_rows:
		total += int(row[1])
	if total == 0:
		_text(omen, Vector2(0, 28 * k), "오늘 밤은 조용하다", 17, Style.BONE, true, 6)
		return
	for i in 3:   # 길 위의 화살표
		var y := (8 + i * 24) * k
		omen.draw_polyline([Vector2(-74 * k, y), Vector2(-58 * k, y + 12 * k), Vector2(-42 * k, y)], Color("e8506a", 0.5 + i * 0.2), 5 * k)
	var x := _text(omen, Vector2(0, 32 * k), str(total), 34, Color("ff9fae"), true, 8)
	_text(omen, Vector2(x + 8 * k, 30 * k), "오늘 밤 이 길로", 16, Style.BONE, true, 6)
	x = 0.0
	for row in _omen_rows:   # [종류, 수, 그림]
		var s := 46.0 * k
		omen.draw_texture_rect(row[2], Rect2(x, 38 * k, s, s), false)
		x += s + 1
		x += _text(omen, Vector2(x, 78 * k), str(row[1]), 14, Style.BONE, false, 5) + 10 * k


# ── 화면 위치 ─────────────────────────────────────────────

func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	var shown: bool = camera != null and ui.world_view_ready() and not ui.build_open
	visible = shown
	if not shown:
		return
	var post_view: bool = ui.elites_visible()
	var room := get_viewport_rect()
	for post in flags:
		var b: Button = flags[post]
		b.visible = post_view
		if post_view:
			b.position = (camera.unproject_position(DefensePosts3D.point_of(get_tree(), post)) + Vector2(58, -58) * k).round()
			b.visible = room.encloses(Rect2(b.position, b.size)) and not ui.covered(Rect2(b.position, b.size))
	marks.visible = post_view and GameTime.get_phase() == GameTime.Phase.DAY
	if marks.visible:
		var rows := []
		for row in ui.squad_marks():
			rows.append([row[0], row[1], camera.unproject_position(row[2]).round()])
		if str(rows) != str(_mark_rows):
			_mark_rows = rows
			marks.queue_redraw()
	omen.visible = post_view and GameTime.get_phase() == GameTime.Phase.DAY and not UnitCommand3D.battle_on(get_tree())
	if omen.visible:
		var head := camera.unproject_position(DefensePosts3D.point_of(get_tree(), "front"))
		omen.position = Vector2(head.x + 58 * k, head.y - 152 * k).round()
		omen.visible = omen.position.y > -10 * k and not ui.covered(Rect2(omen.position, Vector2(225, 84) * k))
