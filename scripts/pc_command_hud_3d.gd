extends "res://scripts/command_hud_3d.gd"

const GOLD := Color("edd299")
const BRASS := Color("a88752")
const DAY := Color("231f19", 0.97)
const NIGHT := Color("17202a", 0.97)
const TOP_H := 42.0

var strip: Panel
var phase_icon: TextureRect
var checklist: PanelContainer
var fold: Button
var report: Button
var garrison: Button
var repairs: Button
var folded := false
var menu_anchor: Button
var open_menu: PanelContainer
var status: Label
var dragging: Control
var drag_delta := Vector2.ZERO
var panning := false
var pan_start := Vector2.ZERO
var last_night := false
var danger_target: Node3D
var scroll: ScrollContainer

func _ready() -> void:
	super()
	strip = Panel.new()
	strip.name = "PCMenuBar"
	add_child(strip)
	move_child(strip, 0)
	_setup_clock()
	_setup_army()
	_setup_report()
	scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	context_panel.add_child(scroll)
	context.reparent(scroll)
	context.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_drag_handle(squad_window.get_child(0).get_child(0), squad_window)
	map.mouse_filter = Control.MOUSE_FILTER_STOP
	map.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	map.tooltip_text = "클릭한 위치로 시점 이동  ·  지역 지도 M"
	map.gui_input.connect(_map_event)
	map.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	squad_window.z_index = 12
	core_alert.z_index = 15
	status = _label("", self)
	status.add_theme_font_size_override("font_size", 12)
	_hud_outline(status)
	status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_refresh()

func _skin(tint: Color, pad: int = 6) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = tint
	box.border_color = BRASS
	box.set_border_width_all(1)
	box.set_content_margin_all(pad)
	return box

func _art(parent: Control, path: String, height: int) -> TextureRect:
	var image := TextureRect.new()
	image.texture = load("res://ui/icons/" + path + ".png")
	image.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.custom_minimum_size = Vector2(height, height)
	image.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(image)
	return image

func _setup_clock() -> void:
	var row := top.get_child(0) as HBoxContainer
	dial.hide()
	var old := date_label.get_parent()
	_art(row, "dock_house", 25)
	_heading(_label("변경 마을", row, true), 16).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	phase_icon = _art(row, "sun", 19)
	date_label.reparent(row)
	time_label.reparent(row)
	for label in [date_label, time_label]:
		label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		label.add_theme_font_size_override("font_size", 14)
	time_label.add_theme_color_override("font_color", GOLD)
	var speeds := speed_buttons[0].get_parent() as Control
	speeds.reparent(row)
	speeds.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.remove_child(old)
	old.queue_free()
	(resource_panel.get_child(0) as HBoxContainer).add_theme_constant_override("separation", 10)

func _build_navigation() -> void:
	if dock != null:
		_close_menu()
		return
	dock = _panel(self)
	dock.name = "Dock"
	dock.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	var row := _row(dock)
	row.add_theme_constant_override("separation", 2)
	var build := _nav(row, "건설", "build", "B", _send_action.bind("build"))
	management_buttons.append(build)
	var village := _menu(row, "마을")
	for entry in [
		["옮기기", "move", "G", begin_move],
		["생산", "production", "", _open_management.bind("village_supply_ui")],
		["고용", "recruit", "", func(): TavernInteriorUI.open_in(get_tree())],
		["여관", "inn", "", _open_management.bind("inn_roster_ui")]]:
		management_buttons.append(_nav(village, entry[0], entry[1], entry[2], entry[3]))
	var army := _menu(row, "병력")
	_nav(army, "부대 편성", "squad", "U", toggle_squad_window)
	_nav(army, "정예 용병", "mercenary", "Tab", toggle_elites)
	_nav(army, "퇴각 지점", "move", "T", _begin_retreat_pick)
	_nav(row, "작전", "ops", "O", toggle_operations_board)
	_nav(row, "원정", "expedition", "P", _send_action.bind("dungeon_prep"))
	_nav(row, "지도", "map", "M", _send_action.bind("world_map"))
	_nav(row, "기록", "ledger", "L", _send_action.bind("death_ledger"))
	_nav(row, "메뉴", "menu", "Esc", _send_action.bind("ui_cancel"))

func _nav(parent: Control, title: String, id: String, key: String, callback: Callable) -> Button:
	var label := title + ("   " + key if key != "" else "")
	var sub := parent is VBoxContainer
	var b := _flat(label if sub else title, parent, func(): _close_menu(); callback.call())
	b.name = "Dock_" + id
	b.set_meta("label", label)
	b.tooltip_text = label
	b.custom_minimum_size = Vector2(164 if sub else 45, 29)
	if sub:
		b.icon = load("res://ui/icons/dock_" + id + ".png")
		b.add_theme_constant_override("icon_max_width", 18)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	return b

