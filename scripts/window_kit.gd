extends RefCounted

## 내부 창 공통 모양(2026-12-23).
## - 방 안으로: 건물 창. 방 그림이 화면을 채우고 매단 나무판에 정보를 적는다(여관·가게·훈련장·추모관).
## - 장부: 어디서나 여는 창. 두 쪽짜리 책과 색 이름표(용병·지도·서신).
## 크기는 HUD와 같은 배율 k(화면 높이 900 = 1)로 정한다. 글자·판 모양은 테마에 있어 배율이 바뀌면 테마만 갈아 끼운다.

const Style := preload("res://scripts/board_style.gd")
const Book := preload("res://scripts/book_style.gd")
const DESIGN := preload("res://scripts/command_theme.gd")
const SHEET := Color("5a371f")
const ROOM := {
	"BG": Color("2a1810"), "PANEL": SHEET, "CARD": Color("40260f"), "EDGE": Color("8a6238"), "TEXT": Color("f5ecd8"),
	"MUTED": Color("d8c3a0"), "ACCENT": Color("ffd27a"), "GOOD": Color("a9d878"), "BAD": Color("ff9d8c"),
	"DISABLED_TEXT": Color("a08a6c"), "HOVER": Color("6d4526"), "PRESSED": Color("7a5426"), "HOVER_PRESSED": Color("86602e"),
	"TRACK": Color("23140b"),
}
const PAGE := {
	"BG": Color("efe5cd"), "PANEL": Color("dccfb4"), "CARD": Color("c9b998"), "EDGE": Color("8d7758"), "TEXT": Color("2c211b"),
	"MUTED": Color("5f4c3a"), "ACCENT": Color("7a3412"), "GOOD": Color("3d7a2c"), "BAD": Color("a3301f"),
	"DISABLED_TEXT": Color("84735c"), "HOVER": Color("e8dcc0"), "PRESSED": Color("b99f70"), "HOVER_PRESSED": Color("c4ab7c"),
	"TRACK": Color("8f7f66"),
}
const TABS := [["merc", "용병", Color("c98a55")], ["map", "지도", Color("7fa876")], ["letters", "서신", Color("cb7a74")]]

