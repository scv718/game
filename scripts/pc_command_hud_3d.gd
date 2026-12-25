extends "res://scripts/command_hud_3d.gd"

## 시간판 HUD(2026-12-22 사용자 선택 "가" + 일꾼 끌어 옮기기 + 부대 휘장).
## 마을 화면: 왼쪽 위 시간판·자원·오늘 할 일, 건물 처마 간판, 아래 일꾼 선반. 건설판은 B나 건설 단추로 연다.
## 배치·전투 화면: 오른쪽 위 정예 초상과 부대 휘장, 지도 위 진지 깃발, 밤에는 아래 명령판.
## 두 화면은 elites_open으로 바뀌고(Tab), 밤에는 늘 전투 화면이다. 창 안 내용과 명령은 부모 HUD 것을 그대로 쓴다.

const Style := preload("res://scripts/board_style.gd")
const Clock := preload("res://scripts/board_clock.gd")
const Tags := preload("res://scripts/board_tags.gd")
const Shelf := preload("res://scripts/worker_shelf.gd")
const Preview := preload("res://scripts/post_preview_3d.gd")
const NightPrep := preload("res://scripts/night_prep_3d.gd")
const NightPrepUI := preload("res://scripts/night_prep_ui.gd")
const SHEET := Color("5a371f")   # 글이 많은 창의 바탕(나뭇결 없음)
const SIDE := 18.0
## 왼쪽 위 시간판·자원·할 일만 더 작게(2026-12-23 사용자: "너무 크다, 조금만 줄여")
const LEFT := 0.85
## TownBuilder3D.LABELS에 없는 건물 이름
const NAMES := {"lumberyard": "벌목장", "farm": "농장", "wall": "성벽", "gate": "성문"}
const GLYPHS := {
	"rally": [0,0, 34,0, 34,14, 24,14, 50,40, 76,14, 66,14, 66,0, 100,0, 100,34, 86,34, 86,24, 60,50, 86,76, 86,66, 100,66, 100,100, 66,100, 66,86, 76,86, 50,60, 24,86, 34,86, 34,100, 0,100, 0,66, 14,66, 14,76, 40,50, 14,24, 14,34, 0,34],
	"attack": [82,0, 100,0, 100,18, 48,70, 58,80, 48,90, 36,78, 14,100, 0,86, 22,64, 10,52, 20,42, 30,52],
	"retreat": [38,8, 38,32, 100,32, 100,100, 76,100, 76,56, 38,56, 38,82, 0,45],
	"flag": [16,0, 28,0, 28,8, 96,8, 76,30, 96,52, 28,52, 28,100, 16,100],
}

var k := 1.0   # 화면 높이 900을 1로 본 배율
var plaque: PanelContainer
var worker_label: Label
var food_label: Label
var gain_labels := {}
var graves: Button
var checklist: PanelContainer
var slat_list: VBoxContainer
var fold: Button
var report: Button
var repairs: Button
var folded := false
var tray: PanelContainer
var tray_list: VBoxContainer
var build_button: Button
var build_open := false
var tray_title: Label
var command_tray: PanelContainer
var flip: HBoxContainer
var flip_town: Button
var flip_post: Button
var tags: Tags
var shelf: Shelf
var preview: Preview
var selected_squad := ""
var menu_anchor: Button
var open_menu: PanelContainer
var menus: Array[Control] = []
var dragging: Control
var drag_delta := Vector2.ZERO
var panning := false
var pan_start := Vector2.ZERO
var danger_target: Node3D
var scroll: ScrollContainer
var _dawn_stock := {}
var _tray_key := ""
var _slat_key := ""
var _glide := Vector3.INF
var _glide_last := Vector3.INF
var _ready_done := false
var _fought := false


func _ready() -> void:
	k = _scale_for(get_viewport_rect().size)
	Style.set_night(GameTime.get_phase() == GameTime.Phase.NIGHT)
	super()
	theme.default_font = Style.BODY
	_build_board()
	scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	context_panel.add_child(scroll)
	context.reparent(scroll)
	context.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map.mouse_filter = Control.MOUSE_FILTER_STOP
	map.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	map.tooltip_text = "클릭한 위치로 시점 이동 (지역 지도 M)"
	map.gui_input.connect(_map_event)
	map.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	core_alert.z_index = 15
	get_node("ThreatForecast").hide()
	preview = Preview.new()
	hud.get_parent().add_child.call_deferred(preview)
	VillageResources.changed.connect(_stock_changed)
	get_viewport().size_changed.connect(_rescale)
	GameTime.phase_changed.connect(_turn_board)
	_mark_dawn()
	_ready_done = true
	_refresh()
	_show_view.call_deferred(true)


# ── 치수와 공통 모양 ─────────────────────────────────────────

static func _scale_for(view: Vector2) -> float:
	return clampf(minf(view.y / 900.0, view.x / 1500.0), 0.85, 2.4)


func fs(points: float) -> int:
	return maxi(11, roundi(points * k))


## 창 크기가 바뀌어 배율이 달라지면 판을 새 치수로 다시 짠다.
func _rescale() -> void:
	var next := _scale_for(get_viewport_rect().size)
	if is_equal_approx(next, k):
		return
	k = next
	_close_menu()
	for node in menus + [top, resource_panel, plaque, elite_panel, squad_row, command_tray, tray, build_button, dock, flip, checklist, tags, shelf]:
		node.get_parent().remove_child(node)
		node.queue_free()
	menus.clear()
	cards.clear()
	speed_buttons.clear()
	resource_labels.clear()
	management_buttons.clear()
	dock = null
	_squad_row_key = ""
	_tray_key = ""
	_slat_key = ""
	_squad_key = ""
	_build_clock()
	_build_resources()
	_build_elites()
	_build_navigation()
	_build_board()
	_refresh()


func _say(text: String, parent: Node, points: float, color := Style.BONE, head := false) -> Label:
	var label := _label(text, parent)
	label.add_theme_font_size_override("font_size", fs(points))
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	label.add_theme_constant_override("shadow_offset_x", 0)
	label.add_theme_constant_override("shadow_offset_y", 2)
	if head:
		label.add_theme_font_override("font", Style.head())
	return label


