extends Control
class_name MercDetailWindow3D

## 용병 정보(2026-12-23 지휘관의 장부). 왼쪽 쪽: 전신·등급 도장·체력·능력치·보유 용병 얼굴(검색·역할 거르기).
## 오른쪽 쪽: 스킬(어디를 때리는지 칸 그림)·룬·장비. 수치는 MercenaryData·MercCare3D·실제 Actor에서 읽고, 룬은 Runes3D로 끼우고 뺀다.
## 장비는 한손검 맞바꾸기만 된다(MercSwords3D). 다른 장비는 읽기 전용 안내.

const GROUP := "merc_detail_window"
const Kit := preload("res://scripts/window_kit.gd")
const Style := preload("res://scripts/board_style.gd")
const TRAITS := preload("res://scripts/merc_traits_3d.gd")
const SkillMark := preload("res://scripts/skill_mark.gd")
const RANKS := preload("res://scripts/skill_ranks_3d.gd")
const PALETTE := Kit.PAGE
const ItemIcons := preload("res://scripts/item_icons.gd")
const Figure := preload("res://scripts/merc_figure_3d.gd")
const ROLE_KO := {"elite": "정예", "leader": "부대장", "bench": "대기"}
const FILTERS := [["", "전체"], ["elite", "정예"], ["leader", "부대장"], ["bench", "대기"]]

var selected_id := ""
var k := 1.0
var _filter := ""
var _shade: TextureRect
var _book: Panel
var _tabs: HBoxContainer
var _left: VBoxContainer
var _right: ScrollContainer
var _who: VBoxContainer
var _figure: Figure   # 창이 열려 있는 동안만 둔다
var _tools: HBoxContainer
var _count: Label
var _search: LineEdit
var _filter_buttons := {}
var _list: HFlowContainer
var _skills: VBoxContainer
var _signature := ""
var _naming := false   # 이름을 고치는 중
var _name_edit: LineEdit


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
	set_meta("own_theme", true)
	z_index = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build()
	get_viewport().size_changed.connect(_fit)
	hide()


## 왼쪽 위 시간판은 책 밖에 보이므로 속도 버튼을 그대로 누를 수 있다.
func _has_point(point: Vector2) -> bool:
	return not Rect2(0, 0, _book.position.x, 240 * k).has_point(point)


func _roster() -> Node:
	return get_tree().get_first_node_in_group("mercenary_roster_3d")


func _squads() -> Node:
	return get_tree().get_first_node_in_group("squad_roster_3d")


func _button(text: String, parent: Node, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	if callback.is_valid():
		button.pressed.connect(callback)
	parent.add_child(button)
	return button


func _build() -> void:
	_shade = Kit.shade(0.1, 0.55)
	add_child(_shade)
	_book = Panel.new()
	_book.name = "Window"
	_book.set_meta("keep_style", true)
	add_child(_book)
	_tabs = Kit.book_tabs(self, "merc", close)
	_left = VBoxContainer.new()
	add_child(_left)
	_who = VBoxContainer.new()
	_who.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_left.add_child(_who)
	_tools = HBoxContainer.new()
	_left.add_child(_tools)
	_count = Kit.label(_tools, "", "Small")
	_count.name = "CountLabel"
	for entry in FILTERS:
		var b := _button(entry[1], _tools, _set_filter.bind(entry[0]))
		b.toggle_mode = true
		_filter_buttons[entry[0]] = b
	_search = LineEdit.new()
	_search.placeholder_text = "이름, 직업"
	_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search.text_changed.connect(func(_t: String): _rebuild_list())
	_tools.add_child(_search)
	_list = HFlowContainer.new()
	_list.name = "MercList"
	_left.add_child(_list)
	_right = ScrollContainer.new()
	_right.name = "RightPage"
	_right.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_right)
	_skills = VBoxContainer.new()
	_skills.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var inset := MarginContainer.new()   # 스크롤 막대에 글이 닿지 않게
	inset.add_theme_constant_override("margin_right", 14)
	inset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inset.add_child(_skills)
	_right.add_child(inset)


func _fit() -> void:
	var view := get_viewport_rect().size
	k = Kit.scale_for(view)
	theme = Kit.theme(PALETTE, k)
	var book := Kit.book_rect(view, k)
	_book.position = book.position
	_book.size = book.size
	_book.add_theme_stylebox_override("panel", Kit.book_box(k))
	Kit.place_tabs(_tabs, book, k)
	for entry in [[_left, 0], [_right, 1]]:
		var page := Kit.page_rect(book, k, entry[1])
		entry[0].position = page.position
		entry[0].size = page.size
	if visible:
		_refresh()


