extends Control
class_name DeathLedgerView

## TASK-016-5 Death Ledger View → 2026-12-23 추모관(방 안으로). 읽기 전용 열람 창.
## 추모관 안의 묘비가 기록 한 줄이다. 촛불 = 돌아올 이, 푸른 불꽃 = 망령으로 돌아온 이, 꺼진 묘비 = 귀환이 끝난 이.
## 묘비를 누르면 그 위로 모습이 떠오르고 오른쪽 판에 쓰러질 때의 기록이 나온다. 아래 줄에서 상태·종류·이름으로 거른다.
## record 삭제/정화/부활/망령 방지 기능은 없다. 시간을 멈추지 않는다.
## DeathLedger의 record_added / record_status_changed를 받아 열려 있으면 다시 그린다.

const Kit := preload("res://scripts/window_kit.gd")
const Style := preload("res://scripts/board_style.gd")
const GHOST_SHADER := preload("res://shaders/ghost_figure.gdshader")
const STATUS_KO := {DeathRecord.Status.PENDING: "돌아올 이", DeathRecord.Status.ACTIVE: "망령으로 돌아옴", DeathRecord.Status.RESOLVED: "귀환 끝"}
const STATUS_HELP := {
	DeathRecord.Status.PENDING: "언젠가 망령으로 돌아올 수 있습니다. 어느 밤일지는 정해져 있지 않습니다.",
	DeathRecord.Status.ACTIVE: "망령으로 돌아왔습니다. 쓰러뜨리면 귀환이 끝납니다.",
	DeathRecord.Status.RESOLVED: "망령이 다시 쓰러져 귀환이 끝났습니다. 되돌릴 수 없습니다.",
}
const KIND_KO := {DeathRecord.SourceKind.MERCENARY: "용병", DeathRecord.SourceKind.ENEMY: "적"}
const COLUMNS := 5

var _ledger: Node = null
var k := 1.0
var _kind_filter := -1
var _status_filter := -1
var _selected_id := ""
var _room := preload("res://scripts/facility_stage_3d.gd").new()
var _sign: Array
var _aura := TextureRect.new()
var _ghost: TextureRect
var _scroll: ScrollContainer
var _record_list: GridContainer
var _board: PanelContainer
var _detail: VBoxContainer
var _bar: PanelContainer
var _search: LineEdit
var _kind_buttons := {}
var _status_buttons := {}
var _clock := 0.0


func _ready() -> void:
	add_to_group("death_ledger_view")
	set_meta("own_theme", true)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_ledger = get_node_or_null("/root/DeathLedger")
	if _ledger != null:
		if not _ledger.record_added.is_connected(_on_ledger_changed):
			_ledger.record_added.connect(_on_ledger_changed)
		if not _ledger.record_status_changed.is_connected(_on_ledger_changed):
			_ledger.record_status_changed.connect(_on_ledger_changed)
	_build_layout()
	get_viewport().size_changed.connect(_fit)
	visible = false
	_fit()
	visibility_changed.connect(_sync_hall)


