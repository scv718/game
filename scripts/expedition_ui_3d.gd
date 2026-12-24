extends CanvasLayer
class_name ExpeditionUI3D

## 던전 원정 창 (2026-11-23, 시안 D:/game-art/dungeon_ui_20261123/dungeon_ui_mock.png).
## ① 원정 준비: 대기 용병 → 앞줄·뒷줄(최대 4명), 음식 1·포션 2칸, 철수 규칙, 해 질 녘까지 노드 수.
## ② 던전 지도: 갈래 길(다음 한 칸까지만 종류가 보임), 해 질 녘 막대, 원정대 체력, 들고 있는 전리품, 지금 귀환.
## ③ 노드 진행: 체력 막대·전투 기록·얻은 것 → "계속 들어갈까요?" 계속 / 귀환.
## ④ 결과: 귀환·늦은 귀환·전멸 요약과 밤 패널티.
## + HUD 왼쪽 "원정 중" 카드(눌러서 지도).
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

const WIN_SIZE := Vector2(1040, 640)
const NODE_SIZE := 46.0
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
var _backdrop: ColorRect
var _window: PanelContainer
var _title: Label
var _subtitle: Label
var _auto_button: Button
var _body: Control
var _card: PanelContainer
var _card_title: Label
var _card_sub: Label
var _card_bar: ProgressBar
var _card_time: Label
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
	close()


func _on_node_started(_id: int) -> void:
	if _is_open:
		_set_view(View.NODE)


func _mark_dirty() -> void:
	_dirty = true


# ── 열기·닫기 ────────────────────────────────────────────────

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("dungeon_prep"):
		toggle()
		get_viewport().set_input_as_handled()
	elif _is_open and event.is_action_pressed("ui_cancel"):
		close()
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
	_set_view(_default_view())


func close() -> void:
	_is_open = false
	_backdrop.visible = false
	_window.visible = false
	_clear_view()
	_refresh_card()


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
	_refresh_card()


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


func _process(_delta: float) -> void:
	_warm_models()
	if _dirty:
		_dirty = false
		if _is_open:
			# 원정 단계가 바뀌면 그에 맞는 화면으로 옮긴다(결과 화면은 그대로 둔다).
			if _view != View.RESULT and _view != View.PREP:
				_view = _default_view()
			elif _view == View.PREP and _exp() != null and _exp().is_active():
				_view = View.MAP
			_rebuild()
		_refresh_card()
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

	_window = PanelContainer.new()
	_window.name = "Window"
	_window.add_theme_stylebox_override("panel", _box(PANEL, EDGE, 0))
	_window.custom_minimum_size = WIN_SIZE
	_window.set_anchors_preset(Control.PRESET_CENTER)
	_window.position = -WIN_SIZE / 2.0
	_window.size = WIN_SIZE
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
	_subtitle = _label("", head, 12, MUTED)
	_subtitle.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(gap)
	_auto_button = _button("자동 원정", head)
	_auto_button.name = "AutoExplore"
	_auto_button.tooltip_text = "켜면 갈림길과 전투 결과에서 잠시 기다린 뒤 원정대가 다음 행동을 고릅니다."
	_auto_button.pressed.connect(func():
		var expedition := _exp()
		if expedition != null:
			expedition.set_auto_explore(not expedition.auto_explore)
			_update_live())
	var x := _button("✕", head)
	x.custom_minimum_size = Vector2(30, 28)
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
	_build_card()


