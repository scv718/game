extends Control

## 밤 준비 창(2026-12-24). "오늘 할 일"의 밤 준비 줄에서 연다. 셈과 거래는 night_prep_3d.gd가 하고 여기는 보이고 누르기만 한다.

const Kit := preload("res://scripts/window_kit.gd")
const Style := preload("res://scripts/board_style.gd")
const Icons := preload("res://scripts/item_icons.gd")
const Prep := preload("res://scripts/night_prep_3d.gd")
const Field := preload("res://scripts/night_field_3d.gd")
const Self := preload("res://scripts/night_prep_ui.gd")
const GROUP := "night_prep_ui"
const NAMES := {"wood": "목재", "stone": "석재", "herb": "약초", "arcane_dust": "비전 가루", "meal_cooked_meat": "구운 고기",
	"meal_hearty_stew": "든든한 스튜", "meal_carrot_soup": "당근 수프", "meal_apple_pie": "사과 파이", "meal_mooncap_stew": "달빛버섯 스튜"}

var k := 1.0
var _prep: Node
var _board: PanelContainer
var _body: VBoxContainer
var _note := ""
var _dirty := false


static func open_in(tree: SceneTree) -> Control:
	var ui: Control = tree.get_first_node_in_group(GROUP)
	if ui == null:
		ui = Self.new()
		var board := tree.get_first_node_in_group("recruitment_ui")   # 가게 안(ShopInteriorUI)과 같은 자리
		(board.get_parent() if board != null else tree.current_scene).add_child(ui)
	ui.open()
	return ui


static func is_open_in(tree: SceneTree) -> bool:
	var ui: Control = tree.get_first_node_in_group(GROUP)
	return ui != null and ui.visible


func _ready() -> void:
	name = "NightPrepUI"
	add_to_group(GROUP)
	add_to_group("blocks_world_input")
	set_meta("own_theme", true)
	z_index = 60
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color(0.025, 0.035, 0.05, 0.45)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	_board = Kit.board(self)
	_body = VBoxContainer.new()
	_board.add_child(_body)
	_prep = Prep.service(get_tree())
	_prep.changed.connect(_mark)
	get_node("/root/VillageResources").changed.connect(_mark.unbind(2))
	get_node("/root/GameTime").phase_changed.connect(_on_phase_changed)
	resized.connect(_mark)


func open() -> void:
	_note = ""
	visible = true
	_build()


func close() -> void:
	visible = false


func is_open() -> bool:
	return visible


func _on_phase_changed(phase: int, _day: int) -> void:
	if phase == GameTime.Phase.NIGHT:   # 해가 지면 확정
		close()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func _mark() -> void:
	_dirty = true


func _process(_delta: float) -> void:
	if visible and _dirty:
		_build()


