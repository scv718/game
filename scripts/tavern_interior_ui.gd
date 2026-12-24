extends Control
class_name TavernInteriorUI

## 마을의 주점과 PC 고용 메뉴가 공유하는 3D 주점. 시간·경제·후보는 본편 상태를 그대로 쓴다.
const GROUP := "tavern_interior_ui"
const Stage := preload("res://scripts/tavern_stage_3d.gd")
const Art := preload("res://scripts/tavern_style.gd")
const SKILL_TEXT := {
	"pierce": "일직선으로 %d명을 꿰뚫는다 (공격력 ×%.1f)",
	"multi": "가까운 적 %d명에게 동시에 쏜다 (공격력 ×%.1f)",
	"rain": "적이 가장 몰린 곳에 반경 %.0f 범위 공격 (공격력 ×%.1f)",
	"single": "한 명에게 큰 피해 (공격력 ×%.1f)",
	"chain": "번개가 적 %d명에게 튄다 (공격력 ×%.1f)",
	"nova": "반경 %.0f 피해와 둔화 (공격력 ×%.1f)",
	"meteor": "반경 %.0f 큰 범위 피해 (공격력 ×%.1f)",
}

var _stage := Stage.new()
var _page := Control.new()
var _panel := PanelContainer.new()
var _title: Label
var _role: Label
var _emblem := Art.Crest.new()
var _stats := RichTextLabel.new()
var _values: Array[Label] = []
var _hire: Button
var _note: Label
var _gold: Label
var _capacity: Label
var _today: Label
var _level: Label
var _header := HBoxContainer.new()
var _footer := HBoxContainer.new()
var _switcher := HBoxContainer.new()
var _step: Label
var _hints: Label
var _chars := {}
var _selected := ""
var _saved_scale := -1.0
var _board: Control
var _toast := 0.0
var _hover := ""
var _busy := false
var _entering := 0.0
var _panel_tween: Tween


static func find(tree: SceneTree) -> TavernInteriorUI:
	return tree.get_first_node_in_group(GROUP) as TavernInteriorUI


static func open_in(tree: SceneTree) -> TavernInteriorUI:
	var ui := find(tree)
	if ui == null:
		var board := tree.get_first_node_in_group("recruitment_ui")
		var host: Node = board.get_parent() if board != null else tree.current_scene
		var layer := CanvasLayer.new()
		layer.name = "TavernLayer"
		layer.layer = 41
		host.add_child(layer)
		ui = TavernInteriorUI.new()
		ui.name = "TavernInteriorUI"
		layer.add_child(ui)
	ui.open()
	return ui


func _ready() -> void:
	add_to_group(GROUP)
	add_to_group("blocks_world_input")
	theme = preload("res://scripts/command_theme.gd").create()
	texture_filter = TEXTURE_FILTER_LINEAR
	hide()
	mouse_filter = MOUSE_FILTER_STOP
	process_mode = PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var backdrop := ColorRect.new()
	backdrop.color = Color("130e0d")
	backdrop.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_stage.name = "TavernStage"
	add_child(_stage)
	_stage.picked.connect(func(id: String):
		SoundBank.play(self, "ui_click")
		select(id)
	)
	_stage.board_requested.connect(_open_board.unbind(1))
	_stage.hovered.connect(_preview)
	_page.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_page)
	_build_frame()
	_build_panel()
	resized.connect(_layout)
	_layout()
	_board = get_tree().get_first_node_in_group("recruitment_ui")
	if _board != null:
		_board.profile_requested.connect(select)
	var roster := get_node_or_null("/root/MercenaryRoster")
	if roster:
		roster.mercenaries_changed.connect(_roster_changed)
	var resources := get_node_or_null("/root/VillageResources")
	if resources:
		resources.changed.connect(_resource_changed)
	var inn := get_node_or_null("/root/InnCapacity")
	if inn:
		inn.level_changed.connect(func(_a, _b, _c): _update_cost())
	if _time():
		_time().phase_changed.connect(_phase_changed)
	set_process(false)


