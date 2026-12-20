extends Control

## 지휘 HUD. 왼쪽 위는 낮·밤 시계, 오른쪽 위는 자원과 야간 방어 상태.
## 아래에는 기능 아이콘, 정예와 부대, 선택 대상 정보를 배치한다.

const DESIGN := preload("res://scripts/command_theme.gd")
const ItemIcons := preload("res://scripts/item_icons.gd")
const STATES := ["대기", "적 탐색", "접근", "교전", "방어선 복귀", "집결", "퇴각", "사망", "자리 지킴", "성벽 위"]
const CLOCK_DIAL := preload("res://assets/production/ui/clock_dial.png")
const CLOCK_SCALE := 0.75
const PALETTE := DESIGN.WOOD_PALETTE
const RIGHT_W := 340.0          # 오른쪽 아래 선택 창 폭
const SQUAD_COLORS := [Color("d77a68"), Color("79a9ce"), Color("79b69b"), Color("c8a65e"), Color("a88fc2")]
const RESOURCE_NAMES := {"gold": "골드", "wood": "목재", "stone": "석재", "food": "식재료", "meal": "요리"}
const TOAST_SECONDS := 8.0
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
var work_site_production: Label
var work_site_worker_states: Dictionary[WorkerData, Label] = {}
var events: VBoxContainer
var event_items: Array[Dictionary] = []
var dial: Control
var top: PanelContainer
var date_label: Label
var time_label: Label
var forecast_panel: PanelContainer
var forecast_label: Label
var speed_buttons: Array[Button] = []
var settings_button: Button
var gate_panel: PanelContainer
var gate_summary: Button
var gates_open := false   # 성문 목록 펼침(평소엔 요약 한 줄만)
var elite_title: Label
var squad_row: HBoxContainer   # 정예 카드 아래 부대 줄(2026-12-02: 용병 카드와 부대 카드는 따로)
var _squad_row_key := ""
var resource_panel: PanelContainer
var resource_labels := {}
var squad_label: Label
var squad_window: PanelContainer
var squad_list: VBoxContainer
var squad_summary: Label
var squad_side: VBoxContainer
var squad_cards := {}
var squad_phase: Label
var _squad_key := ""
var elite_panel: PanelContainer
var elite_commands: HBoxContainer
var retreat_flag_button: Button
var gate_list: VBoxContainer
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
	var window_theme := DESIGN.create()
	_style_windows(get_tree().current_scene, window_theme)
	for child in hud.get_children():
		if child is Control:
			child.theme = window_theme
	theme = DESIGN.create(PALETTE)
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
	_build_threat_forecast()
	_build_gate_controls()
	_build_elites()
	_build_context()
	_build_squad_window()
	_build_events()
	_build_navigation()
	core_alert = _panel(self)
	core_alert.add_theme_stylebox_override("panel", _frame(Color("2d2421"), PALETTE.BAD))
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
	WaveManager.wave_triggered.connect(func(_index: int, _night: int): _event("야간 습격이 시작됐습니다", true))
	DeathLedger.record_added.connect(_death_event)
	DeathLedger.record_status_changed.connect(_ghost_event)
	get_viewport().size_changed.connect(_layout)
	GameSettings.display_changed.connect(_layout)   # 옵션의 미니맵 표시 켜기/끄기
	_refresh()


# ── 공통 모양 ──────────────────────────────────────────────

## 나무 테두리 틀(두꺼운 테두리, 거의 각진 모서리).
func _frame(bg: Color = Color(PALETTE.PANEL, 0.96), border: Color = PALETTE.EDGE) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(1)
	box.set_corner_radius_all(2)
	box.set_content_margin_all(8)
	return box


func _style_windows(node: Node, window_theme: Theme) -> void:
	if node == null:
		return
	if node is Control:
		node.theme = window_theme
		# 지도 창의 지도 영역 Panel은 그 아래 그린 지도를 가리지 않게 투명하게 둔다.
		if node is Panel and node.get_parent() != null and node.get_parent().name == "MapContainer":
			node.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
		elif (node is Panel or node is PanelContainer) and not node.has_meta("keep_style"):
			node.add_theme_stylebox_override("panel", DESIGN.panel_box())
	if node is Control or node is CanvasLayer:
		node.process_mode = Node.PROCESS_MODE_ALWAYS
	for child in node.get_children():
		_style_windows(child, window_theme)


func _label(text: String, parent: Node, gold: bool = false) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if gold:
		label.add_theme_color_override("font_color", PALETTE.ACCENT)
	parent.add_child(label)
	return label


func _heading(label: Label, size: int) -> Label:
	return DESIGN.heading(label, size, PALETTE.TEXT)


func _muted(label: Label, size: int) -> Label:
	return DESIGN.muted(label, size, PALETTE.MUTED)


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


## 배경 없는 글자 버튼(PC 전략 게임식 명령 줄). 켜짐/마우스 올림은 글자 색으로만.
func _flat(text: String, parent: Node, callback: Callable) -> Button:
	var b := _button(text, parent, callback)
	b.flat = true
	b.add_theme_color_override("font_color", PALETTE.TEXT)
	b.add_theme_color_override("font_hover_color", PALETTE.ACCENT)
	b.add_theme_color_override("font_pressed_color", PALETTE.ACCENT)
	b.add_theme_color_override("font_hover_pressed_color", PALETTE.ACCENT)
	b.add_theme_color_override("font_disabled_color", PALETTE.DISABLED_TEXT)
	b.add_theme_font_size_override("font_size", 13)
	return b


