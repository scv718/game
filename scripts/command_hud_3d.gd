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
const STATES := ["대기", "적 탐색", "접근", "교전", "방어선 복귀", "집결", "퇴각", "사망"]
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
	for path in ["StatusPanel", "BottomBar", "MoraleUI"]:
		hud.get_node(path).hide()
	hud.get_node("TacticalCommandUI3D/TacticalPanel").hide()
	hud.get_node("TacticalCommandUI3D").mouse_filter = Control.MOUSE_FILTER_IGNORE
	for path in ["TavernRecruitmentUI", "InnRosterUI", "DeathLedgerView"]:
		(hud.get_node(path) as Control).z_index = 50
	_ensure_town_builder()
	_ensure_squad_roster()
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
	dial.mouse_filter = Control.MOUSE_FILTER_PASS
	dial.draw.connect(_draw_dial)
	stack.add_child(dial)
	clock_label = _label("", stack, true)
	clock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


## 한 바퀴(낮+밤)에서 지금 위치. 0 = 아침, 0.5 = 해 질 녘, 1 = 다음 아침.
func cycle_progress() -> float:
	var p := clampf(GameTime.get_phase_progress(), 0.0, 1.0)
	return p * 0.5 if GameTime.get_phase() == GameTime.Phase.DAY else 0.5 + p * 0.5


func _draw_dial() -> void:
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
	for entry in [["집결", TacticalCommandUI.Command.REGROUP, "전체 용병 집결"], ["퇴각", TacticalCommandUI.Command.RETREAT, "전체 용병 퇴각"], ["집중", TacticalCommandUI.Command.FOCUS_TARGET, "적 하나를 골라 집중 공격"]]:
		var command_button := _button(entry[0], elite_commands, _global_command.bind(entry[1]))
		command_button.tooltip_text = entry[2]


# ── 선택 정보 ────────────────────────────────────────────

## 부대 창: 일반병 현황, 부대마다 병력·방어 구역·명령, 부대장 고용.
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
	var title := _label("부대", head, true)
	title.add_theme_font_size_override("font_size", 16)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var close := _button("X", head, toggle_squad_window)
	close.custom_minimum_size = Vector2(24, 24)
	squad_summary = _label("", column)
	squad_summary.add_theme_font_size_override("font_size", 12)
	squad_summary.add_theme_color_override("font_color", Color("b8a888"))
	squad_list = _column(column)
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
	squad_summary.text = "일반병 %d명 / 상한 %d명 (민가 %d채)  ·  부대장 %d / %d" % [roster.total_soldiers(), SquadCapacity.soldier_cap(get_tree()), SquadCapacity.house_count(get_tree()), roster.squads.size(), roster.max_leaders()]
	var night := GameTime.get_phase() == GameTime.Phase.NIGHT
	var key := "%s/%s/%s" % [night, roster.hire_block_reason(), JSON.stringify(roster.squads.map(func(s): return [s.id, s.soldiers, s.zone, roster.get_actors(s.id).size()]))]
	if key == _squad_key or not squad_window.visible:
		return
	_squad_key = key
	for child in squad_list.get_children():
		squad_list.remove_child(child)
		child.queue_free()
	for s in roster.squads:
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", _frame(Color("2a2119"), Color("4a3a2a")))
		squad_list.add_child(card)
		var col := _column(card)
		var line := _row(col)
		var name_label := _label(s.name, line, true)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var alive: int = roster.get_actors(s.id).size() if night else int(s.soldiers) + 1
		_label("병사 %d / %d" % [s.soldiers, SquadRoster3D.SQUAD_SIZE] if not night else "출전 %d명" % alive, line)
		var zones := _row(col)
		_label("방어", zones)
		for zone in [MercenaryData.DefenseZone.NORTH, MercenaryData.DefenseZone.EAST, MercenaryData.DefenseZone.SOUTH, MercenaryData.DefenseZone.WEST]:
			var b := _button({1: "북", 2: "동", 3: "남", 4: "서"}[zone], zones, roster.set_zone.bind(s.id, zone))
			if zone == s.zone:
				b.add_theme_stylebox_override("normal", _frame(Color("5a4320"), DESIGN.GOLD))
				b.add_theme_color_override("font_color", DESIGN.GOLD)
		if night:
			var orders := _row(col)
			_button("집결", orders, roster.command_squad.bind(s.id, false))
			_button("퇴각", orders, roster.command_squad.bind(s.id, true))
	if roster.squads.is_empty():
		_label("부대가 없습니다. 부대장을 고용하세요.", squad_list)
	var reason: String = roster.hire_block_reason()
	var hire := _button("부대장 고용  ·  골드 %d" % int(SquadRoster3D.LEADER_COST["gold"]), squad_list, func():
		roster.hire_leader()
		_squad_key = ""
		_refresh_squads())
	hire.disabled = reason != ""
	hire.tooltip_text = reason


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
		["고용", "", "recruit", _open_management.bind("recruitment_ui")],
		["여관", "", "inn", _open_management.bind("inn_roster_ui")],
		["생산", "", "production", _open_management.bind("village_supply_ui")],
		["원정", "P", "expedition", _send_action.bind("dungeon_prep")],
		["지도", "M", "map", _send_action.bind("world_map")],
		["기록", "L", "ledger", _send_action.bind("death_ledger")],
		["용병", "Tab", "mercenary", toggle_elites],
		["부대", "U", "squad", toggle_squad_window],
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
	map.visible = night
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
	squad_window.size = Vector2(320, 0)
	squad_window.position = Vector2(size.x - 332, 210 if night else 56)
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