func open(merc_id: String = "") -> void:
	var mercs := _mercs()
	if merc_id == "" and not mercs.is_empty():
		merc_id = mercs[0].id
	selected_id = merc_id
	_naming = false
	show()
	_fit()


func close() -> void:
	_naming = false
	hide()
	_drop_figure()


func _drop_figure() -> void:
	if _figure != null:
		_figure.queue_free()
	_figure = null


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


func _process(_delta: float) -> void:
	if not visible:
		return
	var merc: MercenaryData = MercenaryRoster.get_mercenary(selected_id)
	if not _naming and _detail_signature(merc) != _signature:
		_refresh()


func _detail_signature(merc: MercenaryData) -> String:
	var condition: Array = []
	if merc != null:
		condition = [merc.potion_slot_id, merc.potion_slot_count, _free_potions(), MercCare3D.is_wounded(merc), MercCare3D.fatigue(merc), MercCare3D.busy_reason(merc), DefensePosts3D.post_of_merc(merc), _equipment(merc), MercSwords3D.busy_block(merc)]
		if not RANKS.kit_of(merc).is_empty():
			condition.append_array([RANKS.ranks(merc), RANKS.reset_block(get_tree(), merc)])
	return str([_mercs().map(func(m): return [m.id, m.level, _hp(m), _role(m.id), m.display_name, TRAITS.raw_of(m)]),
		Runes3D.stock(get_tree()), Runes3D.equipped(merc), Runes3D.active(get_tree(), merc), GameTime.get_phase(), selected_id, condition])


func _refresh() -> void:
	var merc: MercenaryData = MercenaryRoster.get_mercenary(selected_id)
	_signature = _detail_signature(merc)
	_rebuild_list()
	_rebuild_detail()


# ── 왼쪽 쪽 ──────────────────────────────────────────────────

func _rebuild_list() -> void:
	for b in _filter_buttons:
		_filter_buttons[b].set_pressed_no_signal(b == _filter)
	var mercs := _mercs()
	_count.text = "용병 %d / %d" % [mercs.size(), InnCapacity.get_mercenary_capacity()]
	Kit.clear(_list)
	var query := _search.text.strip_edges().to_lower()
	for merc in mercs:
		var m: MercenaryData = merc
		if _filter != "" and _role(m.id) != _filter:
			continue
		if query != "" and not (m.display_name.to_lower().contains(query) or m.get_class_name_ko().contains(query)):
			continue
		var face := Button.new()
		face.name = "Merc_" + m.id
		face.focus_mode = Control.FOCUS_NONE
		face.custom_minimum_size = Vector2(52, 58) * k
		face.tooltip_text = "%s  %s, 레벨 %d%s" % [m.display_name, m.get_class_name_ko(), m.level, "\n" + ROLE_KO[_role(m.id)] if ROLE_KO.has(_role(m.id)) else ""]
		for state in ["normal", "hover", "pressed", "focus"]:
			face.add_theme_stylebox_override(state, StyleBoxEmpty.new())
		var grade: Color = Style.GRADES.get(str(m.get_meta("grade", "common")), Style.GRADES.common)
		var picture := Style.portrait(Kit.look_of(get_tree(), m.id))
		var ratio := clampf(float(_hp(m)) / maxf(m.max_hp, 1.0), 0.0, 1.0)
		face.draw.connect(_draw_face.bind(face, picture, grade, ratio, m.id == selected_id))
		face.pressed.connect(select.bind(m.id))
		_list.add_child(face)
	if _list.get_child_count() == 0:
		Kit.label(_list, "조건에 맞는 용병 없음", "Small")