func _button(text: String, parent: Node, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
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
	unit_panel.add_theme_stylebox_override("panel", DESIGN.box(Color(PALETTE.BG, 0.94), PALETTE.EDGE, 10))
	unit_panel_box = _column(unit_panel)
	unit_panel_box.add_theme_constant_override("separation", 4)
	unit_panel.hide()


func _unit_selection_changed() -> void:
	var list: Array = unit_command.alive_selected()
	var id := ""
	if list.size() == 1 and not list[0].has_meta("squad_id") and list[0].get("merc_data") != null:
		id = list[0].merc_data.id
	if not list.is_empty():
		if id != selected_id or selected_building != null:
			selected_id = id
			selected_building = null
			_refresh_context()
	elif _unit_set_id != "" and selected_id == _unit_set_id:
		selected_id = ""
		_refresh_context()
	_unit_set_id = id
	_unit_key = ""
	_refresh_unit_panel()
	_refresh_squad_row()


func _refresh_unit_panel() -> void:
	if unit_panel == null or unit_command == null:
		return
	var list: Array = unit_command.alive_selected() if UnitCommand3D.battle_on(get_tree()) else []
	var drafted: int = list.filter(func(u): return u.drafted).size()
	var holding_fire: int = list.filter(func(u): return not u.fire_at_will).size()
	var key := str([list.map(func(u): return u.get_instance_id()), drafted, holding_fire])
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
	var head := _row(unit_panel_box)
	var squad_ids := _selected_squad_ids(list)
	var title_text := "선택 병력 · %d명" % list.size()
	var squad_roster := _squads()
	if elites == 0 and squad_ids.size() == 1 and squad_roster != null:
		title_text = "%s · %d명" % [squad_roster.get_squad(squad_ids[0]).get("name", "부대"), list.size()]
	elif elites == 1 and list.size() == 1 and selected_id != "":
		title_text = "지휘 명령"
	var title := _muted(_label(title_text, head), 13)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var orders := _row(unit_panel_box)
	for entry in [["집결", false, "땅을 클릭해 선택 병력을 집결시킵니다"], ["공격", true, "적을 클릭하면 집중 공격, 땅을 클릭하면 교전하며 전진합니다"]]:
		var button := _button(entry[0], orders, _begin_selected_order.bind(entry[1]))
		button.name = "SelectedAttack" if entry[1] else "SelectedRally"
		button.tooltip_text = entry[2]
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var retreat := _button("퇴각", orders, func():
		unit_command.cancel_target_order()
		roster.retreat_actors(unit_command.alive_selected())
		unit_command.selection_changed.emit())
	retreat.name = "SelectedRetreat"
	retreat.tooltip_text = "선택 병력을 푸른 깃발 또는 거점 광장으로 물립니다"
	retreat.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var row := _row(unit_panel_box)
	row.add_theme_constant_override("separation", 0)
	var all_drafted := drafted == list.size()
	# 기본은 자동 전투. 버튼 이름은 고정하고 켜짐만 눌린 모양·금색 글씨로 보인다(2026-11-30).
	var draft := _flat("자리 고정", row, unit_command.toggle_draft)
	draft.toggle_mode = true
	draft.set_pressed_no_signal(all_drafted)
	if all_drafted:
		draft.add_theme_color_override("font_color", PALETTE.ACCENT)
		draft.add_theme_color_override("font_pressed_color", PALETTE.ACCENT)
	draft.tooltip_text = "켜짐: 적을 쫓지 않고 지금 자리(또는 명령한 곳)를 지킴 · 끄면 알아서 싸웁니다"
	var fire := _flat("알아서 쏘기: " + ("켬" if holding_fire == 0 else ("일부" if holding_fire < list.size() else "끔")), row, unit_command.toggle_fire)
	fire.tooltip_text = "자리를 지키는 궁수·마법사가 사거리 안의 적을 스스로 쏠지 · 누르면 바뀝니다"
	var flag := _flat("퇴각 지점 T", row, _begin_retreat_pick)
	flag.tooltip_text = "다음에 클릭한 곳을 퇴각 지점으로 정합니다 · 우클릭 취소"
	var hint := _label("우클릭 땅 이동 · 드래그 한 줄 · 적 공격 · Ctrl+숫자 부대 저장", unit_panel_box)
	hint.add_theme_font_size_override("font_size", 11)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_color_override("font_color", PALETTE.MUTED)
	_layout()


func _begin_selected_order(attack: bool) -> void:
	var actors: Array = unit_command.alive_selected()
	if not attack and actors.size() == 1 and not actors[0].has_meta("squad_id") and actors[0].get("merc_data") != null:
		unit_command.cancel_target_order()
		_begin_move_order([actors[0].merc_data.id])
		return
	if unit_command.begin_target_order(attack):
		_event("공격할 적이나 지점을 클릭하세요 · 우클릭 취소" if attack else "집결할 곳을 클릭하세요 · 우클릭 취소", false)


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
		var box := _frame()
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


# ── 위 고정 바: 날짜·남은 시간·배속 ───────────────────────────

func _build_clock() -> void:
	top = _panel(self)
	top.name = "ClockPanel"
	top.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := _row(top)
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dial = Control.new()
	dial.name = "ClockDial"
	dial.custom_minimum_size = CLOCK_DIAL.get_size() * CLOCK_SCALE
	dial.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	dial.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	dial.mouse_filter = Control.MOUSE_FILTER_PASS
	dial.draw.connect(_draw_clock)
	row.add_child(dial)
	var readout := _column(row)
	readout.add_theme_constant_override("separation", 1)
	readout.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	date_label = _heading(_label("", readout), 16)
	_hud_outline(date_label)
	time_label = _muted(_label("", readout), 13)
	time_label.mouse_filter = Control.MOUSE_FILTER_PASS
	_hud_outline(time_label)
	var speeds := _row(readout)
	speeds.add_theme_constant_override("separation", 2)
	for entry in [["Ⅱ", GameTime.TIME_SCALE_PAUSE, "일시정지 (Space)"], ["1×", GameTime.TIME_SCALE_1X, "보통 속도"], ["2×", GameTime.TIME_SCALE_2X, "2배속"]]:
		var b := _flat(entry[0], speeds, GameTime.set_time_scale.bind(entry[1]))
		b.name = "Speed%d" % speed_buttons.size()
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(27, 21)
		b.tooltip_text = entry[2]
		b.add_theme_color_override("font_color", PALETTE.MUTED)
		b.add_theme_font_size_override("font_size", 12)
		_hud_outline(b)
		# 지금 배속: 금색 글자 + 밑줄 2px(배경 상자는 두지 않는다)
		b.flat = false
		var under := StyleBoxFlat.new()
		under.bg_color = Color.TRANSPARENT
		under.border_color = PALETTE.ACCENT
		under.border_width_bottom = 2
		for state in ["normal", "hover", "focus", "disabled"]:
			b.add_theme_stylebox_override(state, StyleBoxEmpty.new())
		for state in ["pressed", "hover_pressed"]:
			b.add_theme_stylebox_override(state, under)
		speed_buttons.append(b)


## 한 바퀴(낮+밤)에서 지금 위치. 0 = 아침, 0.5 = 해 질 녘, 1 = 다음 아침.
func cycle_progress() -> float:
	var p := clampf(GameTime.get_phase_progress(), 0.0, 1.0)
	return p * 0.5 if GameTime.get_phase() == GameTime.Phase.DAY else 0.5 + p * 0.5


func _draw_clock() -> void:
	dial.draw_texture_rect(CLOCK_DIAL, Rect2(Vector2.ZERO, dial.size), false)
	var hub := Vector2(78.5, 77) * CLOCK_SCALE
	var angle := PI + PI * lerpf(0.1, 0.9, cycle_progress())
	var tip := hub + Vector2.from_angle(angle) * (44 * CLOCK_SCALE)
	dial.draw_line(hub, tip, Color("21150d"), 4)
	dial.draw_line(hub, tip, PALETTE.ACCENT, 2)
	var pivot := Rect2(68, 66, 22, 22)
	dial.draw_texture_rect_region(CLOCK_DIAL, Rect2(pivot.position * CLOCK_SCALE, pivot.size * CLOCK_SCALE), pivot)


func _hud_outline(control: Control) -> void:
	control.add_theme_constant_override("outline_size", 5)
	control.add_theme_color_override("font_outline_color", PALETTE.TRACK)


# ── 오른쪽 위 자원·일반병 ─────────────────────────────────

func _resource_cell(parent: Node, icon_texture: Texture2D, title: String) -> Label:
	var cell := _row(parent)
	cell.add_theme_constant_override("separation", 5)
	cell.mouse_filter = Control.MOUSE_FILTER_PASS
	cell.tooltip_text = title
	if icon_texture != null:
		var icon := TextureRect.new()
		icon.texture = icon_texture
		icon.custom_minimum_size = Vector2(18, 18)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(icon)
	else:
		_hud_outline(_muted(_label(title, cell), 13))
	var value := _label("0", cell)
	value.add_theme_font_size_override("font_size", 15)
	_hud_outline(value)
	value.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return value


func _build_resources() -> void:
	resource_panel = _panel(self)
	resource_panel.name = "ResourcePanel"
	resource_panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	resource_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := _row(resource_panel)
	row.add_theme_constant_override("separation", 14)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for entry in RESOURCES:
		var texture: Texture2D = ItemIcons.texture_for(entry[0])
		if texture == null:
			texture = load("res://ui/icons/%s.png" % entry[1])
		resource_labels[entry[0]] = _resource_cell(row, texture, RESOURCE_NAMES.get(entry[0], entry[0]))
	# 일반병: 지금 병력 / 훈련장 상한(SquadCapacity)
	squad_label = _resource_cell(row, load("res://ui/icons/dock_squad.png"), "병력")


func _build_threat_forecast() -> void:
	forecast_panel = _panel(self)
	forecast_panel.name = "ThreatForecast"
	forecast_panel.custom_minimum_size.y = 38.0
	forecast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := _row(forecast_panel)
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var icon := _label("!", row, true)
	icon.add_theme_font_size_override("font_size", 16)
	icon.add_theme_color_override("font_color", PALETTE.ACCENT)
	forecast_label = _muted(_label("", row), 12)
	forecast_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hud_outline(forecast_label)


func _resource_amount(id: String) -> int:
	if id == "food":
		return hud._food_total() if hud.has_method("_food_total") else VillageResources.get_amount("food")
	if id == "meal":
		return hud._meal_total() if hud.has_method("_meal_total") else 0
	return VillageResources.get_amount(id)


# ── 오른쪽 위 방어 상태 및 성문 제어 ─────────────────────

func _build_gate_controls() -> void:
	gate_summary = _button("", self, func(): gates_open = not gates_open; _layout())
	gate_summary.name = "GateSummary"
	gate_summary.add_theme_font_size_override("font_size", 12)
	gate_summary.custom_minimum_size = Vector2(0, 26)
	gate_panel = _panel(self)
	gate_panel.name = "GatePanel"
	gate_panel.add_theme_stylebox_override("panel", DESIGN.box(Color(PALETTE.BG, 0.94), PALETTE.EDGE, 8))
	var column := _column(gate_panel)
	column.add_theme_constant_override("separation", 6)
	gate_list = _column(column)
	gate_list.add_theme_constant_override("separation", 6)
	gate_panel.hide()


# ── 왼쪽 아래 정예 목록 ─────────────────────────────────────

func _build_elites() -> void:
	elite_panel = _panel(self)
	elite_panel.name = "ElitePanel"
	elite_panel.add_theme_stylebox_override("panel", DESIGN.box(Color(PALETTE.BG, 0.94), PALETTE.EDGE, 8))
	var stack := _column(elite_panel)
	stack.add_theme_constant_override("separation", 6)
	var head := _row(stack)
	head.add_theme_constant_override("separation", 0)
	elite_title = _muted(_label("정예 용병", head), 13)
	elite_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	elite_title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	elite_title.tooltip_text = "Alt+1~5 선택 · Tab 접기"
	elite_title.mouse_filter = Control.MOUSE_FILTER_PASS
	# 밤 전체 명령은 제목 줄 오른쪽 글자 버튼으로(별도 패널 없음).
	elite_commands = _row(head)
	elite_commands.add_theme_constant_override("separation", 0)
	for entry in [["집결", TacticalCommandUI.Command.REGROUP, "정예 용병 전원을 클릭한 곳으로 집결 · 우클릭 취소"], ["공격", TacticalCommandUI.Command.FOCUS_TARGET, "누른 뒤 적을 클릭하면 그 적을 집중 공격, 땅을 클릭하면 그곳으로 가며 만나는 적과 싸움 · 우클릭 취소"], ["퇴각", TacticalCommandUI.Command.RETREAT, "전체 용병 퇴각"]]:
		var command_button := _flat("전체 " + entry[0], elite_commands, _global_command.bind(entry[1]))
		if entry[1] == TacticalCommandUI.Command.REGROUP:
			command_button.name = "GlobalRally"
		command_button.add_theme_font_size_override("font_size", 12)
		command_button.tooltip_text = entry[2]
	# 퇴각 지점은 낮에도 미리 찍어 둘 수 있게 밤 전용 명령 묶음 밖에 둔다.
	retreat_flag_button = _flat("퇴각 지점 T", head, _begin_retreat_pick)
	retreat_flag_button.add_theme_font_size_override("font_size", 12)
	retreat_flag_button.tooltip_text = "다음에 클릭한 곳을 퇴각 지점(푸른 깃발)으로 정합니다 · 우클릭 취소 (T)"
	var cards_row := _row(stack)
	cards_row.add_theme_constant_override("separation", 4)
	for i in 5:
		var panel := PanelContainer.new()
		panel.add_theme_stylebox_override("panel", _card_frame(false))
		cards_row.add_child(panel)
		var column := _column(panel)
		column.add_theme_constant_override("separation", 3)
		var button := _flat("", column, _select_slot.bind(i))
		button.custom_minimum_size = Vector2(108, 30)
		button.add_theme_font_size_override("font_size", 14)
		button.expand_icon = false
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.add_theme_constant_override("icon_max_width", 24)
		button.add_theme_constant_override("h_separation", 6)
		button.clip_text = true
		button.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		var hp := ProgressBar.new()
		hp.custom_minimum_size = Vector2(0, 3)
		hp.show_percentage = false
		hp.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.add_child(hp)
		# 직업·상태는 툴팁으로(카드에 글자를 늘어놓지 않는다).
		var name_label := _label("", column)
		var sub := _label("", column)
		var status := _label("", column)
		for hidden in [name_label, sub, status]:
			hidden.hide()
		cards.append({"panel": panel, "button": button, "portrait": button, "hp": hp, "status": status, "name": name_label, "sub": sub, "id": ""})
	squad_row = _row(stack)
	squad_row.name = "SquadRow"
	squad_row.add_theme_constant_override("separation", 4)


## 부대 줄: 부대마다 "이름 · 진지 병사수". 밤에는 눌러서 그 부대(부대장 없어도)를 지휘 선택, 낮에는 부대 창(U).
func _refresh_squad_row() -> void:
	var sr := _squads()
	var list: Array = sr.squads if sr != null else []
	var night := UnitCommand3D.battle_on(get_tree())
	var picked: Array[String] = []
	if night and unit_command != null:
		picked = _selected_squad_ids(unit_command.alive_selected())
	var key := JSON.stringify([night, picked, list.map(func(q): return [q.id, q.name, q.soldiers, DefensePosts3D.post_of_squad(q), q.elite_id, _squad_count(sr, q, night)])])
	if key == _squad_row_key:
		return
	_squad_row_key = key
	for child in squad_row.get_children():
		squad_row.remove_child(child)
		child.queue_free()
	squad_row.visible = not list.is_empty()
	if not list.is_empty():
		_muted(_label("부대", squad_row), 13).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for i in list.size():
		var q: Dictionary = list[i]
		var title: String = str(q.name) if str(q.name) != "" else "%d부대" % (i + 1)
		var b := _flat("%s · %s %d" % [title, DefensePosts3D.name_of(DefensePosts3D.post_of_squad(q)), _squad_count(sr, q, night)], squad_row, _select_squad.bind(q.id))
		b.name = "SquadButton_" + str(q.id)
		var squad_color := _squad_color(i)
		var squad_frame := _frame(Color(PALETTE.PANEL, 0.94), squad_color)
		squad_frame.set_content_margin_all(4)
		for state in ["normal", "hover", "pressed", "focus"]:
			b.add_theme_stylebox_override(state, squad_frame)
		b.add_theme_color_override("font_color", squad_color)
		b.add_theme_color_override("font_hover_color", squad_color.lightened(0.2))
		if q.id in picked:
			b.add_theme_color_override("font_color", PALETTE.ACCENT)
		b.add_theme_font_size_override("font_size", 13)
		var leader: String = sr.leader_name(q)
		b.tooltip_text = "부대장 %s · 병사 %d / %d\n%s" % [leader if leader != "" else "없음", int(q.soldiers), sr.squad_size(), "눌러서 이 부대 선택 → 우클릭 이동·공격" if night else "눌러서 부대 편성(U)"]
	_layout()


func _selected_squad_ids(actors: Array) -> Array[String]:
	var ids: Array[String] = []
	for actor in actors:
		var id := str(actor.get_meta("squad_id", ""))
		if id != "" and id not in ids:
			ids.append(id)
	return ids


## 밤에는 살아서 출전한 병사 수, 낮에는 편성 병사 수.
func _squad_count(sr: Node, q: Dictionary, night: bool) -> int:
	if not night:
		return int(q.soldiers)
	return sr.get_actors(q.id).filter(func(a): return a.is_in_group("squad_actors_3d") and a.alive).size()


func _select_squad(squad_id: String) -> void:
	var sr := _squads()
	if sr == null:
		return
	if not UnitCommand3D.battle_on(get_tree()) or unit_command == null:
		if not squad_window.visible:
			toggle_squad_window()
		return
	var actors: Array = sr.get_actors(squad_id).filter(func(a): return a.alive)
	if not actors.is_empty():
		unit_command.select(actors)


func _card_frame(selected: bool) -> StyleBoxFlat:
	var box := _frame(PALETTE.PRESSED if selected else PALETTE.PANEL, PALETTE.ACCENT if selected else Color(PALETTE.EDGE, 0.7))
	box.set_content_margin_all(3)
	return box


func _squad_color(index: int) -> Color:
	return SQUAD_COLORS[posmod(index, SQUAD_COLORS.size())]


func _squad_index(squad_id: String) -> int:
	var squad_roster := _squads()
	if squad_roster != null:
		for i in squad_roster.squads.size():
			if str(squad_roster.squads[i].id) == squad_id:
				return i
	return 0


# ── 선택 정보 ────────────────────────────────────────────

## 부대 창: 일반병 현황, 부대마다 병력·방어 구역·명령, 정예 부대장 배치.
func _build_squad_window() -> void:
	squad_window = _panel(self)
	squad_window.name = "SquadWindow"
	var box := _frame()
	box.set_content_margin_all(10)
	squad_window.add_theme_stylebox_override("panel", box)
	box.set_content_margin_all(16)
	# 2026-12-03 UI v0.2(04_squad): 가운데 1120×650 창 — 헤더·요약 4칸·부대 목록·오른쪽 정예/대기 열.
	var column := _column(squad_window)
	column.add_theme_constant_override("separation", 10)
	var head := _row(column)
	_heading(_label("부대 편성", head), 18)
	squad_phase = _muted(_label("", head), 12)
	squad_phase.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	squad_phase.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_button("작전판  O", head, func(): toggle_squad_window(); toggle_operations_board()).custom_minimum_size = Vector2(96, 30)
	var close := _button("닫기  U", head, toggle_squad_window)
	close.custom_minimum_size = Vector2(96, 30)
	column.add_child(HSeparator.new())
	var cards := _row(column)
	cards.add_theme_constant_override("separation", 8)
	for entry in [["soldiers", "일반병 현재 / 상한"], ["squads", "부대"], ["elites", "개별 출전 정예"], ["leaders", "부대장 / 부대"]]:
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", _card_frame(false))
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cards.add_child(card)
		var col := _column(card)
		col.add_theme_constant_override("separation", 0)
		_muted(_label(entry[1], col), 12)
		squad_cards[entry[0]] = _heading(_label("", col), 17)
	squad_summary = _muted(_label("", column), 12)
	var body := _row(column)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 12)
	var scroll := ScrollContainer.new()
	scroll.name = "SquadScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	squad_list = _column(scroll)
	squad_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	squad_list.add_theme_constant_override("separation", 8)
	body.add_child(VSeparator.new())
	var side_scroll := ScrollContainer.new()
	side_scroll.custom_minimum_size = Vector2(300, 0)
	side_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(side_scroll)
	squad_side = _column(side_scroll)
	squad_side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	squad_side.add_theme_constant_override("separation", 8)
	squad_window.hide()


