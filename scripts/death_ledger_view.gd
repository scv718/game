extends Control
class_name DeathLedgerView

## TASK-016-5 Death Ledger View → 2026-12-03 UI v0.2(docs/design/screens/19_death_ledger) 읽기 전용 열람 창.
## 중앙 1160×700 창: 집계(전체·귀환 대기·귀환 기록·귀환 종료), 왼쪽 기록 목록(유형·상태 필터·검색),
## 오른쪽 선택 상세(사망 당시 능력치·룬·위치·귀환 상태), 아래 영구 사망 안내.
## record 삭제/정화/부활/망령 방지 기능은 없다. 시간을 멈추지 않는다.
## DeathLedger의 record_added / record_status_changed를 받아 열려 있으면 다시 그린다.

const DESIGN := preload("res://scripts/command_theme.gd")
const STATUS_KO := {DeathRecord.Status.PENDING: "귀환 대기", DeathRecord.Status.ACTIVE: "귀환 기록", DeathRecord.Status.RESOLVED: "귀환 종료"}
const STATUS_HELP := {
	DeathRecord.Status.PENDING: "귀환 후보입니다. 어느 밤에 돌아올지는 정해져 있지 않습니다.",
	DeathRecord.Status.ACTIVE: "망령으로 돌아온 기록입니다. 지금 전장에 있는지는 따로 확인하세요.",
	DeathRecord.Status.RESOLVED: "망령이 다시 쓰러져 귀환이 끝났습니다. 되돌릴 수 없습니다.",
}
const KIND_KO := {DeathRecord.SourceKind.MERCENARY: "용병", DeathRecord.SourceKind.ENEMY: "적"}

@onready var _panel: Panel = %LedgerPanel
@onready var _record_list: VBoxContainer = %RecordList
@onready var _close_button: Button = %CloseButton

var _ledger: Node = null
var _kind_filter := -1
var _status_filter := -1
var _selected_id := ""
var _search: LineEdit
var _summary := {}
var _detail: VBoxContainer
var _kind_buttons := {}
var _status_buttons := {}


func _ready() -> void:
	add_to_group("death_ledger_view")
	_ledger = get_node_or_null("/root/DeathLedger")
	_close_button.pressed.connect(close)
	if _ledger != null:
		if not _ledger.record_added.is_connected(_on_ledger_changed):
			_ledger.record_added.connect(_on_ledger_changed)
		if not _ledger.record_status_changed.is_connected(_on_ledger_changed):
			_ledger.record_status_changed.connect(_on_ledger_changed)
	_build_layout()
	_refresh()
	visible = false


func _label(text: String, parent: Node, size: int = 14, color: Color = DESIGN.TEXT) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label


func _margin(parent: Node, all: int) -> MarginContainer:
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, all)
	parent.add_child(margin)
	return margin


