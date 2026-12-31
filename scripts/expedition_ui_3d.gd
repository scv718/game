extends CanvasLayer
class_name ExpeditionUI3D

## 던전 원정 창(2026-12-31 시안: 나무판과 양피지, D:/game-art/ui-plan-20261230/new/prep_wood 등).
## ① 원정 준비: 대기 용병 → 앞줄·뒷줄(최대 4명), 음식 1·포션 2칸, 철수 규칙, 해 질 녘까지 노드 수.
## ② 던전 지도: 갈래 길(다음 한 칸까지만 종류가 보임), 해 질 녘 막대, 원정대 체력, 들고 있는 전리품, 지금 귀환.
## ③ 노드 진행: 체력 막대·전투 기록·얻은 것 → "계속 들어갈까요?" 계속 / 귀환.
## ④ 결과: 귀환·늦은 귀환·전멸 요약과 밤 패널티.
## 원정 중 및 귀환 결과 알림은 마을 할 일에 한 줄로 넣는다.
## 열기: P키(dungeon_prep), 원정대 회관 클릭(ServiceInteractable3D → group "expedition_ui").

const ItemIcons := preload("res://scripts/item_icons.gd")
const BattleStage := preload("res://scripts/dungeon_battle_stage.gd")

const Kit := preload("res://scripts/window_kit.gd")
const Frame := preload("res://scripts/shop_frame.gd")
const Timber := preload("res://scripts/timber.gd")
const Meals := preload("res://scripts/meal_catalog.gd")

const BIG := Vector2(1083, 588)
const SMALL := Vector2(860, 420)
const GREEN := Color("86b84a")
const AMBER := Color("d9973f")
const BLOOD := Color("c9443c")
const INK := Color("5a3a22")
const RED := Color("a8322a")
const NODE_INKS := {
	DungeonNodeMap.BATTLE: Color("5a3a22"), DungeonNodeMap.ELITE: Color("9c2f24"), DungeonNodeMap.TREASURE: Color("8a5a14"),
	DungeonNodeMap.REST: Color("4e7430"), DungeonNodeMap.GHOST: Color("6a4a9a"), DungeonNodeMap.BOSS: Color("f7e6bd"),
}
const PRIZES := [["gold", "골드"], ["rune_f", "룬"], ["ghost_essence", "유령 정수"], ["arcane_dust", "비전 가루"]]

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
var _window: Frame
var _rail := HBoxContainer.new()   # 윗변 오른쪽: 챙겨 갈 물자와 자동 원정
var _supplies: PanelContainer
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
## 이번 원정의 전투 모델: 읽는 중인 경로와, 원정이 끝날 때까지 들고 있는 리소스.
var _warming: Array = []
var _models: Array = []
static var _shadow: GradientTexture2D
static var _glyphs := {}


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

func _build() -> void:
	_root = Control.new()
	_root.name = "ExpeditionRoot"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_backdrop = ColorRect.new()
	_backdrop.color = Color(0.03, 0.02, 0.06, 0.55)
	_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(_backdrop)
	_backdrop.add_child(_studio)
	_corner = Kit.signboard(_backdrop, "원정대 회관", "정찰과 원정 준비")
	_corner[0].set_meta("own_theme", true)

	_window = Frame.new()
	_window.name = "Window"
	_window.set_meta("own_theme", true)
	_root.add_child(_window)
	_window.setup(close)
	_window.close_button.name = "CloseExpedition"
	_window.refresh_wallet()
	_body = _window.body
	_window.add_child(_rail)
	_rail.minimum_size_changed.connect(_place_rail)
	_supplies = Kit.board(_rail, "Sign")
	_auto_button = _button("자동 원정", _rail)
	_auto_button.name = "AutoExplore"
	_auto_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_auto_button.tooltip_text = "켜면 갈림길과 전투 결과에서 잠시 기다린 뒤 원정대가 다음 행동을 고릅니다."
	_auto_button.pressed.connect(func():
		var expedition := _exp()
		if expedition != null:
			expedition.set_auto_explore(not expedition.auto_explore)
			_update_live())
	_root.resized.connect(_fit_window)


func _place_rail() -> void:
	_rail.reset_size()
	_rail.position = Vector2(_window.size.x - 36 * _window.k - _rail.size.x, -34 * _window.k)


## 준비 중에는 왼쪽에 회관을 함께 보이고, 떠난 뒤에는 창만 가운데에 둔다.
func _fit_window() -> void:
	if not _is_open:
		return
	var view := get_viewport().get_visible_rect().size
	var k := Kit.scale_for(view)
	if not is_equal_approx(k, _window.k):
		_rebuild()   # 글자와 그림 크기가 배율에 묶여 있다
		return
	var side: Vector2 = ((_live.get("size", BIG) as Vector2) * k).min(view - Vector2(40, 90) * k).round()
	var free := view - side
	var hall := _view == View.PREP and free.x - 40 * k > 313
	_window.position = Vector2(free.x - 40 * k if hall else free.x * 0.5, free.y * 0.5 + 14 * k).round()
	_window.size = side
	_window._arrange()
	_place_rail()
	_corner[0].visible = hall
	if hall:
		_corner[0].theme = Kit.theme(Kit.ROOM, k)
		_corner[0].reset_size()
		_corner[0].position = Vector2(28, 26) * k
		_studio.present(&"expedition", _window.position.x)
	else:
		_studio.dismiss()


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

func _say(text: String, parent: Node, points := 14.0, color := Color.TRANSPARENT, head := false) -> Label:
	var l := Kit.label(parent, text, "Head" if head else "")
	l.add_theme_font_size_override("font_size", maxi(12, roundi(points * _window.k)))
	if color.a > 0.0:
		l.add_theme_color_override("font_color", color)
	return l


## 남는 폭을 차지하고 넘치면 줄이는 글.
func _wide(l: Label) -> Label:
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return l


func _box(parent: Node, vertical := true, gap := 8.0) -> BoxContainer:
	var b: BoxContainer = VBoxContainer.new() if vertical else HBoxContainer.new()
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_theme_constant_override("separation", roundi(gap * _window.k))
	parent.add_child(b)
	return b


func _button(text: String, parent: Node, kind := "", action := Callable()) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.theme_type_variation = kind
	if action.is_valid():
		b.pressed.connect(action)
	parent.add_child(b)
	return b


func _bar(parent: Node, ratio: float, color := GREEN, height := 9.0) -> ProgressBar:
	var b := ProgressBar.new()
	b.min_value = 0.0
	b.max_value = 1.0
	b.step = 0.0
	b.value = ratio
	b.show_percentage = false
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.custom_minimum_size = Vector2(0, height * _window.k)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if color != GREEN:
		b.add_theme_stylebox_override("fill", Kit.Style.flat(color, 0, Color("0d0e18"), 1))
	parent.add_child(b)
	return b


func _face(merc_id: String, parent: Node, side: float) -> PanelContainer:
	return _window.socket(parent, Kit.Style.portrait(MercSprite3D.look_for(merc_id)), side)


## 홈에 담긴 그림. 넘치는 데는 잘라 꽉 채운다.
func _framed(parent: Node, picture: Texture2D) -> Control:
	var hole := Kit.board(parent, "Socket")
	hole.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var art := Kit.picture(hole, picture, Vector2.ZERO)
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art.clip_contents = true
	return art