func _build_frame() -> void:
	# 화면 중앙을 가리지 않고 밝은 창과 불빛 위에 글자를 얹는다.
	var wash := ColorRect.new()
	var shade := ShaderMaterial.new()
	shade.shader = Shader.new()
	shade.shader.code = """
shader_type canvas_item;
void fragment() {
	vec2 q = UV - vec2(0.5);
	float edge = smoothstep(0.09, 0.5, dot(q,q));
	float top = 1.0 - smoothstep(0.0, 0.20, UV.y);
	float bottom = smoothstep(0.79, 1.0, UV.y);
	COLOR = vec4(0.047,0.032,0.031, min(0.96, 0.49*edge + top*0.82 + bottom*0.79));
}
"""
	wash.material = shade
	wash.mouse_filter = MOUSE_FILTER_IGNORE
	_page.add_child(wash)
	wash.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_page.add_child(_header)
	_header.add_theme_constant_override("separation", 12)
	Art.icon(_header, "mug", 29)
	Art.label(_header, "주점", 26, Art.PAPER, true)
	_level = Art.label(_header, "", 15, Art.GOLD, true)
	_divider(_header)
	_today = Art.label(_header, "", 15, Art.GOLD)
	_spacer(_header)
	Art.icon(_header, "people", 19)
	_capacity = Art.label(_header, "", 15, Art.PAPER, true)
	_divider(_header)
	Art.icon(_header, "coin", 20)
	_gold = Art.label(_header, "", 16, Art.GOLD, true)
	_divider(_header)
	Art.button(_header, "고용 게시판", "board", _open_board).name = "BoardButton"
	Art.button(_header, "나가기", "door", close).name = "ExitButton"
	_page.add_child(_footer)
	_footer.add_theme_constant_override("separation", 14)
	_note = Art.label(_footer, "", 16, Art.PAPER, true)
	_note.add_theme_constant_override("outline_size", 4)
	_note.add_theme_color_override("font_outline_color", Color("160e09"))
	_spacer(_footer)
	_hints = Art.label(_footer, "", 14, Art.SOFT)
	_page.add_child(_switcher)
	_switcher.add_theme_constant_override("separation", 10)
	Art.button(_switcher, "", "back", _cycle.bind(-1)).name = "Previous"
	_step = Art.label(_switcher, "", 16, Art.PAPER, true)
	_step.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_step.custom_minimum_size.x = 86
	Art.button(_switcher, "", "next", _cycle.bind(1)).name = "Next"