func _dress(b: Button, box: StyleBox, points: float, head := true, color := Style.BONE, hover := Style.TORCH) -> Button:
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		b.add_theme_stylebox_override(state, box)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_font_size_override("font_size", fs(points))
	if head:
		b.add_theme_font_override("font", Style.head())
	b.add_theme_color_override("font_color", color)
	for state in ["font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(state, hover)
	return b


func _card_frame(selected: bool) -> StyleBoxFlat:
	return Style.flat(Style.tone("b") if selected else Color(0, 0, 0, 0.26), 4 * k)


func _icon(path: String) -> Texture2D:
	return load("res://ui/icons/%s.png" % path)


# ── 왼쪽 위: 시간판과 자원 ───────────────────────────────────

func _build_clock() -> void:
	var s := k * LEFT
	top = _panel(self)
	top.name = "ClockPanel"
	top.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dial = Clock.new()
	dial.name = "ClockDial"
	dial.setup(Vector2(402, 198) * s)
	dial.mouse_filter = Control.MOUSE_FILTER_PASS
	top.add_child(dial)
	var face: Rect2 = dial.face()
	date_label = _say("", dial, 27 * LEFT, Style.BONE, true)
	date_label.position = face.position + Vector2(10 * s, -5 * s)
	time_label = _say("", dial, 14 * LEFT, Style.TORCH)
	time_label.position = Vector2(face.position.x + 11 * s, face.end.y - 25 * s)
	time_label.mouse_filter = Control.MOUSE_FILTER_PASS
	var speeds := _row(dial)
	speeds.add_theme_constant_override("separation", 0)
	speeds.position = Vector2(face.position.x + 150 * s, face.position.y + face.size.y / 2 - 15 * s)
	var entries := [[GameTime.TIME_SCALE_PAUSE, "멈춤 (Space)"], [GameTime.TIME_SCALE_1X, "보통 속도"], [GameTime.TIME_SCALE_2X, "2배속"]]
	for i in 3:
		var b := _button("", speeds, GameTime.set_time_scale.bind(entries[i][0]))
		b.name = "Speed%d" % i
		b.toggle_mode = true
		b.tooltip_text = entries[i][1]
		b.custom_minimum_size = Vector2(32, 30) * s
		_dress(b, StyleBoxEmpty.new(), 12 * LEFT)
		b.draw.connect(_draw_speed.bind(b, i))
		speed_buttons.append(b)
	graves = _button("", dial, _send_action.bind("death_ledger"))
	graves.name = "Graves"
	graves.tooltip_text = "죽은 이는 모두 기록되고 한 번 망령으로 돌아온다. 사망 기록부 (L)"
	_dress(graves, StyleBoxEmpty.new(), 13 * LEFT, false, Color("c8fff5"), Color.WHITE)
	graves.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	graves.vertical_icon_alignment = VERTICAL_ALIGNMENT_BOTTOM
	graves.size = Vector2(124 * s, 22 * s)
	graves.position = face.end - graves.size - Vector2(4, 1) * s


func _draw_speed(b: Button, i: int) -> void:
	var color := Style.TORCH if b.button_pressed else Color(Style.BONE, 1.0 if b.is_hovered() else 0.55)
	var c := b.size / 2
	var s := 6.5 * k * LEFT
	if i == 0:
		for x in [-s * 0.75, s * 0.15]:
			b.draw_rect(Rect2(c.x + x, c.y - s, s * 0.6, s * 2), color)
	else:
		for n in i:
			var x := c.x - s * (0.6 if i == 1 else 1.1) + n * s * 1.2
			b.draw_colored_polygon([Vector2(x, c.y - s), Vector2(x + s * 1.2, c.y), Vector2(x, c.y + s)], color)


func _build_resources() -> void:
	var s := k * LEFT
	resource_panel = _panel(self)
	resource_panel.name = "ResourcePanel"
	resource_panel.add_theme_stylebox_override("panel", Style.wood(5 * s, 3 * s))
	resource_panel.custom_minimum_size = Vector2(390, 52) * s
	var row := _row(resource_panel)
	row.add_theme_constant_override("separation", 0)
	for entry in RESOURCES:
		var cell := _row(row)
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.alignment = BoxContainer.ALIGNMENT_CENTER
		cell.add_theme_constant_override("separation", roundi(4 * s))
		cell.mouse_filter = Control.MOUSE_FILTER_PASS
		cell.tooltip_text = "%s\n아래 숫자는 오늘 들어온 양" % RESOURCE_NAMES.get(entry[0], entry[0])
		var texture: Texture2D = ItemIcons.texture_for(entry[0])
		var image := TextureRect.new()
		image.texture = texture if texture != null else _icon(entry[1])
		image.custom_minimum_size = Vector2(23, 23) * s
		image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		image.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		image.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(image)
		var stack := _column(cell)
		stack.alignment = BoxContainer.ALIGNMENT_CENTER
		stack.add_theme_constant_override("separation", roundi(-5 * s))
		stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
		resource_labels[entry[0]] = _say("0", stack, 15 * LEFT)
		gain_labels[entry[0]] = _say("", stack, 12 * LEFT, Style.GOOD)
	# 오른쪽 위: 사람 수와 식량
	plaque = _panel(self)
	plaque.name = "Plaque"
	plaque.add_theme_stylebox_override("panel", Style.wood(9 * k, 3 * k))
	var people := _row(plaque)
	people.add_theme_constant_override("separation", roundi(20 * k))
	worker_label = _count(people, "일꾼", "일꾼 / 민가가 받을 수 있는 사람")
	squad_label = _count(people, "일반병", "지금 병력 / 훈련장 상한")
	food_label = _count(people, "식량", "지금 식재료와 요리로 버틸 수 있는 날")


func _count(parent: Node, title: String, tip: String) -> Label:
	var cell := _row(parent)
	cell.add_theme_constant_override("separation", roundi(6 * k))
	cell.mouse_filter = Control.MOUSE_FILTER_PASS
	cell.tooltip_text = tip
	_say(title, cell, 14).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return _say("", cell, 17, Style.BONE, true)


## 아침에 가진 양을 적어 두고, 그 뒤로 들어온 양만 더한다.
func _mark_dawn() -> void:
	for id in RESOURCE_NAMES:
		_dawn_stock[id] = [_resource_amount(id), 0]


func _stock_changed(_id = null, _amount = null) -> void:
	for id in _dawn_stock:
		var now := _resource_amount(id)
		_dawn_stock[id] = [now, _dawn_stock[id][1] + maxi(0, now - _dawn_stock[id][0])]


func _food_days() -> int:
	var need := PopulationConsumption.get_population_count() * int(PopulationConsumption.CONSUMPTION_CONFIG.per_capita_per_day)
	if need <= 0:
		return 99
	var filling := 0
	for id in VillageResources.FOOD_DEFS:
		filling += int(VillageResources.get_food(id)) * int(VillageResources.get_food_efficiency(id))
	return filling / need


# ── 오른쪽 위: 정예 초상과 부대 휘장 ─────────────────────────

func _build_elites() -> void:
	elite_panel = _panel(self)
	elite_panel.name = "ElitePanel"
	elite_panel.add_theme_stylebox_override("panel", Style.wood(10 * k, 3 * k))
	var row := _row(elite_panel)
	row.add_theme_constant_override("separation", roundi(7 * k))
	for i in 5:
		var panel := PanelContainer.new()
		panel.add_theme_stylebox_override("panel", _card_frame(false))
		row.add_child(panel)
		var column := _column(panel)
		column.add_theme_constant_override("separation", roundi(2 * k))
		column.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var button := _flat("", column, _select_slot.bind(i))
		button.name = "Portrait%d" % i
		button.custom_minimum_size = Vector2(70, 66) * k
		button.flat = false
		button.expand_icon = true
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var hp := ProgressBar.new()
		hp.custom_minimum_size = Vector2(0, 5 * k)
		hp.show_percentage = false
		hp.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hp.add_theme_stylebox_override("background", Style.flat(Color("0d0f16"), 0))
		column.add_child(hp)
		var title := _say("", column, 14.5, Style.BONE, true)
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title.clip_text = true
		title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS   # 줄여도 안 들어가는 이름은 뒤를 …으로
		title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		title.custom_minimum_size.y = maxf(21 * k, Style.head().get_height(fs(14.5)))   # 글자를 줄여도 카드 높이는 같게
		var post := _say("", column, 12)
		post.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		post.clip_text = true
		post.custom_minimum_size.y = 17 * k
		var status := _label("", column)
		status.hide()
		var card := {"panel": panel, "button": button, "portrait": button, "hp": hp, "status": status, "name": title, "sub": post, "id": ""}
		cards.append(card)
		button.set_drag_forwarding(func(_at): return _lift_portrait(card), Callable(), Callable())
	elite_title = _label("", elite_panel)
	elite_title.hide()
	squad_row = _row(self)
	squad_row.name = "SquadRow"
	squad_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	squad_row.add_theme_constant_override("separation", roundi(7 * k))
	# 밤 명령판
	command_tray = _panel(self)
	command_tray.name = "CommandTray"
	command_tray.add_theme_stylebox_override("panel", Style.wood(11 * k, 3 * k))
	elite_commands = _row(command_tray)
	elite_commands.add_theme_constant_override("separation", roundi(8 * k))
	for entry in [["GlobalRally", "집결", "rally", TacticalCommandUI.Command.REGROUP, "정예 용병 전원을 클릭한 곳으로 모읍니다. 우클릭 취소"], ["GlobalAttack", "공격", "attack", TacticalCommandUI.Command.FOCUS_TARGET, "적을 클릭하면 집중 공격, 땅을 클릭하면 싸우며 나아갑니다. 우클릭 취소"], ["GlobalRetreat", "퇴각", "retreat", TacticalCommandUI.Command.RETREAT, "전체 용병이 물러납니다"]]:
		var b := _order(entry[1], elite_commands, entry[2], _global_command.bind(entry[3]))
		b.name = entry[0]
		b.tooltip_text = entry[4]
	retreat_flag_button = _order("퇴각 지점", elite_commands, "flag", _begin_retreat_pick)
	retreat_flag_button.tooltip_text = "다음에 클릭한 곳을 퇴각 지점(푸른 깃발)으로 정합니다. 우클릭 취소 (T)"


func _order(title: String, parent: Node, glyph: String, callback: Callable) -> Button:
	var b := _button(title, parent, callback)
	_glyph(b, glyph, 46)
	return b


## 단추 위쪽에 명령 그림을 그린다. room은 그림이 차지하는 높이.
func _glyph(b: Button, glyph: String, room: float) -> void:
	b.custom_minimum_size = Vector2(108, room + 32) * k
	var box := Style.flat(Color(0, 0, 0, 0.27), 6 * k)
	box.content_margin_top = room * k
	_dress(b, box, 15)
	var s := (room - 12) * k
	var points := PackedVector2Array()
	for i in GLYPHS[glyph].size() / 2:
		points.append(Vector2(GLYPHS[glyph][i * 2], GLYPHS[glyph][i * 2 + 1]) * s / 100.0)
	b.draw.connect(func():
		b.draw_set_transform(Vector2((b.size.x - s) / 2, 10 * k))
		b.draw_colored_polygon(points, Style.TORCH if b.is_hovered() else Style.BONE)
		b.draw_set_transform(Vector2.ZERO))


## 고른 병력 명령: 내용은 부모 것, 모양만 명령판과 맞춘다.
func _refresh_unit_panel() -> void:
	var before := _unit_key
	super()
	if unit_panel_box == null or _unit_key == before or unit_panel_box.get_child_count() < 4:
		return
	var title: Label = unit_panel_box.get_child(0).get_child(0)
	title.add_theme_font_override("font", Style.head())
	title.add_theme_font_size_override("font_size", fs(17))
	title.add_theme_color_override("font_color", Style.BONE)
	for entry in [["SelectedRally", "rally"], ["SelectedAttack", "attack"], ["SelectedRetreat", "retreat"]]:
		_glyph(unit_panel_box.find_child(entry[0], true, false), entry[1], 34)
	for b in unit_panel_box.get_child(2).get_children():
		b.add_theme_font_size_override("font_size", fs(13))
	unit_panel_box.get_child(3).add_theme_font_size_override("font_size", fs(11.5))
	_layout.call_deferred()


func _look_of(id: String) -> String:
	var actor: Node = roster.get_actor(id) if is_instance_valid(roster) else null
	return actor._vfx_look if is_instance_valid(actor) else MercSprite3D.look_for(id)


func _refresh_cards() -> void:
	super()
	if not is_instance_valid(roster):
		return
	for card in cards:
		card.button.text = ""
		if card.id == "":
			continue
		var merc: MercenaryData = roster.get_mercenary(card.id)
		if merc == null:
			continue
		var look := _look_of(card.id)
		if card.button.get_meta("face", "") != look:
			card.button.set_meta("face", look)
			var picture := Style.portrait(look)
			card.button.icon = picture
			card.button.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST if picture != null and picture.get_width() < 100 else CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			var frame := Style.flat(Color("3a405a"), 0, Style.GRADES.get(str(merc.get_meta("grade", "common")), Style.BONE), maxi(2, roundi(2 * k)))
			for state in ["normal", "hover", "pressed"]:
				card.button.add_theme_stylebox_override(state, frame)
		# 긴 이름은 카드 폭에 맞춰 글자를 줄인다(이름은 8자까지)
		var wide := Style.head().get_string_size(card.name.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs(14.5)).x
		card.name.add_theme_font_size_override("font_size", mini(fs(14.5), maxi(11, floori(fs(14.5) * 70 * k / maxf(1.0, wide)))))
		card.sub.text = DefensePosts3D.name_of(DefensePosts3D.post_of_merc(merc))
		var dark: bool = selected_id == card.id
		card.name.add_theme_color_override("font_color", Style.DARK_TEXT if dark else Style.BONE)
		card.sub.add_theme_color_override("font_color", Style.DARK_TEXT if dark else Style.BONE)
		for label in [card.name, card.sub]:
			label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.0 if dark else 0.6))


