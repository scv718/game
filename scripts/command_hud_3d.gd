extends Control

const DESIGN := preload("res://scripts/command_theme.gd")
const STATES := ["대기", "적 탐색", "접근", "교전", "방어선 복귀", "집결", "퇴각", "사망"]

var hud: CanvasLayer
var roster: Node
var selected_id := ""
var selected_building: Node
var cards: Array[Dictionary] = []
var context: VBoxContainer
var context_panel: PanelContainer
var troops: PanelContainer
var troop_body: VBoxContainer
var events: VBoxContainer
var event_panel: PanelContainer
var event_body: VBoxContainer
var battle_label: Label
var clock_label: Label
var morale_label: Label
var elite_title: Label
var elite_panel: PanelContainer
var top: PanelContainer
var map: Control
var marker: Control
var pulse := 0.0
var event_items: Array[Dictionary] = []
var speed_buttons: Array[Button] = []
var gate_warnings: Dictionary = {}
var context_info: Label
var context_key := ""
var gate_cursor := 0
var management_buttons: Array[Button] = []
var troop_toggle: Button
var event_toggle: Button
var core_alert: PanelContainer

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
	_build_top()
	_build_troops()
	_build_elites()
	_build_context()
	_build_events()
	_build_navigation()
	core_alert = _panel(self)
	core_alert.add_theme_stylebox_override("panel", DESIGN.box(Color("2d151e"), Color("c28b69"), 12))
	_label("거점 붕괴 · 방어 실패\n시간이 정지되었습니다. 전장을 확인하세요.", core_alert, true)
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
	WaveManager.wave_triggered.connect(func(index: int, _night: int): _event("웨이브 %d 개시" % index, true))
	DeathLedger.record_added.connect(_death_event)
	DeathLedger.record_status_changed.connect(_ghost_event)
	get_viewport().size_changed.connect(_layout)
	_layout()
	_event("마을 지휘소 · 자동전투 / 전술 개입", false)
	_refresh()
	troop_body.visible = GameTime.get_phase() == GameTime.Phase.NIGHT
	event_body.visible = GameTime.get_phase() == GameTime.Phase.NIGHT

func _style_windows(node: Node) -> void:
	if node == null:
		return
	if node is Control:
		node.theme = theme
		if node is Panel or node is PanelContainer:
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

func _button(text: String, parent: Node, callback: Callable, unavailable: String = "") -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.disabled = not unavailable.is_empty()
	button.tooltip_text = unavailable
	if callback.is_valid():
		button.pressed.connect(callback)
	parent.add_child(button)
	return button

func _build_top() -> void:
	top = _panel(self)
	var stack := _column(top)
	var row := _row(stack)
	_label("◆  황혼의 지휘소", row, true)
	clock_label = _label("", row)
	clock_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for id in ["Gold", "Wood", "Stone", "Food", "Meal"]:
		var icon := hud.get_node("StatusPanel/" + id + "Icon") as TextureRect
		icon.reparent(row)
		icon.custom_minimum_size = Vector2(18, 18)
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var value := hud.get_node("StatusPanel/" + id + "Label") as Label
		value.reparent(row)
	for scale_value in [0.0, 1.0, 2.0]:
		var button := _button("Ⅱ" if scale_value == 0.0 else "×%d" % int(scale_value), row, GameTime.set_time_scale.bind(scale_value))
		button.custom_minimum_size.x = 36
		speed_buttons.append(button)
	var second := _row(stack)
	battle_label = _label("", second)
	battle_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for path in ["ThreatLabel", "ThreatDirectionLabel"]:
		var label := hud.get_node("StatusPanel/" + path) as Label
		label.reparent(second)
		label.add_theme_font_size_override("font_size", 12)
	morale_label = _label("", second, true)