func _build_panel() -> void:
	_panel.name = "Dossier"
	_page.add_child(_panel)
	var fill := Art.box(Color("191619f7"), Art.RIM, 22, 4)
	fill.shadow_color = Color("090605aa")
	fill.shadow_size = 14
	fill.shadow_offset = Vector2(-2, 5)
	_panel.add_theme_stylebox_override("panel", fill)
	Art.trim(_panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	_panel.add_child(col)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 13)
	col.add_child(row)
	_emblem.custom_minimum_size = Vector2(48, 52)
	_emblem.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(_emblem)
	var names := VBoxContainer.new()
	names.add_theme_constant_override("separation", 0)
	row.add_child(names)
	_role = Art.label(names, "", 14, Art.GOLD, true)
	_title = Art.label(names, "", 29, Art.PAPER, true)
	_spacer(row)
	var back := Art.button(row, "", "close", select.bind(""))
	back.name = "CloseDetail"
	back.tooltip_text = "주점으로 돌아가기  (Esc)"
	var band := PanelContainer.new()
	band.add_theme_stylebox_override("panel", Art.box(Color("352a23"), Color("634f3b"), 10, 2))
	band.set_meta("keep_style", true)
	col.add_child(band)
	var numbers := HBoxContainer.new()
	band.add_child(numbers)
	for item in [["체력", "heart"], ["공격력", "blade"], ["공격 간격", "time"], ["사거리", "range"]]:
		if not _values.is_empty():
			_divider(numbers)
		var cell := VBoxContainer.new()
		cell.add_theme_constant_override("separation", 4)
		cell.size_flags_horizontal = SIZE_EXPAND_FILL
		numbers.add_child(cell)
		var label := Art.label(cell, item[0], 13, Art.SOFT)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var pair := HBoxContainer.new()
		pair.alignment = BoxContainer.ALIGNMENT_CENTER
		cell.add_child(pair)
		Art.icon(pair, item[1], 15)
		_values.append(Art.label(pair, "", 17, Art.PAPER, true))
	_stats.name = "SkillsAndCommand"
	_stats.bbcode_enabled = true
	_stats.size_flags_vertical = SIZE_EXPAND_FILL
	_stats.add_theme_font_override("normal_font", Art.typeface())
	_stats.add_theme_font_override("bold_font", Art.typeface(true))
	_stats.add_theme_font_size_override("normal_font_size", 15)
	_stats.add_theme_font_size_override("bold_font_size", 15)
	_stats.add_theme_color_override("default_color", Art.PAPER)
	_stats.add_theme_constant_override("line_separation", 5)
	col.add_child(_stats)
	_hire = Art.button(col, "고용", "", func(): hire(_selected), true)
	_hire.name = "HireButton"
	_hire.tooltip_text = "선택한 용병 고용  (Enter)"
	_panel.hide()


func _divider(parent: HBoxContainer) -> void:
	var line := ColorRect.new()
	line.custom_minimum_size = Vector2(1, 18)
	line.size_flags_vertical = SIZE_SHRINK_CENTER
	line.color = Color("ccac6e80")
	parent.add_child(line)


func _spacer(parent: HBoxContainer) -> void:
	var space := Control.new()
	space.size_flags_horizontal = SIZE_EXPAND_FILL
	space.mouse_filter = MOUSE_FILTER_IGNORE
	parent.add_child(space)


func _layout() -> void:
	if size.x <= 0 or size.y <= 0:
		return
	var factor := clampf(minf(size.x / 1280.0, size.y / 720.0), 0.62, 1.65)
	_page.scale = Vector2.ONE * factor
	_page.size = size / factor
	var rect := _page.size
	_header.position = Vector2(28, 16)
	_header.size = Vector2(rect.x - 56, 38)
	_footer.position = Vector2(30, rect.y - 48)
	_footer.size = Vector2(rect.x - 60, 30)
	_panel.size = Vector2(clampf(rect.x * 0.35, 403.0, 465.0), minf(680, rect.y - 92))
	_panel.position = Vector2(rect.x - _panel.size.x - 24, 70 + maxf(0, rect.y - 92 - _panel.size.y) * 0.5)
	_switcher.position = Vector2((rect.x - _panel.size.x - 36 - _switcher.size.x) * 0.5, rect.y - 58)
	if visible and not _selected.is_empty():
		_stage.focus(_selected, _panel_span(), true)


func _panel_span() -> float:
	return (_panel.size.x + 36) * _page.scale.x


func is_open() -> bool:
	return visible


func open() -> void:
	if visible:
		return
	if _board != null and _board.visible:
		_board.close()
	var clock := _time()
	if clock != null and clock.get_phase() != clock.Phase.NIGHT:
		_saved_scale = clock.get_time_scale()
		clock.set_time_scale(0.0)
	_selected = ""
	_toast = 0
	_hover = ""
	_entering = 0.0
	_page.modulate.a = 0.0
	_stage.modulate.a = 0.0
	_panel.hide()
	_switcher.hide()
	_footer.show()
	show()
	_layout()
	if _board != null:
		_board.prepare_models(true)
	_stage.enter()
	refresh()
	set_process(true)


func close() -> void:
	if not visible:
		return
	if _board != null and _board.visible:
		_board.close()
	hide()
	set_process(false)
	_chars.clear()
	_selected = ""
	_stage.leave()
	_restore_clock()


