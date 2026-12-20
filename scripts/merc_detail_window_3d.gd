extends Control
class_name MercDetailWindow3D

## 용병 상세창(2026-12-03 UI v0.2, docs/design/screens/03_mercenary).
## 왼쪽: 살아 있는 보유 용병 목록(검색·역할 필터). 오른쪽: 초상·이름·등급·직업·역할·속성·HP,
## 탭 [능력치·스킬 / 룬 / 장비]. 수치는 MercenaryData·MercCare3D·실제 Actor에서 읽고, 룬은 Runes3D로 끼우고 뺀다.
## 새 게임 규칙(스킬 직접 시전·장비 교체 등)은 넣지 않는다. 장비는 읽기 전용 안내.

const GROUP := "merc_detail_window"
const DESIGN := preload("res://scripts/command_theme.gd")
const PALETTE := DESIGN.WOOD_PALETTE
const ItemIcons := preload("res://scripts/item_icons.gd")
const SKILL_CONCEPT_ATLAS := preload("res://ui/icons/skills/skill_concepts_atlas.png")
const ROLE_KO := {"elite": "정예", "leader": "부대장", "bench": "대기"}
const FILTERS := [["", "전체"], ["elite", "정예"], ["leader", "부대장"], ["bench", "대기"]]

var selected_id := ""
var _filter := ""
var _panel: PanelContainer
var _phase_label: Label
var _search: LineEdit
var _filter_buttons := {}
var _list: VBoxContainer
var _head: HBoxContainer
var _tabs: TabContainer
var _stats_tab: VBoxContainer
var _skill_tab: VBoxContainer
var _rune_tab: VBoxContainer
var _gear_tab: VBoxContainer
var _hp_bar: ProgressBar
var _hp_label: Label
var _signature := ""


static func find(tree: SceneTree) -> MercDetailWindow3D:
	return tree.get_first_node_in_group(GROUP) as MercDetailWindow3D


## HUD 캔버스에 창을 하나 두고 연다. merc_id가 비면 첫 용병.
static func open_in(tree: SceneTree, merc_id: String = "") -> MercDetailWindow3D:
	var window := find(tree)
	if window == null:
		window = MercDetailWindow3D.new()
		var host: Node = tree.current_scene.get_node_or_null("HUD") if tree.current_scene != null else null
		(host if host != null else tree.root).add_child(window)
	window.open(merc_id)
	return window


func _ready() -> void:
	name = "MercDetailWindow3D"
	add_to_group(GROUP)
	theme = DESIGN.create(PALETTE)
	z_index = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build()
	get_viewport().size_changed.connect(_fit)
	hide()


func _roster() -> Node:
	return get_tree().get_first_node_in_group("mercenary_roster_3d")


func _squads() -> Node:
	return get_tree().get_first_node_in_group("squad_roster_3d")


func _label(text: String, parent: Node, size: int = 14, color: Color = PALETTE.TEXT) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label


