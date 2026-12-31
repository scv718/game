extends RefCounted

## 내부 창 공통 모양(2026-12-23).
## - 방 안으로: 건물 창. 방 그림이 화면을 채우고 매단 나무판에 정보를 적는다(여관·가게·훈련장·추모관).
## - 장부: 어디서나 여는 창. 두 쪽짜리 책과 색 이름표(용병·지도·서신).
## 크기는 HUD와 같은 배율 k(화면 높이 900 = 1)로 정한다. 글자·판 모양은 테마에 있어 배율이 바뀌면 테마만 갈아 끼운다.

const Style := preload("res://scripts/board_style.gd")
const Book := preload("res://scripts/book_style.gd")
const Timber := preload("res://scripts/timber.gd")
const DESIGN := preload("res://scripts/command_theme.gd")
const SHEET := Color("382622")
const ROOM := {
	"BG": Color("241716"), "PANEL": SHEET, "CARD": Color("30201d"), "EDGE": Color("86583a"), "TEXT": Color("fff1d5"),
	"MUTED": Color("cdbfb0"), "ACCENT": Color("ffe0a0"), "GOOD": Color("b5e07a"), "BAD": Color("ff9d8c"),
	"DISABLED_TEXT": Color("9c8d80"), "HOVER": Color("5b3724"), "PRESSED": Color("6b4229"), "HOVER_PRESSED": Color("7d5033"),
	"TRACK": Color("1a1010"),
}
const PAGE := {
	"BG": Color("fbeccb"), "PANEL": Color("ecd6a4"), "CARD": Color("dfc48c"), "EDGE": Color("a97f4e"), "TEXT": Color("3a2016"),
	"MUTED": Color("6d4a30"), "ACCENT": Color("8a4d1c"), "GOOD": Color("356b28"), "BAD": Color("9c2f24"),
	"DISABLED_TEXT": Color("8d7252"), "HOVER": Color("f3dfb2"), "PRESSED": Color("cfa968"), "HOVER_PRESSED": Color("d9b878"),
	"TRACK": Color("6d4a30"),
}
const CREAM := Color("fff1d5")
const TABS := [["merc", "용병", "cloth_4"], ["map", "지도", "cloth_3"], ["letters", "서신", "cloth_1"]]

static var _themes := {}
static var _figures := {}
static var _skills := {}


static func scale_for(view: Vector2) -> float:
	return clampf(minf(view.y / 900.0, view.x / 1500.0), 0.72, 2.4)


# ── 테마 ─────────────────────────────────────────────────────

## palette = ROOM(나무판) 또는 PAGE(종이).
static func theme(palette: Dictionary, k: float) -> Theme:
	var night: bool = Style.night and palette == ROOM
	var key := [palette == ROOM, snappedf(k, 0.01), night]
	if not _themes.has(key):
		_themes[key] = _make_theme(palette, k)
	return _themes[key]