## 그림 안에 선 사람. across = 0~1 가로 자리, lift = 바닥에서 띄운 높이.
func _figure(scene: Control, merc_id: String, across: float, lift: float, height: float) -> TextureRect:
	var k := _window.k
	if _shadow == null:
		var ramp := Gradient.new()
		ramp.colors = PackedColorArray([Color(0.02, 0.02, 0.04, 0.75), Color(0.02, 0.02, 0.04, 0.0)])
		_shadow = GradientTexture2D.new()
		_shadow.gradient = ramp
		_shadow.fill = GradientTexture2D.FILL_RADIAL
		_shadow.fill_from = Vector2(0.5, 0.5)
		_shadow.fill_to = Vector2(0.5, 0.0)
	var under := Kit.picture(scene, _shadow, Vector2.ZERO)
	under.stretch_mode = TextureRect.STRETCH_SCALE
	_stand(under, across, lift - height * 0.05, Vector2(height * 0.72, height * 0.13))
	var texture := Kit.figure(MercSprite3D.look_for(merc_id))
	var person := Kit.picture(scene, texture, Vector2.ZERO)
	var wide := height * (float(texture.get_width()) / texture.get_height() if texture != null else 1.0)
	_stand(person, across, lift, Vector2(wide, height))
	return person


func _stand(c: Control, across: float, lift: float, side: Vector2) -> void:
	var k := _window.k
	c.anchor_left = across
	c.anchor_right = across
	c.anchor_top = 1.0
	c.anchor_bottom = 1.0
	c.offset_left = -side.x * 0.5 * k
	c.offset_right = side.x * 0.5 * k
	c.offset_top = -(lift + side.y) * k
	c.offset_bottom = -lift * k


## 물건 한 칸: 그림, 오른쪽 아래 수량, 아래 이름.
func _prize(parent: Node, id: String, amount: int, side: float, title := "") -> void:
	var cell := _box(parent, true, 4)
	var hole := _window.socket(cell, ItemIcons.texture_for(id), side)
	if amount > 0:
		var n := _say(str(amount), hole, side * 0.3, Kit.CREAM, true)
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		n.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		n.size_flags_vertical = Control.SIZE_FILL
		n.add_theme_color_override("font_outline_color", Color("1a1010"))
		n.add_theme_constant_override("outline_size", maxi(3, roundi(4 * _window.k)))
	if title != "":
		var l := _window.middle(_say(title, cell, 13))
		l.custom_minimum_size.x = (side + 22) * _window.k
		l.clip_text = true
	else:
		hole.tooltip_text = "%s %d" % [_exp().loot_name(id), amount]


func _merc(id: String) -> MercenaryData:
	var roster := get_node_or_null("/root/MercenaryRoster")
	return roster.get_mercenary(id) if roster != null else null


func _merc_name(id: String) -> String:
	var m := _merc(id)
	return m.display_name if m != null else id


static func _clock(seconds: float) -> String:
	var s := maxi(0, ceili(seconds))
	return "%d:%02d" % [s / 60, s % 60]


func _clear_view() -> void:
	Kit.clear(_body)
	Kit.clear(_window.tabs)
	Kit.clear(_supplies)
	_supplies.hide()
	_live.clear()
	_node_buttons.clear()
	_map_canvas = null
	_hover_node = -1


func _rebuild() -> void:
	_clear_view()
	_window.k = Kit.scale_for(get_viewport().get_visible_rect().size)
	_window.theme = Kit.theme(Kit.ROOM, _window.k)
	_rail.add_theme_constant_override("separation", roundi(8 * _window.k))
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
	var k := _window.k
	_window.set_title("원정")
	if sites.size() > 1:
		for id in sites:
			var tab := _window.add_tab(str(e.dungeon_name(id)).get_slice(" ", str(e.dungeon_name(id)).get_slice_count(" ") - 1), _pick_site.bind(id))
			tab.name = "Site_" + id
			tab.set_meta("on", id == _site_id)
	_show_supplies(e)
	var root := _box(_body, false, 18)
	var left := _box(root, true, 9)
	left.custom_minimum_size.x = 364 * k
	_site_side(left)
	var right := _box(root, true, 9)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	# 넷이 서는 자리: 왼쪽부터 뒷줄, 오른쪽 끝이 앞줄
	var scene := _framed(right, load("res://ui/dungeon/hall.png"))
	var rear: Array = e.draft_members().filter(func(x): return not x.front)
	var front: Array = e.draft_members().filter(func(x): return x.front)
	var slots := []
	slots.resize(e.MAX_PARTY)
	for i in rear.size():
		slots[i] = rear[i]
	for i in front.size():
		slots[e.MAX_PARTY - front.size() + i] = front[i]
	for text in ["뒷줄은 앞줄 뒤에서 돕습니다", "앞줄이 먼저 맞습니다"]:
		var hint := _say(text, scene, 13, Color("f0d8c0"))
		hint.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT if text.begins_with("뒷") else Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, roundi(6 * k))
	var split := ColorRect.new()
	split.color = Color("e8b070", 0.8)
	split.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scene.add_child(split)
	_stand(split, maxf(0.5, rear.size() / float(e.MAX_PARTY)), 0, Vector2(1.6, 70))
	var cards := _box(right, false, 8)
	for i in slots.size():
		if slots[i] != null:
			var x: Dictionary = slots[i]
			_figure(scene, str(x.id), (i + 0.5) / slots.size(), 34, 130)
			var swap := _button("뒷줄로" if x.front else "앞줄로", scene, "", e.draft_toggle_row.bind(str(x.id)))
			swap.name = "Row_" + str(x.id)
			swap.add_theme_font_size_override("font_size", maxi(12, roundi(12 * k)))
			_stand(swap, (i + 0.5) / slots.size(), 4, Vector2(66, 27))
			swap.grow_vertical = Control.GROW_DIRECTION_BEGIN
		_party_card(slots[i], cards)

	var low := _box(right, false, 10)
	low.custom_minimum_size.y = 190 * k
	var bench := Kit.board(low, "Card")
	bench.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var resting := _box(bench, true, 6)
	var top := _box(resting, false, 10)
	_say("쉬는 용병", top, 16, Color.TRANSPARENT, true)
	var status := _wide(_say("", top, 13, Kit.ROOM.BAD))
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	status.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_live["status"] = status
	var roll := ScrollContainer.new()
	roll.name = "AvailableMercs"
	roll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	roll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	resting.add_child(roll)
	var row := _box(roll, false, 7)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var available := _availability(e)
	_live["availability"] = available
	_live["next_check"] = 0.15
	for free_first in [true, false]:
		for id in available:
			if (available[id] == "") == free_first:
				_idle_card(_merc(id), row, available[id])
	if available.is_empty():
		_say("남은 용병이 없습니다.", row, 13, Kit.ROOM.MUTED).size_flags_vertical = Control.SIZE_SHRINK_CENTER

	var plan := _box(low, true, 8)
	plan.custom_minimum_size.x = 318 * k
	var sheet := Kit.board(plan, "Paper")
	sheet.theme = Kit.theme(Kit.PAGE, k)
	sheet.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var facts := _box(sheet, true, 3)
	facts.alignment = BoxContainer.ALIGNMENT_CENTER
	_live["until"] = _fact(facts, "해 지기까지")
	_live["fit"] = _fact(facts, "그 안에 둘러볼 곳")
	var keep := _box(facts, false, 6)
	_wide(_say("저절로 돌아오기", keep, 13.5))
	var ratio: float = e.retreat_ratio
	var rule := _button("체력 %d%% 아래" % roundi(ratio * 100) if ratio > 0.0 else "끔", keep)
	rule.name = "RetreatRule"
	rule.add_theme_font_size_override("font_size", maxi(12, roundi(12.5 * k)))
	rule.tooltip_text = "눌러서 기준을 바꿉니다. 원정대 전체의 남은 체력 비율을 기준으로 합니다."
	rule.pressed.connect(func():
		var options: Array = e.RETREAT_CHOICES
		var i := options.find(e.retreat_ratio)
		e.set_retreat_ratio(options[(i + 1) % options.size()]))
	var go := _window.primary(plan, "출정", func():
		var reason: String = e.depart()
		if reason == "":
			_set_view(View.MAP)
		else:
			status.text = reason)
	go.name = "Depart"
	go.add_theme_font_size_override("font_size", maxi(12, roundi(22 * k)))
	_live["go"] = go


