extends Control

## 대륙 지도(2026-12-24): 지도 창(WorldMapOverlay)의 '대륙' 화면. 펼친 두 쪽을 지도 한 장이 덮는다.
## 바탕 그림에는 땅과 건물만 있고, 길·이름·게이트는 WorldRoads 상태에 따라 여기서 그린다.

const Square := preload("res://scripts/trade_square_view.gd")
const Data := preload("res://scripts/world_roads_data.gd")
const HerbalPreview := preload("res://scripts/herbal_model_preview.gd")
const Herbs := preload("res://scripts/regional_herbs_data.gd")
const Roads := preload("res://scripts/world_roads.gd")
const Kit := preload("res://scripts/window_kit.gd")
const Style := preload("res://scripts/board_style.gd")
const Icons := preload("res://scripts/item_icons.gd")
const Events := preload("res://scripts/road_events.gd")
const GOLD_ICON := preload("res://ui/icons/items/gold.png")
const PARTY_ICON := preload("res://ui/icons/dock_mercenary.png")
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
## 일행이 갈 길(고른 곳까지의 길과 이미 떠난 일행의 남은 길)
const WAY := Color("96c4ff")
const WAY_EDGE := Color("24345c")
const LAND_KO := {"plain": "들길", "snow": "눈길", "sea": "바닷길", "forest": "숲길", "mountain": "산길", "marsh": "늪길", "desert": "사막길"}
const STATE_KO := {"linked": "이어짐", "open": "이을 수 있음", "unknown": "아직 모름"}
const ICON_RADIUS := {"capital": 56.0, "home": 34.0, "city": 32.0, "port": 26.0, "fort": 26.0, "tower": 20.0, "village": 22.0, "north": 22.0, "ruin": 25.0, "hamlet": 22.0, "town": 26.0}
const LABEL_SIZE := {"capital": 40.0, "home": 32.0, "city": 26.0}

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
var _square: Square
var _panel: PanelContainer
var _info: VBoxContainer
var _info_scroll: ScrollContainer
# 파견·교역 쪽지에서 내용이 긴 목록만 스크롤한다.
var _choices: ScrollContainer
var _max_list_height := 0.0
var _selected_market: Button
var _zoom_box: VBoxContainer
var _caravan_line := PackedVector2Array()
var _party_list: VBoxContainer
var _escorts: Array = []      # 보내기 쪽지에서 고른 호위
var _escort_scroll := 0
var _gather := false
var _shade_segment := ""
var _herb_use_index := 0
var _plan := {}               # 고른 곳까지 일행을 보낸다면
var _ways := {}               # 파랗게 그릴 길의 번호
var _pins: Array = []         # 지도 위 일행 표시 {id, at 그림 좌표, ask}
var _live: Array[Callable] = []   # 자원이 바뀔 때 다시 적을 글자와 단추


func _ready() -> void:
	name = "ContinentMap"
	clip_contents = true
	focus_mode = Control.FOCUS_NONE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mouse_exited.connect(func(): _set_hover(""))
	visibility_changed.connect(_on_visibility_changed)
	get_node("/root/VillageResources").changed.connect(func(_id, _amount): _update())
	get_node("/root/GameTime").phase_changed.connect(func(_phase, _day): _refresh.call_deferred())
	_card = Kit.board(self)
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var column := VBoxContainer.new()
	_card.add_child(column)
	column.add_theme_constant_override("separation", 1)
	for state in STATE_KO:
		var row := HBoxContainer.new()
		column.add_child(row)
		var sample := Control.new()
		sample.name = "Sample_" + state
		sample.size_flags_vertical = Control.SIZE_EXPAND_FILL
		sample.draw.connect(_draw_sample.bind(sample, state))
		row.add_child(sample)
		Kit.label(row, STATE_KO[state], "Small")
	_card.tooltip_text = "휠로 확대하거나 축소합니다. 지도를 끌어 이동합니다."
	_count = Kit.label(column, "", "Accent")
	_caravan_note = Kit.label(column, "", "Good")
	_party_list = VBoxContainer.new()
	_party_list.name = "PartyList"
	_party_list.add_theme_constant_override("separation", 1)
	column.add_child(_party_list)
	_panel = Kit.board(self)
	_panel.name = "SitePanel"
	_info_scroll = ScrollContainer.new()
	_info_scroll.name = "SiteScroll"
	_info_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_info_scroll.follow_focus = true
	_panel.add_child(_info_scroll)
	_info = VBoxContainer.new()
	_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_info.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_info_scroll.add_child(_info)
	_panel.minimum_size_changed.connect(_place_panel, CONNECT_DEFERRED)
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
	_info.add_theme_constant_override("separation", maxi(4, roundi(6 * k)))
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


## 화면 자리에 있는 일행("party:번호"), 길목이나 보이는 게이트("" = 없음).
func site_at(at: Vector2) -> String:
	for pin in _pins:
		if at.distance_to(_pin_at(pin)) <= 20 * k:
			return "party:%d" % pin.id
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
	if id != selected:
		_escorts.clear()
		_escort_scroll = 0
		_gather = false
		_shade_segment = ""
		_herb_use_index = 0
		_info_scroll.scroll_vertical = 0
	selected = id
	if _can_visit() and not Herbs.SITES.has(selected):
		_visit()
	else:
		_refresh()


