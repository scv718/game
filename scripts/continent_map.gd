extends Control

## 대륙 지도(2026-12-24): 지도 창(WorldMapOverlay)의 '대륙' 화면. 펼친 두 쪽을 지도 한 장이 덮는다.
## 바탕 그림에는 땅과 건물만 있고, 길·이름·게이트는 WorldRoads 상태에 따라 여기서 그린다.

const Data := preload("res://scripts/world_roads_data.gd")
const Roads := preload("res://scripts/world_roads.gd")
const Kit := preload("res://scripts/window_kit.gd")
const Style := preload("res://scripts/board_style.gd")
const Icons := preload("res://scripts/item_icons.gd")
const ART := "res://ui/maps/continent.webp"
const ART_SIZE := Vector2(3200, 2300)
## 바탕 그림에 없는 마을 두 종류. 데이터에 길목으로 더하기만 하면 여기서 그린다.
const ADDED := {"hamlet": preload("res://ui/maps/hamlet.png"), "town": preload("res://ui/maps/town.png")}
const MAX_ZOOM := 1.7
const WHEEL_STEP := 1.18
const INK := Color("3a2a1c")
const PAPER := Color("f0e2c2")
## 길 상태 세 가지: 이어짐 / 이을 수 있음 / 아직 모름
const LINKED := Color("ffd76a")
const OPEN := Color("e0451c")
const UNKNOWN := Color(0.38, 0.27, 0.18, 0.78)
const STATE_KO := {"linked": "이어짐", "open": "이을 수 있음", "unknown": "아직 모름"}
const ICON_RADIUS := {"capital": 56.0, "home": 34.0, "city": 32.0, "port": 26.0, "fort": 26.0, "tower": 20.0, "village": 22.0, "north": 22.0, "ruin": 25.0, "hamlet": 22.0, "town": 26.0}
const LABEL_SIZE := {"capital": 40.0, "home": 32.0, "city": 26.0}
const SAME_LINE := "길을 이으면 다음 길목을 이을 수 있습니다."

var k := 1.0
var selected := ""
var _sell_to := ""
var _stake: int = Data.STAKES[-1]
var _art: Texture2D
var _roads: Node
var _zoom := 0.0   # 0 = 아직 펼친 적 없음
var _offset := Vector2.ZERO
var _hover := ""
var _drag_from := Vector2.INF
var _dragging := false
var _dashes: Array = []   # Data.roads()와 같은 순서의 점선 조각
var _trimmed: Array = []
var _card: PanelContainer
var _count: Label
var _caravan_note: Label
var _panel: PanelContainer
var _info: VBoxContainer
var _zoom_box: VBoxContainer
var _caravan_line := PackedVector2Array()
var _live: Array[Callable] = []   # 자원이 바뀔 때 다시 적을 글자와 단추


func _ready() -> void:
	name = "ContinentMap"
	clip_contents = true
	focus_mode = Control.FOCUS_NONE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mouse_exited.connect(func(): _set_hover(""))
	get_node("/root/VillageResources").changed.connect(func(_id, _amount): _update())
	get_node("/root/GameTime").phase_changed.connect(func(_phase, _day): _refresh.call_deferred())
	_card = Kit.board(self)
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var column := VBoxContainer.new()
	_card.add_child(column)
	column.add_theme_constant_override("separation", 1)
	Kit.label(column, "대륙 전도", "Head")
	for state in STATE_KO:
		var row := HBoxContainer.new()
		column.add_child(row)
		var sample := Control.new()
		sample.name = "Sample_" + state
		sample.size_flags_vertical = Control.SIZE_EXPAND_FILL
		sample.draw.connect(_draw_sample.bind(sample, state))
		row.add_child(sample)
		Kit.label(row, STATE_KO[state], "Small")
	Kit.label(column, "휠로 확대, 끌어서 이동", "Small")
	_count = Kit.label(column, "", "Accent")
	_caravan_note = Kit.label(column, "", "Good")
	_panel = Kit.board(self)
	_panel.name = "SitePanel"
	_info = VBoxContainer.new()
	_panel.add_child(_info)
	_zoom_box = VBoxContainer.new()
	add_child(_zoom_box)
	for entry in [["+", "확대", WHEEL_STEP * WHEEL_STEP], ["−", "축소", 1.0 / WHEEL_STEP / WHEEL_STEP]]:
		var b := Button.new()
		b.text = entry[0]
		b.tooltip_text = entry[1]
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(func(): _zoom_at(size / 2, entry[2]))
		_zoom_box.add_child(b)