## 던전 그림과 이름, 얻는 것(물음표를 누르면 규칙).
func _site_side(left: Control) -> void:
	var e := _exp()
	var k := _window.k
	_framed(left, load("res://ui/dungeon/%s.png" % (_site_id if ResourceLoader.exists("res://ui/dungeon/%s.png" % _site_id) else "ne_ruins")))
	var head := _box(left, false, 8)
	_wide(_say(e.dungeon_name(_site_id), head, 23, Color.TRANSPARENT, true))
	_say("위험도 %d" % (e.dungeon_tier(_site_id) + 1), head, 16, Kit.ROOM.BAD, true).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var boss := str(e.CRYPT_WARDEN.name if _site_id == "ne_crypt" else e.ENEMY_TYPES.warden.name)
	_say("모두 %d층, 끝에서 %s 기다립니다" % [DungeonNodeMap.LAYERS, boss + ("이" if (boss.unicode_at(boss.length() - 1) - 0xAC00) % 28 else "가")], left, 13.5, Kit.ROOM.MUTED)
	var card := Kit.board(left, "Card")
	card.custom_minimum_size.y = 152 * k
	var column := _box(card, true, 7)
	var top := _box(column, false, 6)
	_wide(_say("조심할 것" if _rules_expanded else "얻는 것", top, 16, Color.TRANSPARENT, true))
	var ask := _button("규칙" if not _rules_expanded else "얻는 것", top, "", func():
		_rules_expanded = not _rules_expanded
		_rebuild())
	ask.name = "ExpeditionRules"
	ask.add_theme_font_size_override("font_size", maxi(12, roundi(12.5 * k)))
	if _rules_expanded:
		_say("쓰러진 용병은 영영 돌아오지 못합니다. 해가 진 뒤에 돌아오면 룬을 뺀 전리품의 절반을 잃습니다.", column, 13, Kit.ROOM.BAD).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_say("%d곳을 넘기면 한 곳마다 밤에 %d%%씩 느려집니다. 목욕탕에서 풀 수 있습니다." % [e.FATIGUE_FREE, roundi(e.FATIGUE_STEP * 100)], column, 13, Kit.ROOM.MUTED).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		return
	var row := _box(column, false, 0)
	for prize in PRIZES:
		_prize(row, prize[0], 0, 52, prize[1])
		row.get_child(-1).size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _show_supplies(e: Node) -> void:
	var row := _box(_supplies, false, 12)
	var food := 0
	for id in e.available_foods():
		food += int(e.food_stock(id))
	var potions := 0
	for id in e.available_potions():
		potions += int(e.potion_stock(id))
	Kit.price(row, "meal_hearty_stew", food, _window.k)
	Kit.price(row, "healing_potion", potions, _window.k)
	_supplies.show()


func _pick_site(id: String) -> void:
	_site_id = id
	_rebuild()


func _build_no_site() -> void:
	var k := _window.k
	_window.set_title("원정")
	_live["size"] = Vector2(560, 330)
	var exploration := get_node_or_null("/root/ExplorationManager")
	var scouting: bool = exploration != null and exploration.is_exploring(exploration.RUINS_REGION)
	var root := _box(_body, true, 14)
	var sheet := Kit.board(root, "Paper")
	sheet.theme = Kit.theme(Kit.PAGE, k)
	sheet.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var column := _box(sheet, true, 8)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	_window.middle(_say("북동쪽 폐허", column, 25, Color.TRANSPARENT, true))
	var msg := _window.middle(_say("정찰대가 길을 살피고 있습니다" if scouting else "아직 길을 모릅니다. 정찰을 보내면 원정을 떠날 수 있습니다.", column, 15))
	msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if scouting:
		_live["scouting"] = _window.middle(_say("", column, 22, Kit.PAGE.ACCENT, true))
		_live["scout_progress"] = _bar(root, 0, AMBER, 16)
	elif exploration != null:
		var b := _window.primary(root, "정찰 보내기", func():
			exploration.start_exploration(exploration.RUINS_REGION)
			_rebuild())
		b.name = "ScoutRuins"
		b.disabled = not exploration.can_start_exploration(exploration.RUINS_REGION)


func _idle_card(m: MercenaryData, parent: Node, block: String) -> void:
	var b := _window.card(parent, Kit.Style.portrait(MercSprite3D.look_for(m.id)), m.display_name)
	b.name = "Idle_" + m.id
	b.toggle_mode = false
	b.size_flags_horizontal = Control.SIZE_FILL
	b.custom_minimum_size.x = 92 * _window.k
	b.disabled = block != ""
	var hurt := MercCare3D.is_wounded(m)
	_window.note(b, "못 감" if block != "" else ("다침" if hurt else "Lv.%d" % m.level), block == "" and not hurt)
	b.get_meta("art").modulate = Color.WHITE if block == "" else Color(0.55, 0.5, 0.5)
	b.tooltip_text = "%s · %s · Lv.%d\n체력 %d/%d · 공격 %d\n%s" % [m.display_name, m.get_class_name_ko(), m.level, MercCare3D.hp(m), m.max_hp, m.attack_damage, block if block != "" else "눌러서 원정대에 넣기"]
	var id := m.id
	b.pressed.connect(func():
		var reason: String = _exp().draft_add(id)
		if reason != "" and _live.has("status"):
			_live["status"].text = reason)


