extends HBoxContainer

## 일꾼 선반(2026-12-22): 일터마다 사람이 서 있다. 끌어서 다른 일터나 지도 위 간판에 놓으면 옮겨 간다.
## 빈자리를 누르면 쉬는 일꾼을 보내고, 없으면 새로 고용한다. 배치 규칙은 WorkerRoster와 일터가 정한다.

const Style := preload("res://scripts/board_style.gd")
const SITES := preload("res://scripts/medieval_quarry_site_3d.gd")
const Icons := preload("res://scripts/item_icons.gd")
## 직업마다 [시트, 칸, 그림 위, 발]. 첫 줄 첫 칸이 정면이다.
const SHEETS := {
	WorkerData.Job.LUMBERJACK: ["ai_workers/lumberjack", 68, 14, 59],
	WorkerData.Job.MINER: ["ai_workers/miner", 72, 18, 63],
	WorkerData.Job.FARMER: ["ai_mercs/sheets/resident_farmer", 88, 21, 67],
}
const MAX_WIDTH := 436.0

var ui: Control
var k := 1.0
var _key := ""


func _init(hud: Control, unit: float) -> void:
	ui = hud
	k = unit
	name = "WorkerShelf"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", roundi(8 * k))


## 벌목장·채석장과 무너지지 않은 농장.
static func sites(tree: SceneTree) -> Array:
	var out: Array = tree.get_nodes_in_group("work_sites_3d").filter(func(s): return is_instance_valid(s) and s is Workplace3D)
	out.sort_custom(func(a, b): return str(a.get_meta("work_site", "")) < str(b.get_meta("work_site", "")))
	return out + tree.get_nodes_in_group("farms_3d").filter(func(f): return not SiegeTarget3D.is_destroyed(f))


static func title_of(site: Workplace3D) -> String:
	return "농장" if site is Farm3D else str(SITES.info_of(site).title)


static func job_of(site: Workplace3D) -> int:
	return WorkerData.Job.FARMER if site is Farm3D else int(SITES.info_of(site).job)


static func figure(job: int) -> AtlasTexture:
	var sheet: Array = SHEETS.get(job, SHEETS[WorkerData.Job.LUMBERJACK])
	var atlas := AtlasTexture.new()
	atlas.atlas = load("res://assets/production/%s.png" % sheet[0])
	atlas.region = Rect2((sheet[1] - 44) / 2.0, sheet[2], 44, sheet[3] - sheet[2])
	return atlas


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


## 빈자리 채우기: 쉬는 일꾼이 먼저, 없으면 고용. 돌려주는 글은 알림에 쓴다.
static func fill(site: Workplace3D) -> String:
	for worker in WorkerRoster.get_unassigned():
		if block_reason(worker, site) == "":
			var failed := move(worker, site)
			return failed if failed != "" else "%s · %s에서 일합니다" % [worker.display_name, title_of(site)]
	if site is Farm3D:
		return "대기 농부가 없습니다. 주점에서 고용하세요"
	var reason: String = SITES.hire_block_reason(site)
	if reason != "":
		return reason
	SITES.hire(site)
	return "%s에 %s 한 명을 고용했습니다" % [title_of(site), SITES.info_of(site).worker]


func refresh() -> void:
	var places := sites(get_tree())
	var idle := WorkerRoster.get_unassigned()
	var key := str([places.map(func(s): return [s.get_instance_id(), s.get_slot_capacity(), WorkerRoster.get_workers_for_workplace(s).map(func(w): return w.id)]), idle.map(func(w): return w.id)])
	if key == _key:
		return
	_key = key
	for child in get_children():
		remove_child(child)
		child.queue_free()
	var people := idle.size()
	var open := 0
	for site in places:
		people += WorkerRoster.get_workers_for_workplace(site).size()
		open += int(site.has_available_slot())
	var width := clampf((MAX_WIDTH - (places.size() + 1) * 10.0) / maxi(1, people + open + int(idle.is_empty())), 18.0, 50.0) * k
	for site in places:
		_team(site, WorkerRoster.get_workers_for_workplace(site), width)
	_team(null, idle, width)