func _draw_face(face: Button, picture: Texture2D, grade: Color, ratio: float, chosen: bool) -> void:
	var side := 52.0 * k
	var up := 0.0 if chosen or face.is_hovered() else 4.0 * k
	var seat := Rect2(0, up, side, side)
	face.draw_rect(seat, PALETTE.ACCENT if chosen else PALETTE.TEXT)
	face.draw_rect(seat.grow(-2 * k), grade)
	face.draw_rect(seat.grow(-4 * k), Color("3a405a"))
	if picture != null:
		face.draw_texture_rect(picture, seat.grow(-4 * k), false)
	if ratio < 1.0:
		face.draw_rect(Rect2(seat.position + Vector2(4, 43) * k, Vector2(44, 5) * k), Color("1c100a"))
		face.draw_rect(Rect2(seat.position + Vector2(4, 43) * k, Vector2(44 * ratio, 5) * k), Style.GOOD if ratio >= 0.5 else Style.BAD)
	if chosen:
		face.draw_rect(Rect2(0, side + 2 * k, side, 4 * k), PALETTE.ACCENT)


func select(merc_id: String) -> void:
	_naming = false
	selected_id = merc_id
	_refresh()


## 등급 도장. 컨테이너가 기울기를 지우므로 빈 칸 안에 넣는다.
func _stamp(parent: Node, text: String, color: Color) -> void:
	var seat := Control.new()
	seat.custom_minimum_size = Vector2(104, 56) * k
	parent.add_child(seat)
	var mark := Kit.label(seat, text, "Head")
	mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mark.add_theme_color_override("font_color", color)
	mark.add_theme_stylebox_override("normal", Style.flat(Color.TRANSPARENT, 6 * k, color, maxi(2, roundi(3 * k))))
	mark.size = Vector2(92, 40) * k
	mark.position = Vector2(6, 12) * k
	mark.pivot_offset = mark.size / 2
	mark.rotation = deg_to_rad(-6)


## 이름과 연필 단추. 고치는 중이면 입력 칸(1~8자, 비우면 원래 이름).
func _build_name(parent: Node, merc: MercenaryData) -> void:
	var row := HBoxContainer.new()
	row.name = "NameRow"
	parent.add_child(row)
	if not _naming:
		Kit.label(row, merc.display_name, "Title")
		var pencil := _button("", row, _start_naming)
		pencil.name = "RenameButton"
		pencil.tooltip_text = "이름 바꾸기"
		pencil.custom_minimum_size = Vector2(34, 34) * k
		pencil.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pencil.draw.connect(_draw_pencil.bind(pencil))
		return
	_name_edit = LineEdit.new()
	_name_edit.name = "NameEdit"
	_name_edit.max_length = TRAITS.NAME_MAX
	_name_edit.text = merc.display_name
	_name_edit.placeholder_text = MercCandidates.name_of_look(MercSprite3D.look_for(merc.id))
	_name_edit.custom_minimum_size.x = 190 * k
	_name_edit.add_theme_font_override("font", Style.head())
	_name_edit.add_theme_font_size_override("font_size", maxi(12, roundi(22 * k)))
	_name_edit.text_submitted.connect(func(_t: String): _finish_naming(true))
	_name_edit.gui_input.connect(func(event: InputEvent):
		if event.is_action_pressed("ui_cancel"):
			_name_edit.accept_event()
			_finish_naming.call_deferred(false))
	row.add_child(_name_edit)
	_button("확인", row, _finish_naming.bind(true)).name = "NameOk"
	_button("취소", row, _finish_naming.bind(false)).name = "NameCancel"
	Kit.label(parent, "8자까지. 비우면 원래 이름으로 돌아갑니다.", "Small")


func _draw_pencil(button: Button) -> void:
	var s := button.size
	var ink: Color = Color.WHITE if button.is_hovered() else Kit.CREAM
	var tip := Vector2(0.26, 0.74) * s
	var end := Vector2(0.74, 0.26) * s
	var side := Vector2(0.075, 0.075) * s
	button.draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(0.15, -0.15) * s - side, end - side, end + side, tip + Vector2(0.15, -0.15) * s + side]), ink)


func _start_naming() -> void:
	_naming = true
	_refresh()
	_name_edit.grab_focus()
	_name_edit.select_all()


func _finish_naming(keep: bool) -> void:
	var merc: MercenaryData = MercenaryRoster.get_mercenary(selected_id)
	if not _naming:
		return
	_naming = false
	if keep and merc != null:
		TRAITS.rename(get_tree(), merc, _name_edit.text)
	_refresh()