func _refresh() -> void:
	var night := GameTime.get_phase() == GameTime.Phase.NIGHT
	clock_label.text = "%d일차" % GameTime.get_day_number()
	clock_label.tooltip_text = "%s · %d초 남음" % ["밤" if night else "낮", int(GameTime.get_phase_duration() - GameTime.get_phase_elapsed())]
	dial.tooltip_text = clock_label.tooltip_text
	dial.queue_redraw()
	for id in resource_labels:
		resource_labels[id].text = str(_resource_amount(id))
	var houses := SquadCapacity.house_count(get_tree())
	squad_label.text = str(SquadCapacity.soldier_cap(get_tree()))
	squad_label.get_parent().tooltip_text = "민가 %d채 · 일반병 상한 %d명
민가 1채당 %d명 · 부대 편성은 준비 중" % [houses, houses * SquadCapacity.SOLDIERS_PER_HOUSE, SquadCapacity.SOLDIERS_PER_HOUSE]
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
	var weakest: Node = null
	for gate in gates:
		if not gate.breached.is_connected(_gate_breached):
			gate.breached.connect(_gate_breached)
		if gate.current_hp < gate.max_hp * 0.3 and not gate_warnings.has(gate.get_instance_id()):
			gate_warnings[gate.get_instance_id()] = true
			_event(_gate_name(gate.get_direction()) + " 위험", true)
		if weakest == null or float(gate.current_hp) / maxf(gate.max_hp, 1) < float(weakest.current_hp) / maxf(weakest.max_hp, 1):
			weakest = gate
	var parts: Array[String] = ["%d웨이브" % maxi(1, WaveManager.get_wave_index()), "적 %d" % get_tree().get_nodes_in_group("enemies_3d").size()]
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
	var mercs: Array = roster.get_mercenaries()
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
			atlas.region = Rect2(20, 18, 48, 48)
			card.button.icon = atlas
			card.button.set_meta("look", look)
	if mercs.is_empty():
		cards[0].panel.visible = false


func _select_slot(index: int) -> void:
	selected_id = cards[index].id
	selected_building = null
	_refresh_context()


func _building_selected(target: Node) -> void:
	selected_id = ""
	selected_building = target.get_parent() if is_instance_valid(target) else null
	_refresh_context()


## 무언가를 골랐을 때만 별도 창을 띄운다(제목 줄 + 닫기, 체력 바, 명령, 방어 위치 나침반).
## 지원되지 않는 기능 버튼은 두지 않는다.
func _refresh_context() -> void:
	context_key = _context_signature()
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
		portrait.region = Rect2(20, 18, 48, 48)
		_window_header(merc.display_name, "Lv.%d · %s" % [merc.level, MercCandidates.GRADE_NAMES.get(merc.get_meta("grade", ""), "검사" if merc.merc_class == MercenaryData.MercClass.SWORDSMAN else merc.get_class_name())], portrait)
		_window_bar(Color("5fae4f"))
		context_info.text = "HP"
		if is_instance_valid(actor):
			_section("명령")
			var row := _row(context)
			row.add_theme_constant_override("separation", 6)
			for entry in [["집결", false], ["퇴각", true]]:
				var b := _button(entry[0], row, _individual_command.bind(entry[1]))
				b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_section("방어 위치")
		_zone_compass(merc.defense_zone)
	elif is_instance_valid(selected_building) and (selected_building is Gate3D or selected_building.has_method("get_core_type")):
		context_panel.visible = true
		if selected_building is Gate3D:
			_window_header(_gate_name(selected_building.get_direction()), "파괴됨" if selected_building.is_breached() else ("열림" if selected_building.is_open() else "닫힘"), null)
			_window_bar(Color("c9a24a"))
			if not selected_building.is_breached():
				var toggle := _button("열기 / 닫기", context, _toggle_gate)
				toggle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		else:
			var level := CoreUpgrades.level_of(selected_building) if CoreUpgrades.supports(selected_building) else 1
			_window_header(selected_building.get_building_label(), "Lv.%d" % level, null)
			if selected_building.get_core_type() == "keep":
				_window_bar(Color("c9483d"))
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
	elif is_instance_valid(selected_building) and (SiegeTarget3D.is_target(selected_building) or SiegeTarget3D.is_destroyed(selected_building)):
		# 생산 건물 등: 상태와 수리
		context_panel.visible = true
		var kind := String(selected_building.get_script().resource_path.get_file().trim_suffix("_3d.gd")) if selected_building.get_script() != null else ""
		var names := {"lumberyard": "벌목장", "quarry": "광산", "farm": "농장"}
		_window_header(names.get(kind, String(selected_building.name)), "무너짐 · 생산 멈춤" if SiegeTarget3D.is_destroyed(selected_building) else "가동 중", null)
		_repair_section()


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


