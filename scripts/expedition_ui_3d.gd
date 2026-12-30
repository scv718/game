extends CanvasLayer
class_name ExpeditionUI3D

## 던전 원정 창 (2026-11-23, 시안 D:/game-art/dungeon_ui_20261123/dungeon_ui_mock.png).
## ① 원정 준비: 대기 용병 → 앞줄·뒷줄(최대 4명), 음식 1·포션 2칸, 철수 규칙, 해 질 녘까지 노드 수.
## ② 던전 지도: 갈래 길(다음 한 칸까지만 종류가 보임), 해 질 녘 막대, 원정대 체력, 들고 있는 전리품, 지금 귀환.
## ③ 노드 진행: 체력 막대·전투 기록·얻은 것 → "계속 들어갈까요?" 계속 / 귀환.
## ④ 결과: 귀환·늦은 귀환·전멸 요약과 밤 패널티.
## 원정 중 및 귀환 결과 알림은 마을 할 일에 한 줄로 넣는다.
## 열기: P키(dungeon_prep), 원정대 회관 클릭(ServiceInteractable3D → group "expedition_ui").

const ItemIcons := preload("res://scripts/item_icons.gd")
const BattleStage := preload("res://scripts/dungeon_battle_stage.gd")

const GOLD := Color("c1af87")
const GOLD2 := Color("c1af87")
const TEXT := Color("deded4")
const MUTED := Color("a1a99e")
const PANEL := Color("1b1e1d")
const PANEL2 := Color("1b1e1d")
const CARD := Color("1b1e1d")
const EDGE := Color("49504a")
const LINE := Color("2f3531")
const RED := Color("cc8a7e")
const GREEN := Color("8ea578")
const VIOLET := Color("9d7cf0")

const MIN_WINDOW := Vector2(1072, 624)
const MAX_WINDOW := Vector2(1256, 744)
const Kit := preload("res://scripts/window_kit.gd")
const BOSS_SIZE := 62.0

const FOOD_NAMES := {
	"berry": "산딸기", "apple": "사과", "carrot": "당근", "stew": "스튜", "crop": "곡물", "meat": "고기",
	"meal_cooked_meat": "구운 고기", "meal_hearty_stew": "든든한 스튜", "meal_carrot_soup": "당근 수프",
	"meal_apple_pie": "사과 파이", "meal_mooncap_stew": "달빛버섯 스튜",
}
const PLACE_NAMES := ["무너진 회랑", "이끼 낀 계단", "부서진 납골실", "물이 고인 방", "기울어진 주랑", "검게 탄 서고", "갈라진 제단", "좁은 배수로", "녹슨 철문", "잊힌 경비실"]

enum View { PREP, MAP, NODE, RESULT }

var _view: View = View.PREP
var _is_open := false
var _root: Control
var _studio := preload("res://scripts/facility_stage_3d.gd").new()
var _corner: Array
var _backdrop: ColorRect
var _window: PanelContainer
var _title: Label
var _subtitle: Label
var _auto_button: Button
var _body: Control
var _rules_expanded := false
## 매 프레임 바뀌는 값(타이머·막대·기록)만 고친다. 구조가 바뀌면(changed) 다시 그린다.
var _live: Dictionary = {}
var _map_canvas: Control
var _node_buttons: Dictionary = {}
var _hover_node := -1
var _result_seen := true
var _site_id := ""
var _dirty := false
var _status_text := ""
## 이번 원정의 전투 모델: 읽는 중인 경로와, 원정이 끝날 때까지 들고 있는 리소스.
var _warming: Array = []
var _models: Array = []


func _exp() -> Node:
	return get_node_or_null("/root/DungeonExpedition")


func _ready() -> void:
	layer = 12
	add_to_group("expedition_ui")
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	var e := _exp()
	if e != null:
		e.changed.connect(_mark_dirty)
		e.expedition_ended.connect(_on_ended)
		e.node_started.connect(_on_node_started)
	var exploration := get_node_or_null("/root/ExplorationManager")
	if exploration != null:
		exploration.region_discovered.connect(func(_id: String):
			if _is_open and _view == View.PREP and _site_id.is_empty():
				_mark_dirty())
	close()


func _on_node_started(_id: int) -> void:
	if _is_open:
		_set_view(View.NODE)


func _mark_dirty() -> void:
	_dirty = true


# ── 열기·닫기 ────────────────────────────────────────────────

func _input(event: InputEvent) -> void:
	# 닫는 키가 뒤쪽의 건설판이나 설정 창까지 열고 닫지 않도록 한다.
	if _is_open and (event.is_action_pressed("dungeon_prep") or event.is_action_pressed("ui_cancel")):
		close()
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not _is_open and event.is_action_pressed("dungeon_prep"):
		var hud := get_tree().get_first_node_in_group("command_hud_3d")
		if hud != null and (hud._modal_open() or hud.squad_window.visible):
			return
		open()
		get_viewport().set_input_as_handled()


func toggle() -> void:
	if _is_open:
		close()
	else:
		open()


func open() -> void:
	_is_open = true
	_backdrop.visible = true
	_window.visible = true
	_fit_window()
	_set_view(_default_view())


func close() -> void:
	_is_open = false
	_backdrop.visible = false
	_window.visible = false
	_studio.dismiss()
	_clear_view()


func is_open() -> bool:
	return _is_open


func current_view() -> int:
	return _view


func _default_view() -> View:
	var e := _exp()
	if e == null:
		return View.PREP
	if not _result_seen and not e.last_summary.is_empty():
		return View.RESULT
	match e.state:
		e.State.IN_NODE, e.State.NODE_DONE:
			return View.NODE
		e.State.IDLE:
			return View.PREP
	return View.MAP


func _set_view(view: View) -> void:
	_view = view
	if view == View.RESULT:
		_result_seen = true
	_rebuild()


func _on_ended(_summary: Dictionary) -> void:
	_result_seen = false
	_warming.clear()
	_models.clear()
	if _is_open:
		_set_view(View.RESULT)


## 원정 중이면 전투 모델을 뒤에서 하나씩 읽는다.
func _warm_models() -> void:
	var e := _exp()
	if e == null or not e.is_active():
		return
	if _models.is_empty() and _warming.is_empty():
		_warming = BattleStage.model_paths(e.party_ids().map(func(id): return MercSprite3D.look_for(id)))
		if not _warming.is_empty():
			ResourceLoader.load_threaded_request(_warming[0])
	if _warming.is_empty() or ResourceLoader.load_threaded_get_status(_warming[0]) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return
	_models.append(ResourceLoader.load_threaded_get(_warming.pop_front()))
	if not _warming.is_empty():
		ResourceLoader.load_threaded_request(_warming[0])


func _process(delta: float) -> void:
	_warm_models()
	if _is_open and _view == View.PREP and not _dirty and _live.has("availability"):
		# 잔류 적이 있으면 낮으로 바뀐 뒤에도 교전이 계속된다. 실제 편성 조건이 바뀔 때만 다시 그린다.
		_live.next_check -= delta
		if _live.next_check <= 0.0:
			_live.next_check = 0.15
			_dirty = _live.availability != _availability(_exp())
	if _dirty:
		_dirty = false
		if _is_open:
			# 원정 단계가 바뀌면 그에 맞는 화면으로 옮긴다(결과 화면은 그대로 둔다).
			if _view != View.RESULT and _view != View.PREP:
				_view = _default_view()
			elif _view == View.PREP and _exp() != null and _exp().is_active():
				_view = View.MAP
			_rebuild()
	_update_live()