func _rebuild_detail() -> void:
	if _figure != null and _figure.get_parent() != null:   # 체력이나 룬이 바뀔 때마다 모델을 다시 세우지 않는다
		_figure.get_parent().remove_child(_figure)
	Kit.clear(_who)
	Kit.clear(_skills)
	var merc: MercenaryData = MercenaryRoster.get_mercenary(selected_id)
	if merc == null or not merc.alive:
		_drop_figure()
		Kit.label(_who, "보유 용병 없음", "Title")
		Kit.label(_who, "주점에서 용병을 고용하세요.", "", true)
		return
	var grade_key := str(merc.get_meta("grade", "common"))
	var head := HBoxContainer.new()
	_who.add_child(head)
	var names := VBoxContainer.new()
	names.add_theme_constant_override("separation", 0)
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(names)
	_build_name(names, merc)
	var line := HBoxContainer.new()
	names.add_child(line)
	Kit.label(line, "%s, 레벨 %d" % [merc.get_class_name_ko(), merc.level], "Small")
	var role := _role(merc.id)
	if role != "":
		Kit.label(line, ROLE_KO[role], "Accent")
	var element := ElementSkills3D.element_of_look(MercSprite3D.look_for(merc.id))
	if element != "":
		Kit.label(line, "%s 속성" % ElementSkills3D.ELEMENT_NAMES[element], "Accent").add_theme_color_override("font_color", ElementSkills3D.ELEMENT_COLORS[element].darkened(0.6))
	TRAITS.chips(names, TRAITS.of(merc), TRAITS.INK, "Small")
	_stamp(head, str(MercCandidates.GRADE_NAMES.get(grade_key, "일반")), Color(Style.GRADES.get(grade_key, Style.GRADES.common)).darkened(0.4))
	# 전신
	var stage := PanelContainer.new()
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage.set_meta("keep_style", true)
	_who.add_child(stage)
	stage.add_theme_stylebox_override("panel", _stage_box(Style.GRADES.get(grade_key, Style.GRADES.common)))
	var shape := Kit.look_of(get_tree(), merc.id)
	var sword := MercSwords3D.borrowed(merc)
	if _figure != null and _figure.key != shape + "/" + sword:
		_drop_figure()
	if _figure != null:
		stage.add_child(_figure)
	else:
		_figure = Figure.new()
		stage.add_child(_figure)
		if not _figure.setup(shape, sword):
			_drop_figure()
			Kit.picture(stage, Kit.figure(shape), Vector2(0, 120 * k))
	# 체력
	var hp := _hp(merc)
	var life := HBoxContainer.new()
	_who.add_child(life)
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 14 * k)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.max_value = merc.max_hp
	bar.value = hp
	bar.add_theme_stylebox_override("fill", Style.flat(PALETTE.BAD if hp < merc.max_hp * 0.35 else PALETTE.GOOD, 0))
	life.add_child(bar)
	Kit.label(life, "%d / %d" % [hp, merc.max_hp], "Num")
	var states: Array[String] = []
	if MercCare3D.is_wounded(merc):
		states.append("부상")
	if MercCare3D.is_fatigued(merc):
		states.append("피로")
	var busy := MercCare3D.busy_reason(merc)
	if busy != "":
		states.append(busy)
	var condition := Kit.label(life, "정상" if states.is_empty() else ", ".join(states), "Good" if states.is_empty() else "Bad")
	condition.name = "MercCondition"
	# 능력치
	var stats := HBoxContainer.new()
	stats.name = "Stats"
	_who.add_child(stats)
	var reach := RangedSkills3D.range_for(merc.merc_class)
	Kit.stat(stats, "공격력", str(merc.attack_damage))
	Kit.stat(stats, "공격 간격", "%.1f초" % merc.attack_interval)
	Kit.stat(stats, "사거리", str(int(reach)) if reach > 0.0 else "근접")
	Kit.stat(stats, "피로", "%d%%" % roundi(MercCare3D.fatigue(merc) * 100.0))
	var post := "미지정" if merc.defense_zone == MercenaryData.DefenseZone.NONE else DefensePosts3D.name_of(DefensePosts3D.post_of_merc(merc))
	Kit.stat(stats, "자리", post).add_theme_font_size_override("font_size", maxi(12, roundi(17 * k)))
	_build_potion_slot(merc)
	_build_skills(merc)
	_build_runes(merc)
	_build_gear(merc)


const HEALING := MercenaryPotionService.BASIC


func _free_potions() -> int:
	return MercenaryPotionService.village_balance(get_tree())