## 손상된 건물이면 수리 버튼(낮에만, 목재 15).
func _repair_section() -> void:
	if not SiegeTarget3D.is_damaged(selected_building):
		return
	_section("수리")
	var reason := ""
	if GameTime.get_phase() != GameTime.Phase.DAY:
		reason = "낮에만 수리"
	elif VillageResources.get_amount("wood") < int(SiegeTarget3D.REPAIR_COST["wood"]):
		reason = "목재 부족"
	var fix := _button("수리  ·  목재 %d" % int(SiegeTarget3D.REPAIR_COST["wood"]), context, _repair_selected)
	fix.disabled = reason != ""
	fix.tooltip_text = reason
	fix.size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _repair_selected() -> void:
	if is_instance_valid(selected_building) and GameTime.get_phase() == GameTime.Phase.DAY and SiegeTarget3D.repair(selected_building):
		_event("수리 완료", false)
	_refresh_context()


func _upgrade_selected() -> void:
	if is_instance_valid(selected_building) and CoreUpgrades.upgrade(selected_building):
		_event("%s Lv.%d" % [selected_building.get_building_label(), CoreUpgrades.level_of(selected_building)], false)
	_refresh_context()


func close_context() -> void:
	selected_id = ""
	selected_building = null
	_refresh_context()


func _context_signature() -> String:
	var actor: Node = roster.get_actor(selected_id) if is_instance_valid(roster) else null
	var merc: MercenaryData = roster.get_mercenary(selected_id) if is_instance_valid(roster) and not selected_id.is_empty() else null
	var gate_state := "%s%s" % [selected_building.is_breached(), selected_building.is_open()] if selected_building is Gate3D else ""
	if is_instance_valid(selected_building) and SiegeTarget3D.is_damaged(selected_building):
		gate_state += "/dmg%d" % SiegeTarget3D.current_hp(selected_building)
	if is_instance_valid(selected_building) and CoreUpgrades.supports(selected_building):
		gate_state += "lv%d/%s" % [CoreUpgrades.level_of(selected_building), CoreUpgrades.block_reason(selected_building)]
	return "%s/%s/%s/%s/%s/%s" % [selected_id, selected_building.get_instance_id() if is_instance_valid(selected_building) else 0, GameTime.get_phase(), is_instance_valid(actor), gate_state, merc.defense_zone if merc != null else -1]


func _individual_command(retreating: bool) -> void:
	var actor: Node = roster.get_actor(selected_id)
	if not is_instance_valid(actor):
		return
	if retreating:
		actor.retreat(roster.get_safe_rally())
	else:
		actor.regroup()


func _toggle_gate() -> void:
	if is_instance_valid(selected_building) and selected_building is Gate3D:
		selected_building.toggle()


func _defend(zone: int) -> void:
	roster.set_defense_zone(selected_id, zone)


func _global_command(command: int) -> void:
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
	for child in events.get_children():
		events.remove_child(child)
		child.queue_free()
	for entry in showing:
		var label := _label(entry.text, events)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_color_override("font_color", Color("f0a878") if entry.urgent else Color("f4e6c8"))
		label.add_theme_color_override("font_outline_color", Color(0.05, 0.04, 0.03))
		label.add_theme_constant_override("outline_size", 5)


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
	for group_name in ["recruitment_ui", "inn_roster_ui", "village_supply_ui", "world_map_overlay"]:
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
	elif event.keycode == KEY_U and not _modal_open():
		toggle_squad_window()
		get_viewport().set_input_as_handled()
	elif event.keycode == KEY_TAB and not _modal_open():
		toggle_elites()
		get_viewport().set_input_as_handled()
	elif event.keycode == KEY_SPACE and not _modal_open():
		GameTime.set_time_scale(GameTime.TIME_SCALE_1X if GameTime.get_time_scale() == GameTime.TIME_SCALE_PAUSE else GameTime.TIME_SCALE_PAUSE)
		get_viewport().set_input_as_handled()