func _party_card(x: Variant, parent: Node) -> void:
	var e := _exp()
	var k := _window.k
	var card := Kit.board(parent, "Card")
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.custom_minimum_size = Vector2(0, 112 * k)
	var m := _merc(str(x.id)) if x != null else null
	if m == null:
		var hint := _window.middle(_say("빈 자리", card, 14, Kit.ROOM.DISABLED_TEXT))
		hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		return
	var column := _box(card, true, 6)
	var line := _box(column, false, 4)
	_wide(_say(m.display_name, line, 16, Color.TRANSPARENT, true)).tooltip_text = m.display_name
	var id := str(x.id)
	var out_b := _button("×", line, "Round", e.draft_remove.bind(id))
	out_b.name = "Remove_" + id
	out_b.tooltip_text = "원정대에서 빼기"
	out_b.add_theme_font_size_override("font_size", maxi(12, roundi(14 * k)))
	out_b.custom_minimum_size = Vector2.ONE * 23 * k
	out_b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_bar(column, MercCare3D.hp_ratio(m), GREEN if MercCare3D.hp_ratio(m) > 0.5 else AMBER, 8).tooltip_text = "체력 %d/%d" % [MercCare3D.hp(m), m.max_hp]
	var slots := _box(column, false, 5)
	slots.alignment = BoxContainer.ALIGNMENT_CENTER
	var food := str(x.food)
	var info := "음식 · 첫 전투에 먹습니다"
	if Meals.is_meal(food):
		info = Meals.meal_name(food) + " · " + Meals.describe(food)
	elif not food.is_empty():
		info = str(FOOD_NAMES.get(food, food))
	var fb := _slot(slots, food, "음식", info)
	if food.is_empty() and not e.available_foods().any(func(item): return e.food_stock(item) > e.draft_use(item)):
		fb.disabled = true
		fb.tooltip_text = "더 나눠 줄 음식이 없습니다."
	fb.pressed.connect(func(): e.draft_cycle_food(id))
	var pots: Array = x.potions
	for i in e.POTION_SLOTS:
		var pid := str(pots[i]) if i < pots.size() else ""
		var data := PotionData.get_definition(pid)
		var pb := _slot(slots, pid, "포션", data.display_name if data != null else "포션 · 치유는 체력 30% 아래에서, 힘과 철갑은 싸움을 시작할 때 저절로 마십니다.")
		if pid.is_empty() and not e.available_potions().any(func(item): return e.potion_stock(item) > e.draft_use(item)):
			pb.disabled = true
			pb.tooltip_text = "더 나눠 줄 포션이 없습니다."
		var slot_i: int = i
		pb.pressed.connect(func(): e.draft_cycle_potion(id, slot_i))


func _slot(parent: Node, item_id: String, empty_text: String, tip: String) -> Button:
	var k := _window.k
	var b := _button("", parent)
	b.custom_minimum_size = Vector2.ONE * 39 * k
	b.tooltip_text = tip
	for state in ["normal", "hover", "pressed", "disabled"]:
		b.add_theme_stylebox_override(state, Timber.box("socket_on" if state in ["hover", "pressed"] else "socket", k * 1.25, 5 * k))
	var tex := ItemIcons.texture_for(item_id) if item_id != "" else null
	if tex != null:
		b.icon = tex
		b.expand_icon = true
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	else:
		b.text = empty_text if item_id == "" else item_id.left(2)
		b.add_theme_font_size_override("font_size", maxi(12, roundi(12 * k)))
		b.add_theme_color_override("font_color", Kit.ROOM.MUTED)
	return b


## 양피지 위 한 줄. 값 이름표를 돌려준다.
func _fact(parent: Node, title: String, points := 17.0) -> Label:
	var row := _box(parent, false, 6)
	_wide(_say(title, row, 13.5))
	return _say("", row, points, Color.TRANSPARENT, true)


# ── ② 던전 지도 ──────────────────────────────────────────────

func _build_map() -> void:
	var e := _exp()
	if e == null or e.map == null:
		_view = View.PREP
		_build_prep()
		return
	var k := _window.k
	_window.set_title(e.dungeon_name())
	var root := _box(_body, false, 18)
	var sheet := Kit.board(root, "Paper")
	sheet.theme = Kit.theme(Kit.PAGE, k)
	sheet.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var column := _box(sheet, true, 4)
	var head := _box(column, false, 12)
	_say("입구" if e.current_node < 0 else "%d층" % (e.current_layer() + 1), head, 24, Color.TRANSPARENT, true)
	_say("모두 %d층" % DungeonNodeMap.LAYERS, head, 14, Kit.PAGE.MUTED).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var info := _wide(_say("", head, 14))
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_live["map_info"] = info
	_map_canvas = Control.new()
	_map_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_map_canvas.draw.connect(_draw_map)
	_map_canvas.resized.connect(_place_nodes)
	column.add_child(_map_canvas)
	for node in e.map.nodes:
		_map_node_button(int(node.id))
	var legend := _box(column, false, 7)
	for kind in [DungeonNodeMap.BATTLE, DungeonNodeMap.ELITE, DungeonNodeMap.TREASURE, DungeonNodeMap.REST, DungeonNodeMap.GHOST]:
		Kit.picture(legend, _glyph(kind), Vector2.ONE * 22 * k).self_modulate = NODE_INKS[kind]
		_wide(_say(DungeonNodeMap.TYPE_NAMES[kind], legend, 13.5))
	_side_panel(root)
	_place_nodes.call_deferred()


## 직접 그리는 그림은 붙들고 있지 않으면 풀려나 흰 네모가 된다.
func _glyph(kind: String) -> Texture2D:
	if not _glyphs.has(kind):
		_glyphs[kind] = load("res://ui/icons/nodes/%s.png" % kind)
	return _glyphs[kind]


func _node_radius(id: int) -> float:
	var e := _exp()
	return (42.0 if e.map.node_type(id) == DungeonNodeMap.BOSS else (31.0 if id in e.choices() else 26.0)) * _window.k


func _map_node_button(id: int) -> void:
	var e := _exp()
	var k := _window.k
	var kind: String = e.map.node_type(id)
	var revealed: bool = e.map.is_revealed(id, e.current_layer())
	var is_choice: bool = id in e.choices()
	var here: bool = id == e.current_node
	var done: bool = id in e.visited and not here
	var boss := kind == DungeonNodeMap.BOSS
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.name = "Route_%d" % id
	var r := _node_radius(id)
	b.size = Vector2.ONE * r * 2.0
	var fill := Color("9c2f24") if boss else (Color("dcb87c") if done or here else Color("fdf1d2"))
	for state in ["normal", "hover", "pressed", "disabled"]:
		var face: StyleBoxFlat = Kit.Style.flat(fill.lightened(0.35) if state in ["hover", "pressed"] else fill, 0, INK, maxi(2, roundi(2.4 * k)))
		face.set_corner_radius_all(ceili(r))
		face.corner_detail = 16
		b.add_theme_stylebox_override(state, face)
	b.draw.connect(func():
		var middle := b.size * 0.5
		if revealed or boss:
			var half := r * 0.64
			var tint: Color = NODE_INKS[kind]
			b.draw_texture_rect(_glyph(kind), Rect2(middle - Vector2.ONE * half, Vector2.ONE * half * 2.0), false, Color(tint, 0.45) if done else tint)
		else:
			var font: Font = Kit.Style.head()
			var points := roundi(22 * k)
			b.draw_string(font, middle + Vector2(-r, points * 0.34), "?", HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, points, Color("8c6a4a"))
		if done:
			b.draw_polyline(PackedVector2Array([middle + Vector2(-9, 17) * k, middle + Vector2(-1, 25) * k, middle + Vector2(14, 7) * k]), Color("4e7430"), 4.5 * k, true)
		if here:
			_flag(b, middle + Vector2(2, -r * 0.55)))
	b.disabled = not is_choice
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if is_choice else Control.CURSOR_ARROW
	b.mouse_entered.connect(func(): _hover_node = id; _update_live())
	b.mouse_exited.connect(func():
		if _hover_node == id:
			_hover_node = -1
			_update_live())
	b.pressed.connect(func(): e.enter_node(id))
	_map_canvas.add_child(b)
	_node_buttons[id] = b