func toggle_squad_window() -> void:
	squad_window.visible = not squad_window.visible
	_squad_key = ""
	_refresh_squads()
	_layout()


func _deployment_notes(squads: Node, bench: Array, full: bool, fighting: bool) -> Dictionary:
	var towers := WatchTower3D.garrisoned_ids(get_tree())
	var away := DungeonPreparationManager.get_unavailable_member_ids()
	var late := DungeonExpedition.state == DungeonExpedition.State.LATE
	var notes := {}
	for m in MercenaryRoster.get_alive():
		var squad: Dictionary = squads.squad_of_elite(m.id)
		if towers.has(m.id):
			var tower: WatchTower3D = towers[m.id]
			notes[m.id] = tower.title() + (" 주둔" if tower.is_active() else " 파괴 · 수리 전 사격 중지")
			if not squad.is_empty():
				notes[m.id] += " · 지상 전술 중지"
		elif away.has(m.id):
			notes[m.id] = "귀환 지연" if late and away[m.id] == "expedition" else "원정 중"
		elif m in bench:
			if fighting:
				notes[m.id] = "교전 종료 후 부대장을 변경할 수 있습니다."
			elif full:
				notes[m.id] = "정예와 부대장 자리가 찼습니다.\n낮에 부대장을 교체할 수 있습니다."
			else:
				notes[m.id] = "정예 자리가 찼습니다.\n낮에 빈 부대장 자리에 배치할 수 있습니다."
		elif squad.is_empty():
			var post := DefensePosts3D.post_of_merc(m)
			notes[m.id] = "진지 미지정 · 지상 출전 불가" if m.defense_zone == MercenaryData.DefenseZone.NONE else "지상 출전 · " + DefensePosts3D.name_of(post)
	return notes


