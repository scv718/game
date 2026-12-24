extends CanvasLayer
class_name KingdomLettersUI3D

## 왕국 서신 창 (2026-11-25, 영주 저택 기능). 치료소 창(CareUI3D)과 같은 모양.
## 왼쪽: 서신 쓰기(요청 고르기·수량·본문·보내기). 오른쪽: 주고받은 서신(새것 위).
## 열기: 영주 저택(거점) 선택 창의 "왕국 서신" 버튼(CommandHud3D) → KingdomLettersUI3D.open_in(tree).

const GROUP := "kingdom_letters_ui"
## 2026-12-23 장부: 왼쪽 쪽에 쓰고 오른쪽 쪽에서 주고받은 서신을 읽는다.
const Kit := preload("res://scripts/window_kit.gd")
const GOLD := Color("7a3412")
const GOLD2 := Color("7a3412")
const TEXT := Color("2c211b")
const MUTED := Color("5f4c3a")
const CARD := Color(0.17, 0.13, 0.1, 0.07)
const EDGE := Color("8d7758")
const LINE := Color("b7a582")
const GREEN := Color("3d7a2c")
const AMBER := Color("8a5200")

var _is_open := false
var _root: Control
var _backdrop: ColorRect
var _window: PanelContainer
var _tabs: HBoxContainer
var _pad: MarginContainer
var _pages: HBoxContainer
var _left: VBoxContainer
var _subtitle: Label
var _choice: OptionButton
var _choice_row: HBoxContainer
var _compose_title: Label
var _intro_hint: Label
var _amount_row: HBoxContainer
var _amount_label: Label
var _amount: SpinBox
var _text: TextEdit
var _count: Label
var _note: Label
var _send: Button
var _list: VBoxContainer
var _service: KingdomLetters


static func open_in(tree: SceneTree) -> KingdomLettersUI3D:
	var ui := tree.get_first_node_in_group(GROUP) as KingdomLettersUI3D
	if ui == null:
		ui = KingdomLettersUI3D.new()
		var host: Node = tree.current_scene if tree.current_scene != null else tree.root
		host.add_child(ui)
	ui.open()
	return ui


func _ready() -> void:
	layer = 12
	name = "KingdomLettersUI"
	add_to_group(GROUP)
	process_mode = Node.PROCESS_MODE_ALWAYS
	_service = KingdomLetters.service(get_tree())
	_service.changed.connect(_refresh)
	var time := get_node_or_null("/root/GameTime")
	if time != null:
		time.phase_changed.connect(func(_p, _d): _refresh())
	_build()
	close()


func open() -> void:
	_is_open = true
	_backdrop.visible = true
	_window.visible = true
	_tabs.visible = true
	_fit()
	get_tree().process_frame.connect(_fit, CONNECT_ONE_SHOT)   # 줄바꿈 글자의 높이가 정해진 뒤 다시 맞춘다
	_refresh()


func close() -> void:
	_is_open = false
	if _backdrop != null:
		_backdrop.visible = false
		_window.visible = false
		_tabs.visible = false


func is_open() -> bool:
	return _is_open


func _unhandled_input(event: InputEvent) -> void:
	if _is_open and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


# ── 뼈대 ─────────────────────────────────────────────────────

static func _box(fill: Color, edge: Color, margin: int = 8, width: int = 1) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fill
	s.border_color = edge
	s.set_border_width_all(width)
	s.set_content_margin_all(margin)
	return s


func _label(text: String, parent: Node, size: int = 14, color: Color = TEXT, wrap := false) -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = "Title" if size >= 19 else "Small" if size <= 12 else ""   # 크기는 책 배율(테마)을 따른다
	l.add_theme_color_override("font_color", color)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(l)
	return l


func _section(text: String, parent: Node) -> void:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	parent.add_child(v)
	_label(text, v, 12, GOLD)
	var line := ColorRect.new()
	line.color = LINE
	line.custom_minimum_size = Vector2(0, 1)
	v.add_child(line)