## 지도 창이 열리거나 크기가 바뀔 때 부른다. sheet = 지도 한 장이 놓일 자리.
func show_at(sheet: Rect2, scale_k: float) -> void:
	if _art == null:
		_art = load(ART)
		_build_lines()
	if not is_instance_valid(_roads):
		_roads = Roads.service(get_tree())
		_roads.changed.connect(_refresh)
	var center := (size / 2 - _offset) / _zoom if _zoom > 0 else ART_SIZE / 2
	var ratio := _zoom / _fit_zoom() if _zoom > 0 else 1.0
	k = scale_k
	position = sheet.position
	size = sheet.size
	_zoom = _fit_zoom() * ratio
	_offset = size / 2 - center * _zoom
	_clamp_view()
	var paper: StyleBoxFlat = Style.flat(PAPER, 12 * k, Color("6b4a2c"), maxi(2, roundi(2 * k)))
	paper.shadow_color = Color(0.1, 0.05, 0.02, 0.35)
	paper.shadow_size = roundi(5 * k)
	_card.add_theme_stylebox_override("panel", paper)
	_panel.add_theme_stylebox_override("panel", paper)
	for state in STATE_KO:
		_card.find_child("Sample_" + state, true, false).custom_minimum_size = Vector2(46, 20) * k
	_card.position = Vector2(12, 12) * k
	_card.reset_size()
	for b in _zoom_box.get_children():
		b.custom_minimum_size = Vector2(38, 38) * k
		for state in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(state, Style.flat(PAPER if state == "normal" else PAPER.darkened(0.12), 4 * k, Color("6b4a2c"), maxi(1, roundi(2 * k))))
	_zoom_box.reset_size()
	_zoom_box.position = Vector2(12 * k, size.y - _zoom_box.size.y - 12 * k)
	_refresh()


func _fit_zoom() -> float:
	return maxf(size.x / ART_SIZE.x, size.y / ART_SIZE.y)


func to_screen(point: Vector2) -> Vector2:
	return point * _zoom + _offset


# ── 조작 ─────────────────────────────────────────────────────

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			_zoom_at(event.position, WHEEL_STEP if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / WHEEL_STEP)
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_drag_from = event.position
				_dragging = false
			else:
				if not _dragging and _drag_from.is_finite():
					select(site_at(event.position))
				_drag_from = Vector2.INF
	elif event is InputEventMouseMotion:
		if _drag_from.is_finite() and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			_dragging = _dragging or event.position.distance_to(_drag_from) > 6 * k
			if _dragging:
				_offset += event.relative
				_clamp_view()
				queue_redraw()
		else:
			_drag_from = Vector2.INF
			_set_hover(site_at(event.position))
	accept_event()


func _zoom_at(at: Vector2, factor: float) -> void:
	var before := (at - _offset) / _zoom
	_zoom = clampf(_zoom * factor, _fit_zoom(), maxf(MAX_ZOOM, _fit_zoom()))
	_offset = at - before * _zoom
	_clamp_view()
	queue_redraw()


func _clamp_view() -> void:
	_offset = _offset.clamp(size - ART_SIZE * _zoom, Vector2.ZERO)


func _set_hover(id: String) -> void:
	if id == _hover:
		return
	_hover = id
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if id != "" else Control.CURSOR_ARROW
	queue_redraw()


## 화면 자리에서 가장 가까운 길목이나 보이는 게이트("" = 없음).
func site_at(at: Vector2) -> String:
	var best := ""
	var reach := INF
	for id in Data.SITES.keys() + Data.GATES.keys():
		if Data.GATES.has(id) and not gate_shown(id):
			continue
		var radius := maxf(16 * k, _radius(id) * _zoom)
		var away := at.distance_to(to_screen(_spot(id))) / radius
		if away <= 1.0 and away < reach:
			reach = away
			best = id
	return best


func select(id: String) -> void:
	selected = id
	_refresh()


func gate_shown(id: String) -> bool:
	return _roads.is_linked(Data.GATES[id][2])