func _button(text: String, parent: Node, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	if callback.is_valid():
		button.pressed.connect(callback)
	parent.add_child(button)
	return button


func _card(parent: Node, edge: Color = Color(PALETTE.EDGE, 0.6), margin: int = 8) -> PanelContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", DESIGN.box(PALETTE.CARD, edge, margin))
	card.set_meta("keep_style", true)
	parent.add_child(card)
	return card


func _portrait(merc: MercenaryData, size: float) -> TextureRect:
	var image := TextureRect.new()
	image.custom_minimum_size = Vector2(size, size)
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var actor: Node = _roster().get_actor(merc.id) if _roster() != null else null
	var look: String = actor._vfx_look if is_instance_valid(actor) else MercSprite3D.look_for(merc.id)
	var sheet = load(MercSprite3D.sheet_path(look))
	if sheet is Texture2D:
		var atlas := AtlasTexture.new()
		atlas.atlas = sheet
		atlas.region = MercSprite3D.portrait_region(sheet)
		image.texture = atlas
	return image


func _build() -> void:
	var backdrop := ColorRect.new()
	backdrop.color = Color(0, 0, 0, 0.32)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)
	_panel = PanelContainer.new()
	_panel.name = "Window"
	_panel.add_theme_stylebox_override("panel", DESIGN.panel_box(0, PALETTE))
	_panel.set_meta("keep_style", true)
	add_child(_panel)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 0)
	_panel.add_child(root)
	# 공통 헤더
	var head_margin := MarginContainer.new()
	for side in ["left", "right"]:
		head_margin.add_theme_constant_override("margin_" + side, 16)
	head_margin.add_theme_constant_override("margin_top", 10)
	head_margin.add_theme_constant_override("margin_bottom", 10)
	root.add_child(head_margin)
	var header := HBoxContainer.new()
	head_margin.add_child(header)
	_label("용병 상세", header, 18)
	_phase_label = _label("", header, 12, PALETTE.MUTED)
	_phase_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_phase_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var close := _button("닫기  Esc", header, close)
	close.name = "CloseButton"
	close.custom_minimum_size = Vector2(96, 30)
	root.add_child(HSeparator.new())
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 0)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(body)
	# 왼쪽 목록
	var left_margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		left_margin.add_theme_constant_override("margin_" + side, 12)
	left_margin.custom_minimum_size = Vector2(244, 0)
	body.add_child(left_margin)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 8)
	left_margin.add_child(left)
	var count := _label("", left, 13)
	count.name = "CountLabel"
	_search = LineEdit.new()
	_search.placeholder_text = "이름 또는 직업 검색"
	_search.text_changed.connect(func(_t: String): _rebuild_list())
	left.add_child(_search)
	var filters := HBoxContainer.new()
	filters.add_theme_constant_override("separation", 4)
	left.add_child(filters)
	for entry in FILTERS:
		var b := _button(entry[1], filters, _set_filter.bind(entry[0]))
		b.toggle_mode = true
		b.add_theme_font_size_override("font_size", 12)
		_filter_buttons[entry[0]] = b
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(scroll)
	_list = VBoxContainer.new()
	_list.name = "MercList"
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 6)
	scroll.add_child(_list)
	body.add_child(VSeparator.new())
	# 오른쪽 상세
	var right_margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		right_margin.add_theme_constant_override("margin_" + side, 16)
	right_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(right_margin)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 12)
	right_margin.add_child(right)
	_head = HBoxContainer.new()
	_head.add_theme_constant_override("separation", 14)
	right.add_child(_head)
	_tabs = TabContainer.new()
	_tabs.name = "DetailTabs"
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(_tabs)
	_stats_tab = _tab("능력치")
	_skill_tab = _tab("스킬")
	_rune_tab = _tab("룬")
	_gear_tab = _tab("장비")
	_fit()


func _tab(title: String) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = title
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_tabs.add_child(scroll)
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 10)
	scroll.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	margin.add_child(box)
	return box


func _fit() -> void:
	if _panel == null:
		return
	var view := get_viewport_rect().size
	var w := minf(1080.0, view.x - 48.0)
	var h := minf(620.0, view.y - 52.0 - 57.0 - 24.0)
	_panel.size = Vector2(w, h)
	_panel.position = Vector2((view.x - w) / 2.0, 52.0 + (view.y - 52.0 - 57.0 - h) / 2.0)


func open(merc_id: String = "") -> void:
	var mercs := _mercs()
	if merc_id == "" and not mercs.is_empty():
		merc_id = mercs[0].id
	selected_id = merc_id
	_signature = ""
	_fit()
	show()
	_refresh()


func close() -> void:
	hide()


func _set_filter(role: String) -> void:
	_filter = role
	_rebuild_list()


func _mercs() -> Array:
	return MercenaryRoster.get_mercenaries().filter(func(m): return m.alive)


func _role(id: String) -> String:
	var squads := _squads()
	return squads.role_of(id) if squads != null else ""