func _menu(parent: Control, title: String) -> VBoxContainer:
	var trigger := _flat(title + " ▾", parent, Callable())
	var panel := _panel(self)
	panel.add_theme_stylebox_override("panel", _skin(DAY))
	panel.z_index = 10
	panel.hide()
	trigger.pressed.connect(func():
		var was_open := panel.visible
		_close_menu()
		if not was_open:
			open_menu = panel
			menu_anchor = trigger
			panel.position = Vector2(trigger.global_position.x, strip.size.y)
			panel.show()
	)
	return _column(panel)

func _close_menu() -> void:
	if is_instance_valid(open_menu):
		open_menu.hide()
	open_menu = null
	menu_anchor = null

func _setup_army() -> void:
	var stack := elite_title.get_parent().get_parent() as VBoxContainer
	elite_commands.reparent(stack)
	elite_commands.add_theme_constant_override("separation", 4)
	elite_commands.alignment = BoxContainer.ALIGNMENT_CENTER
	stack.add_theme_constant_override("separation", 3)
	for card in cards:
		card.button.custom_minimum_size = Vector2(34, 29)
		card.button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		card.button.add_theme_constant_override("icon_max_width", 28)
		card.button.add_theme_stylebox_override("normal", StyleBoxEmpty.new())

func _refresh_cards() -> void:
	super()
	for card in cards:
		if card.button.icon != null:
			card.button.text = ""
		else:
			card.button.text = card.name.text.left(2)

func _refresh_squad_row() -> void:
	var old := _squad_row_key
	super()
	if old == _squad_row_key or squad_row.get_child_count() == 0:
		return
	var items := squad_row.get_children()
	var list := _column(squad_row)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 2)
	for i in items.size():
		var b := items[i] as Button
		if b == null:
			items[i].hide()
			continue
		b.reparent(list)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.text = "  %d     %s" % [i, b.text]
		b.custom_minimum_size = Vector2(212, 23)
		b.clip_text = true
		b.tooltip_text += "\n숫자 %d  ·  저장한 부대가 있으면 그 부대를 선택합니다" % i

func _setup_report() -> void:
	checklist = _panel(self)
	checklist.name = "FieldReport"
	var col := _column(checklist)
	col.add_theme_constant_override("separation", 1)
	fold = _flat("", col, _toggle_report)
	fold.name = "ToggleReport"
	fold.add_theme_color_override("font_color", GOLD)
	fold.add_theme_font_size_override("font_size", 15)
	fold.tooltip_text = "점검 목록 접기 / 펼치기  ·  V"
	col.add_child(HSeparator.new())
	report = _flat("", col, toggle_operations_board)
	report.tooltip_text = "작전판 O"
	garrison = _flat("", col, toggle_squad_window)
	garrison.tooltip_text = "부대 편성 U"
	repairs = _flat("", col, _inspect_damage)
	for b in [fold, report, garrison, repairs]:
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text = true
		b.custom_minimum_size = Vector2(228, 24)
		b.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
		b.add_theme_stylebox_override("hover", _skin(Color("765f3e", 0.45), 0))
	var forecast := get_node_or_null("ThreatForecast") as Control
	if forecast != null:
		forecast.hide()

func _toggle_report() -> void:
	folded = not folded
	_layout()

func _inspect_damage() -> void:
	if is_instance_valid(danger_target):
		select_structure(danger_target)
		_center_on(danger_target.global_position)

func _update_report(battle: bool) -> void:
	var forecast := get_node_or_null("ThreatForecast") as Control
	var info := _raid_details() if battle else _tonight_preview()
	var brief := " · ".join(info)
	if forecast != null and forecast.tooltip_text != "":
		brief = forecast.tooltip_text
	fold.text = ("＋  " if folded else "－  ") + ("방어 상황" if battle else "해 지기 전 점검")
	report.text = brief
	report.tooltip_text = brief + "\n" + "\n".join(info) + "\n작전판 O"
	var sr := _squads()
	var count: int = sr.elite_list().size() if sr != null else 0
	garrison.text = "정예 %d / 5     일반병 %s" % [count, squad_label.text]
	danger_target = null
	var weakest := 1.0
	for target in _town_gates() + WatchTower3D.towers(get_tree()):
		var ratio := float(SiegeTarget3D.hp_of(target)) / maxf(1, SiegeTarget3D.max_of(target))
		if ratio < weakest:
			weakest = ratio
			danger_target = target
	if danger_target != null:
		var title := "감시탑" if danger_target is WatchTower3D else _gate_name(danger_target.get_direction())
		repairs.text = "%s 내구도 %d%%    ›" % [title, roundi(100 * weakest)]
		repairs.tooltip_text = "내구도가 가장 낮은 방어시설로 이동"
		repairs.add_theme_color_override("font_color", PALETTE.BAD)
	else:
		repairs.text = "성문과 감시탑 양호"
		repairs.tooltip_text = "파손된 성문과 감시탑이 없습니다"
	repairs.disabled = danger_target == null