func _build_layout() -> void:
	add_child(_room)
	add_child(Kit.shade(0.5, 0.32))
	# 장미창의 빛은 인물 뒤에서만 줄여 망령의 얼굴이 읽히게 한다.
	var shade := GradientTexture2D.new()
	shade.gradient = Gradient.new()
	shade.gradient.offsets = PackedFloat32Array([0.0, 0.52, 1.0])
	shade.gradient.colors = PackedColorArray([Color("101628fa"), Color("161931db"), Color("17192a00")])
	shade.fill = GradientTexture2D.FILL_RADIAL
	shade.fill_from = Vector2(0.5, 0.5)
	shade.fill_to = Vector2(1.0, 0.5)
	shade.width = 256
	shade.height = 256
	_aura.texture = shade
	_aura.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_aura.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_aura)
	_ghost = TextureRect.new()
	_ghost.name = "Ghost"
	_ghost.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_ghost.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var material_ := ShaderMaterial.new()
	material_.shader = GHOST_SHADER
	_ghost.material = material_
	add_child(_ghost)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_scroll)
	_record_list = GridContainer.new()
	_record_list.name = "RecordList"
	_record_list.columns = COLUMNS
	_scroll.add_child(_record_list)
	_sign = Kit.signboard(self, "추모관", "쓰러진 이는 한 번, 망령으로 돌아옵니다")
	_board = Kit.board(self)
	var column := VBoxContainer.new()
	_board.add_child(column)
	var head := HBoxContainer.new()
	column.add_child(head)
	Kit.label(head, "쓰러진 이의 기록", "Small").size_flags_horizontal = Control.SIZE_EXPAND_FILL
	Kit.close_button(head, "L, Esc", close)
	var detail_scroll := ScrollContainer.new()
	detail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	detail_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(detail_scroll)
	_detail = VBoxContainer.new()
	_detail.name = "RecordDetail"
	_detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_scroll.add_child(_detail)
	_bar = Kit.board(self, "Sign")
	var row := HBoxContainer.new()
	_bar.add_child(row)
	for status in [-1, DeathRecord.Status.PENDING, DeathRecord.Status.ACTIVE, DeathRecord.Status.RESOLVED]:
		_status_buttons[status] = _filter_button("", row, func(): _status_filter = status; _refresh())
	row.add_child(VSeparator.new())
	for entry in [[-1, "모두"], [DeathRecord.SourceKind.MERCENARY, "용병"], [DeathRecord.SourceKind.ENEMY, "적"]]:
		_kind_buttons[entry[0]] = _filter_button(entry[1], row, func(): _kind_filter = entry[0]; _refresh())
	_search = LineEdit.new()
	_search.placeholder_text = "이름, 직업, 기록 번호"
	_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search.text_changed.connect(func(_t: String): _refresh())
	row.add_child(_search)


