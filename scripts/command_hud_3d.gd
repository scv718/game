extends Control

## 지휘 HUD (2026-11-04 간소화). 화면 대부분을 게임에 내주고, 필요한 정보만 상황에 맞춰 띄운다.
## - 왼쪽 위: 낮·밤 반원 시계(바늘이 한 바퀴의 절반을 돈다) + N일차.
## - 오른쪽 위: 자원(아이콘 + 숫자).
## - 아래 가운데: 기능 버튼 줄(건설·고용·여관·생산·원정·지도·기록·용병·메뉴).
## - 밤: 위 가운데 습격 현황(웨이브·적·성문·거점 체력), 왼쪽 용병 초상 열과 전체 명령, 미니맵.
## - 낮: 용병 초상 열은 '용병' 버튼(Tab)으로 열고 닫는다.
## - 게임 속도(일시정지·배속)는 ESC 설정 창으로 옮겼다. Space로 일시정지를 토글한다.
## 지원되지 않는 기능(부대 편성·스킬 등)의 자리 표시 버튼은 화면에 두지 않는다.

const DESIGN := preload("res://scripts/command_theme.gd")
const ItemIcons := preload("res://scripts/item_icons.gd")
const STATES := ["대기", "적 탐색", "접근", "교전", "방어선 복귀", "집결", "퇴각", "사망", "자리 지킴", "성벽 위"]
const SUN := preload("res://ui/icons/sun.png")
const MOON := preload("res://ui/icons/moon.png")
const WOOD_FRAME := Color("7a5a33")
const WOOD_DARK := Color(0.11, 0.085, 0.065, 0.92)
const DAY_FILL := Color("d9a441")
const NIGHT_FILL := Color("2f3b66")
const TOAST_SECONDS := 6.0
const RESOURCES := [["gold", "gold"], ["wood", "wood"], ["stone", "stone"], ["food", "food"], ["meal", "meal"]]

var hud: CanvasLayer
var roster: Node
var selected_id := ""
var selected_building: Node
var cards: Array[Dictionary] = []
var context: VBoxContainer
var context_panel: PanelContainer
var context_info: Label
var context_value: Label
var context_bar: ProgressBar
var context_title: Label
var context_key := ""
var events: VBoxContainer
var event_items: Array[Dictionary] = []
var battle_label: Label
var keep_bar: ProgressBar
var night_banner: PanelContainer
var clock_label: Label
var dial: Control
var top: PanelContainer
var resource_panel: PanelContainer
var resource_labels := {}
var squad_label: Label
var squad_window: PanelContainer
var squad_list: VBoxContainer
var squad_summary: Label
var _squad_key := ""
var elite_panel: PanelContainer
var elite_commands: VBoxContainer
var retreat_flag_button: Button
var gate_list: HBoxContainer
var _gate_key := ""
var dock: PanelContainer
var map: Control
var marker: Control
var core_alert: PanelContainer
var restart_button: Button
var _alert_dismissed := false
var management_buttons: Array[Button] = []
var gate_warnings: Dictionary = {}
var gate_cursor := 0
var elites_open := false
var pulse := 0.0
var _clock := 0.0


func _ready() -> void:
	name = "CommandHUD"
	add_to_group("command_hud_3d")
	hud = get_parent()
	roster = get_tree().get_first_node_in_group("mercenary_roster_3d")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = DESIGN.create()
	_style_windows(get_tree().current_scene)
	for child in hud.get_children():
		if child is Control:
			child.theme = theme
	# 성벽·목책·성문 체력 바와 마우스 설명(2026-11-22)
	if hud.get_node_or_null("StructureHealth") == null:
		var health := StructureHealth3D.new()
		hud.add_child(health)
		var hover := hud.get_node_or_null("BuildingHoverInfo")
		if hover != null:
			hud.move_child(health, hover.get_index())
	for path in ["StatusPanel", "BottomBar", "MoraleUI"]:
		hud.get_node(path).hide()
	hud.get_node("TacticalCommandUI3D/TacticalPanel").hide()
	hud.get_node("TacticalCommandUI3D").mouse_filter = Control.MOUSE_FILTER_IGNORE
	for path in ["TavernRecruitmentUI", "InnRosterUI", "DeathLedgerView"]:
		(hud.get_node(path) as Control).z_index = 50
	_ensure_town_builder()
	_ensure_squad_roster()
	_ensure_villager_life()
	_ensure_training_drill()
	_ensure_unit_spacing()
	_ensure_save_game()
	_ensure_unit_command()
	_adopt_build_catalog.call_deferred()
	_build_clock()
	_build_resources()
	_build_night_banner()
	_build_elites()
	_build_context()
	_build_squad_window()
	_build_events()
	_build_navigation()
	core_alert = _panel(self)
	core_alert.add_theme_stylebox_override("panel", _frame(Color("2d151e"), Color("c28b69")))
	var alert_box := _column(core_alert)
	alert_box.add_theme_constant_override("separation", 8)
	var alert_title := _label("성 붕괴 · 방어 실패", alert_box, true)
	alert_title.add_theme_font_size_override("font_size", 18)
	alert_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var alert_text := _label("시간이 멈췄습니다. 전장을 둘러보거나 새 게임을 시작하세요.", alert_box)
	alert_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var alert_row := _row(alert_box)
	alert_row.alignment = BoxContainer.ALIGNMENT_CENTER
	restart_button = _button("새 게임", alert_row, restart_game)
	restart_button.custom_minimum_size = Vector2(120, 34)
	var look_button := _button("전장 보기", alert_row, func(): core_alert.hide(); _alert_dismissed = true)
	look_button.custom_minimum_size = Vector2(120, 34)
	core_alert.hide()
	map = hud.get_node("MiniMap3D")
	map.reparent(self)
	map.draw.connect(_draw_map_selection)
	map.custom_minimum_size = Vector2.ZERO
	marker = Control.new()
	marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	marker.draw.connect(_draw_marker)
	add_child(marker)
	var selection := get_tree().get_first_node_in_group("world_selection")
	if selection != null:
		selection.selection_changed.connect(_building_selected)
	GameTime.phase_changed.connect(_phase_changed)
	WaveManager.wave_triggered.connect(func(index: int, _night: int): _event("%d웨이브 습격" % index, true))
	DeathLedger.record_added.connect(_death_event)
	DeathLedger.record_status_changed.connect(_ghost_event)
	get_viewport().size_changed.connect(_layout)
	GameSettings.display_changed.connect(_layout)   # 옵션의 미니맵 표시 켜기/끄기
	_refresh()


# ── 공통 모양 ──────────────────────────────────────────────

## 나무 테두리 틀(두꺼운 테두리, 거의 각진 모서리).
func _frame(bg: Color = WOOD_DARK, border: Color = WOOD_FRAME) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(2)
	box.set_corner_radius_all(2)
	box.set_content_margin_all(6)
	return box


func _style_windows(node: Node) -> void:
	if node == null:
		return
	if node is Control:
		node.theme = theme
		# 지도 창의 지도 영역 Panel은 그 아래 그린 지도를 가리지 않게 투명하게 둔다.
		if node is Panel and node.get_parent() != null and node.get_parent().name == "MapContainer":
			node.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
		elif (node is Panel or node is PanelContainer) and not node.has_meta("keep_style"):
			node.add_theme_stylebox_override("panel", DESIGN.box(Color(0.075, 0.065, 0.095, 0.96), Color("5d503d")))
	if node is Control or node is CanvasLayer:
		node.process_mode = Node.PROCESS_MODE_ALWAYS
	for child in node.get_children():
		_style_windows(child)


func _label(text: String, parent: Node, gold: bool = false) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if gold:
		label.add_theme_color_override("font_color", DESIGN.GOLD)
	parent.add_child(label)
	return label


func _panel(parent: Node) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _frame())
	parent.add_child(panel)
	return panel


func _column(parent: Node) -> VBoxContainer:
	var column := VBoxContainer.new()
	parent.add_child(column)
	return column


func _row(parent: Node) -> HBoxContainer:
	var row := HBoxContainer.new()
	parent.add_child(row)
	return row