func _restore_clock() -> void:
	if _saved_scale >= 0.0:
		var clock := _time()
		if clock != null:
			clock.set_time_scale(_saved_scale)
	_saved_scale = -1.0


func _exit_tree() -> void:
	_restore_clock()


func _process(delta: float) -> void:
	if _entering < 1.0:
		_entering = minf(1.0, _entering + delta / 0.40)
		_stage.modulate.a = smoothstep(0, 0.72, _entering)
		_page.modulate.a = smoothstep(0.16, 1.0, _entering)
	if _toast > 0:
		_toast -= delta
		if _toast <= 0:
			_instructions()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		_back()
		get_viewport().set_input_as_handled()
	if not (event is InputEventKey and event.pressed) or event.alt_pressed or event.ctrl_pressed:
		return
	if event.keycode == KEY_F11:
		return
	get_viewport().set_input_as_handled()
	if event.echo:
		return
	if event.keycode == KEY_ESCAPE:
		_back()
	elif _board != null and _board.visible:
		if event.keycode == KEY_B:
			_board.close()
	elif event.keycode == KEY_B:
		_open_board()
	elif event.keycode in [KEY_LEFT, KEY_RIGHT, KEY_TAB]:
		_cycle(-1 if event.keycode == KEY_LEFT or event.shift_pressed else 1)
	elif event.keycode >= KEY_1 and event.keycode <= KEY_5:
		var slot: int = event.keycode - KEY_1
		if slot < _chars.size():
			select(_chars.keys()[slot])
	elif event.keycode in [KEY_ENTER, KEY_KP_ENTER] and not _selected.is_empty() and not _hire.disabled:
		hire(_selected)


func _back() -> void:
	if _board != null and _board.visible:
		_board.close()
	elif _selected != "":
		select("")
	else:
		close()


func _open_board() -> void:
	if _board == null:
		return
	if _selected != "":
		select("")
	_board.open(true)


func _cycle(direction: int) -> void:
	if _chars.is_empty():
		return
	var keys := _chars.keys()
	var i := keys.find(_selected)
	if i == -1:
		i = -1 if direction > 0 else 0
	select(keys[posmod(i + direction, keys.size())])


func bg_rect() -> Rect2:
	return Rect2(Vector2.ZERO, _stage.size)


func seat_plan(candidates: Array) -> Dictionary:
	# 먼저 전체 후보에 자리를 배정한다. 이미 고용한 사람을 빼도 나머지 손님은 이동하지 않는다.
	var rng := RandomNumberGenerator.new()
	var day: int = _time().get_day_number() if _time() != null else 1
	rng.seed = 7727 * day + 104729 * MercCandidates.game_seed
	var order := [0, 1, 3, 2, 4]
	if rng.randi() % 2:
		order[0] = 1
		order[1] = 0
	if rng.randi() % 2:
		order[3] = 4
		order[4] = 2
	var plan := {}
	for i in mini(order.size(), candidates.size()):
		plan[str(candidates[i].id)] = order[i]
	return plan


func refresh() -> void:
	if not visible:
		return
	var today := MercCandidates.today(get_tree())
	var plan := seat_plan(today)
	var roster := get_node_or_null("/root/MercenaryRoster")
	var available := today.filter(func(c): return roster == null or roster.get_mercenary(str(c.id)) == null)
	_stage.sync(available, plan)
	_chars.clear()
	for c in available:
		if _stage.targets.has(str(c.id)):
			_chars[str(c.id)] = _stage.targets[str(c.id)]
	if _selected != "" and not _chars.has(_selected):
		select("")
	elif _selected != "":
		_show_info(_selected)
	_update_cost()
	_instructions()


func _roster_changed() -> void:
	if visible and not _busy:
		refresh.call_deferred()


func _resource_changed(resource: String, _amount: int) -> void:
	if resource == "gold" and not _busy:
		_update_cost()


