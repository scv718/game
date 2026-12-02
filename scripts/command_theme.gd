extends RefCounted

## UI 디자인 시스템 v0.2 (docs/design/DESIGN_SYSTEM.md): 저채도 어두운 패널, 1px 테두리, 2px 모서리, 14px 본문.

const BG := Color("1b1e1d")        # 배경
const PANEL := Color("272c29")     # 패널
const CARD := Color("2f3531")      # 패널 안 카드·버튼
const EDGE := Color("49504a")      # 테두리
const TEXT := Color("deded4")      # 기본 텍스트
const MUTED := Color("a1a99e")     # 보조 텍스트
const ACCENT := Color("c1af87")    # 선택·강조
const GOOD := Color("8ea578")      # 정상
const BAD := Color("cc8a7e")       # 위험
const DISABLED_TEXT := Color("6c736b")
# 예전 이름 호환
const GOLD := ACCENT
const INK := BG

static func box(fill: Color, edge: Color, margin: int = 8) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(1)
	style.set_corner_radius_all(2)
	style.set_content_margin_all(margin)
	style.anti_aliasing = false
	return style

## 창·패널 공통 바탕.
static func panel_box(margin: int = 8) -> StyleBoxFlat:
	return box(Color(PANEL, 0.97), EDGE, margin)

## 위·아래 고정 바(가장자리 한 줄만).
static func bar_box(top_edge: bool) -> StyleBoxFlat:
	var style := box(Color(BG, 0.96), EDGE, 0)
	style.set_border_width_all(0)
	style.set_corner_radius_all(0)
	if top_edge:
		style.border_width_top = 1
	else:
		style.border_width_bottom = 1
	style.content_margin_left = 12
	style.content_margin_right = 12
	return style

static func heading(label: Label, size: int = 16) -> Label:
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", TEXT)
	return label

static func muted(label: Label, size: int = 12) -> Label:
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", MUTED)
	return label

static func bar_fill(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	return style

static func line(vertical: bool) -> StyleBoxLine:
	var style := StyleBoxLine.new()
	style.color = EDGE
	style.thickness = 1
	style.vertical = vertical
	return style

static func create() -> Theme:
	var result := Theme.new()
	result.default_font_size = 14
	result.set_color("font_color", "Label", TEXT)
	for type in ["Button", "OptionButton", "CheckBox", "CheckButton", "MenuButton"]:
		result.set_color("font_color", type, TEXT)
		result.set_color("font_hover_color", type, TEXT)
		result.set_color("font_pressed_color", type, ACCENT)
		result.set_color("font_hover_pressed_color", type, ACCENT)
		result.set_color("font_focus_color", type, TEXT)
		result.set_color("font_disabled_color", type, DISABLED_TEXT)
	var normal := box(CARD, Color(EDGE, 0.0), 6)
	normal.set_border_width_all(1)
	for type in ["Button", "OptionButton", "MenuButton"]:
		result.set_stylebox("normal", type, normal)
		result.set_stylebox("hover", type, box(Color("363d38"), EDGE, 6))
		result.set_stylebox("pressed", type, box(Color("3a3a2f"), ACCENT, 6))
		result.set_stylebox("hover_pressed", type, box(Color("403f33"), ACCENT, 6))
		result.set_stylebox("focus", type, box(Color.TRANSPARENT, ACCENT, 6))
		result.set_stylebox("disabled", type, box(Color(CARD, 0.5), Color(EDGE, 0.0), 6))
	result.set_stylebox("normal", "LineEdit", box(BG, EDGE, 6))
	result.set_stylebox("focus", "LineEdit", box(BG, ACCENT, 6))
	result.set_color("font_color", "LineEdit", TEXT)
	result.set_color("font_placeholder_color", "LineEdit", DISABLED_TEXT)
	result.set_stylebox("normal", "TextEdit", box(BG, EDGE, 6))
	result.set_stylebox("focus", "TextEdit", box(BG, ACCENT, 6))
	result.set_color("font_color", "TextEdit", TEXT)
	result.set_stylebox("background", "ProgressBar", box(Color("1f2321"), Color(EDGE, 0.0), 0))
	result.set_stylebox("fill", "ProgressBar", box(GOOD, Color(GOOD, 0.0), 0))
	result.set_color("font_color", "ProgressBar", TEXT)
	result.set_stylebox("panel", "PanelContainer", panel_box())
	result.set_stylebox("panel", "Panel", panel_box())
	result.set_stylebox("panel", "PopupPanel", box(BG, EDGE))
	result.set_stylebox("panel", "PopupMenu", box(BG, EDGE, 4))
	result.set_color("font_color", "PopupMenu", TEXT)
	result.set_color("font_hover_color", "PopupMenu", ACCENT)
	result.set_stylebox("hover", "PopupMenu", box(CARD, EDGE, 4))
	result.set_stylebox("panel", "TooltipPanel", box(BG, EDGE, 6))
	result.set_color("font_color", "TooltipLabel", TEXT)
	result.set_stylebox("panel", "TabContainer", panel_box())
	result.set_stylebox("tab_selected", "TabContainer", box(PANEL, ACCENT, 6))
	result.set_stylebox("tab_unselected", "TabContainer", box(BG, EDGE, 6))
	result.set_stylebox("tab_hovered", "TabContainer", box(CARD, EDGE, 6))
	result.set_color("font_selected_color", "TabContainer", ACCENT)
	result.set_color("font_unselected_color", "TabContainer", MUTED)
	result.set_stylebox("tab_selected", "TabBar", box(PANEL, ACCENT, 6))
	result.set_stylebox("tab_unselected", "TabBar", box(BG, EDGE, 6))
	result.set_stylebox("tab_hovered", "TabBar", box(CARD, EDGE, 6))
	result.set_color("font_selected_color", "TabBar", ACCENT)
	result.set_color("font_unselected_color", "TabBar", MUTED)
	result.set_stylebox("separator", "HSeparator", line(false))
	result.set_constant("separation", "HSeparator", 9)
	result.set_stylebox("separator", "VSeparator", line(true))
	result.set_constant("separation", "VSeparator", 9)
	result.set_constant("separation", "HBoxContainer", 8)
	result.set_constant("separation", "VBoxContainer", 6)
	return result