func _can_visit() -> bool:
	# 복원한 지도에 도시만 남았더라도 마을에서 이어지는 길이 있어야 한다.
	return Square.Stage.SQUARES.has(selected) and _roads != null and _roads.is_linked(selected) \
		and Data.distances(Data.HOME, _roads.is_linked).has(selected)


func _visit() -> void:
	if not is_visible_in_tree() or not _can_visit():
		return
	if _square == null:
		_square = Square.new()
		# _continent는 책의 종이 영역에서 잘린다. 광장만 지도 창 전체에 펼친다.
		get_parent().add_child(_square)
		_square.view_changed.connect(_refresh)
	_square.visit(selected)
	_refresh()


func _on_visibility_changed() -> void:
	if not is_visible_in_tree() and _square != null and _square.visible:
		_live.clear()
		_square.leave()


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
	_count.text = "이을 수 있는 길목 %d곳" % open if open > 0 \
		else "이웃 나라만 남았습니다" if Data.NEIGHBOR.any(_roads.is_locked) else "모든 길목이 이어졌습니다"
	var out: Dictionary = _roads.caravan
	_caravan_note.visible = not out.is_empty()
	if not out.is_empty():
		_caravan_note.text = "상단 귀환  %d일차 아침" % out.back
	_caravan_line = PackedVector2Array() if out.is_empty() else Data.path(out.from, out.to, _roads.is_linked)
	_fill_party_list()
	_card.reset_size()
	_live.clear()
	_choices = null
	_selected_market = null
	Kit.clear(_info)
	if _square != null and _square.visible:
		if selected != _square.site or not _can_visit():
			_square.leave()
		else:
			_panel.hide()
			Kit.clear(_square.rows)
			if _square.counter.visible:
				_fill_trade(_square.rows)
			_update()
			queue_redraw()
			return
	var chosen := _party_of(selected)
	if chosen.is_empty() and selected.begins_with("party:"):   # 보고 있던 일행이 돌아왔다
		selected = ""
	var herb_trip: bool = selected != Data.HOME and Herbs.SITES.has(selected) and (_gather or _roads.is_linked(selected))
	_plan = _roads.plan(selected, herb_trip, _shade_segment) if chosen.is_empty() else {}
	_trace_ways()
	_panel.visible = selected != ""
	_info.custom_minimum_size.x = 292 * k
	if not chosen.is_empty():
		_fill_party(chosen)
	elif Data.GATES.has(selected):
		_heading(Data.GATES[selected][0])
		Kit.label(_info, Data.GATES[selected][3], "", true)
	elif selected != "":
		_fill_site()
	_update()
	_place_panel()
	_place_panel.call_deferred()   # 자동 줄바꿈 글자의 높이가 정해진 뒤 다시 맞춘다
	queue_redraw()


func _place_panel() -> void:
	if not is_inside_tree() or not _panel.visible:
		return
	var pad := ceilf(12 * k)
	var available := (size - Vector2.ONE * pad * 2).floor()
	var margins := _panel.get_theme_stylebox("panel").get_minimum_size()
	var need := _info.get_combined_minimum_size() + margins
	if is_instance_valid(_choices):
		var list := _choices.get_child(0) as Control
		var rows := minf(_max_list_height, ceilf(list.get_combined_minimum_size().y) + 2)
		var other_height := need.y - _choices.custom_minimum_size.y
		_choices.custom_minimum_size.y = minf(rows, maxf(52 * k, available.y - other_height))
		need.y = other_height + _choices.custom_minimum_size.y
	if need.y > available.y:
		need.x += _info_scroll.get_v_scroll_bar().get_combined_minimum_size().x
	_panel.size = need.ceil().min(available)
	_panel.position = Vector2(floorf(size.x - _panel.size.x - pad), pad)
	queue_redraw()


func _choice_list(id: String, height: float) -> VBoxContainer:
	_choices = ScrollContainer.new()
	_choices.name = id
	_choices.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_choices.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_info.add_child(_choices)
	_max_list_height = height * k
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", roundi(3 * k))
	_choices.add_child(list)
	_choices.resized.connect(_show_choice, CONNECT_DEFERRED)
	list.resized.connect(_show_choice, CONNECT_DEFERRED)
	return list


func _show_choice() -> void:
	if not is_instance_valid(_choices) or not _choices.is_inside_tree():
		return
	if is_instance_valid(_selected_market):
		# 가운데에 맞춰 선택한 행의 위·아래가 소수점 배율에서도 잘리지 않게 한다.
		_choices.scroll_vertical = roundi(_selected_market.get_rect().get_center().y - _choices.size.y * 0.5)
	elif _choices.name == "Escorts":
		_choices.scroll_vertical = _escort_scroll