func _refresh_squads() -> void:
	var roster := _squads()
	if squad_window == null:
		return
	var cap := SquadCapacity.soldier_cap(get_tree())
	var stationed := WatchTower3D.total_soldiers(get_tree())
	var fighting := _reforming_after_battle(roster)
	var field: int = roster.total_soldiers() if roster != null else 0
	var soldiers := "훈련장 정원 %d명 · 부대 %d명 · 감시탑 %d명" % [cap, field, stationed]
	var count := field + stationed
	if fighting:
		count = field
		soldiers = "현재 교전 중인 일반병 %d명 · 교전 종료 후 훈련장 정원 %d명 · 부대 %d명 · 감시탑 %d명" % [field, cap, roster.available_soldiers(), stationed]
	elif count > cap:
		count = cap
		soldiers = "재편성 중 · 훈련장 정원 %d명 · 부대 %d명 · 감시탑 %d명" % [cap, cap - stationed, stationed]
	squad_label.text = "%d / %d" % [count, cap]
	squad_label.get_parent().tooltip_text = "%s\n훈련장 Lv.%d · 훈련장을 올리면 상한 증가 · U키로 부대 편성" % [soldiers, TrainingGround3D.level_of(TrainingGround3D.find(get_tree()))]
	if roster == null or not squad_window.visible:
		return
	var led: int = roster.squads.filter(func(q): return q.elite_id != "").size()
	var elites: Array = roster.elite_list()
	var bench: Array = roster.bench_list()
	var notes := _deployment_notes(roster, bench, led == roster.squads.size(), fighting)
	squad_summary.text = "%s   |   정예 %d/%d · 부대장 %d/%d · 대기 %d명" % [soldiers, elites.size(), SquadRoster3D.ELITE_SLOTS, led, roster.squads.size(), bench.size()]
	var night := GameTime.get_phase() == GameTime.Phase.NIGHT
	squad_phase.text = "밤 · 편성 보기와 집결·퇴각" if night else "낮 · 부대장 변경 가능"
	if fighting:
		squad_phase.text = "낮 · 남은 적과 교전 중"
	squad_cards.soldiers.text = squad_label.text
	squad_cards.squads.text = "%d / %d" % [roster.squads.size(), TrainingGround3D.MAX_SQUADS]
	squad_cards.elites.text = "%d / %d" % [elites.size(), SquadRoster3D.ELITE_SLOTS]
	squad_cards.leaders.text = "%d / %d" % [led, roster.squads.size()]
	var key := str([night, fighting, notes, cap,
		roster.squads.map(func(q): return [q.id, q.soldiers, DefensePosts3D.post_of_squad(q), q.elite_id, roster.get_actors(q.id).size()]),
		(elites + bench).map(func(m): return [m.id, m.level, m.get_meta("grade", "common")])])
	if key == _squad_key:
		return
	_squad_key = key
	for child in squad_list.get_children():
		squad_list.remove_child(child)
		child.queue_free()
	var info := _label("정예는 개별 출전 · 부대장은 병사를 강화합니다\n부대장이 없어도 부대를 지휘할 수 있습니다", squad_list)
	info.name = "SquadHelp"
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_theme_font_size_override("font_size", 12)
	var elite_names: Array = elites.map(func(m): return m.display_name)
	var bench_names: Array = bench.map(func(m): return m.display_name)
	for child in squad_side.get_children():
		squad_side.remove_child(child)
		child.queue_free()
	if not bench.is_empty():
		_heading(_label("대기 용병 %d" % bench.size(), squad_side), 14)
		for m in bench:
			_side_merc(m, "대기", notes.get(m.id, ""))
		squad_side.add_child(HSeparator.new())
	_heading(_label("개별 출전 정예 %d / %d" % [elite_names.size(), SquadRoster3D.ELITE_SLOTS], squad_side), 14)
	for m in elites:
		_side_merc(m, "정예", notes.get(m.id, ""))
	var elite_line := _muted(_label("개별 출전 정예 %d/%d: %s" % [elite_names.size(), SquadRoster3D.ELITE_SLOTS, ", ".join(elite_names) if not elite_names.is_empty() else "없음"], squad_side), 11)
	elite_line.name = "EliteRoster"
	elite_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var bench_line := _muted(_label("대기 용병: %s" % [", ".join(bench_names) if not bench_names.is_empty() else "없음"], squad_side), 11)
	bench_line.name = "BenchRoster"
	bench_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	squad_side.add_child(HSeparator.new())
	_muted(_label("성벽 수비대(자동 궁수)는 부대·정예와 따로 움직입니다. 방어 진지 변경은 작전판(O)에서.", squad_side), 11).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var phase_hint := _label("밤에는 편성을 볼 수 있고, 부대장 변경은 낮에 가능합니다." if night else "낮에 각 부대의 부대장을 선택하세요.", squad_list)
	if fighting:
		phase_hint.text = "교전 종료 후 부대장을 변경할 수 있습니다. 탑 배치는 즉시 적용됩니다."
	phase_hint.name = "SquadPhaseHint"
	phase_hint.add_theme_font_size_override("font_size", 12)
	for i in roster.squads.size():
		var s: Dictionary = roster.squads[i]
		var card := PanelContainer.new()
		card.name = "SquadCard_" + str(s.id)
		var squad_color := _squad_color(i)
		card.add_theme_stylebox_override("panel", _frame(PALETTE.CARD, squad_color))
		squad_list.add_child(card)
		var col := _column(card)
		var line := _row(col)
		var leader: String = roster.leader_name(s)
		var name_label := _label(s.name + ("  · 부대장 " + leader if leader != "" else "  · 부대장 없음"), line, true)
		name_label.text += "  · " + DefensePosts3D.name_of(DefensePosts3D.post_of_squad(s))
		name_label.add_theme_color_override("font_color", squad_color)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_label("병사 %d / %d" % [s.soldiers, roster.squad_size()], line)
		if night:
			_label("출전 %d명" % roster.get_actors(s.id).size(), line)
		if leader != "":
			var deployment := str(notes.get(s.elite_id, ""))
			if not deployment.is_empty():
				_muted(_label("부대장 " + leader + " · " + deployment, col), 12)
			var bonus: Dictionary = roster.leader_bonus(s)
			_label("부대장 효과: 병사 체력 +%d%% · 공격 +%d" % [roundi((float(bonus.hp_mult) - 1.0) * 100.0), int(bonus.attack)], col)
			var tactic_line := _label(SquadTactics3D.describe(roster._elite_data(s.elite_id)), col)
			if not deployment.is_empty():
				tactic_line.text = "지상 합류 시  ·  " + tactic_line.text
			tactic_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			tactic_line.add_theme_font_size_override("font_size", 12)
		if night:
			var orders := _row(col)
			_button("집결", orders, roster.command_squad.bind(s.id, false))
			_button("퇴각", orders, roster.command_squad.bind(s.id, true))
		else:
			_squad_leader_picker(roster, s, col)
	if roster.squads.is_empty():
		_label("훈련장 레벨만큼 일반병이 %d명씩 부대로 모입니다." % roster.squad_size(), squad_list)
	# 2026-11-18: 부대 상한·훈련장·마을 규모
	var cap_line := _label("부대 %d / %d · 부대당 %d명 (훈련장 Lv.%d) · 일반병 최대 %d" % [roster.squads.size(), TrainingGround3D.MAX_SQUADS, roster.squad_size(),
		TrainingGround3D.level_of(TrainingGround3D.find(get_tree())), TrainingGround3D.soldier_limit(get_tree())], squad_list)
	cap_line.add_theme_font_size_override("font_size", 12)
	var scale_line := _label(TownScale3D.describe(get_tree()) + " · 규모가 오르면 주점에 고등급 정예가 더 자주 옵니다", squad_list)
	scale_line.add_theme_font_size_override("font_size", 12)


## 낮: 용병을 부대장으로 넣거나 내린다(2026-11-17: 정예 5명 밖 용병이 부대장, 다른 용병으로 바꿀 수도 있다).
func _side_merc(m: MercenaryData, role: String, deployment: String) -> void:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _card_frame(false))
	var assigned: Dictionary = _squads().squad_of_elite(m.id) if role == "부대장" else {}
	if not assigned.is_empty():
		var squad_color := _squad_color(_squad_index(str(assigned.id)))
		card.add_theme_stylebox_override("panel", _frame(Color(PALETTE.CARD, 0.8), squad_color))
	squad_side.add_child(card)
	var row := _row(card)
	var look: String = MercSprite3D.look_for(m.id)
	var actor: Node = roster.get_actor(m.id) if is_instance_valid(roster) else null
	if is_instance_valid(actor):
		look = actor._vfx_look
	var image := TextureRect.new()
	image.custom_minimum_size = Vector2(32, 32)
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var atlas := AtlasTexture.new()
	atlas.atlas = load(MercSprite3D.sheet_path(look))
	atlas.region = MercSprite3D.portrait_region(atlas.atlas)
	image.texture = atlas
	row.add_child(image)
	var col := _column(row)
	col.add_theme_constant_override("separation", 0)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label(m.display_name, col).add_theme_font_size_override("font_size", 13)
	_muted(_label("%s · %s · Lv.%d" % [MercCandidates.GRADE_NAMES.get(str(m.get_meta("grade", "common")), "일반"), m.get_class_name_ko(), m.level], col), 11)
	var note := _label(deployment, col)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_font_size_override("font_size", 12)
	var tag := _label(role, row, true)
	tag.add_theme_font_size_override("font_size", 11)
	tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER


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
	pick.disabled = choices.is_empty() or _reforming_after_battle(roster)
	pick.tooltip_text = "용병을 부대장으로 넣으면 부대 병사가 강해집니다(등급이 높을수록, 주점 업그레이드로 더). 정예를 넣으면 대기 용병이 정예 자리로 올라갑니다." if not choices.is_empty() else "넣을 용병이 없습니다"
	if _reforming_after_battle(roster):
		pick.tooltip_text = "남은 적을 물리친 뒤 바꿀 수 있습니다"
	row.add_child(pick)
	pick.item_selected.connect(func(index: int):
		if _reforming_after_battle(roster) or GameTime.get_phase() != GameTime.Phase.DAY:
			return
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
	context_panel.add_theme_stylebox_override("panel", DESIGN.box(Color(PALETTE.BG, 0.94), PALETTE.EDGE, 10))
	context = _column(context_panel)
	context.add_theme_constant_override("separation", 6)


# ── 알림 ──────────────────────────────────────────────────

func _build_events() -> void:
	events = VBoxContainer.new()
	events.name = "EventLog"
	events.mouse_filter = Control.MOUSE_FILTER_IGNORE
	events.alignment = BoxContainer.ALIGNMENT_BEGIN
	events.add_theme_constant_override("separation", 2)
	add_child(events)
	for i in 4:
		var label := _label("", events)
		label.add_theme_font_size_override("font_size", 14)
		label.add_theme_constant_override("outline_size", 4)
		label.add_theme_color_override("font_outline_color", Color(PALETTE.BG, 0.85))
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.hide()


# ── 기능 버튼 줄 ──────────────────────────────────────────

## hud.gd가 언어 변경 때 다시 부른다. 이름과 단축키는 아이콘의 툴팁에 표시한다.
func _build_navigation() -> void:
	if dock != null:
		remove_child(dock)
		dock.queue_free()
	management_buttons.clear()
	dock = PanelContainer.new()
	dock.name = "Dock"
	dock.add_theme_stylebox_override("panel", _frame())
	dock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dock)
	var row := _row(dock)
	row.add_theme_constant_override("separation", 4)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# [이름, 단축키, 아이콘(ui/icons/dock_*.png), 동작]. 빈 칸은 묶음 구분선.
	var entries := [
		["건설", "B", "build", _send_action.bind("build"), "day"],
		["옮기기", "G", "move", begin_move, "day"],
		["생산", "", "production", _open_management.bind("village_supply_ui"), "day"],
		[],
		["고용", "", "recruit", func(): TavernInteriorUI.open_in(get_tree()), "day"],
		["여관", "", "inn", _open_management.bind("inn_roster_ui"), "day"],
		["용병", "Tab", "mercenary", toggle_elites, "any"],
		[],
		["부대 편성", "U", "squad", toggle_squad_window, "any"],
		["작전", "O", "ops", toggle_operations_board, "any"],
		[],
		["원정", "P", "expedition", _send_action.bind("dungeon_prep"), "any"],
		["지도", "M", "map", _send_action.bind("world_map"), "any"],
		["기록", "L", "ledger", _send_action.bind("death_ledger"), "any"],
		[],
		["메뉴", "Esc", "menu", _send_action.bind("ui_cancel"), "any"],
	]
	var night := GameTime.get_phase() == GameTime.Phase.NIGHT
	var visible_entries: Array = []
	var separator_pending := false
	for entry in entries:
		if entry.is_empty():
			separator_pending = not visible_entries.is_empty()
			continue
		if night and str(entry[4]) == "day":
			continue
		if separator_pending and not visible_entries.is_empty():
			visible_entries.append([])
		separator_pending = false
		visible_entries.append(entry)
	entries = visible_entries
	for entry in entries:
		if entry.is_empty():
			var gap := Control.new()
			gap.custom_minimum_size.x = 7
			gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row.add_child(gap)
			continue
		var button := _button("", row, entry[3])
		button.name = "Dock_" + entry[2]
		button.icon = load("res://ui/icons/dock_%s.png" % entry[2])
		button.expand_icon = true
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		button.add_theme_color_override("icon_disabled_color", Color(1, 1, 1, 0.36))
		button.custom_minimum_size = Vector2(44, 44)
		button.set_meta("label", entry[0] + (" (%s)" % entry[1] if entry[1] != "" else ""))
		button.tooltip_text = button.get_meta("label")
		if entry[0] in ["고용", "여관", "생산"]:
			management_buttons.append(button)
	if top != null:
		_layout()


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
	return elites_open or UnitCommand3D.battle_on(get_tree())


func _town_gates() -> Array:
	var out: Array = get_tree().get_nodes_in_group("gates_3d").filter(func(g): return is_instance_valid(g) and g.get("passage_size") != null)
	var order := {"west": 0, "north": 1, "east": 2, "south": 3}
	out.sort_custom(func(a, b): return order.get(a.get_direction(), 9) < order.get(b.get_direction(), 9))
	return out