func state_of(id: String) -> String:
	return "linked" if _roads.is_linked(id) else "open" if _roads.can_reach(id) else "unknown"


func road_state(road: Dictionary) -> String:
	if _roads.is_linked(road.a) and _roads.is_linked(road.b):
		return "linked"
	var joins: bool = _roads.is_linked(road.a) and _roads.can_reach(road.b) or _roads.is_linked(road.b) and _roads.can_reach(road.a)
	return "open" if joins else "unknown"


# ── 오른쪽 쪽지 ──────────────────────────────────────────────

func _refresh() -> void:
	if not is_visible_in_tree() or _roads == null:
		return
	var open := Data.SITES.keys().filter(_roads.can_reach).size()
	_count.text = "지금 이을 수 있는 길목 %d곳" % open if open > 0 \
		else "이웃 나라만 남았습니다" if Data.NEIGHBOR.any(_roads.is_locked) else "모든 길목이 이어졌습니다"
	var out: Dictionary = _roads.caravan
	_caravan_note.visible = not out.is_empty()
	if not out.is_empty():
		_caravan_note.text = "상단 귀환  %d일차 아침" % out.back
	_caravan_line = PackedVector2Array() if out.is_empty() else Data.path(out.from, out.to, _roads.is_linked)
	_card.reset_size()
	_live.clear()
	Kit.clear(_info)
	_panel.visible = selected != ""
	_info.custom_minimum_size.x = 292 * k
	if Data.GATES.has(selected):
		Kit.label(_info, Data.GATES[selected][0], "Title")
		Kit.label(_info, Data.GATES[selected][3], "", true)
	elif selected != "":
		_fill_site()
	_update()
	_place_panel()
	_place_panel.call_deferred()   # 자동 줄바꿈 글자의 높이가 정해진 뒤 다시 맞춘다
	queue_redraw()


func _place_panel() -> void:
	_panel.reset_size()
	_panel.position = Vector2(size.x - _panel.size.x - 12 * k, 12 * k)


func _update() -> void:
	if is_visible_in_tree():
		for action in _live:
			action.call()


func _fill_site() -> void:
	var state := state_of(selected)
	Kit.label(_info, Data.SITES[selected][0], "Title")
	var locked: bool = _roads.is_locked(selected)
	if locked:
		Kit.label(_info, "잠김", "Bad")
	elif selected != Data.HOME:
		Kit.label(_info, STATE_KO[state], {"linked": "Good", "open": "Accent", "unknown": "Small"}[state])
	var special := Data.is_special(selected)
	if special:
		Kit.label(_info, Data.SITES[selected][4], "", true)
	if state == "linked":
		if Data.SPECIALTY.has(selected):
			_fill_trade()
		elif not special:
			Kit.label(_info, "이웃한 길목을 이을 수 있습니다.", "", true)
		return
	if locked:
		Kit.label(_info, _roads.link_block(selected) + ".", "", true)
		return
	Kit.label(_info, SAME_LINE, "", true)
	_info.add_child(HSeparator.new())
	Kit.label(_info, "길 잇는 값", "Head")
	var cost := Data.cost(selected)
	for id in cost:
		var row := _row(id)
		Kit.label(row, Roads.RESOURCE_KO[id]).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var need := Kit.label(row, "")
		_live.append(func():
			var have: int = _roads._res().get_amount(id)
			need.text = "%d / 가진 것 %d" % [cost[id], have]
			need.theme_type_variation = "" if have >= cost[id] else "Bad")
	var target := selected
	_add_primary("LinkButton", "길 잇기", func(): return _roads.link_block(target), func(): _roads.link(target))