func _flag(on: Control, foot: Vector2) -> void:
	var k := _window.k
	var top := foot - Vector2(0, 44 * k)
	on.draw_line(foot, top, Color("2a1a12"), 3.4 * k, true)
	on.draw_colored_polygon(PackedVector2Array([top, top + Vector2(29, 9) * k, top + Vector2(0, 19) * k]), Color("2a1a12"))
	on.draw_colored_polygon(PackedVector2Array([top + Vector2(1.5, 3) * k, top + Vector2(23, 9) * k, top + Vector2(1.5, 15.5) * k]), RED)


func _node_center(id: int) -> Vector2:
	var e := _exp()
	if _map_canvas == null or e == null or e.map == null:
		return Vector2.ZERO
	var k := _window.k
	var p: Vector2 = e.map.map_position(id)
	var last := float(DungeonNodeMap.LAYERS)
	# 층 가운데 값(0.5칸)을 펴서 첫 층은 왼쪽, 보스는 오른쪽 끝에 닿게 한다.
	var across := (p.x * last - 0.5) / (last - 1.0)
	var area := Rect2(72 * k, 34 * k, _map_canvas.size.x - 122 * k, _map_canvas.size.y - 66 * k)
	return area.position + Vector2(across, p.y) * area.size + Vector2(0, sin(id * 2.1) * 9.0 * k)


func _entrance() -> Vector2:
	return Vector2(16 * _window.k, _map_canvas.size.y / 2.0) if _map_canvas != null else Vector2.ZERO


func _place_nodes() -> void:
	if _map_canvas == null:
		return
	for id in _node_buttons:
		var b: Button = _node_buttons[id]
		b.position = (_node_center(id) - b.size / 2.0).round()
	_map_canvas.queue_redraw()


func _draw_map() -> void:
	var e := _exp()
	if e == null or e.map == null or _map_canvas == null:
		return
	var k := _window.k
	var map: DungeonNodeMap = e.map
	var path: Array = [-1] + e.visited
	var choices: Array = e.choices()
	for id in map.layer_nodes(0):
		_line(_entrance(), _node_center(id), 8 * k, _node_radius(id), path.back() == -1 and id in choices, path.size() > 1 and path[1] == id)
	for node in map.nodes:
		for to in node.links:
			var i := path.find(int(node.id))
			var walked: bool = i >= 0 and i + 1 < path.size() and int(path[i + 1]) == int(to)
			_line(_node_center(int(node.id)), _node_center(int(to)), _node_radius(int(node.id)), _node_radius(int(to)), int(node.id) == e.current_node and int(to) in choices, walked)
	_map_canvas.draw_circle(_entrance(), 6 * k, INK, true, -1.0, true)
	for id in choices:
		_map_canvas.draw_circle(_node_center(id), _node_radius(id) + 6 * k, RED, true, -1.0, true)
		_map_canvas.draw_circle(_node_center(id), _node_radius(id) + 3 * k, Color("fdf1d2"), true, -1.0, true)
	if e.current_node < 0:
		_flag(_map_canvas, _entrance())


## 두 자리 사이의 조금 휜 길. 지나온 길은 굵게, 고를 수 있는 길은 붉은 토막, 나머지는 가는 점선.
func _line(a: Vector2, b: Vector2, from: float, to: float, next: bool, walked: bool) -> void:
	var k := _window.k
	var span := a.distance_to(b)
	var gap := 9.0 * k
	var start := from + gap
	var stop := span - to - gap
	if stop <= start:
		return
	var side := (b - a).normalized().orthogonal()
	var at := func(t: float) -> Vector2: return a.lerp(b, t / span) + side * sin(t / span * TAU + a.x) * 5.0 * k
	var dash := (13.0 if next else 4.5) * k
	var step := (20.0 if next else 11.0) * k
	if walked:
		var points := PackedVector2Array()
		for i in 15:
			points.append(at.call(lerpf(start, stop, i / 14.0)))
		_map_canvas.draw_polyline(points, INK, 4.4 * k, true)
		return
	var t := start
	while t < stop:
		_map_canvas.draw_line(at.call(t), at.call(minf(t + dash, stop)), RED if next else Color(INK, 0.5), (4.4 if next else 1.8) * k, true)
		t += step


func _side_panel(parent: Node) -> void:
	var e := _exp()
	var k := _window.k
	var side := _box(parent, true, 9)
	side.custom_minimum_size.x = 292 * k
	var team := Kit.board(side, "Card")
	var rows := _box(team, true, 4)
	var top := _box(rows, false, 8)
	_wide(_say("원정대", top, 16, Color.TRANSPARENT, true))
	_live["potions"] = _say("", top, 13, Kit.ROOM.MUTED)
	_party_bars(rows, "side_hp")
	var bag := Kit.board(side, "Card")
	bag.name = "CarriedLoot"
	bag.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bag.custom_minimum_size.y = 118 * k
	var got := _box(bag, true, 6)
	_say("지금까지 얻은 것", got, 16, Color.TRANSPARENT, true)
	if e.loot.is_empty():
		_say("아직 없습니다", got, 13.5, Kit.ROOM.MUTED)
	else:
		_loot_grid(got, e.loot, 46, 4)
	var sun := _box(side, false, 6)
	_wide(_say("해 지기까지", sun, 14, Kit.ROOM.MUTED))
	_live["sun_line"] = _say("", sun, 20, Color.TRANSPARENT, true)
	_live["sun"] = _bar(side, 0.0, AMBER, 7)
	if e.state == e.State.CHOOSING:
		_say("한 곳 더 들르고 돌아오면", side, 13.5, Kit.ROOM.MUTED)
	var step := _say("", side, 14)
	step.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_live["step"] = step
	if e.state in [e.State.IN_NODE, e.State.NODE_DONE]:
		var back := _button("결과 보기" if e.state == e.State.NODE_DONE else ("전투로 돌아가기" if e.battle != null else "탐색으로 돌아가기"), side, "", _set_view.bind(View.NODE))
		back.name = "BackToBattle"
		back.custom_minimum_size.y = 44 * k
	var home := _window.primary(side, "", e.return_home)
	home.name = "ReturnHome"
	home.add_theme_font_size_override("font_size", maxi(12, roundi(15 * k)))
	home.visible = e.can_return()
	home.disabled = not e.can_return()
	_live["home"] = home


## 얻은 물건 칸들. 많으면 굴려 본다.
func _loot_grid(parent: Node, loot: Dictionary, side: float, columns: int, named := false) -> void:
	var roll := ScrollContainer.new()
	roll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	roll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(roll)
	var grid := GridContainer.new()
	grid.columns = columns
	for way in ["h_separation", "v_separation"]:
		grid.add_theme_constant_override(way, roundi((10 if named else 6) * _window.k))
	roll.add_child(grid)
	for id in loot:
		_prize(grid, str(id), int(loot[id]), side, _exp().loot_name(str(id)) if named else "")