func _refresh_gate_list(night: bool) -> void:
	if gate_list == null:
		return
	var gates := _town_gates() if night else []
	var key := ",".join(gates.map(func(g): return "%s%d/%d" % [g.get_direction(), g.state, int(10.0 * g.current_hp / maxf(g.max_hp, 1))]))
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
		var line := _row(gate_list)
		line.add_theme_constant_override("separation", 8)
		var info := _column(line)
		info.add_theme_constant_override("separation", 2)
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var top_line := _row(info)
		var ratio := float(gate.current_hp) / maxf(gate.max_hp, 1)
		var title := _label(name_ko, top_line)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var pct := _label("파괴" if gate.is_breached() else "%d%%" % int(ratio * 100.0), top_line)
		pct.add_theme_font_size_override("font_size", 12)
		pct.add_theme_color_override("font_color", PALETTE.BAD if gate.is_breached() or ratio < 0.5 else PALETTE.TEXT)
		_muted(_label("—" if gate.is_breached() else ("열림" if gate.is_open() else "닫힘"), top_line), 12)
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0, 3)
		bar.max_value = 1.0
		bar.step = 0.0
		bar.value = 0.0 if gate.is_breached() else ratio
		bar.add_theme_stylebox_override("fill", DESIGN.bar_fill(PALETTE.BAD if ratio < 0.5 else PALETTE.GOOD))
		info.add_child(bar)
		var b: Button
		if gate.is_breached():
			b = _flat("파괴", line, select_gate.bind(gate))
			b.disabled = true
			b.tooltip_text = "%s: 파괴됨 · 낮에 수리" % name_ko
		else:
			b = _flat("닫기" if gate.is_open() else "열기", line, func(): gate.set_open(not gate.is_open()))
			b.tooltip_text = "%s: 지금 %s. 눌러서 %s" % [name_ko, "열림" if gate.is_open() else "닫힘", "닫기" if gate.is_open() else "열기"]
		b.name = "Gate_" + gate.get_direction()
		b.custom_minimum_size = Vector2(52, 28)
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER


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
	if top == null or resource_panel == null or dock == null or map == null:
		return
	var size := get_viewport_rect().size
	var night := UnitCommand3D.battle_on(get_tree())
	var margin := 12.0
	top.size = top.get_combined_minimum_size()
	top.position = Vector2(margin, 10.0)
	resource_panel.size = resource_panel.get_combined_minimum_size()
	resource_panel.position = Vector2(size.x - resource_panel.size.x - margin, 12.0)
	var forecast_left := top.position.x + top.size.x + margin
	var forecast_right := resource_panel.position.x - margin
	var forecast_space := forecast_right - forecast_left
	forecast_panel.visible = forecast_space >= 190.0
	if forecast_panel.visible:
		var forecast_width := minf(460.0, forecast_space)
		forecast_panel.size = Vector2(forecast_width, maxf(38.0, forecast_panel.get_combined_minimum_size().y))
		forecast_panel.position = Vector2(forecast_left + (forecast_space - forecast_width) * 0.5, 10.0)
	dock.size = dock.get_combined_minimum_size()
	dock.position = Vector2(roundf((size.x - dock.size.x) / 2.0), size.y - dock.size.y - 8.0)
	var floor_y := dock.position.y - 8.0
	var clock_bottom := top.position.y + top.size.y
	var status_top := resource_panel.position.y + resource_panel.size.y + 8.0
	# 오른쪽 방어 요약과 성문 목록·미니맵, 왼쪽 이벤트 로그.
	gate_summary.visible = night and not gate_summary.text.is_empty()
	gate_summary.size = Vector2.ZERO
	var gs := gate_summary.get_combined_minimum_size() + Vector2(16, 0)
	gate_summary.size = gs
	gate_summary.position = Vector2(size.x - gs.x - margin, status_top)
	var right_top := gate_summary.position.y + gs.y + 6.0 if gate_summary.visible else status_top
	gate_panel.visible = gate_summary.visible and gates_open and gate_list.get_child_count() > 0
	gate_panel.size = Vector2(250, 0)
	gate_panel.position = Vector2(size.x - 250 - margin, right_top)
	if gate_panel.visible:
		right_top += gate_panel.get_combined_minimum_size().y + 6.0
	map.visible = night and GameSettings.show_minimap
	map.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	map.size = Vector2(184, 140)
	map.position = Vector2(size.x - 184 - margin, right_top)
	events.position = Vector2(margin, clock_bottom + 8.0)
	var events_width := minf(360.0, maxf(0.0, size.x * 0.5 - 2.0 * margin))
	events.size = Vector2(events_width, 0)
	# 왼쪽 아래 로스터
	elite_panel.visible = elites_visible()
	elite_commands.visible = night and not unit_panel.visible
	retreat_flag_button.visible = not unit_panel.visible
	elite_panel.size = Vector2.ZERO
	elite_panel.position = Vector2(margin, floor_y - elite_panel.get_combined_minimum_size().y)
	# 오른쪽 아래: 선택 창, 그 위에 선택 병력 명령(한 열로 붙인다)
	var right_w := minf(RIGHT_W, size.x - elite_panel.get_combined_minimum_size().x - 3.0 * margin) if elite_panel.visible else RIGHT_W
	right_w = maxf(right_w, 280.0)
	# 한 덩어리로 보이게: 위는 선택 대상 정보, 바로 아래(바닥 쪽)에 선택 병력 명령. 맞닿는 테두리는 한 줄만.
	var unit_h := 0.0
	if unit_panel != null:
		unit_panel.visible = unit_panel.visible and night
		unit_panel.size = Vector2(right_w, 0)
		if unit_panel.visible:
			unit_h = unit_panel.get_combined_minimum_size().y
		unit_panel.position = Vector2(size.x - right_w - margin, floor_y - unit_h)
	var joined := unit_h > 0.0 and context_panel.visible
	var context_style := context_panel.get_theme_stylebox("panel") as StyleBoxFlat
	if context_style != null:
		context_style.border_width_bottom = 0 if joined else 1
	context_panel.size = Vector2(right_w, 0)
	var context_h := context_panel.get_combined_minimum_size().y
	context_panel.position = Vector2(size.x - right_w - margin, maxf(status_top, floor_y - unit_h - context_h))
	# 펼친 성문 목록·미니맵이 오른쪽 아래 창과 겹치면 미니맵부터 접는다.
	var lowest := context_panel.position.y if context_panel.visible else floor_y - unit_h
	if map.visible and context_panel.visible and map.position.y + map.size.y + 6.0 > lowest:
		map.visible = false
	if gate_panel.visible and gate_panel.position.y + gate_panel.get_combined_minimum_size().y + 6.0 > lowest:
		gate_panel.visible = false
	var window_top := maxf(clock_bottom, status_top) + 8.0
	var window_height := floor_y - window_top
	squad_window.size = Vector2(minf(1120.0, size.x - 2.0 * margin), minf(650.0, window_height))
	squad_window.position = Vector2((size.x - squad_window.size.x) / 2.0, window_top + (window_height - squad_window.size.y) / 2.0)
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
	var left := maxf(0.0, GameTime.get_phase_duration() - GameTime.get_phase_elapsed())
	date_label.text = "%d일차 · %s" % [GameTime.get_day_number(), "밤" if night else "낮"]
	time_label.text = "%s %d:%02d" % ["새벽까지" if night else "해 질 녘까지", int(left) / 60, int(left) % 60]
	time_label.tooltip_text = "" if night else " · ".join(_tonight_preview())
	_refresh_threat_forecast(night)
	dial.queue_redraw()
	dial.tooltip_text = time_label.text if night else time_label.tooltip_text
	var scale := GameTime.get_time_scale()
	for b in speed_buttons:
		b.set_pressed_no_signal(is_equal_approx(scale, [GameTime.TIME_SCALE_PAUSE, GameTime.TIME_SCALE_1X, GameTime.TIME_SCALE_2X][speed_buttons.find(b)]))
	_refresh_unit_panel()
	_refresh_gate_list(night)
	for id in resource_labels:
		resource_labels[id].text = str(_resource_amount(id))
	_refresh_defense_status(night)
	_refresh_cards()
	var key := _context_signature()
	if context_key != key:
		_refresh_context()
	_refresh_work_site_status(night)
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


func _refresh_defense_status(night: bool) -> void:
	var gates := get_tree().get_nodes_in_group("gates_3d")
	if not night:
		gate_warnings.clear()
	var standing := 0
	var critical := false
	for gate in gates:
		if not gate.breached.is_connected(_gate_breached):
			gate.breached.connect(_gate_breached)
		var ratio := float(gate.current_hp) / maxf(gate.max_hp, 1)
		var band := 3 if ratio < 0.25 else (2 if ratio < 0.5 else (1 if ratio < 0.75 else 0))
		if band > int(gate_warnings.get(gate.get_instance_id(), 0)):
			gate_warnings[gate.get_instance_id()] = band
			_event("%s %s (%d%%)" % [_gate_name(gate.get_direction()), ["", "공격받는 중", "흔들린다", "곧 뚫린다!"][band], int(ratio * 100.0)], true)
		var breached: bool = gate.is_breached()
		standing += int(not breached)
		critical = critical or breached or ratio < 0.5
	var status: Array[String] = []
	var core := _defense_core()
	if core != null:
		if not core.defense_failed.is_connected(_core_failed):
			core.defense_failed.connect(_core_failed)
		status.append("거점 %d/%d" % [core.current_hp, core.max_hp])
		critical = critical or core.current_hp < core.max_hp * 0.35
		core_alert.visible = not core.alive and not _alert_dismissed
	if not gates.is_empty():
		status.append("성문 %d/%d" % [standing, gates.size()])
	gate_summary.text = " · ".join(status)
	gate_summary.disabled = gates.is_empty()
	var status_color: Color = PALETTE.BAD if critical else PALETTE.TEXT
	gate_summary.add_theme_color_override("font_color", status_color)
	gate_summary.add_theme_color_override("font_disabled_color", status_color)
	if night:
		var details := _raid_details()
		if not gates.is_empty():
			details.append("클릭하면 성문 목록을 펼칩니다")
		gate_summary.tooltip_text = "\n".join(details)


func _raid_details() -> Array[String]:
	var details: Array[String] = ["남은 적 %d" % get_tree().get_nodes_in_group("enemies_3d").size()]
	var spawner := get_tree().get_first_node_in_group("first_encounter_spawner_3d")
	if spawner != null and spawner.has_method("surge_status"):
		var surge: Dictionary = spawner.surge_status()
		if int(surge.total) > 0 and float(surge.next_in) >= 0.0:
			var seconds := int(surge.next_in)
			details.append("다음 습격 %d:%02d (대기 %d)" % [seconds / 60, seconds % 60, int(surge.waiting)])
	return details