func _row(id: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	_info.add_child(row)
	Icons.add_icon(row, id, roundi(26 * k))
	return row


## 특산품이 있는 곳: 여기서 산 물건을 어디에 팔지 고르고 상단을 보낸다.
func _fill_trade() -> void:
	Kit.label(_info, "특산품  " + Data.SPECIALTY[selected])
	_info.add_child(HSeparator.new())
	Kit.label(_info, "상단", "Head")
	if not _roads.caravan.is_empty():
		var out: Dictionary = _roads.caravan
		Kit.label(_info, "%s에서 %s까지 가는 중입니다." % [_site_name(out.from), _site_name(out.to)], "", true)
		Kit.label(_info, "%d일차 아침에 %d골드를 가지고 돌아옵니다." % [out.back, out.payout], "Good", true)
		return
	var markets: Array = _roads.markets(selected)
	if markets.is_empty():
		Kit.label(_info, "길이 이어진 도시가 하나 더 있으면 상단을 보낼 수 있습니다.", "", true)
		return
	if not markets.any(func(m): return m.to == _sell_to):
		_sell_to = markets[0].to
	Kit.label(_info, "여기서 산 특산품을 팔 도시", "Small")
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.y = minf(markets.size(), 5.5) * 42 * k
	_info.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", roundi(3 * k))
	scroll.add_child(list)
	for m in markets:
		var b := _choice(list, "%s,  %d일,  이익 %d%%" % [_site_name(m.to), m.days, int(m.rate * 100)], m.to == _sell_to)
		b.name = "Sell_" + m.to
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size.y = 39 * k
		b.pressed.connect(func():
			_sell_to = m.to
			_refresh.call_deferred())
		if m.to == _sell_to:
			scroll.ensure_control_visible.call_deferred(b)
	Kit.label(_info, "맡길 골드", "Small")
	var row := HBoxContainer.new()
	_info.add_child(row)
	for amount in Data.STAKES:
		var b := _choice(row, str(amount), amount == _stake)
		b.name = "Stake_%d" % amount
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func():
			_stake = amount
			_refresh.call_deferred())
	var deal: Dictionary = _roads.quote(selected, _sell_to, _stake)
	Kit.label(_info, "%d일 뒤 아침에 %d골드를 가지고 돌아옵니다." % [deal.days, deal.payout], "Good", true)
	Kit.label(_info, "맡기는 돈 %d, 이익 %d" % [_stake, deal.payout - _stake], "Small")
	var from := selected
	_add_primary("SendButton", "상단 보내기", func(): return _roads.send_block(from, _sell_to, _stake), func(): _roads.send(from, _sell_to, _stake))


func _choice(parent: Node, text: String, on: bool) -> Button:
	var b := Button.new()
	b.text = text
	b.toggle_mode = true
	b.set_pressed_no_signal(on)
	b.focus_mode = Control.FOCUS_NONE
	parent.add_child(b)
	return b


## 할 수 있으면 text, 없으면 block()이 준 이유를 적는 큰 단추.
func _add_primary(id: String, text: String, block: Callable, action: Callable) -> void:
	var b := Button.new()
	b.name = id
	b.theme_type_variation = "Primary"
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(action)
	_info.add_child(b)
	_live.append(func():
		var why: String = block.call()
		b.disabled = why != ""
		b.text = text if why == "" else why)


func _site_name(id: String) -> String:
	return Data.SITES[id][0] if Data.SITES.has(id) else "먼 도시"


# ── 그리기 ───────────────────────────────────────────────────

func _spot(id: String) -> Vector2:
	return Data.GATES[id][1] if Data.GATES.has(id) else Data.SITES[id][1]


func _radius(id: String) -> float:
	return 28.0 if Data.GATES.has(id) else ICON_RADIUS[Data.SITES[id][2]]


## 길을 건물 그림 앞에서 멈추게 자르고, 점선은 그림 좌표로 미리 끊어 둔다.
func _build_lines() -> void:
	for road in Data.roads():
		var line := PackedVector2Array()
		for p in road.points:
			if p.distance_to(_spot(road.a)) > _radius(road.a) and p.distance_to(_spot(road.b)) > _radius(road.b):
				line.append(p)
		if line.size() < 2:   # 아주 짧은 길
			line = PackedVector2Array([_spot(road.a).lerp(_spot(road.b), 0.35), _spot(road.a).lerp(_spot(road.b), 0.65)])
		_trimmed.append(line)
		var on := 6.0 if road.sea else 12.0
		var cycle := on + (10.0 if road.sea else 8.0)
		var pieces := PackedVector2Array()
		var walked := 0.0
		for i in line.size() - 1:
			var length := line[i].distance_to(line[i + 1])
			var t := 0.0
			while t < length:
				var phase := fmod(walked + t, cycle)
				var step := minf(length - t, (on if phase < on else cycle) - phase) + 0.01
				if phase < on:
					pieces.append(line[i].move_toward(line[i + 1], t))
					pieces.append(line[i].move_toward(line[i + 1], t + step))
				t += step
			walked += length
		_dashes.append(pieces)