func _filter_button(text: String, parent: Node, callback: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.toggle_mode = true
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(callback)
	parent.add_child(b)
	return b


func _fit() -> void:
	var view := get_viewport_rect().size
	k = Kit.scale_for(view)
	theme = Kit.theme(Kit.ROOM, k)
	var right := minf(528 * k, view.x * 0.36)
	var width := view.x - right - 28 * k
	if is_visible_in_tree():
		_room.present(&"memorial", width)
	_sign[0].position = Vector2(28, 26) * k
	_sign[0].size = Vector2.ZERO
	_board.position = Vector2(width, 100 * k)
	_board.size = Vector2(right, view.y - 128 * k)
	Kit.hang(_bar, k, 0.0)
	_bar.size = Vector2(width - 56 * k, 0)
	_bar.position = Vector2(28 * k, view.y - _bar.size.y - 18 * k)
	var yard := minf(COLUMNS * 158 * k, width - 56 * k)
	_scroll.position = Vector2((width - yard) * 0.5, view.y * 0.46)
	_scroll.size = Vector2(yard, maxf(0, _bar.position.y - _scroll.position.y - 12 * k))
	_ghost.size = Vector2(yard, view.y * 0.36)
	_ghost.position = Vector2(_scroll.position.x, view.y * 0.1)
	_aura.size = Vector2.ONE * view.y * 0.59
	_aura.position = _ghost.position + (_ghost.size - _aura.size) * 0.5
	_refresh()


func _process(delta: float) -> void:
	if not visible:
		return
	_clock += delta / maxf(Engine.time_scale, 0.0001)
	_ghost.position.y = get_viewport_rect().size.y * 0.1 + sin(_clock * 1.3) * 7 * k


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
	if visible:
		_fit()
	else:
		visible = true


func close() -> void:
	visible = false


func _sync_hall() -> void:
	if is_visible_in_tree():
		_fit()
	else:
		_room.dismiss()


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


# 저장된 직업 코드는 유지하고 명단과 같은 직업 이름으로도 검색한다.
func _profession(rec: DeathRecord) -> String:
	if rec.source_kind == DeathRecord.SourceKind.MERCENARY:
		var key: Variant = MercenaryData.CLASS_NAMES.find_key(rec.class_or_type)
		if key != null:
			return MercenaryData.CLASS_NAMES_KO.get(key, rec.class_or_type)
	return rec.class_or_type


func _matches(rec: DeathRecord) -> bool:
	if _kind_filter >= 0 and rec.source_kind != _kind_filter:
		return false
	if _status_filter >= 0 and rec.status != _status_filter:
		return false
	var query := _search.text.strip_edges().to_lower()
	if query == "":
		return true
	return (rec.display_name + " " + rec.class_or_type + " " + _profession(rec) + " " + rec.record_id + " " + rec.source_uid).to_lower().contains(query)


## DeathLedger.get_all_records()를 다시 조회해 묘비를 다시 세운다.
func _refresh() -> void:
	Kit.clear(_record_list)
	for b in _kind_buttons:
		_kind_buttons[b].set_pressed_no_signal(b == _kind_filter)
	if _ledger == null:
		return
	var records: Array[DeathRecord] = _ledger.get_all_records()
	for status in _status_buttons:
		var count := records.filter(func(r): return status < 0 or r.status == status).size()
		_status_buttons[status].text = "%s %d" % [STATUS_KO.get(status, "전체"), count]
		_status_buttons[status].set_pressed_no_signal(status == _status_filter)
	var shown: Array = records.filter(_matches)
	# 최신 사망이 위로(같은 날은 기록 번호 순서 유지)
	shown.sort_custom(func(a, b): return a.death_day > b.death_day if a.death_day != b.death_day else a.record_id.naturalnocasecmp_to(b.record_id) < 0)
	if records.is_empty():
		_empty_row("기록 없음. 아직 쓰러진 이가 없습니다.")
	elif shown.is_empty():
		_empty_row("조건에 맞는 기록 없음")
	if not shown.any(func(r): return r.record_id == _selected_id):
		_selected_id = shown[0].record_id if not shown.is_empty() else ""
	for rec in shown:
		_record_list.add_child(_stone(rec))
	var chosen: DeathRecord = _ledger.get_record(_selected_id) if _selected_id != "" else null
	_raise_ghost(chosen)
	_build_detail(chosen)


func _empty_row(text: String) -> void:
	var empty := Kit.label(_record_list, text)
	empty.set_meta("row_text", text)
	empty.custom_minimum_size = Vector2(maxf(0, _scroll.size.x - 4 * k), maxf(0, _scroll.size.y - 14 * k))
	empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	empty.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	empty.add_theme_color_override("font_outline_color", Color("21181b"))
	empty.add_theme_constant_override("outline_size", maxi(3, roundi(6 * k)))


func _select(id: String) -> void:
	_selected_id = id
	_refresh()


func _stone(rec: DeathRecord) -> Button:
	var b := Button.new()
	b.name = "Record_" + rec.record_id
	b.focus_mode = Control.FOCUS_NONE
	var tall := clampf((_scroll.size.y - 14 * k) * 0.5, 114 * k, 164 * k)
	b.custom_minimum_size = Vector2(minf(148 * k, _scroll.size.x / COLUMNS - 10 * k), tall)
	# 테스트·검수용 원문(영문 상태명)
	b.set_meta("row_text", "%s / %s / Day %d / %s" % [rec.display_name, rec.get_source_kind_name(), rec.death_day, rec.get_status_name()])
	b.tooltip_text = "%s, %d일차 %s" % [KIND_KO.get(rec.source_kind, "?"), rec.death_day, "낮" if rec.death_phase == DeathRecord.DeathPhase.DAY else "밤"]
	for state in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	b.draw.connect(_draw_stone.bind(b, rec.display_name, rec.status, rec.source_kind == DeathRecord.SourceKind.MERCENARY, rec.record_id == _selected_id))
	b.pressed.connect(_select.bind(rec.record_id))
	return b


## 바닥에 놓인 석판과 명패를 한 칸 안에서 함께 줄인다.
func _draw_stone(b: Button, title: String, status: int, person: bool, chosen: bool) -> void:
	var center := b.size.x * 0.5
	var label_h := 29 * k
	var u := minf((b.size.y - label_h - 6 * k) / 110.0, b.size.x / 116.0)
	var ready := status == DeathRecord.Status.PENDING
	var active := status == DeathRecord.Status.ACTIVE
	var edge := Color("ffd489") if chosen else Color("ac9473") if b.is_hovered() else Color("655a62")
	var slate := Color("50556b") if chosen else Color("3c4256") if b.is_hovered() else Color("303143")
	var mark := Style.GHOST if active else Color("fff2ce") if ready else Color("a5a6b5")
	var top := 26 if person else 40
	var points := PackedVector2Array([
		Vector2(-41, 99), Vector2(-41, top + 13), Vector2(-31, top + 4),
		Vector2(0, top), Vector2(31, top + 4), Vector2(41, top + 13), Vector2(41, 99)
	])
	b.draw_set_transform(Vector2(center, b.size.y - label_h - 110 * u), 0, Vector2.ONE * u)
	b.draw_rect(Rect2(-51, 94, 102, 15), Color("161329bb"))
	b.draw_colored_polygon(points, slate)
	points.append(points[0])
	b.draw_polyline(points, edge, 3.0, true)
	b.draw_rect(Rect2(-46, 94, 92, 9), slate.lightened(0.17))
	b.draw_rect(Rect2(-46, 94, 92, 2), edge)
	for side in [-1, 1]:
		b.draw_line(Vector2(side * 34, top + 15), Vector2(side * 34, 92), edge, 1.4, true)
		b.draw_circle(Vector2(side * 31, top + 12), 2.1, edge)
	if person:
		b.draw_arc(Vector2(0, 62), 23, 0, TAU, 28, edge, 1.4, true)
		b.draw_rect(Rect2(-2, 45, 4, 35), mark)
		b.draw_rect(Rect2(-12, 55, 24, 4), mark)
	else:
		for i in 3:
			var dx := 21 - (6 if i == 2 else 0)
			b.draw_line(Vector2(-dx, 61 + i * 8), Vector2(dx, 61 + i * 8), mark, 2.8, true)
	b.draw_rect(Rect2(-6, top - 10, 12, 12), mark)
	b.draw_rect(Rect2(-9, top - 1, 18, 3), edge)
	if ready or active:
		var flame := Style.GHOST if active else Color("ffb644")
		b.draw_circle(Vector2(0, top - 15), 13, Color(flame, 0.18))
		b.draw_colored_polygon(PackedVector2Array([Vector2(0, top - 24), Vector2(6, top - 15), Vector2(0, top - 8), Vector2(-6, top - 15)]), flame)
		b.draw_circle(Vector2(0, top - 14), 2.5, Color("fff6df"))
	b.draw_set_transform(Vector2.ZERO)
	var font := Style.BODY
	var size_px := maxi(12, roundi(16 * k))
	var name_ := title
	while name_.length() > 2 and font.get_string_size(name_, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x > b.size.x - 14 * k:
		name_ = name_.left(name_.length() - 2) + "…"
	var strip := Rect2(3 * k, b.size.y - label_h, b.size.x - 6 * k, label_h)
	b.draw_rect(strip, Style.tone("b") if chosen else Color("1a141cea"))
	b.draw_string(font, Vector2(0, strip.position.y + 21 * k), name_, HORIZONTAL_ALIGNMENT_CENTER, b.size.x, size_px, Style.DARK_TEXT if chosen else Style.BONE)


## 고른 이의 모습. 돌아온 망령은 푸르게, 돌아올 이는 옅게, 끝난 이는 거의 보이지 않게.
func _raise_ghost(rec: DeathRecord) -> void:
	_ghost.texture = null
	_aura.hide()
	_room.modulate = Color.WHITE if rec == null else Color("bab7d3")
	if rec == null:
		return
	var look := _look(rec)
	if look != "":
		_ghost.texture = Kit.figure(look)
		_aura.visible = _ghost.texture != null
	_ghost.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR if _ghost.texture != null and _ghost.texture.get_width() > 120 else CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	(_ghost.material as ShaderMaterial).set_shader_parameter("strength", {DeathRecord.Status.ACTIVE: 0.92, DeathRecord.Status.PENDING: 0.5}.get(rec.status, 0.22))


func _look(rec: DeathRecord) -> String:
	var look := str(rec.metadata.get("sprite_look", ""))
	if look == "" and rec.source_kind == DeathRecord.SourceKind.MERCENARY:
		look = MercSprite3D.look_for(rec.source_uid)
	return look


func _fact(grid: GridContainer, name_text: String, value: String) -> void:
	Kit.label(grid, name_text, "Small").custom_minimum_size.x = 92 * k
	Kit.label(grid, value).size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _cell() -> VBoxContainer:
	var cell := PanelContainer.new()
	_detail.add_child(cell)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", roundi(3 * k))
	cell.add_child(column)
	return column


func _build_detail(rec: DeathRecord) -> void:
	Kit.clear(_detail)
	if rec == null:
		Kit.label(_detail, "묘비를 누르면 쓰러질 때의 기록이 여기에 나옵니다.", "", true)
		for status in STATUS_KO:
			var cell := _cell()
			var heading := Kit.label(cell, STATUS_KO[status], "Head")
			heading.add_theme_color_override("font_color", Style.GHOST if status == DeathRecord.Status.ACTIVE else Style.BONE)
			Kit.label(cell, STATUS_HELP[status], "Small", true)
		return
	var head := HBoxContainer.new()
	_detail.add_child(head)
	var face := Style.portrait(_look(rec)) if _look(rec) != "" else null
	if face != null:
		var frame := PanelContainer.new()
		frame.set_meta("keep_style", true)
		frame.add_theme_stylebox_override("panel", Style.flat(Color("23302f"), 3 * k, Style.GHOST if rec.status == DeathRecord.Status.ACTIVE else Style.tone("h"), maxi(1, roundi(2 * k))))
		head.add_child(frame)
		Kit.picture(frame, face, Vector2(84, 84) * k).modulate = Color(0.55, 1.0, 0.92) if rec.status == DeathRecord.Status.ACTIVE else Color(0.75, 0.78, 0.8)
	var names := VBoxContainer.new()
	names.add_theme_constant_override("separation", 0)
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(names)
	Kit.label(names, rec.display_name, "Title", true)
	Kit.label(names, "%s, %s, 레벨 %d" % [KIND_KO.get(rec.source_kind, "?"), _profession(rec) if rec.class_or_type != "" else "직업 미기록", rec.level], "Small", true)
	var state := _cell()
	Kit.label(state, STATUS_KO.get(rec.status, "?"), "Head").add_theme_color_override("font_color", Style.GHOST if rec.status == DeathRecord.Status.ACTIVE else Style.BONE)
	Kit.label(state, STATUS_HELP.get(rec.status, ""), "", true)
	var facts := _cell()
	var grid := GridContainer.new()
	grid.columns = 2
	facts.add_child(grid)
	_fact(grid, "쓰러진 때", "%d일차 %s" % [rec.death_day, "낮" if rec.death_phase == DeathRecord.DeathPhase.DAY else "밤"])
	_fact(grid, "쓰러진 곳", str(rec.metadata.get("died_in", "마을, 정확한 장소 미기록")))
	_fact(grid, "최대 체력", str(rec.max_hp))
	_fact(grid, "공격력", str(rec.attack_damage))
	_fact(grid, "공격 간격", "%.1f초" % rec.attack_interval)
	if rec.status == DeathRecord.Status.RESOLVED and rec.resolved_day > 0:
		_fact(grid, "귀환이 끝난 날", "%d일차" % rec.resolved_day)
	_fact(grid, "기록 번호", rec.record_id)
	if rec.source_kind == DeathRecord.SourceKind.MERCENARY and rec.metadata.has("traits"):
		var traits := MercCandidates.TRAITS.parse(str(rec.metadata.traits)).keys()
		if not traits.is_empty():
			var nature := _cell()
			Kit.label(nature, "특성", "Head")
			MercCandidates.TRAITS.chips(nature, traits, MercCandidates.TRAITS.COLORS)
	var runes := _cell()
	Kit.label(runes, "룬", "Head")
	if not rec.metadata.has("runes"):
		Kit.label(runes, "미기록", "Small")
	else:
		var ids: Array = Array(str(rec.metadata.runes).split(",", false)).map(func(id): return str(id).strip_edges()).filter(func(id): return Runes3D.is_rune(id))
		if ids.is_empty():
			Kit.label(runes, "없음", "Small")
		for id in ids:
			var line := HBoxContainer.new()
			runes.add_child(line)
			Kit.picture(line, preload("res://scripts/item_icons.gd").texture_for(Runes3D.res_key(id)), Vector2(36, 36) * k)
			Kit.label(line, Runes3D.name_of(id))
		if not ids.is_empty():
			Kit.label(runes, "망령이 이 룬을 지니고 돌아옵니다. 쓰러뜨리면 떨어뜨릴 수 있습니다.", "Small", true)
	Kit.label(_detail, "수치는 쓰러질 때의 기록입니다. 망령의 힘은 다를 수 있습니다. 쓰러진 용병은 되살아나지 않습니다.", "Small", true)


## 테스트/검증용 접근자.
func get_record_count() -> int:
	return _record_list.get_child_count()


func get_row_text(index: int) -> String:
	if index < 0 or index >= _record_list.get_child_count():
		return ""
	return str(_record_list.get_child(index).get_meta("row_text", ""))