func _button(text: String, parent: Node, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	for state in ["normal", "hover", "pressed", "disabled"]:
		var box := _frame(Color("3a2c1f") if state != "hover" else Color("4a3826"), WOOD_FRAME if state != "hover" else DESIGN.GOLD)
		box.set_content_margin_all(4)
		if state == "pressed":
			box.bg_color = Color("241a12")
		if state == "disabled":
			box.bg_color = Color(0.15, 0.12, 0.1, 0.7)
			box.border_color = Color("4a3a2a")
		button.add_theme_stylebox_override(state, box)
	if callback.is_valid():
		button.pressed.connect(callback)
	parent.add_child(button)
	return button


## 마을 건설 도구(민가·성벽 구간·길·건물 옮기기)를 메인 장면에 하나 둔다.
func _ensure_town_builder() -> void:
	if get_tree().get_first_node_in_group("town_builder_3d") != null or hud.get_parent() == null:
		return
	var builder := TownBuilder3D.new()
	builder.feedback.connect(func(text: String): _event(text, false))
	hud.get_parent().add_child.call_deferred(builder)


func _ensure_squad_roster() -> void:
	if get_tree().get_first_node_in_group("squad_roster_3d") != null or hud.get_parent() == null:
		return
	hud.get_parent().add_child.call_deferred(SquadRoster3D.new())


## 훈련장 연습 병사(2026-11-18, 장식).
func _ensure_training_drill() -> void:
	if get_tree().get_first_node_in_group("training_drill_3d") != null or hud.get_parent() == null:
		return
	hud.get_parent().add_child.call_deferred(TrainingDrill3D.new())


## 작전판(2026-11-19): O 키·독 '작전'. 처음 열 때 만든다.
func toggle_operations_board() -> void:
	var board := OperationsBoard3D.find(get_tree())
	if board == null:
		board = OperationsBoard3D.new()
		board.name = "OperationsBoard3D"
		add_child(board)
	board.toggle()


## 유닛 간격(2026-11-19): 용병·적이 서로 겹치지 않게 밀어낸다.
func _ensure_unit_spacing() -> void:
	if get_tree().get_first_node_in_group(UnitSpacing3D.GROUP) != null or hud.get_parent() == null:
		return
	hud.get_parent().add_child.call_deferred(UnitSpacing3D.new())


## 낮 마을 주민(2026-11-17).
func _ensure_villager_life() -> void:
	if get_tree().get_first_node_in_group("villager_life_3d") != null or hud.get_parent() == null:
		return
	hud.get_parent().add_child.call_deferred(VillagerLife3D.new())


## 저장/불러오기 서비스(아침 자동 저장, ESC 메뉴 저장·불러오기).
func _ensure_save_game() -> void:
	if get_tree().get_first_node_in_group("save_game_3d") != null or hud.get_parent() == null:
		return
	var service := SaveGame3D.new()
	service.saved.connect(func(slot: String): _event("자동 저장" if slot == "auto" else "저장했습니다", false))
	service.loaded.connect(func(_slot: String):
		_event("저장한 게임을 불러왔습니다 · %d일차" % GameTime.get_day_number(), false)
		_refresh())
	hud.get_parent().add_child.call_deferred(service)


# ── 유닛 지휘(UnitCommand3D) ────────────────────────────────

var unit_command: Node = null
var unit_panel: PanelContainer = null
var unit_panel_box: VBoxContainer = null
var _unit_key := ""
var _unit_set_id := ""


func _ensure_unit_command() -> void:
	unit_command = get_tree().get_first_node_in_group("unit_command_3d")
	if unit_command == null and hud.get_parent() != null:
		unit_command = UnitCommand3D.new()
		unit_command.name = "UnitCommand3D"
		hud.get_parent().add_child.call_deferred(unit_command)
	if unit_command != null:
		unit_command.selection_changed.connect(_unit_selection_changed)
	unit_panel = _panel(self)
	unit_panel.name = "UnitPanel"
	var box := _frame(Color(0.09, 0.07, 0.05, 0.95), Color("a07a44"))
	box.set_border_width_all(2)
	box.set_content_margin_all(8)
	unit_panel.add_theme_stylebox_override("panel", box)
	unit_panel_box = _column(unit_panel)
	unit_panel_box.add_theme_constant_override("separation", 4)
	unit_panel.hide()


func _unit_selection_changed() -> void:
	_unit_key = ""
	_refresh_unit_panel()
	# 정예 하나만 골랐으면 그 정예 창(체력·방어 위치)도 띄운다.
	var list: Array = unit_command.alive_selected()
	var id := ""
	if list.size() == 1 and not list[0].has_meta("squad_id") and list[0].get("merc_data") != null:
		id = list[0].merc_data.id
	# 지휘 선택이 비면, 지휘 선택이 띄운 정예 창만 닫는다(초상으로 고른 창은 그대로).
	if id != "" and id != selected_id:
		selected_id = id
		_unit_set_id = id
		_refresh_context()
	elif id == "" and _unit_set_id != "" and selected_id == _unit_set_id:
		selected_id = ""
		_unit_set_id = ""
		_refresh_context()


func _refresh_unit_panel() -> void:
	if unit_panel == null or unit_command == null:
		return
	var list: Array = unit_command.alive_selected() if GameTime.get_phase() == GameTime.Phase.NIGHT else []
	var drafted: int = list.filter(func(u): return u.drafted).size()
	var holding_fire: int = list.filter(func(u): return not u.fire_at_will).size()
	var key := "%d/%d/%d" % [list.size(), drafted, holding_fire]
	if key == _unit_key:
		return
	_unit_key = key
	for child in unit_panel_box.get_children():
		unit_panel_box.remove_child(child)
		child.queue_free()
	unit_panel.visible = not list.is_empty()
	if list.is_empty():
		_layout()
		return
	var elites: int = list.filter(func(u): return not u.has_meta("squad_id")).size()
	var title := _label("선택 %d명  ·  정예 %d · 부대 %d" % [list.size(), elites, list.size() - elites], unit_panel_box, true)
	title.add_theme_font_size_override("font_size", 13)
	var row := _row(unit_panel_box)
	row.add_theme_constant_override("separation", 6)
	var all_drafted := drafted == list.size()
	# 기본은 자동 전투. 버튼 이름은 고정하고 켜짐만 눌린 모양·금색 글씨로 보인다(2026-11-30).
	var draft := _button("자리 고정", row, unit_command.toggle_draft)
	draft.toggle_mode = true
	draft.set_pressed_no_signal(all_drafted)
	if all_drafted:
		draft.add_theme_color_override("font_color", DESIGN.GOLD)
		draft.add_theme_color_override("font_pressed_color", DESIGN.GOLD)
	draft.tooltip_text = "켜짐: 적을 쫓지 않고 지금 자리(또는 명령한 곳)를 지킴 · 끄면 알아서 싸웁니다"
	var fire := _button("알아서 쏘기: 켬" if holding_fire == 0 else "알아서 쏘기: 끔", row, unit_command.toggle_fire)
	fire.tooltip_text = "자리를 지키는 궁수·마법사가 사거리 안의 적을 스스로 쏠지 · 누르면 바뀝니다"
	var back := _button("퇴각", row, func():
		roster.retreat_actors(unit_command.alive_selected())
		unit_command.selection_changed.emit())
	back.tooltip_text = "퇴각 지점(푸른 깃발)으로 물러납니다. 지점이 없으면 거점 광장으로"
	var flag := _button("퇴각 지점 (T)", row, _begin_retreat_pick)
	flag.tooltip_text = "다음에 클릭한 곳을 퇴각 지점으로 정합니다 · 우클릭 취소"
	var hint := _label("우클릭 땅: 이동 · 우클릭 드래그: 한 줄 · 우클릭 적: 공격 · Ctrl+숫자: 부대 저장", unit_panel_box)
	hint.add_theme_font_size_override("font_size", 11)
	hint.add_theme_color_override("font_color", Color("b8a888"))
	_layout()


## 예전 건설 안내(화면 아래 세 줄)는 숨기고 알림 토스트로 대신한다. 건설 목록 창도 나무 틀로 맞춘다.
const BUILD_FEEDBACK_KO := {"Invalid position": "놓을 수 없는 자리입니다", "Not enough Wood": "목재가 부족합니다",
	"Remove mode off": "철거 모드 끔", "Remove mode: click Wall to demolish": "철거 모드: 성벽을 클릭"}

func _adopt_build_catalog() -> void:
	var placement := get_tree().get_first_node_in_group("building_placement")
	if placement == null:
		return
	if placement.has_signal("feedback") and not placement.feedback.is_connected(_on_build_feedback):
		placement.feedback.connect(_on_build_feedback)
	var panel: Control = placement.get("_catalog_panel")
	if panel != null:
		var box := _frame(Color(0.09, 0.07, 0.05, 0.97), Color("a07a44"))
		box.set_border_width_all(3)
		panel.add_theme_stylebox_override("panel", box)


func _on_build_feedback(text: String) -> void:
	if text == GameSettings.text("catalog_select_prompt"):
		return
	if text.ends_with(" built"):
		text = "건설 완료"
	elif text.ends_with(" selected"):
		return
	_event(String(BUILD_FEEDBACK_KO.get(text, text)), false)


func _squads() -> Node:
	return get_tree().get_first_node_in_group("squad_roster_3d")


func _town_builder() -> Node:
	return get_tree().get_first_node_in_group("town_builder_3d")


func begin_move() -> void:
	var builder := _town_builder()
	if builder != null:
		builder.begin("move")


# ── 낮·밤 시계 ─────────────────────────────────────────────

func _build_clock() -> void:
	top = _panel(self)
	var stack := _column(top)
	stack.add_theme_constant_override("separation", 0)
	dial = Control.new()
	dial.custom_minimum_size = Vector2(112, 58)
	if ResourceLoader.exists(DIAL_ART_PATH):
		_dial_art = load(DIAL_ART_PATH)
		dial.custom_minimum_size = Vector2(160, 96)
		dial.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		top.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	dial.mouse_filter = Control.MOUSE_FILTER_PASS
	dial.draw.connect(_draw_dial)
	stack.add_child(dial)
	clock_label = _label("", stack, true)
	clock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if _dial_art != null:
		# 판 배경을 없앴으니 날짜 글씨에는 작은 나무 명판을 깐다
		var plate := _frame()
		plate.content_margin_left = 10; plate.content_margin_right = 10
		plate.content_margin_top = 1; plate.content_margin_bottom = 2
		clock_label.add_theme_stylebox_override("normal", plate)
		clock_label.size_flags_horizontal = Control.SIZE_SHRINK_CENTER


## 한 바퀴(낮+밤)에서 지금 위치. 0 = 아침, 0.5 = 해 질 녘, 1 = 다음 아침.
func cycle_progress() -> float:
	var p := clampf(GameTime.get_phase_progress(), 0.0, 1.0)
	return p * 0.5 if GameTime.get_phase() == GameTime.Phase.DAY else 0.5 + p * 0.5


## 2026-11-13: PixelLab으로 뽑은 청동·나무 반원 시계 판(160x96, 바늘 없음) 위에 바늘만 직접 그린다.
const DIAL_ART_PATH := "res://assets/production/ui/clock_dial.png"
const DIAL_HUB := Vector2(78.5, 77.0)   # 그림 안 바늘 축 위치(px)
const DIAL_REACH := 44.0                # 축에서 눈금 안쪽 끝까지(px)
var _dial_art: Texture2D


func _draw_dial() -> void:
	if _dial_art != null:
		dial.draw_texture(_dial_art, Vector2.ZERO)
		var hub := DIAL_HUB
		var ang := PI + PI * lerpf(0.1, 0.9, cycle_progress())   # 바닥 틀에 눕지 않게 양 끝을 조금 세운다
		var dir := Vector2(cos(ang), sin(ang))
		var end := hub + dir * DIAL_REACH
		dial.draw_line(hub, end, Color("1c0f08"), 5.0)
		dial.draw_line(hub, end, Color("c9973a"), 3.0)
		dial.draw_line(hub + dir * 6.0, end - dir * 2.0, Color("f6e3a1"), 1.0)
		dial.draw_rect(Rect2(end - Vector2(2, 2), Vector2(4, 4)), Color("f6e3a1"))
		# 축 장식을 바늘 위에 다시 덮는다
		dial.draw_texture_rect_region(_dial_art, Rect2(Vector2(68, 66), Vector2(22, 22)), Rect2(Vector2(68, 66), Vector2(22, 22)))
		return
	var r := 44.0
	var c := Vector2(dial.size.x / 2.0, r + 8.0)
	_draw_wedge(c, r, PI, PI * 1.5, DAY_FILL)
	_draw_wedge(c, r, PI * 1.5, TAU, NIGHT_FILL)
	dial.draw_arc(c, r, PI, TAU, 40, WOOD_FRAME, 3.0)
	dial.draw_line(c - Vector2(r, 0), c + Vector2(r, 0), WOOD_FRAME, 3.0)
	dial.draw_line(c, c + Vector2(0, -r), Color(0.1, 0.08, 0.06, 0.8), 2.0)
	dial.draw_texture_rect(SUN, Rect2(c + Vector2(-r * 0.62 - 8, -r * 0.42 - 8), Vector2(16, 16)), false)
	dial.draw_texture_rect(MOON, Rect2(c + Vector2(r * 0.62 - 8, -r * 0.42 - 8), Vector2(16, 16)), false)
	var angle := PI + PI * cycle_progress()
	var tip := c + Vector2(cos(angle), sin(angle)) * (r - 3.0)
	dial.draw_line(c, tip, Color("2a1d12"), 5.0)
	dial.draw_line(c, tip, Color("f4e6c8"), 2.5)
	dial.draw_circle(c, 4.0, Color("f4e6c8"))


func _draw_wedge(c: Vector2, r: float, from: float, to: float, color: Color) -> void:
	var points := PackedVector2Array([c])
	for i in 21:
		var a := lerpf(from, to, i / 20.0)
		points.append(c + Vector2(cos(a), sin(a)) * r)
	dial.draw_colored_polygon(points, color)


# ── 자원 ──────────────────────────────────────────────────

func _build_resources() -> void:
	resource_panel = _panel(self)
	var row := _row(resource_panel)
	row.add_theme_constant_override("separation", 14)
	for entry in RESOURCES:
		var cell := _row(row)
		cell.add_theme_constant_override("separation", 4)
		var icon := TextureRect.new()
		icon.texture = ItemIcons.texture_for(entry[0])
		if icon.texture == null:
			icon.texture = load("res://ui/icons/%s.png" % entry[1])
		icon.custom_minimum_size = Vector2(18, 18)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(icon)
		resource_labels[entry[0]] = _label("0", cell)
	# 민가 수 → 일반병 상한(SquadCapacity). 부대 기능은 아직 없어 상한만 보여 준다.
	var squad := _row(row)
	squad.add_theme_constant_override("separation", 4)
	var house_icon := TextureRect.new()
	house_icon.texture = load("res://ui/icons/dock_house.png")
	house_icon.custom_minimum_size = Vector2(18, 18)
	house_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	house_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	house_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	house_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	squad.add_child(house_icon)
	squad_label = _label("0", squad)
	squad.mouse_filter = Control.MOUSE_FILTER_PASS


func _resource_amount(id: String) -> int:
	if id == "food":
		return hud._food_total() if hud.has_method("_food_total") else VillageResources.get_amount("food")
	if id == "meal":
		return hud._meal_total() if hud.has_method("_meal_total") else 0
	return VillageResources.get_amount(id)


# ── 밤 습격 현황 ──────────────────────────────────────────

func _build_night_banner() -> void:
	night_banner = _panel(self)
	var stack := _column(night_banner)
	battle_label = _label("", stack, true)
	battle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	keep_bar = ProgressBar.new()
	keep_bar.custom_minimum_size = Vector2(0, 8)
	keep_bar.show_percentage = false
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color("c9483d")
	keep_bar.add_theme_stylebox_override("fill", fill)
	var back := StyleBoxFlat.new()
	back.bg_color = Color("3a1f1c")
	keep_bar.add_theme_stylebox_override("background", back)
	stack.add_child(keep_bar)
	# 성문 목록(2026-11-08 사용자: "성문을 여는 기능"): 밤에 마을 성문마다 열기/닫기 한 줄.
	gate_list = _row(stack)
	gate_list.add_theme_constant_override("separation", 4)
	gate_list.alignment = BoxContainer.ALIGNMENT_CENTER


# ── 용병 초상 열 ──────────────────────────────────────────

func _build_elites() -> void:
	elite_panel = _panel(self)
	var stack := _column(elite_panel)
	stack.add_theme_constant_override("separation", 6)
	for i in 5:
		var panel := PanelContainer.new()
		panel.add_theme_stylebox_override("panel", _frame(Color("2a2119"), Color("4a3a2a")))
		stack.add_child(panel)
		var column := _column(panel)
		column.add_theme_constant_override("separation", 2)
		var button := _button("", column, _select_slot.bind(i))
		button.custom_minimum_size = Vector2(44, 44)
		button.expand_icon = true
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		var hp := ProgressBar.new()
		hp.custom_minimum_size = Vector2(44, 5)
		hp.show_percentage = false
		column.add_child(hp)
		# 상태 문구는 화면에 늘어놓지 않고 툴팁으로만 둔다.
		var status := _label("", column)
		status.visible = false
		cards.append({"panel": panel, "button": button, "portrait": button, "hp": hp, "status": status, "id": ""})
	elite_commands = _column(stack)
	for entry in [["집결", TacticalCommandUI.Command.REGROUP, "선택한 정예(없으면 전체)를 클릭한 곳으로 집결 · 우클릭 취소"], ["퇴각", TacticalCommandUI.Command.RETREAT, "전체 용병 퇴각"], ["공격", TacticalCommandUI.Command.FOCUS_TARGET, "누른 뒤 적을 클릭하면 그 적을 집중 공격, 땅을 클릭하면 그곳으로 가며 만나는 적과 싸움 · 우클릭 취소"]]:
		var command_button := _button(entry[0], elite_commands, _global_command.bind(entry[1]))
		command_button.tooltip_text = entry[2]
	# 퇴각 지점은 낮에도 미리 찍어 둘 수 있게 밤 전용 명령 묶음 밖에 둔다.
	retreat_flag_button = _button("퇴각 지점", stack, _begin_retreat_pick)
	retreat_flag_button.tooltip_text = "다음에 클릭한 곳을 퇴각 지점(푸른 깃발)으로 정합니다 · 우클릭 취소 (T)"


# ── 선택 정보 ────────────────────────────────────────────

## 부대 창: 일반병 현황, 부대마다 병력·방어 구역·명령, 정예 부대장 배치.
func _build_squad_window() -> void:
	squad_window = _panel(self)
	squad_window.name = "SquadWindow"
	var box := _frame(Color(0.09, 0.07, 0.05, 0.97), Color("a07a44"))
	box.set_border_width_all(3)
	box.set_content_margin_all(10)
	squad_window.add_theme_stylebox_override("panel", box)
	var column := _column(squad_window)
	column.add_theme_constant_override("separation", 6)
	var head := _row(column)
	var title := _label("부대 편성", head, true)
	title.add_theme_font_size_override("font_size", 16)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var close := _button("X", head, toggle_squad_window)
	close.custom_minimum_size = Vector2(24, 24)
	squad_summary = _label("", column)
	squad_summary.add_theme_font_size_override("font_size", 12)
	squad_summary.add_theme_color_override("font_color", Color("b8a888"))
	squad_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var scroll := ScrollContainer.new()
	scroll.name = "SquadScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	squad_list = _column(scroll)
	squad_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	squad_list.add_theme_constant_override("separation", 8)
	squad_window.hide()


func toggle_squad_window() -> void:
	squad_window.visible = not squad_window.visible
	_squad_key = ""
	_refresh_squads()
	_layout()


func _refresh_squads() -> void:
	var roster := _squads()
	if roster == null or squad_window == null:
		return
	var led: int = roster.squads.filter(func(q): return q.elite_id != "").size()
	var bench: int = roster.bench_list().size()
	squad_summary.text = "일반병 %d명 / 상한 %d명 (민가 %d채)  ·  부대 %d개 · 부대장 %d명 · 정예 %d/%d%s" % [roster.total_soldiers(), SquadCapacity.soldier_cap(get_tree()), SquadCapacity.house_count(get_tree()), roster.squads.size(), led, roster.elite_list().size(), SquadRoster3D.ELITE_SLOTS, ("  ·  대기 %d명(부대가 모자람)" % bench) if bench > 0 else ""]
	var night := GameTime.get_phase() == GameTime.Phase.NIGHT
	var key := "%s/%s/%s/%s" % [night, roster.available_elites().map(func(m): return m.id), JSON.stringify(roster.squads.map(func(q): return [q.id, q.soldiers, q.zone, q.elite_id, roster.get_actors(q.id).size()])), JSON.stringify(roster.elite_list().map(func(m): return m.id))]
	if key == _squad_key or not squad_window.visible:
		return
	_squad_key = key
	for child in squad_list.get_children():
		squad_list.remove_child(child)
		child.queue_free()
	var info := _label("정예는 개별 출전 · 부대장은 병사를 강화합니다\n부대장이 없어도 부대를 지휘할 수 있습니다", squad_list)
	info.name = "SquadHelp"
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_theme_font_size_override("font_size", 12)
	var elite_names: Array = roster.elite_list().map(func(m): return m.display_name)
	var bench_names: Array = roster.bench_list().map(func(m): return m.display_name)
	var elite_line := _label("개별 출전 정예 %d/%d: %s" % [elite_names.size(), SquadRoster3D.ELITE_SLOTS, ", ".join(elite_names) if not elite_names.is_empty() else "없음"], squad_list)
	elite_line.name = "EliteRoster"
	elite_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var bench_line := _label("대기 용병: %s" % [", ".join(bench_names) if not bench_names.is_empty() else "없음"], squad_list)
	bench_line.name = "BenchRoster"
	bench_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var phase_hint := _label("밤에는 편성을 볼 수 있고, 부대장 변경은 낮에 가능합니다." if night else "낮에 각 부대의 부대장을 선택하세요.", squad_list)
	phase_hint.name = "SquadPhaseHint"
	phase_hint.add_theme_font_size_override("font_size", 12)
	for s in roster.squads:
		var card := PanelContainer.new()
		card.name = "SquadCard_" + str(s.id)
		card.add_theme_stylebox_override("panel", _frame(Color("2a2119"), Color("4a3a2a")))
		squad_list.add_child(card)
		var col := _column(card)
		var line := _row(col)
		var leader: String = roster.leader_name(s)
		var name_label := _label(s.name + ("  · 부대장 " + leader if leader != "" else "  · 부대장 없음"), line, true)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_label("병사 %d / %d" % [s.soldiers, roster.squad_size()], line)
		if night:
			_label("출전 %d명" % roster.get_actors(s.id).size(), line)
		if leader != "":
			var bonus: Dictionary = roster.leader_bonus(s)
			_label("부대장 효과: 병사 체력 +%d%% · 공격 +%d" % [roundi((float(bonus.hp_mult) - 1.0) * 100.0), int(bonus.attack)], col)
			var tactic_line := _label(SquadTactics3D.describe(roster._elite_data(s.elite_id)), col)
			tactic_line.add_theme_font_size_override("font_size", 12)
		if night:
			var orders := _row(col)
			_button("집결", orders, roster.command_squad.bind(s.id, false))
			_button("퇴각", orders, roster.command_squad.bind(s.id, true))
		else:
			_squad_leader_picker(roster, s, col)
	if roster.squads.is_empty():
		_label("민가를 지으면 일반병이 %d명씩 부대로 모입니다." % roster.squad_size(), squad_list)
	# 2026-11-18: 부대 상한·훈련장·마을 규모
	var cap_line := _label("부대 %d / %d · 부대당 %d명 (훈련장 Lv.%d) · 일반병 최대 %d" % [roster.squads.size(), TrainingGround3D.MAX_SQUADS, roster.squad_size(),
		TrainingGround3D.level_of(TrainingGround3D.find(get_tree())), TrainingGround3D.soldier_limit(get_tree())], squad_list)
	cap_line.add_theme_font_size_override("font_size", 12)
	var scale_line := _label(TownScale3D.describe(get_tree()) + " · 규모가 오르면 주점에 고등급 정예가 더 자주 옵니다", squad_list)
	scale_line.add_theme_font_size_override("font_size", 12)


## 낮: 용병을 부대장으로 넣거나 내린다(2026-11-17: 정예 5명 밖 용병이 부대장, 다른 용병으로 바꿀 수도 있다).
func _squad_leader_picker(roster: Node, s: Dictionary, col: Node) -> void:
	var row := _row(col)
	_label("부대장", row)
	var pick := OptionButton.new()
	pick.name = "LeaderPick"
	pick.add_theme_font_size_override("font_size", 12)
	pick.add_item("없음")
	pick.set_item_metadata(0, "")
	var current: String = s.elite_id
	var choices: Array = roster.available_elites()
	if current != "":
		var m: MercenaryData = MercenaryRoster.get_mercenary(current)
		if m != null:
			choices.push_front(m)
	for m in choices:
		var role: String = roster.role_of(m.id)
		pick.add_item("%s (%s · %s)%s" % [m.display_name, MercCandidates.GRADE_NAMES.get(str(m.get_meta("grade", "common")), "일반"), m.get_class_name_ko(), {"elite": " · 정예", "bench": " · 대기"}.get(role, "")])
		pick.set_item_metadata(pick.item_count - 1, m.id)
		if m.id == current:
			pick.select(pick.item_count - 1)
	pick.disabled = choices.is_empty()
	pick.tooltip_text = "용병을 부대장으로 넣으면 부대 병사가 강해집니다(등급이 높을수록, 주점 업그레이드로 더). 정예를 넣으면 대기 용병이 정예 자리로 올라갑니다." if not choices.is_empty() else "넣을 용병이 없습니다"
	row.add_child(pick)
	pick.item_selected.connect(func(index: int):
		var id: String = pick.get_item_metadata(index)
		if id == "":
			roster.clear_elite(s.id)
		else:
			roster.assign_elite(s.id, id)
		_squad_key = ""
		_refresh_squads())


func _build_context() -> void:
	context_panel = _panel(self)
	context_panel.name = "SelectionWindow"
	var box := _frame(Color(0.09, 0.07, 0.05, 0.97), Color("a07a44"))
	box.set_border_width_all(3)
	box.set_content_margin_all(10)
	context_panel.add_theme_stylebox_override("panel", box)
	context = _column(context_panel)
	context.add_theme_constant_override("separation", 6)


# ── 알림 ──────────────────────────────────────────────────

func _build_events() -> void:
	events = VBoxContainer.new()
	events.mouse_filter = Control.MOUSE_FILTER_IGNORE
	events.alignment = BoxContainer.ALIGNMENT_BEGIN
	add_child(events)
	for i in 3:
		var label := _label("", events)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_color_override("font_outline_color", Color(0.05, 0.04, 0.03))
		label.add_theme_constant_override("outline_size", 5)
		label.hide()


# ── 기능 버튼 줄 ──────────────────────────────────────────

## hud.gd가 언어 변경 때 다시 부른다.
func _build_navigation() -> void:
	if dock != null:
		dock.queue_free()
	management_buttons.clear()
	dock = _panel(self)
	var row := _row(dock)
	row.add_theme_constant_override("separation", 4)
	# [이름, 단축키, 아이콘(ui/icons/dock_*.png), 동작]. 글자 대신 픽셀 아이콘, 이름은 툴팁.
	var entries := [
		["건설", "B", "build", _send_action.bind("build")],
		["옮기기", "G", "move", begin_move],
		["고용", "", "recruit", func(): TavernInteriorUI.open_in(get_tree())],
		["여관", "", "inn", _open_management.bind("inn_roster_ui")],
		["생산", "", "production", _open_management.bind("village_supply_ui")],
		["원정", "P", "expedition", _send_action.bind("dungeon_prep")],
		["지도", "M", "map", _send_action.bind("world_map")],
		["기록", "L", "ledger", _send_action.bind("death_ledger")],
		["용병", "Tab", "mercenary", toggle_elites],
		["부대 편성", "U", "squad", toggle_squad_window],
		["작전", "O", "ops", toggle_operations_board],
		["메뉴", "Esc", "menu", _send_action.bind("ui_cancel")],
	]
	for entry in entries:
		var button := _button("", row, entry[3])
		button.name = "Dock_" + entry[2]
		button.icon = load("res://ui/icons/dock_%s.png" % entry[2])
		button.expand_icon = true
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		button.add_theme_color_override("icon_disabled_color", Color(1, 1, 1, 0.3))
		button.custom_minimum_size = Vector2(44, 44)
		button.set_meta("label", entry[0] + ("  (%s)" % entry[1] if entry[1] != "" else ""))
		button.tooltip_text = button.get_meta("label")
		if entry[0] in ["고용", "여관", "생산"]:
			management_buttons.append(button)


func _send_action(action: String) -> void:
	if hud.has_method("_send_action"):
		hud._send_action(action)


func _open_management(group_name: String) -> void:
	var window := get_tree().get_first_node_in_group(group_name)
	if window != null:
		window.open()


func toggle_elites() -> void:
	elites_open = not elites_open
	_layout()


func elites_visible() -> bool:
	return elites_open or GameTime.get_phase() == GameTime.Phase.NIGHT


func _town_gates() -> Array:
	var out: Array = get_tree().get_nodes_in_group("gates_3d").filter(func(g): return is_instance_valid(g) and g.get("passage_size") != null)
	var order := {"west": 0, "north": 1, "east": 2, "south": 3}
	out.sort_custom(func(a, b): return order.get(a.get_direction(), 9) < order.get(b.get_direction(), 9))
	return out


func _refresh_gate_list(night: bool) -> void:
	if gate_list == null:
		return
	var gates := _town_gates() if night else []
	var key := ",".join(gates.map(func(g): return "%s%d" % [g.get_direction(), g.state]))
	if key == _gate_key:
		return
	_gate_key = key
	for child in gate_list.get_children():
		gate_list.remove_child(child)
		child.queue_free()
	if gates.is_empty():
		return
	for g in gates:
		var gate: Node = g
		var name_ko := _gate_name(gate.get_direction())
		var b: Button
		if gate.is_breached():
			b = _button(name_ko + " 파괴", gate_list, select_gate.bind(gate))
			b.disabled = true
		else:
			b = _button(name_ko + (" 닫기" if gate.is_open() else " 열기"), gate_list, func(): gate.set_open(not gate.is_open()))
			b.tooltip_text = "%s: 지금 %s. 눌러서 %s" % [name_ko, "열림" if gate.is_open() else "닫힘", "닫기" if gate.is_open() else "열기"]
		b.add_theme_font_size_override("font_size", 11)


## 밤에 성문을 골라 창(열기/닫기)을 띄운다. 유닛 지휘가 좌클릭을 쓰므로 밤 성문 선택은 이 경로로 온다.
func select_gate(gate: Node) -> void:
	if not is_instance_valid(gate):
		return
	selected_id = ""
	selected_building = gate
	_refresh_context()


func _cycle_gate() -> void:
	var gates := get_tree().get_nodes_in_group("gates_3d")
	if gates.is_empty():
		return
	selected_id = ""
	selected_building = gates[gate_cursor % gates.size()]
	gate_cursor += 1
	_refresh_context()


# ── 배치 ──────────────────────────────────────────────────

func _layout() -> void:
	var size := get_viewport_rect().size
	var night := GameTime.get_phase() == GameTime.Phase.NIGHT
	top.position = Vector2(12, 10)
	top.size = Vector2.ZERO
	resource_panel.size = Vector2.ZERO
	resource_panel.position = Vector2(size.x - resource_panel.get_combined_minimum_size().x - 12, 10)
	night_banner.visible = true
	night_banner.size = Vector2(320, 0)
	night_banner.position = Vector2((size.x - 320) / 2.0, 10)
	map.visible = night and GameSettings.show_minimap
	map.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	map.position = Vector2(size.x - 182, 56)
	map.size = Vector2(170, 136)
	events.position = Vector2((size.x - 360) / 2.0, 10 + night_banner.get_combined_minimum_size().y + 8)
	events.size = Vector2(360, 0)
	dock.size = Vector2.ZERO
	var dock_size := dock.get_combined_minimum_size()
	dock.position = Vector2((size.x - dock_size.x) / 2.0, size.y - dock_size.y - 10)
	elite_panel.visible = elites_visible()
	elite_commands.visible = night
	elite_panel.size = Vector2.ZERO
	elite_panel.position = Vector2(12, top.position.y + top.get_combined_minimum_size().y + 10)
	context_panel.size = Vector2(236, 0)
	if elite_panel.visible:
		context_panel.position = Vector2(elite_panel.position.x + elite_panel.get_combined_minimum_size().x + 8, elite_panel.position.y)
	else:
		context_panel.position = Vector2(12, dock.position.y - context_panel.get_combined_minimum_size().y - 10)
	squad_window.size = Vector2(minf(480.0, size.x - 24.0), minf(580.0, size.y - 100.0))
	squad_window.position = Vector2(size.x - squad_window.size.x - 12, 56)
	if unit_panel != null:
		unit_panel.visible = unit_panel.visible and night
		unit_panel.size = Vector2.ZERO
		var unit_size := unit_panel.get_combined_minimum_size()
		unit_panel.position = Vector2((size.x - unit_size.x) / 2.0, dock.position.y - unit_size.y - 8)
	core_alert.position = Vector2((size.x - 600) / 2, 120)
	core_alert.size = Vector2(600, 0)
	for hint in ["InteractLabel", "BuildLabel", "FeedbackLabel"]:
		var label := hud.get_node(hint) as Control
		label.offset_top -= 60 if not label.has_meta("command_layout") else 0
		label.offset_bottom -= 60 if not label.has_meta("command_layout") else 0
		label.set_meta("command_layout", true)


# ── 갱신 ──────────────────────────────────────────────────

func _process(delta: float) -> void:
	pulse += delta
	_clock += delta
	marker.queue_redraw()
	if pulse >= 0.2:
		pulse = 0.0
		_refresh()


## 2026-11-18 마을 규모 단계가 바뀌면 알린다(-1 = 아직 모름, 첫 확인은 조용히).
var _town_tier := -1


func _check_town_tier() -> void:
	var t := TownScale3D.tier(get_tree())
	if _town_tier >= 0 and t != _town_tier:
		_event("마을 규모: %s %s" % [TownScale3D.tier_name(t), "· 주점에 고등급 정예가 더 자주 옵니다" if t > _town_tier else "(민가가 무너져 줄었습니다)"], t < _town_tier)
	_town_tier = t


func _refresh() -> void:
	_check_town_tier()
	var night := GameTime.get_phase() == GameTime.Phase.NIGHT
	clock_label.text = "%d일차" % GameTime.get_day_number()
	clock_label.tooltip_text = "%s · %d초 남음" % ["밤" if night else "낮", int(GameTime.get_phase_duration() - GameTime.get_phase_elapsed())]
	dial.tooltip_text = clock_label.tooltip_text
	dial.queue_redraw()
	_refresh_unit_panel()
	_refresh_gate_list(night)
	for id in resource_labels:
		resource_labels[id].text = str(_resource_amount(id))
	var houses := SquadCapacity.house_count(get_tree())
	squad_label.text = str(SquadCapacity.soldier_cap(get_tree()))
	squad_label.get_parent().tooltip_text = "민가 %d채 · 일반병 상한 %d명
민가 1채당 %d명 · U키로 부대 편성" % [houses, houses * SquadCapacity.SOLDIERS_PER_HOUSE, SquadCapacity.SOLDIERS_PER_HOUSE]
	_refresh_battle(night)
	_refresh_cards()
	var key := _context_signature()
	if context_key != key:
		_refresh_context()
	if is_instance_valid(context_bar):
		var value := 0
		var maximum := 1
		if not selected_id.is_empty():
			var merc: MercenaryData = roster.get_mercenary(selected_id)
			if merc != null:
				var actor: Node = roster.get_actor(selected_id)
				value = actor.current_hp if is_instance_valid(actor) else (merc.max_hp if merc.alive else 0)
				maximum = merc.max_hp
		elif is_instance_valid(selected_building):
			context_info.text = "내구도"
			value = selected_building.current_hp
			maximum = selected_building.max_hp
		context_bar.max_value = maximum
		context_bar.value = value
		context_value.text = "%d / %d" % [value, maximum]
	for button in management_buttons:
		button.disabled = night
		button.tooltip_text = String(button.get_meta("label", "")) + (" · 낮에만" if night else "")
	for path in ["BuildLabel", "FeedbackLabel"]:
		(hud.get_node(path) as Control).visible = false
	_refresh_toasts()
	_refresh_squads()
	_layout()


func _refresh_battle(night: bool) -> void:
	var gates := get_tree().get_nodes_in_group("gates_3d")
	if not night:
		gate_warnings.clear()
	var weakest: Node = null
	for gate in gates:
		if not gate.breached.is_connected(_gate_breached):
			gate.breached.connect(_gate_breached)
		# 2026-11-21 긴박감: 성문 체력이 75·50·25%를 지날 때마다 알린다(전에는 30% 한 번).
		var ratio := float(gate.current_hp) / maxf(gate.max_hp, 1)
		var band := 3 if ratio < 0.25 else (2 if ratio < 0.5 else (1 if ratio < 0.75 else 0))
		if band > int(gate_warnings.get(gate.get_instance_id(), 0)):
			gate_warnings[gate.get_instance_id()] = band
			_event("%s %s (%d%%)" % [_gate_name(gate.get_direction()), ["", "공격받는 중", "흔들린다", "곧 뚫린다!"][band], int(ratio * 100.0)], true)
		if weakest == null or float(gate.current_hp) / maxf(gate.max_hp, 1) < float(weakest.current_hp) / maxf(weakest.max_hp, 1):
			weakest = gate
	var parts: Array[String] = ["%d웨이브" % maxi(1, WaveManager.get_wave_index()), "적 %d" % get_tree().get_nodes_in_group("enemies_3d").size()]
	# 2026-11-21 고비·새벽: "2/3차 · 다음 습격 0:12(대기 14)" / "새벽까지 1:05"
	var spawner := get_tree().get_first_node_in_group("first_encounter_spawner_3d")
	if night and spawner != null and spawner.has_method("surge_status"):
		var ss: Dictionary = spawner.surge_status()
		if int(ss.total) > 0:
			parts.append("%d/%d차" % [int(ss.surge), int(ss.total)])
			if float(ss.next_in) >= 0.0:
				parts.append("다음 습격 %d:%02d (대기 %d)" % [int(ss.next_in) / 60, int(ss.next_in) % 60, int(ss.waiting)])
	if night:
		var left := maxf(0.0, GameTime.get_phase_duration() - GameTime.get_phase_elapsed())
		parts.append("새벽까지 %d:%02d" % [int(left) / 60, int(left) % 60])
	if weakest != null and weakest.current_hp < weakest.max_hp:
		parts.append("%s %d%%" % [_gate_name(weakest.get_direction()), int(100.0 * weakest.current_hp / maxf(weakest.max_hp, 1))])
	var core := _defense_core()
	if core != null:
		if not core.defense_failed.is_connected(_core_failed):
			core.defense_failed.connect(_core_failed)
		parts.append("거점 %d/%d" % [core.current_hp, core.max_hp])
		keep_bar.max_value = core.max_hp
		keep_bar.value = core.current_hp
		core_alert.visible = not core.alive and not _alert_dismissed
	if not night:
		parts = _tonight_preview()
	battle_label.text = "  ·  ".join(parts)


## 낮: 오늘 밤 습격 예고(Thronefall처럼 방향과 수를 미리 보여 준다).
func _tonight_preview() -> Array[String]:
	var out: Array[String] = []
	var wave_mgr := get_tree().root.get_node_or_null("WaveManager")
	var spawner := hud.get_parent().get_node_or_null("FirstEncounterSpawner3D") if hud.get_parent() != null else null
	if wave_mgr == null or spawner == null or not spawner.has_method("wave_plan"):
		return ["낮 · 마을 운영"]
	if wave_mgr.get_nights_until_wave() > 1:
		out.append("오늘 밤 습격 없음")
		return out
	var next: int = wave_mgr.get_wave_index() + 1
	var counts := {}
	var strong := 0
	for entry in spawner.wave_plan(next):
		counts[entry.dir] = int(counts.get(entry.dir, 0)) + 1
		if entry.tier != "common":
			strong += 1
	out.append("오늘 밤 %d웨이브" % next)
	for dir in counts:
		out.append("%s %d" % [{"west": "서쪽", "north": "북쪽", "east": "동쪽", "south": "남쪽"}.get(dir, dir), counts[dir]])
	if strong > 0:
		out.append("강적 %d" % strong)
	return out


func _refresh_cards() -> void:
	if not is_instance_valid(roster):
		return
	# 2026-11-17: 초상 줄은 정예 5명만(부대장·대기 용병은 부대 창에서 본다). 부대 편성이 없으면 전원.
	var squad_roster := _squads()
	var mercs: Array = squad_roster.elite_list() if squad_roster != null else roster.get_mercenaries()
	for i in cards.size():
		var card := cards[i]
		card.panel.visible = i < mercs.size()
		if i >= mercs.size():
			card.id = ""
			card.button.disabled = true
			card.button.icon = null
			card.button.set_meta("look", "")
			card.hp.value = 0
			continue
		var merc: MercenaryData = mercs[i]
		card.id = merc.id
		card.button.disabled = false
		var actor: Node = roster.get_actor(merc.id)
		card.hp.max_value = merc.max_hp
		card.hp.value = actor.current_hp if is_instance_valid(actor) else (merc.max_hp if merc.alive else 0)
		card.status.text = STATES[actor.get_state()] if is_instance_valid(actor) else ("출전 대기" if merc.alive else "전사")
		card.button.tooltip_text = "%d. %s  Lv.%d\nHP %d / %d · %s\nAlt+%d" % [i + 1, merc.display_name, merc.level, int(card.hp.value), merc.max_hp, card.status.text, i + 1]
		card.panel.add_theme_stylebox_override("panel", _frame(Color("2a2119"), DESIGN.GOLD if selected_id == merc.id else Color("4a3a2a")))
		var look: String = actor._vfx_look if is_instance_valid(actor) else MercSprite3D.look_for(merc.id)
		if card.button.get_meta("look", "") != look:
			var atlas := AtlasTexture.new()
			atlas.atlas = load(MercSprite3D.sheet_path(look))
			atlas.region = MercSprite3D.portrait_region(atlas.atlas)
			card.button.icon = atlas
			card.button.set_meta("look", look)
	if mercs.is_empty():
		cards[0].panel.visible = false


func _select_slot(index: int) -> void:
	selected_id = cards[index].id
	selected_building = null
	_refresh_context()
	# 밤에는 초상을 눌러도 지휘 선택이 된다(Shift 없이 하나만).
	var actor: Node = roster.get_actor(selected_id) if is_instance_valid(roster) else null
	if unit_command != null and is_instance_valid(actor) and GameTime.get_phase() == GameTime.Phase.NIGHT:
		unit_command.select([actor])


## 2026-11-22 성벽·목책 클릭(StructureHealth3D): 수리·업그레이드 창을 연다.
func select_structure(node: Node3D) -> void:
	if node == null or not is_instance_valid(node):
		return
	selected_id = ""
	selected_building = node
	_refresh_context()


func _building_selected(target: Node) -> void:
	selected_id = ""
	selected_building = target.get_parent() if is_instance_valid(target) else null
	_refresh_context()


## 무언가를 골랐을 때만 별도 창을 띄운다(제목 줄 + 닫기, 체력 바, 명령, 방어 위치 나침반).
## 지원되지 않는 기능 버튼은 두지 않는다.
func _refresh_context() -> void:
	context_key = _context_signature()
	# 창 내용이 바뀌면 높이도 바뀐다: 다음 프레임에 위치를 다시 잡는다(독 위로).
	call_deferred("_layout")
	context_info = null
	context_bar = null
	context_title = null
	for child in context.get_children():
		context.remove_child(child)
		child.queue_free()
	context_panel.visible = false
	if not selected_id.is_empty() and is_instance_valid(roster):
		var merc: MercenaryData = roster.get_mercenary(selected_id)
		if merc == null:
			selected_id = ""
			return
		context_panel.visible = true
		var actor: Node = roster.get_actor(selected_id)
		var look: String = actor._vfx_look if is_instance_valid(actor) else MercSprite3D.look_for(merc.id)
		var portrait := AtlasTexture.new()
		portrait.atlas = load(MercSprite3D.sheet_path(look))
		portrait.region = MercSprite3D.portrait_region(portrait.atlas)
		_window_header(merc.display_name, "Lv.%d · %s %s" % [merc.level, MercCandidates.GRADE_NAMES.get(merc.get_meta("grade", ""), ""), merc.get_class_name_ko()], portrait)
		_window_bar(Color("5fae4f"))
		context_info.text = "HP"
		if is_instance_valid(actor):
			_section("명령")
			var row := _row(context)
			row.add_theme_constant_override("separation", 6)
			for entry in [["집결", false], ["퇴각", true]]:
				var b := _button(entry[0], row, _individual_command.bind(entry[1]))
				b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_rune_section(merc)
	elif is_instance_valid(selected_building) and selected_building is WatchTower3D:
		context_panel.visible = true
		_tower_window(selected_building)
	elif is_instance_valid(selected_building) and (selected_building is Gate3D or selected_building.has_method("get_core_type")):
		context_panel.visible = true
		if selected_building is Gate3D:
			_window_header(_gate_name(selected_building.get_direction()), "파괴됨" if selected_building.is_breached() else ("열림" if selected_building.is_open() else "닫힘"), null)
			_window_bar(Color("c9a24a"))
			if not selected_building.is_breached():
				var toggle := _button("열기 / 닫기", context, _toggle_gate)
				toggle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_repair_section()
		else:
			var level := CoreUpgrades.level_of(selected_building) if CoreUpgrades.supports(selected_building) else 1
			_window_header(selected_building.get_building_label(), "Lv.%d" % level, null)
			if selected_building.get_core_type() == "keep":
				_window_bar(Color("c9483d"))
				# 2026-11-25 영주 저택 기능: 왕국 서신(KingdomLettersUI3D).
				_section("왕국 서신")
				var letters := KingdomLetters.service(get_tree())
				var unread := letters.unread_count()
				var note := "첫 서신 — 신원 밝히기" if letters.needs_intro() else ("새 답신 %d통" % unread if unread > 0 else "왕실 신뢰 %d" % letters.trust)
				var mail := _button("서신 쓰기 · 읽기  ·  %s" % note, context, func(): KingdomLettersUI3D.open_in(get_tree()))
				mail.name = "KingdomLettersButton"
				mail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			if CoreUpgrades.supports(selected_building):
				_section("업그레이드")
				var effect := _label(CoreUpgrades.EFFECTS.get(selected_building.get_core_type(), ""), context)
				effect.add_theme_font_size_override("font_size", 12)
				var cost := CoreUpgrades.next_cost(selected_building)
				var reason := CoreUpgrades.block_reason(selected_building)
				var up := _button("최고 레벨" if cost.is_empty() else "Lv.%d로  ·  %s" % [level + 1, TownBuilder3D.cost_text(cost)], context, _upgrade_selected)
				up.disabled = reason != ""
				up.tooltip_text = reason
				up.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_repair_section()
	elif is_instance_valid(selected_building) and selected_building.has_meta("work_site"):
		context_panel.visible = true
		_quarry_window(selected_building)
	elif is_instance_valid(selected_building) and selected_building is Farm3D:
		context_panel.visible = true
		_farm_window(selected_building)
	elif TrainingGround3D.is_ground(selected_building):
		context_panel.visible = true
		_training_window(selected_building)
	elif EngineerWorks3D.is_engineer(selected_building):
		context_panel.visible = true
		_engineer_window(selected_building)
	elif Runes3D.is_smith(selected_building):
		context_panel.visible = true
		_runesmith_window(selected_building)
	elif is_instance_valid(selected_building) and (SiegeTarget3D.is_target(selected_building) or SiegeTarget3D.is_destroyed(selected_building)):
		# 생산 건물 등: 상태와 수리
		context_panel.visible = true
		var kind := String(selected_building.get_script().resource_path.get_file().trim_suffix("_3d.gd")) if selected_building.get_script() != null else ""
		var names := {"lumberyard": "벌목장", "quarry": "광산", "farm": "농장"}
		if selected_building.is_in_group(SiegeTarget3D.WALL_SEGMENT_GROUP):
			var wall_name := "돌 성벽"
			if SiegeTarget3D.can_upgrade_wall(selected_building):
				wall_name = "목책" if SiegeTarget3D.can_reinforce(selected_building) else "강화 목책"
			_window_header(wall_name, "무너짐" if SiegeTarget3D.is_destroyed(selected_building) else "체력 %d/%d" % [SiegeTarget3D.current_hp(selected_building), SiegeTarget3D.max_hp(selected_building)], null)
			if SiegeTarget3D.can_upgrade_wall(selected_building):
				_section("업그레이드")
				var night := GameTime.get_phase() != GameTime.Phase.DAY
				if SiegeTarget3D.can_reinforce(selected_building):
					var rblock := "낮에만 업그레이드" if night else SiegeTarget3D.reinforce_block(selected_building)
					var rup := _button("강화 목책으로 (체력 %d)  ·  %s" % [SiegeTarget3D.REINFORCED_WALL_HP, TownBuilder3D.cost_text(SiegeTarget3D.REINFORCE_COST)], context, _reinforce_wall_selected)
					rup.name = "WallReinforceButton"
					rup.disabled = rblock != ""
					rup.tooltip_text = rblock
					rup.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				var block := "낮에만 업그레이드" if night else SiegeTarget3D.wall_upgrade_block(selected_building)
				var up := _button("돌 성벽으로 (체력 %d)  ·  %s" % [SiegeTarget3D.WALL_SEGMENT_HP, TownBuilder3D.cost_text(SiegeTarget3D.WALL_UPGRADE_COST)], context, _upgrade_wall_selected)
				up.name = "WallUpgradeButton"
				up.disabled = block != ""
				up.tooltip_text = block
				up.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		elif selected_building.is_in_group(TorchPost3D.GROUP):
			_window_header("횃불대", "꺼짐 · 다시 세우면 밤에 켜집니다" if SiegeTarget3D.is_destroyed(selected_building) \
				else "밤에 둘레 %d칸을 밝힘 · 체력 %d/%d" % [int(TorchPost3D.LIGHT_RADIUS), SiegeTarget3D.current_hp(selected_building), SiegeTarget3D.max_hp(selected_building)], null)
		else:
			_window_header(names.get(kind, String(selected_building.name)), "무너짐 · 생산 멈춤" if SiegeTarget3D.is_destroyed(selected_building) else "가동 중", null)
		_repair_section()


## 건축 길드(2026-11-17, 옛 공병소): 레벨과 업그레이드(Lv.2 강화 목책, Lv.3 돌 성벽), 수리.
func _engineer_window(works: Node3D) -> void:
	var level := EngineerWorks3D.level_of(works)
	_window_header(EngineerWorks3D.NAME, "무너짐" if SiegeTarget3D.is_destroyed(works) else "Lv.%d" % level, null)
	var now := _label("강화 목책: %s\n돌 성벽: %s" % [
		"가능" if EngineerWorks3D.reinforce_block(get_tree()) == "" else EngineerWorks3D.reinforce_block(get_tree()),
		"가능" if EngineerWorks3D.stone_unlocked(get_tree()) else EngineerWorks3D.stone_block(get_tree())], context)
	now.add_theme_font_size_override("font_size", 12)
	_section("업그레이드")
	var cost := EngineerWorks3D.next_cost(works)
	if not cost.is_empty():
		var effect := _label(EngineerWorks3D.EFFECTS.get(level + 1, ""), context)
		effect.add_theme_font_size_override("font_size", 12)
	var block := EngineerWorks3D.upgrade_block(works)
	if block == "" and GameTime.get_phase() != GameTime.Phase.DAY:
		block = "낮에만 업그레이드"
	var up := _button("최고 레벨" if cost.is_empty() else "Lv.%d로  ·  %s" % [level + 1, TownBuilder3D.cost_text(cost)], context, _upgrade_engineer_selected)
	up.name = "EngineerUpgradeButton"
	up.disabled = block != ""
	up.tooltip_text = block
	up.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_repair_section()


## 훈련장(2026-11-18): 부대당 인원 업그레이드.
func _training_window(ground: Node3D) -> void:
	var level := TrainingGround3D.level_of(ground)
	_window_header(TrainingGround3D.NAME, "무너짐" if SiegeTarget3D.is_destroyed(ground) else "Lv.%d" % level, null)
	var now := _label("부대당 %d명 · 최대 %d개 부대 · 일반병 최대 %d" % [TrainingGround3D.squad_size(get_tree()), TrainingGround3D.MAX_SQUADS, TrainingGround3D.soldier_limit(get_tree())], context)
	now.add_theme_font_size_override("font_size", 12)
	_section("업그레이드")
	var cost := TrainingGround3D.next_cost(ground)
	if not cost.is_empty():
		var effect := _label("부대당 %d명 → %d명" % [TrainingGround3D.SQUAD_SIZES[level], TrainingGround3D.SQUAD_SIZES[level + 1]], context)
		effect.add_theme_font_size_override("font_size", 12)
	var block := TrainingGround3D.upgrade_block(ground)
	if block == "" and GameTime.get_phase() != GameTime.Phase.DAY:
		block = "낮에만 업그레이드"
	var up := _button("최고 레벨" if cost.is_empty() else "Lv.%d로  ·  %s" % [level + 1, TownBuilder3D.cost_text(cost)], context, _upgrade_training_selected)
	up.name = "TrainingUpgradeButton"
	up.disabled = block != ""
	up.tooltip_text = block
	up.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_repair_section()


## 2026-11-18 룬: 용병 창의 룬 슬롯. 낀 룬을 누르면 뺀다, 빈 슬롯엔 가진 룬을 고른다. 정예 2칸(에픽·레전더리 3칸), 부대장 1칸.
func _rune_section(merc: MercenaryData) -> void:
	var squads := _squads()
	var is_leader: bool = squads != null and squads.role_of(merc.id) == "leader"
	var slots := Runes3D.slot_count(merc, is_leader)
	var list := Runes3D.equipped(merc)
	_section("룬 (%d/%d칸%s)" % [list.size(), slots, " · 부대원에게 절반 세기로 퍼짐" if is_leader else ""])
	var row := _row(context)
	row.name = "RuneSlots"
	row.add_theme_constant_override("separation", 4)
	for i in slots:
		var b: Button
		if i < list.size():
			b = _button(Runes3D.name_of(list[i]), row, _unequip_rune.bind(i))
			b.add_theme_color_override("font_color", Runes3D.color_of(list[i]))
			b.tooltip_text = "눌러서 빼기 · " + str(Runes3D.DEFS[list[i]].desc)
		else:
			b = _button("빈 칸", row, Callable())
			b.disabled = true
		b.name = "RuneSlot%d" % i
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if not list.is_empty():
		var fx := _label(Runes3D.describe(list), context)
		fx.name = "RuneEffects"
		fx.add_theme_font_size_override("font_size", 11)
		fx.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if list.size() >= slots:
		return
	var stock := Runes3D.stock(get_tree())
	if stock.is_empty():
		var none := _label("가진 룬 없음 (던전 · 룬 공방 · 망령)", context)
		none.add_theme_font_size_override("font_size", 11)
		return
	var grid := GridContainer.new()
	grid.name = "RuneStock"
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	context.add_child(grid)
	for id in stock:
		var b := _button("+ %s ×%d" % [Runes3D.name_of(id), stock[id]], grid, _equip_rune.bind(id))
		b.name = "RuneEquip_" + id
		b.add_theme_color_override("font_color", Runes3D.color_of(id))
		b.tooltip_text = str(Runes3D.DEFS[id].desc)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _equip_rune(id: String) -> void:
	var merc: MercenaryData = roster.get_mercenary(selected_id) if is_instance_valid(roster) else null
	var squads := _squads()
	var result := Runes3D.equip(get_tree(), merc, id, squads != null and squads.role_of(selected_id) == "leader")
	if result.get("ok", false) and str(result.get("discovered", "")) != "":
		_event("룬 반응 발견! %s — 룬 공방에서 합성할 수 있습니다" % Runes3D.name_of(result.discovered), false)
	_refresh_context()


func _unequip_rune(index: int) -> void:
	var merc: MercenaryData = roster.get_mercenary(selected_id) if is_instance_valid(roster) else null
	Runes3D.unequip(get_tree(), merc, index)
	_refresh_context()


## 룬 공방(2026-11-18): 보관 중인 룬, 새기기(Lv.1), 합성(Lv.2, 도감에 오른 반응), 상위 합성(Lv.3), 업그레이드.
func _runesmith_window(smith: Node3D) -> void:
	var tree := get_tree()
	var level := Runes3D.smith_level(tree)
	_window_header(Runes3D.SMITH_NAME, "무너짐" if SiegeTarget3D.is_destroyed(smith) else "Lv.%d" % level, null)
	var stock := Runes3D.stock(tree)
	var parts: Array = []
	for id in stock:
		parts.append("%s ×%d" % [Runes3D.name_of(id), stock[id]])
	var have := _label("보관: " + (", ".join(PackedStringArray(parts)) if not parts.is_empty() else "없음"), context)
	have.name = "RuneStockLine"
	have.add_theme_font_size_override("font_size", 12)
	have.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var known := Runes3D.known_reactions(tree)
	var known_names := PackedStringArray(known.map(func(r): return Runes3D.name_of(r)))
	var codex := _label("룬 도감: " + (", ".join(known_names) if not known.is_empty() else "아직 발견한 반응 없음 (상반되는 룬을 함께 껴 보세요)"), context)
	codex.name = "RuneCodexLine"
	codex.add_theme_font_size_override("font_size", 11)
	codex.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_section("룬 새기기  ·  %s" % TownBuilder3D.cost_text(Runes3D.CARVE_COST))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	context.add_child(grid)
	for id in Runes3D.BASE:
		var b := _button(Runes3D.name_of(id), grid, _rune_craft.bind("carve", id))
		b.name = "RuneCarve_" + id
		var block := Runes3D.carve_block(tree, id)
		b.disabled = block != ""
		b.tooltip_text = block if block != "" else str(Runes3D.DEFS[id].desc)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_section("룬 합성 (Lv.2)  ·  %s" % TownBuilder3D.cost_text(Runes3D.FUSE_COST))
	for rx in Runes3D.REACTIONS + Runes3D.UPPER:
		var upper: bool = Runes3D.UPPER.has(rx)
		var block := Runes3D.fuse_block(tree, rx[2])
		var short := func(id: String) -> String: return Runes3D.name_of(id).trim_suffix("의 룬")
		var text := "%s + %s → %s" % [short.call(rx[0]), short.call(rx[1]), short.call(rx[2])]
		if upper:
			text += " (Lv.3)"
		elif not Runes3D.is_known(tree, rx[2]):
			text = "??? (반응을 발견하세요)"
		var b := _button(text, context, _rune_craft.bind("fuse", rx[2]))
		b.name = "RuneFuse_" + rx[2]
		b.disabled = block != ""
		b.tooltip_text = (block + " · " if block != "" else "") + str(Runes3D.DEFS[rx[2]].desc) + (" · " + TownBuilder3D.cost_text(Runes3D.UPPER_COST) if upper else "")
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.clip_text = true
	_section("업그레이드")
	var cost := Runes3D.next_cost(tree)
	if not cost.is_empty():
		var effect := _label("Lv.%d: %s\n%s" % [level + 1, Runes3D.LEVEL_EFFECTS.get(level + 1, ""), TownBuilder3D.cost_text(cost)], context)
		effect.add_theme_font_size_override("font_size", 12)
		effect.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var ublock := Runes3D.upgrade_block(tree)
	if ublock == "" and GameTime.get_phase() != GameTime.Phase.DAY:
		ublock = "낮에만 업그레이드"
	var up := _button("최고 레벨" if cost.is_empty() else "Lv.%d로 올리기" % (level + 1), context, _rune_craft.bind("upgrade", ""))
	up.name = "RunesmithUpgradeButton"
	up.disabled = ublock != ""
	up.tooltip_text = ublock
	up.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_repair_section()


func _rune_craft(action: String, id: String) -> void:
	var tree := get_tree()
	match action:
		"carve":
			if Runes3D.carve(tree, id):
				_event("%s을(를) 새겼다" % Runes3D.name_of(id), false)
		"fuse":
			if Runes3D.fuse(tree, id):
				_event("%s 합성 완료" % Runes3D.name_of(id), false)
		"upgrade":
			if GameTime.get_phase() == GameTime.Phase.DAY and Runes3D.upgrade(tree):
				SoundBank.play(self, "ui_confirm")
				_event("%s Lv.%d · %s" % [Runes3D.SMITH_NAME, Runes3D.smith_level(tree), Runes3D.LEVEL_EFFECTS.get(Runes3D.smith_level(tree), "")], false)
	_refresh_context()


func _upgrade_training_selected() -> void:
	if is_instance_valid(selected_building) and GameTime.get_phase() == GameTime.Phase.DAY and TrainingGround3D.upgrade(selected_building):
		SoundBank.play(self, "ui_confirm")
		_event("훈련장 Lv.%d · 부대당 %d명" % [TrainingGround3D.level_of(selected_building), TrainingGround3D.squad_size(get_tree())], false)
		var roster := get_tree().get_first_node_in_group("squad_roster_3d")
		if roster != null:
			roster.muster()
	_refresh_context()


func _upgrade_engineer_selected() -> void:
	if is_instance_valid(selected_building) and GameTime.get_phase() == GameTime.Phase.DAY and EngineerWorks3D.upgrade(selected_building):
		SoundBank.play(self, "ui_confirm")
		_event("%s Lv.%d · %s" % [EngineerWorks3D.NAME, EngineerWorks3D.level_of(selected_building), EngineerWorks3D.EFFECTS.get(EngineerWorks3D.level_of(selected_building), "")], false)
	_refresh_context()


func _farm_window(farm: Farm3D) -> void:
	var destroyed := SiegeTarget3D.is_destroyed(farm)
	var workers := "농부 %d/%d" % [farm.get_filled_slots(), farm.get_slot_capacity()]
	_window_header("농장", "무너짐 · 생산 멈춤" if destroyed else workers, null)
	_section("심을 작물")
	var selector := OptionButton.new()
	selector.name = "FarmCropSelect"
	selector.disabled = destroyed or GameTime.get_phase() != GameTime.Phase.DAY
	selector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	context.add_child(selector)
	for id in CropData.PLANTINGS:
		selector.add_item(CropData.PLANTINGS[id][0])
		var index := selector.item_count - 1
		selector.set_item_metadata(index, id)
		if id == farm.crop_definition.id:
			selector.select(index)
	selector.item_selected.connect(func(index: int):
		if is_instance_valid(farm) and GameTime.get_phase() == GameTime.Phase.DAY and not SiegeTarget3D.is_destroyed(farm):
			farm.plant_crop(str(selector.get_item_metadata(index)))
		_refresh_context())
	if not destroyed and farm.get_filled_slots() == 0:
		_label("여관에서 농부를 배치하세요.", context)
	_repair_section()


## 채석장(2026-11-13): 건물을 짓지 않고 채석장을 눌러 광부 고용·해고와 단계 올리기를 한다.
const QUARRY_SITE := preload("res://scripts/medieval_quarry_site_3d.gd")

func _quarry_window(q: Workplace3D) -> void:
	var info: Dictionary = QUARRY_SITE.info_of(q)
	var miners: Array = QUARRY_SITE.miners_of(q)
	var level: int = QUARRY_SITE.level_of(q)
	_window_header(info.title, "Lv.%d · %s %d/%d" % [level, info.worker, miners.size(), q.get_slot_capacity()], null)
	_section("일꾼")
	var hire_reason: String = QUARRY_SITE.hire_block_reason(q)
	var hire := _button("%s 고용  ·  %s" % [info.worker, TownBuilder3D.cost_text(QUARRY_SITE.HIRE_COST)], context, func():
		if QUARRY_SITE.hire(q):
			_event("%s: %s 고용" % [info.title, info.worker], false)
		_refresh_context())
	hire.disabled = hire_reason != ""
	hire.tooltip_text = hire_reason
	hire.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var room := _label(hire_reason if hire_reason != "" else "민가 여유 %d명 · 밤에는 마을 집으로 돌아갑니다" % QUARRY_SITE.spare_housing(q), context)
	room.add_theme_font_size_override("font_size", 12)
	for w in miners:
		var row := _row(context)
		var name_label := _label(w.display_name, row)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_button("해고", row, func():
			QUARRY_SITE.dismiss(q, w)
			_refresh_context())
	_section("업그레이드")
	var effect := _label("단계마다 %s 자리 +2 (최대 %d명)" % [info.worker, QUARRY_SITE.LEVEL_WORKERS[-1]], context)
	effect.add_theme_font_size_override("font_size", 12)
	var cost: Dictionary = QUARRY_SITE.next_cost(q)
	var up_reason: String = QUARRY_SITE.upgrade_block_reason(q)
	var up := _button("최고 단계" if cost.is_empty() else "Lv.%d로  ·  %s" % [level + 1, TownBuilder3D.cost_text(cost)], context, func():
		if QUARRY_SITE.upgrade(q):
			SoundBank.play(self, "ui_confirm")
			_event("%s Lv.%d" % [info.title, QUARRY_SITE.level_of(q)], false)
		_refresh_context())
	up.disabled = up_reason != ""
	up.tooltip_text = up_reason
	up.size_flags_horizontal = Control.SIZE_EXPAND_FILL


## 감시탑: 일반병(민가 상한을 부대와 나눠 씀)과 원거리 정예 1명. 배치는 낮에만.
func _tower_window(tower: WatchTower3D) -> void:
	# 감시탑 하나에 한 명: 일반병 1명 또는 원거리 정예 1명(2026-11-05 사용자 결정).
	var elite := tower.get_elite()
	var who := elite.display_name if elite != null else ("일반병" if tower.soldiers > 0 else "비어 있음")
	_window_header("감시탑", "무너짐 · 탑 위: %s" % who if SiegeTarget3D.is_destroyed(tower) else "탑 위: %s" % who, null)
	# 2026-11-25: 감시탑도 부서진다. 손상됐으면 다른 건물처럼 낮에 수리.
	_repair_section()
	var night := GameTime.get_phase() != GameTime.Phase.DAY
	if night:
		var note := _label("밤에는 배치를 바꿀 수 없습니다", context)
		note.add_theme_font_size_override("font_size", 12)
	if elite != null:
		var skill := RangedSkills3D.skill_for(elite)
		var grade := str(elite.get_meta("grade", "common"))
		_label("%s · %s · %s" % [elite.display_name, elite.get_class_name_ko(), MercCandidates.GRADE_NAMES.get(grade, grade)], context, true)
		var element := ElementSkills3D.element_of_look(MercSprite3D.look_for(elite.id))
		var skill_text := "스킬 %s · %d초마다 자동" % [skill.name, int(skill.cooldown)] if not skill.is_empty() else "일반 등급은 스킬 없음 (레어 이상)"
		if element != "":
			# 2026-12-01 속성 스킬: 3칸, 아직 안 열린 칸은 흐리게(텍스트로 '잠김').
			var rows: Array = []
			var descs := ElementSkills3D.describe(element, grade)
			for i in descs.size():
				rows.append(str(descs[i]) + ("" if elite.level >= ElementSkills3D.UNLOCK_LEVELS[i] else " · 잠김"))
			skill_text = "%s 속성 · Lv%d
%s" % [ElementSkills3D.ELEMENT_NAMES[element], elite.level, "
".join(rows)]
		var skill_line := _label(skill_text, context)
		skill_line.add_theme_font_size_override("font_size", 12)
		var down := _button("탑에서 내리기", context, func():
			tower.unstation_elite()
			_refresh_context())
		down.disabled = night
		return
	if tower.soldiers > 0:
		_label("일반병 1명 · 탑 위에서 활", context, true)
		var down := _button("일반병 내리기", context, func():
			tower.remove_soldier()
			_refresh_context())
		down.disabled = night
	else:
		var up := _button("일반병 올리기", context, func():
			tower.add_soldier()
			_refresh_context())
		var reason := tower.soldier_block_reason()
		up.disabled = reason != ""
		up.tooltip_text = reason
		up.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var spare := _label("민가 여유 %d명%s" % [maxi(0, tower.spare_soldiers()), " · 모자라면 부대에서 데려옴" if tower.spare_soldiers() <= 0 else ""], context)
		spare.add_theme_font_size_override("font_size", 12)
	_section("원거리 정예로 바꾸기 (궁수·마법사)" if tower.soldiers > 0 else "원거리 정예 올리기 (궁수·마법사)")
	var options := tower.eligible_elites()
	if options.is_empty():
		var none := _label("올릴 수 있는 궁수·마법사가 없습니다 (주점에서 고용)", context)
		none.add_theme_font_size_override("font_size", 12)
	for m in options:
		var grade := str(m.get_meta("grade", "common"))
		var pick := _button("올리기 · %s (%s · %s)" % [m.display_name, m.get_class_name_ko(), MercCandidates.GRADE_NAMES.get(grade, grade)], context, func():
			tower.station_elite(m.id)
			_refresh_context())
		pick.disabled = night
		pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL


## 창 제목 줄: [초상] 이름 / 부제 ............ [X]
func _window_header(title: String, subtitle: String, portrait: Texture2D) -> void:
	var head := _row(context)
	head.add_theme_constant_override("separation", 8)
	if portrait != null:
		var frame := PanelContainer.new()
		frame.add_theme_stylebox_override("panel", _frame(Color("1c150f"), Color("4a3a2a")))
		head.add_child(frame)
		var image := TextureRect.new()
		image.texture = portrait
		image.custom_minimum_size = Vector2(40, 40)
		image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		image.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		frame.add_child(image)
	var names := _column(head)
	names.add_theme_constant_override("separation", 0)
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	context_title = _label(title, names, true)
	context_title.add_theme_font_size_override("font_size", 16)
	var sub := _label(subtitle, names)
	sub.add_theme_font_size_override("font_size", 12)
	sub.add_theme_color_override("font_color", Color("b8a888"))
	var close := _button("X", head, close_context)
	close.custom_minimum_size = Vector2(24, 24)
	close.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	close.tooltip_text = "닫기 (Esc)"
	var line := ColorRect.new()
	line.color = WOOD_FRAME
	line.custom_minimum_size = Vector2(0, 2)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	context.add_child(line)


## 체력·내구도 바와 수치(_refresh에서 갱신).
func _window_bar(color: Color) -> void:
	var row := _row(context)
	context_info = _label("", row)
	context_info.add_theme_font_size_override("font_size", 12)
	context_bar = ProgressBar.new()
	context_bar.show_percentage = false
	context_bar.custom_minimum_size = Vector2(0, 10)
	context_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	context_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	context_bar.add_theme_stylebox_override("fill", fill)
	var back := StyleBoxFlat.new()
	back.bg_color = Color("1c150f")
	context_bar.add_theme_stylebox_override("background", back)
	row.add_child(context_bar)
	context_value = _label("", row)
	context_value.add_theme_font_size_override("font_size", 12)


func _section(text: String) -> void:
	var label := _label(text, context)
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_color", Color("b8a888"))


## 방어 위치를 나침반 모양(북·서·동·남)으로 고른다. 지금 위치는 금색.
func _zone_compass(current: int) -> void:
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	context.add_child(grid)
	var cells := {1: MercenaryData.DefenseZone.NORTH, 3: MercenaryData.DefenseZone.WEST, 5: MercenaryData.DefenseZone.EAST, 7: MercenaryData.DefenseZone.SOUTH}
	var names := {MercenaryData.DefenseZone.NORTH: "북", MercenaryData.DefenseZone.EAST: "동", MercenaryData.DefenseZone.SOUTH: "남", MercenaryData.DefenseZone.WEST: "서"}
	for i in 9:
		if cells.has(i):
			var zone: int = cells[i]
			var b := _button(names[zone], grid, _defend.bind(zone))
			b.custom_minimum_size = Vector2(38, 30)
			if zone == current:
				b.add_theme_stylebox_override("normal", _frame(Color("5a4320"), DESIGN.GOLD))
				b.add_theme_color_override("font_color", DESIGN.GOLD)
		elif i == 4:
			var center := _label("◆", grid, true)
			center.custom_minimum_size = Vector2(38, 30)
			center.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			center.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		else:
			var spacer := Control.new()
			spacer.custom_minimum_size = Vector2(38, 30)
			grid.add_child(spacer)


## 손상된 건물·성문이면 수리 버튼(낮에만). 2026-11-17: 손상 비례 비용, 모자라면 가진 만큼 부분 수리.
func _repair_section() -> void:
	if not SiegeTarget3D.is_damaged(selected_building):
		return
	_section("수리")
	var plan := SiegeTarget3D.repair_plan(selected_building)
	var full := SiegeTarget3D.repair_cost(selected_building)
	var rebuild := SiegeTarget3D.rebuild_cost(selected_building)
	if not rebuild.is_empty():
		var note := _label("다시 세우기  ·  %s" % TownBuilder3D.cost_text(rebuild), context)
		note.add_theme_font_size_override("font_size", 12)
	var reason := ""
	if GameTime.get_phase() != GameTime.Phase.DAY:
		reason = "낮에만 수리"
	elif not plan.possible:
		reason = "다시 세울 자원 부족" if not rebuild.is_empty() else "자원 부족"
	var text := "수리  ·  %s" % TownBuilder3D.cost_text(full if plan.cost.is_empty() else plan.cost)
	if plan.possible and not plan.full:
		var pct := roundi(100.0 * float(plan.hp) / maxf(1.0, float(SiegeTarget3D.max_of(selected_building))))
		text = "부분 수리 %d%%까지  ·  %s" % [pct, TownBuilder3D.cost_text(plan.cost)]
	var fix := _button(text, context, _repair_selected)
	fix.name = "RepairButton"
	fix.disabled = reason != ""
	fix.tooltip_text = reason
	fix.size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _repair_selected() -> void:
	if is_instance_valid(selected_building) and GameTime.get_phase() == GameTime.Phase.DAY and SiegeTarget3D.repair(selected_building):
		_event("수리 완료", false)
	_refresh_context()


func _reinforce_wall_selected() -> void:
	if is_instance_valid(selected_building) and GameTime.get_phase() == GameTime.Phase.DAY and SiegeTarget3D.reinforce_wall(selected_building):
		_event("강화 목책으로 보강했습니다", false)
	_refresh_context()


func _upgrade_wall_selected() -> void:
	if is_instance_valid(selected_building) and GameTime.get_phase() == GameTime.Phase.DAY and SiegeTarget3D.upgrade_wall(selected_building):
		_event("돌 성벽으로 올렸습니다", false)
	_refresh_context()


func _upgrade_selected() -> void:
	if is_instance_valid(selected_building) and CoreUpgrades.upgrade(selected_building):
		SoundBank.play(self, "ui_confirm")
		_event("%s Lv.%d" % [selected_building.get_building_label(), CoreUpgrades.level_of(selected_building)], false)
	_refresh_context()


func close_context() -> void:
	selected_id = ""
	selected_building = null
	_refresh_context()


func _context_signature() -> String:
	var actor: Node = roster.get_actor(selected_id) if is_instance_valid(roster) else null
	var merc: MercenaryData = roster.get_mercenary(selected_id) if is_instance_valid(roster) and not selected_id.is_empty() else null
	var gate_state := ""
	if is_instance_valid(selected_building) and selected_building is Gate3D:
		gate_state = "%s%s" % [selected_building.is_breached(), selected_building.is_open()]
	if is_instance_valid(selected_building) and SiegeTarget3D.is_damaged(selected_building):
		gate_state += "/dmg%d" % SiegeTarget3D.current_hp(selected_building)
	if EngineerWorks3D.is_engineer(selected_building):
		gate_state += "eng%d" % EngineerWorks3D.level_of(selected_building)
	if TrainingGround3D.is_ground(selected_building):
		gate_state += "trn%d" % TrainingGround3D.level_of(selected_building)
	if Runes3D.is_smith(selected_building) or merc != null:
		gate_state += "rune%s/%s/%d" % [Runes3D.stock(get_tree()), Runes3D.equipped(merc), Runes3D.smith_level(get_tree())]
	if is_instance_valid(selected_building) and selected_building is WatchTower3D:
		gate_state += "tw%d/%s/%d" % [selected_building.soldiers, selected_building.elite_id, selected_building.spare_soldiers()]
	if is_instance_valid(selected_building) and selected_building is Farm3D:
		gate_state += "farm%s/%d/%s" % [selected_building.crop_definition.id, selected_building.get_filled_slots(), SiegeTarget3D.is_destroyed(selected_building)]
	if is_instance_valid(selected_building) and selected_building.has_meta("work_site"):
		gate_state += "q%d/%d/%s/%s" % [QUARRY_SITE.level_of(selected_building), QUARRY_SITE.miners_of(selected_building).size(), QUARRY_SITE.hire_block_reason(selected_building), QUARRY_SITE.upgrade_block_reason(selected_building)]
	if is_instance_valid(selected_building) and CoreUpgrades.supports(selected_building):
		gate_state += "lv%d/%s" % [CoreUpgrades.level_of(selected_building), CoreUpgrades.block_reason(selected_building)]
	return "%s/%s/%s/%s/%s/%s" % [selected_id, selected_building.get_instance_id() if is_instance_valid(selected_building) else 0, GameTime.get_phase(), is_instance_valid(actor), gate_state, merc.defense_zone if merc != null else -1]


func _individual_command(retreating: bool) -> void:
	var actor: Node = roster.get_actor(selected_id)
	if not is_instance_valid(actor):
		return
	if retreating:
		roster.retreat_actors([actor])
	else:
		_begin_move_order([selected_id])


func _begin_retreat_pick() -> void:
	roster.begin_retreat_pick()
	_event("퇴각 지점을 클릭하세요 · 우클릭 취소", false)


## 지점 집결: 고른 정예를 다음 좌클릭 지점으로 보낸다(2026-11-05 사용자 요청).
func _begin_move_order(ids: Array) -> void:
	if roster.begin_move_order(ids):
		_event("집결할 곳을 클릭하세요 · 우클릭 취소", false)


func _toggle_gate() -> void:
	if is_instance_valid(selected_building) and selected_building is Gate3D:
		selected_building.toggle()


func _defend(zone: int) -> void:
	roster.set_defense_zone(selected_id, zone)


func _global_command(command: int) -> void:
	if command == TacticalCommandUI.Command.FOCUS_TARGET:
		# 공격: 선택한 정예가 있으면 그 정예만, 없으면 전원
		roster.attack_order_ids = [selected_id] if not selected_id.is_empty() and is_instance_valid(roster.get_actor(selected_id)) else []
		if not roster.focus_mode:
			_event("공격할 적이나 지점을 클릭하세요 · 우클릭 취소", false)
	if command == TacticalCommandUI.Command.REGROUP:
		# 선택한 정예가 땅에 있으면 그 정예만, 아니면 나와 있는 정예 전원을 클릭한 곳으로.
		var ids: Array = [selected_id] if not selected_id.is_empty() and is_instance_valid(roster.get_actor(selected_id)) 			else roster.get_alive().map(func(m): return m.id)
		_begin_move_order(ids)
		return
	hud.get_node("TacticalCommandUI3D").command_issued.emit(command, 0)


func _phase_changed(phase: int, _day: int) -> void:
	_event("밤이 되었습니다 · 야간 습격 대비" if phase == GameTime.Phase.NIGHT else "아침이 밝았습니다", phase == GameTime.Phase.NIGHT)
	_refresh_context()
	_layout()


func _death_event(id: String) -> void:
	var record = DeathLedger.get_record(id)
	_event(record.display_name + " 전사" if record.source_kind == DeathRecord.SourceKind.MERCENARY else record.display_name + " 처치", record.source_kind == DeathRecord.SourceKind.MERCENARY)


func _ghost_event(id: String, status: int) -> void:
	if status == DeathRecord.Status.ACTIVE:
		_event("망령 출현 · " + DeathLedger.get_record(id).display_name, true)


func _gate_breached(gate: Node) -> void:
	_event(_gate_name(gate.get_direction()) + " 붕괴", true)


func _gate_name(direction: String) -> String:
	return {"north": "북문", "east": "동문", "south": "남문", "west": "서문"}.get(direction, direction)


func _defense_core() -> Node:
	for building in get_tree().get_nodes_in_group("core_buildings_3d"):
		if building.get_core_type() == "keep":
			return building
	return null


## 새 게임: 게임 프로세스를 같은 인자로 다시 띄운다(모든 전역 상태가 처음으로 돌아간다).
func restart_game() -> void:
	GameTime.set_time_scale(GameTime.TIME_SCALE_1X)
	OS.set_restart_on_exit(true, OS.get_cmdline_args())
	get_tree().quit()


func _core_failed(_core: Node) -> void:
	_event("거점 붕괴 · 방어 실패", true)
	core_alert.show()


## 알림은 화면 위쪽에 잠깐 띄웠다가 사라진다. 전체 기록은 event_items에 남는다.
func _event(text: String, urgent: bool) -> void:
	event_items.push_front({"text": text, "urgent": urgent, "time": _clock})
	if event_items.size() > 40:
		event_items.pop_back()
	_refresh_toasts()


func _refresh_toasts() -> void:
	if events == null:
		return
	var showing: Array = event_items.filter(func(entry): return _clock - float(entry.time) < TOAST_SECONDS).slice(0, 3)
	var signature := ",".join(showing.map(func(entry): return "%s@%s" % [entry.text, entry.time]))
	if events.get_meta("signature", "") == signature:
		return
	events.set_meta("signature", signature)
	for i in events.get_child_count():
		var label := events.get_child(i) as Label
		label.visible = i < showing.size()
		if label.visible:
			var entry: Dictionary = showing[i]
			label.text = entry.text
			label.add_theme_color_override("font_color", Color("f0a878") if entry.urgent else Color("f4e6c8"))


func _draw_marker() -> void:
	if selected_id.is_empty() or not is_instance_valid(roster):
		return
	var actor: Node = roster.get_actor(selected_id)
	var camera := get_viewport().get_camera_3d()
	if not is_instance_valid(actor) or camera == null or camera.is_position_behind(actor.global_position):
		return
	var point := camera.unproject_position(actor.global_position)
	marker.draw_arc(point, 19, 0, TAU, 32, DESIGN.GOLD, 2.0)


func _draw_map_selection() -> void:
	if selected_id.is_empty() or not is_instance_valid(roster):
		return
	var actor: Node = roster.get_actor(selected_id)
	if not is_instance_valid(actor):
		return
	var origin: Vector2 = map._world_to_map(actor.global_position)
	var destination: Vector2 = map._world_to_map(actor.defense_point)
	map.draw_arc(origin, 5, 0, TAU, 16, DESIGN.GOLD, 1.0)
	map.draw_line(origin, destination, Color(0.72, 0.61, 0.4, 0.65))
	map.draw_rect(Rect2(destination - Vector2(2, 2), Vector2(4, 4)), DESIGN.GOLD, false)


func _modal_open() -> bool:
	for group_name in ["recruitment_ui", "inn_roster_ui", "village_supply_ui", "world_map_overlay", OperationsBoard3D.GROUP, TavernInteriorUI.GROUP, ShopInteriorUI.GROUP]:
		var window := get_tree().get_first_node_in_group(group_name)
		if window is Control and window.visible:
			return true
	var placement := get_tree().get_first_node_in_group("building_placement")
	return placement != null and placement._active


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and (not selected_id.is_empty() or selected_building != null):
		selected_id = ""
		selected_building = null
		_refresh_context()
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if event.alt_pressed and event.keycode >= KEY_1 and event.keycode <= KEY_5:
		if _modal_open():
			return
		_select_slot(event.keycode - KEY_1)
		get_viewport().set_input_as_handled()
	elif event.keycode == KEY_G and not _modal_open() and GameTime.get_phase() == GameTime.Phase.DAY:
		begin_move()
		get_viewport().set_input_as_handled()
	elif event.keycode == KEY_T and not _modal_open():
		_begin_retreat_pick()
		get_viewport().set_input_as_handled()
	elif event.keycode == KEY_O and not _modal_open():
		toggle_operations_board()
		get_viewport().set_input_as_handled()
	elif event.keycode == KEY_U and not _modal_open():
		toggle_squad_window()
		get_viewport().set_input_as_handled()
	elif event.keycode == KEY_TAB and not _modal_open():
		toggle_elites()
		get_viewport().set_input_as_handled()
	elif event.keycode == KEY_SPACE and not _modal_open():
		GameTime.set_time_scale(GameTime.TIME_SCALE_1X if GameTime.get_time_scale() == GameTime.TIME_SCALE_PAUSE else GameTime.TIME_SCALE_PAUSE)
		get_viewport().set_input_as_handled()