func _build_card() -> void:
	_card = PanelContainer.new()
	_card.name = "ExpeditionCard"
	var style := _box(Color(0.075, 0.065, 0.095, 0.94), GOLD, 10)
	style.border_width_left = 3
	_card.add_theme_stylebox_override("panel", style)
	_card.position = Vector2(14, 232)
	_card.custom_minimum_size = Vector2(230, 0)
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	_card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_card.gui_input.connect(_on_card_input)
	_root.add_child(_card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(v)
	_card_title = _label("", v, 14, GOLD2)
	_card_sub = _label("", v, 12, MUTED)
	_card_bar = _bar(v, 1.0, GREEN, 6)
	_card_time = _label("", v, 12, MUTED)
	for c in v.get_children():
		if c is Control:
			c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.visible = false


func _on_card_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		open()


func _refresh_card() -> void:
	var e := _exp()
	var show: bool = e != null and (e.is_active() or not _result_seen) and not _is_open
	_card.visible = show
	if not show:
		return
	if not e.is_active():
		_card_title.text = "원정대 귀환"
		_card_sub.text = "눌러서 결과 보기"
		_card_bar.visible = false
		_card_time.text = ""
		return
	_card_bar.visible = true
	var layer: int = e.current_layer() + 1
	_card_title.text = "원정 중 · %d/%d층" % [maxi(layer, 0), DungeonNodeMap.LAYERS]
	_card_sub.text = "%s · %s" % [e.dungeon_name(), _state_line(e)]


func _state_line(e: Node) -> String:
	match e.state:
		e.State.OUTBOUND:
			return "가는 길"
		e.State.CHOOSING:
			return "갈림길 — 다음 길을 고르세요"
		e.State.IN_NODE:
			return "%s 중" % DungeonNodeMap.TYPE_NAMES.get(e.map.node_type(e.current_node), "진행")
		e.State.NODE_DONE:
			return "계속할지 고르세요"
		e.State.RETURNING:
			return "귀환 중"
		e.State.LATE:
			return "밤길 철수 중"
	return ""


# ── 작은 부품 ────────────────────────────────────────────────

func _label(text: String, parent: Node, size: int = 14, color: Color = TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	parent.add_child(l)
	return l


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
	_label(text, v, 12, GOLD)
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
	_label(text, h, 11, color)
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


func _fill(c: Control) -> void:
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	_body.add_child(c)


# ── ① 원정 준비 ──────────────────────────────────────────────

func _build_prep() -> void:
	var e := _exp()
	var sites: Array = e.available_dungeons()
	if _site_id == "" or not _site_id in sites:
		_site_id = sites[0] if not sites.is_empty() else ""
	if _site_id == "":
		_build_no_site()
		return
	e.begin_draft(_site_id)
	var dm := get_node_or_null("/root/DungeonManager")
	var tier: int = e.dungeon_tier(_site_id)
	_title.text = "원정 준비 — %s" % e.dungeon_name(_site_id)
	_subtitle.text = "위험 %s · 노드 %d층 · 마지막 층 보스" % ["★".repeat(tier + 1) + "☆".repeat(maxi(0, 2 - tier)), DungeonNodeMap.LAYERS]
	var root := HBoxContainer.new()
	root.add_theme_constant_override("separation", 18)
	_fill(root)

	# 왼쪽: 던전 고르기 + 대기 용병 + 규칙
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(340, 0)
	left.add_theme_constant_override("separation", 8)
	root.add_child(left)
	if sites.size() > 1:
		var tabs := HBoxContainer.new()
		left.add_child(tabs)
		for id in sites:
			var cleared: bool = dm != null and dm.cleared_today(id)
			var b := _button(e.dungeon_name(id) + (" (오늘 정복)" if cleared else ""), tabs, "gold" if id == _site_id else "")
			b.pressed.connect(_pick_site.bind(id))
	_section("대기 중인 용병 (눌러서 편성)", left)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	scroll.add_child(list)
	var roster := get_node_or_null("/root/MercenaryRoster")
	var mercs: Array = roster.get_alive() if roster != null else []
	var shown := 0
	for m in mercs:
		if e.draft_has(m.id):
			continue
		shown += 1
		_idle_card(m, list, e.merc_block_reason(m.id))
	if shown == 0:
		_label("편성할 수 있는 용병이 없습니다.", list, 12, MUTED)
	_section("원정을 보내면", left)
	var rules := _label("· 던전에서 깎인 체력은 그대로 이어집니다(아침마다 30%% 회복, 치료소에서 빨리 낫습니다)\n· 노드 %d개를 넘게 탐험하면 그날 밤 공격·이동 속도가 노드당 5%% 느려집니다(목욕탕에서 풀립니다)\n· 해 질 녘까지 못 돌아오면 전리품 절반(룬은 빼고)을 잃고 밤 %d초 뒤에 도착합니다\n· 던전에서 쓰러진 용병은 영구 사망, 망령 기록에 남습니다" % [e.FATIGUE_FREE, int(e.LATE_DELAY)], left, 12, MUTED)
	rules.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rules.custom_minimum_size = Vector2(340, 0)

	# 오른쪽: 원정대 진형 + 보급 + 철수 규칙 + 예상 + 출정
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 8)
	root.add_child(right)
	_section("원정대 (최대 %d명) · 진형" % e.MAX_PARTY, right)
	var rows := HBoxContainer.new()
	rows.add_theme_constant_override("separation", 12)
	right.add_child(rows)
	for front in [true, false]:
		var colv := VBoxContainer.new()
		colv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		colv.add_theme_constant_override("separation", 6)
		rows.add_child(colv)
		_label("앞줄 — 먼저 맞는다" if front else "뒷줄 — 앞줄이 쓰러지면 맞는다", colv, 12, MUTED)
		var members: Array = e.draft_members().filter(func(x): return bool(x.front) == front)
		for x in members:
			_party_card(x, colv)
		for i in maxi(0, 2 - members.size()):
			var empty := PanelContainer.new()
			empty.add_theme_stylebox_override("panel", _box(Color("1b1e1d"), Color("2f3531"), 10))
			empty.custom_minimum_size = Vector2(0, 84)
			colv.add_child(empty)
			var hint := _label("빈 자리 — 왼쪽에서 눌러 넣기", empty, 12, Color("6c736b"))
			hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label("음식 1칸: 원정 내내 공격력 · 포션 2칸: 치유는 체력 30% 이하에서, 힘·철갑은 전투 시작에 자동 사용 (칸을 눌러 바꾸기)", right, 12, MUTED).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_section("철수 규칙", right)
	var rule_row := HBoxContainer.new()
	right.add_child(rule_row)
	var ratio: float = e.retreat_ratio
	var rule := _button(("원정대 체력 합 %d%% 이하면 자동 귀환" % roundi(ratio * 100)) if ratio > 0.0 else "자동 귀환 끔 (끝까지 직접 고름)", rule_row)
	rule.tooltip_text = "눌러서 바꾸기"
	rule.pressed.connect(func():
		var options: Array = e.RETREAT_CHOICES
		var i := options.find(e.retreat_ratio)
		e.set_retreat_ratio(options[(i + 1) % options.size()]))
	_section("예상", right)
	var est := HBoxContainer.new()
	est.add_theme_constant_override("separation", 22)
	right.add_child(est)
	_label("가는 길 %d초 · 귀환 %d초" % [int(e.TRAVEL), int(e.TRAVEL)], est, 13)
	_label("노드당 약 %d초" % int(e.NODE_TIME), est, 13)
	var fit := _label("", est, 13, GOLD2)
	_live["fit"] = fit
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(spacer)
	var foot := HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_END
	right.add_child(foot)
	var status := _label("", foot, 13, Color("cc8a7e"))
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_live["status"] = status
	var go := _button("출정 ▶", foot, "gold")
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
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	_fill(v)
	var exploration := get_node_or_null("/root/ExplorationManager")
	var scouting: bool = exploration != null and exploration.is_exploring(exploration.RUINS_REGION)
	var msg := _label("정찰대가 북동쪽 폐허를 살피는 중입니다. 정찰이 끝나면 원정을 떠날 수 있습니다." if scouting else "아직 발견한 던전이 없습니다. 북동쪽 폐허를 정찰하세요.", v, 15)
	msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if exploration != null and not scouting:
		var b := _button("폐허 정찰 시작", v, "gold")
		b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		b.disabled = not exploration.can_start_exploration(exploration.RUINS_REGION)
		b.pressed.connect(func():
			exploration.start_exploration(exploration.RUINS_REGION)
			_rebuild())


func _idle_card(m: MercenaryData, parent: Node, block: String) -> void:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 66)
	b.add_theme_stylebox_override("normal", _box(CARD, LINE, 8))
	b.add_theme_stylebox_override("hover", _box(Color("272c29"), GOLD, 8))
	b.add_theme_stylebox_override("disabled", _box(Color("1b1e1d"), Color("272c29"), 8))
	b.disabled = block != ""
	b.tooltip_text = block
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
	_label(m.display_name, line, 14, TEXT if block == "" else MUTED)
	_tag(m.get_class_name_ko(), line)
	_grade_tag(m, line)
	var wounded := MercCare3D.is_wounded(m)
	_label("Lv.%d · 체력 %d/%d · 공격 %d%s" % [m.level, MercCare3D.hp(m), m.max_hp, m.attack_damage, " · 부상" if wounded else ""], v, 11, Color("c1af87") if wounded and block == "" else MUTED)
	if wounded:
		_bar(v, MercCare3D.hp_ratio(m), GREEN if MercCare3D.hp_ratio(m) > 0.5 else Color("d9a441"), 4)
	if block != "":
		_label(block, v, 11, Color("cc8a7e"))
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
	_portrait(m.id, h, 50)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 4)
	h.add_child(v)
	var line := HBoxContainer.new()
	v.add_child(line)
	_label(m.display_name, line, 14)
	_tag(m.get_class_name_ko(), line)
	_grade_tag(m, line)
	var slots := HBoxContainer.new()
	slots.add_theme_constant_override("separation", 4)
	v.add_child(slots)
	var id := str(x.id)
	var food := str(x.food)
	var fb := _slot(slots, food, "음식", FOOD_NAMES.get(food, food) if food != "" else "음식 칸 — 눌러서 고르기 (창고에 있는 음식)")
	fb.pressed.connect(func(): e.draft_cycle_food(id))
	var pots: Array = x.potions
	for i in e.POTION_SLOTS:
		var pid := str(pots[i]) if i < pots.size() else ""
		var data := PotionData.get_definition(pid)
		var pb := _slot(slots, pid, "＋", data.display_name if data != null else "포션 칸 — 눌러서 고르기")
		var slot_i: int = i
		pb.pressed.connect(func(): e.draft_cycle_potion(id, slot_i))
	var side := VBoxContainer.new()
	side.add_theme_constant_override("separation", 4)
	h.add_child(side)
	var row_b := _button("뒷줄로" if x.front else "앞줄로", side)
	row_b.add_theme_font_size_override("font_size", 11)
	row_b.pressed.connect(func(): e.draft_toggle_row(id))
	var out_b := _button("빼기", side)
	out_b.add_theme_font_size_override("font_size", 11)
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
		b.add_theme_font_size_override("font_size", 11 if empty_text.length() > 1 else 16)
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
	_subtitle.text = "%d / %d층 · 들고 있는 전리품은 귀환해야 내 것" % [maxi(0, e.current_layer() + 1), DungeonNodeMap.LAYERS]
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
	var legend := HBoxContainer.new()
	legend.add_theme_constant_override("separation", 12)
	left.add_child(legend)
	for t in [DungeonNodeMap.BATTLE, DungeonNodeMap.ELITE, DungeonNodeMap.TREASURE, DungeonNodeMap.REST, DungeonNodeMap.GHOST, DungeonNodeMap.BOSS]:
		_label("%s %s" % [DungeonNodeMap.TYPE_MARKS[t], DungeonNodeMap.TYPE_NAMES[t]], legend, 12, DungeonNodeMap.TYPE_COLORS[t])
	_label("? 아직 모름", legend, 12, MUTED)
	var info := _label("", left, 13, TEXT)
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
	var size := BOSS_SIZE if kind == DungeonNodeMap.BOSS else NODE_SIZE
	b.custom_minimum_size = Vector2(size, size)
	b.size = Vector2(size, size)
	var edge := Color("49504a")
	if kind == DungeonNodeMap.BOSS:
		edge = Color("a33a33")
	if is_choice:
		edge = GOLD2
	if here:
		edge = VIOLET
	var normal := _box(Color("1b1e1d"), edge, 0, 3 if (is_choice or here) else 2)
	normal.set_corner_radius_all(int(size / 2.0))
	if is_choice or here:
		normal.shadow_color = Color(edge, 0.55)
		normal.shadow_size = 8
	var hover := normal.duplicate()
	hover.bg_color = Color("272c29")
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover if is_choice else normal)
	b.add_theme_stylebox_override("pressed", hover)
	b.add_theme_stylebox_override("disabled", normal)
	b.text = DungeonNodeMap.TYPE_MARKS.get(kind, "?") if revealed else "?"
	b.add_theme_font_size_override("font_size", 26 if kind == DungeonNodeMap.BOSS else 20)
	var color: Color = DungeonNodeMap.TYPE_COLORS.get(kind, TEXT) if revealed else MUTED
	b.add_theme_color_override("font_color", color)
	b.add_theme_color_override("font_disabled_color", Color(color, 0.5) if done else color)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.disabled = not is_choice
	b.modulate = Color(1, 1, 1, 0.5) if done else Color.WHITE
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
		_line(_entrance(), _node_center(id), -1 in [path.back()] and id in choices, -1 == -1 and path.size() > 1 and path[1] == id)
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
	side.custom_minimum_size = Vector2(290, 0)
	side.add_theme_constant_override("separation", 7)
	parent.add_child(side)
	_section("해 질 녘까지", side)
	var sun := _bar(side, 0.0, Color("e8a44a"), 10)
	_live["sun"] = sun
	var sun_line := _label("", side, 12, MUTED)
	_live["sun_line"] = sun_line
	_section("원정대", side)
	_party_bars(side, "side_hp")
	var pots := _label("", side, 12, MUTED)
	_live["potions"] = pots
	_section("들고 있는 전리품", side)
	var flow := HFlowContainer.new()
	side.add_child(flow)
	if e.loot.is_empty():
		_label("아직 없음", flow, 12, MUTED)
	for k in e.loot:
		_tag("%s ×%d" % [e.loot_name(k), int(e.loot[k])], flow, TEXT, str(k))
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_child(spacer)
	_section("다음 선택", side)
	var step := _label("", side, 12, MUTED)
	step.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_live["step"] = step
	if e.state == e.State.NODE_DONE:
		var back := _button("노드 결과 보기", side)
		back.pressed.connect(func(): _set_view(View.NODE))
	var home := _button("⟲ 지금 귀환", side, "red")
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
		var name := _label(m.display_name if m != null else str(p.id), row, 13, TEXT if p.alive else Color("8a5a52"))
		name.custom_minimum_size = Vector2(70, 0)
		var bar := _bar(row, float(p.hp) / float(maxi(1, int(p.max_hp))), GREEN, 8)
		var num := _label("", row, 11, MUTED)
		num.custom_minimum_size = Vector2(56, 0)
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
	_title.text = "%s %d층 — %s" % [DungeonNodeMap.TYPE_MARKS.get(kind, ""), layer, place]
	_subtitle.text = DungeonNodeMap.TYPE_NAMES.get(kind, "")
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	_fill(root)
	if e.battle != null:
		var stage := BattleStage.new()
		stage.name = "BattleStage"
		root.add_child(stage)
		stage.setup(e.battle, str(e.dungeon_id), place, kind == DungeonNodeMap.BOSS)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 28)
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
		_section("집중 공격 대상", rv)
		var targets := HFlowContainer.new()
		rv.add_child(targets)
		var target_buttons: Array[Button] = []
		var battle: DungeonPanelBattle = e.battle
		for index in battle.enemies.size():
			var target := _button("", targets)
			target.name = "FocusTarget%d" % index
			target.toggle_mode = true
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
				_section("스킬 (자동 사용 · 눌러서 바로 쓰기)", rv)
				var row := HFlowContainer.new()
				row.name = "SkillButtons"
				rv.add_child(row)
				skill_buttons["row"] = row
			var slot := int(unit.slot)
			var skill_button := _button("", skill_buttons.row)
			skill_button.name = "UseSkill%d" % slot
			skill_button.pressed.connect(func():
				battle.use_skill(slot)
				_update_live())
			skill_buttons[slot] = skill_button
		skill_buttons.erase("row")
		_live["skill_buttons"] = skill_buttons
		var retreat := _button("전투 중 철수", rv, "red")
		retreat.name = "BattleRetreat"
		retreat.tooltip_text = "이번 전투를 중단하고 앞서 얻은 전리품을 들고 귀환합니다."
		retreat.pressed.connect(func(): e.retreat_from_battle())
	else:
		_section(DungeonNodeMap.TYPE_NAMES.get(kind, ""), rv)
		_label(DungeonNodeMap.TYPE_HINTS.get(kind, ""), rv, 13, MUTED)
		if e.state == e.State.IN_NODE:
			_live["event_bar"] = _bar(rv, 0.0, GOLD, 8)
	var log_side := lv if e.battle != null else root   # 전투 중에는 기술 버튼이 길어져도 창을 넘지 않게 왼쪽 빈칸에 둔다
	_section("전투 기록" if e.battle != null or kind in [DungeonNodeMap.BATTLE, DungeonNodeMap.ELITE, DungeonNodeMap.BOSS] else "기록", log_side)
	var log := RichTextLabel.new()
	log.bbcode_enabled = true
	log.scroll_following = true
	log.custom_minimum_size.y = 44.0
	log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	log.add_theme_font_size_override("normal_font_size", 13)
	log.add_theme_color_override("default_color", Color("deded4"))
	log_side.add_child(log)
	_live["log"] = log
	_live["log_count"] = -1
	_section("얻은 것", root)
	var flow := HFlowContainer.new()
	root.add_child(flow)
	if e.state == e.State.IN_NODE:
		_label("진행 중…", flow, 12, MUTED)
	elif e.node_loot.is_empty():
		_label("없음", flow, 12, MUTED)
	for k in e.node_loot:
		_tag("%s ×%d" % [e.loot_name(k), int(e.node_loot[k])], flow, TEXT, str(k))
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
		_label("계속 들어갈까요?", bv, 16, GOLD2)
		var hint := _label("", bv, 12, MUTED)
		_live["decide_hint"] = hint
		var go := _button("지도 열고 계속 ▶", bh, "gold")
		go.custom_minimum_size = Vector2(170, 42)
		go.disabled = not e.can_continue()
		go.pressed.connect(func():
			if e.continue_on():
				_set_view(View.MAP))
		var home := _button("⟲ 귀환", bh, "red")
		home.custom_minimum_size = Vector2(120, 42)
		home.pressed.connect(func(): e.return_home())
	else:
		var foot := HBoxContainer.new()
		foot.alignment = BoxContainer.ALIGNMENT_END
		root.add_child(foot)
		var map_b := _button("지도 보기", foot)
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
	_title.text = "원정대 전멸" if wiped else ("늦은 귀환" if late else "원정대 귀환")
	_subtitle.text = "%s · 노드 %d개 탐험%s" % [e.dungeon_name(str(s.get("dungeon_id", ""))), int(s.get("nodes", 0)), " · 보스 처치" if s.get("boss", false) else ""]
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	_fill(root)
	if wiped:
		_label("원정대가 모두 쓰러졌습니다. 들고 있던 전리품도 던전에 남았습니다.", root, 15, Color("cc8a7e"))
	elif late:
		_label("해 질 녘까지 돌아오지 못해 서둘러 철수했습니다. 들고 있던 전리품 절반을 잃었습니다. 룬은 지켰습니다.", root, 15, Color("c1af87"))
	elif s.get("auto", false):
		_label("철수 규칙에 따라 원정대가 스스로 돌아왔습니다.", root, 15)
	_section("가져온 전리품", root)
	var flow := HFlowContainer.new()
	root.add_child(flow)
	var loot: Dictionary = s.get("loot", {})
	if loot.is_empty():
		_label("없음", flow, 12, MUTED)
	for k in loot:
		_tag("%s ×%d" % [e.loot_name(k), int(loot[k])], flow, TEXT, str(k))
	var fallen: Array = s.get("fallen", [])
	if not fallen.is_empty():
		_section("쓰러진 용병 (영구 사망 · 망령 기록)", root)
		var names: Array = []
		for id in fallen:
			var fm := _merc(str(id))
			names.append(fm.display_name if fm != null else str(id))
		_label(", ".join(PackedStringArray(names)), root, 14, Color("cc8a7e"))
	var survivors: Array = s.get("survivors", [])
	if not survivors.is_empty() and not wiped:
		_section("오늘 밤", root)
		var lines: Array = []
		for id in survivors:
			var m := _merc(str(id))
			if m == null:
				continue
			var hp := MercCare3D.hp(m)
			lines.append("%s 체력 %d/%d" % [m.display_name, hp, m.max_hp])
		_label(" · ".join(PackedStringArray(lines)), root, 13).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var fatigue := float(s.get("fatigue", 1.0))
		if fatigue < 1.0:
			_label("피로: 공격·이동 속도 -%d%% (노드 %d개 탐험) · 해 질 녘 전에 목욕탕에서 풀 수 있습니다" % [roundi((1.0 - fatigue) * 100), int(s.get("nodes", 0))], root, 13, Color("c1af87"))
		else:
			_label("피로 없음 (노드 %d개 이하)" % e.FATIGUE_FREE, root, 13, MUTED)
		if late:
			_label("밤이 시작되고 %d초 뒤에 마을에 도착했습니다." % int(e.LATE_DELAY), root, 13, MUTED)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(spacer)
	var foot := HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_END
	root.add_child(foot)
	var ok := _button("확인", foot, "gold")
	ok.custom_minimum_size = Vector2(120, 40)
	ok.pressed.connect(func():
		e.last_summary = {}
		_set_view(View.PREP))