# ── 뼈대 ─────────────────────────────────────────────────────

static func _box(fill: Color, edge: Color, margin: int = 8, width: int = 1) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fill
	s.border_color = edge
	s.set_border_width_all(width)
	s.set_content_margin_all(margin)
	return s


func _build() -> void:
	_root = Control.new()
	_root.name = "ExpeditionRoot"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = preload("res://scripts/command_theme.gd").create()
	add_child(_root)
	_backdrop = ColorRect.new()
	_backdrop.color = Color(0.03, 0.02, 0.06, 0.55)
	_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(_backdrop)
	_backdrop.add_child(_studio)
	_corner = Kit.signboard(_backdrop, "원정대 회관", "정찰과 원정 준비")
	_corner[0].set_meta("own_theme", true)

	_window = PanelContainer.new()
	_window.name = "Window"
	_window.add_theme_stylebox_override("panel", _box(PANEL, EDGE, 0))
	_root.add_child(_window)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	_window.add_child(col)
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", _box(Color("272c29"), EDGE, 10))
	col.add_child(bar)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	bar.add_child(head)
	_title = _label("", head, 19, GOLD2)
	_subtitle = _label("", head, 14, MUTED)
	_subtitle.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_subtitle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_subtitle.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_auto_button = _button("자동 원정", head)
	_auto_button.name = "AutoExplore"
	_auto_button.tooltip_text = "켜면 갈림길과 전투 결과에서 잠시 기다린 뒤 원정대가 다음 행동을 고릅니다."
	_auto_button.pressed.connect(func():
		var expedition := _exp()
		if expedition != null:
			expedition.set_auto_explore(not expedition.auto_explore)
			_update_live())
	var x := _button("닫기", head)
	x.name = "CloseExpedition"
	x.tooltip_text = "닫기 (Esc)"
	x.custom_minimum_size = Vector2(64, 32)
	x.pressed.connect(close)
	var pad := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		pad.add_theme_constant_override("margin_" + side, 16 if side != "top" else 12)
	pad.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(pad)
	_body = Control.new()
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad.add_child(_body)
	_root.resized.connect(_fit_window)
	_fit_window()


func _fit_window() -> void:
	if _is_open and _view == View.PREP:
		_fit_hall()
		return
	_corner[0].hide()
	_studio.dismiss()
	_window.theme = null
	_window.custom_minimum_size = Vector2.ZERO
	_window.add_theme_stylebox_override("panel", _box(PANEL, EDGE, 0))
	var available := _root.size - Vector2(24, 24)
	if available.x <= 0.0 or available.y <= 0.0:
		return
	# 일반 창에서는 글자 크기를 먼저 지키고, 큰 화면에서는 정보와 무대를 함께 키운다.
	var min_size: Vector2 = _live.get("compact", MIN_WINDOW)
	var factor := minf(available.x / min_size.x, available.y / min_size.y)
	var preferred := clampf(minf(_root.size.x / 1400.0, _root.size.y / 810.0), 1.0, 2.4)
	var zoom := minf(preferred, factor)
	_window.scale = Vector2.ONE * zoom
	_window.size = min_size if _live.has("compact") else (available / zoom - Vector2(44, 22)).clamp(MIN_WINDOW, MAX_WINDOW).floor()
	_window.position = ((_root.size - _window.size * zoom) * 0.5).round()


func hud_notice() -> String:
	var e := _exp()
	if e == null:
		return ""
	if not e.is_active():
		return "" if _result_seen else "원정대 귀환 · 결과"
	match e.state:
		e.State.OUTBOUND:
			return "원정대 이동 중"
		e.State.CHOOSING:
			return "원정 · 다음 길 선택" if not e.auto_explore else "원정 · 자동 탐색 중"
		e.State.IN_NODE:
			return "원정 %d층 · %s" % [e.current_layer() + 1, DungeonNodeMap.TYPE_NAMES.get(e.map.node_type(e.current_node), "진행 중")]
		e.State.NODE_DONE:
			return "원정 · 탐색 결과"
		e.State.RETURNING:
			return "원정대 귀환 중"
		e.State.LATE:
			return "원정대 귀환 지연"
	return ""

# ── 작은 부품 ────────────────────────────────────────────────

func _label(text: String, parent: Node, size: int = 14, color: Color = TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	parent.add_child(l)
	return l

func _fitted_name(value: String, parent: Node, color := TEXT) -> Label:
	var label := _label(value, parent, 14, color)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.tooltip_text = value
	return label


func _scroll(parent: Control, id: String) -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.name = id
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(scroll)
	return scroll




func _button(text: String, parent: Node, kind: String = "") -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	match kind:
		"gold":
			b.add_theme_stylebox_override("normal", _box(Color("3a3a2f"), GOLD, 8))
			b.add_theme_stylebox_override("hover", _box(Color("403f33"), GOLD2, 8))
			b.add_theme_color_override("font_color", Color("c1af87"))
		"red":
			b.add_theme_stylebox_override("normal", _box(Color("2c1a1a"), Color("7a3a33"), 8))
			b.add_theme_stylebox_override("hover", _box(Color("3a2020"), RED, 8))
			b.add_theme_color_override("font_color", Color("cc8a7e"))
	parent.add_child(b)
	return b


func _section(text: String, parent: Node) -> void:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	parent.add_child(v)
	_label(text, v, 14, GOLD)
	var line := ColorRect.new()
	line.color = LINE
	line.custom_minimum_size = Vector2(0, 1)
	v.add_child(line)


func _bar(parent: Node, ratio: float, color: Color, height: int = 8) -> ProgressBar:
	var b := ProgressBar.new()
	b.min_value = 0.0
	b.max_value = 1.0
	b.value = ratio
	b.show_percentage = false
	b.custom_minimum_size = Vector2(0, height)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.add_theme_stylebox_override("background", _box(Color("1f2321"), Color("49504a"), 0))
	b.add_theme_stylebox_override("fill", _box(color, color, 0, 0))
	parent.add_child(b)
	return b


func _tag(text: String, parent: Node, color: Color = MUTED, icon_id: String = "") -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _box(Color(0, 0, 0, 0), Color("49504a"), 3))
	parent.add_child(p)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 4)
	p.add_child(h)
	if icon_id != "" and ItemIcons.texture_for(icon_id) != null:
		ItemIcons.add_icon(h, icon_id, 16)
	_label(text, h, 12, color)
	return p


func _portrait(merc_id: String, parent: Node, size: int = 48) -> void:
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", _box(Color("272c29"), GOLD, 1))
	frame.custom_minimum_size = Vector2(size, size)
	parent.add_child(frame)
	var look := MercSprite3D.look_for(merc_id)
	var path := MercSprite3D.sheet_path(look)
	if path != "" and ResourceLoader.exists(path):
		var tex := AtlasTexture.new()
		tex.atlas = load(path)
		tex.region = MercSprite3D.portrait_region(tex.atlas)
		var rect := TextureRect.new()
		rect.texture = tex
		rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		frame.add_child(rect)