func _phase_changed(phase: int, _day: int) -> void:
	if not visible:
		return
	var clock := _time()
	if phase == clock.Phase.DAY:
		_saved_scale = clock.get_time_scale()
		clock.set_time_scale(0.0)
	refresh()


func _update_cost() -> void:
	if not visible:
		return
	var roster := get_node_or_null("/root/MercenaryRoster")
	var inn := get_node_or_null("/root/InnCapacity")
	var res := get_node_or_null("/root/VillageResources")
	var gold: int = res.get_amount("gold") if res != null else 0
	_gold.text = "%d 골드" % gold
	_capacity.text = "용병  %d / %d" % [roster.get_count() if roster else 0, inn.get_mercenary_capacity() if inn else 0]
	var clock := _time()
	_level.text = "Lv.%d" % SquadRoster3D._core_level(get_tree(), "tavern")
	_today.text = "%d일차   ·   %s" % [clock.get_day_number() if clock else 1, "전투 진행 중" if clock and clock.get_phase() == clock.Phase.NIGHT else "낮"]
	if not _chars.has(_selected):
		return
	var c: Dictionary = _chars[_selected].candidate
	var block := hire_block(c)
	_hire.disabled = block != ""
	_hire.text = "고용하기     %d 골드" % int(c.cost)
	if block == "골드 부족":
		_hire.text = "%d 골드  ·  %d 골드 부족" % [int(c.cost), int(c.cost) - gold]
	elif block != "":
		_hire.text = "%d 골드  ·  %s" % [int(c.cost), block]


func _preview(id: String) -> void:
	_hover = id
	if not id.is_empty() and _selected.is_empty():
		SoundBank.play(self, "ui_hover")
	_instructions()


func _instructions() -> void:
	if _toast <= 0.0:
		if _chars.has(_hover):
			var c: Dictionary = _chars[_hover].candidate
			_note.text = "%s    ·    %s %s    ·    %d 골드" % [c.name, MercCandidates.GRADE_NAMES[c.grade], MercenaryData.CLASS_NAMES_KO[c.merc_class], c.cost]
		elif _hover == Stage.BOARD:
			_note.text = "고용 게시판    ·    오늘의 용병을 한눈에 비교합니다."
		elif _hover == Stage.KEEP:
			_note.text = "주점 주인    ·    클릭하면 고용 게시판을 엽니다."
		elif _chars.is_empty():
			_note.text = "오늘은 더 고용할 용병이 없습니다."
		else:
			_note.text = "오늘의 용병  %d명    ·    인물을 클릭해 살펴보세요." % _chars.size()
	_hints.text = "←  →  용병 선택      B  게시판      Esc  나가기" if _chars.size() else "B  게시판      Esc  나가기"


func select(id: String) -> void:
	if not visible or (id != "" and not _chars.has(id)):
		return
	_hover = ""
	_selected = id
	_panel.visible = id != ""
	_switcher.visible = id != ""
	_footer.visible = id == ""
	_instructions()
	if _panel_tween != null:
		_panel_tween.kill()
	if id != "":
		_show_info(id)
		_panel.modulate.a = 0.0
		_panel_tween = create_tween()
		_panel_tween.tween_property(_panel, "modulate:a", 1.0, 0.2)
	_stage.focus(id, _panel_span())


func _show_info(id: String) -> void:
	if not _chars.has(id):
		select("")
		return
	var c: Dictionary = _chars[id].candidate
	var kind := int(c.merc_class)
	var tint := Color(MercCandidates.GRADE_COLORS[c.grade]).lightened(0.2)
	_title.text = str(c.name)
	_role.text = "%s   ·   %s" % [MercCandidates.GRADE_NAMES[c.grade], MercenaryData.CLASS_NAMES_KO[kind]]
	_role.add_theme_color_override("font_color", tint)
	_emblem.set_mark(Art.symbol(Art.CLASS_ICONS[kind]), tint)
	_step.text = "%d   /   %d" % [_chars.keys().find(id) + 1, _chars.size()]
	_switcher.reset_size()
	_switcher.position.x = (_page.size.x - _panel.size.x - 36 - _switcher.size.x) * 0.5
	_switcher.get_node("Previous").disabled = _chars.size() <= 1
	_switcher.get_node("Next").disabled = _chars.size() <= 1
	var data := _numbers(c)
	for i in _values.size():
		_values[i].text = data[i]
	_stats.text = info_text(c, true)
	_stats.scroll_to_line(0)
	_update_cost()


