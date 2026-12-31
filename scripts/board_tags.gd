extends Control

## 배치·전투 화면에 진지 깃발과 부대 위치, 적이 오는 길을 표시한다.

const Style := preload("res://scripts/board_style.gd")
const Timber := preload("res://scripts/timber.gd")
const P := preload("res://ui/field_hud/ink.gd")
const Badges := preload("res://ui/field_hud/badges.gd")
var ui: Control
var k := 1.0
var flags := {}   # 진지 id → Button
var omen: Control
var marks: Control   # 땅에 놓인 고리
var _mark_rows: Array = []
var _omen_key := ""
var _omen_rows: Array = []
var _held: Array = []   # 그린 나무 그림을 붙든다
var _carried := false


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
	_held.clear()
	for post in flags:
		flags[post].queue_redraw()
	omen.queue_redraw()
	_refresh_omen()


func _tag() -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	for state in ["normal", "hover", "pressed", "disabled"]:
		b.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	return b


func _text(on: Control, at: Vector2, text: String, points: float, color: Color, head := true, outline := 0) -> float:
	var font: Font = Style.head() if head else on.get_theme_default_font()
	if outline > 0:
		on.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, ui.fs(points), outline, Color(0, 0, 0, 0.75))
	on.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, ui.fs(points), color)
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, ui.fs(points)).x


# ── 진지 이름판 ─────────────────────────────────────────────

func _add_flag(post: String) -> void:
	var b := _tag()
	b.name = "Flag_" + post
	b.draw.connect(_draw_flag.bind(b, post))
	b.pressed.connect(func(): ui.post_pressed(post))
	b.set_drag_forwarding(Callable(), func(_at, data): return ui.can_station(data), func(_at, data): ui.station(data, post))
	b.tooltip_text = "%s\n초상이나 방패를 끌어다 놓으면 이곳을 맡습니다" % DefensePosts3D.name_of(post)
	add_child(b)
	flags[post] = b


## 이름판(이름, 용병 수) 아래에 맡은 용병 얼굴과 부대 방패를 건다.
func _draw_flag(b: Button, post: String) -> void:
	var crew: Dictionary = ui.crew_of(post)
	var u := 1.2 * k
	var title := DefensePosts3D.name_of(post)
	var empty: bool = crew.elites.is_empty() and crew.squads.is_empty()
	var side: String = crew.note if crew.note != "" else "비었음" if empty else "용병 %d" % crew.elites.size() if not crew.elites.is_empty() else ""
	var moving: Variant = _holding()
	var ready: bool = moving is Dictionary and ui.can_station(moving)
	if ready:
		side = "놓기"
	var points := 14.0
	var wide := Style.head().get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, ui.fs(points)).x + Style.BODY.get_string_size(side, HORIZONTAL_ALIGNMENT_LEFT, -1, ui.fs(12)).x + 34 * k
	wide = maxf(wide, 112 * k)
	var tall := 27.0 * k
	var tile := 30.0 * k
	var row: float = (crew.elites.size() + crew.squads.size()) * (tile + 3 * k)
	b.size = Vector2(maxf(wide, row), tall + (0.0 if empty else tile + 10 * k)).round()
	var lit := b.is_hovered() or ready and Rect2(Vector2.ZERO, b.size).has_point(b.get_local_mouse_position())
	Timber.paint(b.get_canvas_item(), Rect2(0, 0, wide, tall), "plaque_on" if lit else "plaque", u, Color.WHITE, 5 * k, _held)
	_text(b, Vector2(10 * k, 19 * k), title, points, Style.BONE)
	var tone := Style.BAD if crew.note != "" else Color("ffd98a") if ready else Color("cbb59a")
	_text(b, Vector2(wide - 10 * k - Style.BODY.get_string_size(side, HORIZONTAL_ALIGNMENT_LEFT, -1, ui.fs(12)).x, 18.5 * k), side, 12, tone, false)
	var x := 0.0
	var y := tall + 5 * k
	for look in crew.elites:
		var picture := Badges.face(look)
		Timber.paint(b.get_canvas_item(), Rect2(x, y, tile, tile), "socket", u * 0.8, Color.WHITE, 0.0, _held)
		if picture != null:
			b.draw_texture_rect(picture, Rect2(x + 2 * k, y + 2 * k, tile - 4 * k, tile - 4 * k), false)
		x += tile + 3 * k
	for chip in crew.squads:   # [번호, 색, 인원]
		var shield: Texture2D = P.art(Badges.crest(chip[0], false))
		var span := shield.get_size() * ((tile + 2 * k) / shield.get_height())
		b.draw_texture_rect(shield, Rect2(Vector2(x + (tile - span.x) / 2, y - k), span), false)
		x += tile + 3 * k