func _build() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.resized.connect(_fit)
	_root.set_meta("own_theme", true)
	add_child(_root)
	_backdrop = ColorRect.new()
	_backdrop.color = Color(0.03, 0.02, 0.06, 0.55)
	_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(_backdrop)
	_window = PanelContainer.new()
	_root.add_child(_window)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	_window.add_child(col)

	_tabs = Kit.book_tabs(_root, "letters", close)
	var pad := MarginContainer.new()
	_pad = pad
	pad.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(pad)
	var cols := HBoxContainer.new()
	_pages = cols
	pad.add_child(cols)

	# 왼쪽: 쓰기
	var left := VBoxContainer.new()
	_left = left
	cols.add_child(left)
	_label("왕국 서신", left, 19, TEXT)
	_subtitle = _label("", left, 12, MUTED, true)
	_section("왕실 군무부에 보내는 서신", left)
	_compose_title = left.get_child(left.get_child_count() - 1).get_child(0)
	_intro_hint = _label("첫 서신입니다. 귀관이 누구이며 어떻게 이 자리에 왔는지 밝히세요. 왕실은 이 서신으로 귀관을 기억합니다.", left, 12, AMBER, true)
	var row := HBoxContainer.new()
	_choice_row = row
	row.add_theme_constant_override("separation", 8)
	left.add_child(row)
	_label("요청", row, 13, MUTED)
	_choice = OptionButton.new()
	_choice.name = "RequestChoice"
	_choice.focus_mode = Control.FOCUS_NONE
	_choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for c in KingdomLetters.CHOICES:
		_choice.add_item(c[1])
	_choice.item_selected.connect(func(_i): _refresh_compose())
	row.add_child(_choice)
	_amount_row = HBoxContainer.new()
	_amount_row.add_theme_constant_override("separation", 8)
	left.add_child(_amount_row)
	_amount_label = _label("수량", _amount_row, 13, MUTED)
	_amount = SpinBox.new()
	_amount.name = "Amount"
	_amount.min_value = 0
	_amount.max_value = 200
	_amount.step = 5
	_amount.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_amount_row.add_child(_amount)
	_text = TextEdit.new()
	_text.name = "LetterText"
	_text.placeholder_text = "사령관의 서신을 쓰세요.\n예: 곡식 창고가 불탔다. 식량 50을 보내 주기 바란다."
	_text.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_text.custom_minimum_size = Vector2(0, 160)
	_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_text.text_changed.connect(_refresh_compose)
	left.add_child(_text)
	_count = _label("", left, 11, MUTED)
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_note = _label("", left, 11, MUTED, true)
	_send = Button.new()
	_send.name = "SendButton"
	_send.focus_mode = Control.FOCUS_NONE
	_send.theme_type_variation = "Primary"
	_send.pressed.connect(_on_send)
	left.add_child(_send)

	# 오른쪽: 주고받은 서신
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 8)
	cols.add_child(right)
	_section("주고받은 서신", right)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(scroll)
	_list = VBoxContainer.new()
	_list.name = "LetterList"
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 8)
	scroll.add_child(_list)


func _fit() -> void:
	if _left == null:
		return
	var view := _root.size
	var k := Kit.scale_for(view)
	_root.theme = Kit.theme(Kit.PAGE, k)
	var book := Kit.book_rect(view, k)
	var left := Kit.page_rect(book, k, 0)
	var right := Kit.page_rect(book, k, 1)
	_window.add_theme_stylebox_override("panel", Kit.book_box(k))
	_window.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_window.custom_minimum_size = book.size
	_window.position = book.position
	_window.size = book.size
	for entry in [["left", left.position.x - book.position.x], ["top", left.position.y - book.position.y], ["right", book.end.x - right.end.x], ["bottom", book.end.y - left.end.y]]:
		_pad.add_theme_constant_override("margin_" + entry[0], roundi(entry[1]))
	_pages.add_theme_constant_override("separation", roundi(right.position.x - left.end.x))
	_left.custom_minimum_size.x = left.size.x
	Kit.place_tabs(_tabs, book, k)