# ── 매 프레임 갱신 ───────────────────────────────────────────

func _update_live() -> void:
	var e := _exp()
	if e == null:
		return
	if _card.visible and e.is_active():
		var total: float = maxf(1.0, GameTime.get_phase_duration())
		_card_bar.value = e.time_to_sunset() / total
		_card_time.text = ("해 질 녘까지 %s · 눌러서 지도" % _clock(e.time_to_sunset())) if e.state != e.State.LATE else "밤길 — %s 뒤 도착" % _clock(e.timer)
		_card_sub.text = "%s · %s" % [e.dungeon_name(), _state_line(e)]
	if not _is_open:
		return
	_auto_button.visible = _view != View.RESULT
	_auto_button.text = "자동 원정 켬" if e.auto_explore else "자동 원정 끔"
	if e.auto_explore and e.state in [e.State.CHOOSING, e.State.NODE_DONE]:
		_auto_button.text += " · %d초" % ceili(e.timer)
	if _live.has("fit"):
		var n: int = e.nodes_before_sunset(true)
		(_live["fit"] as Label).text = "지금 떠나면 해 질 녘까지 노드 %d개 여유" % n
		var reason: String = e.depart_block_reason()
		(_live["go"] as Button).disabled = reason != ""
		if reason != "" and (_live["status"] as Label).text == "":
			(_live["status"] as Label).text = reason
		elif reason == "" and (_live["status"] as Label).text in ["용병을 한 명 이상 편성하세요", "원정은 낮에만 떠납니다", "보급품이 모자랍니다"]:
			(_live["status"] as Label).text = ""
	if _live.has("sun"):
		var total: float = maxf(1.0, GameTime.get_phase_duration())
		var left: float = e.time_to_sunset()
		(_live["sun"] as ProgressBar).value = left / total
		(_live["sun_line"] as Label).text = "%s 남음" % _clock(left)
		(_live["potions"] as Label).text = "포션 남음 %d개" % e.potions_left()
		var step: Label = _live["step"]
		var home: Button = _live["home"]
		var home_seconds: float = e.projected_return_seconds()
		if home_seconds >= 0.0:
			home.text = "⟲ 지금 귀환 · %s" % _return_forecast(home_seconds, left)
			home.tooltip_text = "늦으면 전리품 절반(룬은 빼고)을 잃고 밤이 시작된 뒤 %d초 후에 합류합니다." % int(e.LATE_DELAY)
		match e.state:
			e.State.OUTBOUND:
				step.text = "던전으로 가는 길 — %s 남음" % _clock(e.timer)
			e.State.CHOOSING:
				var routes := PackedStringArray()
				for id in e.choices():
					var kind: String = e.map.node_type(id)
					var seconds: float = e.projected_return_seconds(id)
					routes.append("%s · %s" % [DungeonNodeMap.TYPE_NAMES[kind], _return_forecast(seconds, left, true)])
				step.text = "노드 진행 후 바로 귀환\n" + "\n".join(routes)
			e.State.IN_NODE:
				step.text = "노드 진행 중…"
			e.State.NODE_DONE:
				step.text = "계속하려면 다음 노드를 고르세요." if e.can_continue() else "더 갈 곳이 없습니다. 귀환하세요."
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
				info.text = "%s %s — %s" % [DungeonNodeMap.TYPE_MARKS[kind], DungeonNodeMap.TYPE_NAMES[kind], DungeonNodeMap.TYPE_HINTS[kind]]
			else:
				info.text = "? 아직 모름 — 한 칸 더 가까이 가야 보입니다"
		else:
			info.text = "노드에 마우스를 올리면 설명이 보입니다."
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
			targets[index].text = "%s %d/%d" % [enemy.name, int(enemy.hp), int(enemy.max_hp)]
			targets[index].disabled = not enemy.alive
			targets[index].set_pressed_no_signal(e.battle.focus_target == index and enemy.alive)
	if _live.has("skill_buttons") and e.battle != null:
		var skill_buttons: Dictionary = _live["skill_buttons"]
		for slot in skill_buttons:
			var unit: Dictionary = e.battle.party[slot]
			var skill: Dictionary = e.battle.next_skill(slot)
			var wait := float(skill.cd) / maxf(e.battle.pace, 0.001)   # 화면(실제) 초
			var button: Button = skill_buttons[slot]
			button.text = "%s · %s %s" % [unit.name, skill.name, "준비" if wait <= 0.0 else "%d초" % ceili(wait)]
			button.disabled = not unit.alive or wait > 0.0 or e.battle.is_over()
	if _live.has("event_bar") and e.battle == null and e.state == e.State.IN_NODE:
		(_live["event_bar"] as ProgressBar).value = 1.0 - e.timer / e.EVENT_TIME
	if _live.has("log"):
		var lines: Array = e.node_log + (e.battle.log_lines if e.battle != null else [])
		if lines.size() != int(_live["log_count"]):
			_live["log_count"] = lines.size()
			var text := ""
			for l in lines:
				var color: String = {"kill": "e7c98a", "death": "e8907a", "potion": "9fd0ff", "heal": "8fd18b", "loot": "e0c060", "warn": "ff9a6a", "end": "f4dfac"}.get(l.kind, "c8c1d2")
				text += "[color=#8f8798]%s[/color]  [color=#%s]%s[/color]\n" % [l.time, color, l.text]
			(_live["log"] as RichTextLabel).text = text
	if _live.has("decide_hint"):
		var left: float = e.time_to_sunset()
		var home_seconds: float = e.projected_return_seconds()
		(_live["decide_hint"] as Label).text = "해 질 녘까지 %s · 지금 귀환 %s · 체력 %d%%" % [_clock(left), _return_forecast(home_seconds, left), roundi(e.party_hp_ratio() * 100)]
	if _subtitle != null and _view == View.NODE and e.battle != null:
		_subtitle.text = "자동 전투 · %d초 경과" % int(e.battle.shown_elapsed())


static func _return_forecast(seconds: float, until_sunset: float, estimated: bool = false) -> String:
	var duration := "%s%d초" % ["약 " if estimated else "", ceili(seconds)]
	var timing := "해 지기 전" if seconds < until_sunset else "늦음 예상"
	return "%s (%s)" % [duration, timing]