func _hp(merc: MercenaryData) -> int:
	var actor: Node = _roster().get_actor(merc.id) if _roster() != null else null
	return actor.current_hp if is_instance_valid(actor) else MercCare3D.hp(merc)


func _grade(merc: MercenaryData) -> String:
	return str(MercCandidates.GRADE_NAMES.get(str(merc.get_meta("grade", "common")), "일반"))


func _process(_delta: float) -> void:
	if not visible:
		return
	var merc: MercenaryData = MercenaryRoster.get_mercenary(selected_id)
	if _detail_signature(merc) != _signature:
		_refresh()


func _detail_signature(merc: MercenaryData) -> String:
	var condition: Array = []
	if merc != null:
		condition = [MercCare3D.is_wounded(merc), MercCare3D.fatigue(merc), MercCare3D.busy_reason(merc), _equipment(merc)]
	return str([_mercs().map(func(m): return [m.id, m.level, _hp(m), _role(m.id)]),
		Runes3D.stock(get_tree()), Runes3D.equipped(merc), Runes3D.active(get_tree(), merc), GameTime.get_phase(), selected_id, condition])


func _refresh() -> void:
	var merc: MercenaryData = MercenaryRoster.get_mercenary(selected_id)
	_signature = _detail_signature(merc)
	_phase_label.text = "낮 · 관리" if GameTime.get_phase() == GameTime.Phase.DAY else "밤 · 전투 중 (시간은 흐릅니다)"
	_rebuild_list()
	_rebuild_detail()


func _rebuild_list() -> void:
	for b in _filter_buttons:
		_filter_buttons[b].set_pressed_no_signal(b == _filter)
	var mercs := _mercs()
	var count: Label = _list.get_parent().get_parent().get_node("CountLabel")
	count.text = "보유 용병 %d / %d" % [mercs.size(), InnCapacity.get_mercenary_capacity()]
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	var query := _search.text.strip_edges().to_lower()
	var shown := 0
	for merc in mercs:
		var m: MercenaryData = merc
		if _filter != "" and _role(m.id) != _filter:
			continue
		if query != "" and not (m.display_name.to_lower().contains(query) or m.get_class_name_ko().contains(query)):
			continue
		shown += 1
		var picked := m.id == selected_id
		var card := _card(_list, PALETTE.ACCENT if picked else Color(PALETTE.EDGE, 0.6), 6)
		card.name = "Merc_" + m.id
		card.mouse_filter = Control.MOUSE_FILTER_STOP
		card.gui_input.connect(func(event: InputEvent):
			if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
				select(m.id))
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(row)
		row.add_child(_portrait(m, 36))
		var names := VBoxContainer.new()
		names.add_theme_constant_override("separation", 0)
		names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		names.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(names)
		var top := HBoxContainer.new()
		top.mouse_filter = Control.MOUSE_FILTER_IGNORE
		names.add_child(top)
		_label(m.display_name, top, 13)
		_label(ROLE_KO.get(_role(m.id), ""), top, 11, PALETTE.ACCENT)
		_label("Lv.%d · %s · %s" % [m.level, _grade(m), m.get_class_name_ko()], names, 11, PALETTE.MUTED)
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0, 4)
		bar.max_value = m.max_hp
		bar.value = _hp(m)
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if bar.value < m.max_hp * 0.5:
			bar.add_theme_stylebox_override("fill", DESIGN.bar_fill(PALETTE.BAD))
		names.add_child(bar)
	if shown == 0:
		_label("조건에 맞는 용병이 없습니다", _list, 12, PALETTE.MUTED)


func select(merc_id: String) -> void:
	selected_id = merc_id
	_refresh()


func _clear(box: Node) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()