func _party_bars(parent: Node, key: String) -> void:
	var e := _exp()
	var k := _window.k
	var bars := {}
	for p in e.party:
		var row := _box(parent, false, 8)
		_face(str(p.id), row, 27).modulate = Color.WHITE if p.alive else Color(0.5, 0.42, 0.42)
		var title := _wide(_say(_merc_name(str(p.id)), row, 14, Color.TRANSPARENT if p.alive else Kit.ROOM.BAD))
		title.custom_minimum_size.x = 50 * k
		title.size_flags_stretch_ratio = 0.8
		var bar := _bar(row, float(p.hp) / float(maxi(1, int(p.max_hp))))
		var num := _say("", row, 12.5, Kit.ROOM.MUTED)
		num.custom_minimum_size.x = 58 * k
		num.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		bars[str(p.id)] = [bar, num, title]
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
	_window.set_title("%d층, %s" % [layer, place])
	if e.battle != null:
		_build_battle(kind, place, depth)
	else:
		_build_event(kind)


func _build_battle(kind: String, place: String, depth: int) -> void:
	var e := _exp()
	var k := _window.k
	var battle: DungeonPanelBattle = e.battle
	var root := _box(_body, true, 12)
	var hole := Kit.board(root, "Socket")
	hole.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var stage := BattleStage.new()
	stage.name = "BattleStage"
	hole.add_child(stage)
	stage.setup(battle, str(e.dungeon_id), place, kind == DungeonNodeMap.BOSS, depth)
	stage.custom_minimum_size.y = 0
	var low := _box(root, false, 10)
	low.custom_minimum_size.y = 236 * k
	var skills := {}
	var bottles := []
	var bars := {}
	for p in e.party:
		var unit := {}
		for u in battle.party:
			if str(u.merc_id) == str(p.id):
				unit = u
		_fighter(low, p, unit, bars, skills, bottles)
	_live["node_hp"] = bars
	_live["skill_buttons"] = skills
	_live["bottles"] = bottles
	var right := _box(low, true, 9)
	right.custom_minimum_size.x = 286 * k
	var sheet := Kit.board(right, "Paper")
	sheet.theme = Kit.theme(Kit.PAGE, k)
	sheet.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var column := _box(sheet, true, 3)
	_say("먼저 노릴 적", column, 16, Color.TRANSPARENT, true).tooltip_text = "다시 누르면 풀립니다"
	var roll := ScrollContainer.new()
	roll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	roll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(roll)
	var list := _box(roll, true, 2)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var targets := []
	for index in battle.enemies.size():
		targets.append(_target_row(list, battle, index))
	_live["enemy_targets"] = targets
	var foot := _box(right, false, 8)
	var map_b := _button("지도", foot, "", _set_view.bind(View.MAP))
	map_b.name = "ViewRoute"
	map_b.custom_minimum_size.y = 58 * k
	map_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_b.add_theme_font_override("font", Kit.Style.head())
	map_b.add_theme_font_size_override("font_size", maxi(12, roundi(17 * k)))
	var retreat := _window.primary(foot, "철수", e.retreat_from_battle)
	retreat.name = "BattleRetreat"
	retreat.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	retreat.tooltip_text = "이번 전투를 그만두고 앞서 얻은 것을 들고 돌아갑니다."


## 싸우는 한 사람: 얼굴과 체력, 바로 쓸 수 있는 스킬, 남은 포션.
func _fighter(parent: Node, p: Dictionary, unit: Dictionary, bars: Dictionary, skills: Dictionary, bottles: Array) -> void:
	var k := _window.k
	var card := Kit.board(parent, "Card")
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var column := _box(card, true, 9)
	var top := _box(column, false, 9)
	_face(str(p.id), top, 62)
	var words := _box(top, true, 2)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	var title := _wide(_say(_merc_name(str(p.id)), words, 17, Color.TRANSPARENT, true))
	var number := _say("", words, 13, Kit.ROOM.MUTED)
	bars[str(p.id)] = [_bar(words, 1.0), number, title]
	if unit.is_empty():
		return
	var slot := int(unit.slot)
	var skill: Dictionary = _exp().battle.next_skill(slot)
	var cast := _box(column, false, 9)
	cast.size_flags_vertical = Control.SIZE_EXPAND_FILL
	if skill.is_empty():
		_say("쓸 스킬이 없습니다", cast, 13, Kit.ROOM.MUTED).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	else:
		var b := _button("", cast)
		b.name = "UseSkill%d" % slot
		b.custom_minimum_size = Vector2.ONE * 62 * k
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		for state in ["normal", "hover", "pressed", "disabled"]:
			b.add_theme_stylebox_override(state, Timber.box("socket" if state == "disabled" else "socket_on", k * 1.25))
		var art := Kit.picture(b, Kit.skill_icon(str(skill.id), str(skill.kind)), Vector2.ZERO)
		art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, roundi(6 * k))
		var wait := _window.middle(_say("", b, 26, Kit.CREAM, true))
		wait.set_anchors_preset(Control.PRESET_FULL_RECT)
		wait.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		wait.add_theme_color_override("font_outline_color", Color("1a1010"))
		wait.add_theme_constant_override("outline_size", maxi(4, roundi(6 * k)))
		b.pressed.connect(func():
			_exp().battle.use_skill(slot)
			_update_live())
		var lines := _box(cast, true, 1)
		lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lines.alignment = BoxContainer.ALIGNMENT_CENTER
		var skill_name := _wide(_say("", lines, 14.5, Color.TRANSPARENT, true))
		var state_label := _wide(_say("", lines, 13, Kit.ROOM.MUTED))
		skills[slot] = [b, art, wait, skill_name, state_label]
	var bottle := _box(column, false, 7)
	var hole := _window.socket(bottle, ItemIcons.texture_for("healing_potion"), 22)
	bottles.append([_wide(_say("", bottle, 13, Kit.ROOM.MUTED)), hole, unit])


func _target_row(parent: Node, battle: DungeonPanelBattle, index: int) -> Array:
	var k := _window.k
	var b := _button("", parent)
	b.name = "FocusTarget%d" % index
	b.toggle_mode = true
	b.custom_minimum_size.y = 32 * k
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		b.add_theme_stylebox_override(state, Kit.Style.flat({"hover": Color("e6c78f", 0.6), "pressed": Color("dcb478"), "hover_pressed": Color("dcb478")}.get(state, Color.TRANSPARENT), 3 * k))
	var row := _box(b, false, 8)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, roundi(6 * k))
	var dot := Panel.new()
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dot.custom_minimum_size = Vector2.ONE * 15 * k
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(dot)
	var title := _wide(_say(str(battle.enemies[index].name), row, 14))
	title.size_flags_stretch_ratio = 1.3
	var bar := _bar(row, 1.0, BLOOD)
	b.pressed.connect(func():
		battle.set_focus_target(-1 if battle.focus_target == index else index)
		_update_live())
	return [b, title, bar, dot]


