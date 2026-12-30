extends PanelContainer

## 상단 일꾼 수에서 여는 배치표. 일꾼을 다른 일터 행이나 휴식 칸으로 끌어 옮긴다.
const Style := preload("res://scripts/board_style.gd")
const SITES := preload("res://scripts/medieval_quarry_site_3d.gd")
const Icons := preload("res://scripts/item_icons.gd")
const PAPER := Color("30221a")
const RULE := Color("796048")

var ui: Control
var k := 1.0
var _key := ""
var _list: VBoxContainer
var _scroll: ScrollContainer


func _init(hud: Control, unit: float) -> void:
	ui = hud
	k = unit
	name = "WorkerShelf"
	hide()
	z_index = 6
	var frame := Style.flat(PAPER, 12 * k, RULE, 2)
	frame.shadow_size = roundi(7 * k)
	frame.shadow_color = Color(0, 0, 0, 0.3)
	add_theme_stylebox_override("panel", frame)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", roundi(9 * k))
	add_child(box)
	var head := HBoxContainer.new()
	box.add_child(head)
	var title := _label(head, "일꾼 배치", 18, Style.TORCH)
	title.add_theme_font_override("font", Style.head())
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_action(head, "닫기", ui.toggle_workers)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(_scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", roundi(4 * k))
	_scroll.add_child(_list)
	_label(box, "일꾼 이름을 다른 일터나 휴식 칸으로 끌어 놓으세요.", 14, Color("cdb997"))


func _label(parent: Control, text: String, points: float, color := Style.BONE) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.text = text
	label.add_theme_font_size_override("font_size", ui.fs(points))
	label.add_theme_color_override("font_color", color)
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	parent.add_child(label)
	return label


func _action(parent: Control, text: String, callback: Callable, main := false) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.custom_minimum_size.y = 32 * k
	b.add_theme_font_size_override("font_size", ui.fs(15))
	b.add_theme_color_override("font_color", Style.TORCH if main else Style.BONE)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_disabled_color", Color("bca88f"))
	var box := Style.flat(Color("684427") if main else Color.TRANSPARENT, 5 * k)
	b.add_theme_stylebox_override("normal", box)
	b.add_theme_stylebox_override("disabled", StyleBoxEmpty.new())
	for state in ["hover", "pressed"]:
		b.add_theme_stylebox_override(state, Style.flat(Color("825635"), 5 * k))
	if callback.is_valid():
		b.pressed.connect(callback)
	parent.add_child(b)
	return b


## 벌목장·채석장과 무너지지 않은 농장.
## 이전 고용 목록에 저장된 기본 이름만 번역한다. 사용자가 붙인 이름은 그대로 표시한다.
static func worker_name(worker: WorkerData) -> String:
	if GameSettings.locale == "ko":
		match worker.display_name:
			"Farmer A": return "농부 1"
			"Farmer B": return "농부 2"
			"Lumberjack A": return "벌목꾼 1"
			"Lumberjack B": return "벌목꾼 2"
			"Miner A": return "광부 1"
			"Miner B": return "광부 2"
	return worker.display_name


static func sites(tree: SceneTree) -> Array:
	var out: Array = tree.get_nodes_in_group("work_sites_3d").filter(func(s): return is_instance_valid(s) and s is Workplace3D)
	out.sort_custom(func(a, b): return str(a.get_meta("work_site", "")) < str(b.get_meta("work_site", "")))
	return out + tree.get_nodes_in_group("farms_3d").filter(func(f): return not SiegeTarget3D.is_destroyed(f))


static func title_of(site: Workplace3D) -> String:
	return "농장" if site is Farm3D else str(SITES.info_of(site).title)


static func job_of(site: Workplace3D) -> int:
	return WorkerData.Job.FARMER if site is Farm3D else int(SITES.info_of(site).job)


## 옮길 수 없으면 이유, 있으면 "".
static func block_reason(worker: WorkerData, site: Workplace3D) -> String:
	if GameTime.get_phase() != GameTime.Phase.DAY:
		return "일꾼은 낮에만 옮길 수 있습니다"
	if site == null:
		return "" if worker.is_assigned() else "이미 쉬고 있습니다"
	if worker.get_workplace() == site:
		return "이미 이곳에서 일합니다"
	if (site is Farm3D) != (worker.job == WorkerData.Job.FARMER):
		return "농장 일은 농부만 할 수 있습니다" if site is Farm3D else "농부는 농장에서만 일합니다"
	if WorkerRoster.get_workers_for_workplace(site).size() >= site.get_slot_capacity():
		if site.get_meta("work_site", "") == "wild_herb":
			return "약초 채집은 한 명만 맡습니다"
		return "%s에 빈자리가 없습니다. 확장하면 늘어납니다" % title_of(site)
	if site is Farm3D and WorkerRoster.get_actor(worker) != null:
		return "일터에서 돌아오는 중입니다"
	return ""


static func move(worker: WorkerData, site: Workplace3D) -> String:
	var reason := block_reason(worker, site)
	if reason != "":
		return reason
	var ok := false
	if site == null:
		ok = WorkerRoster.unassign(worker)
	elif site is Farm3D:
		if worker.is_assigned():
			WorkerRoster.unassign(worker)
			return "농부가 광장으로 돌아온 뒤 다시 보내 주세요"
		ok = WorkerRoster.assign(worker, site)
	else:
		ok = WorkerRoster.move_to_site(worker, site)
	return "" if ok else "지금은 옮길 수 없습니다"


static func available(site: Workplace3D) -> WorkerData:
	for worker in WorkerRoster.get_unassigned():
		if block_reason(worker, site).is_empty():
			return worker
	return null


static func _next_farmer() -> String:
	for c in TavernRecruitmentUI.CANDIDATES:
		if c.job == WorkerData.Job.FARMER and not WorkerRoster.get_worker(c.id):
			return c.id
	return ""


static func fill_block(site: Workplace3D) -> String:
	if not is_instance_valid(site) or not site.is_inside_tree():
		return "일터가 없습니다"
	if GameTime.get_phase() != GameTime.Phase.DAY:
		return "낮에만 배치할 수 있습니다"
	if not site.has_available_slot():
		return "빈자리가 없습니다"
	if site is Farm3D and SiegeTarget3D.is_destroyed(site):
		return "농장을 먼저 수리하세요"
	if available(site) != null:
		return ""
	if not site is Farm3D:
		return SITES.hire_block_reason(site)
	if _next_farmer().is_empty():
		return "농부를 모두 고용했습니다"
	if WorkerRoster.get_count() >= WorkerRoster.get_worker_capacity():
		return "여관의 일꾼 정원이 찼습니다"
	return ""


## 고용과 배치 중 어느 쪽이든 막히면 사유를 반환한다.
static func fill(site: Workplace3D) -> String:
	var why := fill_block(site)
	if not why.is_empty():
		return why
	var idle := available(site)
	if idle != null:
		return move(idle, site)
	if not site is Farm3D:
		return "" if SITES.hire(site) else "일꾼을 고용할 수 없습니다"
	var farmer := TavernRecruitmentUI.hire_worker_candidate(_next_farmer())
	if farmer == null:
		return "농부를 고용할 수 없습니다"
	if not WorkerRoster.assign(farmer, site):
		WorkerRoster.remove_worker(farmer)
		return "농부를 배치할 수 없습니다"
	SoundBank.play(site, "hire_worker")
	return ""


func refresh() -> void:
	if not visible:
		return
	var places := sites(get_tree())
	var idle := WorkerRoster.get_unassigned()
	var rows := []
	var key := str(idle.map(func(w): return w.id))
	for site in places:
		var crew := WorkerRoster.get_workers_for_workplace(site)
		var why := fill_block(site)
		var waiting := available(site) != null
		rows.append([site, crew, why, waiting])
		key += str([site.get_instance_id(), site.get_slot_capacity(), crew.map(func(w): return w.id), why, waiting])
	if key == _key:
		return
	_key = key
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	for row in rows:
		_team(row[0], row[1], row[2], row[3])
	if WorkerRoster.get_count() > 0:
		_team(null, idle, "", false)
	if places.is_empty() and idle.is_empty():
		_label(_list, "건설에서 일터를 먼저 지으세요.", 15)


func fit(at: Vector2, bottom: float) -> void:
	_scroll.custom_minimum_size = Vector2(410 * k, minf(_list.get_combined_minimum_size().y, maxf(80, bottom - at.y - 112 * k)))
	reset_size()
	position = Vector2(at.x - size.x, at.y)


func _open_site(site: Workplace3D) -> void:
	if not is_instance_valid(site):
		return
	if site.get_meta("work_site", "") == "wild_herb":
		var camera := get_tree().get_first_node_in_group("camera_controller_3d") as Node3D
		if camera and not camera.is_focus_active():
			camera.pan_camera(site.global_position - camera.global_position)
	ui.select_structure(site)


func _team(site: Workplace3D, crew: Array, reason: String, waiting: bool) -> void:
	var team := PanelContainer.new()
	team.name = "Rest" if site == null else "Site_%d" % site.get_instance_id()
	team.add_theme_stylebox_override("panel", Style.flat(Color("443123") if site != null else Color("24201a"), 7 * k))
	_list.add_child(team)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	team.add_child(row)
	if site:
		var title := _action(row, "%s  %d/%d" % [title_of(site), crew.size(), site.get_slot_capacity()], _open_site.bind(site))
		title.name = "Workplace"
		title.custom_minimum_size.x = 106 * k
		title.tooltip_text = "약초 위치 보기 · 광부나 벌목꾼을 끌어 배치" if site.get_meta("work_site", "") == "wild_herb" else "일터에서 작업과 배치 확인"
	else:
		_label(row, "휴식  %d명" % crew.size(), 15).custom_minimum_size.x = 106 * k
	var names := HFlowContainer.new()
	names.mouse_filter = Control.MOUSE_FILTER_IGNORE
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(names)
	for worker in crew:
		_person(names, worker)
	if crew.is_empty():
		if site and site.get_meta("work_site", "") == "wild_herb":
			_action(names, "위치 보기", _open_site.bind(site)).name = "ShowHerbs"
		else:
			_label(names, "여기로 끌어 휴식" if not site else "배치 전", 14, Color("cfbba2"))
	if site and crew.size() < site.get_slot_capacity():
		var text := "보내기" if waiting else ("농부 고용" if site is Farm3D else "고용  %d" % int(SITES.HIRE_COST.gold))
		var hire := _action(row, text, ui.fill_site.bind(site), true)
		hire.name = "EmptySlot"
		hire.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		if not site is Farm3D and not waiting:
			hire.icon = Icons.texture_for("gold")
			hire.add_theme_constant_override("icon_max_width", roundi(17 * k))
		hire.tooltip_text = reason if reason != "" else ("쉬는 일꾼을 배치합니다" if waiting else "고용 후 이곳에 배치합니다")
		if reason != "":
			hire.add_theme_color_override("font_color", Style.BAD)
	var can := func(_at, data): return data is Dictionary and data.get("worker") is WorkerData and block_reason(data.worker, site).is_empty()
	var drop := func(_at, data): ui.drop_worker(data.worker, site)
	for target in [team] + row.get_children() + names.get_children():
		target.set_drag_forwarding(target.get_meta("lift") if target.has_meta("lift") else Callable(), can, drop)


func _person(parent: Control, worker: WorkerData) -> void:
	var from := worker.get_workplace()
	var b := _action(parent, worker_name(worker), ui.select_structure.bind(from) if from is Workplace3D else Callable())
	b.name = "Worker_" + worker.id
	b.mouse_default_cursor_shape = Control.CURSOR_DRAG
	b.tooltip_text = "%s · 끌어서 자리 옮기기" % worker_name(worker)
	b.add_theme_stylebox_override("normal", Style.flat(Color("30221a"), 5 * k))
	b.set_meta("lift", func(_at):
		if GameTime.get_phase() != GameTime.Phase.DAY:
			return null
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", Style.flat(PAPER, 7 * k, Style.TORCH, 1))
		_label(card, worker_name(worker), 16)
		b.set_drag_preview(card)
		return {"worker": worker})