func _build_troops() -> void:
	troops = _panel(self)
	var stack := _column(troops)
	troop_toggle = _button("▾  일반 용병 부대", stack, func(): troop_body.visible = not troop_body.visible)
	troop_body = _column(stack)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = 62
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	troop_body.add_child(scroll)
	var message := _label("편성된 부대 없음\n부대장 고용·편성 준비 중", scroll)
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	message.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button("부대 편성", troop_body, Callable(), "부대장은 별도로 고용합니다. 부대장 고용과 부대 데이터가 아직 지원되지 않습니다.")

func _build_elites() -> void:
	elite_panel = _panel(self)
	var stack := _column(elite_panel)
	elite_title = _label("정예 용병 · 빠른 선택", stack, true)
	var row := _row(stack)
	for i in 5:
		var panel := _panel(row)
		panel.gui_input.connect(func(event: InputEvent):
			if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
				_select_slot(i))
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		panel.custom_minimum_size.x = 0
		var column := _column(panel)
		var line := _row(column)
		var portrait := TextureRect.new()
		portrait.custom_minimum_size = Vector2(44, 44)
		portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_child(portrait)
		var button := _button("빈 슬롯", line, _select_slot.bind(i))
		button.add_theme_font_size_override("font_size", 12)
		button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var hp := ProgressBar.new()
		hp.custom_minimum_size.y = 7
		hp.show_percentage = false
		column.add_child(hp)
		var status := _label("주점에서 용병 고용", column)
		status.add_theme_font_size_override("font_size", 12)
		status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		cards.append({"panel": panel, "button": button, "portrait": portrait, "hp": hp, "status": status, "id": ""})

func _build_context() -> void:
	context_panel = _panel(self)
	context = _column(context_panel)

func _build_navigation() -> void:
	management_buttons.clear()
	var tabs := hud.get_node("BottomBar/Tabs")
	for entry in [["용병 · 고용", "recruitment_ui"], ["여관 · 배치", "inn_roster_ui"], ["생산 · 재고", "village_supply_ui"]]:
		var group_name := String(entry[1])
		var button := _button(entry[0], tabs, _open_management.bind(group_name))
		management_buttons.append(button)
	_button("성문 선택", tabs, _cycle_gate)

func _open_management(group_name: String) -> void:
	var window := get_tree().get_first_node_in_group(group_name)
	if window != null:
		window.open()

func _cycle_gate() -> void:
	var gates := get_tree().get_nodes_in_group("gates_3d")
	if gates.is_empty():
		return
	selected_id = ""
	selected_building = gates[gate_cursor % gates.size()]
	gate_cursor += 1
	_refresh_context()

func _build_events() -> void:
	event_panel = _panel(self)
	var stack := _column(event_panel)
	event_toggle = _button("▾  전장 소식", stack, func(): event_body.visible = not event_body.visible)
	event_body = _column(stack)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = 104
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	event_body.add_child(scroll)
	events = _column(scroll)
	events.size_flags_horizontal = Control.SIZE_EXPAND_FILL

func _layout() -> void:
	troop_toggle.text = ("▾" if troop_body.visible else "▸") + "  일반 용병 부대"
	event_toggle.text = ("▾" if event_body.visible else "▸") + "  전장 소식"
	var size := get_viewport_rect().size
	core_alert.position = Vector2((size.x - 600) / 2, 88)
	core_alert.size = Vector2(600, 0)
	top.position = Vector2(12, 10)
	top.size = Vector2(size.x - 24, 66)
	troops.position = Vector2(12, 88)
	troops.size = Vector2(238, 0)
	map.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	map.position = Vector2(size.x - 222, 88)
	map.size = Vector2(210, 170)
	event_panel.position = Vector2(size.x - 252, 270)
	event_panel.size = Vector2(240, 0)
	var bar := hud.get_node("BottomBar") as Control
	bar.show()
	bar.theme = theme
	var bar_height := maxf(32, bar.get_combined_minimum_size().y)
	bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	bar.position = Vector2(0, size.y - bar_height)
	bar.size = Vector2(size.x, bar_height)
	var elite_height := maxf(128, elite_panel.get_combined_minimum_size().y)
	elite_panel.position = Vector2(12, bar.position.y - elite_height - 12)
	elite_panel.size = Vector2(size.x - 24, elite_height)
	context_panel.size = Vector2(300, 0)
	context_panel.position = Vector2(12, elite_panel.position.y - context_panel.get_combined_minimum_size().y - 20)
	for hint in ["InteractLabel", "BuildLabel", "FeedbackLabel"]:
		var label := hud.get_node(hint) as Control
		label.offset_top -= 155 if not label.has_meta("command_layout") else 0
		label.offset_bottom -= 155 if not label.has_meta("command_layout") else 0
		label.set_meta("command_layout", true)