func _refresh_squad_row() -> void:
	var sr := _squads()
	var list: Array = sr.squads if sr != null else []
	var night := UnitCommand3D.battle_on(get_tree())
	var chosen: Array[String] = _selected_squad_ids(unit_command.alive_selected()) if night and unit_command != null else ([selected_squad] as Array[String])
	var key := JSON.stringify([night, chosen, Style.night, list.map(func(q): return [q.id, q.name, q.soldiers, DefensePosts3D.post_of_squad(q), q.elite_id, _squad_men(sr, q, night)])])
	if key == _squad_row_key:
		return
	_squad_row_key = key
	for child in squad_row.get_children():
		squad_row.remove_child(child)
		child.queue_free()
	for i in list.size():
		var q: Dictionary = list[i]
		var b := _button("", squad_row, _select_squad.bind(q.id))
		b.name = "SquadButton_" + str(q.id)
		b.custom_minimum_size = Vector2(78, 158) * k
		_dress(b, StyleBoxEmpty.new(), 12)
		var post := DefensePosts3D.name_of(DefensePosts3D.post_of_squad(q))
		var leader: String = sr.leader_name(q)
		b.tooltip_text = "%s, %s\n부대장 %s, 병사 %d / %d\n%s" % [_squad_title(q, i), post, leader if leader != "" else "없음", _squad_count(sr, q, night), sr.squad_size(),
			"눌러서 이 부대를 지휘합니다 (%d)" % (i + 1) if night else "눌러서 보기, 깃발로 끌면 그곳을 맡습니다"]
		b.draw.connect(_draw_banner.bind(b, i, _squad_title(q, i), str(q.elite_id), post, leader, _squad_men(sr, q, night), q.id in chosen))
		b.set_drag_forwarding(func(_at): return _lift_banner(b, i, q.id), Callable(), Callable())
	_layout()


func _squad_title(q: Dictionary, index: int) -> String:
	return str(q.name) if str(q.name) != "" else "%d부대" % (index + 1)


## [창병 수, 궁병 수]. 밤에는 살아 있는 병사.
func _squad_men(sr: Node, q: Dictionary, night: bool) -> Array:
	var spears := 0
	var archers := 0
	if night:
		for actor in sr.get_actors(q.id):
			if actor.is_in_group("squad_actors_3d") and actor.alive and not actor.get_meta("squad_leader", false):
				archers += int(actor.merc_data.is_ranged())
				spears += int(not actor.merc_data.is_ranged())
	else:
		for i in int(q.soldiers):
			archers += int(SquadRoster3D.is_archer_slot(i))
		spears = int(q.soldiers) - archers
	return [spears, archers]


func _draw_banner(b: Button, index: int, title: String, elite: String, post: String, leader: String, men: Array, chosen: bool) -> void:
	var w := b.size.x
	var tall := b.size.y
	var ink := Color("1c100a")
	var drop := 5.0 * k if chosen or b.is_hovered() else 0.0
	var color := _squad_color(index)
	if men[0] + men[1] == 0:
		color = color.darkened(0.45)
	var cloth := [Vector2(2, 4 * k), Vector2(w - 2, 4 * k), Vector2(w - 2, tall - 8 * k + drop), Vector2(w / 2, tall - 21 * k + drop), Vector2(2, tall - 8 * k + drop)]
	b.draw_colored_polygon(cloth.map(func(p): return p + Vector2(0, 4)), Color(0, 0, 0, 0.35))
	b.draw_colored_polygon(cloth, color)
	for fold_at in [[0.0, 0.1, 0.16], [0.46, 0.08, 0.1], [0.9, 0.1, 0.16]]:   # 천 주름
		var x: float = 2 + (w - 4) * fold_at[0]
		b.draw_rect(Rect2(x, 4 * k, (w - 4) * fold_at[1], tall - 27 * k + drop), Color(0, 0, 0, fold_at[2]))
	b.draw_rect(Rect2(-2, 0, w + 4, 7 * k), Color("2a1810"))
	b.draw_rect(Rect2(-1, 1.5, w + 2, 7 * k - 3), Color("fff0c0") if chosen else Color("e0b45c"))
	if chosen:
		b.draw_polyline(cloth.slice(1) + [cloth[0]], Color("fff0c0"), 3 * k)
	var y := 7 * k + drop
	_centered(b, title, y + 15 * k, 15, ink, true)
	var s := 48.0 * k
	var seat := Rect2((w - s) / 2, y + 21 * k, s, s)
	b.draw_rect(seat.grow(2), ink)
	if leader != "" and elite != "":
		b.draw_rect(seat, Color("3a405a"))
		var picture := Style.portrait(_look_of(elite))
		if picture != null:
			b.draw_texture_rect(picture, seat, false)
	else:   # 빈 부대장 자리
		b.draw_rect(seat, color.darkened(0.22))
		b.draw_circle(seat.get_center() - Vector2(0, 7 * k), 9 * k, Color(ink, 0.35))
		b.draw_rect(Rect2(seat.position + Vector2(9 * k, 30 * k), Vector2(30 * k, 14 * k)), Color(ink, 0.35))
	y = seat.end.y
	var who := leader if leader != "" else "부대장 없음"
	var points := 12.5
	while fs(points) > 11 and Style.BODY.get_string_size(who, HORIZONTAL_ALIGNMENT_LEFT, -1, fs(points)).x > w - 6:   # 긴 이름은 카드처럼 줄이고
		points -= 0.5
	var wide := Style.BODY.get_string_size(who, HORIZONTAL_ALIGNMENT_LEFT, -1, fs(points)).x
	var squeeze := minf(1.0, (w - 6) / maxf(1.0, wide))   # 그래도 넘치면 글자 폭을 좁혀 8자를 다 보인다
	b.draw_set_transform(Vector2((w - wide * squeeze) / 2, y + 16 * k), 0.0, Vector2(squeeze, 1.0))
	b.draw_string(Style.BODY, Vector2.ZERO, who, HORIZONTAL_ALIGNMENT_LEFT, -1, fs(points), ink)
	b.draw_set_transform(Vector2.ZERO)
	var total: int = men[0] + men[1]
	var step := 9.0 * k + 1
	for i in total:   # 병사 한 칸씩, 다섯씩 두 줄
		var line: int = i / 5
		var in_line := mini(5, total - line * 5)
		var p := Vector2(w / 2 + (i % 5 - in_line / 2.0) * step, y + (21 + line * 9) * k)
		b.draw_rect(Rect2(p, Vector2(9, 8) * k), ink)
		b.draw_rect(Rect2(p + Vector2.ONE, Vector2(9, 8) * k - Vector2(2, 2)), Color("fff4d6") if i < men[0] else Color("2f6a57"))
	_centered(b, post if total > 0 else "전멸", y + 50 * k, 12, ink)


func _centered(b: Control, text: String, y: float, points: float, color: Color, head := false) -> void:
	var font: Font = Style.head() if head else Style.BODY
	b.draw_string(font, Vector2(3, y), text, HORIZONTAL_ALIGNMENT_CENTER, b.size.x - 6, fs(points), color)


func _select_squad(squad_id: String) -> void:
	if UnitCommand3D.battle_on(get_tree()) and unit_command != null:
		super(squad_id)
		return
	selected_id = ""
	selected_building = null
	selected_squad = "" if selected_squad == squad_id else squad_id
	_refresh_context()
	_refresh_cards()


# ── 진지에 세우기: 끌어 놓기, 또는 고른 뒤 깃발 누르기 ─────

func _lift_portrait(card: Dictionary) -> Variant:
	if card.id == "":
		return null
	var image := TextureRect.new()
	image.texture = card.button.icon
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.size = Vector2(60, 60) * k
	image.position = -image.size / 2
	var holder := Control.new()
	holder.add_child(image)
	card.button.set_drag_preview(holder)
	return {"elite": card.id}


