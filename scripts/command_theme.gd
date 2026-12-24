extends RefCounted

## UI 디자인 시스템 v0.2 (docs/design/DESIGN_SYSTEM.md): 나무색 패널(2026-12-23, 방·장부 창과 맞춤), 1px 테두리, 2px 모서리, 14px 본문.

const BG := Color("2d241c")        # 배경
const PANEL := Color("392d22")     # 패널
const CARD := Color("49382a")      # 패널 안 카드·버튼
const EDGE := Color("70573e")      # 테두리
const TEXT := Color("eee4d1")      # 기본 텍스트
const MUTED := Color("c1ad91")     # 보조 텍스트
const ACCENT := Color("e7bd80")    # 선택·강조
const GOOD := Color("a6b47c")      # 정상
const BAD := Color("eba18b")       # 위험
const DISABLED_TEXT := Color("928271")
# 예전 이름 호환
const GOLD := ACCENT
const INK := BG

const DEFAULT_PALETTE := {
	"BG": BG,
	"PANEL": PANEL,
	"CARD": CARD,
	"EDGE": EDGE,
	"TEXT": TEXT,
	"MUTED": MUTED,
	"ACCENT": ACCENT,
	"GOOD": GOOD,
	"DISABLED_TEXT": DISABLED_TEXT,
	"HOVER": Color("564330"),
	"PRESSED": Color("58412d"),
	"HOVER_PRESSED": Color("634a33"),
	"TRACK": Color("211912"),
}

const WOOD_PALETTE := {
	"BG": Color("2d241c"),
	"PANEL": Color("392d22"),
	"CARD": Color("49382a"),
	"EDGE": Color("70573e"),
	"TEXT": Color("eee4d1"),
	"MUTED": Color("c1ad91"),
	"ACCENT": Color("e7bd80"),
	"GOOD": Color("a6b47c"),
	"BAD": Color("eba18b"),
	"DISABLED_TEXT": Color("928271"),
	"HOVER": Color("564330"),
	"PRESSED": Color("58412d"),
	"HOVER_PRESSED": Color("634a33"),
	"TRACK": Color("211912"),
}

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
static func panel_box(margin: int = 8, palette: Dictionary = DEFAULT_PALETTE) -> StyleBoxFlat:
	return box(Color(palette.PANEL, 0.97), palette.EDGE, margin)

static func heading(label: Label, size: int = 16, color: Color = TEXT) -> Label:
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label

static func muted(label: Label, size: int = 12, color: Color = MUTED) -> Label:
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label

static func bar_fill(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	return style

static func line(vertical: bool, color: Color = EDGE) -> StyleBoxLine:
	var style := StyleBoxLine.new()
	style.color = color
	style.thickness = 1
	style.vertical = vertical
	return style

static func create(palette: Dictionary = DEFAULT_PALETTE) -> Theme:
	var result := Theme.new()
	result.default_font_size = 14
	result.set_color("font_color", "Label", palette.TEXT)
	for type in ["Button", "OptionButton", "CheckBox", "CheckButton", "MenuButton"]:
		result.set_color("font_color", type, palette.TEXT)
		result.set_color("font_hover_color", type, palette.TEXT)
		result.set_color("font_pressed_color", type, palette.ACCENT)
		result.set_color("font_hover_pressed_color", type, palette.ACCENT)
		result.set_color("font_focus_color", type, palette.TEXT)
		result.set_color("font_disabled_color", type, palette.DISABLED_TEXT)
	var normal := box(palette.CARD, Color(palette.EDGE, 0.0), 6)
	normal.set_border_width_all(1)
	for type in ["Button", "OptionButton", "MenuButton"]:
		result.set_stylebox("normal", type, normal)
		result.set_stylebox("hover", type, box(palette.HOVER, palette.EDGE, 6))
		result.set_stylebox("pressed", type, box(palette.PRESSED, palette.ACCENT, 6))
		result.set_stylebox("hover_pressed", type, box(palette.HOVER_PRESSED, palette.ACCENT, 6))
		result.set_stylebox("focus", type, box(Color.TRANSPARENT, palette.ACCENT, 6))
		result.set_stylebox("disabled", type, box(Color(palette.CARD, 0.5), Color(palette.EDGE, 0.0), 6))
	result.set_stylebox("normal", "LineEdit", box(palette.BG, palette.EDGE, 6))
	result.set_stylebox("focus", "LineEdit", box(palette.BG, palette.ACCENT, 6))
	result.set_color("font_color", "LineEdit", palette.TEXT)
	result.set_color("font_placeholder_color", "LineEdit", palette.DISABLED_TEXT)
	result.set_stylebox("normal", "TextEdit", box(palette.BG, palette.EDGE, 6))
	result.set_stylebox("focus", "TextEdit", box(palette.BG, palette.ACCENT, 6))
	result.set_color("font_color", "TextEdit", palette.TEXT)
	result.set_stylebox("background", "ProgressBar", box(palette.TRACK, Color(palette.EDGE, 0.0), 0))
	result.set_stylebox("fill", "ProgressBar", box(palette.GOOD, Color(palette.GOOD, 0.0), 0))
	result.set_color("font_color", "ProgressBar", palette.TEXT)
	result.set_stylebox("panel", "PanelContainer", panel_box(8, palette))
	result.set_stylebox("panel", "Panel", panel_box(8, palette))
	result.set_stylebox("panel", "PopupPanel", box(palette.BG, palette.EDGE))
	result.set_stylebox("panel", "PopupMenu", box(palette.BG, palette.EDGE, 4))
	result.set_color("font_color", "PopupMenu", palette.TEXT)
	result.set_color("font_hover_color", "PopupMenu", palette.ACCENT)
	result.set_stylebox("hover", "PopupMenu", box(palette.CARD, palette.EDGE, 4))
	result.set_stylebox("panel", "TooltipPanel", box(palette.BG, palette.EDGE, 6))
	result.set_color("font_color", "TooltipLabel", palette.TEXT)
	result.set_stylebox("panel", "TabContainer", panel_box(8, palette))
	result.set_stylebox("tab_selected", "TabContainer", box(palette.PANEL, palette.ACCENT, 6))
	result.set_stylebox("tab_unselected", "TabContainer", box(palette.BG, palette.EDGE, 6))
	result.set_stylebox("tab_hovered", "TabContainer", box(palette.CARD, palette.EDGE, 6))
	result.set_color("font_selected_color", "TabContainer", palette.ACCENT)
	result.set_color("font_unselected_color", "TabContainer", palette.MUTED)
	result.set_stylebox("tab_selected", "TabBar", box(palette.PANEL, palette.ACCENT, 6))
	result.set_stylebox("tab_unselected", "TabBar", box(palette.BG, palette.EDGE, 6))
	result.set_stylebox("tab_hovered", "TabBar", box(palette.CARD, palette.EDGE, 6))
	result.set_color("font_selected_color", "TabBar", palette.ACCENT)
	result.set_color("font_unselected_color", "TabBar", palette.MUTED)
	result.set_stylebox("separator", "HSeparator", line(false, palette.EDGE))
	result.set_constant("separation", "HSeparator", 9)
	result.set_stylebox("separator", "VSeparator", line(true, palette.EDGE))
	result.set_constant("separation", "VSeparator", 9)
	result.set_constant("separation", "HBoxContainer", 8)
	result.set_constant("separation", "VBoxContainer", 6)
	return result