func _build() -> void:
	_dirty = false
	k = Kit.scale_for(size)
	theme = Kit.theme(Kit.ROOM, k)
	Kit.clear(_body)
	var head := HBoxContainer.new()
	_body.add_child(head)
	Kit.label(head, "밤 준비", "Title").size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if _prep.has_last():
		_button(head, "RepeatButton", "어제처럼", _repeat).tooltip_text = "어제 넣은 것 가운데 아직 안 넣은 것을 한꺼번에 넣습니다"
	Kit.close_button(head, "Esc", close)
	Kit.label(_body, "안 넣어도 괜찮습니다. 해가 지기 전에 취소하면 모두 돌려받습니다.", "Small")
	_supply("ammo", "바리스타 탄", "대", "stone", "쏘는 간격 %s초 → %s초" % [Ballista3D.INTERVAL, Prep.AMMO_INTERVAL], "돌 성벽 위에 바리스타를 지으면 넣을 수 있습니다")
	_supply("charge", "마력탑 충전", "채", "arcane_dust", "마법 피해 %d배" % int(Prep.CHARGE_POWER), "마법사가 오른 마력탑이 있어야 넣을 수 있습니다")
	Kit.label(_body, "오늘 밤 하나만 고르기", "Head")
	var picks := HBoxContainer.new()
	_body.add_child(picks)
	var foes: int = _prep.foes()
	_pick_card(picks, "trap", "wood", "성문 앞에 함정 %d개.\n밟은 적 하나에 피해 %d,\n살아남으면 느려집니다" % [ceili(foes / float(Prep.FOES_PER_TRAP)), Field.TRAP_DAMAGE])
	_pick_card(picks, "oil", "herb", "적이 몰려올 때마다\n성문 앞이 %d초 동안 탑니다.\n1초마다 피해 %d" % [Field.OIL_SECONDS, Field.OIL_DAMAGE])
	_meal_card(picks)
	var auto := _button(_body, "AutoButton", "매일 저절로 채우기: " + ("켜짐" if _prep.auto else "꺼짐"), _toggle_auto, _prep.auto)
	auto.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	auto.tooltip_text = "해가 질 때 지난번과 같은 준비를 넣습니다. 아직 고른 적이 없으면 탄과 충전만 넣습니다. 언제든 끌 수 있습니다"
	var note := Kit.label(_body, _note if _note != "" else ("오늘 밤은 습격이 없습니다" if foes == 0 else " "), "Bad")
	note.name = "Note"
	_board.size = Vector2(minf(900 * k, size.x - 40), 0)
	_place.call_deferred()


func _place() -> void:
	_board.size.y = 0
	_board.position = ((size - _board.size) / 2).round()


# ── 탄과 충전 ────────────────────────────────────────────────

func _supply(kind: String, title: String, counter: String, icon: String, effect: String, missing: String) -> void:
	var cell := PanelContainer.new()
	cell.name = kind.capitalize() + "Row"
	_body.add_child(cell)
	var row := HBoxContainer.new()
	cell.add_child(row)
	Icons.add_icon(row, icon, roundi(40 * k))
	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", 0)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(words)
	var total: int = _prep.total_of(kind)
	var filled: int = mini(_prep.count_of(kind), total)
	Kit.label(words, title if total == 0 else "%s  %d / %d%s" % [title, filled, total, counter], "Head")
	Kit.label(words, effect if total > 0 else missing, "Small")
	if total == 0 and not _prep.is_set(kind):
		return
	var rest := total - filled
	if rest > 0:
		var cost := {}
		for id in _prep.unit_cost(kind):
			cost[id] = _prep.unit_cost(kind)[id] * rest
		_cost(row, cost)
	if _prep.is_set(kind):
		_button(row, "CancelButton", "취소", _cancel.bind(kind))
	if rest > 0:
		var fill := _button(row, "FillButton", "채우기", _fill.bind(kind, title, counter), true)
		fill.disabled = _prep.missing(_prep.unit_cost(kind)).size() > 0


func _fill(kind: String, title: String, counter: String) -> void:
	_note = ""
	_prep.fill(kind)
	var left: int = _prep.total_of(kind) - _prep.count_of(kind)
	if left > 0:
		_note = "자원이 모자라 %s %d%s는 못 채웠습니다" % [title, left, counter]
	_done()


func _cancel(kind: String) -> void:
	_note = "" if _prep.cancel(kind) else "보관 공간이 모자라 돌려받을 수 없습니다"
	_done()


func _repeat() -> void:
	_note = _prep.repeat_last()
	_done()


func _toggle_auto() -> void:
	_prep.auto = not _prep.auto
	_note = ""
	_done()


func _done() -> void:
	SoundBank.play(self, "ui_confirm" if _note == "" else "ui_error")
	_build()


# ── 셋 중 하나 ───────────────────────────────────────────────

