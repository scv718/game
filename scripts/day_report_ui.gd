extends Control

## 밤 전환과 집계는 day_cycle_flow 하나가 맡는다. 이 창은 경고 확인과 아침 보고만 표시한다.
const Kit := preload("res://scripts/window_kit.gd")
const Style := preload("res://scripts/board_style.gd")
const PrepUI := preload("res://scripts/night_prep_ui.gd")

var hud: Control
var flow: Node
var start: Button
var _card: PanelContainer
var _column: VBoxContainer
var _body: VBoxContainer
var _scroll: ScrollContainer
var _primary: Button
var _back: Button
var _warning := ""
var _report := {}
var _holds: Array[Control] = []
var _was_paused := false
var _sending := false
var _had_wall_archers := false


func _ready() -> void:
	name = "DayReport"
	hud = get_parent()
	add_to_group("blocks_world_input")
	set_meta("own_theme", true)
	process_mode = Node.PROCESS_MODE_ALWAYS
	z_index = 90
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_force_pass_scroll_events = false
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hide()
	var shade := ColorRect.new()
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.color = Color(0.035, 0.025, 0.018, 0.55)
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_card = Kit.board(center)
	_column = VBoxContainer.new()
	_card.add_child(_column)
	resized.connect(_resize_window)
	hud.squad_window.visibility_changed.connect(_hold.bind(hud.squad_window))
	GameTime.phase_changed.connect(_phase_changed)
	flow = get_tree().get_first_node_in_group("day_cycle_flow")
	if flow != null:
		flow.morning_ready.connect(_morning)
		flow.feedback.connect(_feedback)


func _feedback(text: String, failed: bool) -> void:
	# 성공한 전환은 HUD가 이미 습격 또는 평온한 밤으로 알린다.
	if _sending:
		if failed:
			hud._event(text, true)
		return
	# 공격 버튼은 신호를 보낸 뒤 조준 상태를 바꾼다. 바뀐 상태로 읽는다.
	hud.show_order_feedback.call_deferred(text, failed)


func _phase_changed(phase: int, _day: int) -> void:
	if phase == GameTime.Phase.NIGHT:
		close()
		_release(hud.squad_window)
		_note_garrison.call_deferred()


## 낮의 배치 인원과 달리 아침 피해에는 자동 배치된 성벽 궁수도 포함된다.
## 아침에는 이미 전장에서 내려오므로 밤에 배치되었는지만 기록한다.
func _note_garrison() -> void:
	_had_wall_archers = get_tree().get_node_count_in_group(WallGarrison3D.GROUP) > 0


## 낮에 화면을 덮는 선택창에서만 정지한다. 배율을 건드리지 않아 수동 멈춤과 2배속도 복원된다.
func _hold(window: Control) -> void:
	if not window.is_visible_in_tree():
		_release(window)
	elif GameTime.get_phase() == GameTime.Phase.DAY and not _holds.has(window):
		if _holds.is_empty():
			_was_paused = get_tree().paused
			get_tree().paused = true
		_holds.append(window)


func _release(window: Control) -> void:
	if not _holds.has(window):
		return
	_holds.erase(window)
	if _holds.is_empty() and is_inside_tree():
		get_tree().paused = _was_paused or GameTime.get_time_scale() == GameTime.TIME_SCALE_PAUSE


func _exit_tree() -> void:
	if not _holds.is_empty():
		get_tree().paused = _was_paused or GameTime.get_time_scale() == GameTime.TIME_SCALE_PAUSE
		_holds.clear()


func open_prep() -> void:
	if hud._window_open() or GameTime.get_phase() != GameTime.Phase.DAY:
		return
	var window := PrepUI.open_in(get_tree())
	if not window.visibility_changed.is_connected(_hold.bind(window)):
		window.visibility_changed.connect(_hold.bind(window))
	_hold(window)


func build_start(dial: Control, face: Rect2, s: float) -> void:
	start = Button.new()
	start.name = "StartNight"
	start.text = "밤 시작"
	start.focus_mode = Control.FOCUS_NONE
	start.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	start.pressed.connect(_request.bind(false))
	dial.add_child(start)
	# 시계는 픽셀 단위로 반올림된다. 속도 버튼의 실제 너비와 남은 폭을 기준으로 자른다.
	var row: HBoxContainer = hud.speed_buttons.back().get_parent()
	var available := face.end.x - row.position.x - row.get_combined_minimum_size().x - 14 * s
	start.custom_minimum_size = Vector2(minf(109 * s, floorf(available)), maxf(32, 42 * s))
	start.size = start.custom_minimum_size
	start.position = Vector2(face.end.x - start.size.x - 6 * s, face.get_center().y - start.size.y * 0.5).round()
	var brass: Color = Style.WOOD[false].b
	hud._dress(start, Style.flat(brass, 0, Style.DARK_TEXT, 2), 16, true, Style.DARK_TEXT, Style.DARK_TEXT)
	start.add_theme_stylebox_override("hover", Style.flat(Style.TORCH, 0, Style.DARK_TEXT, 2))
	start.add_theme_stylebox_override("pressed", Style.flat(brass.darkened(0.15), 0, Style.DARK_TEXT, 2))
	start.add_theme_stylebox_override("disabled", Style.flat(Color("38251b"), 0))
	start.add_theme_color_override("font_disabled_color", Color("dbc4a8"))
	start.visible = false