func _clear(node: Node) -> void:
	for c in node.get_children():
		node.remove_child(c)
		c.queue_free()


static func _clock(seconds: float) -> String:
	var s := maxi(0, ceili(seconds))
	return "%d:%02d" % [s / 60, s % 60]


func _merc(id: String) -> MercenaryData:
	var roster := get_node_or_null("/root/MercenaryRoster")
	return roster.get_mercenary(id) if roster != null else null


func _grade_tag(m: MercenaryData, parent: Node) -> void:
	var grade := str(m.get_meta("grade", "common"))
	_tag(str(MercCandidates.GRADE_NAMES.get(grade, "일반")), parent, Color(str(MercCandidates.GRADE_COLORS.get(grade, "c9c2b0"))))


func _clear_view() -> void:
	_clear(_body)
	_live.clear()
	_node_buttons.clear()
	_map_canvas = null
	_hover_node = -1


func _rebuild() -> void:
	_clear_view()
	match _view:
		View.PREP:
			_build_prep()
		View.MAP:
			_build_map()
		View.NODE:
			_build_node()
		View.RESULT:
			_build_result()
	_update_live()
	_fit_window()


## 준비 중에는 작전대와 안내판을 함께 보여 주고, 출발 뒤에는 기존 지도 영역을 복원한다.
func _fit_hall() -> void:
	if not _is_open:
		return
	var empty := _site_id == ""
	var viewport_size := get_viewport().get_visible_rect().size
	var k := Kit.scale_for(viewport_size)
	var inset := Vector2(28, 26) * k
	_corner[0].visible = true
	_corner[0].position = inset
	_corner[0].theme = Kit.theme(Kit.ROOM, k)
	_corner[0].size = Vector2.ZERO
	_window.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_window.scale = Vector2.ONE
	if empty:
		_window.theme = Kit.theme(Kit.ROOM, k)
		_window.custom_minimum_size = Vector2.ZERO
		Kit.hang(_window, k, 64 * k)
		_window.size = Vector2(minf(viewport_size.x - 2 * inset.x, maxf(438, 581 * k)), maxf(252, 311 * k))
	else:
		_window.theme = null
		_window.add_theme_stylebox_override("panel", _box(PANEL, EDGE, 0))
		_window.custom_minimum_size = Vector2.ZERO
		_window.size = (viewport_size - Vector2(340, 52)).clamp(MIN_WINDOW, MAX_WINDOW)
	var limit_x := viewport_size.x - 2.0 * inset.x
	if not empty and viewport_size.x >= 1280.0:
		limit_x = minf(limit_x, viewport_size.x - 340.0)
	var shrink := minf(1.0, minf(limit_x / _window.size.x, (viewport_size.y - 2 * inset.y) / _window.size.y))
	_window.scale = Vector2.ONE * shrink
	var free := viewport_size - _window.size * shrink
	_window.position = (free / 2.0).round()
	if empty or free.x > 313:
		_window.position.x = roundf(free.x - inset.x)
		_studio.present(&"expedition", _window.position.x)
	else:
		_corner[0].hide()
		_studio.dismiss()


func _fill(c: Control) -> void:
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	_body.add_child(c)


# ── ① 원정 준비 ──────────────────────────────────────────────

func _availability(e: Node) -> Dictionary:
	var reasons := {}
	var roster := get_node_or_null("/root/MercenaryRoster")
	if roster != null:
		for m in roster.get_alive():
			if not e.draft_has(m.id):
				reasons[m.id] = e.merc_block_reason(m.id)
	return reasons


func _build_prep() -> void:
	var e := _exp()
	var sites: Array = e.available_dungeons()
	if _site_id == "" or not _site_id in sites:
		_site_id = sites[0] if not sites.is_empty() else ""
	if _site_id == "":
		_build_no_site()
		return
	# begin_draft도 changed를 보낸다. 화면을 그릴 때마다 부르면 클릭 도중에 버튼이 교체된다.
	if e.draft.get("dungeon_id", "") != _site_id:
		e.begin_draft(_site_id)
	var dm := get_node_or_null("/root/DungeonManager")
	var tier: int = e.dungeon_tier(_site_id)
	_title.text = "원정 준비 · %s" % e.dungeon_name(_site_id)
	_subtitle.text = "위험도 %d  ·  %d층에 보스" % [tier + 1, DungeonNodeMap.LAYERS]
	var root := HBoxContainer.new()
	root.add_theme_constant_override("separation", 18)
	_fill(root)

	# 왼쪽: 던전 고르기 + 대기 용병 + 규칙
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(336, 0)
	left.add_theme_constant_override("separation", 8)
	root.add_child(left)
	if sites.size() > 1:
		var destinations := OptionButton.new()
		destinations.name = "Destination"
		destinations.fit_to_longest_item = false
		left.add_child(destinations)
		for id in sites:
			var cleared: bool = dm != null and dm.cleared_today(id)
			destinations.add_item(e.dungeon_name(id) + ("  ·  오늘 정복" if cleared else ""))
		destinations.select(sites.find(_site_id))
		destinations.item_selected.connect(func(index: int): _pick_site(sites[index]))
	_section("대기 용병", left)
	var scroll := _scroll(left, "AvailableMercs")
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	scroll.add_child(list)
	var available := _availability(e)
	_live["availability"] = available
	_live["next_check"] = 0.15
	var shown := available.size()
	for id in available:
		_idle_card(_merc(id), list, available[id])
	if shown == 0:
		_label("편성할 수 있는 용병이 없습니다.", list, 12, MUTED)
	var warning := _label("쓰러진 용병은 영구 사망합니다.\n늦게 귀환하면 룬 외 전리품의 절반을 잃습니다.", left, 13, Color("f0b7a2"))
	warning.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var detail := _button("", left)
	detail.name = "ExpeditionRules"
	var rules := _label("전투 후에도 잃은 체력은 유지됩니다. 아침마다 30%%를 회복하며 치료소에서 더 빨리 낫습니다.\n%d곳을 넘기면 한 곳마다 밤 공격·이동 속도가 %d%%씩 감소합니다. 목욕탕에서 피로를 풀 수 있습니다.\n늦은 원정대는 밤이 시작된 뒤 %d초에 합류합니다." % [e.FATIGUE_FREE, roundi(e.FATIGUE_STEP * 100), int(e.LATE_DELAY)], left, 13, MUTED)
	rules.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var show_rules := func():
		detail.text = "원정 규칙 접기" if _rules_expanded else "부상·피로·귀환 규칙 보기"
		rules.visible = _rules_expanded
	show_rules.call()
	detail.pressed.connect(func():
		_rules_expanded = not _rules_expanded
		show_rules.call())

	# 오른쪽: 원정대 진형 + 보급 + 철수 규칙 + 예상 + 출정
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 8)
	root.add_child(right)
	_section("원정대  %d / %d" % [e.draft_members().size(), e.MAX_PARTY], right)
	var formation := _scroll(right, "Formation")
	var rows := HBoxContainer.new()
	rows.add_theme_constant_override("separation", 12)
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	formation.add_child(rows)
	for front in [true, false]:
		var colv := VBoxContainer.new()
		colv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		colv.add_theme_constant_override("separation", 6)
		rows.add_child(colv)
		_label("앞줄  ·  먼저 공격받음" if front else "뒷줄  ·  앞줄 뒤에서 지원", colv, 13, MUTED)
		var members: Array = e.draft_members().filter(func(x): return bool(x.front) == front)
		for x in members:
			_party_card(x, colv)
		if members.is_empty():
			var empty := PanelContainer.new()
			empty.add_theme_stylebox_override("panel", _box(Color("1b1e1d"), Color("2f3531"), 10))
			empty.custom_minimum_size = Vector2(0, 84)
			colv.add_child(empty)
			var hint := _label("비어 있음", empty, 13, MUTED)
			hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label("보급 칸을 눌러 음식 1개와 포션 2개를 고르세요. 포션은 자동으로 사용합니다.", right, 13, MUTED).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var rule_row := HBoxContainer.new()
	rule_row.add_theme_constant_override("separation", 12)
	right.add_child(rule_row)
	_label("자동 귀환", rule_row, 14, GOLD)
	var ratio: float = e.retreat_ratio
	var rule := _button("합산 체력 %d%% 이하" % roundi(ratio * 100) if ratio > 0.0 else "끔", rule_row)
	rule.name = "RetreatRule"
	rule.tooltip_text = "눌러서 기준을 바꿉니다. 원정대 전체의 남은 체력 비율을 기준으로 합니다."
	rule.pressed.connect(func():
		var options: Array = e.RETREAT_CHOICES
		var i := options.find(e.retreat_ratio)
		e.set_retreat_ratio(options[(i + 1) % options.size()]))
	var est := HBoxContainer.new()
	est.add_theme_constant_override("separation", 18)
	right.add_child(est)
	_label("왕복 %d초  ·  탐색 1회 약 %d초" % [int(e.TRAVEL * 2), int(e.NODE_TIME)], est, 14)
	_live["fit"] = _label("", est, 14, GOLD2)
	var foot := HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_END
	right.add_child(foot)
	var status := _label("", foot, 13, Color("cc8a7e"))
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_live["status"] = status
	var go := _button("출정", foot, "gold")
	go.name = "Depart"
	go.custom_minimum_size = Vector2(150, 44)
	go.add_theme_font_size_override("font_size", 17)
	go.pressed.connect(func():
		var reason: String = e.depart()
		if reason == "":
			_set_view(View.MAP)
		else:
			status.text = reason)
	_live["go"] = go