func _rebuild_detail() -> void:
	_clear(_head)
	_clear(_stats_tab)
	_clear(_skill_tab)
	_clear(_rune_tab)
	_clear(_gear_tab)
	var merc: MercenaryData = MercenaryRoster.get_mercenary(selected_id)
	if merc == null or not merc.alive:
		_label("보유 용병이 없습니다. 주점에서 고용하세요.", _head, 14, PALETTE.MUTED)
		_tabs.hide()
		return
	_tabs.show()
	var frame := _card(_head, Color(PALETTE.EDGE, 0.6), 4)
	frame.add_child(_portrait(merc, 72))
	var names := VBoxContainer.new()
	names.add_theme_constant_override("separation", 2)
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_head.add_child(names)
	var line := HBoxContainer.new()
	names.add_child(line)
	_label(merc.display_name, line, 20)
	_label("%s · %s" % [_grade(merc), merc.get_class_name_ko()], line, 12, PALETTE.MUTED).size_flags_vertical = Control.SIZE_SHRINK_END
	var element := ElementSkills3D.element_of_look(MercSprite3D.look_for(merc.id))
	var info := HBoxContainer.new()
	names.add_child(info)
	_label("Lv.%d / %d" % [merc.level, ElementSkills3D.MAX_LEVEL], info, 13)
	var role := _role(merc.id)
	if role != "":
		_label(ROLE_KO[role], info, 13, PALETTE.ACCENT)
	if element != "":
		_label("고유 속성 · %s" % ElementSkills3D.ELEMENT_NAMES[element], info, 13, ElementSkills3D.ELEMENT_COLORS[element])
	var states: Array[String] = []
	if MercCare3D.is_wounded(merc):
		states.append("부상")
	if MercCare3D.is_fatigued(merc):
		states.append("피로")
	var busy := MercCare3D.busy_reason(merc)
	if busy != "":
		states.append(busy)
	var condition := _label("정상" if states.is_empty() else " · ".join(states), names, 12, PALETTE.MUTED if states.is_empty() else PALETTE.BAD)
	condition.name = "MercCondition"
	var hp_box := VBoxContainer.new()
	hp_box.custom_minimum_size = Vector2(240, 0)
	hp_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_head.add_child(hp_box)
	_label("현재 체력", hp_box, 12, PALETTE.MUTED)
	_hp_label = _label("%d / %d" % [_hp(merc), merc.max_hp], hp_box, 18)
	_hp_bar = ProgressBar.new()
	_hp_bar.show_percentage = false
	_hp_bar.custom_minimum_size = Vector2(0, 6)
	_hp_bar.max_value = merc.max_hp
	_hp_bar.value = _hp(merc)
	_hp_bar.add_theme_stylebox_override("fill", DESIGN.bar_fill(PALETTE.BAD if _hp(merc) < merc.max_hp * 0.35 else PALETTE.GOOD))
	hp_box.add_child(_hp_bar)
	_build_stats(merc)
	_build_skills(merc)
	_build_runes(merc)
	_build_gear(merc)


func _stat_row(grid: GridContainer, name_text: String, value: String) -> void:
	var n := _label(name_text, grid, 13, PALETTE.MUTED)
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := _label(value, grid, 13)
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT


func _build_stats(merc: MercenaryData) -> void:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 28)
	grid.add_theme_constant_override("v_separation", 10)
	grid.custom_minimum_size.x = 280.0
	grid.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_stats_tab.add_child(grid)
	_stat_row(grid, "최대 체력", str(merc.max_hp))
	_stat_row(grid, "기본 공격력", str(merc.attack_damage))
	_stat_row(grid, "기본 공격 간격", "%.1f초" % merc.attack_interval)
	var reach := RangedSkills3D.range_for(merc.merc_class)
	_stat_row(grid, "지상 기본 사거리", "%d 유닛" % int(reach) if reach > 0.0 else "근접")
	_stat_row(grid, "피로 배율", "%d%%" % roundi(MercCare3D.fatigue(merc) * 100.0))