## 낮 시간 표시의 툴팁에 습격 방향과 수를 표시한다.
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
	out.append("오늘 밤 습격 예상")
	for dir in counts:
		out.append("%s %d" % [{"west": "서쪽", "north": "북쪽", "east": "동쪽", "south": "남쪽"}.get(dir, dir), counts[dir]])
	if strong > 0:
		out.append("강적 %d" % strong)
	return out


func _refresh_threat_forecast(night: bool) -> void:
	var tone := "normal"
	if night:
		var enemies := get_tree().get_nodes_in_group("enemies_3d").size()
		var details := _raid_details()
		if enemies > 0:
			forecast_label.text = "방어 중 · 남은 적 %d" % enemies
			tone = "critical"
		elif details.size() > 1:
			forecast_label.text = "밤 방어 · " + details[1]
			tone = "warning"
		else:
			forecast_label.text = "밤 방어 · 현재 위협 없음"
	else:
		var preview := _tonight_preview()
		if preview.size() > 1 and preview[0] == "오늘 밤 습격 예상":
			forecast_label.text = "오늘 밤 습격 · " + " · ".join(preview.slice(1))
			tone = "warning"
		else:
			forecast_label.text = preview[0] if not preview.is_empty() else "오늘 밤 정보 없음"
	var tone_key := str(forecast_panel.get_meta("tone", ""))
	if tone != tone_key:
		forecast_panel.set_meta("tone", tone)
		var border: Color = PALETTE.BAD if tone == "critical" else (PALETTE.ACCENT if tone == "warning" else PALETTE.EDGE)
		forecast_panel.add_theme_stylebox_override("panel", _frame(Color(PALETTE.BG, 0.94), border))
		forecast_label.add_theme_color_override("font_color", PALETTE.BAD if tone == "critical" else PALETTE.TEXT)
	forecast_panel.tooltip_text = forecast_label.text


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
		card.button.tooltip_text = "%d. %s  %s Lv.%d\nHP %d / %d · %s\nAlt+%d" % [i + 1, merc.display_name, merc.get_class_name_ko(), merc.level, int(card.hp.value), merc.max_hp, card.status.text, i + 1]
		card.name.text = merc.display_name
		card.sub.text = "%s · Lv.%d" % [merc.get_class_name_ko(), merc.level]
		card.button.text = merc.display_name
		var low: bool = card.hp.value < merc.max_hp * 0.35
		if not card.hp.has_meta("low") or card.hp.get_meta("low") != low:
			card.hp.set_meta("low", low)
			card.hp.add_theme_stylebox_override("fill", DESIGN.bar_fill(PALETTE.BAD if low else PALETTE.GOOD))
		var picked := selected_id == merc.id
		if not card.panel.has_meta("picked") or card.panel.get_meta("picked") != picked:
			card.panel.set_meta("picked", picked)
			card.panel.add_theme_stylebox_override("panel", _card_frame(picked))
		var look: String = actor._vfx_look if is_instance_valid(actor) else MercSprite3D.look_for(merc.id)
		if card.button.get_meta("look", "") != look:
			var atlas := AtlasTexture.new()
			atlas.atlas = load(MercSprite3D.sheet_path(look))
			atlas.region = MercSprite3D.portrait_region(atlas.atlas)
			card.button.icon = atlas
			card.button.set_meta("look", look)
	if mercs.is_empty():
		cards[0].panel.visible = false
	elite_title.text = "정예 용병 %d/%d" % [mercs.size(), cards.size()]
	_refresh_squad_row()


func _select_slot(index: int) -> void:
	selected_id = cards[index].id
	selected_building = null
	_refresh_context()
	# 밤에는 초상을 눌러도 지휘 선택이 된다(Shift 없이 하나만).
	var actor: Node = roster.get_actor(selected_id) if is_instance_valid(roster) else null
	if unit_command != null and is_instance_valid(actor) and UnitCommand3D.battle_on(get_tree()):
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
	work_site_production = null
	work_site_worker_states.clear()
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
		_window_header(merc.display_name, "%s %s Lv.%d" % [MercCandidates.GRADE_NAMES.get(merc.get_meta("grade", ""), ""), merc.get_class_name_ko(), merc.level], portrait)
		_window_bar(PALETTE.GOOD)
		context_info.text = "HP"
		var detail := _flat("용병 상세", context, func(): MercDetailWindow3D.open_in(get_tree(), selected_id))
		detail.name = "MercDetailButton"
		detail.tooltip_text = "용병 상세 · 능력치 · 스킬 · 룬 · 장비"
		var squads := _squads()
		var slots := Runes3D.slot_count(merc, squads != null and squads.role_of(merc.id) == "leader")
		var runes: Array = Runes3D.active(get_tree(), merc).map(func(id): return Runes3D.name_of(id))
		while runes.size() < slots:
			runes.append("—")
		var rune_line := _muted(_label("룬   " + "  ·  ".join(runes) if slots > 0 else "룬 칸 없음", context), 12)
		rune_line.name = "RuneSummary"
	elif is_instance_valid(selected_building) and selected_building is WatchTower3D:
		context_panel.visible = true
		_tower_window(selected_building)
	elif is_instance_valid(selected_building) and (selected_building is Gate3D or selected_building.has_method("get_core_type")):
		context_panel.visible = true
		if selected_building is Gate3D:
			_window_header(_gate_name(selected_building.get_direction()), "파괴됨" if selected_building.is_breached() else ("열림" if selected_building.is_open() else "닫힘"), null)
			_window_bar(PALETTE.ACCENT)
			if not selected_building.is_breached():
				var toggle := _button("열기 / 닫기", context, _toggle_gate)
				toggle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_repair_section()
		else:
			var level := CoreUpgrades.level_of(selected_building) if CoreUpgrades.supports(selected_building) else 1
			_window_header(selected_building.get_building_label(), "Lv.%d" % level, null)
			if selected_building.get_core_type() == "keep":
				_window_bar(PALETTE.BAD)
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
		_work_site_window(selected_building)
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
		var effect := _label("부대당 %d명 → %d명 · 일반병 최대 %d → %d" % [TrainingGround3D.SQUAD_SIZES[level], TrainingGround3D.SQUAD_SIZES[level + 1],
			TrainingGround3D.MAX_SQUADS * TrainingGround3D.SQUAD_SIZES[level], TrainingGround3D.MAX_SQUADS * TrainingGround3D.SQUAD_SIZES[level + 1]], context)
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
	var tiers := [Runes3D.BASE, Runes3D.REACTIONS.map(func(rx): return rx[2]), Runes3D.FUSED.slice(6)]
	for tier in tiers.size():
		var names := PackedStringArray()
		for id in tiers[tier]:
			names.append(Runes3D.name_of(id).trim_suffix("의 룬") if tier == 0 or Runes3D.is_known(tree, id) else "？")
		var line := _label(["기본", "중급", "상위"][tier] + "  ·  " + " / ".join(names), context)
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_section("룬 새기기  ·  %s" % Runes3D.cost_text(Runes3D.CARVE_COST))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	context.add_child(grid)
	for id in Runes3D.BASE:
		var b := _button(Runes3D.name_of(id), grid, _rune_craft.bind("carve", id, [], Runes3D.craft_id()))
		b.name = "RuneCarve_" + id
		var block := Runes3D.carve_block(tree, id)
		b.disabled = block != ""
		b.tooltip_text = block if block != "" else str(Runes3D.DEFS[id].desc)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_section("룬 합성 (Lv.2)  ·  %s" % Runes3D.cost_text(Runes3D.FUSE_COST))
	for rx in Runes3D.REACTIONS + Runes3D.UPPER:
		if rx == Runes3D.UPPER.front():
			_section("상위 합성 (Lv.3) · 소모할 조합 선택")
			for cost in [Runes3D.TRI_COST, Runes3D.UPPER_COST]:
				_label(("3원소  " if cost == Runes3D.TRI_COST else "4원소  ") + Runes3D.cost_text(cost), context)
		var upper: bool = Runes3D.UPPER.has(rx)
		var recipe := [rx[0], rx[1]]
		var block := Runes3D.fuse_block(tree, rx[2], recipe)
		var short := func(id: String) -> String: return Runes3D.name_of(id).trim_suffix("의 룬")
		var text := "%s + %s → %s" % [short.call(rx[0]), short.call(rx[1]), short.call(rx[2])]
		if upper:
			text += " (Lv.3)"
			if not Runes3D.is_known(tree, rx[0]) or not Runes3D.is_known(tree, rx[1]):
				text = "??? · 중급 두 종류 발견 필요"
		elif not Runes3D.is_known(tree, rx[2]):
			text = "??? (반응을 발견하세요)"
		var b := _button(text, context, _rune_craft.bind("fuse", rx[2], recipe, Runes3D.craft_id()))
		b.name = "RuneFuse_" + rx[2] + ("" if recipe == Runes3D.recipe_of(rx[2]) else "_" + rx[0] + "_" + rx[1])
		b.disabled = block != ""
		b.tooltip_text = (block + " · " if block != "" else "") + ("" if text.begins_with("???") else Runes3D.describe([rx[2]])) + " · " + Runes3D.cost_text(Runes3D.price(rx[2]))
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


func _rune_craft(action: String, id: String, recipe := [], request := "") -> void:
	var tree := get_tree()
	match action:
		"carve":
			if Runes3D.carve(tree, id, request):
				_event("%s을(를) 새겼다" % Runes3D.name_of(id), false)
		"fuse":
			if Runes3D.fuse(tree, id, recipe, request):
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
	var night := GameTime.get_phase() == GameTime.Phase.NIGHT
	var workers := WorkerRoster.get_workers_for_workplace(farm)
	_window_header("농장", farm.crop_definition.display_name, null)
	_work_site_production_row(farm.crop_definition.raw_resource_id, "작물 상태")
	_work_site_worker_list(farm, workers, night)
	if not destroyed:
		if not night and farm.has_available_slot():
			_work_site_assignment(farm, "농장")
		var crops := _row(context)
		_muted(_label("재배 작물", crops), 13).size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var selector := OptionButton.new()
		selector.name = "FarmCropSelect"
		selector.disabled = night
		selector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		crops.add_child(selector)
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
	_refresh_work_site_status(night)
	_repair_section()


const QUARRY_SITE := preload("res://scripts/medieval_quarry_site_3d.gd")