func _pick_card(parent: Node, pick: String, icon: String, effect: String, food := "") -> VBoxContainer:
	var chosen: bool = _prep.current_pick() == pick
	var cell := PanelContainer.new()
	cell.name = pick.capitalize() + "Card"
	cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cell.size_flags_stretch_ratio = 1.0
	cell.custom_minimum_size.x = 250 * k
	if chosen:
		cell.add_theme_stylebox_override("panel", Style.flat(Color(1, 0.85, 0.55, 0.16), 10 * k, Style.tone("b"), roundi(3 * k)))
	parent.add_child(cell)
	var column := VBoxContainer.new()
	cell.add_child(column)
	var head := HBoxContainer.new()
	column.add_child(head)
	Icons.add_icon(head, icon, roundi(34 * k))
	Kit.label(head, Prep.PICKS[pick], "Head")
	var words := Kit.label(column, effect, "Small", true)
	words.size_flags_vertical = Control.SIZE_EXPAND_FILL
	words.custom_minimum_size.y = 84 * k
	if pick == "meal" and food == "":
		return column
	var cost: Dictionary = _prep.paid("pick") if chosen else _prep.pick_cost(pick, food)
	_cost(column, cost, chosen)
	if chosen:
		_button(column, "CancelButton", "취소", _cancel.bind("pick"))
	else:
		var choose := _button(column, "ChooseButton", "고르기", _choose.bind(pick, food), true)
		choose.disabled = _prep.foes() == 0 or not _prep.missing(cost).is_empty()
	return column


func _meal_card(parent: Node) -> void:
	var guard := roundi((1.0 - Prep.MEAL_DAMAGE_TAKEN) * 100)
	var food: String = _prep.current_food() if _prep.current_pick() == "meal" else _prep.best_food()
	if food == "":
		var bowls: int = _prep.pick_cost("meal", Prep.MEALS[0])[Prep.MEALS[0]]
		var column := _pick_card(parent, "meal", "meal", "나가는 아군이 모두 먹으면\n덜 다치고 세게 때립니다.\n한 가지 요리가 %d그릇 필요" % bowls)
		_button(column, "KitchenButton", "주방 가기", _to_kitchen)
		return
	var column := _pick_card(parent, "meal", food, "받는 피해 %d%% 줄고 공격력 %d%% 오름.\n나가는 아군 5명에 한 그릇" % [guard, roundi(_prep.meal_attack(food) * 100)], food)
	# 다른 요리로 바꾸기: 그릇 수가 되는 것만
	var others := HBoxContainer.new()
	others.alignment = BoxContainer.ALIGNMENT_CENTER
	for other in Prep.MEALS:
		if other != food and _prep.missing(_prep.pick_cost("meal", other)).is_empty():
			var b := _button(others, "Food_" + other, "", _choose.bind("meal", other))
			b.icon = Icons.texture_for(other)
			b.expand_icon = true
			b.custom_minimum_size = Vector2(40, 40) * k
			b.tooltip_text = "%s로 고르기: 공격력 %d%%" % [NAMES[other], roundi(_prep.meal_attack(other) * 100)]
	if others.get_child_count() > 0:
		column.add_child(others)
	else:
		others.free()


func _choose(pick: String, food: String) -> void:
	_note = "" if _prep.choose(pick, food) else "지금은 고를 수 없습니다"
	_done()


func _to_kitchen() -> void:
	close()
	ShopInteriorUI.open_in(get_tree(), "svc_kitchen")


# ── 조각 ─────────────────────────────────────────────────────

## 드는 자원. 모자란 것은 붉게, 이미 낸 것은 그대로.
func _cost(parent: Node, cost: Dictionary, already := false) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	for id in cost:
		Icons.add_icon(row, id, roundi(24 * k))
		var have: int = get_node("/root/VillageResources").get_amount(id)
		var short: bool = not already and have < int(cost[id])
		var words := Kit.label(row, "%s %d%s" % [NAMES[id], cost[id], " (%d 부족)" % (int(cost[id]) - have) if short else ""], "Bad" if short else "")
		words.tooltip_text = "가진 것 %d" % have
		words.mouse_filter = Control.MOUSE_FILTER_PASS


func _button(parent: Node, id: String, text: String, action: Callable, primary := false) -> Button:
	var b := Button.new()
	b.name = id
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if primary:
		b.theme_type_variation = "Primary"
	b.pressed.connect(action)
	parent.add_child(b)
	return b