func _build_layout() -> void:
	theme = DESIGN.create()
	mouse_filter = Control.MOUSE_FILTER_STOP
	var backdrop := ColorRect.new()
	backdrop.name = "Backdrop"
	backdrop.color = Color(0, 0, 0, 0.45)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)
	move_child(backdrop, 0)
	_panel.set_meta("keep_style", true)
	_panel.add_theme_stylebox_override("panel", DESIGN.panel_box(0))
	for old in ["Title", "Hint"]:
		_panel.get_node(old).hide()
	var root := VBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 0)
	_panel.add_child(root)
	var head := HBoxContainer.new()
	_margin(root, 14).add_child(head)
	_label("사망 기록부", head, 18)
	var sub := _label("쓰러진 용병과 적의 기록 · 읽기 전용", head, 12, DESIGN.MUTED)
	sub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sub.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_close_button.get_parent().remove_child(_close_button)
	head.add_child(_close_button)
	_close_button.text = "닫기  L · Esc"
	_close_button.custom_minimum_size = Vector2(110, 30)
	root.add_child(HSeparator.new())
	var cards := HBoxContainer.new()
	cards.add_theme_constant_override("separation", 8)
	_margin(root, 12).add_child(cards)
	for entry in [["all", "전체 기록"], [DeathRecord.Status.PENDING, "귀환 대기"], [DeathRecord.Status.ACTIVE, "귀환 기록"], [DeathRecord.Status.RESOLVED, "귀환 종료"]]:
		var card := PanelContainer.new()
		card.set_meta("keep_style", true)
		card.add_theme_stylebox_override("panel", DESIGN.box(DESIGN.CARD, Color(DESIGN.EDGE, 0.6), 10))
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cards.add_child(card)
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 0)
		card.add_child(col)
		_label(entry[1], col, 12, DESIGN.MUTED)
		_summary[entry[0]] = _label("0", col, 18)
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 0)
	root.add_child(body)
	# 왼쪽 목록
	var left_margin := _margin(body, 12)
	left_margin.custom_minimum_size = Vector2(380, 0)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 8)
	left_margin.add_child(left)
	_search = LineEdit.new()
	_search.placeholder_text = "이름 · 직업 · 기록 번호 검색"
	_search.text_changed.connect(func(_t: String): _refresh())
	left.add_child(_search)
	var kinds := HBoxContainer.new()
	kinds.add_theme_constant_override("separation", 4)
	left.add_child(kinds)
	for entry in [[-1, "전체"], [DeathRecord.SourceKind.MERCENARY, "용병"], [DeathRecord.SourceKind.ENEMY, "적"]]:
		var b := _filter_button(entry[1], kinds, func(): _kind_filter = entry[0]; _refresh())
		_kind_buttons[entry[0]] = b
	var states := HBoxContainer.new()
	states.add_theme_constant_override("separation", 4)
	left.add_child(states)
	for entry in [[-1, "모든 상태"], [DeathRecord.Status.PENDING, "대기"], [DeathRecord.Status.ACTIVE, "귀환"], [DeathRecord.Status.RESOLVED, "종료"]]:
		var b := _filter_button(entry[1], states, func(): _status_filter = entry[0]; _refresh())
		_status_buttons[entry[0]] = b
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(scroll)
	_record_list.get_parent().remove_child(_record_list)
	scroll.add_child(_record_list)
	_record_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_record_list.add_theme_constant_override("separation", 6)
	body.add_child(VSeparator.new())
	# 오른쪽 상세
	var right_scroll := ScrollContainer.new()
	right_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(right_scroll)
	var right_margin := _margin(right_scroll, 16)
	right_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail = VBoxContainer.new()
	_detail.name = "RecordDetail"
	_detail.add_theme_constant_override("separation", 10)
	right_margin.add_child(_detail)
	root.add_child(HSeparator.new())
	var foot := _margin(root, 10)
	_label("사망은 영구적입니다. 쓰러진 용병은 돌아오지 않으며, 귀환하는 것은 망령입니다.", foot, 12, DESIGN.MUTED)
	get_viewport().size_changed.connect(_fit)
	_fit()


func _filter_button(text: String, parent: Node, callback: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.toggle_mode = true
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 12)
	b.pressed.connect(callback)
	parent.add_child(b)
	return b


func _fit() -> void:
	var view := get_viewport_rect().size
	var w := minf(1160.0, view.x - 48.0)
	var h := minf(700.0, view.y - 52.0 - 57.0 - 24.0)
	_panel.position = Vector2((view.x - w) / 2.0, 52.0 + (view.y - 52.0 - 57.0 - h) / 2.0)
	_panel.size = Vector2(w, h)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("death_ledger"):
		toggle()
		get_viewport().set_input_as_handled()
		return
	if visible and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


## 열 때마다 현재 Ledger 상태를 다시 조회해 표시한다.
func open() -> void:
	_fit()
	_refresh()
	visible = true


func close() -> void:
	visible = false


func toggle() -> void:
	if visible:
		close()
	else:
		open()


func is_open() -> bool:
	return visible


