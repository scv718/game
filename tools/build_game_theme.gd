extends SceneTree

## 게임 UI 공통 테마 생성기. 실행: godot --headless --path . -s res://tools/build_game_theme.gd
## 결과: res://ui/theme/game_theme.tres (project.godot gui/theme/custom 으로 전역 적용)
## 방향: 어두운 목재 판 + 청동 테두리 + 양피지색 글자, 모서리는 각지게(픽셀 화면과 맞춤).
## 글자는 3D 위에서도 읽히도록 어두운 외곽선을 둔다. 강조(호버·선택)는 금색 한 가지로만.

const BG := Color(0.12, 0.095, 0.075, 0.95)
const BG_DEEP := Color(0.075, 0.06, 0.05, 0.96)
const BRONZE := Color(0.56, 0.42, 0.24)
const BRONZE_DARK := Color(0.32, 0.23, 0.13)
const GOLD := Color(0.98, 0.80, 0.42)
const PARCHMENT := Color(0.93, 0.86, 0.70)
const MUTED := Color(0.62, 0.56, 0.46)
const INK := Color(0.04, 0.03, 0.025)


func _initialize() -> void:
	var t := Theme.new()
	t.default_font_size = 15

	# --- 판(Panel / PanelContainer / 팝업 / 툴팁) ---
	var panel := _box(BG, BRONZE, 2, 10)
	panel.shadow_color = Color(0, 0, 0, 0.45)
	panel.shadow_size = 4
	panel.shadow_offset = Vector2(2, 3)
	for type in ["Panel", "PanelContainer"]:
		t.set_stylebox("panel", type, panel)
	t.set_stylebox("panel", "PopupPanel", panel)
	t.set_stylebox("panel", "PopupMenu", panel)
	t.set_stylebox("panel", "TooltipPanel", _box(BG_DEEP, BRONZE, 1, 6))
	t.set_color("font_color", "TooltipLabel", PARCHMENT)

	# --- 글자 ---
	t.set_color("font_color", "Label", PARCHMENT)
	t.set_color("font_outline_color", "Label", INK)
	t.set_constant("outline_size", "Label", 4)
	t.set_color("font_shadow_color", "Label", Color(0, 0, 0, 0.5))
	t.set_constant("shadow_offset_x", "Label", 1)
	t.set_constant("shadow_offset_y", "Label", 1)
	t.set_color("default_color", "RichTextLabel", PARCHMENT)
	t.set_color("font_outline_color", "RichTextLabel", INK)
	t.set_constant("outline_size", "RichTextLabel", 3)

	# --- 버튼: 눌린 느낌을 위해 아래 테두리를 두껍게, 눌리면 반대. 여백은 좁게(기존 패널 폭에 맞춤) ---
	var normal := _box(Color(0.22, 0.165, 0.12), BRONZE_DARK, 2, 4)
	normal.border_width_bottom = 4
	var hover := _box(Color(0.30, 0.225, 0.155), BRONZE, 2, 4)
	hover.border_width_bottom = 4
	var pressed := _box(Color(0.15, 0.11, 0.08), BRONZE, 2, 4)
	pressed.border_width_top = 4
	pressed.border_width_bottom = 2
	var disabled := _box(Color(0.14, 0.125, 0.11, 0.85), Color(0.25, 0.21, 0.17), 2, 4)
	var focus := _box(Color(0, 0, 0, 0), GOLD, 2, 4)
	focus.draw_center = false
	for type in ["Button", "OptionButton", "MenuButton", "CheckButton", "CheckBox"]:
		t.set_stylebox("normal", type, normal)
		t.set_stylebox("hover", type, hover)
		t.set_stylebox("pressed", type, pressed)
		t.set_stylebox("disabled", type, disabled)
		t.set_stylebox("focus", type, focus)
		t.set_color("font_color", type, PARCHMENT)
		t.set_color("font_hover_color", type, GOLD)
		t.set_color("font_pressed_color", type, GOLD)
		t.set_color("font_focus_color", type, PARCHMENT)
		t.set_color("font_disabled_color", type, MUTED.darkened(0.25))
		t.set_color("font_outline_color", type, INK)
		t.set_constant("outline_size", type, 3)

	# --- 게이지 ---
	var bar_bg := _box(BG_DEEP, BRONZE_DARK, 1, 0)
	var bar_fill := _box(Color(0.80, 0.58, 0.24), Color(0.95, 0.75, 0.38), 0, 0)
	bar_fill.border_width_top = 1
	t.set_stylebox("background", "ProgressBar", bar_bg)
	t.set_stylebox("fill", "ProgressBar", bar_fill)
	t.set_color("font_color", "ProgressBar", PARCHMENT)
	t.set_color("font_outline_color", "ProgressBar", INK)
	t.set_constant("outline_size", "ProgressBar", 3)

	# --- 탭 ---
	var tab_sel := _box(BG, BRONZE, 2, 10)
	tab_sel.border_width_bottom = 0
	var tab_un := _box(Color(0.09, 0.07, 0.055, 0.95), BRONZE_DARK, 2, 10)
	var tab_hover := _box(Color(0.16, 0.12, 0.09, 0.95), BRONZE, 2, 10)
	t.set_stylebox("tab_selected", "TabContainer", tab_sel)
	t.set_stylebox("tab_unselected", "TabContainer", tab_un)
	t.set_stylebox("tab_hovered", "TabContainer", tab_hover)
	t.set_stylebox("panel", "TabContainer", panel)
	t.set_color("font_selected_color", "TabContainer", GOLD)
	t.set_color("font_unselected_color", "TabContainer", MUTED)
	t.set_color("font_hovered_color", "TabContainer", PARCHMENT)
	t.set_stylebox("tab_selected", "TabBar", tab_sel)
	t.set_stylebox("tab_unselected", "TabBar", tab_un)
	t.set_stylebox("tab_hovered", "TabBar", tab_hover)

	# --- 구분선·입력·스크롤 ---
	var sep := StyleBoxLine.new()
	sep.color = BRONZE_DARK
	sep.thickness = 2
	t.set_stylebox("separator", "HSeparator", sep)
	var vsep := StyleBoxLine.new()
	vsep.color = BRONZE_DARK
	vsep.thickness = 2
	vsep.vertical = true
	t.set_stylebox("separator", "VSeparator", vsep)
	t.set_stylebox("normal", "LineEdit", _box(BG_DEEP, BRONZE_DARK, 2, 6))
	t.set_stylebox("focus", "LineEdit", _box(BG_DEEP, GOLD, 2, 6))
	t.set_color("font_color", "LineEdit", PARCHMENT)
	t.set_stylebox("scroll", "VScrollBar", _box(BG_DEEP, BRONZE_DARK, 1, 0))
	t.set_stylebox("grabber", "VScrollBar", _box(BRONZE_DARK, BRONZE, 1, 0))
	t.set_stylebox("grabber_highlight", "VScrollBar", _box(BRONZE, GOLD, 1, 0))
	t.set_stylebox("grabber_pressed", "VScrollBar", _box(BRONZE, GOLD, 1, 0))

	DirAccess.make_dir_recursive_absolute("res://ui/theme")
	var err := ResourceSaver.save(t, "res://ui/theme/game_theme.tres")
	print("THEME_SAVED err=", err)
	quit(0 if err == OK else 1)


func _box(bg: Color, border: Color, border_w: int, pad: int) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = bg
	b.border_color = border
	b.set_border_width_all(border_w)
	b.set_corner_radius_all(0)
	b.anti_aliasing = false
	b.content_margin_left = pad + 2
	b.content_margin_right = pad + 2
	b.content_margin_top = pad
	b.content_margin_bottom = pad
	return b