func _pick_site(id: String) -> void:
	_site_id = id
	_rebuild()


func _build_no_site() -> void:
	_title.text = "원정 준비"
	_subtitle.text = ""
	_live["compact"] = Vector2(600, 222)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	_fill(v)
	var exploration := get_node_or_null("/root/ExplorationManager")
	var scouting: bool = exploration != null and exploration.is_exploring(exploration.RUINS_REGION)
	var msg := _label("북동쪽 폐허 정찰 중" if scouting else "북동쪽 폐허를 정찰하면 원정을 떠날 수 있습니다.", v, 16)
	msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_theme_constant_override("separation", 20)
	if scouting:
		_live["scouting"] = msg
		_live["scout_progress"] = _bar(v, 0, GOLD)
	elif exploration != null:
		var b := _button("폐허 정찰 시작", v, "gold")
		b.name = "ScoutRuins"
		b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		b.disabled = not exploration.can_start_exploration(exploration.RUINS_REGION)
		b.pressed.connect(func():
			exploration.start_exploration(exploration.RUINS_REGION)
			_rebuild())


func _idle_card(m: MercenaryData, parent: Node, block: String) -> void:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 88 if block != "" else 72)
	b.add_theme_stylebox_override("normal", _box(CARD, LINE, 8))
	b.add_theme_stylebox_override("hover", _box(Color("272c29"), GOLD, 8))
	b.add_theme_stylebox_override("disabled", _box(Color("1b1e1d"), Color("272c29"), 8))
	b.disabled = block != ""
	b.tooltip_text = "%s · %s" % [m.display_name, block if block != "" else "눌러서 원정대에 편성"]
	parent.add_child(b)
	var h := HBoxContainer.new()
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.set_anchors_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 8
	h.offset_top = 8
	h.offset_right = -8
	h.offset_bottom = -8
	b.add_child(h)
	_portrait(m.id, h, 50)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 3)
	h.add_child(v)
	var line := HBoxContainer.new()
	v.add_child(line)
	_fitted_name(m.display_name, line, TEXT if block == "" else MUTED)
	_tag(m.get_class_name_ko(), line)
	_grade_tag(m, line)
	var wounded := MercCare3D.is_wounded(m)
	_label("Lv.%d · 체력 %d/%d · 공격 %d%s" % [m.level, MercCare3D.hp(m), m.max_hp, m.attack_damage, " · 부상" if wounded else ""], v, 12, GOLD if wounded and block == "" else MUTED)
	if wounded:
		_bar(v, MercCare3D.hp_ratio(m), GREEN if MercCare3D.hp_ratio(m) > 0.5 else Color("d9a441"), 4)
	if block != "":
		_label(block, v, 12, RED).text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	for c in _all_children(h):
		if c is Control:
			c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var id := m.id
	b.pressed.connect(func():
		var reason: String = _exp().draft_add(id)
		if reason != "" and _live.has("status"):
			_live["status"].text = reason)


func _all_children(node: Node) -> Array:
	var out: Array = []
	for c in node.get_children():
		out.append(c)
		out.append_array(_all_children(c))
	return out


func _party_card(x: Dictionary, parent: Node) -> void:
	var e := _exp()
	var m := _merc(str(x.id))
	if m == null:
		return
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _box(CARD, LINE, 8))
	parent.add_child(p)
	var h := HBoxContainer.new()
	p.add_child(h)
	_portrait(m.id, h, 44)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 4)
	h.add_child(v)
	var line := HBoxContainer.new()
	v.add_child(line)
	_fitted_name(m.display_name, line)
	_label(m.get_class_name_ko(), line, 12, MUTED)
	var slots := HBoxContainer.new()
	slots.add_theme_constant_override("separation", 4)
	v.add_child(slots)
	var id := str(x.id)
	var food := str(x.food)
	var meals := preload("res://scripts/meal_catalog.gd")
	var info := "음식 · 첫 전투에 적용"
	if meals.is_meal(food):
		info = meals.meal_name(food) + " · " + meals.describe(food)
	elif not food.is_empty():
		info = str(FOOD_NAMES.get(food, food))
	var fb := _slot(slots, food, "음식", info)
	if food.is_empty() and not e.available_foods().any(func(item): return e.food_stock(item) > e.draft_use(item)):
		fb.disabled = true
		fb.tooltip_text = "더 배정할 음식이 없습니다."
	fb.pressed.connect(func(): e.draft_cycle_food(id))
	var pots: Array = x.potions
	for i in e.POTION_SLOTS:
		var pid := str(pots[i]) if i < pots.size() else ""
		var data := PotionData.get_definition(pid)
		var pb := _slot(slots, pid, "포션", data.display_name if data != null else "치유는 체력 30% 이하, 힘과 철갑은 전투 시작 시 사용합니다.")
		if pid.is_empty() and not e.available_potions().any(func(item): return e.potion_stock(item) > e.draft_use(item)):
			pb.disabled = true
			pb.tooltip_text = "더 배정할 포션이 없습니다."
		var slot_i: int = i
		pb.pressed.connect(func(): e.draft_cycle_potion(id, slot_i))
	var side := VBoxContainer.new()
	side.add_theme_constant_override("separation", 4)
	h.add_child(side)
	var row_b := _button("뒷줄로" if x.front else "앞줄로", side)
	row_b.add_theme_font_size_override("font_size", 13)
	row_b.pressed.connect(func(): e.draft_toggle_row(id))
	var out_b := _button("빼기", side)
	out_b.add_theme_font_size_override("font_size", 13)
	out_b.pressed.connect(func(): e.draft_remove(id))