func _process(delta: float) -> void:
	pulse += delta
	marker.queue_redraw()
	if pulse >= 0.2:
		pulse = 0.0
		_refresh()

func _refresh() -> void:
	var night := GameTime.get_phase() == GameTime.Phase.NIGHT
	clock_label.text = "%s %02d일 · %02d:%02d" % ["밤" if night else "낮", GameTime.get_day_number(), int(GameTime.get_phase_elapsed()) / 60, int(GameTime.get_phase_elapsed()) % 60]
	var gates := get_tree().get_nodes_in_group("gates_3d")
	var hp := 0
	var maximum := 0
	for gate in gates:
		if not gate.breached.is_connected(_gate_breached):
			gate.breached.connect(_gate_breached)
		hp += gate.current_hp
		maximum += gate.max_hp
		if gate.current_hp < gate.max_hp * 0.3 and not gate_warnings.has(gate.get_instance_id()):
			gate_warnings[gate.get_instance_id()] = true
			_event("성문 위험 · " + _gate_name(gate.get_direction()), true)
	battle_label.text = "WAVE %02d   /   적 %d   /   성문 %d / %d   ·   %s" % [WaveManager.get_wave_index(), get_tree().get_nodes_in_group("enemies_3d").size(), hp, maximum, "전술 지휘" if night else "마을 운영"]
	battle_label.tooltip_text = "핵심 거점 내구도는 현재 지원되지 않습니다. 성문은 실제 합산 내구도입니다."
	var core := _defense_core()
	if core != null:
		if not core.defense_failed.is_connected(_core_failed):
			core.defense_failed.connect(_core_failed)
		battle_label.text += "   /   거점 %d/%d" % [core.current_hp, core.max_hp]
		battle_label.tooltip_text = "성문은 합산 내구도, 거점은 영주관의 실제 내구도입니다."
		core_alert.visible = not core.alive
	var morale := get_tree().get_first_node_in_group("morale_system")
	if morale != null and morale.state != null:
		morale_label.text = "사기 %.1f" % morale.state.get_total_morale()
	for i in speed_buttons.size():
		speed_buttons[i].modulate = DESIGN.GOLD if is_equal_approx(GameTime.get_time_scale(), [0.0, 1.0, 2.0][i]) else Color.WHITE
	_refresh_cards()
	var key := _context_signature()
	if context_key != key or context.get_child_count() == 0:
		_refresh_context()
	if is_instance_valid(context_info):
		if not selected_id.is_empty():
			var merc: MercenaryData = roster.get_mercenary(selected_id)
			if merc != null:
				var actor: Node = roster.get_actor(selected_id)
				context_info.text = "HP %d/%d · 포션 %s ×%d" % [actor.current_hp if is_instance_valid(actor) else (merc.max_hp if merc.alive else 0), merc.max_hp, merc.get_potion_slot_id(), merc.get_potion_slot_count()]
		elif selected_building is Gate3D:
			context_info.text = "내구도 %d / %d" % [selected_building.current_hp, selected_building.max_hp]
		elif is_instance_valid(selected_building) and selected_building.has_method("get_core_type") and selected_building.get_core_type() == "keep":
			context_info.text = "내구도 %d / %d" % [selected_building.current_hp, selected_building.max_hp]
	for button in management_buttons:
		button.disabled = night
		button.tooltip_text = "낮에 시설 관리 가능" if night else ""
	_layout()