## 싸움이 아닌 곳, 또는 싸움이 끝난 자리.
func _build_event(kind: String) -> void:
	var e := _exp()
	var k := _window.k
	var busy: bool = e.state == e.State.IN_NODE
	_live["size"] = SMALL
	var root := _box(_body, false, 16)
	var left := _box(root, true, 10)
	left.custom_minimum_size.x = 292 * k
	var art := _framed(left, load("res://ui/dungeon/%s.png" % (str(e.dungeon_id) if ResourceLoader.exists("res://ui/dungeon/%s.png" % e.dungeon_id) else "ne_ruins")))
	art.self_modulate = Color(0.42, 0.4, 0.46)
	var mark := Kit.picture(art, _glyph(kind), Vector2.ZERO)
	mark.self_modulate = Color("f7e6bd")
	mark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, roundi(26 * k))
	var team := Kit.board(left, "Card")
	var rows := _box(team, true, 6)
	_party_bars(rows, "node_hp")
	var right := _box(root, true, 10)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sheet := Kit.board(right, "Paper")
	sheet.theme = Kit.theme(Kit.PAGE, k)
	sheet.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var column := _box(sheet, true, 7)
	if busy:
		_say("살펴보는 중", column, 23, Color.TRANSPARENT, true)
		_say(DungeonNodeMap.TYPE_HINTS.get(kind, ""), column, 15)
		_live["event_bar"] = _bar(column, 0.0, AMBER, 14)
	else:
		_say("이곳에서 얻은 것" if not e.node_loot.is_empty() else "더 볼 것이 없습니다", column, 23, Color.TRANSPARENT, true)
		if not e.node_loot.is_empty():
			var flow := HFlowContainer.new()
			column.add_child(flow)
			for id in e.node_loot:
				_prize(flow, str(id), int(e.node_loot[id]), 56, e.loot_name(str(id)))
		var log := RichTextLabel.new()
		log.bbcode_enabled = true
		log.scroll_following = true
		log.size_flags_vertical = Control.SIZE_EXPAND_FILL
		log.add_theme_font_size_override("normal_font_size", maxi(12, roundi(13 * k)))
		log.add_theme_color_override("default_color", Kit.PAGE.TEXT)
		column.add_child(log)
		_live["log"] = log
		_live["log_count"] = -1
	var foot := _box(right, false, 10)
	if busy:
		var map_b := _button("지도", foot, "", _set_view.bind(View.MAP))
		map_b.name = "ViewRoute"
		map_b.custom_minimum_size = Vector2(130, 50) * k
		return
	_live["decide_hint"] = _say("", right, 14, Kit.ROOM.MUTED)
	right.move_child(_live["decide_hint"], 1)
	var home := _button("마을로 돌아가기", foot, "", e.return_home)
	home.name = "ReturnHome"
	home.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	home.add_theme_font_override("font", Kit.Style.head())
	home.add_theme_font_size_override("font_size", maxi(12, roundi(16 * k)))
	var go := _window.primary(foot, "더 들어가기", func():
		if e.continue_on():
			_set_view(View.MAP))
	go.name = "ContinueExploring"
	go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	go.disabled = not e.can_continue()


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
	var k := _window.k
	var s: Dictionary = e.last_summary
	var wiped := bool(s.get("wiped", false))
	var late := bool(s.get("late", false))
	var fallen: Array = s.get("fallen", [])
	var survivors: Array = s.get("survivors", []).filter(func(id): return _merc(str(id)) != null) if not wiped else []
	var loot: Dictionary = s.get("loot", {}) if not wiped else {}
	var fatigue := float(s.get("fatigue", 1.0))
	_window.set_title("원정대 전멸" if wiped else ("늦은 귀환" if late else "원정대 귀환"))
	var root := _box(_body, false, 18)
	var left := _box(root, true, 8)
	left.custom_minimum_size.x = 364 * k
	var scene := _framed(left, load("res://ui/dungeon/gate.png"))
	scene.self_modulate = Color(0.32, 0.34, 0.5) if wiped or late else Color.WHITE
	# 뒤에 둘, 앞에 둘
	var spots := [[0.33, 20.0, 176.0], [0.70, 18.0, 176.0], [0.16, 92.0, 142.0], [0.86, 90.0, 142.0]]
	for i in range(mini(survivors.size(), spots.size()) - 1, -1, -1):
		_figure(scene, str(survivors[i]), spots[i][0] if survivors.size() > 1 else 0.5, spots[i][1], spots[i][2])
	var words := "아무도 돌아오지 못했습니다" if wiped else ("모두 돌아왔습니다" if fallen.is_empty() else "%d명이 돌아왔습니다" % survivors.size())
	_wide(_say(words, left, 23, Kit.ROOM.BAD if wiped else Color.TRANSPARENT, true))
	_say("%s에서 %d곳을 둘러봤습니다.%s" % [e.dungeon_name(str(s.get("dungeon_id", ""))), int(s.get("nodes", 0)), " 끝의 주인을 쓰러뜨렸습니다." if s.get("boss", false) else ""], left, 14, Kit.ROOM.MUTED).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var why := ""
	if wiped:
		why = "들고 있던 것도 모두 잃었습니다."
	elif late:
		why = "밤이 되고 %d초 뒤에 닿았습니다. 룬을 뺀 전리품의 절반을 잃었습니다." % int(e.LATE_DELAY)
	elif s.get("auto", false):
		why = "정해 둔 대로 저절로 돌아왔습니다."
	if why != "":
		_say(why, left, 14, Kit.ROOM.BAD if wiped or late else Color.TRANSPARENT).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	var right := _box(root, true, 11)
	right.name = "ReturnReport"
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sheet := Kit.board(right, "Paper")
	sheet.theme = Kit.theme(Kit.PAGE, k)
	sheet.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var column := _box(sheet, true, 9)
	if not wiped:
		_say("가져온 것", column, 23, Color.TRANSPARENT, true)
		if loot.is_empty():
			_say("빈손으로 돌아왔습니다.", column, 15)
		else:
			_loot_grid(column, loot, 88 if loot.size() <= 5 else 58, 5 if loot.size() <= 5 else 7, true)
	if not fallen.is_empty():
		_say("돌아오지 못한 사람", column, 23 if wiped else 17, Kit.PAGE.BAD, true)
		var row := _box(column, false, 14)
		for id in fallen:
			var who := _box(row, true, 3)
			_face(str(id), who, 84 if wiped else 44).modulate = Color(0.62, 0.6, 0.66)
			_window.middle(_say(_merc_name(str(id)), who, 14))
		_say("추모관의 기록부에 이름이 올랐습니다.", column, 14, Kit.PAGE.MUTED)
	if not survivors.is_empty():
		_tonight(right, survivors, fatigue, late)
	var foot := _box(right, false, 10)
	var again := func():
		e.last_summary = {}
		_set_view(View.PREP)
	var plain := [["다시 준비", "PrepareAgain", again]]
	if fatigue < 1.0 and not late and not wiped and GameTime.get_phase() == GameTime.Phase.DAY:
		plain.push_front(["목욕탕으로", "GoToBath", func():
			var care := get_tree().get_first_node_in_group("care_ui")
			close()
			if care != null:
				care.open_section("bath")])
	for entry in plain:
		var b := _button(entry[0], foot, "", entry[2])
		b.name = entry[1]
		b.custom_minimum_size.y = 62 * k
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_override("font", Kit.Style.head())
		b.add_theme_font_size_override("font_size", maxi(12, roundi(17 * k)))
	var town := _window.primary(foot, "마을로", close)
	town.name = "ReturnToVillage"
	town.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	town.size_flags_stretch_ratio = 1.3