func _slot(parent: Node, item_id: String, empty_text: String, tip: String) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(36, 36)
	b.tooltip_text = tip
	var filled := item_id != ""
	b.add_theme_stylebox_override("normal", _box(Color("1b1e1d"), GOLD if filled else EDGE, 2))
	b.add_theme_stylebox_override("hover", _box(Color("272c29"), GOLD2, 2))
	parent.add_child(b)
	var tex := ItemIcons.texture_for(item_id) if filled else null
	if tex != null:
		b.icon = tex
		b.expand_icon = true
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	else:
		b.text = empty_text if not filled else item_id.left(2)
		b.add_theme_font_size_override("font_size", 12)
		b.add_theme_color_override("font_color", MUTED)
	return b


# ── ② 던전 지도 ──────────────────────────────────────────────

func _build_map() -> void:
	var e := _exp()
	if e == null or e.map == null:
		_view = View.PREP
		_build_prep()
		return
	_title.text = e.dungeon_name()
	_subtitle.text = "입구  ·  총 %d층" % DungeonNodeMap.LAYERS if e.current_node < 0 else "%d / %d층" % [e.current_layer() + 1, DungeonNodeMap.LAYERS]
	var root := HBoxContainer.new()
	root.add_theme_constant_override("separation", 16)
	_fill(root)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(left)
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", _box(Color("1b1e1d"), LINE, 0))
	frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(frame)
	_map_canvas = Control.new()
	_map_canvas.clip_contents = true
	_map_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_map_canvas.draw.connect(_draw_map)
	_map_canvas.resized.connect(_place_nodes)
	frame.add_child(_map_canvas)
	for node in e.map.nodes:
		_map_node_button(int(node.id))
	var info := _label("", left, 14, TEXT)
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info.custom_minimum_size.y = 27
	info.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_live["map_info"] = info
	_side_panel(root)
	_place_nodes.call_deferred()


func _map_node_button(id: int) -> void:
	var e := _exp()
	var map: DungeonNodeMap = e.map
	var kind := map.node_type(id)
	var revealed := map.is_revealed(id, e.current_layer())
	var choices: Array = e.choices()
	var is_choice := id in choices
	var done: bool = id in e.visited and id != e.current_node
	var here: bool = id == e.current_node
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.name = "Route_%d" % id
	var size := BOSS_SIZE if kind == DungeonNodeMap.BOSS else (56.0 if revealed else 36.0)
	b.custom_minimum_size = Vector2(size, size)
	b.size = Vector2(size, size)
	var edge := Color("49504a")
	if kind == DungeonNodeMap.BOSS:
		edge = Color("a33a33")
	if is_choice:
		edge = GOLD2
	if here:
		edge = VIOLET
	var normal := _box(Color("493923") if is_choice else Color("1b1e1d"), edge, 0, 3 if (is_choice or here) else 2)
	normal.set_corner_radius_all(int(size / 2.0))
	if is_choice or here:
		normal.shadow_color = Color(edge, 0.32)
		normal.shadow_size = 5
	var hover := normal.duplicate()
	hover.bg_color = Color("6b4c2c")
	hover.border_color = Color("ffe09a")
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover if is_choice else normal)
	b.add_theme_stylebox_override("pressed", hover)
	b.add_theme_stylebox_override("disabled", normal)
	b.text = ("망령" if kind == DungeonNodeMap.GHOST else str(DungeonNodeMap.TYPE_NAMES[kind])) if revealed else "?"
	b.add_theme_font_size_override("font_size", 17 if is_choice or here else 15)
	var color: Color = DungeonNodeMap.TYPE_COLORS.get(kind, TEXT) if revealed else MUTED
	b.add_theme_color_override("font_color", Color("ffedbb") if is_choice else color)
	b.add_theme_color_override("font_disabled_color", color)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.disabled = not is_choice
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if is_choice else Control.CURSOR_ARROW
	if here or is_choice or done:
		var tag := _label("현재 위치" if here else ("이동" if is_choice else "완료"), b, 13, Color("d4bdff") if here else GOLD)
		tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tag.position = Vector2(-8, size + 3)
		tag.size = Vector2(size + 16, 21)
	b.modulate = Color(1, 1, 1, 0.68) if done else Color.WHITE
	b.mouse_entered.connect(func(): _hover_node = id; _update_live())
	b.mouse_exited.connect(func():
		if _hover_node == id:
			_hover_node = -1)
	b.pressed.connect(func(): e.enter_node(id))
	_map_canvas.add_child(b)
	_node_buttons[id] = b


func _node_center(id: int) -> Vector2:
	var e := _exp()
	if _map_canvas == null or e == null or e.map == null:
		return Vector2.ZERO
	var p: Vector2 = e.map.map_position(id)
	var r := _map_canvas.size
	return Vector2(24 + p.x * (r.x - 48), 20 + p.y * (r.y - 40))


func _entrance() -> Vector2:
	return Vector2(18, _map_canvas.size.y / 2.0) if _map_canvas != null else Vector2.ZERO


func _place_nodes() -> void:
	if _map_canvas == null:
		return
	for id in _node_buttons:
		var b: Button = _node_buttons[id]
		b.position = _node_center(id) - b.size / 2.0
	_map_canvas.queue_redraw()


func _draw_map() -> void:
	var e := _exp()
	if e == null or e.map == null or _map_canvas == null:
		return
	var map: DungeonNodeMap = e.map
	var path: Array = [-1] + e.visited
	var choices: Array = e.choices()
	# 입구
	_map_canvas.draw_circle(_entrance(), 7, Color("49504a"))
	for id in map.layer_nodes(0):
		_line(_entrance(), _node_center(id), path.back() == -1 and id in choices, path.size() > 1 and path[1] == id)
	for node in map.nodes:
		for to in node.links:
			var walked := false
			var i := path.find(int(node.id))
			if i >= 0 and i + 1 < path.size() and int(path[i + 1]) == int(to):
				walked = true
			var next: bool = int(node.id) == e.current_node and int(to) in choices
			_line(_node_center(int(node.id)), _node_center(int(to)), next, walked)