func _refresh() -> void:
	super()
	if status == null:
		return
	var battle := UnitCommand3D.battle_on(get_tree())
	var night := GameTime.get_phase() == GameTime.Phase.NIGHT
	if not strip.has_theme_stylebox_override("panel") or night != last_night:
		last_night = night
		var tint := NIGHT if night else DAY
		var bar := _skin(tint, 0)
		bar.border_width_left = 0
		bar.border_width_top = 0
		bar.border_width_right = 0
		strip.add_theme_stylebox_override("panel", bar)
		checklist.add_theme_stylebox_override("panel", _skin(Color(tint, 0.84)))
		elite_panel.add_theme_stylebox_override("panel", _skin(Color(tint, 0.89)))
		phase_icon.texture = load("res://ui/icons/moon.png" if night else "res://ui/icons/sun.png")
	_update_report(battle)
	status.text = "1–5  부대     Alt+1–5  정예     우클릭  이동·공격" if battle else "B  건설     U  편성     O  작전판     V  점검 목록"
	_layout()

func _layout() -> void:
	if status == null:
		return
	var view := get_viewport_rect().size
	var battle := UnitCommand3D.battle_on(get_tree())
	var pad := 12.0
	top.size = top.get_combined_minimum_size()
	dock.size = dock.get_combined_minimum_size()
	resource_panel.size = resource_panel.get_combined_minimum_size()
	var narrow := top.size.x + dock.size.x + resource_panel.size.x + 52 > view.x
	var bar_h := TOP_H + (34 if narrow else 0)
	strip.size = Vector2(view.x, bar_h)
	top.position = Vector2(pad, (TOP_H - top.size.y) / 2)
	dock.position = Vector2(pad if narrow else top.position.x + top.size.x + 18, TOP_H if narrow else (TOP_H - dock.size.y) / 2)
	resource_panel.position = Vector2(view.x - resource_panel.size.x - pad, (TOP_H - resource_panel.size.y) / 2)
	if open_menu != null:
		open_menu.position = Vector2(menu_anchor.global_position.x, bar_h)
	var ceiling := bar_h + pad
	var floor_y := view.y - pad
	for item in [report, garrison, repairs, fold.get_parent().get_child(1)]:
		item.visible = not folded
	checklist.position = Vector2(pad, ceiling)
	checklist.size = Vector2(252, 0)
	var report_base := ceiling + checklist.size.y + 5
	gate_summary.visible = battle and not gate_summary.text.is_empty()
	gate_summary.size = Vector2(252, 27)
	gate_summary.position = Vector2(pad, report_base)
	if gate_summary.visible:
		report_base += gate_summary.size.y + 6
	gate_panel.visible = gate_summary.visible and gates_open and gate_list.get_child_count() > 0
	gate_panel.size = Vector2(256, 0)
	gate_panel.position = Vector2(274, ceiling)
	gate_panel.z_index = 5
	events.position = Vector2(pad + 4, report_base)
	events.size = Vector2(320, 0)
	unit_panel.visible = unit_panel.visible and battle
	unit_panel.size = Vector2(374, 0)
	unit_panel.position = Vector2(pad, floor_y - unit_panel.size.y)
	status.visible = not unit_panel.visible
	status.size = status.get_combined_minimum_size()
	status.position = Vector2(pad + 4, floor_y - status.size.y)
	elite_panel.visible = elites_visible()
	elite_commands.visible = battle and not unit_panel.visible
	retreat_flag_button.visible = not unit_panel.visible
	elite_panel.size = Vector2(252, 0)
	var army_bottom := (unit_panel.position.y if unit_panel.visible else status.position.y) - 9
	elite_panel.position = Vector2(pad, maxf(report_base, minf(view.y * 0.42, army_bottom - elite_panel.size.y)))
	if elite_panel.visible and events.position.y + events.get_combined_minimum_size().y > elite_panel.position.y:
		events.position = Vector2(278, ceiling)
	var right_bottom := floor_y - (59.0 if hud.get_parent().has_node("VillageOverview3D") else 0.0)
	var height_limit := right_bottom - ceiling - 24
	scroll.custom_minimum_size.y = minf(context.get_combined_minimum_size().y, height_limit)
	context_panel.size = Vector2(maxf(RIGHT_W, 364), 0)
	_position_window(context_panel, Vector2(view.x - context_panel.size.x - pad, right_bottom - context_panel.size.y), ceiling, right_bottom)
	map.visible = GameSettings.show_minimap
	map.size = Vector2(196, 144)
	map.position = Vector2(view.x - map.size.x - pad, right_bottom - map.size.y)
	if context_panel.visible and context_panel.get_rect().intersects(map.get_rect()):
		map.position.y = ceiling
		if context_panel.get_rect().intersects(map.get_rect()):
			map.visible = false
	squad_window.size = Vector2(minf(1120, view.x - 2 * pad), minf(650, right_bottom - ceiling))
	_position_window(squad_window, Vector2((view.x - squad_window.size.x) / 2, ceiling + (right_bottom - ceiling - squad_window.size.y) / 2), ceiling, right_bottom)
	core_alert.position = Vector2((view.x - 600) / 2, 120)
	core_alert.size = Vector2(600, 0)