func _heading(title: String, detail := "") -> void:
	var head := HBoxContainer.new()
	_info.add_child(head)
	var place := Kit.label(head, title, "Head")
	place.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	place.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	place.mouse_filter = Control.MOUSE_FILTER_PASS
	place.tooltip_text = title + ("\n" + detail if detail != "" else "")
	var close := Kit.close_button(head, "", select.bind(""))
	close.name = "CloseSite"
	close.tooltip_text = "선택한 곳 닫기"
	close.custom_minimum_size.x = 36 * k


func _update() -> void:
	if is_visible_in_tree():
		if _square != null and _square.visible and _square.counter.visible:
			_square.update_gold()
		for action in _live:
			action.call()


func _fill_site() -> void:
	var state := state_of(selected)
	var special := Data.is_special(selected)
	var detail: String = Data.SITES[selected][4] if special else ""
	_heading(_site_name(selected), detail)
	var locked: bool = _roads.is_locked(selected)
	if Herbs.SITES.has(selected):
		_show_herbs(state, locked)
	if special and not (state == "linked" and Data.SPECIALTY.has(selected)) and (_plan.is_empty() or locked):
		Kit.label(_info, detail, "", true)
	if state == "linked":
		if Square.Stage.SQUARES.has(selected):
			Kit.label(_info, "특산품  " + Data.SPECIALTY[selected])
			if _can_visit():
				_add_primary("VisitSquare", "광장 들어가기", func(): return "", _visit)
			else:
				Kit.label(_info, "마을과 이어진 길이 없습니다.", "Bad", true)
		elif Data.SPECIALTY.has(selected):
			_fill_trade(_info)
		elif not special and not _plan.has("harvest"):
			Kit.label(_info, "연결 완료  ·  이웃한 길목으로 갈 수 있습니다.", "Good", true)
		if _plan.has("harvest"):
			_fill_send()
		return
	if locked:
		Kit.label(_info, _roads.party_block(selected) + ".", "", true)
		return
	_fill_send()


func _show_herbs(state: String, locked: bool) -> void:
	var status: Dictionary = _roads.harvest_status(selected)
	var stock: Dictionary = status.stock
	var stock_label := Kit.label(_info, "", "Small", true)
	stock_label.name = "HerbStock"
	stock_label.tooltip_text = Herbs.SITES[selected].location + "\n" + Herbs.describe(stock)
	if selected == Data.HOME:
		var update_stock := func():
			for work in get_tree().get_nodes_in_group("work_sites_3d"):
				if work.get_meta("work_site", "") == "wild_herb" and work.has_method("remaining"):
					stock_label.text = "마을 채집터 · 기본 약초 %d/%d · 다음 낮 재생" % [work.remaining(), stock.herb]
					return
			stock_label.text = "마을 채집터 · 기본 약초 하루 최대 %d" % stock.herb
		_live.append(update_stock)
		return
	var plant_ids: Array = stock.keys()
	var plant_menu := OptionButton.new()
	plant_menu.name = "HerbUses"
	plant_menu.tooltip_text = "약초의 남은 수량과 제조 용도를 확인합니다."
	plant_menu.expand_icon = true
	plant_menu.add_theme_constant_override("icon_max_width", roundi(22 * k))
	_info.add_child(plant_menu)
	var ready: bool = status.days == 0 and status.party == 0
	for id in plant_ids:
		plant_menu.add_item("%s  %d/%d" % [Herbs.NAMES[id], stock[id] if ready else 0, stock[id]])
		var icon := Icons.texture_for(id)
		plant_menu.set_item_icon(plant_menu.item_count - 1, icon if icon != null else Icons.texture_for("herb"))
		plant_menu.get_popup().set_item_icon_max_width(plant_menu.item_count - 1, roundi(20 * k))
	var details := HBoxContainer.new()
	details.name = "HerbDetails"
	_info.add_child(details)
	var usage := Kit.label(details, "", "Small", true)
	usage.name = "HerbPotionUses"
	usage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var preview := HerbalPreview.new()
	details.add_child(preview)
	preview.custom_minimum_size = Vector2(72, 48) * k
	var show_usage := func(i: int):
		_herb_use_index = i
		usage.text = "제조 · " + ", ".join(Herbs.USES[plant_ids[i]])
		preview.set_item(plant_ids[i])
	_herb_use_index = mini(_herb_use_index, plant_ids.size() - 1)
	plant_menu.select(_herb_use_index)
	show_usage.call(_herb_use_index)
	plant_menu.item_selected.connect(show_usage)
	var harvest_note := "채집 가능" if ready else ("채집 예약됨" if status.party != 0 else "%d일차 재생" % status.ready)
	stock_label.text = "%s · 재생 %d일 · 운송 %d골드" % [harvest_note, status.regrow, status.fee]
	if state == "linked" or locked:
		return
	var mode := CheckButton.new()
	mode.name = "HarvestMode"
	mode.text = "길을 이으며 약초 채집"
	mode.set_pressed_no_signal(_gather)
	_info.add_child(mode)
	mode.toggled.connect(func(value: bool):
		_gather = value
		_refresh.call_deferred())


# ── 길 잇는 일행 ─────────────────────────────────────────────

