extends Control

## 마을과 전투에서 쓰는 HUD. 배치·건설·시설 창은 기존 소유자가 열고 닫는다.
const P := preload("res://ui/field_hud/ink.gd")
const Hit := preload("res://ui/field_hud/hud_button.gd")
const Watch := preload("res://ui/field_hud/watch.gd")
const Notice := preload("res://ui/field_hud/notice.gd")
const Formation := preload("res://ui/field_hud/formation.gd")
const Orders := preload("res://ui/field_hud/orders.gd")
const Navigation := preload("res://ui/field_hud/navigation.gd")
const Preference := preload("res://ui/field_hud/preference.gd")
var hud
var watch: Watch
var board: Notice
var line: Formation
var orders: Orders
var nav: Navigation
var rows: Array = []
var percent := 100
var _battle := false
var _placing := {}
var _targets: Array[Hit] = []
var prompt: Label
var _tooltip: PanelContainer
var _tip: Label
var _under: Hit
var _pointer := Vector2.INF
var _hover_time := 0.0
var _drawn := false


func _init(owner_hud) -> void:
	hud = owner_hud
	name = "FieldHUD"
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	percent = Preference.percent()
	watch = Watch.new(hud)
	board = Notice.new(hud)
	line = Formation.new(hud)
	orders = Orders.new(hud)
	nav = Navigation.new(hud)
	for part in [watch, board, line, orders, nav]:
		add_child(part)
	prompt = Label.new()
	prompt.name = "OrderPrompt"
	prompt.mouse_filter = MOUSE_FILTER_IGNORE
	prompt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt.add_theme_font_override("font", P.font(0))
	prompt.add_theme_color_override("font_color", P.CREAM)
	prompt.add_theme_font_size_override("font_size", 15)
	var backing := StyleBoxFlat.new()
	backing.bg_color = Color("241612ed")
	backing.content_margin_left = 10
	backing.content_margin_right = 10
	backing.content_margin_top = 6
	backing.content_margin_bottom = 6
	prompt.add_theme_stylebox_override("normal", backing)
	add_child(prompt)
	prompt.hide()
	_make_hint()
	hide()


func _ready() -> void:
	add_to_group("field_huds")


## 부모 HUD의 명령판 자체를 새 조작판의 컨테이너로 쓴다. 선택·닫기와 입력의 소유자는 하나다.
func attach_orders() -> void:
	hud.unit_panel_box.hide()
	hud.unit_panel.mouse_filter = MOUSE_FILTER_IGNORE
	hud.unit_panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	hud.unit_panel.reparent(self, false)
	move_child(hud.unit_panel, orders.get_index())
	orders.reparent(hud.unit_panel, false)


func has_open_popup() -> bool:
	return is_visible_in_tree() and (hud.gate_panel.visible or is_instance_valid(hud.open_menu) or hud.shelf.visible)


func close() -> void:
	if is_instance_valid(hud.open_menu):
		hud._close_menu()
	elif hud.gate_panel.visible:
		hud.gates_open = false
	elif hud.shelf.visible:
		hud.workers_open = false
	hud._layout()


func set_percent(n: int) -> void:
	if n in Preference.STEPS:
		percent = n
		hud._layout()


func refresh(battle: bool) -> void:
	_battle = battle
	watch.refresh(battle)
	board.refresh(battle, rows)
	line.refresh(battle)
	_drawn = true


func layout(view: Vector2, battle: bool) -> void:
	if not _drawn or _battle != battle:
		refresh(battle)
	var factor := maxf(0.85, view.y / 1080.0 * percent * 0.01)
	scale = Vector2.ONE * factor
	size = view / factor
	watch.layout(size.x, battle)
	board.layout(battle)
	nav.layout(size, battle)
	var selection: Array = hud.unit_command.alive_selected() if battle and hud.unit_command != null else []
	line.select(selection, battle)
	var edge := 152.0 if hud._left_folded else (195.0 if not battle else 152.0)
	if board.visible:
		edge = 360.0 if not battle else (298.0 if board.alarm.visible else 260.0)
	line.layout(size, battle, edge)
	orders.refresh(selection, line.parties, size)
	show()


func leave() -> void:
	_tooltip.hide()
	_drawn = false
	hide_posts()
	hide()