## Ledger signal(record_added / record_status_changed) 수신 시 목록을 갱신한다.
func _on_ledger_changed(_record_id: String = "", _status: int = -1) -> void:
	if visible:
		_refresh()


func _matches(rec: DeathRecord) -> bool:
	if _kind_filter >= 0 and rec.source_kind != _kind_filter:
		return false
	if _status_filter >= 0 and rec.status != _status_filter:
		return false
	var query := _search.text.strip_edges().to_lower() if _search != null else ""
	if query == "":
		return true
	return (rec.display_name + " " + rec.class_or_type + " " + rec.record_id + " " + rec.source_uid).to_lower().contains(query)


## DeathLedger.get_all_records()를 다시 조회해 행을 재구성한다.
func _refresh() -> void:
	for child in _record_list.get_children():
		_record_list.remove_child(child)
		child.queue_free()
	for b in _kind_buttons:
		_kind_buttons[b].set_pressed_no_signal(b == _kind_filter)
	for b in _status_buttons:
		_status_buttons[b].set_pressed_no_signal(b == _status_filter)
	if _ledger == null:
		return
	var records: Array[DeathRecord] = _ledger.get_all_records()
	_summary["all"].text = str(records.size())
	for status in [DeathRecord.Status.PENDING, DeathRecord.Status.ACTIVE, DeathRecord.Status.RESOLVED]:
		_summary[status].text = str(records.filter(func(r): return r.status == status).size())
	var shown: Array = records.filter(_matches)
	# 최신 사망이 위로(같은 날은 기록 번호 순서 유지)
	shown.sort_custom(func(a, b): return a.death_day > b.death_day if a.death_day != b.death_day else a.record_id.naturalnocasecmp_to(b.record_id) < 0)
	if records.is_empty():
		_empty_row("기록 없음 — 아직 쓰러진 용병이나 기록된 적이 없습니다")
	elif shown.is_empty():
		_empty_row("조건에 맞는 기록 없음")
	if not shown.any(func(r): return r.record_id == _selected_id):
		_selected_id = shown[0].record_id if not shown.is_empty() else ""
	for rec in shown:
		_record_list.add_child(_row(rec))
	_build_detail(_ledger.get_record(_selected_id) if _selected_id != "" else null)


func _empty_row(text: String) -> void:
	var empty := _label(text, _record_list, 13, DESIGN.MUTED)
	empty.set_meta("row_text", text)


func _row(rec: DeathRecord) -> Control:
	var picked := rec.record_id == _selected_id
	var card := PanelContainer.new()
	card.name = "Record_" + rec.record_id
	card.set_meta("keep_style", true)
	# 테스트·검수용 원문(영문 상태명)
	card.set_meta("row_text", "%s / %s / Day %d / %s" % [rec.display_name, rec.get_source_kind_name(), rec.death_day, rec.get_status_name()])
	card.add_theme_stylebox_override("panel", DESIGN.box(DESIGN.CARD, DESIGN.ACCENT if picked else Color(DESIGN.EDGE, 0.6), 8))
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			_selected_id = rec.record_id
			_refresh())
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(row)
	row.add_child(_portrait(rec, 36))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(col)
	var name_label := _label(rec.display_name, col, 14)
	name_label.clip_text = true
	_label("%s · %s · %d일차 %s" % [KIND_KO.get(rec.source_kind, "?"), rec.class_or_type if rec.class_or_type != "" else "직업 미기록", rec.death_day, "낮" if rec.death_phase == DeathRecord.DeathPhase.DAY else "밤"], col, 11, DESIGN.MUTED)
	var state := _label(STATUS_KO.get(rec.status, "?"), row, 12, DESIGN.ACCENT if rec.status == DeathRecord.Status.ACTIVE else DESIGN.MUTED)
	state.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return card