## 고른 것이 일행이거나 일행이 잇고 있는 길목이면 그 일행. 아니면 {}.
func _party_of(id: String) -> Dictionary:
	if id.begins_with("party:"):
		return _roads.party(int(id.trim_prefix("party:")))
	var linking: Dictionary = _roads.party_on(id)
	return _roads.harvest_party_on(id) if linking.is_empty() else linking


func _fill_party_list() -> void:
	Kit.clear(_party_list)
	Kit.label(_party_list, "길 일행 %d / %d" % [_roads.parties.size(), Data.PARTY_MAX], "Good")
	for p in _roads.parties:
		var b := Button.new()
		b.name = "Party_%d" % p.id
		var place := _site_name(p.to) + (" 채집" if p.has("harvest") else "")
		b.text = "%s  대답하기" % place if p.ask != "" else "%s  %d일차 귀환" % [place, _roads.back_day(p)]
		if p.get("waiting_for_storage", false):
			b.text = place + "  입고 대기"
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(select.bind("party:%d" % p.id))
		_party_list.add_child(b)


## 값이 오른쪽 끝에 붙는 한 줄.
func _pair(title: String, value: String, title_look := "", value_look := "") -> void:
	var row := HBoxContainer.new()
	_info.add_child(row)
	Kit.label(row, title, title_look).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	Kit.label(row, value, value_look).size_flags_vertical = Control.SIZE_SHRINK_END


## 떠나기 전 쪽지: 이어질 길목, 돌아올 날, 짐, 도적 위험, 호위.
func _fill_send() -> void:
	if _plan.is_empty():
		Kit.label(_info, _roads.party_block(selected) + ".", "", true)
		return
	_pair("새 길목  %d곳" % _plan.new.size(), "%d일차 아침 귀환" % (_roads._today() + _plan.nights), "", "Good")
	var load_row := HBoxContainer.new()
	load_row.name = "Load"
	_info.add_child(load_row)
	for id in _plan.cost:
		Icons.add_icon(load_row, "shadeleaf_draught" if id == Roads.SHADELEAF_STOCK else id, roundi(26 * k))
		var need := Kit.label(load_row, str(_plan.cost[id]), "Num")
		need.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_live.append(func(): need.add_theme_color_override("font_color", Kit.PAGE.TEXT if _roads._res().get_amount(id) >= _plan.get("cost", {}).get(id, 0) else Kit.PAGE.BAD))
	if _plan.risk > 0.0:
		_pair("도적 %d명" % _plan.foes, "조우 확률 %d%%" % maxi(1, roundi(_plan.risk * 100)), "", "Bad")
	else:
		Kit.label(_info, "이 일행은 도적과 마주치지 않습니다.", "Good")
	if not _plan.risk_segments.is_empty():
		_fill_shade_choice()
	_escorts = _escorts.filter(func(id): return _roads.escort_block(id, _escorts.slice(0, _escorts.find(id))) == "")
	_pair("호위", "%d / %d명" % [_escorts.size(), Data.ESCORT_MAX], "", "Small")
	_fill_escorts()
	if _escorts.is_empty():
		if _plan.risk > 0.0:
			Kit.label(_info, "호위 없이 만나면 하루 지연 · %d골드 추가" % int(_plan.cost.gold * Data.LOSE_GOLD), "Bad", true)
	else:
		if _plan.risk > 0.0:
			var end: Dictionary = _roads.forecast(_escorts, _plan.foes)
			if end.sure and end.hp >= 0.35:
				Kit.label(_info, "승리 예상  ·  남는 체력 약 %d%%" % roundi(end.hp * 100), "Good", true)
			else:
				Kit.label(_info, "패배 예상" if end.never else "승부가 불확실합니다.", "Bad")
		var share := roundi(_roads.night_share(_escorts) * 100)
		Kit.label(_info, "밤 전투력 약 −%d%%" % share if share > 0 else "밤 전투력 변화 없음", "Bad" if share > 0 else "Good")
	var to := selected
	var gathering := _plan.has("harvest")
	var action := "길 연결과 채집 일행 보내기" if gathering and not _plan.new.is_empty() else ("채집 일행 보내기" if gathering else "일행 보내기")
	_add_primary("HarvestButton" if gathering else "LinkButton", action,
		func(): return _roads.party_block(to, _escorts, gathering, _shade_segment),
		func(): _roads.send_party(to, _escorts, gathering, _shade_segment))
	Kit.label(_info, "해가 지기 전까지 취소 가능", "Small")


func _fill_shade_choice() -> void:
	var res := get_node("/root/VillageResources")
	if res.get_amount(Roads.SHADELEAF_STOCK) == 0 and _shade_segment.is_empty():
		return
	var choice := OptionButton.new()
	choice.name = "ShadeleafSegment"
	choice.tooltip_text = "고른 길 한 구간의 매복 위험을 25% 줄입니다."
	choice.add_item("그늘잎 물약 사용 안 함")
	choice.set_item_metadata(0, "")
	_info.add_child(choice)
	for index in range(1, _plan.route.size()):
		var leg: String = _plan.route[index]
		var estimate: Dictionary = _roads.plan(selected, _plan.has("harvest"), leg)
		if not estimate.has("shade_segment"):
			continue
		choice.add_item("그늘잎 · " + _site_name(_plan.route[index - 1]) + " → " + _site_name(leg))
		choice.set_item_metadata(choice.item_count - 1, leg)
		if leg == _shade_segment:
			choice.select(choice.item_count - 1)
	if choice.item_count < 2:
		choice.hide()
	choice.item_selected.connect(func(i: int):
		_shade_segment = choice.get_item_metadata(i)
		_refresh.call_deferred())