func _tonight(parent: Node, survivors: Array, fatigue: float, late: bool) -> void:
	var card := Kit.board(parent, "Card")
	var column := _box(card, true, 9)
	var head := _box(column, false, 8)
	_wide(_say("오늘 밤", head, 17, Color.TRANSPARENT, true))
	if fatigue < 1.0:
		_say("지쳐서 공격과 이동이 %d%% 느립니다" % roundi((1.0 - fatigue) * 100), head, 14, Kit.ROOM.BAD)
	var row := _box(column, false, 10)
	var hurt := PackedStringArray()
	for id in survivors:
		var m := _merc(str(id))
		var cell := _box(row, false, 8)
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_face(m.id, cell, 52)
		var lines := _box(cell, true, 1)
		lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_wide(_say(m.display_name, lines, 15, Color.TRANSPARENT, true))
		var ratio := MercCare3D.hp_ratio(m)
		var wounded := MercCare3D.is_wounded(m)
		_say("다침" if wounded else "괜찮음", lines, 13, Kit.ROOM.BAD if wounded else Kit.ROOM.MUTED)
		_bar(lines, ratio, GREEN if ratio > 0.5 else AMBER, 8)
		cell.tooltip_text = "체력 %d/%d" % [MercCare3D.hp(m), m.max_hp]
		if wounded:
			hurt.append(m.display_name)
	var advice := PackedStringArray()
	if fatigue < 1.0 and not late:
		advice.append("목욕탕에서 씻으면 피로가 풀립니다.")
	if not hurt.is_empty():
		advice.append("다친 사람은 치료소에 누울 수 있습니다.")
	if not advice.is_empty():
		_wide(_say(" ".join(advice), column, 13.5, Kit.ROOM.MUTED))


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
		(_live.scouting as Label).text = "%d%%" % roundi(progress * 100)
		(_live.scout_progress as ProgressBar).value = progress
	if _live.has("fit"):
		var n: int = e.nodes_before_sunset(true)
		(_live["fit"] as Label).text = "%d곳쯤" % mini(n, DungeonNodeMap.LAYERS)
		(_live["until"] as Label).text = _clock(e.time_to_sunset())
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
		(_live["sun_line"] as Label).text = _clock(left) if e.state != e.State.LATE else "해가 졌습니다"
		(_live["potions"] as Label).text = "남은 포션 %d병" % e.potions_left()
		var step: Label = _live["step"]
		var home: Button = _live["home"]
		var home_seconds: float = e.projected_return_seconds()
		if home_seconds >= 0.0:
			home.text = "지금 귀환 · " + _return_forecast(home_seconds, left)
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
				info.text = "%s · %s" % [DungeonNodeMap.TYPE_NAMES[kind], DungeonNodeMap.TYPE_HINTS[kind]]
			else:
				info.text = "한 층 더 가까워지면 이곳의 정체가 드러납니다."
		elif e.state == e.State.CHOOSING:
			info.text = "붉은 길 끝에서 다음에 갈 곳을 고르세요"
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
		for index in _live["enemy_targets"].size():
			var row: Array = _live["enemy_targets"][index]
			var enemy: Dictionary = e.battle.enemies[index]
			var focused: bool = e.battle.focus_target == index and enemy.alive
			(row[0] as Button).disabled = not enemy.alive
			(row[0] as Button).set_pressed_no_signal(focused)
			(row[0] as Button).tooltip_text = "%s  %d/%d" % [enemy.name, int(enemy.hp), int(enemy.max_hp)]
			(row[1] as Label).modulate.a = 1.0 if enemy.alive else 0.45
			(row[2] as ProgressBar).value = float(enemy.hp) / maxf(1.0, float(enemy.max_hp))
			if row[3].get_meta("on", not focused) != focused:
				row[3].set_meta("on", focused)
				var mark: StyleBoxFlat = Kit.Style.flat(BLOOD if focused else Color("f3dfb2"), 0, Color("2a1a12"), maxi(2, roundi(2.4 * _window.k)))
				mark.set_corner_radius_all(ceili(8 * _window.k))
				row[3].add_theme_stylebox_override("panel", mark)
	if _live.has("skill_buttons") and e.battle != null:
		for slot in _live["skill_buttons"]:
			var parts: Array = _live["skill_buttons"][slot]
			var unit: Dictionary = e.battle.party[slot]
			var skill: Dictionary = e.battle.next_skill(slot)
			var wait := float(skill.cd) / maxf(e.battle.pace, 0.001)   # 화면(실제) 초
			var button: Button = parts[0]
			button.disabled = not unit.alive or wait > 0.0 or e.battle.is_over()
			button.tooltip_text = "%s · 놔두면 저절로 씁니다" % skill.name
			(parts[1] as TextureRect).texture = Kit.skill_icon(str(skill.id), str(skill.kind))
			(parts[1] as TextureRect).self_modulate = Color(0.42, 0.4, 0.42) if button.disabled else Color.WHITE
			(parts[2] as Label).text = str(ceili(wait)) if unit.alive and wait > 0.0 else ""
			(parts[3] as Label).text = str(skill.name)
			(parts[4] as Label).text = "쓰러짐" if not unit.alive else ("기다리는 중" if wait > 0.0 else "지금 쓰기")
			(parts[4] as Label).add_theme_color_override("font_color", Kit.ROOM.BAD if not unit.alive else (Kit.ROOM.MUTED if wait > 0.0 else Kit.CREAM))
		for bottle in _live["bottles"]:
			var left_over: int = bottle[2].potions.size()
			(bottle[0] as Label).text = "포션 %d병 남음" % left_over if left_over > 0 else "포션 없음"
			(bottle[1] as Control).modulate = Color.WHITE if left_over > 0 else Color(0.5, 0.46, 0.46)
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
				var color: String = {"kill": "8a4d1c", "death": "9c2f24", "potion": "2b5f92", "heal": "356b28", "loot": "8a5a14", "warn": "9c2f24", "end": "3a2016"}.get(l.kind, "3a2016")
				text += "[color=#8d7252]%s[/color]  [color=#%s]%s[/color]\n" % [l.time, color, l.text]
			(_live["log"] as RichTextLabel).text = text
	if _live.has("decide_hint"):
		var left: float = e.time_to_sunset()
		var home_seconds: float = e.projected_return_seconds()
		(_live["decide_hint"] as Label).text = "해 지기까지 %s  ·  돌아가는 데 %s  ·  체력 %d%%" % [_clock(left), _return_forecast(home_seconds, left), roundi(e.party_hp_ratio() * 100)]


static func _return_forecast(seconds: float, until_sunset: float, estimated: bool = false) -> String:
	var duration := "%s%d초" % ["약 " if estimated else "", ceili(seconds)]
	var timing := "해 지기 전" if seconds < until_sunset else "늦음 예상"
	return "%s (%s)" % [duration, timing]