func refresh(night: bool, battle: bool) -> void:
	start.visible = is_instance_valid(flow) and not night and not hud._building()
	if not start.visible:
		return
	var stopped := get_tree().paused
	start.text = "교전 중" if battle else ("일시정지" if stopped else "밤 시작")
	var reason := ""
	if battle:
		reason = "남은 적을 먼저 막으세요."
	elif stopped:
		reason = "일시정지를 먼저 해제하세요."
	elif _sending or hud.squad_window.visible or hud._modal_open():
		reason = "열려 있는 창을 먼저 닫으세요."
	else:
		var info: Dictionary = flow.day_status()
		if not info.can_start:
			reason = info.reason if not info.reason.is_empty() else "지금은 밤을 시작할 수 없습니다."
		else:
			start.tooltip_text = "남은 낮을 건너뛰고 오늘 밤을 시작합니다."
			if not info.warnings.is_empty():
				start.tooltip_text += "\n" + "\n".join(info.warnings)
	start.disabled = not reason.is_empty()
	if start.disabled:
		start.tooltip_text = reason
	start.mouse_default_cursor_shape = Control.CURSOR_ARROW if start.disabled else Control.CURSOR_POINTING_HAND


func _request(confirmed: bool) -> void:
	if _sending or not is_instance_valid(flow):
		return
	if not confirmed and (start.disabled or hud._window_open()):
		return
	_sending = true
	var response: Dictionary = flow.request_night(confirmed)
	_sending = false
	if response.confirm:
		_warning = response.message
		_show_card()
	elif response.ok:
		hud.close_context()
		hud.build_open = false
		hud._refresh()


func _morning(report: Dictionary) -> void:
	if GameTime.get_phase() != GameTime.Phase.DAY:
		return
	_report = report.duplicate()
	_show_card()


func _show_card() -> void:
	hud._close_menu()
	hud.move_child(self, -1)
	show()
	_hold(self)
	_build()


func _resize_window() -> void:
	if visible and is_instance_valid(_column):
		_build()


func _build() -> void:
	var k := Kit.scale_for(size)
	theme = Kit.theme(Kit.ROOM, k)
	Kit.hang(_card, k, 0)
	_card.custom_minimum_size.x = minf(maxf(430, 542 * k), size.x - 30)
	Kit.clear(_column)
	_column.add_theme_constant_override("separation", roundi(14 * k))
	var morning := not _report.is_empty()
	var action := "밤 시작"
	var head := HBoxContainer.new()
	_column.add_child(head)
	var title := Kit.label(head, "아침 보고" if morning else "밤을 시작할까요?", "Title")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var day: int = _report.day if morning else GameTime.get_day_number()
	Kit.label(head, "%d일 밤" % day, "Accent").size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.mouse_force_pass_scroll_events = false
	_column.add_child(_scroll)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", roundi(13 * k))
	_scroll.add_child(_body)
	if morning:
		action = _results(k)
	else:
		for warning in _warning.split("\n", false):
			Kit.label(_body, warning, "", true).add_theme_font_size_override("font_size", maxi(14, roundi(17 * k)))
	var actions := HBoxContainer.new()
	_column.add_child(actions)
	_back = _button(actions, "Dismiss", "닫기  Esc" if morning else "돌아가기  Esc", close)
	_primary = _button(actions, "FocusReport" if morning else "ConfirmNight", action, _accept)
	_primary.theme_type_variation = "Primary"
	_primary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_back.focus_next = _back.get_path_to(_primary)
	_back.focus_previous = _back.focus_next
	_primary.focus_next = _primary.get_path_to(_back)
	_primary.focus_previous = _primary.focus_next
	_back.grab_focus()
	_fit.call_deferred()


func _button(parent: Node, id: String, text: String, action: Callable) -> Button:
	var b := Button.new()
	b.name = id
	b.text = text
	b.add_theme_font_size_override("font_size", maxi(14, roundi(17 * Kit.scale_for(size))))
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.pressed.connect(action)
	parent.add_child(b)
	return b