func _fill_escorts() -> void:
	var mercs: Array = get_node("/root/MercenaryRoster").get_alive()
	if mercs.is_empty():
		Kit.label(_info, "함께 갈 용병이 없습니다.", "Small")
		return
	var why := {}
	for m in mercs:
		why[m.id] = "" if m.id in _escorts else _roads.escort_block(m.id, _escorts)
	mercs.sort_custom(func(a, b): return (why[a.id] == "") and (why[b.id] != ""))
	var list := _choice_list("Escorts", 186)
	var scroll := _choices
	for m in mercs:
		var b := _choice(list, "", m.id in _escorts)
		b.name = "Escort_" + m.id
		b.custom_minimum_size.y = 40 * k
		b.disabled = why[m.id] != ""
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, roundi(4 * k))
		b.add_child(row)
		var face := Kit.picture(row, Style.portrait(Kit.look_of(get_tree(), m.id)), Vector2(34, 32) * k)
		face.modulate.a = 0.5 if b.disabled else 1.0
		var label := Kit.label(row, m.display_name, "Small" if b.disabled else "")
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		var hurt := roundi(MercCare3D.hp_ratio(m) * 100)
		var detail: String = why[m.id] if b.disabled else "%s%s" % [m.get_class_name_ko(), "  %d%%" % hurt if hurt < 100 else ""]
		var role := Kit.label(row, detail, "Small")
		if b.disabled:
			role.custom_minimum_size.x = 155 * k
			role.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			role.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		b.tooltip_text = m.display_name + "  ·  " + detail
		b.pressed.connect(func():
			if m.id in _escorts:
				_escorts.erase(m.id)
			else:
				_escorts.append(m.id)
			_escort_scroll = scroll.scroll_vertical
			_refresh.call_deferred())


## 떠난 일행의 쪽지. 이벤트가 있으면 여기서 고른다.
func _fill_party(p: Dictionary) -> void:
	_heading("%s %s일행" % [_site_name(p.to), "채집 " if p.has("harvest") else ""])
	var names: Array = _roads.escorts_of(p).map(func(m): return m.display_name)
	Kit.label(_info, "호위 없음" if names.is_empty() else "호위  " + ", ".join(names), "Small", true)
	var return_label := "창고 입고 대기" if p.get("waiting_for_storage", false) else "%d일차 아침 귀환" % _roads.back_day(p)
	_pair("남은 길목  %d곳" % p.new.size(), return_label, "", "Good")
	if p.has("harvest"):
		Kit.label(_info, "귀환 채집분  " + Herbs.describe(p.harvest), "Small", true)
	if p.has("shade_segment"):
		Kit.label(_info, "그늘잎 적용 구간 · " + _site_name(p.shade_segment) + " 방향", "Small", true)
	if p.news != "":
		Kit.label(_info, p.news + ".", "Accent", true)
	if not p.bag.is_empty():
		Kit.label(_info, "돌아올 때 받을 것  " + Events.goods(p.bag), "Small", true)
	if _roads.can_cancel(p):
		_info.add_child(HSeparator.new())
		Kit.label(_info, "해 지기 전에 취소하면 짐을 모두 돌려받습니다.", "Small", true)
		_add_primary("CancelButton", "취소하고 돌려받기", func(): return "", func(): _roads.cancel_party(p.id))
	if p.ask == "":
		return
	var event: Dictionary = Events.LIST[p.ask]
	_info.add_child(HSeparator.new())
	Kit.label(_info, event.name, "Head")
	Kit.label(_info, event.text, "", true)
	var answers := _choice_list("RoadChoices", 370)
	for i in event.choices.size():
		var choice: Dictionary = event.choices[i]
		var b := _answer(answers, p, i, choice.text, "")
		_live.append(func():
			var why: String = _roads.choice_block(p, choice)
			b.disabled = why != ""
			b.text = "%s\n%s" % [choice.text, Events.result_line(choice)] + ("" if why == "" else "\n" + why))
	var skip := _answer(_info, p, -1, "그냥 지나간다", "")
	skip.alignment = HORIZONTAL_ALIGNMENT_CENTER
	skip.tooltip_text = "얻거나 잃는 것 없이 지나갑니다."
	Kit.label(_info, "해 질 때까지 고르지 않으면 지나갑니다.", "Small", true)


func _answer(parent: Control, p: Dictionary, index: int, text: String, result: String) -> Button:
	var b := Button.new()
	b.name = "Answer_%d" % (index + 1)
	b.text = text if result.is_empty() else "%s\n%s" % [text, result]
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(func(): _roads.choose(p.id, index))
	parent.add_child(b)
	return b