func _numbers(c: Dictionary) -> Array[String]:
	var kind := int(c.merc_class)
	var interval := MercenaryData.new("", "", kind).attack_interval
	var reach := "%.0f" % RangedSkills3D.range_for(kind) if MercenaryData.class_is_ranged(kind) else "근접"
	return [str(c.max_hp), str(c.attack_damage), "%.2f초" % interval, reach]


## 직업 설명(정보 창 첫 줄)
const CLASS_DESC := {
	MercenaryData.MercClass.SWORDSMAN: "근접 전투로 방어선 앞에서 적을 막아낸다.",
	MercenaryData.MercClass.ARCHER: "멀리서 활을 쏜다. 감시탑에서 사거리가 늘어난다.",
	MercenaryData.MercClass.MAGE: "원거리에서 마력탄과 마법으로 적을 공격한다.",
	MercenaryData.MercClass.WARRIOR: "높은 체력으로 버티며 강한 근접 공격을 가한다.",
	MercenaryData.MercClass.LANCER: "긴 창으로 적의 접근을 저지하는 근접 병사다.",
	MercenaryData.MercClass.ROGUE: "빠른 근접 공격으로 적을 연달아 찌른다.",
	MercenaryData.MercClass.HEALER: "가장 많이 다친 아군을 치료한다. 치료할 대상이 없을 때는 약한 마력탄을 쏜다.",
}