func _lift_banner(b: Button, index: int, squad_id: String) -> Variant:
	var flag := Control.new()
	flag.draw.connect(func():
		var s := Vector2(44, 50) * k
		flag.draw_colored_polygon([-s / 2, Vector2(s.x, -s.y) / 2, s / 2, Vector2(0, s.y / 2 - 10 * k), Vector2(-s.x, s.y) / 2], _squad_color(index))
		flag.draw_string(Style.head(), Vector2(-s.x / 2, 6 * k), str(index + 1), HORIZONTAL_ALIGNMENT_CENTER, s.x, fs(24), Color("1c100a")))
	b.set_drag_preview(flag)
	return {"squad": squad_id}


## 지금 고른 정예나 부대.
func picked() -> Dictionary:
	if selected_squad != "":
		return {"squad": selected_squad}
	return {"elite": selected_id} if selected_id != "" else {}


func can_station(data: Variant) -> bool:
	return data is Dictionary and (data.has("elite") or data.has("squad"))


func station(data: Dictionary, post: String) -> void:
	var where := DefensePosts3D.name_of(post)
	if data.has("squad"):
		var sr := _squads()
		sr.set_post(data.squad, post)
		_event("%s: %s" % [sr.get_squad(data.squad).name, where], false)
	elif DefensePosts3D.assign_merc(get_tree(), data.elite, post):
		_event("%s: %s" % [roster.get_mercenary(data.elite).display_name, where], false)
	SoundBank.play(self, "ui_confirm")
	_refresh()


func post_pressed(post: String) -> void:
	if can_station(picked()):
		station(picked(), post)
	else:
		_center_on(DefensePosts3D.point_of(get_tree(), post))


## 부대가 선 곳 [번호, 색, 월드 위치]. 낮에는 미리보기 자리, 밤에는 살아 있는 부대원의 가운데.
func squad_marks() -> Array:
	var sr := _squads()
	if sr == null:
		return []
	if not UnitCommand3D.battle_on(get_tree()):
		return preview.marks if is_instance_valid(preview) else []
	var out := []
	for i in sr.squads.size():
		var men: Array = sr.get_actors(sr.squads[i].id).filter(func(a): return a.alive)
		if not men.is_empty():
			var at := Vector3.ZERO
			for a in men:
				at += a.global_position
			out.append([i + 1, _squad_color(i), at / men.size()])
	return out


## 깃발에 적을 내용: 정예 얼굴, 부대 칩 [번호, 색, 인원], 덧붙이는 말, 성문이 위험한지.
func crew_of(post: String) -> Dictionary:
	var sr := _squads()
	var night := UnitCommand3D.battle_on(get_tree())
	var out := {"elites": [], "squads": [], "note": "", "under": false}
	if sr == null:
		return out
	for m in sr.elite_list():
		var actor: Node = roster.get_actor(m.id)
		if m.alive and DefensePosts3D.post_of_merc(m) == post and (not is_instance_valid(actor) or actor.alive):
			out.elites.append(_look_of(m.id))
	for i in sr.squads.size():
		var q: Dictionary = sr.squads[i]
		var men := _squad_count(sr, q, night)
		if DefensePosts3D.post_of_squad(q) == post and men > 0:
			out.squads.append([i + 1, _squad_color(i), men])
	if post == "west_gate":
		for gate in _town_gates():
			if gate.get_direction() == "west" and gate.current_hp < gate.max_hp:
				out.note = "성문 %d%%" % roundi(100.0 * gate.current_hp / maxf(gate.max_hp, 1))
				out.under = gate.current_hp < gate.max_hp * 0.5
	return out


# ── 아래: 건설판, 화면 바꾸기, 메뉴 ──────────────────────────

func _build_board() -> void:
	tags = Tags.new(self, k)
	add_child(tags)
	move_child(tags, 0)
	shelf = Shelf.new(self, k)
	add_child(shelf)
	tray = _panel(self)
	tray.name = "BuildTray"
	tray.add_theme_stylebox_override("panel", Style.wood(11 * k, 3 * k))
	tray_list = _column(tray)
	tray_list.add_theme_constant_override("separation", roundi(8 * k))
	build_button = _button("", self, toggle_build)
	build_button.name = "BuildButton"
	build_button.icon = _icon("dock_build")
	build_button.add_theme_constant_override("icon_max_width", roundi(24 * k))
	build_button.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	build_button.set_meta("label", "건설 목록 열기와 닫기 (B)")
	_dress(build_button, Style.wood(8 * k, 3 * k), 16)
	tray_title = _say("", self, 17, Style.BONE, true)
	tray_title.add_theme_constant_override("outline_size", 6)
	tray_title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	menus.append(tray_title)
	flip = _row(self)
	flip.name = "Flip"
	flip.add_theme_constant_override("separation", roundi(6 * k))
	flip_town = _button("마을", flip, _set_view.bind(false))
	flip_post = _button("배치", flip, _set_view.bind(true))
	for b in [flip_town, flip_post]:
		b.custom_minimum_size = Vector2(100, 46) * k
		b.tooltip_text = "마을과 배치 화면 바꾸기 (Tab)"
	for box in [[context_panel, 14], [unit_panel, 12], [gate_panel, 10]]:
		var sheet: StyleBox = Style.wood(box[1] * k, 3 * k)
		sheet.plain = SHEET
		box[0].add_theme_stylebox_override("panel", sheet)
	_dress(gate_summary, Style.wood(7 * k * LEFT, 3 * k), 13 * LEFT, false)
	events.z_index = 4   # 진지 깃발보다 앞
	for label in events.get_children():
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_font_override("font", Style.head())
		label.add_theme_font_size_override("font_size", fs(17))
		label.add_theme_constant_override("outline_size", 6)
	# 마을 전경 단추도 같은 나무판으로
	var overview := hud.get_parent().get_node_or_null("VillageOverview3D")
	if overview != null:
		for b in [overview._enter, overview._battle]:
			b.reparent(self)   # 창이 열리면 창 밑으로 들어가게
			_dress(b, Style.wood(5 * k, 3 * k), 13, false)
			b.set_anchors_preset(Control.PRESET_TOP_LEFT)
	checklist = _panel(self)
	checklist.name = "FieldReport"
	checklist.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	checklist.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var column := _column(checklist)
	column.add_theme_constant_override("separation", roundi(10 * k * LEFT))
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fold = _slat(column, null, "", "", _toggle_report)
	fold.name = "ToggleReport"
	fold.custom_minimum_size.y = 38 * k * LEFT
	for side in [SIDE_TOP, SIDE_BOTTOM]:
		fold.get_theme_stylebox("normal").set_content_margin(side, 5 * k * LEFT)
	fold.tooltip_text = "목록 접기와 펼치기 (V)"
	fold.add_theme_font_override("font", Style.head())
	fold.add_theme_font_size_override("font_size", fs(17 * LEFT))
	slat_list = _column(column)
	slat_list.add_theme_constant_override("separation", roundi(10 * k * LEFT))
	slat_list.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _build_navigation() -> void:
	if dock != null:
		_close_menu()
		return
	dock = _panel(self)
	dock.name = "Dock"
	dock.add_theme_stylebox_override("panel", Style.wood(6 * k, 3 * k))
	var row := _row(dock)
	row.add_theme_constant_override("separation", 0)
	var army := _menu(row, "병력", "squad")
	for entry in [["부대 편성   U", "squad", toggle_squad_window], ["작전판   O", "ops", toggle_operations_board], ["퇴각 지점   T", "move", _begin_retreat_pick]]:
		var b := _button(entry[0], army, func(): _close_menu(); entry[2].call())
		b.name = "Dock_" + ("retreat" if entry[1] == "move" else entry[1])
		b.icon = _icon("dock_" + entry[1])
		b.add_theme_constant_override("icon_max_width", roundi(22 * k))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(160, 32) * k
		_dress(b, Style.flat(Color(0, 0, 0, 0.0), 5 * k), 14, false)
	for entry in [["원정", "expedition", "P", "dungeon_prep"], ["지도", "map", "M", "world_map"], ["기록", "ledger", "L", "death_ledger"], ["메뉴", "menu", "Esc", "ui_cancel"]]:
		_nav(row, entry[0], entry[1], _send_action.bind(entry[3])).tooltip_text = "%s (%s)" % [entry[0], entry[2]]


func _nav(row: Node, title: String, id: String, callback: Callable) -> Button:
	var b := _button(title, row, callback)
	b.name = "Dock_" + id
	b.custom_minimum_size = Vector2(45, 48) * k
	b.icon = _icon("dock_" + id)
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	b.add_theme_constant_override("icon_max_width", roundi(26 * k))
	b.add_theme_constant_override("h_separation", 0)
	b.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_dress(b, StyleBoxEmpty.new(), 12, false)
	return b


func _menu(row: Node, title: String, id: String) -> VBoxContainer:
	var panel := _panel(self)
	panel.add_theme_stylebox_override("panel", Style.wood(6 * k, 3 * k))
	panel.z_index = 10
	panel.hide()
	menus.append(panel)
	var trigger: Button = _nav(row, title, id, Callable())
	trigger.name = "Dock_army"
	trigger.tooltip_text = "부대 편성, 작전판, 퇴각 지점"
	trigger.pressed.connect(func():
		var was_open := panel.visible
		_close_menu()
		if not was_open:
			open_menu = panel
			menu_anchor = trigger
			panel.show()
			_layout())
	return _column(panel)


func _close_menu() -> void:
	if is_instance_valid(open_menu):
		open_menu.hide()
	open_menu = null
	menu_anchor = null


func _cost_of(asset: String) -> Dictionary:
	return TownBuilder3D.COSTS.get(asset, BuildingPlacement3D.BUILD_COSTS.get(asset, {}))