func _refresh_cards() -> void:
	if not is_instance_valid(roster):
		return
	var mercs: Array = roster.get_mercenaries()
	elite_title.text = "정예 용병 · Alt+1–5     /     고용 %d명" % mercs.size()
	elite_title.tooltip_text = "현재 출전 편성 기능은 없습니다. 첫 5명 빠른 선택이며 나머지 용병은 여관에서 관리합니다."
	for i in cards.size():
		var card := cards[i]
		if i >= mercs.size():
			card.id = ""
			card.button.text = "%d  빈 슬롯" % (i + 1)
			card.button.disabled = true
			card.portrait.texture = null
			card.portrait.set_meta("look", "")
			card.hp.value = 0
			card.status.text = "주점에서 용병 고용"
			continue
		var merc: MercenaryData = mercs[i]
		card.id = merc.id
		card.button.text = "%d  %s\nLv.%d · %s" % [i + 1, merc.display_name, merc.level, "검사" if merc.merc_class == MercenaryData.MercClass.SWORDSMAN else merc.get_class_name()]
		card.button.disabled = false
		var actor: Node = roster.get_actor(merc.id)
		card.hp.max_value = merc.max_hp
		card.hp.value = actor.current_hp if is_instance_valid(actor) else (merc.max_hp if merc.alive else 0)
		card.hp.tooltip_text = "HP %d / %d" % [int(card.hp.value), merc.max_hp]
		card.status.text = "%d / %d · %s" % [int(card.hp.value), merc.max_hp, STATES[actor.get_state()] if is_instance_valid(actor) else ("출전 대기" if merc.alive else "전사")]
		card.status.tooltip_text = "스킬·마나·상태이상 슬롯은 현재 지원되지 않습니다."
		card.panel.add_theme_stylebox_override("panel", DESIGN.box(DESIGN.INK, DESIGN.GOLD if selected_id == merc.id else Color("49404a"), 6))
		var look: String = actor._vfx_look if is_instance_valid(actor) else MercSprite3D.look_for(merc.id)
		if card.portrait.get_meta("look", "") != look:
			var atlas := AtlasTexture.new()
			atlas.atlas = load(MercSprite3D.sheet_path(look))
			atlas.region = Rect2(20, 18, 48, 48)
			card.portrait.texture = atlas
			card.portrait.set_meta("look", look)

func _select_slot(index: int) -> void:
	selected_id = cards[index].id
	selected_building = null
	_refresh_context()

func _building_selected(target: Node) -> void:
	selected_id = ""
	selected_building = target.get_parent() if is_instance_valid(target) else null
	_refresh_context()