func _make_hint() -> void:
	_tooltip = PanelContainer.new()
	_tooltip.name = "Hint"
	_tooltip.z_index = 12
	_tooltip.mouse_filter = MOUSE_FILTER_IGNORE
	var wood := StyleBoxFlat.new()
	wood.bg_color = Color("251712f7")
	wood.border_color = Color("79543a")
	wood.set_border_width_all(2)
	wood.shadow_size = 5
	wood.shadow_offset = Vector2(0, 4)
	wood.shadow_color = Color("06061098")
	wood.content_margin_left = 13
	wood.content_margin_right = 13
	wood.content_margin_top = 7
	wood.content_margin_bottom = 7
	_tooltip.add_theme_stylebox_override("panel", wood)
	_tip = Label.new()
	_tip.mouse_filter = MOUSE_FILTER_IGNORE
	_tip.add_theme_font_override("font", P.Style.BODY)
	_tip.add_theme_color_override("font_color", P.CREAM)
	_tip.add_theme_font_size_override("font_size", 14)
	_tip.add_theme_constant_override("line_spacing", 2)
	_tooltip.add_child(_tip)
	add_child(_tooltip)
	_tooltip.hide()


# 전술 정지로 UnitCommand의 입력 처리가 멎을 때만 원래의 선택 규칙을 사용한다.
# 상위 창이 소유한 Esc와 카메라 입력은 건드리지 않는다. 우클릭은 명령 대기 취소만 받는다.
func _paused_selection() -> bool:
	if not get_tree().paused or not _battle or not is_visible_in_tree() or hud._window_open():
		return false
	if hud.gates_open or is_instance_valid(hud.open_menu):
		return false
	var options := get_tree().get_first_node_in_group("options_menu")
	if options != null and (options.visible or options._other_window() != null):
		return false
	return hud.unit_command != null and not hud.unit_command.can_process() and hud.unit_command.active()


func _input(event: InputEvent) -> void:
	if event is InputEventMouse:
		_pointer = event.position
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE and _paused_selection():
		hud.unit_command._input(event)
		hud._layout()


func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventMouseButton or not _paused_selection():
		return
	if event.button_index == MOUSE_BUTTON_LEFT or (event.button_index == MOUSE_BUTTON_RIGHT and hud.unit_command.target_order != UnitCommand3D.TargetOrder.NONE):
		hud.unit_command._mouse_button(event)
		hud._layout()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	if not _placing.is_empty():
		_arrange_targets()
	var over := get_viewport().gui_get_hovered_control() as Hit
	if is_instance_valid(over) and (not is_ancestor_of(over) or (_pointer.is_finite() and not over.get_global_rect().has_point(_pointer))):
		over = null
	if over != _under:
		_under = over
		_hover_time = 0.0
		_tooltip.hide()
	if not is_instance_valid(over) or not over.is_visible_in_tree() or over.help.is_empty() or get_viewport().gui_is_dragging() or is_instance_valid(hud.open_menu) or hud._modal_open():
		_tooltip.hide()
		return
	_hover_time += delta / maxf(0.01, Engine.time_scale)
	var card := over.get_parent() == line
	if _hover_time < (0.10 if card else 0.40) or over.button_pressed:
		_tooltip.hide()
		return
	if _tip.text != over.help or not _tooltip.visible:
		_tip.text = over.help
		var w := 0.0
		for part in over.help.split("\n"):
			w = maxf(w, P.width(part))
		_tip.custom_minimum_size.x = minf(338, ceilf(w) + 2)
		_tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if w > 338 else TextServer.AUTOWRAP_OFF
		_tooltip.show()
		_tooltip.reset_size()
	var r := Rect2((over.get_global_rect().position - global_position) / scale, over.size)
	var extent := _tooltip.size
	var pos := Vector2(r.get_center().x - extent.x * 0.5, r.position.y - extent.y - 11)
	if over.get_parent() == nav:
		pos.y = size.y - (100 if _battle else 186) - extent.y
		pos.x = minf(pos.x, size.x - extent.x - 96)
	elif card:
		# 두 번째 열이 있는 경우에도 이웃한 카드 위에 도움말을 덮지 않는다.
		if over in line.heroes:
			pos.x = 0
			for b in line.heroes:
				pos.x = maxf(pos.x, b.get_rect().end.x + 14)
		else:
			pos.x = size.x
			for b in line.parties:
				pos.x = minf(pos.x, b.position.x - extent.x - 15)
		pos.y = r.get_center().y - extent.y * 0.5
		if orders.visible and pos.y + extent.y > size.y - 154:
			pos.y = size.y - 154 - extent.y
	elif r.position.y < 310:
		pos.x = r.end.x + 14 if r.get_center().x < size.x * 0.5 else r.position.x - extent.x - 14
		pos.y = r.get_center().y - extent.y * 0.5
	_tooltip.position = pos.clamp(Vector2(6, 6), size - extent - Vector2(6, 6)).round()