## B 키와 건설 단추. 짓는 중이면 그만두고 목록으로 돌아간다. 다른 창이 열려 있으면 아무 일도 하지 않는다.
func toggle_build() -> void:
	if _building():
		get_tree().get_first_node_in_group("building_placement")._set_active(false)
		_town_builder().cancel()
		build_open = true
	elif _window_open():
		return
	elif UnitCommand3D.battle_on(get_tree()):
		_event("건설은 싸움이 끝난 낮에 할 수 있습니다", true)
		return
	else:
		build_open = not build_open
	if build_open:
		_close_menu()
		close_context()
	_refresh()


func _window_open() -> bool:
	var selection := get_tree().get_first_node_in_group("world_selection_3d")
	var camera := _camera_control()
	var typing := get_viewport().gui_get_focus_owner()   # 한글 조합 중에는 글자 키가 입력칸을 지나 여기까지 온다
	return typing is LineEdit or typing is TextEdit or not is_visible_in_tree() or squad_window.visible or _modal_open() or selection != null and selection._has_open_modal_ui() or camera != null and (camera.is_focus_active() or camera._is_map_overlay_open())


## 지금 지을 수 없는 이유. ""이면 지을 수 있다. 규칙은 건축 길드·바리스타·비용표가 정한다.
func build_reason(asset: String) -> String:
	var locked := EngineerWorks3D.build_block(get_tree(), asset)
	if locked != "":
		return locked
	if asset == "ballista" and not get_tree().get_nodes_in_group("town_wall_segments_3d").any(func(s): return Ballista3D.can_mount(s)):
		return "바리스타를 올릴 돌 성벽이 없습니다"
	var cost := _cost_of(asset)
	var short: Array[String] = []
	for id in cost:
		if VillageResources.get_amount(id) < int(cost[id]):
			short.append("%s %d" % [RESOURCE_NAMES.get(id, id), int(cost[id]) - VillageResources.get_amount(id)])
	return "" if short.is_empty() else ", ".join(short) + " 부족"


func _pick_build(asset: String) -> void:
	var reason := build_reason(asset)
	if reason != "":
		_event("%s: %s" % [_title_of(asset), reason], true)
		return
	get_tree().get_first_node_in_group("building_placement")._on_catalog_item_pressed(asset)
	_refresh()


func _title_of(asset: String) -> String:
	return NAMES.get(asset, TownBuilder3D.LABELS.get(asset, asset))


## 건설판: 건설 목록(BuildingPlacement3D)에 있는 것을 종류별로 모두 늘어놓는다. 마을과 생산은 첫 줄, 방어는 둘째 줄.
func _refresh_tray() -> void:
	var placement := get_tree().get_first_node_in_group("building_placement")
	var catalog: Array = placement.get_building_catalog().filter(func(e): return e.asset_name != "move")
	var key := str(catalog.map(func(e): return [e.asset_name, build_reason(e.asset_name)]))
	if key == _tray_key:
		return
	_tray_key = key
	management_buttons.assign([build_button])
	for child in tray_list.get_children():
		tray_list.remove_child(child)
		child.queue_free()
	var lines := [_row(tray_list), _row(tray_list)]
	var groups := {}
	for line in lines:
		line.add_theme_constant_override("separation", roundi(18 * k))
	for entry in catalog:
		if not groups.has(entry.category):
			var group := _column(lines[int(entry.category == "Defense")])
			group.add_theme_constant_override("separation", roundi(3 * k))
			_say(placement._category_display_name(entry.category), group, 13, Style.TORCH)
			groups[entry.category] = _row(group)
			groups[entry.category].add_theme_constant_override("separation", roundi(6 * k))
		var asset: String = entry.asset_name
		var reason := build_reason(asset)
		var b := _button("", groups[entry.category], _pick_build.bind(asset))
		b.name = "Build_" + asset
		var cost := "석재 1로 4칸" if asset == "road_stone" else TownBuilder3D.cost_text(_cost_of(asset))
		b.set_meta("label", "%s (%s)\n%s%s" % [_title_of(asset), cost, BuildingPlacement3D.CATALOG_HINTS.get(asset, "놓을 자리를 눌러 짓기"), "\n지금은 못 짓습니다: " + reason if reason != "" else ""])
		b.tooltip_text = b.get_meta("label")
		b.custom_minimum_size = Vector2(86, 98) * k
		_dress(b, Style.flat(Color(0, 0, 0, 0.27), 4 * k), 14)
		b.draw.connect(_draw_build.bind(b, _title_of(asset), load("res://ui/build/%s.png" % asset), _cost_of(asset), reason))
		management_buttons.append(b)
	var tools := _column(lines[0])
	tools.alignment = BoxContainer.ALIGNMENT_END
	var move := _button("건물 옮기기", tools, begin_move)
	move.name = "Dock_move"
	move.set_meta("label", "지은 건물 옮기기 (G)")
	move.tooltip_text = move.get_meta("label")
	move.icon = _icon("dock_move")
	move.add_theme_constant_override("icon_max_width", roundi(24 * k))
	move.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	move.custom_minimum_size = Vector2(128, 44) * k
	_dress(move, Style.flat(Color(0, 0, 0, 0.27), 6 * k), 13, false)
	management_buttons.append(move)


