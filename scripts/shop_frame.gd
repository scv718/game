extends Control

## 가게 창 틀(2026-12-31 시안). 나무판 하나 위에 이름판·깃발 탭·지갑·닫기를 걸고 안쪽(body)은 가게마다 채운다.
## 이 노드의 자리와 크기가 곧 나무판이고, 이름판과 지갑은 윗변에 걸쳐 밖으로 나온다.

const Kit := preload("res://scripts/window_kit.gd")
const Timber := preload("res://scripts/timber.gd")
const Icons := preload("res://scripts/item_icons.gd")
const SIZE := Vector2(706, 594)
const SIDE := 246.0   # 오른쪽 칸 너비
const CLOTHS := ["cloth_1", "cloth_3", "cloth_4"]

var k := 1.0
var body := MarginContainer.new()
var tabs := HBoxContainer.new()
var close_button: Button
var _board := Panel.new()
var _plaque: PanelContainer
var _title: Label
var _wallet: PanelContainer
var _wallet_row := HBoxContainer.new()
var _owned: Array = []


func setup(on_close: Callable) -> void:
	mouse_filter = MOUSE_FILTER_STOP
	_board.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_board)
	tabs.name = "ClothTabs"
	add_child(tabs)
	add_child(body)
	_plaque = Kit.board(self, "Sign")
	_title = Kit.label(_plaque, "", "Title")
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_wallet = Kit.board(self, "Sign")
	_wallet.add_child(_wallet_row)
	close_button = Kit.close_button(self, "Esc", on_close)
	resized.connect(_arrange)
	tabs.sort_children.connect(_arrange)


## 화면 오른쪽에 건다.
func place(view: Vector2, factor: float) -> void:
	k = factor
	var side := (SIZE * k).min(view - Vector2(40, 90) * k)
	position = Vector2(view.x - side.x - 40 * k, (view.y - side.y) * 0.5 + 14 * k).round()
	size = side.round()
	_arrange()


func _arrange() -> void:
	_board.add_theme_stylebox_override("panel", _wood())
	_board.size = size
	for side in ["left", "top", "right", "bottom"]:
		body.add_theme_constant_override("margin_" + side, roundi({"left": 20, "right": 20, "top": 27, "bottom": 21}[side] * k))
	body.size = size
	_title.custom_minimum_size.x = 52 * k
	_plaque.visible = _title.text != ""
	_plaque.reset_size()
	_plaque.position = Vector2(12, -36) * k
	tabs.add_theme_constant_override("separation", roundi(6 * k))
	for b: Button in tabs.get_children():
		_dye(b)
	tabs.size = Vector2(0, 40 * k)
	tabs.position = Vector2(_plaque.position.x + _plaque.size.x + 8 * k if _plaque.visible else 20 * k, -36 * k)
	close_button.size = Vector2.ONE * 36 * k
	close_button.position = Vector2(size.x - 24 * k, -12 * k)
	_wallet_row.add_theme_constant_override("separation", roundi(12 * k))
	_wallet.reset_size()
	_wallet.position = Vector2(size.x - 44 * k - _wallet.size.x, -32 * k)


func _wood() -> StyleBox:
	var wood: StyleBox = Timber.box("board", k * 1.25)
	wood.drop = 12 * k
	return wood


func set_title(text: String) -> void:
	_title.text = text
	_arrange.call_deferred()


