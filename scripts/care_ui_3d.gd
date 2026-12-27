extends CanvasLayer
class_name CareUI3D

## 치료소와 목욕탕. 오른쪽에서 기존 치료, 피로 회복, 증축 기능을 이용한다.
## - 치료소: 병상(레벨별 2~4칸)에 다친 용병을 눕힌다. 낮 동안 1분에 최대 체력의 50~80% 회복, 다 나으면 일어난다.
## - 목욕탕: 원정 피로가 있는 용병을 씻긴다(12~20초). 다 씻으면 피로가 풀린다.
## 열기: 치료소·목욕탕 건물 클릭(ServiceInteractable3D → group "care_ui", open_section).

const Kit := preload("res://scripts/window_kit.gd")
const HallStage := preload("res://scripts/facility_stage_3d.gd")
const GOLD := Color("f0c687")
const GOLD2 := Color("ffd797")
const TEXT := Color("ffecd0")
const MUTED := Color("dcc6a6")
const CARD := Color("462a1a")
const EDGE := Color("9f7244")
const LINE := Color("785130")
const GREEN := Color("8ea578")
const AMBER := Color("d9a441")
const BLUE := Color("6fa8dc")
var _studio := HallStage.new()
var _sign: Array

var _section_id := "infirmary"
var _is_open := false
var _root: Control
var _backdrop: ColorRect
var _window: PanelContainer
var _title: Label
var _subtitle: Label
var _body: VBoxContainer
var _live: Array = []
var _dirty := false


func _care() -> Node:
	return get_node_or_null("/root/VillageCare")


func _ready() -> void:
	layer = 12
	add_to_group("care_ui")
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	get_viewport().size_changed.connect(_fit_room)
	var care := _care()
	if care != null:
		care.changed.connect(_mark_dirty)
	var time := get_node_or_null("/root/GameTime")
	if time != null:
		time.phase_changed.connect(func(_p, _d): _mark_dirty())
	close()


func _mark_dirty() -> void:
	_dirty = true


func open_section(section: String) -> void:
	_section_id = section if section in ["infirmary", "bath"] else "infirmary"
	open()


func open() -> void:
	_is_open = true
	_backdrop.visible = true
	_window.visible = true
	_rebuild()


func close() -> void:
	_is_open = false
	_backdrop.visible = false
	_window.visible = false
	_studio.dismiss()


func is_open() -> bool:
	return _is_open


func section() -> String:
	return _section_id


func _unhandled_input(event: InputEvent) -> void:
	if _is_open and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if not _is_open:
		return
	if _dirty:
		_dirty = false
		_rebuild()
	for item in _live:
		var m: MercenaryData = item[0]
		var bar: ProgressBar = item[1]
		var label: Label = item[2]
		if item[3] == "hp":
			bar.value = MercCare3D.hp_ratio(m)
			label.text = "%d/%d" % [MercCare3D.hp(m), m.max_hp]
		else:
			var total: float = MercCare3D.BATH_TIME.get(MercCare3D.level(get_tree(), MercCare3D.BATHHOUSE), 20.0)
			var left := float(m.get_meta(MercCare3D.BATH_LEFT, 0.0))
			bar.value = 1.0 - left / total
			label.text = "%d초 남음" % ceili(left)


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
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.set_meta("own_theme", true)
	add_child(_root)
	_backdrop = ColorRect.new()
	_backdrop.color = Color(0.03, 0.02, 0.06, 0.55)
	_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(_backdrop)
	_backdrop.add_child(_studio)
	_backdrop.add_child(Kit.shade(0.36, 0.37))
	_sign = Kit.signboard(_backdrop, "", "")
	_title = _sign[1]
	_subtitle = _sign[2]
	_window = Kit.board(_root)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	_window.add_child(col)
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", _box(CARD, EDGE, 10))
	col.add_child(bar)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	bar.add_child(head)
	_label("이용 현황", head, 17, GOLD2)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(gap)
	for pair in [["infirmary", "치료소"], ["bath", "목욕탕"]]:
		var tab := _button(pair[1], head)
		tab.set_meta("tab", pair[0])
		tab.pressed.connect(open_section.bind(pair[0]))
	var x := _button("✕", head)
	x.custom_minimum_size = Vector2(30, 28)
	x.pressed.connect(close)
	var pad := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		pad.add_theme_constant_override("margin_" + side, 16 if side != "top" else 12)
	pad.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(pad)
	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", 8)
	pad.add_child(_body)