func _draw_build(b: Button, title: String, picture: Texture2D, cost: Dictionary, reason: String) -> void:
	var dark := reason != "" or b.disabled
	var frame := Rect2(5 * k, 5 * k, b.size.x - 10 * k, 47 * k)
	b.draw_rect(frame.grow(2), Style.tone("d"))
	b.draw_texture_rect(picture, frame, false, Color(0.4, 0.4, 0.4) if dark else (Color(1.15, 1.15, 1.1) if b.is_hovered() else Color.WHITE))
	_centered(b, title, frame.end.y + 18 * k, 14, Color(Style.BONE, 0.6) if dark else (Style.TORCH if b.is_hovered() else Style.BONE), true)
	var line := frame.end.y + 37 * k
	if reason != "" and not reason.ends_with("부족"):   # 자원이 모자란 것은 아래 비용이 붉어져 보인다
		_centered(b, reason.trim_prefix("건축 ") if reason.begins_with(EngineerWorks3D.NAME) else "잠김", line, 12, Style.BAD)
		return
	if cost.is_empty():
		_centered(b, "무료", line, 12.5, Style.GOOD)
		return
	var size := fs(12.5)
	var width := 0.0
	for id in cost:
		width += 18 * k + Style.BODY.get_string_size(str(cost[id]), HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + 4 * k
	var x := (b.size.x - width + 4 * k) / 2
	for id in cost:
		b.draw_texture_rect(ItemIcons.texture_for(id), Rect2(x, line - 13 * k, 16 * k, 16 * k), false)
		x += 18 * k
		b.draw_string(Style.BODY, Vector2(x, line), str(cost[id]), HORIZONTAL_ALIGNMENT_LEFT, -1, size, Style.BONE if VillageResources.get_amount(id) >= int(cost[id]) else Style.BAD)
		x += Style.BODY.get_string_size(str(cost[id]), HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + 4 * k


# ── 왼쪽: 매단 널빤지(할 일, 남은 적) ────────────────────────

func _slat(parent: Node, icon: Texture2D, text: String, chip: String, callback: Callable, raid := false) -> Button:
	var s := k * LEFT
	var b := _button(text, parent, callback)
	var box: StyleBox = Style.wood(12 * s, 3 * s)
	box.pins = true
	box.raid = raid
	b.custom_minimum_size = Vector2(330, 48) * s
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.clip_text = true
	b.add_theme_constant_override("icon_max_width", roundi(28 * s))
	b.add_theme_constant_override("h_separation", roundi(11 * s))
	if chip != "":
		var tab := PanelContainer.new()
		tab.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var brass := Style.flat(Style.tone("b"), 4 * s)
		brass.content_margin_left = 11 * s
		brass.content_margin_right = 11 * s
		tab.add_theme_stylebox_override("panel", brass)
		b.add_child(tab)
		var label := _label("", tab)
		label.add_theme_font_size_override("font_size", fs(13.5 * LEFT))
		label.add_theme_color_override("font_color", Style.DARK_TEXT)
		label.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
	_dress(b, box, 14 * LEFT, false)
	_fill_slat(b, icon, text, chip)
	return b


## 널빤지의 글자, 그림, 놋쇠 칩 글자만 바꾼다(칩은 _slat이 만들어 둔 것을 쓴다).
func _fill_slat(b: Button, icon: Texture2D, text: String, chip: String) -> void:
	var s := k * LEFT
	b.text = text
	b.icon = icon
	b.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST if icon == null or icon.get_width() < 150 or icon is AtlasTexture else CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if chip == "":
		return
	var tab: PanelContainer = b.get_child(0)
	var label: Label = tab.get_child(0)
	if label.text == chip:
		return
	label.text = chip
	var need := tab.get_combined_minimum_size()
	tab.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	tab.offset_left = -need.x - 12 * s
	tab.offset_right = -12 * s
	tab.offset_top = -need.y / 2 + 2 * s
	tab.offset_bottom = need.y / 2 + 2 * s
	b.get_theme_stylebox("normal").content_margin_right = need.x + 18 * s


## 널빤지의 놋쇠 칩 왼쪽에 붙는 작은 단추.
func _again_chip(slat: Button, callback: Callable) -> void:
	var s := k * LEFT
	var again := _button("어제처럼", slat, callback)
	again.name = "AgainButton"
	again.tooltip_text = "어제와 같은 밤 준비를 한 번에 넣습니다"
	var box := Style.flat(Color(0, 0, 0, 0.28), 4 * s, Style.tone("b"), maxi(1, roundi(1.5 * s)))
	box.content_margin_left = 8 * s
	box.content_margin_right = 8 * s
	_dress(again, box, 13 * LEFT, false)
	var need := again.get_combined_minimum_size()
	var chip: Control = slat.get_child(0)
	again.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	again.offset_right = chip.offset_left - 6 * s
	again.offset_left = again.offset_right - need.x
	again.offset_top = chip.offset_top
	again.offset_bottom = chip.offset_bottom


func _toggle_report() -> void:
	folded = not folded
	_refresh()


func _inspect_damage() -> void:
	if is_instance_valid(danger_target):
		select_structure(danger_target)
		_center_on(danger_target.global_position)


## 새 용병이 온 주점처럼 지금 볼 일이 있는 건물의 덧말.
func shop_note(kind: String) -> String:
	if kind == "tavern" and GameTime.get_phase() == GameTime.Phase.DAY:
		var fresh := _new_faces()
		return "새 용병 %d" % fresh if fresh > 0 else ""
	return ""


func _new_faces() -> int:
	return 0 if not is_instance_valid(roster) else MercCandidates.today(get_tree()).filter(func(c): return roster.get_mercenary(c.id) == null).size()


## 오늘 밤 올 적을 등급별로 [이름, 수, 그림].
func raid_forecast() -> Array:
	var spawner := hud.get_parent().get_node_or_null("FirstEncounterSpawner3D")
	if spawner == null or not spawner.has_method("wave_plan") or WaveManager.get_nights_until_wave() > 1:
		return []
	var counts := {}
	for entry in spawner.wave_plan(WaveManager.get_wave_index() + 1):
		counts[entry.tier] = int(counts.get(entry.tier, 0)) + 1
	var out := []
	for tier in ["common", "elite", "boss"]:
		if counts.has(tier):
			out.append([{"common": "일반", "elite": "정예", "boss": "우두머리"}[tier], counts[tier], _monster({"common": "goblin_warrior", "elite": "giant_troll", "boss": "ragged_flesh_golem"}[tier])])
	return out


var _monster_icons := {}   # 들고 있지 않으면 0.2초마다 디스크에서 다시 읽는다


func _monster(look: String) -> Texture2D:
	if _monster_icons.has(look):
		return _monster_icons[look]
	if not MonsterSprite3D.has_look(look):
		return _icon("threat")
	var atlas := AtlasTexture.new()
	atlas.atlas = load(MonsterSprite3D.sheet_path(look))
	var cell := atlas.atlas.get_height() / 8.0
	atlas.region = Rect2(cell * 0.14, cell * 0.12, cell * 0.74, cell * 0.8)
	_monster_icons[look] = atlas
	return atlas


func _weakest() -> float:
	danger_target = null
	var weakest := 1.0
	for target in _town_gates() + WatchTower3D.towers(get_tree()):
		var ratio := float(SiegeTarget3D.hp_of(target)) / maxf(1, SiegeTarget3D.max_of(target))
		if ratio < weakest:
			weakest = ratio
			danger_target = target
	return weakest


## 밤 준비 줄. 지난 기록이 있고 아직 안 넣었으면 [어제처럼]이 하나 더 붙는다. 습격이 없는 밤에는 넣을 것이 없으니 줄도 없다.
func _prep_slats() -> Array:
	var prep := NightPrep.service(get_tree())
	var done: String = prep.summary()
	if done == "" and prep.foes() == 0:
		return []
	var row := ["prep", _icon("moon"), "밤 준비: " + (done if done != "" else "아직 안 함"), "열기", func(): NightPrepUI.open_in(get_tree()), false]
	if done == "" and prep.has_last():
		row.append(func(): _repeat_prep(prep))
	return [row]


func _repeat_prep(prep: Node) -> void:
	var missed: String = prep.repeat_last()
	_event(missed if missed != "" else "어제처럼 준비했습니다: " + prep.summary(), missed != "")
	_refresh()


## 부모의 창 목록에 밤 준비 창을 더한다.
func _modal_open() -> bool:
	return super() or NightPrepUI.is_open_in(get_tree())


## [이름, 그림, 글, 단추 글, 할 일, 습격 판인지, (있으면) 어제처럼]
func _day_slats() -> Array:
	var out := []
	for p in load("res://scripts/world_roads.gd").service(get_tree()).asking():   # 길 위의 이벤트(2026-12-24)
		out.append(["road%d" % p.id, _icon("dock_map"), "길 위의 일행이 묻는다", "보기", func(): get_tree().get_first_node_in_group("world_map_overlay").open_party(p.id), false])
	var sr := _squads()
	var weakest := _weakest()
	if danger_target != null:
		var title := "감시탑" if danger_target is WatchTower3D else _gate_name(danger_target.get_direction())
		out.append(["repairs", _icon("dock_build"), "%s 내구도 %d%%" % [title, roundi(100 * weakest)], "보기", _inspect_damage, false])
	var coming := 0
	for row in raid_forecast():
		coming += int(row[1])
	var bench: int = sr.bench_list().size() if sr != null else 0
	if elites_visible():
		var headless: int = sr.squads.filter(func(q): return q.elite_id == "").size() if sr != null else 0
		if headless > 0:
			out.append(["leaders", _icon("dock_squad"), "부대장 없는 부대 %d" % headless, "편성", toggle_squad_window, false])
		if bench > 0:
			out.append(["bench", _icon("dock_mercenary"), "맡은 자리가 없는 용병 %d" % bench, "편성", toggle_squad_window, false])
		out.append_array(_prep_slats())
		out.append(["report", _icon("threat"), "오늘 밤 서쪽에서 적 %d" % coming if coming > 0 else "오늘 밤 습격 없음", "길 보기", func(): _center_on(DefensePosts3D.point_of(get_tree(), "front")), false])
		return out
	var places: Array = Shelf.sites(get_tree())
	if not places.any(func(s): return s is Farm3D):
		out.append(["farm", _icon("items/crop"), "식재료를 기르는 곳이 없다", "농장 짓기", func(): get_tree().get_first_node_in_group("building_placement")._on_catalog_item_pressed("farm"), false])
	for site in places:
		var free: int = site.get_slot_capacity() - WorkerRoster.get_workers_for_workplace(site).size()
		if free > 0 and not site is Farm3D:
			var resting: bool = WorkerRoster.get_unassigned().any(func(w): return Shelf.block_reason(w, site) == "")
			out.append(["hire%d" % site.get_instance_id(), _icon("items/" + ("stone" if site is Quarry3D else "wood")), "%s 일꾼 자리 %d" % [Shelf.title_of(site), free], "보내기" if resting else "고용", fill_site.bind(site), false])
	var fresh := _new_faces()
	if fresh > 0:
		out.append(["tavern", _icon("dock_recruit"), "주점에 새 용병 %d명" % fresh, "보기", func(): TavernInteriorUI.open_in(get_tree()), false])
	if _resource_amount("meal") == 0 and _resource_amount("food") > 0:
		out.append(["cook", _icon("items/meal_hearty_stew"), "식재료로 요리할 수 있다", "요리", func(): ShopInteriorUI.open_in(get_tree(), "svc_kitchen"), false])
	out = out.slice(0, 4)
	out.append_array(_prep_slats())
	out.append(["report", _icon("threat"), ("오늘 밤 적 %d" % coming if coming > 0 else "오늘 밤 습격 없음") + (", 빈 용병 %d" % bench if bench > 0 else ""), "배치", _set_view.bind(true), true])
	return out


func _night_slats() -> Array:
	var kinds := {}
	for enemy in get_tree().get_nodes_in_group("enemies_3d"):
		if not is_instance_valid(enemy) or not enemy.get("alive"):
			continue
		var look := str(enemy.get("sprite_look"))
		var title := MonsterRoles3D.name_ko(MonsterRoles3D.role_for(look, str(enemy.get_meta("tier", "common"))))
		if not kinds.has(title):
			kinds[title] = [0, look]
		kinds[title][0] += 1
	var out := []
	for title in kinds:
		out.append(["foe" + title, _monster(kinds[title][1]), title, str(kinds[title][0]), Callable(), false])
	out.sort_custom(func(a, b): return int(a[3]) > int(b[3]))
	out = out.slice(0, 5)
	var details := _raid_details()
	if details.size() > 1:
		out.append(["surge", _icon("threat"), details[1], "", Callable(), true])
	var weakest := _weakest()
	if danger_target != null:
		var title := "감시탑" if danger_target is WatchTower3D else _gate_name(danger_target.get_direction())
		out.append(["repairs", _icon("dock_build"), "%s 내구도 %d%%" % [title, roundi(100 * weakest)], "보기", _inspect_damage, false])
	return out


func _refresh_slats(battle: bool) -> void:
	var rows := _night_slats() if battle else _day_slats()
	var title := "남은 적  %d" % get_tree().get_nodes_in_group("enemies_3d").size() if battle else ("해 지기 전에" if elites_visible() else "오늘 할 일")
	fold.text = title
	slat_list.visible = not folded
	var key := str([battle, Style.night, rows.map(func(r): return [r[0], r[2], r[3], r[5], r.size()])])
	if key == _slat_key:
		return
	_slat_key = key
	report = null
	repairs = null
	# 전투 목록은 적이 죽을 때마다, 다음 습격까지 남은 시간 때문에 1초마다 바뀐다. 다 새로 만들면 20~40ms라
	# 이미 있는 줄은 글자와 그림만 바꾼다(2026-12-25). 낮 목록은 줄마다 누를 때 할 일이 달라 전처럼 새로 만든다.
	var kept := {}
	for child in slat_list.get_children():
		var tag: Array = child.get_meta("fight", [])
		if battle and not tag.is_empty() and tag[1] == Style.night and rows.any(func(r): return r[0] == tag[0]):
			kept[tag[0]] = child
		else:
			slat_list.remove_child(child)
			child.queue_free()
	for i in rows.size():
		var r: Array = rows[i]
		var b: Button = kept.get(r[0])
		if b != null:
			_fill_slat(b, r[1], r[2], r[3])
		else:
			b = _slat(slat_list, r[1], r[2], r[3], r[4], r[5])
			b.name = "Slat_" + str(r[0])
			if battle:
				b.set_meta("fight", [r[0], Style.night])
		slat_list.move_child(b, i)
		if r.size() > 6:
			_again_chip(b, r[6])
		if r[0] == "report":
			report = b
			b.tooltip_text = "\n".join(_tonight_preview())
		elif r[0] == "repairs":
			repairs = b
		if battle and not (r[4] as Callable).is_valid():
			b.mouse_filter = Control.MOUSE_FILTER_IGNORE


# ── 일꾼과 건물 ──────────────────────────────────────────────

func drop_worker(worker: WorkerData, site: Workplace3D) -> void:
	var failed: String = Shelf.move(worker, site)
	_event(failed if failed != "" else ("%s: %s" % [worker.display_name, "쉼터" if site == null else Shelf.title_of(site)]), failed != "")
	_refresh()


func fill_site(site: Workplace3D) -> void:
	_event(Shelf.fill(site), false)
	_refresh()


## 간판을 누르면 건물을 직접 누른 것과 같다.
func open_shop(node: Node3D) -> void:
	var selection := get_tree().get_first_node_in_group("world_selection_3d")
	var target := node.get_node_or_null("Interact") as Interactable3D
	if target == null:
		var found := node.find_children("*", "Interactable3D", true, false)
		target = found[0] if not found.is_empty() else null
	if target == null or selection == null or not selection.can_handle_world_click():
		return
	selected_squad = ""
	selection._set_selected(target)
	target.interact(selection)


# ── 마을 화면과 배치 화면 ────────────────────────────────────

func toggle_elites() -> void:
	_set_view(not elites_open)


func _set_view(post: bool) -> void:
	if elites_open == post or not post and UnitCommand3D.battle_on(get_tree()):
		return
	elites_open = post
	if selected_squad != "":
		close_context()
	_show_view(false)
	_refresh()


## 해가 지면 전장으로, 해가 뜨면 마을로.
func _turn_board(phase: int, _day: int) -> void:
	var night := phase == GameTime.Phase.NIGHT
	Style.set_night(night)
	selected_squad = ""
	_squad_row_key = ""
	_slat_key = ""
	if not night:
		_mark_dawn()
	elites_open = night or UnitCommand3D.battle_on(get_tree())
	tray_title.hide()
	_show_view.call_deferred(false)
	_refresh.call_deferred()


## 마을은 성벽 안이 다 들어오게, 배치는 포탈 길부터 광장까지 보이게 맞춘다.
func _show_view(now: bool) -> void:
	var camera := _camera_control()
	if camera == null or camera.is_focus_active() or camera.is_build_view():
		return
	var view := get_viewport_rect().size * WorldCoords3D.PX_TO_UNIT
	if elites_visible():
		# 낮에는 네 진지가 모두, 밤에는 싸움터(전방 목책~서문)만 크게.
		var battle := UnitCommand3D.battle_on(get_tree())
		camera._zoom_target = view.y / (210.0 if battle else 288.0)
		_glide = Vector3(-160 if battle else -133, 0, 2)
	else:
		camera._zoom_target = view.y / 195.0
		_glide = Vector3(-13, 0, 15)   # 왼쪽 판에 가리지 않게 마을을 오른쪽으로
	if now:
		camera.get_camera().size = view.y / camera._zoom_target
		camera.pan_camera(_glide - camera.position)
		_glide = Vector3.INF
	_glide_last = camera.position


func _process(delta: float) -> void:
	super(delta)
	var camera := _camera_control()
	if _glide == Vector3.INF or camera == null:
		return
	# 사람이 카메라를 잡으면 멈춘다.
	if panning or camera.is_focus_active() or camera.position.distance_to(_glide_last) > 0.5:
		_glide = Vector3.INF
		return
	var step: Vector3 = (_glide - camera.position) * clampf(delta / maxf(Engine.time_scale, 0.0001) * 5.0, 0.0, 1.0)
	camera.pan_camera(step)
	if camera.position.distance_to(_glide_last) < 0.02:
		_glide = Vector3.INF
	_glide_last = camera.position


## 지도 위 표지를 보여도 되는 때(던전·전경·건설 화면이 아닐 때).
func world_view_ready() -> bool:
	var camera := _camera_control()
	return camera != null and not camera.is_focus_active() and get_viewport().get_camera_3d() == camera.get_camera() and not _building()


func _building() -> bool:
	var placement := get_tree().get_first_node_in_group("building_placement")
	var builder := _town_builder()
	return placement != null and placement.is_active() or builder != null and builder.is_active()


## 판이 가리는 자리인지.
func covered(rect: Rect2) -> bool:
	for panel in [top, resource_panel, checklist, plaque, elite_panel, squad_row, context_panel, shelf, tray, build_button, command_tray, unit_panel, dock, flip]:
		if panel.visible and panel.get_global_rect().intersects(rect):
			return true
	return false


# ── 오른쪽 창: 고른 부대 ─────────────────────────────────────

func _building_selected(target: Node) -> void:
	selected_squad = ""
	super(target)


func select_structure(node: Node3D) -> void:
	selected_squad = ""
	super(node)


func _select_slot(index: int) -> void:
	selected_squad = ""
	super(index)


func close_context() -> void:
	selected_squad = ""
	super()


func _context_signature() -> String:
	var sr := _squads()
	var q: Dictionary = sr.get_squad(selected_squad) if sr != null and selected_squad != "" else {}
	return super() + str([selected_squad, q.get("elite_id", ""), q.get("soldiers", 0), q.get("post", "")])


func _refresh_context() -> void:
	super()
	var sr := _squads()
	if sr == null or selected_squad == "" or selected_id != "" or selected_building != null:
		return
	var q: Dictionary = sr.get_squad(selected_squad)
	if q.is_empty():
		selected_squad = ""
		return
	context_panel.visible = true
	var leader: MercenaryData = roster.get_mercenary(q.elite_id) if q.elite_id != "" else null
	_window_header(_squad_title(q, _squad_index(q.id)), "병사 %d / %d, %s" % [int(q.soldiers), sr.squad_size(), DefensePosts3D.name_of(DefensePosts3D.post_of_squad(q))], Style.portrait(_look_of(q.elite_id)) if leader != null else null)
	if leader != null:
		var bonus: Dictionary = sr.leader_bonus(q)
		_say("%s  %s %s, 레벨 %d" % [leader.display_name, MercCandidates.GRADE_NAMES.get(str(leader.get_meta("grade", "common")), ""), leader.get_class_name_ko(), leader.level], context, 14)
		_say("병사 체력 +%d%%, 공격 +%d" % [roundi((float(bonus.hp_mult) - 1.0) * 100), int(bonus.attack)], context, 13, Style.GOOD)
	else:
		_say("부대장이 서면 병사가 강해진다", context, 13, Style.TORCH)
	var stats: Dictionary = sr.soldier_stats_for(q)
	var men := _squad_men(sr, q, false)
	var arms := _row(context)
	for entry in [["창병", men[0], 1.0], ["궁수", men[1], SquadRoster3D.ARCHER_HP_MULT]]:
		var cell := _panel(arms)
		cell.add_theme_stylebox_override("panel", Style.flat(Color(0, 0, 0, 0.2), 7 * k))
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var lines := _column(cell)
		lines.add_theme_constant_override("separation", 0)
		_say("%s %d" % [entry[0], entry[1]], lines, 14, Style.BONE, true)
		_say("체력 %d, 공격 %d" % [roundi(float(stats.max_hp) * entry[2]), int(stats.attack_damage)], lines, 12)
	squad_window.leader_picker(sr, q, context)
	_flat("부대 편성 창 (U)", context, toggle_squad_window).alignment = HORIZONTAL_ALIGNMENT_LEFT
	_say("깃발을 누르거나 휘장을 끌어 놓으면 그곳을 맡습니다", context, 12, Color("ffd9a0")).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


# ── 새로 고침과 배치 ─────────────────────────────────────────

func _refresh() -> void:
	super()
	if not _ready_done:
		return
	var battle := UnitCommand3D.battle_on(get_tree())
	var night := GameTime.get_phase() == GameTime.Phase.NIGHT
	if battle:
		elites_open = true
	elif _fought and not night:   # 아침까지 남은 적을 다 물리치면 마을로 돌아온다
		elites_open = false
		_show_view.call_deferred(false)
	_fought = battle
	if battle or context_panel.visible:   # 오른쪽 정보 창과 건설판은 한 번에 하나만
		build_open = false
	var left := maxf(0.0, GameTime.get_phase_duration() - GameTime.get_phase_elapsed())
	date_label.text = "%d일차" % GameTime.get_day_number()
	time_label.text = "%s 때까지 %d:%02d" % ["해 뜰" if night else "해 질", int(left) / 60, int(left) % 60]
	var ghosts := DeathLedger.get_pending_records().size()
	graves.text = "%d 돌아올 망령" % ghosts if ghosts > 0 else "기록 %d" % DeathLedger.get_death_count()
	var foes := get_tree().get_nodes_in_group("enemies_3d")
	dial.set_state(night, GameTime.get_phase_progress(), ghosts, foes.size(), foes.any(func(e): return e.get_meta("tier", "") == "boss"))
	for id in gain_labels:
		var gain: int = _dawn_stock[id][1]
		gain_labels[id].text = "+%d" % gain
		gain_labels[id].visible = gain > 0 and not night
	worker_label.text = "%d / %d" % [WorkerRoster.get_count(), SquadCapacity.house_count(get_tree()) * SquadCapacity.RESIDENTS_PER_HOUSE]
	var days := _food_days()
	food_label.text = "%d일치" % days if days < 99 else "넉넉함"
	food_label.add_theme_color_override("font_color", Style.BAD if days < 2 else Style.BONE)
	flip_post.text = "전투" if battle else "배치"
	flip_town.disabled = battle
	for entry in [[flip_town, not elites_visible()], [flip_post, elites_visible()]]:
		if entry[0].get_meta("on", []) != [entry[1], night]:
			entry[0].set_meta("on", [entry[1], night])
			_dress(entry[0], Style.flat(Style.tone("b"), 6 * k, Style.tone("d"), roundi(3 * k)) if entry[1] else Style.wood(6 * k, 3 * k), 18, true, Style.DARK_TEXT if entry[1] else Style.BONE, Style.DARK_TEXT if entry[1] else Style.TORCH)
	_refresh_tray()
	_refresh_slats(battle)
	shelf.refresh()
	tags.refresh()
	if is_instance_valid(preview):
		preview.sync(not battle and elites_visible())
	_layout()


func _layout() -> void:
	if not _ready_done:
		return
	var view := get_viewport_rect().size
	var battle := UnitCommand3D.battle_on(get_tree())
	var post := elites_visible()
	var side := SIDE * k
	var floor_y := view.y - 16 * k
	var gap := 10 * k
	# 왼쪽 위
	top.size = Vector2.ZERO
	top.position = Vector2(side, 0)
	resource_panel.size = Vector2.ZERO
	resource_panel.position = Vector2(side + 6 * k, dial.custom_minimum_size.y + 4 * k)
	checklist.size = Vector2.ZERO
	checklist.position = Vector2(side + 6 * k, resource_panel.position.y + resource_panel.size.y + 15 * k)
	var left_bottom := checklist.position.y + checklist.get_combined_minimum_size().y
	gate_summary.visible = battle and not gate_summary.text.is_empty()
	gate_summary.size = Vector2(330 * k * LEFT, 0)
	gate_summary.position = Vector2(checklist.position.x, left_bottom + gap)
	gate_panel.visible = gate_summary.visible and gates_open and gate_list.get_child_count() > 0
	gate_panel.size = Vector2(256, 0)
	gate_panel.position = Vector2(gate_summary.position.x + 330 * k * LEFT + gap, checklist.position.y)
	gate_panel.z_index = 5
	# 오른쪽 아래
	dock.size = Vector2.ZERO
	dock.position = Vector2(view.x - side - dock.size.x, floor_y - dock.size.y)
	flip.size = Vector2(dock.size.x, 0)
	flip.position = Vector2(dock.position.x, dock.position.y - flip.size.y - 8 * k)
	for b in [flip_town, flip_post]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var right_bottom := flip.position.y - gap
	var overview := hud.get_parent().get_node_or_null("VillageOverview3D")
	if overview != null:
		var x := view.x - side
		for b in [overview._enter, overview._battle]:
			b.size = Vector2.ZERO
			x -= b.size.x
			b.position = Vector2(x, right_bottom - b.size.y)
			x -= 6 * k
		right_bottom -= overview._enter.size.y + gap
	if open_menu != null:
		open_menu.size = Vector2.ZERO
		open_menu.position = Vector2(view.x - side - open_menu.size.x, dock.position.y - open_menu.size.y - 4 * k)
	# 오른쪽 위
	plaque.visible = not post
	plaque.size = Vector2.ZERO
	plaque.position = Vector2(view.x - side - plaque.size.x, 0)
	elite_panel.visible = post
	elite_panel.size = Vector2.ZERO
	elite_panel.position = Vector2(view.x - side - elite_panel.size.x, 0)
	squad_row.visible = post
	squad_row.size = Vector2.ZERO
	squad_row.position = Vector2(view.x - side - 12 * k - squad_row.size.x, elite_panel.size.y + 5 * k)
	var ceiling := 12 * k + (plaque.size.y if not post else elite_panel.size.y + (squad_row.size.y if squad_row.get_child_count() > 0 else 0.0))
	map.visible = GameSettings.show_minimap
	map.size = Vector2(196, 144)
	map.position = Vector2(view.x - side - map.size.x, right_bottom - map.size.y)
	scroll.custom_minimum_size.y = minf(context.get_combined_minimum_size().y, maxf(90, right_bottom - ceiling - 40 * k))
	context_panel.size = Vector2(minf(maxf(RIGHT_W, 336 * k), 420), 0)
	_position_window(context_panel, Vector2(view.x - side - context_panel.size.x, ceiling), ceiling if not context_panel.has_meta("pc_position") else 0.0, right_bottom)
	if map.visible and context_panel.visible and context_panel.get_rect().intersects(map.get_rect()):
		map.position = Vector2(context_panel.position.x - map.size.x - gap, map.position.y)
		if map.position.y < squad_row.position.y + squad_row.size.y and post:
			map.position.y = squad_row.position.y + squad_row.size.y + gap
	# 가운데 아래
	unit_panel.visible = unit_panel.visible and battle
	unit_panel.size = Vector2(396 * k, 0)
	unit_panel.position = Vector2((view.x - unit_panel.size.x) / 2, floor_y - unit_panel.size.y)
	command_tray.visible = battle and not unit_panel.visible
	elite_commands.visible = command_tray.visible
	command_tray.size = Vector2.ZERO
	command_tray.position = Vector2((view.x - command_tray.size.x) / 2, floor_y - command_tray.size.y)
	shelf.visible = not post and not _building()
	shelf.size = Vector2.ZERO
	shelf.position = Vector2(side + 4 * k, floor_y - shelf.size.y)
	tray.visible = build_open and not _building()
	tray.size = Vector2.ZERO
	build_button.visible = not battle and not _building()
	build_button.text = "건설 닫기 (B)" if tray.visible else "건설 (B)"
	build_button.size = Vector2.ZERO
	var tray_top := floor_y - tray.size.y
	# 건설판은 가운데. 일터가 많거나 할 일 목록이 길면 오른쪽으로 비켜선다
	var from := shelf.position.x + shelf.size.x + gap if shelf.visible else side
	if tray.visible and left_bottom > tray_top:
		from = maxf(from, checklist.position.x + checklist.size.x + gap)
	var wide := tray.size.x if tray.visible else build_button.size.x
	var middle := clampf((view.x - wide) / 2, from, maxf(from, dock.position.x - wide - gap))
	tray.position = Vector2(middle, tray_top)
	build_button.position = Vector2(middle + (wide - build_button.size.x) / 2, (tray_top - 4 * k if tray.visible else floor_y) - build_button.size.y)
	var base: Control = unit_panel if unit_panel.visible else (command_tray if battle else build_button)
	tray_title.visible = battle and not unit_panel.visible
	tray_title.text = "모두에게 명령"
	tray_title.size = Vector2.ZERO
	tray_title.position = Vector2(base.position.x + (base.size.x - tray_title.size.x) / 2, base.position.y - tray_title.size.y - 2 * k)
	events.size = Vector2(minf(620 * k, view.x - 2 * side), 0)
	events.position = Vector2((view.x - events.size.x) / 2, (tray_title.position.y if tray_title.visible else base.position.y) - events.get_combined_minimum_size().y - gap)
	squad_window.fit()
	core_alert.position = Vector2((view.x - 600) / 2, 120)
	core_alert.size = Vector2(600, 0)


func _position_window(window: Control, origin: Vector2, ceiling: float, bottom: float) -> void:
	var desired: Vector2 = window.get_meta("pc_position", origin)
	var limit := Vector2(get_viewport_rect().size.x - 8, bottom) - window.size
	window.position = desired.clamp(Vector2(8, ceiling), limit.max(Vector2(8, ceiling)))

func _window_header(title: String, subtitle: String, portrait: Texture2D) -> void:
	if selected_id != "":
		portrait = Style.portrait(_look_of(selected_id))
	super(title, subtitle, portrait)
	for image in context_title.get_parent().get_parent().find_children("*", "TextureRect", true, false):
		if portrait.get_width() >= 100:
			image.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			image.custom_minimum_size = Vector2(48, 48) * k
	context_title.get_parent().get_child(1).add_theme_font_size_override("font_size", fs(13))
	context_title.add_theme_font_override("font", Style.head())
	context_title.add_theme_font_size_override("font_size", fs(19))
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
		_glide = Vector3.INF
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
	if build_open and event.is_action_pressed("ui_cancel") and not _building() and not _window_open():
		toggle_build()
		get_viewport().set_input_as_handled()
		return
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