static func _make_theme(palette: Dictionary, k: float) -> Theme:
	var room := palette == ROOM
	var t: Theme = DESIGN.create(palette)
	var u := k * 1.25
	var fs := func(points: float) -> int: return maxi(12, roundi(points * k))
	t.default_font = Style.BODY
	t.default_font_size = fs.call(14)
	if not room:   # 종이 위 글자에는 게임 기본 테마의 검은 그림자를 끈다
		for type in ["Label", "RichTextLabel"]:
			t.set_color("font_shadow_color", type, Color.TRANSPARENT)
	t.set_color("default_color", "RichTextLabel", palette.TEXT)
	t.set_color("font_placeholder_color", "TextEdit", palette.DISABLED_TEXT)
	for entry in [["Title", 25, true, "TEXT"], ["Head", 18, true, "TEXT"], ["Num", 18, true, "TEXT"], ["Small", 12.5, false, "MUTED"], ["Good", 14, false, "GOOD"], ["Bad", 14, false, "BAD"], ["Accent", 14, false, "ACCENT"]]:
		t.set_type_variation(entry[0], "Label")
		t.set_font_size("font_size", entry[0], fs.call(entry[1]))
		t.set_color("font_color", entry[0], palette[entry[3]])
		if entry[2]:
			t.set_font("font", entry[0], Style.head())
	t.set_constant("separation", "HBoxContainer", roundi(9 * k))
	t.set_constant("separation", "VBoxContainer", roundi(7 * k))
	# 판 안의 칸
	var cell: StyleBoxFlat = Style.flat(Color(0, 0, 0, 0.26) if room else Color(palette.TEXT, 0.07), 9 * k)
	cell.set_corner_radius_all(roundi(4 * k))
	t.set_stylebox("panel", "PanelContainer", cell)
	t.set_stylebox("panel", "Panel", cell)
	# 무쇠를 댄 큰 판, 이름판, 틀만 있는 칸, 양피지
	var frame: StyleBox = Timber.box("board", u, 20 * k)
	frame.drop = 10 * u
	var sign_box: StyleBox = Timber.box("plaque", u, 16 * k, 9 * k)
	sign_box.drop = 6 * u
	for entry in [["Board", frame], ["Sign", sign_box], ["Card", Timber.box("card", u, 15 * k)], ["CardOn", Timber.box("plaque_on", u, 15 * k)], ["Paper", Timber.box("paper", u, 18 * k)], ["Slip", Timber.box("slip", u, 14 * k, 11 * k)], ["Socket", Timber.box("socket", u, 6 * k)], ["Bare", StyleBoxEmpty.new()]]:
		t.set_type_variation(entry[0], "PanelContainer")
		t.set_stylebox("panel", entry[0], entry[1])
	# 단추는 나무판에서도 종이에서도 같은 나무 단추다
	for type in ["Button", "OptionButton", "MenuButton", "Primary", "Round"]:
		var kinds := {"normal": "button", "hover": "button_hover", "pressed": "button_on", "hover_pressed": "button_on", "disabled": "off"}
		var pad := Vector2(12, 7)
		if type == "Primary":
			kinds = {"normal": "primary", "hover": "primary_hover", "pressed": "primary_press", "hover_pressed": "primary_press", "disabled": "off"}
			pad = Vector2(14, 10)
		elif type == "Round":
			kinds = {"normal": "round", "hover": "round_on", "pressed": "round_on", "hover_pressed": "round_on", "disabled": "round"}
			pad = Vector2.ZERO
		if type in ["Primary", "Round"]:
			t.set_type_variation(type, "Button")
			t.set_font("font", type, Style.head())
			t.set_font_size("font_size", type, fs.call(17 if type == "Primary" else 22))
		for state in kinds:
			var face: StyleBox = Timber.box(kinds[state], u, pad.x * k, pad.y * k)
			if state == "disabled":
				face.tint = Color(0.78, 0.76, 0.76)
			t.set_stylebox(state, type, face)
		t.set_stylebox("focus", type, StyleBoxEmpty.new() if type == "Round" else Style.flat(Color.TRANSPARENT, 6 * k, Color(1, 0.94, 0.72, 0.9), maxi(1, roundi(2 * k))))
		for state in ["font_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
			t.set_color(state, type, CREAM)
		t.set_color("font_hover_color", type, Color.WHITE)
		t.set_color("font_disabled_color", type, ROOM.DISABLED_TEXT)
		t.set_constant("h_separation", type, roundi(7 * k))
		if type == "OptionButton":   # 목록의 물건 그림이 원래 크기로 칸을 늘리지 않게
			t.set_constant("icon_max_width", type, roundi(22 * k))
	# 룬·재료를 올리는 큰 둥근 자리
	t.set_type_variation("Plate", "Button")
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var disc: StyleBox = Timber.box("plate" if state in ["normal", "disabled"] else "plate_on", u, 6 * k)
		t.set_stylebox(state, "Plate", disc)
	t.set_stylebox("focus", "Plate", StyleBoxEmpty.new())
	t.set_font("font", "Plate", Style.head())
	t.set_font_size("font_size", "Plate", fs.call(24))
	t.set_color("font_disabled_color", "Plate", ROOM.DISABLED_TEXT)
	# 물건 카드: 고른 것은 밝은 나무에 흰 테
	t.set_type_variation("Tile", "Button")
	var tiles := {"normal": "card", "hover": "button_hover", "pressed": "button_on", "hover_pressed": "button_on", "disabled": "card"}
	for state in tiles:
		var tile: StyleBox = Timber.box(tiles[state], u, 9 * k)
		if state == "disabled":
			tile.tint = Color(0.72, 0.7, 0.7)
		t.set_stylebox(state, "Tile", tile)
	t.set_stylebox("focus", "Tile", StyleBoxEmpty.new())
	for type in ["LineEdit", "TextEdit"]:
		t.set_stylebox("normal", type, Timber.box("socket", u, 10 * k, 6 * k))
		t.set_stylebox("focus", type, Timber.box("socket_on", u, 10 * k, 6 * k))
		t.set_color("font_color", type, CREAM)
		t.set_color("caret_color", type, CREAM)
		t.set_color("font_placeholder_color", type, ROOM.DISABLED_TEXT)
	if palette == PAGE:   # 종이 위의 글 칸은 밝은 종이에 먹으로 쓴다
		for state in ["normal", "focus"]:
			var sheet: StyleBoxFlat = Style.flat(Color("fff6dd"), 0, Color("8a5a34") if state == "normal" else Color("9c2f24"), maxi(1, roundi(2 * k)))
			sheet.content_margin_left = 12 * k
			sheet.content_margin_right = 12 * k
			sheet.content_margin_top = 9 * k
			sheet.content_margin_bottom = 9 * k
			t.set_stylebox(state, "TextEdit", sheet)
		t.set_color("font_color", "TextEdit", palette.TEXT)
		t.set_color("caret_color", "TextEdit", palette.TEXT)
		t.set_color("font_placeholder_color", "TextEdit", palette.MUTED)
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		t.set_stylebox(state, "CheckBox", Style.flat(Color.TRANSPARENT, 4 * k))
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		t.set_color(state, "CheckBox", palette.TEXT)
	for state in ["checked", "checked_disabled"]:
		t.set_icon(state, "CheckBox", Timber.texture("check_on", u))
	for state in ["unchecked", "unchecked_disabled"]:
		t.set_icon(state, "CheckBox", Timber.texture("check_off", u))
	t.set_constant("h_separation", "CheckBox", roundi(9 * k))
	var slide: StyleBoxFlat = Style.flat(ROOM.TRACK, 3 * k, Color("0d0e18"), 1)
	slide.content_margin_top = 4 * k
	slide.content_margin_bottom = 4 * k
	t.set_stylebox("slider", "HSlider", slide)
	for state in ["grabber_area", "grabber_area_highlight"]:
		t.set_stylebox(state, "HSlider", Style.flat(Color("c98a3a"), 3 * k, Color("0d0e18"), 1))
	t.set_icon("grabber", "HSlider", Timber.texture("round", u * 0.62))
	t.set_icon("grabber_highlight", "HSlider", Timber.texture("round_on", u * 0.62))
	t.set_icon("grabber_disabled", "HSlider", Timber.texture("round", u * 0.62))
	for type in ["TabContainer", "TabBar"]:
		t.set_stylebox("tab_selected", type, Timber.box("button_on", u, 13 * k, 7 * k))
		t.set_stylebox("tab_unselected", type, Timber.box("button", u, 13 * k, 7 * k))
		t.set_stylebox("tab_hovered", type, Timber.box("button_hover", u, 13 * k, 7 * k))
		t.set_stylebox("tab_focus", type, StyleBoxEmpty.new())
		for state in ["font_selected_color", "font_unselected_color", "font_hovered_color"]:
			t.set_color(state, type, CREAM)
	t.set_stylebox("panel", "TabContainer", Style.flat(Color.TRANSPARENT, 4 * k))
	# 얇은 막대와 스크롤
	var groove: StyleBoxFlat = Style.flat(ROOM.TRACK, 0, Color("0d0e18"), 1)
	t.set_stylebox("background", "ProgressBar", groove)
	t.set_stylebox("fill", "ProgressBar", Style.flat(Color("86b84a"), 0, Color("0d0e18"), 1))
	t.set_color("font_color", "ProgressBar", CREAM)
	for type in ["VScrollBar", "HScrollBar"]:
		var rail: StyleBoxFlat = Style.flat(Color(0, 0, 0, 0.35), 3 * k)
		t.set_stylebox("scroll", type, rail)
		for state in [["grabber", "86583a"], ["grabber_highlight", "b98a5e"], ["grabber_pressed", "ffe6a0"]]:
			t.set_stylebox(state[0], type, Style.flat(Color(state[1]), 3 * k))
	for type in ["PopupMenu", "PopupPanel", "TooltipPanel"]:
		t.set_stylebox("panel", type, Timber.box("plaque", u, 11 * k, 8 * k))
	for type in ["PopupMenu", "TooltipLabel"]:
		t.set_color("font_color", type, CREAM)
	return t


# ── 방 ───────────────────────────────────────────────────────

## 방 그림을 화면에 꽉 차게 깐다. 오른쪽은 판을 읽기 쉽게 조금 어둡다.
static func backdrop(parent: Control, picture: Texture2D, pixel := false) -> TextureRect:
	var image := TextureRect.new()
	image.name = "Room"
	image.texture = picture
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	image.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	image.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	parent.add_child(image)
	parent.add_child(shade(0.45, 0.62))
	return image


## 왼쪽은 맑고 오른쪽으로 갈수록 어두워지는 막.
static func shade(from: float, alpha: float) -> TextureRect:
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([from, minf(from + 0.3, 1.0)])
	ramp.colors = PackedColorArray([Color(0.04, 0.02, 0.01, 0.0), Color(0.04, 0.02, 0.01, alpha)])
	var texture := GradientTexture2D.new()
	texture.gradient = ramp
	var veil := TextureRect.new()
	veil.name = "Shade"
	veil.texture = texture
	veil.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return veil


## 문 위 간판 [판, 이름, 한 줄 설명].
static func signboard(parent: Control, title: String, line: String) -> Array:
	var panel := board(parent, "Sign")
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	panel.add_child(column)
	return [panel, label(column, title, "Title"), label(column, line, "Small")]


static func board(parent: Control, variation := "Board") -> PanelContainer:
	var panel := PanelContainer.new()
	panel.theme_type_variation = variation
	panel.set_meta("keep_style", true)
	parent.add_child(panel)
	return panel


## 밧줄 길이를 이 판에만 따로 정한다(바로 위 판까지). 0이면 매달지 않고 세워 둔 판.
static func hang(panel: Control, k: float, rope: float, grain := false) -> void:
	var wood := Style.wood((18 if grain else 20) * k, 3 * k)
	panel.add_theme_stylebox_override("panel", wood)


static func label(parent: Node, text: String, variation := "", wrap := false) -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = variation
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(l)
	return l


static func close_button(parent: Node, hint: String, action: Callable) -> Button:
	var b := Button.new()
	b.name = "CloseButton"
	b.text = "×"
	b.tooltip_text = "닫기 (%s)" % hint
	b.focus_mode = Control.FOCUS_NONE
	b.theme_type_variation = "Round"
	b.custom_minimum_size = Vector2.ONE * 34 * scale_for(parent.get_viewport().get_visible_rect().size if parent.is_inside_tree() else Vector2(1920, 1080))
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(action)
	parent.add_child(b)
	return b


## 이름과 값이 위아래로 든 칸.
static func stat(parent: Node, title: String, value: String) -> Label:
	var cell := PanelContainer.new()
	cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(cell)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	cell.add_child(column)
	label(column, title, "Small").horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var out := label(column, value, "Num")
	out.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return out


static func clear(box: Node) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()


## 전신 그림. 3D로 찍은 것이 있으면 그것, 없으면 도트 시트의 정면.
static func figure(look: String) -> Texture2D:
	if not _figures.has(look):
		var path := "res://ui/figures/%s.webp" % look
		if ResourceLoader.exists(path):
			_figures[look] = load(path)
		elif ResourceLoader.exists(MercSprite3D.sheet_path(look)):
			var sheet: Texture2D = load(MercSprite3D.sheet_path(look))
			var atlas := AtlasTexture.new()
			atlas.atlas = sheet
			atlas.region = Rect2(Vector2.ZERO, Vector2.ONE * MercSprite3D.cell_of(sheet))
			_figures[look] = atlas
		else:
			_figures[look] = null
	return _figures[look]


static func picture(parent: Node, texture: Texture2D, side: Vector2) -> TextureRect:
	var image := TextureRect.new()
	image.texture = texture
	image.custom_minimum_size = side
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(image)
	return image


## 속성이 없는 용병의 직업 스킬은 id가 모두 legacy라 kind로 고른다(ranged_skills_3d.gd SKILLS).
const CLASS_SKILLS := {"pierce": "bow_pierce", "multi": "bow_barrage", "rain": "bow_rain", "single": "f_lance", "nova": "i_prison", "meteor": "f_meteor"}


## 스킬 문양(ui/icons/skills/<스킬 id>.png). 없으면 null. 직접 그리는 곳이 있어 불러온 것을 붙들어 둔다(풀리면 흰 칸이 된다).
static func skill_icon(id: String, kind := "") -> Texture2D:
	if id == "legacy":
		id = CLASS_SKILLS.get(kind, id)
	if not _skills.has(id):
		var path := "res://ui/icons/skills/%s.png" % id
		_skills[id] = load(path) if ResourceLoader.exists(path) else null
	return _skills[id]


## 물자 그림 뒤에 숫자. 숫자 이름표를 돌려준다.
static func price(parent: Node, id: String, amount: int, k: float, points := 17.0) -> Label:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", roundi(4 * k))
	parent.add_child(row)
	var icons: Script = load("res://scripts/item_icons.gd")
	picture(row, icons.texture_for(id), Vector2.ONE * points * 1.45 * k)
	var number := label(row, str(amount), "Num")
	number.add_theme_font_size_override("font_size", maxi(12, roundi(points * k)))
	return number


## 수량 고르기: 빼기 단추, 직접 적는 칸, 더하기 단추. 누르고 있으면 계속 오르내린다. 값은 range가 들고 있다.
static func stepper(parent: Node, range: Range, unit: String, k: float) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "Stepper"
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", roundi(8 * k))
	parent.add_child(row)
	var less := _step_button(row, "−", range, -1, k)
	var field := LineEdit.new()
	field.alignment = HORIZONTAL_ALIGNMENT_CENTER
	field.custom_minimum_size = Vector2(88, 34) * k
	field.add_theme_font_override("font", Style.head())
	field.add_theme_font_size_override("font_size", maxi(12, roundi(16 * k)))
	field.select_all_on_focus = true
	field.context_menu_enabled = false
	row.add_child(field)
	var more := _step_button(row, "+", range, 1, k)
	var show_value := func(_value := 0.0):
		field.text = "%d%s" % [int(range.value), unit]
		less.disabled = range.value <= range.min_value
		more.disabled = range.value >= range.max_value
	var take := func(_text := ""):
		var number := field.text.trim_suffix(unit).strip_edges()
		if number.is_valid_int():
			range.value = int(number)
		show_value.call()
	field.text_submitted.connect(func(_text): field.release_focus())
	field.focus_exited.connect(take)
	range.value_changed.connect(show_value)
	row.tree_exiting.connect(func():
		if is_instance_valid(range) and range.value_changed.is_connected(show_value):
			range.value_changed.disconnect(show_value))
	show_value.call()
	return row


static func _step_button(row: Node, text: String, range: Range, step: int, k: float) -> Button:
	var b := Button.new()
	b.text = text
	b.theme_type_variation = "Round"
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2.ONE * 35 * k
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(b)
	var repeat := Timer.new()
	repeat.process_mode = Node.PROCESS_MODE_ALWAYS
	repeat.ignore_time_scale = true
	b.add_child(repeat)
	b.button_down.connect(func():
		range.value += step
		repeat.start(0.35))
	b.button_up.connect(repeat.stop)
	repeat.timeout.connect(func():
		if b.disabled:
			repeat.stop()
			return
		range.value += step
		repeat.start(0.05))
	return b


## 용병의 지금 외형(전장에 나와 있으면 그 배우의 것).
static func look_of(tree: SceneTree, merc_id: String) -> String:
	var roster := tree.get_first_node_in_group("mercenary_roster_3d")
	var actor: Node = roster.get_actor(merc_id) if roster != null else null
	return actor._vfx_look if is_instance_valid(actor) else MercSprite3D.look_for(merc_id)


# ── 장부 ─────────────────────────────────────────────────────

static func book_box(k: float) -> StyleBox:
	var box := Book.new()
	box.k = k
	return box


## 왼쪽 위 시간판이 보이게 오른쪽으로 붙인다.
static func book_rect(view: Vector2, k: float) -> Rect2:
	var side := Vector2(minf(1136 * k, view.x - 24 * k), minf(808 * k, view.y - 92 * k))
	return Rect2(Vector2(view.x - side.x - minf(28 * k, (view.x - side.x) / 2), 66 * k + (view.y - 92 * k - side.y) / 2), side)


## 글을 적을 수 있는 자리. side 0 = 왼쪽 쪽, 1 = 오른쪽 쪽.
static func page_rect(book: Rect2, k: float, side: int) -> Rect2:
	var paper := Book.pages(book, k)
	var half := Vector2(paper.size.x / 2, paper.size.y)
	var page := Rect2(paper.position + Vector2(half.x * side, 0), half)
	return page.grow_individual(-(26 if side == 0 else 38) * k, -22 * k, -(38 if side == 0 else 26) * k, -20 * k)


## 책 위로 나온 색 이름표. 다른 이름표를 누르면 이 창을 닫고 그 쪽을 편다.
static func book_tabs(parent: Control, current: String, close: Callable) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "BookTabs"
	parent.add_child(row)
	for entry in TABS:
		var b := Button.new()
		b.name = "Tab_" + entry[0]
		b.text = entry[1]
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_vertical = Control.SIZE_SHRINK_END
		b.set_meta("tint", entry[2])
		b.set_meta("on", entry[0] == current)
		if entry[0] != current:
			b.pressed.connect(func():
				close.call()
				open_page(parent.get_tree(), entry[0]))
		row.add_child(b)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(gap)
	var x := close_button(row, "Esc", close)
	x.name = "BookClose"
	x.size_flags_vertical = Control.SIZE_SHRINK_END
	return row


static func place_tabs(row: HBoxContainer, book: Rect2, k: float) -> void:
	for b in row.get_children():
		if not b.has_meta("tint") or b.name == "BookClose":
			continue
		var on: bool = b.get_meta("on", false)
		for state in ["normal", "hover", "pressed"]:
			var box: StyleBox = Timber.box(str(b.get_meta("tint")) + ("_on" if on or state != "normal" else ""), k * 1.25, 12 * k)
			box.content_margin_top = (15 if on else 9) * k
			box.content_margin_bottom = 8 * k
			b.add_theme_stylebox_override(state, box)
		b.add_theme_font_override("font", Style.head())
		b.add_theme_font_size_override("font_size", maxi(12, roundi(17 * k)))
		b.custom_minimum_size.x = 78 * k
	row.size = Vector2(book.size.x - 60 * k, 56 * k)
	row.position = Vector2(book.position.x + 30 * k, book.position.y - 56 * k + 4 * k)


## 용병 창은 class_name 대신 load로 연다. 그 스크립트가 오토로드 이름을 써서, 여기서 바로 가리키면
## 이 파일을 쓰는 모든 스크립트가 오토로드보다 먼저 컴파일될 때(검사 -s 실행) 실패한다.
static func open_page(tree: SceneTree, page: String) -> void:
	match page:
		"merc":
			load("res://scripts/merc_detail_window_3d.gd").open_in(tree)
		"map":
			tree.get_first_node_in_group("world_map_overlay").open()
		"letters":
			KingdomLettersUI3D.open_in(tree)