## 파랗게 그릴 길과 일행 표시 자리를 다시 셈한다.
func _trace_ways() -> void:
	_ways.clear()
	_pins.clear()
	for route in _roads.parties.map(func(p): return p.route) + ([_plan.route] if not _plan.is_empty() else []):
		for i in route.size() - 1:
			if not (_roads.is_linked(route[i]) and _roads.is_linked(route[i + 1])):
				_ways[Data.roads().find(Data.road_between(route[i], route[i + 1]))] = true
	for p in _roads.parties:
		var at: Dictionary = _roads.where_is(p, _roads._today())
		var line: PackedVector2Array = Data.leg_points(at)
		_pins.append({"id": p.id, "at": line[roundi(at.part * (line.size() - 1))], "ask": p.ask != ""})


## 표시가 서로 겹치면 옆으로 비켜 세운다.
func _pin_at(pin: Dictionary) -> Vector2:
	var at := to_screen(pin.at) - Vector2(0, 24 * k)
	for other in _pins:
		if other.id == pin.id:
			break
		if other.at.distance_to(pin.at) * _zoom < 36 * k:
			at.x += 38 * k
	return at


func _draw_parties() -> void:
	for pin in _pins:
		var at := _pin_at(pin)
		draw_colored_polygon([at + Vector2(-8, 15) * k, at + Vector2(8, 15) * k, at + Vector2(0, 27) * k], WAY_EDGE)
		draw_circle(at, 18 * k, WAY_EDGE)
		draw_circle(at, 15 * k, PAPER)
		draw_texture_rect(PARTY_ICON, Rect2(at - Vector2.ONE * 11 * k, Vector2.ONE * 22 * k), false)
		if pin.ask:
			var dot := at + Vector2(15, -14) * k
			draw_circle(dot, 11 * k, PAPER)
			draw_circle(dot, 9 * k, Color("a3301f"))
			var font := Style.head()
			var points := roundi(15 * k)
			draw_string(font, dot + Vector2(-font.get_string_size("!", HORIZONTAL_ALIGNMENT_LEFT, -1, points).x / 2, points * 0.36), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, points, PAPER)


## 길 옆의 작은 표: 언제 이어지는지, 어디가 험한지. 다른 글자와 겹치지 않는 첫 자리에 놓는다.
func _draw_tag(point: Vector2, text: String, color: Color, taken: Array[Rect2]) -> void:
	var font: Font = Style.BODY
	var points := maxi(11, roundi(14 * k))
	var box := Vector2(font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x + 14 * k, points + 12 * k)
	for step in [44, 70, 96, 122]:
		for way in [Vector2.DOWN, Vector2.UP]:
			var area := Rect2((to_screen(point) + way * step * k - box / 2).round(), box)
			if Rect2(Vector2.ZERO, size).encloses(area) and not taken.any(func(other): return other.intersects(area)):
				taken.append(area)
				draw_style_box(Style.flat(color, 0), area)
				draw_string(font, area.position + Vector2(7 * k, 6 * k + points * 0.86), text, HORIZONTAL_ALIGNMENT_LEFT, -1, points, Color("fff3dc"))
				return


func _draw_tags(taken: Array[Rect2]) -> void:
	for box in [_card, _panel, _zoom_box]:
		if box.visible:
			taken.append(box.get_rect())
	for pin in _pins:
		taken.append(Rect2(_pin_at(pin) - Vector2(26, 25) * k, Vector2(52, 52) * k))
	for p in _roads.parties:
		if p.to in p.new:
			_draw_tag(_spot(p.to), "%d일차 도착" % _roads.arrive_day(p, p.to), WAY_EDGE, taken)
	if _plan.is_empty():
		return
	_draw_tag(_spot(selected), "%d일차 도착" % (_roads._today() + ceili(_plan.clock[-1])), WAY_EDGE, taken)
	if _plan.risk < 0.05:
		return
	var worst: String = _plan.lands.keys().reduce(func(a, b): return a if _plan.lands[a] >= _plan.lands[b] else b)
	var most := 0.0
	var spot := Vector2.ZERO
	for i in _plan.route.size() - 1:
		var road := Data.road_between(_plan.route[i], _plan.route[i + 1])
		if Data.land(road) == worst and road.length > most:
			most = road.length
			spot = road.points[road.points.size() / 2]
	_draw_tag(spot, "%s %s 주의" % [LAND_KO[worst], "해적" if worst == "sea" else "도적"], Color("8f2f28"), taken)