## 창 위에 걸린 깃발 탭. on = 지금 펴진 쪽.
func add_tab(text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = FOCUS_NONE
	b.size_flags_vertical = SIZE_SHRINK_END
	b.set_meta("tint", CLOTHS[tabs.get_child_count() % CLOTHS.size()])
	b.pressed.connect(action)
	tabs.add_child(b)
	_dye(b)
	return b


func choose_tab(chosen: Button) -> void:
	for b in tabs.get_children():
		b.set_meta("on", b == chosen)
		_dye(b)


func _dye(b: Button) -> void:
	var on: bool = b.get_meta("on", false)
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		var face: StyleBox = Timber.box(str(b.get_meta("tint")) + ("_on" if on or state != "normal" else ""), k * 1.25, 13 * k)
		face.content_margin_top = (10 if on else 7) * k
		face.content_margin_bottom = (9 if on else 5) * k
		b.add_theme_stylebox_override(state, face)
	b.add_theme_font_override("font", Kit.Style.head())
	b.add_theme_font_size_override("font_size", maxi(12, roundi((15 if on else 14) * k)))


## 지갑에 보일 물자 id들.
func set_wallet(ids: Array) -> void:
	_owned = ids
	refresh_wallet()


func refresh_wallet() -> void:
	Kit.clear(_wallet_row)
	var store := get_node_or_null("/root/VillageResources")
	for id in _owned:
		Kit.price(_wallet_row, id, store.get_amount(id) if store != null else 0, k)
	_wallet.visible = not _owned.is_empty()
	_arrange.call_deferred()


# ── 안쪽을 채우는 조각 ──────────────────────────────────────

## [왼쪽 칸, 오른쪽 칸]
func columns(parent: Control = body) -> Array:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", roundi(14 * k))
	parent.add_child(row)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", roundi(10 * k))
	row.add_child(left)
	var right := VBoxContainer.new()
	right.custom_minimum_size.x = SIDE * k
	right.add_theme_constant_override("separation", roundi(10 * k))
	row.add_child(right)
	return [left, right]


## 못으로 박은 양피지. 안쪽 세로 칸을 돌려준다(넘치면 굴려 본다).
func paper(parent: Control) -> VBoxContainer:
	var sheet := Kit.board(parent, "Paper")
	sheet.theme = Kit.theme(Kit.PAGE, k)
	sheet.size_flags_vertical = SIZE_EXPAND_FILL
	var roll := ScrollContainer.new()
	roll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sheet.add_child(roll)
	var text := VBoxContainer.new()
	text.size_flags_horizontal = SIZE_EXPAND_FILL
	text.add_theme_constant_override("separation", roundi(6 * k))
	roll.add_child(text)
	return text


## 물건 그림이 든 홈.
func socket(parent: Control, picture: Texture2D, side: float, centered := true) -> PanelContainer:
	var hole := Kit.board(parent, "Socket")
	Kit.picture(hole, picture, Vector2.ONE * side * k)
	hole.size_flags_vertical = SIZE_SHRINK_CENTER
	if centered:
		hole.size_flags_horizontal = SIZE_SHRINK_CENTER
	return hole


func middle(label: Label) -> Label:
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return label


func rule(parent: Control) -> void:
	var line := ColorRect.new()
	line.color = Color(Kit.PAGE.EDGE, 0.55)
	line.custom_minimum_size.y = maxf(1.0, roundf(1.2 * k))
	line.mouse_filter = MOUSE_FILTER_IGNORE
	parent.add_child(line)


## 양피지 위 한 줄: 이름과 값.
func fact(parent: Control, title: String, value: String, tone := "") -> Label:
	rule(parent)
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = 26 * k
	parent.add_child(row)
	Kit.label(row, title).size_flags_horizontal = SIZE_EXPAND_FILL
	var out := Kit.label(row, value, "Num")
	out.add_theme_font_size_override("font_size", maxi(12, roundi(15 * k)))
	if tone != "":
		out.add_theme_color_override("font_color", Kit.PAGE[tone])
	return out


func primary(parent: Control, text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.theme_type_variation = "Primary"
	b.focus_mode = FOCUS_NONE
	b.clip_text = true
	b.custom_minimum_size.y = 60 * k
	b.pressed.connect(action)
	parent.add_child(b)
	return b


## 물건 카드 단추. picture가 카드의 주인공이고 아래에 이름과 한 줄(값·보유·막힌 이유).
func card(parent: Control, picture: Texture2D, title: String) -> Button:
	var b := Button.new()
	b.theme_type_variation = "Tile"
	b.toggle_mode = true
	b.focus_mode = FOCUS_NONE
	b.size_flags_horizontal = SIZE_EXPAND_FILL
	parent.add_child(b)
	var column := VBoxContainer.new()
	column.mouse_filter = MOUSE_FILTER_IGNORE
	column.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, roundi(9 * k))
	column.add_theme_constant_override("separation", roundi(1 * k))
	b.add_child(column)
	var art := Kit.picture(column, picture, Vector2.ZERO)
	art.size_flags_vertical = SIZE_EXPAND_FILL
	var name_label := middle(Kit.label(column, title))
	name_label.add_theme_font_size_override("font_size", maxi(12, roundi(13 * k)))
	name_label.clip_text = true
	var line := HBoxContainer.new()
	line.alignment = BoxContainer.ALIGNMENT_CENTER
	line.mouse_filter = MOUSE_FILTER_IGNORE
	line.add_theme_constant_override("separation", roundi(4 * k))
	line.custom_minimum_size.y = 20 * k
	column.add_child(line)
	b.set_meta("art", art)
	b.set_meta("name", name_label)
	b.set_meta("line", line)
	return b


## 카드 아래 줄을 다시 적는다. coin이 있으면 그 그림 뒤에 숫자를 적는다.
func note(b: Button, text: String, ready := true, coin := "") -> void:
	var line: HBoxContainer = b.get_meta("line")
	Kit.clear(line)
	if coin != "":
		Kit.price(line, coin, int(text), k, 15)
	else:
		var words := middle(Kit.label(line, text, "Small"))
		words.size_flags_horizontal = SIZE_EXPAND_FILL
		words.clip_text = true
		if not ready:
			words.add_theme_color_override("font_color", Kit.ROOM.BAD)
	b.get_meta("art").modulate = Color.WHITE if ready else Color(0.55, 0.5, 0.5)
	b.get_meta("name").add_theme_color_override("font_color", Kit.CREAM if ready else Kit.ROOM.MUTED)


## 시설 키우기: 단계마다 쪽지 한 장, 아래에 드는 자원과 단추. rows = [[제목, 설명, 단계]], now = 지금 단계.
func growth(parent: Control, heading: String, words: String, rows: Array, now: int, cost: Dictionary, block: String, action: Callable, button_name: String) -> Button:
	var all := VBoxContainer.new()
	all.add_theme_constant_override("separation", roundi(12 * k))
	parent.add_child(all)
	var text := paper(all)
	Kit.label(text, heading, "Title")
	Kit.label(text, words, "Small", true)
	rule(text)
	text.add_theme_constant_override("separation", roundi(9 * k))
	for entry in rows:
		var slip := Kit.board(text, "Slip")
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", roundi(14 * k))
		slip.add_child(row)
		pips(row, 1, 1 if entry[2] <= now else 0).size_flags_vertical = SIZE_SHRINK_CENTER
		var lines := VBoxContainer.new()
		lines.size_flags_horizontal = SIZE_EXPAND_FILL
		lines.add_theme_constant_override("separation", 0)
		row.add_child(lines)
		Kit.label(lines, entry[0], "Head")
		Kit.label(lines, entry[1], "Small", true)
		var state := "지금" if entry[2] == now else "다음" if entry[2] == now + 1 else ""
		Kit.label(row, state, "Head").add_theme_color_override("font_color", Kit.PAGE.GOOD if entry[2] == now else Kit.PAGE.BAD)
	var foot := Kit.board(all, "Card")
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", roundi(10 * k))
	foot.add_child(column)
	if cost.is_empty():
		middle(Kit.label(column, "더 키울 곳이 없습니다", "Head"))
		return null
	var need := HBoxContainer.new()
	need.add_theme_constant_override("separation", roundi(14 * k))
	column.add_child(need)
	Kit.label(need, "필요한 자원", "Small").size_flags_horizontal = SIZE_EXPAND_FILL
	costs(need, cost)
	var b := primary(column, "레벨 %d로 키우기" % (now + 1) if block == "" else block, action)
	b.name = button_name
	b.disabled = block != ""
	return b


## 드는 자원을 그림과 숫자로. 모자라면 붉게.
func costs(parent: Control, cost: Dictionary) -> void:
	var store := get_node_or_null("/root/VillageResources")
	for id in cost:
		var amount := int(cost[id])
		var have: int = store.get_amount(id) if store != null else amount
		var number := Kit.price(parent, id, amount, k, 17)
		number.tooltip_text = "가진 것 %d" % have
		if have < amount:
			number.add_theme_color_override("font_color", Kit.ROOM.BAD)


## 단계 칸.
func pips(parent: Control, total: int, filled: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", roundi(5 * k))
	parent.add_child(row)
	for i in total:
		var cell := Panel.new()
		cell.custom_minimum_size = Vector2(14 if total == 1 else 26, 14 if total == 1 else 11) * k
		var box: StyleBoxFlat = Kit.Style.flat(Color("d69a35") if i < filled else Color("b39a68"), 0, Color("3a2016"), maxi(1, roundi(1.4 * k)))
		box.set_corner_radius_all(roundi(2 * k))
		cell.add_theme_stylebox_override("panel", box)
		row.add_child(cell)
	return row
