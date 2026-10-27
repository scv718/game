extends SceneTree

## 게임 UI 공통 테마 생성기. 실행: godot --headless --path . -s res://tools/build_game_theme.gd
## 결과: res://ui/theme/game_theme.tres (project.godot gui/theme/custom 으로 전역 적용)
## 통합(2026-10-27) 방향 변경: 장식(나무 판·청동 테두리·그림자·둥근 모서리) 대신 RimWorld류의
## 평평한 반투명 짙은 회색 판 + 1px 테두리 + 작은 글자. 정보가 먼저 읽히고 UI는 뒤로 물러나게 한다.
## 강조색은 노란빛 한 가지(호버·선택·경고 외에는 쓰지 않는다).

const BG := Color(0.11, 0.12, 0.13, 0.86)
const BG_DEEP := Color(0.07, 0.075, 0.08, 0.92)
const EDGE := Color(0.30, 0.31, 0.33, 1.0)
const EDGE_LIGHT := Color(0.46, 0.47, 0.49, 1.0)
const ACCENT := Color(0.96, 0.84, 0.46)
const TEXT := Color(0.88, 0.88, 0.86)
const MUTED := Color(0.60, 0.61, 0.60)
const SHADOW := Color(0, 0, 0, 0.75)


func _initialize() -> void:
	var t := Theme.new()
	t.default_font_size = 14

	# --- 판(Panel / PanelContainer / 팝업 / 툴팁) ---
	var panel := _box(BG, EDGE, 1, 8)
	for type in ["Panel", "PanelContainer", "PopupPanel", "PopupMenu"]:
		t.set_stylebox("panel", type, panel)
	t.set_stylebox("panel", "TooltipPanel", _box(BG_DEEP, EDGE_LIGHT, 1, 5))
	t.set_color("font_color", "TooltipLabel", TEXT)

	# --- 글자: 외곽선 대신 1px 그림자(배경판 없이도 지형 위에서 읽힘) ---
	for type in ["Label", "RichTextLabel"]:
		t.set_color("font_shadow_color", type, SHADOW)
		t.set_constant("shadow_offset_x", type, 1)
		t.set_constant("shadow_offset_y", type, 1)
		t.set_constant("outline_size", type, 0)
	t.set_color("font_color", "Label", TEXT)
	t.set_color("default_color", "RichTextLabel", TEXT)

	# --- 버튼: 평평한 회색, 호버는 한 단계 밝게, 눌림은 어둡게. 테두리 1px ---
	var normal := _box(Color(0.19, 0.20, 0.21, 0.92), EDGE, 1, 4)
	var hover := _box(Color(0.26, 0.27, 0.29, 0.95), EDGE_LIGHT, 1, 4)
	var pressed := _box(Color(0.14, 0.15, 0.16, 0.95), ACCENT, 1, 4)
	var disabled := _box(Color(0.15, 0.15, 0.16, 0.7), Color(0.22, 0.22, 0.23), 1, 4)
	var focus := _box(Color(0, 0, 0, 0), ACCENT, 1, 4)
	focus.draw_center = false
	for type in ["Button", "OptionButton", "MenuButton", "CheckButton", "CheckBox"]:
		t.set_stylebox("normal", type, normal)
		t.set_stylebox("hover", type, hover)
		t.set_stylebox("pressed", type, pressed)
		t.set_stylebox("disabled", type, disabled)
		t.set_stylebox("focus", type, focus)
		t.set_color("font_color", type, TEXT)
		t.set_color("font_hover_color", type, Color(1, 1, 1))
		t.set_color("font_pressed_color", type, ACCENT)
		t.set_color("font_focus_color", type, TEXT)
		t.set_color("font_disabled_color", type, MUTED.darkened(0.3))
		t.set_constant("outline_size", type, 0)

	# --- 게이지: 얇고 평평하게 ---
	t.set_stylebox("background", "ProgressBar", _box(Color(0.05, 0.05, 0.06, 0.85), Color(0, 0, 0, 0), 0, 0))
	t.set_stylebox("fill", "ProgressBar", _box(Color(0.78, 0.66, 0.36), Color(0, 0, 0, 0), 0, 0))
	t.set_color("font_color", "ProgressBar", TEXT)

	# --- 탭 ---
	var tab_sel := _box(BG, EDGE_LIGHT, 1, 8)
	var tab_un := _box(Color(0.08, 0.085, 0.09, 0.9), EDGE, 1, 8)
	var tab_hover := _box(Color(0.15, 0.16, 0.17, 0.92), EDGE_LIGHT, 1, 8)
	for type in ["TabContainer", "TabBar"]:
		t.set_stylebox("tab_selected", type, tab_sel)
		t.set_stylebox("tab_unselected", type, tab_un)
		t.set_stylebox("tab_hovered", type, tab_hover)
	t.set_stylebox("panel", "TabContainer", panel)
	t.set_color("font_selected_color", "TabContainer", ACCENT)
	t.set_color("font_unselected_color", "TabContainer", MUTED)
	t.set_color("font_hovered_color", "TabContainer", TEXT)

	# --- 구분선·입력·스크롤 ---
	var sep := StyleBoxLine.new()
	sep.color = EDGE
	sep.thickness = 1
	t.set_stylebox("separator", "HSeparator", sep)
	var vsep := StyleBoxLine.new()
	vsep.color = EDGE
	vsep.thickness = 1
	vsep.vertical = true
	t.set_stylebox("separator", "VSeparator", vsep)
	t.set_stylebox("normal", "LineEdit", _box(BG_DEEP, EDGE, 1, 5))
	t.set_stylebox("focus", "LineEdit", _box(BG_DEEP, ACCENT, 1, 5))
	t.set_color("font_color", "LineEdit", TEXT)
	t.set_stylebox("scroll", "VScrollBar", _box(BG_DEEP, Color(0, 0, 0, 0), 0, 0))
	t.set_stylebox("grabber", "VScrollBar", _box(EDGE, Color(0, 0, 0, 0), 0, 0))
	t.set_stylebox("grabber_highlight", "VScrollBar", _box(EDGE_LIGHT, Color(0, 0, 0, 0), 0, 0))
	t.set_stylebox("grabber_pressed", "VScrollBar", _box(ACCENT, Color(0, 0, 0, 0), 0, 0))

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