func covers(rect: Rect2, include_targets := true) -> bool:
	if not is_visible_in_tree():
		return false
	if include_targets:
		for target in _targets:
			if target.is_visible_in_tree() and target.get_global_rect().intersects(rect):
				return true
		if prompt.visible and prompt.get_global_rect().intersects(rect):
			return true
	for branch in [watch, board, line, orders, nav]:
		for b in branch.get_children():
			if b is Hit and b.is_visible_in_tree() and b.get_global_rect().intersects(rect):
				return true
	return false


## 낮의 카드를 끌 때만 주둔 위치를 표시한다. 판정·저장은 기존 station에 맡긴다.
func show_posts(data: Dictionary) -> void:
	_placing = data
	if _targets.is_empty():
		for id in DefensePosts3D.POSTS:
			if not DefensePosts3D.is_main(id):
				continue
			var b := Hit.new(self, "Station_" + id, Vector2.ZERO, Vector2(124, 42), _paint_post)
			b.data.id = id
			b.describe(DefensePosts3D.name_of(id))
			b.set_drag_forwarding(Callable(), _accept.bind(b), _drop.bind(b))
			_targets.append(b)
	_arrange_targets()


func _arrange_targets() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var pointer := _pointer / scale
	if hud.elites_visible():   # 배치 화면에서는 늘 떠 있는 진지 표지(board_tags)가 받는다
		for b in _targets:
			b.hide()
		line.move_preview(pointer, size, Rect2())
		return
	var used: Array[Rect2] = []
	var drop := Rect2()
	for b in _targets:
		var goal := DefensePosts3D.point_of(get_tree(), b.data.id)
		var source := cam.unproject_position(goal) / scale - b.size * 0.5
		var pos := source.clamp(Vector2(10, 10), size - b.size - Vector2(10, 10)).round()
		var r := _slot(pos, b.size, used)
		b.visible = not _battle and r.has_area()
		if b.visible:
			b.position = r.position
			used.append(r)
			b.data.over = r.has_point(pointer)
			if b.data.over:
				drop = r
			b.queue_redraw()
	line.move_preview(pointer, size, drop)


func _slot(pos: Vector2, span: Vector2, used: Array[Rect2]) -> Rect2:
	# 화면 밖 진지를 가장자리에 붙여도 서로 가리지 않게 한 칸씩 옮긴다.
	for left in [pos.x, roundf((size.x - span.x) / 2)]:
		for step in 12:
			var direction := 1 if step % 2 == 1 else -1
			var pitch := (span.y + 6) * ceili(step * 0.5)
			var r := Rect2(Vector2(left, pos.y + direction * pitch), span)
			if r.position.y < 5 or r.end.y > size.y - 5:
				continue
			if covers(Rect2(r.position * scale, span * scale), false):
				continue
			if not used.any(func(other): return r.grow(4).intersects(other)):
				return r
	return Rect2()


func _paint_post(b: Hit) -> void:
	var r := Rect2(2, 6, 120, 30)
	var on := _accept(Vector2.ZERO, _placing, b)
	var over: bool = b.data.get("over", false) and on
	P.stamp(b, "plate_gate", r.position, Color(1.44, 1.35, 1.28) if over else Color.WHITE)
	if on:
		b.draw_rect(r.grow(1), P.EDGE if over else Color("b9a18a"), false, 2 if over else 1)
	else:
		var pts := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y), r.position]
		for i in 4:
			b.draw_dashed_line(pts[i], pts[i + 1], P.DIM, 2.0, 5.0)
	P.label(b, b.size * 0.5, DefensePosts3D.name_of(b.data.id), 16, P.CREAM, 800)


func _accept(_point: Vector2, data: Variant, b: Hit) -> bool:
	return b.is_visible_in_tree() and not _battle and data == _placing and hud.can_station(data)


func _drop(at: Vector2, data: Variant, b: Hit) -> void:
	if _accept(at, data, b):
		hud.station(data, b.data.id)
	hide_posts()


func hide_posts() -> void:
	_placing = {}
	for b in _targets:
		b.hide()