func _build_potion_slot(merc: MercenaryData) -> void:
	var equipped := merc.has_potion_slot()
	var id := merc.potion_slot_id if equipped else HEALING
	var free := MercenaryPotionService.village_balance(get_tree(), id)
	var stock := VillageResources.get_amount(PotionCraftService.STOCK_PREFIX + id)
	var name_text := PotionData.get_definition(id).display_name
	_section("마을 방어", "%s · 창고 %d병 · %s" % [name_text, stock, "미배정 %d병" % free if free >= 0 else "%d병 부족" % -free])
	var day := GameTime.get_phase() == GameTime.Phase.DAY
	if equipped:
		var remove := _button("%s %d병 장착 중 · 해제" % [name_text, merc.potion_slot_count], _skills, func():
			if GameTime.get_phase() == GameTime.Phase.DAY:
				merc.unequip_potion()
				_refresh())
		remove.name = "EquipHealingPotion"
		remove.disabled = not day
		Kit.label(_skills, PotionData.get_definition(id).description, "Small", true)
		return
	for pid in PotionData.combat_ids():
		var left := MercenaryPotionService.village_balance(get_tree(), pid)
		if pid != HEALING and VillageResources.get_amount("potion:" + pid) < 1:
			continue
		var data := PotionData.get_definition(pid)
		var can := PotionData.can_equip(pid, merc.merc_class == MercenaryData.MercClass.MAGE)
		var button := _button(data.display_name + (" 1병 장착" if can else " · 마법사 전용"), _skills, _assign_bottle.bind(merc, pid))
		button.name = "EquipHealingPotion" if pid == HEALING else "Equip_" + pid
		button.disabled = not day or left <= 0 or not can
		button.tooltip_text = "%s · 남은 수량 %d" % [data.description, maxi(0, left)]
	Kit.label(_skills, "낮에 장착 · 밤에 조건 충족 시 한 번 사용", "Small", true)


func _assign_bottle(merc: MercenaryData, id: String) -> void:
	if not merc.alive or GameTime.get_phase() != GameTime.Phase.DAY or merc.has_potion_slot():
		return
	if MercenaryPotionService.village_balance(get_tree(), id) > 0:
		merc.equip_potion(id, 1)
	_refresh()


## 전신 뒤: 양피지 빛에 등급색을 조금 섞는다.
func _stage_box(grade: Color) -> StyleBox:
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray([Color("f0ddb4").lerp(grade, 0.12), Color("8a6446").lerp(grade.darkened(0.45), 0.4)])
	var texture := GradientTexture2D.new()
	texture.gradient = ramp
	texture.width = 256
	texture.height = 256
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.42)
	texture.fill_to = Vector2(1.1, 0.9)
	var box := StyleBoxTexture.new()
	box.texture = texture
	box.set_content_margin_all(0)
	return box


# ── 오른쪽 쪽 ────────────────────────────────────────────────

func _section(title: String, note := "") -> void:
	var row := HBoxContainer.new()
	_skills.add_child(row)
	Kit.label(row, title, "Head").size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if note != "":
		Kit.label(row, note, "Small").size_flags_vertical = Control.SIZE_SHRINK_END
	var line := ColorRect.new()
	line.color = PALETTE.TEXT
	line.custom_minimum_size.y = maxf(1, roundf(2 * k))
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skills.add_child(line)