func _refresh_context() -> void:
	context_key = _context_signature()
	context_info = null
	for child in context.get_children():
		context.remove_child(child)
		child.queue_free()
	if not selected_id.is_empty() and is_instance_valid(roster):
		var merc: MercenaryData = roster.get_mercenary(selected_id)
		if merc == null:
			selected_id = ""
			return
		_label(merc.display_name + " · 개별 지휘", context, true)
		var actor: Node = roster.get_actor(selected_id)
		context_info = _label("", context)
		var row := _row(context)
		_button("집결", row, _individual_command.bind(false), "밤 출전 중 사용" if not is_instance_valid(actor) else "")
		_button("퇴각", row, _individual_command.bind(true), "밤 출전 중 사용" if not is_instance_valid(actor) else "")
		_button("스킬", row, Callable(), "개별 스킬 로직 미지원")
		_button("포션 조건", row, Callable(), "자동 사용 체력 조건은 기존 고정 규칙이며 개별 설정은 미지원입니다.")
		var zones := _row(context)
		for zone in [1, 2, 3, 4]:
			_button(["북", "동", "남", "서"][zone - 1], zones, _defend.bind(zone))
		_label("자동 포션 · 기존 체력 조건 적용", context)
	elif is_instance_valid(selected_building):
		_label(selected_building.get_building_label() if selected_building.has_method("get_building_label") else ("성문 · " + selected_building.get_direction() if selected_building is Gate3D else String(selected_building.name)), context, true)
		if selected_building is Gate3D:
			context_info = _label("", context)
			_button("성문 개폐", context, _toggle_gate, "파괴된 성문" if selected_building.is_breached() else "")
			_button("수리 / 주둔", context, Callable(), "수리·주둔 시스템 미지원")
		else:
			if selected_building.has_method("get_core_type") and selected_building.get_core_type() == "keep":
				context_info = _label("", context)
			_label("시설 관리 · 기존 건물 창에서 조작", context)
	else:
		_label("전장 명령", context, true)
		var row := _row(context)
		var reason := "밤 전투 중 사용" if GameTime.get_phase() != GameTime.Phase.NIGHT else ""
		_button("전체 집결", row, _global_command.bind(TacticalCommandUI.Command.REGROUP), reason)
		_button("전체 퇴각", row, _global_command.bind(TacticalCommandUI.Command.RETREAT), reason)
		_button("집중 공격", context, _global_command.bind(TacticalCommandUI.Command.FOCUS_TARGET), reason)
		_label("용병 카드 선택 → 개별 지휘", context)

func _context_signature() -> String:
	var actor: Node = roster.get_actor(selected_id) if is_instance_valid(roster) else null
	return "%s/%s/%s/%s/%s" % [selected_id, selected_building.get_instance_id() if is_instance_valid(selected_building) else 0, GameTime.get_phase(), is_instance_valid(actor), selected_building.is_breached() if selected_building is Gate3D else false]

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
	troop_body.visible = phase == GameTime.Phase.NIGHT
	event_body.visible = phase == GameTime.Phase.NIGHT
	_event("야간 방어전 시작" if phase == GameTime.Phase.NIGHT else "새로운 낮 · 마을 운영", phase == GameTime.Phase.NIGHT)
	_refresh_context()

func _death_event(id: String) -> void:
	var record = DeathLedger.get_record(id)
	_event("사망 · " + record.display_name, record.source_kind == DeathRecord.SourceKind.MERCENARY)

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

func _core_failed(_core: Node) -> void:
	_event("거점 붕괴 · 방어 실패", true)
	core_alert.show()

func _event(text: String, urgent: bool) -> void:
	if urgent:
		event_body.show()
	event_items.push_front({"text": text, "urgent": urgent})
	if event_items.size() > 40:
		event_items.pop_back()
	for child in events.get_children():
		events.remove_child(child)
		child.queue_free()
	for i in event_items.size():
		var entry := event_items[i]
		var label := _label(("!  " if entry.urgent else "·  ") + entry.text, events)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.add_theme_font_size_override("font_size", 12)
		if entry.urgent:
			label.add_theme_color_override("font_color", Color("e9a47c"))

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

func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		selected_id = ""
		selected_building = null
		_refresh_context()
	if event is InputEventKey and event.pressed and not event.echo and event.alt_pressed and event.keycode >= KEY_1 and event.keycode <= KEY_5:
		for group_name in ["recruitment_ui", "inn_roster_ui", "village_supply_ui", "world_map_overlay"]:
			var window := get_tree().get_first_node_in_group(group_name)
			if window is Control and window.visible:
				return
		var placement := get_tree().get_first_node_in_group("building_placement")
		if placement != null and placement._active:
			return
		_select_slot(event.keycode - KEY_1)
		get_viewport().set_input_as_handled()