func _team(site: Workplace3D, crew: Array, width: float) -> void:
	var team := VBoxContainer.new()
	team.add_theme_constant_override("separation", 0)
	add_child(team)
	var stand := PanelContainer.new()
	stand.custom_minimum_size = Vector2(56, 84) * k
	stand.add_theme_stylebox_override("panel", Style.flat(Color(0.1, 0.06, 0.04, 0.42), 2))
	team.add_child(stand)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 0)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stand.add_child(row)
	for worker in crew:
		_person(row, worker, width)
	var free: int = site.get_slot_capacity() - crew.size() if site != null else 0
	if free > 0:
		_empty(row, site, free, width)
	var plate := Button.new()
	plate.focus_mode = Control.FOCUS_NONE
	plate.text = "쉼터" if site == null else title_of(site)
	plate.custom_minimum_size = Vector2(56, 40) * k
	plate.add_theme_font_override("font", Style.head())
	plate.add_theme_font_size_override("font_size", ui.fs(14.5))
	for state in ["normal", "hover", "pressed"]:
		plate.add_theme_stylebox_override(state, Style.wood(6 * k, 3 * k))
	plate.add_theme_color_override("font_color", Style.BONE)
	plate.add_theme_color_override("font_hover_color", Style.TORCH)
	if site == null:
		plate.tooltip_text = "쉬는 일꾼. 일터에서 끌어다 놓으면 쉽니다"
	else:
		plate.text += "  %d/%d" % [crew.size(), site.get_slot_capacity()]
		plate.tooltip_text = "일터 보기와 확장"
		plate.pressed.connect(func(): ui.select_structure(site))
	team.add_child(plate)
	var can := func(_at, data): return data is Dictionary and data.get("worker") is WorkerData and block_reason(data.worker, site) == ""
	var drop := func(_at, data): ui.drop_worker(data.worker, site)
	for target in [stand, plate] + row.get_children():
		if target.has_meta("worker"):   # 사람 위에 놓아도 그 일터로 간다. 끌기 시작은 그대로 둔다
			target.set_drag_forwarding(target.get_meta("lift"), can, drop)
		else:
			target.set_drag_forwarding(Callable(), can, drop)


func _person(row: Control, worker: WorkerData, width: float) -> void:
	var b := Button.new()
	b.name = "Worker_" + worker.id
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(width, 78 * k)
	b.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	b.mouse_default_cursor_shape = Control.CURSOR_DRAG
	b.tooltip_text = "%s, %s\n끌어서 다른 일터로 옮깁니다" % [worker.display_name, worker.get_job_name()]
	b.set_meta("worker", worker)
	var image := figure(worker.job)
	b.draw.connect(func():
		var tall := 58.0 * k
		var wide := tall * image.region.size.x / image.region.size.y
		var lift := 3.0 * k if b.is_hovered() else 0.0
		b.draw_texture_rect(image, Rect2((b.size.x - wide) / 2, 4 * k - lift, wide, tall), false)
		if width > 40 * k:
			var font := b.get_theme_default_font()
			var text: String = worker.display_name
			var fit := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, ui.fs(12)).x
			var at := Vector2((b.size.x - minf(fit, b.size.x)) / 2, 75 * k)
			b.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, b.size.x, ui.fs(12), 4, Color("1a100a"))
			b.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, b.size.x, ui.fs(12), Style.BONE))
	b.set_meta("lift", func(_at):
		if GameTime.get_phase() != GameTime.Phase.DAY:
			return null
		var ghost := TextureRect.new()
		ghost.texture = image
		ghost.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		ghost.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ghost.size = Vector2(56, 60) * k
		ghost.position = -ghost.size / 2
		var holder := Control.new()
		holder.add_child(ghost)
		b.set_drag_preview(holder)
		return {"worker": worker})
	b.pressed.connect(func():
		if worker.get_workplace() is Workplace3D:
			ui.select_structure(worker.get_workplace()))
	row.add_child(b)


func _empty(row: Control, site: Workplace3D, free: int, width: float) -> void:
	var b := Button.new()
	b.name = "EmptySlot"
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(maxf(width, 34 * k), 78 * k)
	b.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var waiting: bool = WorkerRoster.get_unassigned().any(func(w): return block_reason(w, site) == "")
	var price := "주점" if site is Farm3D else "골드 %d" % int(SITES.HIRE_COST.gold)
	b.tooltip_text = "빈자리 %d. %s" % [free, "눌러서 쉬는 일꾼을 보냅니다" if waiting else ("농부는 주점에서 고용합니다" if site is Farm3D else "눌러서 고용합니다 (%s)" % price)]
	var image := figure(job_of(site))
	b.draw.connect(func():
		var tall := 58.0 * k
		var wide := tall * image.region.size.x / image.region.size.y
		b.draw_texture_rect(image, Rect2((b.size.x - wide) / 2, 4 * k, wide, tall), false, Color(0, 0, 0, 0.62 if b.is_hovered() else 0.4))
		var font := b.get_theme_default_font()
		var text := ("보내기" if waiting else price) if free == 1 else "%d자리" % free
		var fit := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, ui.fs(12)).x
		var at := Vector2((b.size.x - fit) / 2, 75 * k)
		b.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, ui.fs(12), 4, Color("1a100a"))
		b.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, ui.fs(12), Style.TORCH))
	b.pressed.connect(func(): ui.fill_site(site))
	row.add_child(b)