## 특산품이 있는 곳: 여기서 산 물건을 어디에 팔지 고르고 상단을 보낸다.
func _fill_trade(info: VBoxContainer) -> void:
	# 낮은 화면에서는 광장 간판에도 있는 특산품 이름을 생략해 발송 단추까지 한 번에 보인다.
	var compact: bool = info != _info and _square.size.y < 860.0 * k and _roads.caravan.is_empty()
	if info == _info:
		_pair("특산품", Data.SPECIALTY[selected], "Small", "Accent")
	elif not compact:
		Kit.label(info, "특산품  " + Data.SPECIALTY[selected])
		info.add_child(HSeparator.new())
		Kit.label(info, "상단", "Head")
	if not _roads.caravan.is_empty():
		var out: Dictionary = _roads.caravan
		Kit.label(info, "%s → %s" % [_site_name(out.from), _site_name(out.to)], "Head", true)
		Kit.label(info, "%d일차 아침 귀환  ·  %d골드 예정" % [out.back, out.payout], "Good", true)
		if out.has("risk") or out.has("robbed"):
			Kit.label(info, "도적 피해 시  %d골드 회수" % int(out.stake * Data.CARAVAN_KEEP), "Small", true)
		return
	var markets: Array = _roads.markets(selected)
	if markets.is_empty():
		Kit.label(info, "길이 이어진 도시가 하나 더 있으면 상단을 보낼 수 있습니다.", "", true)
		return
	if not markets.any(func(m): return m.to == _sell_to):
		_sell_to = markets[0].to
	var list: VBoxContainer
	var scroll: ScrollContainer
	if info == _info:
		_pair("판매처  %d곳" % markets.size(), "소요일  ·  이익률", "", "Small")
		list = _choice_list("Markets", 238)
	else:
		Kit.label(info, "상단이 특산품을 팔 도시" if compact else "여기서 산 특산품을 팔 도시", "Small")
		scroll = ScrollContainer.new()
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		info.add_child(scroll)
		list = VBoxContainer.new()
		list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		list.add_theme_constant_override("separation", roundi(3 * k))
		scroll.add_child(list)
		_choices = scroll
		scroll.resized.connect(_show_choice, CONNECT_DEFERRED)
		list.resized.connect(_show_choice, CONNECT_DEFERRED)
	for m in markets:
		var b := _choice(list, "%s    %d일    +%d%%" % [_site_name(m.to), m.days, int(m.rate * 100)], m.to == _sell_to)
		b.name = "Sell_" + m.to
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size.y = 39 * k
		b.pressed.connect(func():
			_sell_to = m.to
			_refresh.call_deferred())
		if m.to == _sell_to:
			_selected_market = b
	if scroll != null:
		scroll.custom_minimum_size.y = minf(ceilf(list.get_combined_minimum_size().y) + 2.0, 100 * k if compact else 224 * k)
	if info == _info:
		var funds := HBoxContainer.new()
		_info.add_child(funds)
		Kit.label(funds, "맡길 골드", "").size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var balance := Kit.label(funds, "", "Small")
		_live.append(func(): balance.text = "보유  %d골드" % _roads._res().get_amount("gold"))
	else:
		Kit.label(info, "맡길 골드", "Small")
	var row := HBoxContainer.new()
	info.add_child(row)
	for amount in Data.STAKES:
		var b := _choice(row, str(amount), amount == _stake)
		b.name = "Stake_%d" % amount
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func():
			_stake = amount
			_refresh.call_deferred())
	var deal: Dictionary = _roads.quote(selected, _sell_to, _stake)
	if info == _info:
		# 판매처를 스크롤해도 선택한 목적지와 예상 금액은 아래에 남긴다.
		_pair(_site_name(_sell_to), "%d일차 아침 귀환" % deal.back, "Accent", "Small")
		_pair("예상 회수액", "%d골드  (+%d)" % [deal.payout, deal.payout - _stake], "", "Good")
		_pair("도적 위험 %d%%" % maxi(1, roundi(deal.risk * 100)), "피해 시 %d골드" % deal.robbed, "Small", "Bad")
	else:
		Kit.label(info, "%d일 뒤 아침에 %d골드를 가지고 돌아옵니다." % [deal.days, deal.payout], "Good", true)
		Kit.label(info, "맡기는 돈 %d, 이익 %d" % [_stake, deal.payout - _stake], "Small")
		Kit.label(info, "도적을 만날 위험 %d%%. 만나면 %d골드만 돌아옵니다." % [maxi(1, roundi(deal.risk * 100)), deal.robbed], "Small", true)
	var from := selected
	_add_primary("SendButton", "상단 보내기", func(): return _roads.send_block(from, _sell_to, _stake), func(): _roads.send(from, _sell_to, _stake), info)


func _choice(parent: Node, text: String, on: bool) -> Button:
	var b := Button.new()
	b.text = text
	b.toggle_mode = true
	b.set_pressed_no_signal(on)
	b.focus_mode = Control.FOCUS_NONE
	parent.add_child(b)
	return b