func _build_skills(merc: MercenaryData) -> void:
	var slots := ElementSkills3D.slots_for(merc)
	if slots.is_empty():
		_label("보유 스킬 없음", _skill_tab, 13, PALETTE.MUTED)
		return
	var open_count := slots.filter(func(slot): return merc.level >= int(slot.unlock)).size()
	_label("해금 %d / %d · 액티브 스킬은 전투 중 자동 사용" % [open_count, slots.size()], _skill_tab, 13, PALETTE.MUTED)
	for i in slots.size():
		var slot: Dictionary = slots[i]
		var definition: Dictionary = slot.def
		var unlocked := merc.level >= int(slot.unlock)
		var passive := str(definition.get("kind", "")) == "passive"
		var card := _card(_skill_tab, Color(PALETTE.EDGE, 0.5), 8)
		card.name = "Skill%d" % i
		if not unlocked:
			card.modulate.a = 0.72
		var row := HBoxContainer.new()
		card.add_child(row)
		var icon_texture := _skill_icon(str(slot.get("id", "")))
		if icon_texture != null:
			var icon := TextureRect.new()
			icon.custom_minimum_size = Vector2(48, 48)
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
			icon.texture = icon_texture
			icon.tooltip_text = str(definition.get("name", ""))
			icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row.add_child(icon)
		var kind := _label("패시브" if passive else "액티브", row, 12, PALETTE.MUTED)
		kind.custom_minimum_size.x = 52.0
		kind.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var text := VBoxContainer.new()
		text.add_theme_constant_override("separation", 2)
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(text)
		_label(str(definition.get("name", "?")), text, 14)
		var details := _skill_details(definition, passive)
		if not details.is_empty():
			_label(details, text, 12, PALETTE.MUTED).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var state := _label("사용 가능" if unlocked else "Lv.%d 해금" % int(slot.unlock), row, 12, PALETTE.GOOD if unlocked else PALETTE.MUTED)
		state.size_flags_vertical = Control.SIZE_SHRINK_CENTER


func _skill_icon(skill_id: String) -> Texture2D:
	var region: Rect2
	match skill_id:
		"f_meteor":
			region = Rect2(0, 0, 627, 627)
		"l_chain":
			region = Rect2(627, 0, 627, 627)
		"w_wave":
			region = Rect2(0, 627, 627, 627)
		"k_aegis":
			region = Rect2(627, 627, 627, 627)
		_:
			return null
	var atlas := AtlasTexture.new()
	atlas.atlas = SKILL_CONCEPT_ATLAS
	atlas.region = region
	return atlas


func _skill_details(definition: Dictionary, passive: bool) -> String:
	var fields: Array[String] = []
	if passive:
		var modifiers: Dictionary = definition.get("mod", {})
		if modifiers.has("power"):
			fields.append("스킬 위력 ×%s" % str(modifiers.power))
		if modifiers.has("cooldown"):
			fields.append("재사용 시간 ×%s" % str(modifiers.cooldown))
		return " · ".join(fields)
	if definition.has("power"):
		fields.append("위력 ×%s" % str(definition.power))
	if definition.has("radius"):
		fields.append("범위 %s" % str(definition.radius))
	if float(definition.get("cooldown", 0.0)) > 0.0:
		fields.append("재사용 %s초" % str(definition.cooldown))
	return " · ".join(fields)