func _work_site_window(site: Workplace3D) -> void:
	var info := QUARRY_SITE.info_of(site)
	var workers := QUARRY_SITE.miners_of(site)
	var level := QUARRY_SITE.level_of(site)
	var night := GameTime.get_phase() == GameTime.Phase.NIGHT
	var has_room := site.has_available_slot()
	_window_header(info.title, "Lv.%d" % level, null)
	var product := "stone" if site is Quarry3D else "wood"
	_work_site_production_row(product, "%s 생산" % RESOURCE_NAMES[product])
	_work_site_worker_list(site, workers, night)
	if not night and has_room:
		_work_site_assignment(site, info.title)
	_refresh_work_site_status(night)

	var hire_reason := QUARRY_SITE.hire_block_reason(site)
	var hire := _button("%s 고용 · %s" % [info.worker, TownBuilder3D.cost_text(QUARRY_SITE.HIRE_COST)], context, func():
		if QUARRY_SITE.hire(site):
			_event("%s에 %s를 고용했습니다" % [info.title, info.worker], false)
		_refresh_context())
	hire.name = "WorkSiteHire"
	hire.visible = has_room
	hire.disabled = not hire_reason.is_empty()
	hire.tooltip_text = hire_reason
	if not night and has_room and not hire_reason.is_empty():
		_muted(_label(hire_reason, context), 12)

	var cost := QUARRY_SITE.next_cost(site)
	var upgrade_reason := QUARRY_SITE.upgrade_block_reason(site)
	var upgrade := _flat("최고 단계" if cost.is_empty() else "작업장 확장 · Lv.%d" % (level + 1), context, func():
		if QUARRY_SITE.upgrade(site):
			SoundBank.play(self, "ui_confirm")
			_event("%s Lv.%d" % [info.title, QUARRY_SITE.level_of(site)], false)
		_refresh_context())
	upgrade.name = "WorkSiteUpgrade"
	upgrade.alignment = HORIZONTAL_ALIGNMENT_LEFT
	upgrade.disabled = not upgrade_reason.is_empty()
	upgrade.tooltip_text = upgrade_reason if upgrade.disabled else "작업 자리 2개 추가"
	if not cost.is_empty():
		_muted(_label("%s · 작업 자리 +2" % TownBuilder3D.cost_text(cost), context), 12)


func _work_site_production_row(product: String, title: String) -> void:
	var production := _panel(context)
	var row := _row(production)
	ItemIcons.add_icon(row, product, 20)
	_label(title, row).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	work_site_production = _muted(_label("", row), 13)
	work_site_production.name = "WorkSiteProduction"


func _work_site_worker_list(site: Workplace3D, workers: Array, night: bool) -> void:
	var crew := _row(context)
	_muted(_label("작업 인원", crew), 13).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var capacity := _heading(_label("%d / %d명" % [workers.size(), site.get_slot_capacity()], crew), 14)
	capacity.name = "WorkSiteCapacity"
	for worker in workers:
		_work_site_worker_row(site, worker, night)


func _work_site_worker_row(site: Workplace3D, worker: WorkerData, night: bool) -> void:
	var row := _row(context)
	var name_label := _label(worker.display_name, row)
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var state := _muted(_label("", row), 12)
	state.custom_minimum_size.x = 54.0
	work_site_worker_states[worker] = state
	var release := _flat("배치 해제", row, func():
		if GameTime.get_phase() == GameTime.Phase.DAY and worker.get_workplace() == site:
			WorkerRoster.unassign(worker)
		_refresh_context())
	release.name = "WorkSiteRelease_" + worker.id
	release.disabled = night
	release.tooltip_text = "낮에만 배치 변경" if night else "광장 대기 인력으로 돌려보냅니다"
	if site is Farm3D:
		return
	var more := MenuButton.new()
	more.text = "⋯"
	more.disabled = night
	more.tooltip_text = "일꾼 관리"
	more.get_popup().add_item("해고")
	more.get_popup().id_pressed.connect(func(_id: int):
		if GameTime.get_phase() == GameTime.Phase.DAY and worker.get_workplace() == site:
			QUARRY_SITE.dismiss(site, worker)
		_refresh_context())
	row.add_child(more)


func _available_site_workers(site: Workplace3D) -> Array[WorkerData]:
	var waiting := WorkerRoster.get_unassigned()
	if site is Farm3D:
		return waiting.filter(func(worker): return worker.job == WorkerData.Job.FARMER and WorkerRoster.get_actor(worker) == null)
	return waiting


func _work_site_assignment(site: Workplace3D, title: String) -> void:
	var waiting := _available_site_workers(site)
	if waiting.is_empty():
		_muted(_label("대기 농부 없음 · 주점에서 고용" if site is Farm3D else "대기 인력 없음", context), 12)
		return
	var row := _row(context)
	var picker := OptionButton.new()
	picker.name = "WorkSiteCandidates"
	picker.fit_to_longest_item = false
	picker.clip_text = true
	picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	picker.tooltip_text = "광장의 대기 인력"
	row.add_child(picker)
	for worker in waiting:
		picker.add_item(worker.display_name)
		picker.set_item_metadata(picker.item_count - 1, worker.id)
	var assign := _button("배치", row, func():
		var worker := WorkerRoster.get_worker(str(picker.get_selected_metadata()))
		if GameTime.get_phase() == GameTime.Phase.DAY and worker != null and not worker.is_assigned():
			var assigned := false
			if is_instance_valid(site) and site is Farm3D:
				assigned = worker.job == WorkerData.Job.FARMER and not SiegeTarget3D.is_destroyed(site) and WorkerRoster.assign(worker, site)
			elif is_instance_valid(site):
				assigned = WorkerRoster.move_to_site(worker, site)
			if assigned:
				_event("%s · %s 배치" % [worker.display_name, title], false)
			else:
				_event("%s에 배치할 수 없습니다" % title, true)
		_refresh_context())
	assign.name = "WorkSiteAssign"
	assign.add_theme_stylebox_override("normal", _frame(PALETTE.PRESSED, PALETTE.EDGE))


func _refresh_work_site_status(night: bool) -> void:
	if not is_instance_valid(work_site_production):
		return
	var active := 0
	for worker in work_site_worker_states:
		var actor := WorkerRoster.get_actor(worker) as WorkerActor3D
		var working: bool = not night and is_instance_valid(actor) and actor.home_mode == 0 and (actor.is_gathering() if actor is Farmer3D else actor.is_working())
		active += int(working)
		var state := work_site_worker_states[worker]
		state.text = "휴식" if night else ("작업 중" if working else "준비 중")
		if not night and actor is Farmer3D:
			state.text = "운반 중" if actor.carried_amount > 0 else ("수확 중" if working else "재배 중")
	var summary := "배치 대기"
	if not work_site_worker_states.is_empty():
		if night:
			summary = "야간 휴식"
		elif active > 0:
			summary = "%d명 작업 중" % active
		else:
			summary = "작업 준비 중"
	var color: Color = PALETTE.GOOD if active > 0 else PALETTE.MUTED
	if selected_building is Farm3D:
		var farm := selected_building as Farm3D
		if SiegeTarget3D.is_destroyed(farm):
			summary = "생산 중단"
			color = PALETTE.BAD
		else:
			var ripe := farm.get_crops().filter(func(crop): return crop.is_ready()).size()
			summary = "수확 가능 %d칸" % ripe if ripe > 0 else "재배 중"
			color = PALETTE.GOOD if ripe > 0 else PALETTE.MUTED
	work_site_production.text = summary
	work_site_production.add_theme_color_override("font_color", color)


## 감시탑: 일반병(훈련장 상한을 부대와 나눠 씀)과 원거리 정예 1명. 배치는 낮에만.
func _reforming_after_battle(squads: Node) -> bool:
	return GameTime.get_phase() == GameTime.Phase.DAY and squads != null and not squads._actors.is_empty()


func _tower_soldier_hint(tower: WatchTower3D) -> String:
	var squads := _squads()
	if _reforming_after_battle(squads):
		return "탑 배치는 즉시 적용 · 부대는 교전 종료 후 재편성"
	if tower.soldiers > 0:
		return "용병으로 교체하면 일반병 1명이 부대로 돌아갑니다."
	if tower.soldier_block_reason() != "":
		return tower.soldier_block_reason()
	if squads != null and squads.total_soldiers() >= tower.spare_soldiers():
		return "부대에서 일반병 1명을 옮깁니다."
	return "일반병 1명을 감시탑에 배치합니다."


func _tower_skills(elite: MercenaryData, active: bool) -> String:
	var rows := PackedStringArray()
	var automatic := PackedStringArray()
	for slot in ElementSkills3D.slots_for(elite):
		var title := str(slot.def.name)
		var kind := str(slot.def.get("kind", ""))
		if kind in ["passive", "trigger"]:
			title += " (패시브)" if kind == "passive" else " (조건부)"
		if elite.level < int(slot.unlock):
			rows.append("%s · 잠김 · Lv.%d" % [title, slot.unlock])
		elif kind in ["passive", "trigger"]:
			rows.append(title)
		else:
			automatic.insert(0, ("탑에서 자동 사용 · " if active else "수리 후 자동 사용 · ") + title)
	if automatic.is_empty():
		automatic.append("해금된 자동 스킬 없음 · 기본 공격" if active else "해금된 자동 스킬 없음 · 수리 후 기본 공격")
	return "\n".join(automatic + rows)