func _holding() -> Variant:
	var hand: Variant = get_viewport().gui_get_drag_data() if get_viewport().gui_is_dragging() else null
	return hand if hand is Dictionary else ui.picked()


## 진지마다 땅에 놓인 고리. 놓을 수 있는 동안 밝아진다.
func _draw_marks() -> void:
	for row in _mark_rows:   # [화면 위치, 비었는지, 밝은지]
		var side := Vector2(78, 31) * k
		var ink := Color("fff1d5", 0.95 if row[2] else 0.55 if row[1] else 0.8)
		for i in 18:
			var arc := PackedVector2Array()
			for j in 5:
				var a := TAU * (i + j * (0.25 if row[2] else 0.16)) / 18.0
				arc.append(row[0] + Vector2(cos(a), sin(a)) * side)
			marks.draw_polyline(arc, Color(0.08, 0.04, 0.03, 0.5), 6 * k, true)
			marks.draw_polyline(arc, ink, 3.2 * k, true)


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
		return
	for i in 3:   # 길 위의 화살표
		var y := (38 + i * 24) * k
		var chevron := PackedVector2Array([Vector2(-15, y / k), Vector2(0, y / k + 11), Vector2(15, y / k)])
		for p in chevron.size():
			chevron[p] *= k
		omen.draw_polyline(chevron, Color("2a0d10"), 9 * k, true)
		omen.draw_polyline(chevron, Color("e2553f").lightened(i * 0.08), 5 * k, true)
	var words := "적 %d명" % total
	var wide := Style.head().get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, ui.fs(14)).x + 24 * k
	Timber.paint(omen.get_canvas_item(), Rect2(24 * k, 2 * k, wide, 27 * k), "plaque", 1.2 * k, Color.WHITE, 5 * k, _held)
	_text(omen, Vector2(36 * k, 21 * k), words, 14, Style.BONE)
	Timber.paint(omen.get_canvas_item(), Rect2(-17 * k, -2 * k, 34 * k, 34 * k), "round", 1.2 * k, Color.WHITE, 0.0, _held)
	omen.draw_texture_rect(ui._icon("threat"), Rect2(-10 * k, 5 * k, 20 * k, 20 * k), false)


# ── 화면 위치 ─────────────────────────────────────────────

func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	var shown: bool = camera != null and ui.world_view_ready() and not ui.build_open and ui.elites_visible() and not UnitCommand3D.battle_on(get_tree())
	visible = shown
	marks.visible = shown and GameTime.get_phase() == GameTime.Phase.DAY
	omen.visible = marks.visible and not _omen_rows.is_empty()
	if not shown:
		return
	var room := get_viewport_rect()
	var moving: Variant = _holding()
	var carrying: bool = moving is Dictionary and ui.can_station(moving)
	var rings := []
	for post in flags:
		var b: Button = flags[post]
		var at := camera.unproject_position(DefensePosts3D.point_of(get_tree(), post)).round()
		b.position = (at + Vector2(88, -16) * k).round()
		b.visible = room.encloses(Rect2(b.position, b.size)) and not ui.covered(Rect2(b.position, b.size))
		if b.visible:
			rings.append([at, b.size.y < 40 * k, carrying])
		if carrying or _carried:
			b.queue_redraw()
	_carried = carrying
	if str(rings) != str(_mark_rows):
		_mark_rows = rings
		marks.queue_redraw()
	if omen.visible:
		var head := camera.unproject_position(DefensePosts3D.point_of(get_tree(), "front"))
		omen.position = Vector2(head.x, maxf(14 * k, head.y - 168 * k)).round()
		omen.visible = head.y > 110 * k and not ui.covered(Rect2(omen.position + Vector2(-17, 0) * k, Vector2(160, 34) * k))
