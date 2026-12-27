extends Control

## 대륙 지도 위에 여는 교역 광장. 카메라와 창을 관리하고 실제 거래는 지도에서 그린다.
const Stage := preload("res://scripts/trade_square_stage_3d.gd")
const Data := preload("res://scripts/world_roads_data.gd")
const Kit := preload("res://scripts/window_kit.gd")

signal view_changed

var site := ""
var stage := Stage.new()
var rows := VBoxContainer.new()
var counter := PanelContainer.new()
var _return := Button.new()
var _sign: Array
var _shade := Kit.shade(0.41, 0.44)
var _heading: Label
var _gold: Label
var _scroll := ScrollContainer.new()


func _ready() -> void:
	name = "TradeSquareView"
	set_meta("own_theme", true)
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	hide()
	stage.name = "SquareStage"
	add_child(stage)
	stage.board_requested.connect(_show_trade.bind(true).unbind(1))
	stage.picked.connect(_show_trade.bind(false).unbind(1))
	add_child(_shade)
	_sign = Kit.signboard(self, "", "")
	_return.name = "ReturnToMap"
	_return.theme_type_variation = &"Primary"
	_return.text = "지도로 돌아가기"
	_return.focus_mode = FOCUS_NONE
	_return.pressed.connect(_exit_square)
	add_child(_return)
	counter.name = "TradeCounter"
	counter.theme_type_variation = &"Board"
	counter.set_meta("keep_style", true)
	add_child(counter)
	var column := VBoxContainer.new()
	counter.add_child(column)
	var header := HBoxContainer.new()
	column.add_child(header)
	_heading = Kit.label(header, "", "Title")
	_heading.size_flags_horizontal = SIZE_EXPAND_FILL
	_gold = Kit.label(header, "", "Accent")
	Kit.close_button(header, "Esc", _show_trade.bind(false))
	column.add_child(HSeparator.new())
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = SIZE_EXPAND_FILL
	column.add_child(_scroll)
	rows.name = "Caravan"
	rows.size_flags_horizontal = SIZE_EXPAND_FILL
	_scroll.add_child(rows)
	rows.minimum_size_changed.connect(_fit_height, CONNECT_DEFERRED)
	resized.connect(_layout)
	# 거래창을 열어 둔 채 밤이 와도 간판과 버튼의 색이 함께 바뀌어야 한다.
	get_node("/root/GameTime").phase_changed.connect(_layout.unbind(2), CONNECT_DEFERRED)
	set_process_input(false)


func visit(id: String) -> void:
	if site == id:
		return
	leave()
	site = id
	show()
	set_process_input(true)
	stage.visit(id)
	_sign[1].text = Data.SITES[id][0] + " 광장"
	_sign[2].text = "특산품  " + Data.SPECIALTY[id]
	_heading.text = stage.host.name
	_layout()


func leave() -> void:
	set_process_input(false)
	counter.hide()
	_shade.hide()
	if stage.room != null:
		stage.leave()
	Kit.clear(rows)
	site = ""
	hide()


func _exit_square() -> void:
	leave()
	view_changed.emit()


func _show_trade(on: bool) -> void:
	if site == "" or counter.visible == on:
		return
	counter.visible = on
	_shade.visible = on
	_scroll.scroll_vertical = 0
	view_changed.emit()
	_fit_height.call_deferred()
	stage.focus(Stage.KEEP if on else "", size.x - counter.position.x if on else 0.0)


func _input(event: InputEvent) -> void:
	if is_visible_in_tree() and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if counter.visible:
			_show_trade(false)
		else:
			_exit_square()


func update_gold() -> void:
	_gold.text = "%d 골드" % get_node("/root/VillageResources").get_amount("gold")


func _layout() -> void:
	if site == "" or size.x < 1.0 or size.y < 1.0:
		return
	var k := Kit.scale_for(size)
	theme = Kit.theme(Kit.ROOM, k)
	var pad := 27.0 * k
	_sign[0].position = Vector2(pad, pad)
	_sign[0].reset_size()
	_return.custom_minimum_size = Vector2(168, 49) * k
	_return.reset_size()
	_return.position = Vector2(size.x - _return.size.x - pad, pad)
	var top := _return.position.y + _return.size.y + 17.0 * k
	var width := clampf(size.x * 0.327, 450.0 * k, 535.0 * k)
	Kit.hang(counter, k, 14.0 * k)
	counter.size = Vector2(width, size.y - top - pad)
	counter.position = Vector2(size.x - counter.size.x - pad, top)
	if counter.visible:
		stage.focus(Stage.KEEP, size.x - counter.position.x, true)
		_fit_height.call_deferred()


func _fit_height() -> void:
	if not is_visible_in_tree() or not counter.visible:
		return
	var k := Kit.scale_for(size)
	var available := size.y - counter.position.y - 27 * k
	var chrome := counter.get_combined_minimum_size().y - _scroll.get_combined_minimum_size().y
	counter.size.y = minf(available, chrome + rows.get_combined_minimum_size().y + 12 * k)