func _fit_room() -> void:
	if not _is_open:
		return
	var view := get_viewport().get_visible_rect().size
	var k := Kit.scale_for(view)
	_root.theme = Kit.theme(Kit.ROOM, k)
	_sign[0].position = Vector2(28, 26) * k
	_sign[0].size = Vector2.ZERO
	var inset := 28.0 * k
	var width := minf(maxf(592, view.x * 0.49), minf(800, view.x - 2.0 * inset))
	var tree := get_tree()
	var places := MercCare3D.bath_count(tree) if _section_id == "bath" else MercCare3D.bed_count(tree)
	var high := maxf(428, 492 * k) + 68.0 * maxi(0, places - 2)
	if _section_id == "infirmary" and MercCare3D.TRAITS.knows_tear(tree):
		high += 52 * k
	var time := get_node_or_null("/root/GameTime")
	if time != null and time.get_phase() != time.Phase.DAY:
		high = maxf(218.0, 246 * k)
	high = minf(high, view.y - 2.0 * inset)
	Kit.hang(_window, k, minf(60 * k, (view.y - high) * 0.5))
	_window.size = Vector2(width, high)
	_window.position = Vector2(view.x - _window.size.x - inset, (view.y - _window.size.y) * 0.5)
	_studio.present(_section_id, _window.position.x)


func _label(text: String, parent: Node, size: int = 14, color: Color = TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	parent.add_child(l)
	return l


func _button(text: String, parent: Node, gold := false) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	if gold:
		b.theme_type_variation = "Primary"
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


func _bar(parent: Node, ratio: float, color: Color) -> ProgressBar:
	var b := ProgressBar.new()
	b.max_value = 1.0
	b.value = ratio
	b.show_percentage = false
	b.custom_minimum_size = Vector2(0, 8)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.add_theme_stylebox_override("background", _box(Color("1f2321"), Color("49504a"), 0))
	b.add_theme_stylebox_override("fill", _box(color, color, 0, 0))
	parent.add_child(b)
	return b


func _portrait(merc_id: String, parent: Node) -> void:
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", _box(Color("272c29"), GOLD, 1))
	frame.custom_minimum_size = Vector2(44, 44)
	parent.add_child(frame)
	var path := MercSprite3D.sheet_path(MercSprite3D.look_for(merc_id))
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


func _mercs() -> Array:
	var roster := get_node_or_null("/root/MercenaryRoster")
	return roster.get_alive() if roster != null else []


func _rebuild() -> void:
	for c in _body.get_children():
		_body.remove_child(c)
		c.queue_free()
	_live.clear()
	for b in _window.find_children("*", "Button", true, false):
		if b.has_meta("tab"):
			b.theme_type_variation = &"Primary" if str(b.get_meta("tab")) == _section_id else &""
	if _section_id == "bath":
		_build_bath()
	else:
		_build_infirmary()
	_fit_room()
	# 안내 문구와 비용의 줄바꿈이 반영된 뒤 실제 최소 크기로 다시 정렬한다.
	_fit_room.call_deferred()


func _card(m: MercenaryData, parent: Node) -> HBoxContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _box(CARD, LINE, 8))
	parent.add_child(p)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	p.add_child(h)
	_portrait(m.id, h)
	return h


func _name_col(m: MercenaryData, parent: Node) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 3)
	parent.add_child(v)
	_label("%s  %s" % [m.display_name, m.get_class_name_ko()], v, 14)
	return v


func _empty_slot(parent: Node, text: String) -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _box(CARD, LINE, 10))
	p.custom_minimum_size = Vector2(0, 62)
	parent.add_child(p)
	var l := _label(text, p, 13, MUTED)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER


func _columns() -> Array:
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 18)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_child(cols)
	var out: Array = []
	for i in 2:
		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_theme_constant_override("separation", 6)
		cols.add_child(v)
		out.append(v)
	return out


func _res_name(id: String) -> String:
	var ex := get_node_or_null("/root/DungeonExpedition")
	return ex.loot_name(id) if ex != null else id


func _scroll_list(parent: Node) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	scroll.add_child(list)
	return list


func _night_note() -> bool:
	var time := get_node_or_null("/root/GameTime")
	if time != null and time.get_phase() != time.Phase.DAY:
		_label("밤에는 모두 일어나 방어에 나섭니다. 낮에 다시 오세요.", _body, 13, Color("c1af87"))
		return true
	return false


func _upgrade_row(kind: String, effect: String) -> void:
	var node := MercCare3D.find(get_tree(), kind)
	if node == null:
		return
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 12)
	_body.add_child(foot)
	var cost := MercCare3D.next_cost(node)
	var text := "최고 레벨" if cost.is_empty() else "다음 Lv.%d: %s · 비용 %s" % [MercCare3D.level_of(node) + 1, effect, ", ".join(PackedStringArray(cost.keys().map(func(k): return "%s %d" % [_res_name(str(k)), int(cost[k])])))]
	var l := _label(text, foot, 12, MUTED)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if not cost.is_empty():
		var b := _button("업그레이드", foot, true)
		var block := MercCare3D.upgrade_block(node)
		b.disabled = block != ""
		b.tooltip_text = block
		b.pressed.connect(func():
			if MercCare3D.upgrade(node):
				SoundBank.play(self, "ui_confirm")
				_rebuild())