func _add_primary(id: String, text: String, block: Callable, action: Callable, parent: VBoxContainer = null) -> void:
	var box := parent if parent != null else _info
	var reason: Label
	if box == _info:
		reason = Kit.label(box, "", "Bad", true)
		reason.name = "BlockReason"
	var b := Button.new()
	b.name = id
	b.text = text
	b.theme_type_variation = "Primary"
	b.focus_mode = Control.FOCUS_ALL if id == "HarvestButton" else Control.FOCUS_NONE
	b.pressed.connect(action)
	box.add_child(b)
	_live.append(func():
		var why: String = block.call()
		b.disabled = why != ""
		if reason != null:
			reason.visible = not why.is_empty()
			reason.text = why
		else:
			b.text = text if why.is_empty() else why
		b.tooltip_text = why)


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
	if _roads == null or _art == null or minf(size.x, size.y) <= 4 * k:
		return
	draw_set_transform(_offset, 0, Vector2.ONE * _zoom)
	draw_texture_rect(_art, Rect2(Vector2.ZERO, ART_SIZE), false)
	for pass_state in ["unknown", "open", "linked"]:
		for i in _trimmed.size():
			if road_state(Data.roads()[i]) == pass_state:
				_draw_road(self, _trimmed[i], _dashes[i], pass_state, _zoom)
	for i in _ways:
		_draw_road(self, _trimmed[i], _dashes[i], "way", _zoom)
	for id in Data.SITES:
		if ADDED.has(Data.SITES[id][2]):
			draw_texture_rect(ADDED[Data.SITES[id][2]], Rect2(_spot(id) - Vector2(36, 40), Vector2(72, 72)), false)
	for id in Data.GATES:
		if gate_shown(id):
			_draw_gate(_spot(id))
	draw_set_transform(Vector2.ZERO)
	for id in Data.SITES:
		var at := to_screen(_spot(id))
		if id in _plan.get("new", []) or not _roads.party_on(id).is_empty():
			_draw_ring(at, maxf(_radius(id) * _zoom, 12 * k), WAY, 3 * k)
		elif state_of(id) == "open":
			_draw_ring(at, maxf(_radius(id) * _zoom, 12 * k), OPEN, 3 * k)
		if id == selected or id == _hover:
			_draw_ring(at, maxf(_radius(id) * _zoom, 12 * k) + 5 * k, Color.WHITE, 2.5 * k)
	if Data.GATES.has(selected):
		_draw_ring(to_screen(_spot(selected)), maxf(28 * _zoom, 12 * k) + 5 * k, Color.WHITE, 2.5 * k)
	if state_of(selected) == "linked" and _roads.caravan.is_empty() and not _roads.quote(selected, _sell_to, _stake).is_empty():
		_draw_ring(to_screen(_spot(_sell_to)), maxf(_radius(_sell_to) * _zoom, 12 * k) + 5 * k, LINKED, 3 * k)
	_draw_tags(_draw_labels())
	_draw_caravan()
	_draw_parties()
	draw_rect(Rect2(Vector2.ZERO, size), Color("4a2f1c"), false, 3 * k)


static func _draw_road(canvas: Control, line: PackedVector2Array, dashes: PackedVector2Array, state: String, zoom: float) -> void:
	match state:
		"linked":
			canvas.draw_polyline(line, Color("5c3416"), maxf(10.0, 5.5 / zoom), true)
			canvas.draw_polyline(line, LINKED, maxf(6.0, 3.0 / zoom), true)
		"way":
			canvas.draw_polyline(line, WAY_EDGE, maxf(10.0, 5.5 / zoom), true)
			canvas.draw_polyline(line, WAY, maxf(6.0, 3.0 / zoom), true)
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
	draw_texture_rect(GOLD_ICON, Rect2(at - Vector2.ONE * 9 * k, Vector2.ONE * 18 * k), false)


## 이름은 화면 크기로 그린다. 중요한 곳부터 놓고, 이미 놓은 이름과 겹치면 뺀다(확대하면 나온다).
## 놓은 이름들의 자리를 돌려준다.
func _draw_labels() -> Array[Rect2]:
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
	var taken: Array[Rect2] = [_card.get_rect(), _zoom_box.get_rect()]
	if _panel.visible:
		taken.append(_panel.get_rect())
	var map_rect := Rect2(Vector2.ZERO, size).grow(-2 * k)
	var wide := _zoom > _fit_zoom() * 1.25
	var names := Data.REGION_NAMES.map(func(n): return Rect2(to_screen(Vector2(n[0] - n[2] / 2.0, n[1] - n[3] / 2.0)), Vector2(n[2], n[3]) * _zoom))
	for id in order:
		# 전도에서는 경로와 거점부터 읽는다. 작은 마을은 가리키거나 확대하면 표시한다.
		if not wide and ranks[id] >= 400 and id != _sell_to:
			continue
		var gate: bool = Data.GATES.has(id)
		var kind: String = "gate" if gate else Data.SITES[id][2]
		var special: bool = not gate and Data.is_special(id)
		var points: float = LABEL_SIZE.get(kind, 21.0)
		var font_size := maxi(11, roundi(clampf(points * _zoom, (14.0 + (points - 21.0) * 0.25) * k, points * 0.95 * k)))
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
		if not map_rect.encloses(area) or taken.any(func(other): return other.intersects(area)):
			if ranks[id] >= 100:
				continue
			var alt := Rect2(at - (area.get_center() - at) - box * 0.5, box)
			if not map_rect.encloses(alt) or taken.any(func(other): return other.intersects(alt)):
				continue
			area = alt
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
	return taken