func _build_skills(merc: MercenaryData) -> void:
	var slots := ElementSkills3D.slots_for(merc)
	var open_count := slots.filter(func(slot): return merc.level >= int(slot.unlock)).size()
	var ranked := not RANKS.kit_of(merc).is_empty()
	if ranked:
		_build_rank_bar(merc)
	else:
		_section("스킬", "%d / %d · 전투 중 자동 사용" % [open_count, slots.size()] if not slots.is_empty() else "")
	if slots.is_empty():
		Kit.label(_skills, "보유 스킬 없음", "Small")
	for i in slots.size():
		var slot: Dictionary = slots[i]
		var definition: Dictionary = slot.def
		var unlocked := merc.level >= int(slot.unlock)
		var passive := str(definition.get("kind", "")) == "passive"
		var card := PanelContainer.new()
		card.name = "Skill%d" % i
		card.set_meta("keep_style", true)
		var plain := Style.flat(Color.TRANSPARENT, 4 * k, Color(PALETTE.TEXT, 0.25))
		plain.border_width_bottom = 1
		card.add_theme_stylebox_override("panel", plain)
		card.tooltip_text = str(definition.get("note", ""))
		if not unlocked:
			card.modulate.a = 0.6
		_skills.add_child(card)
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(row)
		var hole := Kit.board(row, "Socket")
		hole.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		Kit.picture(hole, Kit.skill_icon(str(slot.get("id", "")), str(definition.get("kind", ""))), Vector2.ONE * 50 * k)
		var text := VBoxContainer.new()
		text.add_theme_constant_override("separation", 0)
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		text.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(text)
		Kit.label(text, str(definition.get("name", "?")), "Head").add_theme_font_size_override("font_size", maxi(13, roundi(18 * k)))
		var details := _skill_details(definition, passive)
		if not details.is_empty():
			Kit.label(text, details, "Small", true)
		var mark := SkillMark.new()   # 닿는 범위
		mark.setup(definition, 40 * k)
		mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(mark)
		var state := "레벨 %d" % int(slot.unlock) if not unlocked else "항상" if passive else "%s초" % str(snappedf(float(definition.get("cooldown", 0.0)), 0.1)).trim_suffix(".0")
		if ranked:
			_build_rank(merc, i, slot, text, row, state)
		else:
			Kit.label(row, state, "Good" if unlocked else "Accent").size_flags_vertical = Control.SIZE_SHRINK_CENTER


## 스킬 단계를 쓰는 용병(SkillRanks3D.KITS)만: 남은 점수, 자동 배분, 초기화와 못 하는 이유.
func _build_rank_bar(merc: MercenaryData) -> void:
	var points := RANKS.points(merc)
	_section("스킬", "남은 점수 %d점" % points)
	var row := HBoxContainer.new()
	_skills.add_child(row)
	var auto := _button("자동 배분", row, func():
		RANKS.auto(merc)
		_refresh())
	auto.name = "RankAuto"
	auto.disabled = points == 0
	var block := RANKS.reset_block(get_tree(), merc)
	var reset := _button("단계 초기화, %d골드" % RANKS.reset_cost(merc), row, func():
		RANKS.reset(get_tree(), merc)
		_refresh())
	reset.name = "RankReset"
	reset.disabled = block != ""
	if block != "":
		Kit.label(row, block, "Small", true).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if points == 0:
		Kit.label(_skills, "남은 점수 없음. " + ("레벨이 오를 때마다 1점을 얻습니다." if merc.level < ElementSkills3D.MAX_LEVEL else "최고 레벨이라 초기화해야 다시 올립니다."), "Bad", true).name = "RankShort"


func _build_rank(merc: MercenaryData, index: int, slot: Dictionary, text: Node, row: Node, state: String) -> void:
	var change := RANKS.next_change(slot.id, slot.rank)
	if change != "":
		Kit.label(text, "%d단계: %s" % [slot.rank + 1, _keep_words(change)], "Accent", true)
	var side := VBoxContainer.new()
	side.add_theme_constant_override("separation", roundi(2 * k))
	side.custom_minimum_size.x = 84 * k
	side.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	side.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(side)
	Kit.label(side, "%d / %d단계" % [slot.rank, RANKS.MAX_RANK], "Good").horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	Kit.label(side, state, "Small").horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var short := RANKS.points(merc) == 0
	var up := _button("끝 단계" if change == "" else "점수 부족" if short else "올리기", side, func():
		RANKS.raise(merc, index)
		_refresh())
	up.name = "RankUp%d" % index
	up.disabled = change == "" or short


## 줄이 낱말 가운데서 끊기거나 가운뎃점으로 시작하지 않게 한다(U+2060 = 붙임, 보이지 않는다).
static func _keep_words(text: String) -> String:
	return RegEx.create_from_string("(?<=[가-힣])(?=[가-힣])").sub(text, "\u2060", true).replace(" · ", "\u00a0· ")