func _line(a: Vector2, b: Vector2, next: bool, walked: bool) -> void:
	if walked:
		_map_canvas.draw_line(a, b, VIOLET, 4.0, true)
	elif next:
		_map_canvas.draw_dashed_line(a, b, GOLD2, 3.0, 7.0)
	else:
		_map_canvas.draw_line(a, b, Color("49504a"), 2.5, true)


func _side_panel(parent: Node) -> void:
	var e := _exp()
	var side := VBoxContainer.new()
	side.custom_minimum_size = Vector2(318, 0)
	side.add_theme_constant_override("separation", 6)
	parent.add_child(side)
	_live["sun_line"] = _label("", side, 16, GOLD)
	_live["sun"] = _bar(side, 0.0, Color("e8a44a"), 8)
	_section("원정대", side)
	_party_bars(side, "side_hp")
	_live["potions"] = _label("", side, 13, MUTED)
	var bag := _scroll(side, "CarriedLoot")
	if not e.loot.is_empty():
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bag.add_child(col)
		_section("귀환 시 획득", col)
		var flow := HFlowContainer.new()
		col.add_child(flow)
		for k in e.loot:
			_tag("%s ×%d" % [e.loot_name(k), int(e.loot[k])], flow, TEXT, str(k))
	if e.state == e.State.CHOOSING:
		_section("한 곳 더 들렀다가 귀환하면", side)
	var step := _label("", side, 14)
	step.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_live["step"] = step
	if e.state in [e.State.IN_NODE, e.State.NODE_DONE]:
		var back := _button("결과 보기" if e.state == e.State.NODE_DONE else ("전투로 돌아가기" if e.battle != null else "탐색으로 돌아가기"), side, "gold")
		back.name = "BackToBattle"
		back.pressed.connect(func(): _set_view(View.NODE))
	var home := _button("지금 귀환", side, "red")
	home.name = "ReturnHome"
	home.visible = e.can_return()
	home.disabled = not e.can_return()
	home.pressed.connect(func(): e.return_home())
	_live["home"] = home


func _party_bars(parent: Node, key: String) -> void:
	var e := _exp()
	var bars := {}
	for p in e.party:
		var m := _merc(str(p.id))
		var row := HBoxContainer.new()
		parent.add_child(row)
		var name := _fitted_name(m.display_name if m != null else str(p.id), row, TEXT if p.alive else RED)
		name.size_flags_horizontal = Control.SIZE_FILL
		name.custom_minimum_size = Vector2(98, 0)
		var bar := _bar(row, float(p.hp) / float(maxi(1, int(p.max_hp))), GREEN, 8)
		var num := _label("", row, 13, MUTED)
		num.custom_minimum_size = Vector2(70, 0)
		num.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		bars[str(p.id)] = [bar, num, name]
	_live[key] = bars


# ── ③ 노드 진행 ──────────────────────────────────────────────

func _build_node() -> void:
	var e := _exp()
	if e == null or e.map == null or e.current_node < 0:
		_view = View.MAP
		_build_map()
		return
	var kind: String = e.map.node_type(e.current_node)
	var layer: int = e.current_layer() + 1
	var place := _place_name(e.current_node, kind)
	var depth := int(e.map.nodes[e.current_node].get("depth", 0))
	var depth_place := BattleStage.Room.depth_name(depth)
	if not depth_place.is_empty():
		layer = depth
		place = depth_place
	_title.text = "%s %d층 — %s" % [DungeonNodeMap.TYPE_MARKS.get(kind, ""), layer, place]
	_subtitle.text = DungeonNodeMap.TYPE_NAMES.get(kind, "")
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	_fill(root)
	if e.battle != null:
		var stage := BattleStage.new()
		stage.name = "BattleStage"
		root.add_child(stage)
		stage.setup(e.battle, str(e.dungeon_id), place, kind == DungeonNodeMap.BOSS, depth)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 22)
	root.add_child(cols)
	var lv := VBoxContainer.new()
	lv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(lv)
	_section("원정대", lv)
	_party_bars(lv, "node_hp")
	var rv := VBoxContainer.new()
	rv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(rv)
	if e.battle != null:
		rv.size_flags_stretch_ratio = 1.32
		_section("집중 공격  ·  다시 누르면 해제", rv)
		var targets := GridContainer.new()
		targets.columns = 2
		rv.add_child(targets)
		var target_buttons: Array[Button] = []
		var battle: DungeonPanelBattle = e.battle
		for index in battle.enemies.size():
			var target := _button("", targets)
			target.name = "FocusTarget%d" % index
			target.toggle_mode = true
			target.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			target.clip_text = true
			target.add_theme_stylebox_override("pressed", _box(Color("604724"), Color("f3d083"), 6))
			target.add_theme_color_override("font_pressed_color", Color("ffefc5"))
			target.pressed.connect(func():
				battle.set_focus_target(-1 if battle.focus_target == index else index)
				_update_live())
			target_buttons.append(target)
		_live["enemy_targets"] = target_buttons
		var skill_buttons := {}
		for unit in battle.party:
			if battle.next_skill(int(unit.slot)).is_empty():
				continue
			if skill_buttons.is_empty():
				_section("스킬  ·  자동 사용 중에도 직접 발동 가능", rv)
				var row := GridContainer.new()
				row.columns = 2
				row.name = "SkillButtons"
				rv.add_child(row)
				skill_buttons["row"] = row
			var slot := int(unit.slot)
			var skill_button := _button("", skill_buttons.row)
			skill_button.name = "UseSkill%d" % slot
			skill_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			skill_button.clip_text = true
			skill_button.pressed.connect(func():
				battle.use_skill(slot)
				_update_live())
			skill_buttons[slot] = skill_button
		skill_buttons.erase("row")
		_live["skill_buttons"] = skill_buttons
	else:
		_live["compact"] = Vector2(894, 312 if e.state == e.State.IN_NODE else (438 if kind in [DungeonNodeMap.BATTLE, DungeonNodeMap.ELITE, DungeonNodeMap.BOSS] else 364))
		if e.state == e.State.IN_NODE:
			_section("탐색 중", rv)
			_label(DungeonNodeMap.TYPE_HINTS.get(kind, ""), rv, 14, TEXT)
			_live["event_bar"] = _bar(rv, 0.0, GOLD, 8)
		elif not e.node_loot.is_empty():
			_section("이곳에서 획득", rv)
			var flow := HFlowContainer.new()
			rv.add_child(flow)
			for k in e.node_loot:
				_tag("%s ×%d" % [e.loot_name(k), int(e.node_loot[k])], flow, TEXT, str(k))
		else:
			_section("탐색 완료", rv)
			_label("남은 포션  %d개" % e.potions_left(), rv, 14, TEXT)
	if e.battle != null or e.state == e.State.NODE_DONE:
		var log_side := lv if e.battle != null else root
		_section("전투 기록" if kind in [DungeonNodeMap.BATTLE, DungeonNodeMap.ELITE, DungeonNodeMap.BOSS] else "기록", log_side)
		var log := RichTextLabel.new()
		log.bbcode_enabled = true
		log.scroll_following = true
		log.custom_minimum_size.y = 40.0
		log.size_flags_vertical = Control.SIZE_EXPAND_FILL
		log.add_theme_font_size_override("normal_font_size", 13)
		log.add_theme_color_override("default_color", Color("deded4"))
		log_side.add_child(log)
		_live["log"] = log
		_live["log_count"] = -1
	if e.state == e.State.NODE_DONE:
		var box := PanelContainer.new()
		box.add_theme_stylebox_override("panel", _box(Color("272c29"), GOLD, 12))
		root.add_child(box)
		var bh := HBoxContainer.new()
		bh.add_theme_constant_override("separation", 14)
		box.add_child(bh)
		var bv := VBoxContainer.new()
		bv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bh.add_child(bv)
		_label("다음 길을 고르세요." if e.can_continue() else "탐색을 마쳤습니다.", bv, 16, GOLD2)
		var hint := _label("", bv, 14, TEXT)
		_live["decide_hint"] = hint
		var go := _button("계속 탐색", bh, "gold")
		go.name = "ContinueExploring"
		go.custom_minimum_size = Vector2(170, 42)
		go.disabled = not e.can_continue()
		go.pressed.connect(func():
			if e.continue_on():
				_set_view(View.MAP))
		var home := _button("귀환", bh, "red")
		home.name = "ReturnHome"
		home.custom_minimum_size = Vector2(120, 42)
		home.pressed.connect(func(): e.return_home())
	else:
		var foot := HBoxContainer.new()
		foot.alignment = BoxContainer.ALIGNMENT_END
		root.add_child(foot)
		if e.battle != null:
			var retreat := _button("전투 중 철수", foot, "red")
			retreat.name = "BattleRetreat"
			retreat.tooltip_text = "이번 전투를 중단하고 앞서 얻은 전리품을 들고 귀환합니다."
			retreat.pressed.connect(func(): e.retreat_from_battle())
		var map_b := _button("지도 보기", foot)
		map_b.name = "ViewRoute"
		map_b.custom_minimum_size.x = 116
		map_b.pressed.connect(func(): _set_view(View.MAP))