func _results(k: float) -> String:
	var r := _report
	if r.pending:
		var reason := "교전 중  ·  남은 적 %d명" % r.lingering if r.lingering > 0 else "추가 습격 대기 중"
		Kit.label(_body, reason, "Bad", true).add_theme_font_size_override("font_size", maxi(14, roundi(17 * k)))
	var gate := HBoxContainer.new()
	_body.add_child(gate)
	var condition := "%s 붕괴" if r.gate_hp <= 0 else "%s 내구도"
	var label := Kit.label(gate, condition % r.gate_name, "Head", true)
	if r.gate_hp <= 0:
		label.add_theme_color_override("font_color", Style.BAD)
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	Kit.label(gate, "%d / %d" % [r.gate_hp, r.gate_max], "Num")
	var health := ProgressBar.new()
	health.name = "GateHealth"
	health.show_percentage = false
	health.max_value = maxi(1, int(r.gate_max))
	health.value = r.gate_hp
	health.custom_minimum_size.y = maxf(7, roundf(9 * k))
	health.add_theme_stylebox_override("background", Style.flat(Color("2b1c12"), 0))
	health.add_theme_stylebox_override("fill", Style.flat(Style.BAD if health.ratio < 0.5 else Style.GOOD, 0))
	_body.add_child(health)
	var status := HBoxContainer.new()
	_body.add_child(status)
	for entry in [["성문 피해", "%d" % r.gate_damage], ["부상", "%d명" % r.wounded], ["전사", "%d명" % r.lost]]:
		var label_stat := Kit.label(status, "%s  %s" % entry, "")
		label_stat.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label_stat.add_theme_font_size_override("font_size", maxi(14, roundi(16 * k)))
	if _had_wall_archers and (r.wounded > 0 or r.lost > 0):
		var scope := Kit.label(status, "성벽 궁수 포함", "Small")
		scope.add_theme_font_size_override("font_size", maxi(13, roundi(15 * k)))
		scope.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return _target_action(r, k)


func _target_action(r: Dictionary, k: float) -> String:
	if r.pending:
		return r.action
	var target := DefensePosts3D.gate_of(get_tree(), r.target)
	if not is_instance_valid(target) or not SiegeTarget3D.is_damaged(target):
		return r.action
	# 실제 수리는 성문 창에서만 한다. 재건 기본비와 부분 수리는 그 창과 같은 견적을 읽는다.
	var plan := SiegeTarget3D.repair_plan(target)
	var note := ""
	var action: String = r.action + " 창 열기"
	if plan.possible:
		note = ("수리 비용" if plan.full else "내구도 %d까지 복구" % plan.hp) + "   " + TownBuilder3D.cost_text(plan.cost)
	else:
		var rebuild := SiegeTarget3D.rebuild_cost(target)
		if not rebuild.is_empty():
			var short := {}
			for id in rebuild:
				var gap := int(rebuild[id]) - VillageResources.get_amount(id)
				if gap > 0:
					short[id] = gap
			note = "재건에 부족한 자원   " + TownBuilder3D.cost_text(short)
			action = "%s 재건 비용 보기" % r.gate_name
		else:
			note = "수리 자원이 부족합니다."
			action = "%s 수리 비용 보기" % r.gate_name
	var cost := Kit.label(_body, note, "Accent" if plan.possible else "Bad", true)
	cost.name = "RepairEstimate"
	cost.add_theme_font_size_override("font_size", maxi(14, roundi(16 * k)))
	return action


func _fit() -> void:
	if not visible:
		return
	var border := _card.get_theme_stylebox("panel").get_minimum_size().y
	var margin := 2 * _column.get_theme_constant("separation")
	var room: float = size.y - border - margin - _column.get_child(0).get_combined_minimum_size().y - _primary.get_parent().get_combined_minimum_size().y - 32
	_scroll.custom_minimum_size.y = minf(_body.get_combined_minimum_size().y, maxf(60, room))


func _accept() -> void:
	if not visible:
		return
	var target: String = _report.get("target", "")
	var confirm := _report.is_empty()
	close()
	if confirm:
		_request(true)
	elif not target.is_empty() and is_instance_valid(flow):
		flow.focus_report_target(target)


func close() -> void:
	if not visible:
		return
	hide()
	_release(self)
	_warning = ""
	_report = {}
	hud._refresh.call_deferred()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event is InputEventKey or not event.pressed:
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()
	elif event.keycode not in [KEY_ENTER, KEY_KP_ENTER, KEY_TAB, KEY_SPACE, KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT]:
		get_viewport().set_input_as_handled()