## 스킬 자료를 한 줄로. 설명글이 있으면 위력과 설명글, 없으면 수치만 쓴다.
static func _skill_details(definition: Dictionary, passive: bool) -> String:
	var fields: Array[String] = []
	var note := str(definition.get("note", ""))
	if note != "":
		# 단계 설명에는 위력이 이미 들어 있다.
		var plain := passive or not definition.has("power") or note.contains("배 피해")
		return _keep_words(note if plain else "위력 %s배 · %s" % [str(definition.power), note])
	if passive:
		var modifiers: Dictionary = definition.get("mod", {})
		if modifiers.has("power"):
			fields.append("스킬 위력 %+d%%" % roundi((float(modifiers.power) - 1.0) * 100.0))
		if modifiers.has("cooldown"):
			fields.append("스킬 재사용 시간 %+d%%" % roundi((float(modifiers.cooldown) - 1.0) * 100.0))
	else:
		if definition.has("power"):
			fields.append("위력 %s배" % str(definition.power))
		if definition.get("stun", 0.0) is float and float(definition.get("stun", 0.0)) > 0.0:
			fields.append("%s초 기절" % str(definition.stun))
		if definition.get("slow") is Array:
			fields.append("%s초 느려짐" % str(definition.slow[1]))
		if definition.get("burn") is Array:
			fields.append("%s초 화상" % str(definition.burn[1]))
		if definition.has("push"):
			fields.append("밀어냄")
		if definition.has("pull") or definition.has("pull_distance"):
			fields.append("끌어당김")
		if definition.has("radius"):
			fields.append("범위 %s" % str(definition.radius).trim_suffix(".0"))
	return " · ".join(fields)


func _build_runes(merc: MercenaryData) -> void:
	var tree := get_tree()
	var is_leader := _role(merc.id) == "leader"
	var slots := Runes3D.slot_count(merc, is_leader)
	var list := Runes3D.equipped(merc)
	_section("룬", "%d / %d칸%s" % [list.size(), slots, ", 부대원에게 절반 세기로 퍼짐" if is_leader else ""])
	var row := HFlowContainer.new()
	row.name = "RuneSlots"
	_skills.add_child(row)
	for i in maxi(slots, list.size()):
		var b: Button
		if i < list.size():
			var disabled := i != Runes3D.leader_slot(merc) if is_leader else i >= slots or list.find(list[i]) != i or not Runes3D.is_live(list[i])   # 같은 룬은 하나만 켜진다
			if disabled and is_leader:
				var activate := _button("%d칸 켜기" % (i + 1), row, func():
					Runes3D.select_leader(tree, merc, i)
					_refresh())
				activate.name = "RuneActivate%d" % i
				activate.disabled = GameTime.get_phase() != GameTime.Phase.DAY
			elif i > 0 and not disabled and Runes3D.Config.on:
				var lead := _button("스킬에 붙이기: " + Runes3D.short_name(list[i]), row, func():
					Runes3D.to_front(tree, merc, i)
					_refresh())
				lead.name = "RuneLead%d" % i
				lead.tooltip_text = "스킬에는 첫 칸 룬 하나만 붙습니다. 이 룬을 첫 칸으로 옮깁니다."
			b = _button(("꺼짐, " if disabled else "") + Runes3D.name_of(list[i]) + "  빼기", row, func():
				Runes3D.unequip(tree, merc, i)
				_refresh())
			_rune_face(b, list[i])
			b.tooltip_text = Runes3D.desc_of(list[i])
		else:
			b = _button("빈 룬 자리", row, Callable())
			b.disabled = true
		b.name = "RuneSlot%d" % i
		b.custom_minimum_size = Vector2(150, 44) * k
	if not list.is_empty():
		var used := Runes3D.active(tree, merc)
		if WatchTower3D.garrisoned_ids(tree).has(merc.id):
			Kit.label(_skills, "탑에 있는 동안 돌 껍질, 반석, 안개, 유리, 신기루는 쉬고 있습니다", "Small", true)
		var line := Runes3D.skill_line(tree, merc)
		if line != "":
			Kit.label(_skills, line, "Accent", true).name = "RuneSkillLine"
		var fx := Kit.label(_skills, "지금 효과\n" + Runes3D.describe(used), "Small", true)
		fx.name = "RuneEffects"
	if list.size() >= slots:
		Kit.label(_skills, "자리가 모두 찼습니다. 룬을 눌러 빼면 다른 룬을 끼울 수 있습니다.", "Small", true)
		return
	var stock := Runes3D.stock(tree)
	if stock.is_empty():
		Kit.label(_skills, "보관 중인 룬이 없습니다. 던전에서 얻고, 잃은 룬은 망령에게서 되찾습니다.", "Small", true)
		return
	Kit.label(_skills, "보관 중인 룬", "Small")
	var grid := GridContainer.new()
	grid.name = "RuneStock"
	grid.columns = 2
	_skills.add_child(grid)
	for id in stock:
		var block := Runes3D.equip_block(tree, merc, id, is_leader)
		var b := _button("%s ×%d" % [Runes3D.name_of(id), stock[id]], grid, func():
			Runes3D.equip(tree, merc, id, is_leader)
			_refresh())
		b.name = "RuneEquip_" + id
		b.disabled = block != ""
		b.tooltip_text = Runes3D.describe([id]) if block == "" else block
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_rune_face(b, id)