func _draw() -> void:
	if _roads == null or _art == null:
		return
	draw_set_transform(_offset, 0, Vector2.ONE * _zoom)
	draw_texture_rect(_art, Rect2(Vector2.ZERO, ART_SIZE), false)
	for pass_state in ["unknown", "open", "linked"]:
		for i in _trimmed.size():
			if road_state(Data.roads()[i]) == pass_state:
				_draw_road(self, _trimmed[i], _dashes[i], pass_state, _zoom)
	for id in Data.SITES:
		if ADDED.has(Data.SITES[id][2]):
			draw_texture_rect(ADDED[Data.SITES[id][2]], Rect2(_spot(id) - Vector2(36, 40), Vector2(72, 72)), false)
	for id in Data.GATES:
		if gate_shown(id):
			_draw_gate(_spot(id))
	draw_set_transform(Vector2.ZERO)
	for id in Data.SITES:
		var at := to_screen(_spot(id))
		if state_of(id) == "open":
			_draw_ring(at, maxf(_radius(id) * _zoom, 12 * k), OPEN, 3 * k)
		if id == selected or id == _hover:
			_draw_ring(at, maxf(_radius(id) * _zoom, 12 * k) + 5 * k, Color.WHITE, 2.5 * k)
	if Data.GATES.has(selected):
		_draw_ring(to_screen(_spot(selected)), maxf(28 * _zoom, 12 * k) + 5 * k, Color.WHITE, 2.5 * k)
	if state_of(selected) == "linked" and _roads.caravan.is_empty() and not _roads.quote(selected, _sell_to, _stake).is_empty():
		_draw_ring(to_screen(_spot(_sell_to)), maxf(_radius(_sell_to) * _zoom, 12 * k) + 5 * k, LINKED, 3 * k)
	_draw_labels()
	_draw_caravan()
	draw_rect(Rect2(Vector2.ZERO, size), Color("4a2f1c"), false, 3 * k)


static func _draw_road(canvas: Control, line: PackedVector2Array, dashes: PackedVector2Array, state: String, zoom: float) -> void:
	match state:
		"linked":
			canvas.draw_polyline(line, Color("5c3416"), maxf(10.0, 5.5 / zoom), true)
			canvas.draw_polyline(line, LINKED, maxf(6.0, 3.0 / zoom), true)
		"open":
			canvas.draw_multiline(dashes, Color(PAPER, 0.85), maxf(9.0, 5.0 / zoom))
			canvas.draw_multiline(dashes, OPEN, maxf(5.5, 3.0 / zoom))
		_:
			canvas.draw_multiline(dashes, UNKNOWN, maxf(3.4, 1.6 / zoom))


func _draw_sample(sample: Control, state: String) -> void:
	var y := sample.size.y / 2
	var pieces := PackedVector2Array()
	for x in range(0, 46, 14):
		pieces.append_array([Vector2(x * k, y), Vector2((x + 8.5) * k, y)])
	_draw_road(sample, PackedVector2Array([Vector2(0, y), Vector2(44 * k, y)]), pieces, state, 1.0 / k)


func _draw_ring(at: Vector2, radius: float, color: Color, width: float) -> void:
	draw_arc(at, radius, 0, TAU, 40, Color(INK, 0.55), width + 2 * k, true)
	draw_arc(at, radius, 0, TAU, 40, color, width, true)


func _draw_gate(at: Vector2) -> void:
	var crack := PackedVector2Array()
	for p in [Vector2(0, -40), Vector2(9, -22), Vector2(6, -10), Vector2(14, 2), Vector2(5, 14), Vector2(-4, 14), Vector2(-13, 0), Vector2(-7, -12), Vector2(-10, -24)]:
		crack.append(at + p)
	draw_set_transform(_offset + (at + Vector2(0, 12)) * _zoom, 0, Vector2(1, 0.3) * _zoom)
	draw_circle(Vector2.ZERO, 26, Color("463642"))
	draw_set_transform(_offset, 0, Vector2.ONE * _zoom)
	draw_colored_polygon(crack, Color("4a2e68"))
	var core := PackedVector2Array()
	for p in crack:
		core.append(at + Vector2((p.x - at.x) * 0.5, (p.y - at.y) * 0.6 - 4))
	draw_colored_polygon(core, Color("c4a0ec"))
	crack.append(crack[0])
	draw_polyline(crack, INK, 2.0, true)