func _place_name(id: int, kind: String) -> String:
	match kind:
		DungeonNodeMap.BOSS:
			return "수호자의 방"
		DungeonNodeMap.REST:
			return "작은 샘터"
		DungeonNodeMap.TREASURE:
			return "봉인된 보물고"
		DungeonNodeMap.GHOST:
			return "망령이 머문 자리"
	return PLACE_NAMES[(id * 7 + 3) % PLACE_NAMES.size()]


# ── ④ 결과 ───────────────────────────────────────────────────

func _build_result() -> void:
	var e := _exp()
	var s: Dictionary = e.last_summary
	var wiped := bool(s.get("wiped", false))
	var late := bool(s.get("late", false))
	var fallen: Array = s.get("fallen", [])
	var survivors: Array = s.get("survivors", [])
	var loot: Dictionary = s.get("loot", {})
	var fatigue := float(s.get("fatigue", 1.0))
	_title.text = "원정대 전멸" if wiped else ("늦은 귀환" if late else "원정대 귀환")
	_subtitle.text = "%s  ·  %d곳 탐색%s" % [e.dungeon_name(str(s.get("dungeon_id", ""))), int(s.get("nodes", 0)), "  ·  보스 처치" if s.get("boss", false) else ""]
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 12)
	_fill(root)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(scroll)
	var report := VBoxContainer.new()
	report.name = "ReturnReport"
	report.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	report.add_theme_constant_override("separation", 9)
	scroll.add_child(report)
	if wiped:
		_label("원정대가 모두 쓰러져 전리품을 잃었습니다.", report, 16, RED)
	elif late:
		_label("밤이 시작되고 %d초 뒤에 돌아왔습니다. 룬을 제외한 전리품의 절반을 잃었습니다." % int(e.LATE_DELAY), report, 15, GOLD2).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	elif s.get("auto", false):
		_label("철수 규칙에 따라 자동으로 귀환했습니다.", report, 15)
	if not fallen.is_empty():
		_section("사망  ·  망령 기록에 추가", report)
		var names := PackedStringArray()
		for id in fallen:
			var fm := _merc(str(id))
			names.append(fm.display_name if fm != null else str(id))
		_label(", ".join(names), report, 16, RED).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if not wiped:
		_section("가져온 전리품", report)
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 8)
		flow.add_theme_constant_override("v_separation", 6)
		report.add_child(flow)
		if loot.is_empty():
			_label("없음", flow, 14, MUTED)
		for k in loot:
			_tag("%s ×%d" % [e.loot_name(k), int(loot[k])], flow, TEXT, str(k))
	if not survivors.is_empty() and not wiped:
		var hurt := PackedStringArray()
		var returned := PackedStringArray()
		for id in survivors:
			var m := _merc(str(id))
			if m == null:
				continue
			var hp := MercCare3D.hp(m)
			returned.append("%s  %d/%d" % [m.display_name, hp, m.max_hp])
			if hp < m.max_hp:
				hurt.append("%s  %d/%d" % [m.display_name, hp, m.max_hp])
		_section("오늘 밤 방어", report)
		var hp_text := "전원 체력 양호" if hurt.is_empty() else "부상 %d명" % hurt.size()
		var state := _label("%d명 복귀  ·  %s  ·  %s" % [survivors.size(), hp_text, "공격·이동 속도 −%d%%" % roundi((1.0 - fatigue) * 100) if fatigue < 1.0 else "피로 없음"], report, 15)
		state.mouse_filter = Control.MOUSE_FILTER_PASS
		state.tooltip_text = "\n".join(returned)
		if not hurt.is_empty():
			_label("     ".join(hurt), report, 14, GOLD2).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if fatigue < 1.0 and not late and GameTime.get_phase() == GameTime.Phase.DAY:
			_label("일몰 전에 목욕탕에서 피로를 풀 수 있습니다.", report, 14, MUTED)
	var foot := HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_END
	root.add_child(foot)
	var ok := _button("원정 준비로", foot)
	ok.name = "PrepareAgain"
	ok.custom_minimum_size = Vector2(132, 40)
	ok.pressed.connect(func():
		e.last_summary = {}
		_set_view(View.PREP))
	var town := _button("마을로", foot, "gold")
	town.name = "ReturnToVillage"
	town.custom_minimum_size = Vector2(132, 40)
	town.pressed.connect(close)
	# 전리품과 부상자가 많은 날에도 다음 행동은 창 밖으로 밀리지 않는다.
	var height := 310
	if wiped:
		height = 274
	elif late or s.get("auto", false) or not fallen.is_empty() or fatigue < 1.0 or loot.size() > 5:
		height = 418
	_live["compact"] = Vector2(724, height)


# ── 매 프레임 갱신 ───────────────────────────────────────────