# ── 치료소 ───────────────────────────────────────────────────

func _build_infirmary() -> void:
	var tree := get_tree()
	var care := _care()
	var lv := MercCare3D.level(tree, MercCare3D.INFIRMARY)
	var beds := MercCare3D.bed_count(tree)
	var mercs := _mercs()
	var patients := MercCare3D.patients(mercs)
	_title.text = "치료소"
	_subtitle.text = "Lv.%d · 병상 %d/%d · 낮 1분에 최대 체력의 %d%% 회복" % [lv, patients.size(), beds, roundi(float(MercCare3D.HEAL_PER_MIN.get(lv, 0.5)) * 100)]
	var hint := _label("다친 체력은 다음 날로 이어지고 아침마다 30%만 저절로 낫습니다. 병상에 누운 용병은 원정을 못 갑니다. 밤이 되면 모두 일어나 방어에 나섭니다.", _body, 12, MUTED)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if _night_note():
		return
	if MercCare3D.TRAITS.knows_tear(tree):
		_cure_tabs()
		if _curing:
			hint.hide()   # "밤이 되면 모두 일어나"는 부상 치료 이야기다
			_build_cure()
			return
	var cols := _columns()
	_section("병상", cols[0])
	for m in patients:
		var h := _card(m, cols[0])
		var v := _name_col(m, h)
		var row := HBoxContainer.new()
		v.add_child(row)
		var bar := _bar(row, MercCare3D.hp_ratio(m), GREEN)
		var num := _label("", row, 11, MUTED)
		num.custom_minimum_size = Vector2(64, 0)
		_live.append([m, bar, num, "hp"])
		var up := _button("일어나기", h)
		up.pressed.connect(care.leave_bed.bind(m.id))
	for i in maxi(0, beds - patients.size()):
		_empty_slot(cols[0], "빈 병상")
	_section("다친 용병", cols[1])
	var list := _scroll_list(cols[1])
	var wounded := mercs.filter(func(m): return MercCare3D.is_wounded(m) and not MercCare3D.in_bed(m))
	wounded.sort_custom(func(a, b): return MercCare3D.hp_ratio(a) < MercCare3D.hp_ratio(b))
	if wounded.is_empty():
		_label("다친 용병이 없습니다.", list, 12, MUTED)
	for m in wounded:
		var h := _card(m, list)
		var v := _name_col(m, h)
		var row := HBoxContainer.new()
		v.add_child(row)
		_bar(row, MercCare3D.hp_ratio(m), GREEN if MercCare3D.hp_ratio(m) > 0.5 else AMBER)
		_label("%d/%d" % [MercCare3D.hp(m), m.max_hp], row, 11, MUTED).custom_minimum_size = Vector2(64, 0)
		var block: String = care.bed_block(m.id)
		if block != "":
			_label(block, v, 11, Color("cc8a7e")).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var b := _button("눕히기", h, true)
		b.disabled = block != ""
		b.pressed.connect(func():
			care.put_in_bed(m.id)
			_rebuild())
	_upgrade_row(MercCare3D.INFIRMARY, "병상 %d칸 · 1분에 %d%%" % [int(MercCare3D.BEDS.get(lv + 1, beds)), roundi(float(MercCare3D.HEAL_PER_MIN.get(lv + 1, 0.0)) * 100)])


# ── 특성 치료(2026-12-24) ────────────────────────────────────
## "잊힌 이의 눈물"을 한 번 얻은 뒤에만 보인다. 규칙은 merc_traits_3d.gd.
var _curing := false


func _cure_tabs() -> void:
	var row := HBoxContainer.new()
	row.name = "CureTabs"
	row.add_theme_constant_override("separation", 8)
	_body.add_child(row)
	for entry in [["부상 치료", false], ["나쁜 특성 치료", true]]:
		var b := _button(entry[0], row, _curing == entry[1])
		b.pressed.connect(func():
			_curing = entry[1]
			_rebuild())