func _portrait(rec: DeathRecord, size: float) -> Control:
	var image := TextureRect.new()
	image.custom_minimum_size = Vector2(size, size)
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	image.modulate = Color(0.75, 0.78, 0.8, 0.8)
	var look := str(rec.metadata.get("sprite_look", ""))
	if look == "" and rec.source_kind == DeathRecord.SourceKind.MERCENARY:
		look = MercSprite3D.look_for(rec.source_uid)
	if look != "" and ResourceLoader.exists(MercSprite3D.sheet_path(look)):
		var sheet = load(MercSprite3D.sheet_path(look))
		if sheet is Texture2D:
			var atlas := AtlasTexture.new()
			atlas.atlas = sheet
			atlas.region = MercSprite3D.portrait_region(sheet)
			image.texture = atlas
	return image


func _fact(grid: GridContainer, name_text: String, value: String) -> void:
	_label(name_text, grid, 13, DESIGN.MUTED).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label(value, grid, 13).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT


func _build_detail(rec: DeathRecord) -> void:
	for child in _detail.get_children():
		_detail.remove_child(child)
		child.queue_free()
	if rec == null:
		_label("기록을 고르면 사망 당시 정보가 여기에 나옵니다.", _detail, 13, DESIGN.MUTED)
		return
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 14)
	_detail.add_child(head)
	head.add_child(_portrait(rec, 72))
	var names := VBoxContainer.new()
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(names)
	_label(rec.display_name, names, 20)
	_label("%s · %s · Lv.%d" % [KIND_KO.get(rec.source_kind, "?"), rec.class_or_type if rec.class_or_type != "" else "직업 미기록", rec.level], names, 13, DESIGN.MUTED)
	_label(STATUS_KO.get(rec.status, "?"), names, 14, DESIGN.ACCENT if rec.status == DeathRecord.Status.ACTIVE else DESIGN.TEXT)
	var help := _label(STATUS_HELP.get(rec.status, ""), _detail, 12, DESIGN.MUTED)
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail.add_child(HSeparator.new())
	_label("사망 당시 기록", _detail, 14)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("v_separation", 6)
	_detail.add_child(grid)
	_fact(grid, "사망", "%d일차 %s" % [rec.death_day, "낮" if rec.death_phase == DeathRecord.DeathPhase.DAY else "밤"])
	_fact(grid, "장소", str(rec.metadata.get("died_in", "마을 · 정확한 장소 미기록")))
	_fact(grid, "최대 체력", str(rec.max_hp))
	_fact(grid, "공격력", str(rec.attack_damage))
	_fact(grid, "공격 간격", "%.1f초" % rec.attack_interval)
	if rec.status == DeathRecord.Status.RESOLVED and rec.resolved_day > 0:
		_fact(grid, "귀환 종료", "%d일차" % rec.resolved_day)
	_fact(grid, "기록 번호", rec.record_id)
	_label("이 수치는 사망 당시 값이며, 돌아온 망령의 최종 능력치가 아닙니다.", _detail, 11, DESIGN.MUTED).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail.add_child(HSeparator.new())
	_label("룬", _detail, 14)
	if not rec.metadata.has("runes"):
		_label("미기록", _detail, 13, DESIGN.MUTED)
	else:
		var ids: Array = Array(str(rec.metadata.runes).split(",", false)).filter(func(id): return Runes3D.is_rune(str(id).strip_edges()))
		_label(", ".join(PackedStringArray(ids.map(func(id): return Runes3D.name_of(str(id).strip_edges())))) if not ids.is_empty() else "없음", _detail, 13)
		if not ids.is_empty():
			_label("망령이 이 룬을 지니고 돌아옵니다. 쓰러뜨리면 떨어뜨릴 수 있습니다.", _detail, 11, DESIGN.MUTED).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


## 테스트/검증용 접근자.
func get_record_count() -> int:
	return _record_list.get_child_count()


func get_row_text(index: int) -> String:
	if index < 0 or index >= _record_list.get_child_count():
		return ""
	var child := _record_list.get_child(index)
	if child.has_meta("row_text"):
		return str(child.get_meta("row_text"))
	return child.text if child is Label else ""