func _update_live() -> void:
	var e := _exp()
	if e == null:
		return
	if not _is_open:
		return
	_auto_button.visible = _view != View.RESULT and (_view != View.PREP or _live.has("go"))
	_auto_button.text = "자동 원정 켬" if e.auto_explore else "자동 원정 끔"
	if e.auto_explore and e.state in [e.State.CHOOSING, e.State.NODE_DONE]:
		_auto_button.text += " · %d초" % ceili(e.timer)
	if _live.has("scouting"):
		var exploration := get_node("/root/ExplorationManager")
		var progress: float = exploration.get_progress(exploration.RUINS_REGION)
		(_live.scouting as Label).text = "북동쪽 폐허 정찰 중  %d%%" % roundi(progress * 100)
		(_live.scout_progress as ProgressBar).value = progress
	if _live.has("fit"):
		var n: int = e.nodes_before_sunset(true)
		(_live["fit"] as Label).text = "일몰 전 탐색 가능  약 %d곳" % mini(n, DungeonNodeMap.LAYERS)
		var reason: String = e.depart_block_reason()
		(_live["go"] as Button).disabled = reason != ""
		var status: Label = _live["status"]
		if reason != "" or status.text == _live.get("previous_block", ""):
			status.text = reason
		_live["previous_block"] = reason
	if _live.has("sun"):
		var total: float = maxf(1.0, GameTime.get_phase_duration())
		var left: float = e.time_to_sunset()
		(_live["sun"] as ProgressBar).value = left / total
		(_live["sun_line"] as Label).text = "일몰까지  %s" % _clock(left) if e.state != e.State.LATE else "해가 졌습니다"
		(_live["potions"] as Label).text = "남은 포션  %d개" % e.potions_left()
		var step: Label = _live["step"]
		var home: Button = _live["home"]
		var home_seconds: float = e.projected_return_seconds()
		if home_seconds >= 0.0:
			home.text = "지금 귀환  ·  " + _return_forecast(home_seconds, left)
			home.tooltip_text = "늦으면 전리품 절반(룬은 빼고)을 잃고 밤이 시작된 뒤 %d초 후에 합류합니다." % int(e.LATE_DELAY)
		match e.state:
			e.State.OUTBOUND:
				step.text = "던전으로 가는 길 — %s 남음" % _clock(e.timer)
			e.State.CHOOSING:
				var routes := PackedStringArray()
				for id in e.choices():
					var kind: String = e.map.node_type(id)
					var seconds: float = e.projected_return_seconds(id)
					var route := "%s · %s" % [DungeonNodeMap.TYPE_NAMES[kind], _return_forecast(seconds, left, true)]
					if route not in routes:
						routes.append(route)
				step.text = "\n".join(routes)
			e.State.IN_NODE:
				step.text = "전투 진행 중" if e.battle != null else "탐색 진행 중"
			e.State.NODE_DONE:
				step.text = "탐색을 마쳤습니다." if e.can_continue() else "더 갈 곳이 없습니다."
			e.State.RETURNING:
				step.text = "마을로 귀환 중 — %s 남음" % _clock(e.timer)
			e.State.LATE:
				step.text = "밤길 철수 중 — %s 뒤 도착" % _clock(e.timer)
	if _live.has("map_info"):
		var id := _hover_node
		var info: Label = _live["map_info"]
		if id >= 0 and e.map != null:
			var kind: String = e.map.node_type(id)
			if e.map.is_revealed(id, e.current_layer()):
				info.text = "%s   ·   %s" % [DungeonNodeMap.TYPE_NAMES[kind], DungeonNodeMap.TYPE_HINTS[kind]]
			else:
				info.text = "한 층 더 가까워지면 이곳의 정체가 드러납니다."
		elif e.state == e.State.CHOOSING:
			info.text = "금색 길 끝에서 다음 목적지를 고르세요."
		else:
			info.text = ""
	for key in ["side_hp", "node_hp"]:
		if not _live.has(key):
			continue
		var bars: Dictionary = _live[key]
		for p in e.party:
			if not bars.has(str(p.id)):
				continue
			var parts: Array = bars[str(p.id)]
			var hp := int(p.hp)
			if e.battle != null and p.alive:
				hp = e.battle.party_hp(str(p.id))
			(parts[0] as ProgressBar).value = float(hp) / float(maxi(1, int(p.max_hp)))
			(parts[1] as Label).text = "%d/%d" % [hp, int(p.max_hp)] if p.alive and hp > 0 else "쓰러짐"
	if _live.has("enemy_targets") and e.battle != null:
		var targets: Array[Button] = _live["enemy_targets"]
		for index in targets.size():
			var enemy: Dictionary = e.battle.enemies[index]
			var focused: bool = e.battle.focus_target == index and enemy.alive
			targets[index].text = "%s%s  %d/%d" % ["집중  " if focused else "", enemy.name, int(enemy.hp), int(enemy.max_hp)]
			targets[index].tooltip_text = targets[index].text
			targets[index].disabled = not enemy.alive
			targets[index].set_pressed_no_signal(focused)
	if _live.has("skill_buttons") and e.battle != null:
		var skill_buttons: Dictionary = _live["skill_buttons"]
		for slot in skill_buttons:
			var unit: Dictionary = e.battle.party[slot]
			var skill: Dictionary = e.battle.next_skill(slot)
			var wait := float(skill.cd) / maxf(e.battle.pace, 0.001)   # 화면(실제) 초
			var button: Button = skill_buttons[slot]
			var ready := ("준비" if wait <= 0.0 else "%d초" % ceili(wait)) if unit.alive else "쓰러짐"
			button.text = "%s  ·  %s  %s" % [ready, unit.name, skill.name]
			button.tooltip_text = "%s  ·  %s  ·  %s" % [unit.name, skill.name, ready]
			button.disabled = not unit.alive or wait > 0.0 or e.battle.is_over()
	if _live.has("event_bar") and e.battle == null and e.state == e.State.IN_NODE:
		(_live["event_bar"] as ProgressBar).value = 1.0 - e.timer / e.EVENT_TIME
	if _live.has("log"):
		var lines: Array = e.node_log + (e.battle.log_lines if e.battle != null else [])
		if lines.size() != int(_live["log_count"]):
			_live["log_count"] = lines.size()
			var text := ""
			for l in lines:
				if l.kind == "loot" and not e.node_loot.is_empty():
					continue  # 전리품은 위의 획득 목록에 한 번만 표시한다.
				var color: String = {"kill": "e7c98a", "death": "e8907a", "potion": "9fd0ff", "heal": "8fd18b", "loot": "e0c060", "warn": "ff9a6a", "end": "f4dfac"}.get(l.kind, "c8c1d2")
				text += "[color=#8f8798]%s[/color]  [color=#%s]%s[/color]\n" % [l.time, color, l.text]
			(_live["log"] as RichTextLabel).text = text
	if _live.has("decide_hint"):
		var left: float = e.time_to_sunset()
		var home_seconds: float = e.projected_return_seconds()
		(_live["decide_hint"] as Label).text = "일몰까지 %s  ·  귀환 %s  ·  체력 %d%%" % [_clock(left), _return_forecast(home_seconds, left), roundi(e.party_hp_ratio() * 100)]
	if _subtitle != null and _view == View.NODE and e.battle != null:
		_subtitle.text = "자동 전투 · %d초 경과" % int(e.battle.shown_elapsed())


static func _return_forecast(seconds: float, until_sunset: float, estimated: bool = false) -> String:
	var duration := "%s%d초" % ["약 " if estimated else "", ceili(seconds)]
	var timing := "해 지기 전" if seconds < until_sunset else "늦음 예상"
	return "%s (%s)" % [duration, timing]