func _build_cure() -> void:
	var traits := MercCare3D.TRAITS
	var tree := get_tree()
	var have: int = get_node("/root/VillageResources").get_amount(traits.TEAR)
	var note := _label("%s %d개. 싸우며 얻은 나쁜 특성을 하나 지웁니다. 지운 자리에는 다시 특성이 생기지 않습니다. 입원한 동안은 밤에도 싸우지 않습니다." % [traits.TEAR_NAME, have], _body, 12, MUTED)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var cols := _columns()
	_section("입원 중", cols[0])
	_section("치료할 수 있는 용병", cols[1])
	var left := _scroll_list(cols[0])
	var list := _scroll_list(cols[1])
	for m in _mercs():
		if traits.in_cure(m):
			var h := _card(m, left)
			var v := _name_col(m, h)
			traits.chips(v, [str(m.get_meta(traits.CURE))], traits.COLORS)
			_label("%d일 뒤 퇴원" % int(m.get_meta(traits.CURE_DAYS)), v, 12, MUTED)
			var back := _button("취소", h)
			back.disabled = not traits.can_cancel(m)
			back.tooltip_text = "재료와 골드를 모두 돌려받습니다" if not back.disabled else "맡긴 날에만 취소할 수 있습니다"
			back.pressed.connect(func():
				traits.cancel_cure(tree, m)
				_rebuild())
			continue
		for id in traits.curable(m):
			var h := _card(m, list)
			var v := _name_col(m, h)
			traits.chips(v, [id], traits.COLORS)
			_label("%s 1개, 골드 %d, %d일 입원" % [traits.TEAR_NAME, traits.cure_gold(m), traits.cure_stay(m)], v, 12, MUTED)
			var block: String = traits.cure_block(tree, m, id)
			if block != "":
				_label(block, v, 11, Color("cc8a7e")).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			var b := _button("맡기기", h, true)
			b.name = "Cure_" + m.id
			b.disabled = block != ""
			b.pressed.connect(func():
				traits.start_cure(tree, m, id)
				_rebuild())
	if left.get_child_count() == 0:
		_label("입원한 용병이 없습니다.", left, 12, MUTED)
	if list.get_child_count() == 0:
		_label("고칠 특성이 있는 용병이 없습니다.", list, 12, MUTED)


# ── 목욕탕 ───────────────────────────────────────────────────

func _build_bath() -> void:
	var tree := get_tree()
	var care := _care()
	var lv := MercCare3D.level(tree, MercCare3D.BATHHOUSE)
	var slots := MercCare3D.bath_count(tree)
	var mercs := _mercs()
	var bathers := MercCare3D.bathers(mercs)
	_title.text = "목욕탕"
	_subtitle.text = "Lv.%d · 자리 %d/%d · 한 번에 %d초" % [lv, bathers.size(), slots, int(MercCare3D.BATH_TIME.get(lv, 20.0))]
	var hint := _label("던전에서 노드 3개를 넘게 탐험하면 그날 밤 공격·이동 속도가 느려집니다. 해 질 녘 전에 씻으면 피로가 풀립니다.", _body, 12, MUTED)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if MercCare3D.find(tree, MercCare3D.BATHHOUSE) == null:
		_label("마을에 목욕탕이 없습니다.", _body, 13, Color("c1af87"))
		return
	if _night_note():
		return
	var cols := _columns()
	_section("씻는 중", cols[0])
	for m in bathers:
		var h := _card(m, cols[0])
		var v := _name_col(m, h)
		var row := HBoxContainer.new()
		v.add_child(row)
		var bar := _bar(row, 0.0, BLUE)
		var num := _label("", row, 11, MUTED)
		num.custom_minimum_size = Vector2(64, 0)
		_live.append([m, bar, num, "bath"])
	for i in maxi(0, slots - bathers.size()):
		_empty_slot(cols[0], "빈 자리")
	_section("피로한 용병", cols[1])
	var list := _scroll_list(cols[1])
	var tired := mercs.filter(func(m): return MercCare3D.is_fatigued(m) and not MercCare3D.in_bath(m))
	if tired.is_empty():
		_label("피로한 용병이 없습니다.", list, 12, MUTED)
	for m in tired:
		var h := _card(m, list)
		var v := _name_col(m, h)
		_label("피로: 공격·이동 속도 -%d%%" % roundi((1.0 - MercCare3D.fatigue(m)) * 100), v, 12, Color("c1af87"))
		var block: String = care.bath_block(m.id)
		if block != "":
			_label(block, v, 11, Color("cc8a7e")).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var b := _button("씻기", h, true)
		b.disabled = block != ""
		b.pressed.connect(func():
			care.start_bath(m.id)
			_rebuild())
	_upgrade_row(MercCare3D.BATHHOUSE, "자리 %d칸 · %d초" % [int(MercCare3D.BATHS.get(lv + 1, slots)), int(MercCare3D.BATH_TIME.get(lv + 1, 0.0))])