# ── 갱신 ─────────────────────────────────────────────────────

func _choice_id() -> String:
	if _service.needs_intro():
		return KingdomLetters.INTRO
	return str(KingdomLetters.CHOICES[maxi(0, _choice.selected)][0])


func _refresh() -> void:
	if not _is_open or _list == null:
		return
	var who := _service.identity_text()
	_subtitle.text = ("%s · " % who if who != "" else "") + "왕실 신뢰 %d · 전령 비용 %d골드 · 답신은 %d일 뒤 아침" % [_service.trust, int(KingdomLetters.COURIER_COST.gold), KingdomLetters.TRAVEL_DAYS]
	_refresh_compose()
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	if _service.letters.is_empty():
		_label("아직 주고받은 서신이 없습니다.\n왕실에 병력·식량·자재를 청하거나, 게이트의 이상을 알릴 수 있습니다.", _list, 12, MUTED, true)
	var items := _service.letters.duplicate()
	items.reverse()
	for l in items:
		_letter_card(l)
		if l.status == "arrived" and not l.read:
			l.read = true


func _refresh_compose() -> void:
	if _choice == null:
		return
	var intro := _service.needs_intro()
	var choice: Array = KingdomLetters.CHOICES[maxi(0, _choice.selected)]
	_choice_row.visible = not intro
	_intro_hint.visible = intro
	_compose_title.text = "첫 서신 — 귀관은 누구인가" if intro else "왕실 군무부에 보내는 서신"
	_text.placeholder_text = "예: 이번에 새로 서쪽 최전선을 하사받아 인류의 최전선을 지키는 용병대장 아스달이오." if intro 		else "사령관의 서신을 쓰세요.
예: 곡식 창고가 불탔다. 식량 50을 보내 주기 바란다."
	_amount_row.visible = not intro and str(choice[2]) != ""
	_amount_label.text = str(choice[2])
	_count.text = "%d / %d자" % [_text.text.length(), KingdomLetters.MAX_LETTER]
	_note.text = "무엇을 보낼지는 왕실 규칙이 정합니다. '알아서'는 서신의 낱말로 요청을 가립니다."
	var block := _service.send_block(_text.text, _choice_id())
	if block != "":
		_send.text = block
	elif intro:
		_send.text = "신원을 밝히는 첫 서신 보내기  ·  무료"
	else:
		_send.text = "전령 보내기  ·  %d골드" % int(KingdomLetters.COURIER_COST.gold)
	_send.disabled = block != ""


func _on_send() -> void:
	var letter := _service.send(_text.text, _choice_id(), int(_amount.value))
	if letter.is_empty():
		return
	_text.text = ""
	_choice.select(0)
	_refresh()


func _letter_card(l: Dictionary) -> void:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _box(CARD, EDGE if l.status == "arrived" else LINE, 10))
	_list.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	card.add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	var label := "%d일차에 보냄" % int(l.sent_day) + (" · 첫 서신(신원)" if l.choice == KingdomLetters.INTRO else "")
	var choice_name := ""
	for c in KingdomLetters.CHOICES:
		if c[0] == l.choice and l.choice != KingdomLetters.AUTO:
			choice_name = " · " + str(c[1])
	_label(label + choice_name, head, 12, GOLD)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(gap)
	var state := "답신 도착" if l.status == "arrived" else "전령이 가는 중 · %d일차 아침 도착" % int(l.arrive_day)
	_label(state, head, 12, GREEN if l.status == "arrived" else AMBER)
	if str(l.text) != "":
		_label("“%s”" % str(l.text), v, 12, MUTED, true)
	if l.status != "arrived":
		return
	var line := ColorRect.new()
	line.color = LINE
	line.custom_minimum_size = Vector2(0, 1)
	v.add_child(line)
	var reply := _label(str(l.reply), v, 13, TEXT, true)
	reply.name = "Reply"
	if str(l.effects) != "":
		_label("받은 것: " + str(l.effects), v, 12, GOLD2, true)