func _build_runes(merc: MercenaryData) -> void:
	var tree := get_tree()
	var is_leader := _role(merc.id) == "leader"
	var slots := Runes3D.slot_count(merc, is_leader)
	var list := Runes3D.equipped(merc)
	_label("장착 룬 %d / %d칸%s" % [list.size(), slots, " · 부대장: 부대원에게 절반 세기로 퍼짐" if is_leader else ""], _rune_tab, 14)
	var row := HFlowContainer.new()
	row.name = "RuneSlots"
	row.add_theme_constant_override("separation", 6)
	_rune_tab.add_child(row)
	for i in maxi(slots, list.size()):
		var b: Button
		if i < list.size():
			var disabled := i != Runes3D.leader_slot(merc) if is_leader else i >= slots
			if disabled and is_leader:
				var activate := _button("%d칸 활성화" % (i + 1), row, func():
					Runes3D.select_leader(tree, merc, i)
					_refresh())
				activate.name = "RuneActivate%d" % i
				activate.disabled = GameTime.get_phase() != GameTime.Phase.DAY
			b = _button(("비활성 · " if disabled else "") + Runes3D.name_of(list[i]) + "  · 빼기", row, func():
				Runes3D.unequip(tree, merc, i)
				_refresh())
			b.add_theme_color_override("font_color", Runes3D.color_of(list[i]))
			b.icon = ItemIcons.texture_for(Runes3D.res_key(list[i]))
			b.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			b.tooltip_text = str(Runes3D.DEFS[list[i]].desc)
		else:
			b = _button("빈 칸", row, Callable())
			b.disabled = true
		b.name = "RuneSlot%d" % i
		b.custom_minimum_size = Vector2(150, 34)
	if not list.is_empty():
		var used := Runes3D.active(tree, merc)
		for pair in Runes3D.resolve(used).pairs:
			_label("%d칸 + %d칸 → %s" % [pair[0] + 1, pair[1] + 1, Runes3D.name_of(pair[2])], _rune_tab, 12)
		if WatchTower3D.garrisoned_ids(tree).has(merc.id):
			_label("탑 배치 중 · 이동과 개인 피격·회피 효과 비활성", _rune_tab, 12)
		var fx := _label("현재 효과 · " + Runes3D.describe(used), _rune_tab, 12, PALETTE.MUTED)
		fx.name = "RuneEffects"
		fx.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if list.size() >= slots:
		_label("칸이 모두 찼습니다 · 칸을 눌러 빼면 다른 룬을 끼울 수 있습니다", _rune_tab, 12, PALETTE.MUTED)
		return
	_rune_tab.add_child(HSeparator.new())
	var stock := Runes3D.stock(tree)
	_label("공용 보관 룬", _rune_tab, 14)
	if stock.is_empty():
		_label("가진 룬 없음 (던전 · 룬 공방 · 망령)", _rune_tab, 12, PALETTE.MUTED)
		return
	var grid := GridContainer.new()
	grid.name = "RuneStock"
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	_rune_tab.add_child(grid)
	for id in stock:
		var block := Runes3D.equip_block(tree, merc, id, is_leader)
		var b := _button("+ %s ×%d" % [Runes3D.name_of(id), stock[id]], grid, func():
			var result := Runes3D.equip(tree, merc, id, is_leader)
			if result.get("ok", false) and str(result.get("discovered", "")) != "":
				var hud := tree.get_first_node_in_group("command_hud_3d")
				if hud != null:
					hud._event("룬 반응 발견! %s — 룬 공방에서 합성할 수 있습니다" % Runes3D.name_of(result.discovered), false)
			_refresh())
		b.name = "RuneEquip_" + id
		b.disabled = block != ""
		b.tooltip_text = block if block != "" else Runes3D.preview(tree, list, id)
		b.add_theme_color_override("font_color", Runes3D.color_of(id))
		b.icon = ItemIcons.texture_for(Runes3D.res_key(id))
		b.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _equipment(merc: MercenaryData) -> Dictionary:
	var inventory := get_tree().root.get_node_or_null("EquipmentInventory")
	var result := {}
	if inventory != null and inventory.has_method("get_equipped_item_ids"):
		var bindings: Dictionary = inventory.get_equipped_item_ids(merc.id)
		for slot in bindings:
			var item: Dictionary = inventory.get_item(str(bindings[slot]))
			var options: Dictionary = item.get("options", {})
			result[slot] = options.get("display_name", item.get("definition_id", ""))
	return result


func _build_gear(merc: MercenaryData) -> void:
	var gear := _equipment(merc)
	if gear.is_empty():
		_label("장착한 장비 없음", _gear_tab, 13, PALETTE.MUTED)
	for slot in gear:
		var row := HBoxContainer.new()
		_gear_tab.add_child(row)
		_label(str(slot), row, 13, PALETTE.MUTED)
		_label(str(gear[slot]), row, 14)
	_label("장비 효과는 전투 연동 준비 중입니다.", _gear_tab, 12, PALETTE.MUTED)


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()