## 같은 설명을 주점 상세와 전체 정보 출력에서 사용한다. 주점은 이름·능력치·비용을 별도 표시한다.
func info_text(c: Dictionary, detail_only := false) -> String:
	var merc_class := int(c.get("merc_class", MercenaryData.MercClass.SWORDSMAN))
	var grade := str(c.grade)
	var ranged := MercenaryData.class_is_ranged(merc_class)
	var shooter := MercenaryData.class_is_shooter(merc_class)
	var dim := "#c9bcab"
	var lines: Array[String] = []
	if not detail_only:
		lines.append("%s  %s" % [MercCandidates.GRADE_NAMES.get(grade, grade), MercenaryData.CLASS_NAMES_KO.get(merc_class, "검사")])
		var data := _numbers(c)
		lines.append("체력  %s   공격력  %s   공격 간격  %s   사거리  %s" % data)
	lines.append(CLASS_DESC.get(merc_class, ""))
	if shooter:
		var reach := RangedSkills3D.TOWER_ARCHER_RANGE if merc_class == MercenaryData.MercClass.ARCHER else RangedSkills3D.TOWER_RANGE
		lines.append("[color=%s]감시탑 배치 가능  ·  사거리 %.0f[/color]" % [dim, reach])
	if c.has("traits"):
		lines.append("[b][color=#edc585]특성[/color][/b]   " + MercCandidates.TRAITS.bbcode(c.traits, MercCandidates.TRAITS.COLORS))
		for id in c.traits:
			lines.append("  [color=%s]%s[/color]" % [dim, MercCandidates.TRAITS.TRAITS[id][2]])
	lines.append("")
	lines.append("[b][color=#edc585]보유 스킬[/color][/b]")
	var skill: Dictionary = RangedSkills3D.skill_of(merc_class, grade)
	var look := str(c.get("look", ""))
	var element := ElementSkills3D.element_of_look(look)
	var skill_rows := ElementSkills3D.describe(element, grade, look, merc_class)
	if not skill_rows.is_empty():
		if not element.is_empty():
			lines[lines.size() - 1] += "   [color=#ceb18a]%s 속성[/color]" % ElementSkills3D.ELEMENT_NAMES[element]
		for row in skill_rows:
			var chunks := str(row).split(" (", true, 1)
			if detail_only and chunks.size() == 2:
				lines.append("  %s    [color=%s]%s[/color]" % [chunks[0], dim, chunks[1].trim_suffix(")")])
			else:
				lines.append("  %s" % row)
		lines.append("[color=%s]매일 아침 레벨 상승  ·  %s[/color]" % [dim, "지상·감시탑 자동 사용" if shooter else "지상 전투에서 자동 사용"])
	elif not skill.is_empty():
		lines.append("%s" % skill.name)
		lines.append("[color=%s]%s[/color]" % [dim, _skill_desc(skill)])
		lines.append("[color=%s]재사용 %.0f초 · 감시탑에서 자동으로 쓴다[/color]" % [dim, float(skill.cooldown)])
	elif merc_class == MercenaryData.MercClass.HEALER:
		lines.append("치료")
		lines.append("[color=%s]공격 대신 아군 체력을 공격력 x %.1f만큼 회복[/color]" % [dim, MercenaryData.HEAL_POWER])
	elif ranged:
		lines.append("[color=%s]없음 (레어 등급부터 스킬을 쓴다)[/color]" % dim)
	else:
		lines.append("[color=%s]없음 · 근접 전투[/color]" % dim)
	var bonus: Array = SquadRoster3D.GRADE_BONUS.get(grade, SquadRoster3D.GRADE_BONUS["common"])
	var ranks := maxi(0, SquadRoster3D._core_level(get_tree(), "tavern") - 1)
	var health := float(bonus[0]) + float(SquadRoster3D.LEADER_BONUS_STEP.hp_mult) * ranks
	var attack := int(bonus[1]) + int(SquadRoster3D.LEADER_BONUS_STEP.attack) * ranks
	lines.append("")
	lines.append("[b][color=#edc585]부대장 효과[/color][/b]")
	lines.append("병사 체력 +%d%%   ·   병사 공격력 +%d" % [roundi(health * 100.0), attack])
	if not detail_only:
		lines.append("고용 비용  골드 %d" % int(c.cost))
	return "\n".join(lines)


static func _skill_desc(skill: Dictionary) -> String:
	var fmt: String = SKILL_TEXT.get(str(skill.kind), "%s")
	var power := float(skill.get("power", 1.0))
	match str(skill.kind):
		"pierce", "multi", "chain":
			return fmt % [int(skill.get("count", 1)), power]
		"rain", "nova", "meteor":
			return fmt % [float(skill.get("radius", 0.0)), power]
		"single":
			return fmt % power
	return str(skill.get("name", ""))


## 고용할 수 없으면 이유, 할 수 있으면 "".
func hire_block(c: Dictionary) -> String:
	var roster := get_node_or_null("/root/MercenaryRoster")
	var inn := get_node_or_null("/root/InnCapacity")
	var res := get_node_or_null("/root/VillageResources")
	if roster != null and roster.get_mercenary(str(c.id)) != null:
		return "고용됨"
	if roster != null and inn != null and roster.get_count() >= inn.get_mercenary_capacity():
		return "여관 정원 부족"
	if res != null and res.get_amount("gold") < int(c.cost):
		return "골드 부족"
	return ""


func hire(id: String) -> bool:
	if not visible or _busy or not _chars.has(id) or _board == null:
		return false
	var c: Dictionary = _chars[id].candidate
	if not hire_block(c).is_empty() or not MercCandidates.today(get_tree()).has(c):
		refresh()
		return false
	_busy = true
	var ok: bool = _board.hire_candidate(id)
	_busy = false
	if ok:
		_toast = 2.8
		_note.text = "%s 합류   ·   %d 골드를 지불했습니다." % [str(c.name), int(c.cost)]
		select("")
	refresh()
	return ok


func _time() -> Node:
	return get_node_or_null("/root/GameTime")