static var _themes := {}
static var _figures := {}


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
	var fs := func(points: float) -> int: return maxi(11, roundi(points * k))
	t.default_font = Style.BODY
	t.default_font_size = fs.call(16)
	if not room:   # 종이 위 글자에는 게임 기본 테마의 검은 그림자를 끈다
		for type in ["Label", "RichTextLabel"]:
			t.set_color("font_shadow_color", type, Color.TRANSPARENT)
	t.set_color("default_color", "RichTextLabel", palette.TEXT)
	t.set_color("font_placeholder_color", "TextEdit", palette.DISABLED_TEXT)
	for entry in [["Title", 31, true, "TEXT"], ["Head", 21, true, "TEXT"], ["Num", 22, true, "TEXT"], ["Small", 14, false, "MUTED"], ["Good", 15, false, "GOOD"], ["Bad", 15, false, "BAD"], ["Accent", 15, false, "ACCENT"]]:
		t.set_type_variation(entry[0], "Label")
		t.set_font_size("font_size", entry[0], fs.call(entry[1]))
		t.set_color("font_color", entry[0], palette[entry[3]])
		if entry[2]:
			t.set_font("font", entry[0], Style.head())
	t.set_constant("separation", "HBoxContainer", roundi(10 * k))
	t.set_constant("separation", "VBoxContainer", roundi(8 * k))
	# 판 안의 칸
	var cell: StyleBoxFlat = Style.flat(Color(0, 0, 0, 0.25) if room else Color(palette.TEXT, 0.08), 10 * k)
	t.set_stylebox("panel", "PanelContainer", cell)
	t.set_stylebox("panel", "Panel", cell)
	# 매단 나무판과 간판
	for entry in [["Board", SHEET, 20.0], ["Sign", Color.TRANSPARENT, 18.0]]:
		var wood := Style.wood(entry[2] * k, 3 * k)
		wood.plain = entry[1]
		wood.rope = 72.0 * k
		t.set_type_variation(entry[0], "PanelContainer")
		t.set_stylebox("panel", entry[0], wood)
	t.set_type_variation("Bare", "PanelContainer")
	t.set_stylebox("panel", "Bare", StyleBoxEmpty.new())
	# 단추
	var pad := 8 * k
	var fills := {"normal": Color(0, 0, 0, 0.27) if room else Color(palette.TEXT, 0.12), "hover": Color(1, 0.85, 0.55, 0.2) if room else Color(palette.TEXT, 0.22), "disabled": Color(0, 0, 0, 0.14) if room else Color(palette.TEXT, 0.05)}
	var brass: Color = Style.tone("b") if room else Color("b98f45")
	for type in ["Button", "OptionButton", "MenuButton"]:
		for state in fills:
			t.set_stylebox(state, type, Style.flat(fills[state], pad))
		t.set_stylebox("pressed", type, Style.flat(brass, pad))
		t.set_stylebox("hover_pressed", type, Style.flat(brass.lightened(0.12), pad))
		t.set_stylebox("focus", type, Style.flat(Color.TRANSPARENT, pad, Color(palette.ACCENT, 0.8), maxi(1, roundi(2 * k))))
		t.set_color("font_hover_color", type, palette.ACCENT)
		t.set_color("font_pressed_color", type, Style.DARK_TEXT)
		t.set_color("font_hover_pressed_color", type, Style.DARK_TEXT)
		t.set_color("font_disabled_color", type, palette.DISABLED_TEXT)
	t.set_type_variation("Primary", "Button")
	var main := brass if room else Color("8f2f28")
	var ink: Color = Style.DARK_TEXT if room else Color("fff3dc")
	for state in [["normal", main], ["hover", main.lightened(0.15)], ["pressed", main.darkened(0.15)], ["hover_pressed", main]]:
		t.set_stylebox(state[0], "Primary", Style.flat(state[1], 11 * k, main.darkened(0.4), maxi(1, roundi(2 * k))))
	t.set_stylebox("disabled", "Primary", Style.flat(Color(0, 0, 0, 0.3) if room else Color(palette.TEXT, 0.12), 11 * k))
	t.set_font("font", "Primary", Style.head())
	t.set_font_size("font_size", "Primary", fs.call(19))
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		t.set_color(state, "Primary", ink)
	t.set_color("font_disabled_color", "Primary", palette.DISABLED_TEXT)
	t.set_stylebox("normal", "LineEdit", Style.flat(palette.BG, pad, Color(palette.EDGE, 0.8), 1))
	t.set_stylebox("focus", "LineEdit", Style.flat(palette.BG, pad, palette.ACCENT, 1))
	t.set_stylebox("normal", "TextEdit", Style.flat(palette.BG, pad, Color(palette.EDGE, 0.8), 1))
	t.set_stylebox("focus", "TextEdit", Style.flat(palette.BG, pad, palette.ACCENT, 1))
	for type in ["TabContainer", "TabBar"]:
		t.set_stylebox("tab_selected", type, Style.flat(brass, pad))
		t.set_stylebox("tab_unselected", type, Style.flat(fills.normal, pad))
		t.set_stylebox("tab_hovered", type, Style.flat(fills.hover, pad))
		t.set_color("font_selected_color", type, Style.DARK_TEXT)
		t.set_color("font_unselected_color", type, palette.TEXT)
		t.set_color("font_hovered_color", type, palette.ACCENT)
	t.set_stylebox("panel", "TabContainer", Style.flat(Color.TRANSPARENT, 4 * k))
	return t


# ── 방 ───────────────────────────────────────────────────────

## 방 그림을 화면에 꽉 차게 깐다. 오른쪽은 판을 읽기 쉽게 조금 어둡다.
static func backdrop(parent: Control, picture: Texture2D, pixel := false) -> TextureRect:
	var image := TextureRect.new()
	image.name = "Room"
	image.texture = picture
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	image.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST if pixel else CanvasItem.TEXTURE_FILTER_LINEAR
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
	wood.plain = Color.TRANSPARENT if grain else SHEET
	wood.rope = rope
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
	image.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS if texture != null and texture.get_width() >= 100 else CanvasItem.TEXTURE_FILTER_NEAREST
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(image)
	return image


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
	x.set_meta("tint", Color("9c3a30"))
	return row


static func place_tabs(row: HBoxContainer, book: Rect2, k: float) -> void:
	for b in row.get_children():
		if not b.has_meta("tint"):
			continue
		var on: bool = b.get_meta("on", false)
		var tint: Color = b.get_meta("tint")
		for state in ["normal", "hover", "pressed"]:
			var box: StyleBoxFlat = Style.flat(tint if on or state != "normal" else tint.darkened(0.16), 10 * k, Book.COVER_EDGE, maxi(1, roundi(3 * k)))
			box.content_margin_top = (17 if on else 9) * k
			box.border_width_bottom = 0
			b.add_theme_stylebox_override(state, box)
		b.add_theme_font_override("font", Style.head())
		b.add_theme_font_size_override("font_size", maxi(12, roundi(18 * k)))
		for state in ["font_color", "font_hover_color", "font_pressed_color"]:
			b.add_theme_color_override(state, Color("fff3dc") if b.name == "BookClose" else Style.DARK_TEXT)
		b.custom_minimum_size.x = (78 if b.name != "BookClose" else 44) * k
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