func _position_window(window: Control, origin: Vector2, ceiling: float, bottom: float) -> void:
	var desired: Vector2 = window.get_meta("pc_position", origin)
	var limit := Vector2(get_viewport_rect().size.x - 8, bottom) - window.size
	window.position = desired.clamp(Vector2(8, ceiling), limit.max(Vector2(8, ceiling)))

func _window_header(title: String, subtitle: String, portrait: Texture2D) -> void:
	super(title, subtitle, portrait)
	_drag_handle(context_title.get_parent().get_parent(), context_panel)

func _drag_handle(head: Control, window: Control) -> void:
	head.mouse_filter = Control.MOUSE_FILTER_STOP
	head.mouse_default_cursor_shape = Control.CURSOR_MOVE
	head.gui_input.connect(func(event):
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			dragging = window
			drag_delta = get_global_mouse_position() - window.global_position
			head.accept_event()
	)

func _camera_control() -> Node:
	return get_tree().get_first_node_in_group("camera_controller_3d")

func _center_on(point: Vector3) -> void:
	var camera := _camera_control()
	if camera != null and not camera.is_focus_active():
		camera.pan_camera(point - camera.position)

func _map_event(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and not _modal_open():
		var origin: Vector2 = map._world_to_map(Vector3.ZERO)
		var delta: Vector2 = (event.position - origin) / map._scale()
		_center_on(Vector3(delta.x, 0, delta.y))
		map.accept_event()

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventMouseButton:
		if not event.pressed:
			if event.button_index == MOUSE_BUTTON_LEFT:
				dragging = null
			if event.button_index == MOUSE_BUTTON_MIDDLE:
				panning = false
		elif open_menu != null and not open_menu.get_global_rect().has_point(event.position) and not menu_anchor.get_global_rect().has_point(event.position):
			_close_menu()
	elif event is InputEventMouseMotion:
		if dragging != null and dragging.visible:
			dragging.set_meta("pc_position", event.position - drag_delta)
			_layout()
			accept_event()
		elif panning:
			var camera := _camera_control()
			if camera != null and not _modal_open():
				camera.pan_camera(camera.ground_point_from_screen(pan_start) - camera.ground_point_from_screen(event.position))
			pan_start = event.position
			accept_event()
	elif event is InputEventKey and event.pressed and open_menu != null:
		_close_menu()
		if event.keycode == KEY_ESCAPE:
			accept_event()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_MIDDLE and event.pressed:
		if is_visible_in_tree() and not _modal_open() and not squad_window.visible:
			panning = true
			pan_start = event.position
			get_viewport().set_input_as_handled()

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and not event.alt_pressed and not event.ctrl_pressed and not event.meta_pressed and not _modal_open() and not squad_window.visible:
		if event.keycode == KEY_V:
			_toggle_report()
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_HOME:
			_center_on(Vector3.ZERO)
			get_viewport().set_input_as_handled()
			return
		if event.keycode >= KEY_1 and event.keycode <= KEY_5 and unit_command != null and unit_command.active():
			var n: int = event.keycode - KEY_0
			var sr := _squads()
			if not unit_command.groups.has(n) and sr != null and sr.squads.size() >= n:
				_select_squad(sr.squads[n - 1].id)
				get_viewport().set_input_as_handled()
				return
	super(event)