func _tower_window(tower: WatchTower3D) -> void:
	# 감시탑 하나에 한 명: 일반병 1명 또는 원거리 정예 1명(2026-11-05 사용자 결정).
	var elite := tower.get_elite()
	var who := elite.display_name if elite != null else ("일반병" if tower.soldiers > 0 else "비어 있음")
	var mage_tower := tower is MageTower3D
	_window_header(tower.title(), "탑 위: %s" % who if tower.is_active() else "무너짐 · 수리 전 사격 중지 · %s" % who, null)
	# 2026-11-25: 감시탑도 부서진다. 손상됐으면 다른 건물처럼 낮에 수리.
	_repair_section()
	var night := GameTime.get_phase() != GameTime.Phase.DAY
	if night:
		var note := _label("밤에는 배치를 바꿀 수 없습니다", context)
		note.add_theme_font_size_override("font_size", 12)
	if elite != null:
		var grade := str(elite.get_meta("grade", "common"))
		_label("%s · %s · %s · Lv.%d" % [elite.display_name, elite.get_class_name_ko(), MercCandidates.GRADE_NAMES.get(grade, grade), elite.level], context, true)
		var skill_line := _label(_tower_skills(elite, tower.is_active()), context)
		skill_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		skill_line.add_theme_font_size_override("font_size", 12)
		if mage_tower:
			# 2026-12-11 마력탑: 기본 공격이 구슬을 거쳐 범위 피해가 된다(값은 임시).
			var orb_line := _label("기본 공격 · 마력 구슬 · 사거리 %d · 반경 %.1f 범위 피해 (공격력 x%.1f)" % [int(MageTower3D.ORB_RANGE), MageTower3D.ORB_SPLASH, MageTower3D.ORB_POWER], context)
			orb_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			orb_line.add_theme_font_size_override("font_size", 12)
		var down := _button("탑에서 내리기", context, func():
			tower.unstation_elite()
			_refresh_context())
		down.disabled = night
		return
	if mage_tower:
		var hint := _label("마법사 1명이 오르면 구슬이 깨어나 밤에 범위 공격을 합니다", context)
		hint.add_theme_font_size_override("font_size", 12)
	elif tower.soldiers > 0:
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
	if not mage_tower and not night:
		_muted(_label(_tower_soldier_hint(tower), context), 12).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if mage_tower:
		_section("마법사 올리기")
	else:
		_section("원거리 정예로 바꾸기 (궁수·마법사)" if tower.soldiers > 0 else "원거리 정예 올리기 (궁수·마법사)")
	var options := tower.eligible_elites()
	if not night and UnitCommand3D.battle_on(get_tree()):
		_muted(_label("지상에서 교전 중인 용병은 전투가 끝나면 배치할 수 있습니다.", context), 12).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	elif options.is_empty():
		var none := _label("올릴 수 있는 %s가 없습니다 (주점에서 고용)" % ("마법사" if mage_tower else "궁수·마법사"), context)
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
		frame.add_theme_stylebox_override("panel", _frame(PALETTE.BG, PALETTE.EDGE))
		head.add_child(frame)
		var image := TextureRect.new()
		image.texture = portrait
		image.custom_minimum_size = Vector2(32, 32)
		image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		image.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		frame.add_child(image)
	var names := _column(head)
	names.add_theme_constant_override("separation", 0)
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	context_title = _heading(_label(title, names), 15)
	var sub := _label(subtitle, names)
	sub.add_theme_font_size_override("font_size", 12)
	sub.add_theme_color_override("font_color", PALETTE.MUTED)
	var close := _flat("×", head, close_context)
	close.custom_minimum_size = Vector2(24, 24)
	close.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	close.tooltip_text = "닫기 (Esc)"
	var line := ColorRect.new()
	line.color = PALETTE.EDGE
	line.custom_minimum_size = Vector2(0, 1)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	context.add_child(line)


## 체력·내구도 바와 수치(_refresh에서 갱신).
func _window_bar(color: Color) -> void:
	var row := _row(context)
	context_info = _label("", row)
	context_info.add_theme_font_size_override("font_size", 12)
	context_bar = ProgressBar.new()
	context_bar.show_percentage = false
	context_bar.custom_minimum_size = Vector2(0, 4)
	context_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	context_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	context_bar.add_theme_stylebox_override("fill", fill)
	var back := StyleBoxFlat.new()
	back.bg_color = PALETTE.TRACK
	context_bar.add_theme_stylebox_override("background", back)
	row.add_child(context_bar)
	context_value = _label("", row)
	context_value.add_theme_font_size_override("font_size", 12)


func _section(text: String) -> void:
	var label := _label(text, context)
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_color", PALETTE.MUTED)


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
				b.add_theme_stylebox_override("normal", _frame(PALETTE.PRESSED, PALETTE.ACCENT))
				b.add_theme_color_override("font_color", PALETTE.ACCENT)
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
	var rebuild := SiegeTarget3D.rebuild_cost(selected_building)
	if not rebuild.is_empty():
		var note := _label("재건 기본 비용 · %s (합계에 포함)" % TownBuilder3D.cost_text(rebuild), context)
		note.add_theme_font_size_override("font_size", 12)
	var reason := ""
	if GameTime.get_phase() != GameTime.Phase.DAY:
		reason = "낮에만 수리"
	elif not plan.possible:
		reason = "다시 세울 자원 부족" if not rebuild.is_empty() else "자원 부족"
	var text := "수리  ·  %s" % TownBuilder3D.cost_text(plan.cost if plan.possible else SiegeTarget3D.repair_cost(selected_building))
	if not rebuild.is_empty() and not plan.possible:
		text = "재건 자원 부족 · 최소 %s" % TownBuilder3D.cost_text(rebuild)
	elif not rebuild.is_empty() and plan.hp == 1:
		text = "체력 1로 재건 · %s" % TownBuilder3D.cost_text(plan.cost)
	elif plan.possible and not plan.full:
		var pct := roundi(100.0 * float(plan.hp) / maxf(1.0, float(SiegeTarget3D.max_of(selected_building))))
		text = "부분 수리 %d%%까지  ·  %s" % [pct, TownBuilder3D.cost_text(plan.cost)]
	var fix := _button(text, context, _repair_selected.bind(selected_building, plan))
	fix.name = "RepairButton"
	fix.disabled = reason != ""
	fix.tooltip_text = reason
	fix.size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _repair_selected(building: Variant, plan: Dictionary) -> void:
	if not is_instance_valid(building) or building != selected_building:
		return
	if plan != SiegeTarget3D.repair_plan(selected_building):
		_event("수리 비용이 바뀌었습니다. 다시 확인하세요.", false)
	elif GameTime.get_phase() == GameTime.Phase.DAY and SiegeTarget3D.repair(selected_building):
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
		gate_state += "/dmg%d/%s" % [SiegeTarget3D.hp_of(selected_building), SiegeTarget3D.repair_plan(selected_building)]
	if EngineerWorks3D.is_engineer(selected_building):
		gate_state += "eng%d" % EngineerWorks3D.level_of(selected_building)
	if TrainingGround3D.is_ground(selected_building):
		gate_state += "trn%d" % TrainingGround3D.level_of(selected_building)
	if Runes3D.is_smith(selected_building) or merc != null:
		gate_state += "rune%s/%s/%d" % [Runes3D.stock(get_tree()), Runes3D.active(get_tree(), merc), Runes3D.smith_level(get_tree())]
	if is_instance_valid(selected_building) and selected_building is WatchTower3D:
		gate_state += "tw%d/%s/%d" % [selected_building.soldiers, selected_building.elite_id, selected_building.spare_soldiers()]
		var tower := selected_building as WatchTower3D
		var stationed := tower.get_elite()
		gate_state += "/%s/" % tower.is_active()
		if stationed != null:
			gate_state += str(stationed.level)
		else:
			gate_state += str([UnitCommand3D.battle_on(get_tree()), tower.eligible_elites().map(func(m): return m.id)])
			if not tower is MageTower3D:
				gate_state += _tower_soldier_hint(tower)
	if is_instance_valid(selected_building) and selected_building is Farm3D:
		var farm := selected_building as Farm3D
		var farmers := WorkerRoster.get_workers_for_workplace(farm).map(func(worker): return [worker.id, worker.display_name])
		var waiting := _available_site_workers(farm).map(func(worker): return [worker.id, worker.display_name])
		gate_state += "farm" + JSON.stringify([farm.crop_definition.id, farmers, waiting, SiegeTarget3D.is_destroyed(farm)])
	if is_instance_valid(selected_building) and selected_building.has_meta("work_site"):
		var crew := QUARRY_SITE.miners_of(selected_building).map(func(worker): return [worker.id, worker.display_name])
		var waiting := WorkerRoster.get_unassigned().map(func(worker): return [worker.id, worker.display_name])
		gate_state += "site" + JSON.stringify([QUARRY_SITE.level_of(selected_building), crew, waiting,
			QUARRY_SITE.hire_block_reason(selected_building), QUARRY_SITE.upgrade_block_reason(selected_building)])
	if is_instance_valid(selected_building) and CoreUpgrades.supports(selected_building):
		gate_state += "lv%d/%s" % [CoreUpgrades.level_of(selected_building), CoreUpgrades.block_reason(selected_building)]
	return "%s/%s/%s/%s/%s/%s" % [selected_id, selected_building.get_instance_id() if is_instance_valid(selected_building) else 0, GameTime.get_phase(), is_instance_valid(actor), gate_state, merc.defense_zone if merc != null else -1]


func _begin_retreat_pick() -> void:
	if unit_command != null:
		unit_command.cancel_target_order()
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
		roster.attack_order_ids.clear()
		if not roster.focus_mode:
			_event("공격할 적이나 지점을 클릭하세요 · 우클릭 취소", false)
	if command == TacticalCommandUI.Command.REGROUP:
		_begin_move_order(roster.get_alive().map(func(m): return m.id))
		return
	hud.get_node("TacticalCommandUI3D").command_issued.emit(command, 0)


func _phase_changed(phase: int, _day: int) -> void:
	_build_navigation()
	if phase == GameTime.Phase.DAY:
		_event("아침이 밝았습니다", false)
	elif not WaveManager.is_wave_night():
		_event("밤이 되었습니다", false)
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
	var showing: Array = event_items.filter(func(entry): return _clock - float(entry.time) < TOAST_SECONDS).slice(0, 4)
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
			label.add_theme_color_override("font_color", PALETTE.BAD if entry.urgent else PALETTE.MUTED)
			label.modulate.a = 1.0 if i == 0 else 0.8


func _draw_marker() -> void:
	if selected_id.is_empty() or not is_instance_valid(roster):
		return
	var actor: Node = roster.get_actor(selected_id)
	var camera := get_viewport().get_camera_3d()
	if not is_instance_valid(actor) or camera == null or camera.is_position_behind(actor.global_position):
		return
	var point := camera.unproject_position(actor.global_position)
	marker.draw_arc(point, 19, 0, TAU, 32, PALETTE.ACCENT, 2.0)


func _draw_map_selection() -> void:
	if selected_id.is_empty() or not is_instance_valid(roster):
		return
	var actor: Node = roster.get_actor(selected_id)
	if not is_instance_valid(actor):
		return
	var origin: Vector2 = map._world_to_map(actor.global_position)
	var destination: Vector2 = map._world_to_map(actor.defense_point)
	map.draw_arc(origin, 5, 0, TAU, 16, PALETTE.ACCENT, 1.0)
	map.draw_line(origin, destination, Color(PALETTE.ACCENT, 0.65))
	map.draw_rect(Rect2(destination - Vector2(2, 2), Vector2(4, 4)), PALETTE.ACCENT, false)


func _modal_open() -> bool:
	for group_name in ["recruitment_ui", "inn_roster_ui", "village_supply_ui", "world_map_overlay", OperationsBoard3D.GROUP, TavernInteriorUI.GROUP, ShopInteriorUI.GROUP, MercDetailWindow3D.GROUP]:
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