## 나가 있는 상단은 떠난 날부터 센 날수만큼 길 위에 세운다.
func _draw_caravan() -> void:
	if _caravan_line.is_empty():
		return
	var out: Dictionary = _roads.caravan
	var part := clampf((_roads._today() - int(out.sent) + 0.5) / maxf(1, int(out.back) - int(out.sent)), 0.0, 1.0)
	var at := to_screen(_caravan_line[int(part * (_caravan_line.size() - 1))]) - Vector2(0, 16 * k)
	draw_circle(at, 15 * k, Color("5c3416"))
	draw_circle(at, 12.5 * k, PAPER)
	draw_texture_rect(Icons.texture_for("gold"), Rect2(at - Vector2.ONE * 9 * k, Vector2.ONE * 18 * k), false)


## 이름은 화면 크기로 그린다. 중요한 곳부터 놓고, 이미 놓은 이름과 겹치면 뺀다(확대하면 나온다).
func _draw_labels() -> void:
	var font := Style.head()
	var order := Data.SITES.keys() + Data.GATES.keys().filter(gate_shown)
	var ranks := {}
	for i in order.size():
		var id: String = order[i]
		var rank := 6   # 4부터는 지역 이름도 피한다
		if id in [selected, _hover]:
			rank = 0
		elif Data.GATES.has(id):
			rank = 5
		elif Data.SITES[id][2] in ["home", "capital"]:
			rank = 1
		elif _roads.can_reach(id):
			rank = 2
		elif Data.is_special(id):
			rank = 3
		elif _roads.is_linked(id):
			rank = 4
		ranks[id] = rank * 100 + i
	order.sort_custom(func(a, b): return ranks[a] < ranks[b])
	var taken: Array[Rect2] = []
	var names := Data.REGION_NAMES.map(func(n): return Rect2(to_screen(Vector2(n[0] - n[2] / 2.0, n[1] - n[3] / 2.0)), Vector2(n[2], n[3]) * _zoom))
	for id in order:
		var gate: bool = Data.GATES.has(id)
		var kind: String = "gate" if gate else Data.SITES[id][2]
		var special: bool = not gate and Data.is_special(id)
		var points: float = LABEL_SIZE.get(kind, 21.0)
		var font_size := roundi(clampf(points * _zoom, (13.0 + (points - 21.0) * 0.25) * k, points * 0.95 * k))
		var text: String = Data.GATES[id][0] if gate else Data.SITES[id][0]
		var pad := Vector2(6, 2) * k if special else Vector2.ONE * k
		var box := Vector2(font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x, font.get_height(font_size) * 0.86) + pad * 2
		var gap := maxf(_radius(id) * _zoom, 12 * k) + (7 * k if id in [selected, _hover] or (not gate and _roads.can_reach(id)) else 0.0)
		var at := to_screen(_spot(id))
		var side: String = "l" if gate else Data.SITES[id][3]
		var place := at + Vector2(-box.x / 2, gap)
		if side == "t":
			place = at + Vector2(-box.x / 2, -gap - box.y)
		elif side == "l":
			place = at + Vector2(-gap - box.x, -box.y / 2)
		elif side == "r":
			place = at + Vector2(gap, -box.y / 2)
		var area := Rect2(place.round(), box)
		if ranks[id] >= 400 and names.any(func(other): return other.intersects(area)):
			continue
		if ranks[id] >= 100 and taken.any(func(other): return other.intersects(area)):
			continue
		taken.append(area)
		var ink := INK
		if kind == "home":
			ink = Color("223e78")
		elif kind == "capital":
			ink = Color("7a2e1c")
		elif gate:
			ink = Color("4a2e68")
		elif _roads.can_reach(id):
			ink = Color("a02c0c")
		var base := area.position + pad + Vector2(0, font.get_ascent(font_size) * 0.93)
		if special:
			draw_rect(area, Color(PAPER, 0.93))
			draw_rect(area, Color(ink, 0.8), false, maxf(1.0, 1.3 * k))
		else:
			draw_string_outline(font, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, roundi(5 * k), Color(PAPER, 0.9))
		draw_string(font, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, ink)