## 나무 단추 위에서 읽히게 룬 색을 밝게 쓴다.
func _rune_face(b: Button, id: String) -> void:
	b.add_theme_color_override("font_color", Runes3D.color_of(id).lightened(0.62))
	b.icon = ItemIcons.texture_for(Runes3D.res_key(id))
	b.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	b.expand_icon = true
	b.add_theme_constant_override("icon_max_width", roundi(32 * k))
	b.custom_minimum_size.y = 44 * k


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
	_section("장비")
	for slot in gear:
		Kit.label(_skills, "%s: %s" % [slot, gear[slot]])
	if not gear.is_empty():
		Kit.label(_skills, "장비 효과는 현재 전투에 적용되지 않습니다.", "Small", true)
	_build_sword(merc)


## 한손검 맞바꾸기(MercSwords3D). 새 무기를 얻는 곳이 생기기 전까지는 용병끼리 바꾸고 되돌리는 것만 한다.
func _build_sword(merc: MercenaryData) -> void:
	var kind := MercSwords3D.other_kind(merc)
	if kind != "":
		Kit.label(_skills, "%s: 바꿔 들 수 없습니다. 지금은 한손검끼리만 맞바꿉니다." % kind, "Small", true)
		return
	var own := MercSwords3D.owner_of(merc) == merc.id
	var row := HBoxContainer.new()
	_skills.add_child(row)
	var held := Kit.label(row, "든 검: " + ("자기 검" if own else MercSwords3D.name_of(MercSwords3D.owner_of(merc))))
	held.name = "SwordHeld"
	held.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if not own:
		var back := _button("원래 검으로", row, func():
			MercSwords3D.restore(merc)
			_refresh())
		back.name = "SwordRestore"
		var stuck := MercSwords3D.restore_block(merc)
		back.disabled = stuck != ""
		if stuck != "":
			Kit.label(_skills, stuck, "Small", true)
		elif MercSwords3D.holder_of(merc.id) == null:
			Kit.label(_skills, "되돌리면 지금 든 검은 내려놓습니다. 주인이 죽은 검은 주인과 함께 묻힙니다.", "Small", true)
		Kit.label(_skills, "장부 그림은 원래 검으로 그려져 있습니다. 전장과 던전에서는 바꾼 검을 듭니다.", "Small", true)
	var busy := MercSwords3D.busy_block(merc)
	if busy != "":
		Kit.label(_skills, busy, "Small", true)
	var others := _mercs().filter(func(m): return m.id != merc.id)
	var wrong := others.filter(func(m): return MercSwords3D.other_kind(m) != "")
	others = others.filter(func(m): return MercSwords3D.other_kind(m) == "")
	Kit.label(_skills, "교환 대상 (능력치 변화 없음)" if not others.is_empty() else "교환할 수 있는 한손검 용병 없음", "Small")
	var grid := GridContainer.new()
	grid.name = "SwordSwap"
	grid.columns = 2
	_skills.add_child(grid)
	for other: MercenaryData in others:
		var block := MercSwords3D.swap_block(merc, other)
		var text := other.display_name if MercSwords3D.owner_of(other) == other.id else "%s, 든 것은 %s" % [other.display_name, MercSwords3D.name_of(MercSwords3D.owner_of(other))]
		var b := _button(text if block == "" or block == busy else "%s\n%s" % [text, block], grid, func():
			MercSwords3D.swap(merc, other)
			_refresh())
		b.name = "SwordSwap_" + other.id
		b.disabled = block != ""
		b.icon = Style.portrait(Kit.look_of(get_tree(), other.id))
		b.expand_icon = true
		b.add_theme_constant_override("icon_max_width", roundi(32 * k))
		b.custom_minimum_size.y = 44 * k
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if not wrong.is_empty():
		Kit.label(_skills, "맞바꿀 수 없음: " + ", ".join(wrong.map(func(m): return "%s(%s)" % [m.display_name, MercSwords3D.other_kind(m)])), "Small", true)


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()
