extends Control
class_name InnRosterUI

## TASK-011-4 여관 Worker Roster / 시설 배치 관리 UI.
## TASK-014-1 용병 보유/대기 상태 최소 표시를 추가한다.
## 여관 상호작용 시 열리는 최소 관리 UI.
## 고용된 Worker 목록을 직업과 배치 상태(Unassigned / Lumberyard / Quarry)로 표시하고,
## 직업에 맞는 생산시설에 배치/해제한다.
## Lumberjack은 Lumberyard에만, Miner는 Quarry에만 배치할 수 있다.
## 시설 slot 상태(0/N, 1/N, ...)와 가득 참 판정, 중복 배치 거부를 함께 처리한다.
## slot capacity는 실제 시설의 get_slot_capacity()에서 동적으로 읽는다.
## 내부 assign/unassign은 WorkerRoster.assign/unassign(테스트/여관 관리 로직)을 재사용한다.
## 용병은 생산시설 배치 대상이 아니며, 보유/대기 상태만 최소 표시한다.
## TASK-022-3 여관 업그레이드 UI: 레벨/용량/업그레이드 비용/불가 사유를 표시하고,
## 업그레이드 버튼으로 InnCapacity.upgrade()를 호출한다(비용은 표시용, 경제 지출 없음).

## 2026-12-23 방 안으로: 여관 안에 용병들이 서 있고, 누르면 앞으로 나온다. 오른쪽 판 = 탭(용병 명단 / 주민·시설 / 여관 확장).
## 기존 배치·업그레이드 로직과 노드는 그대로 두고 배치만 다시 짠다.
const Guest := preload("res://scripts/tavern_guest_3d.gd")
const Kit := preload("res://scripts/window_kit.gd")
const Style := preload("res://scripts/board_style.gd")
const WorkerBoard := preload("res://scripts/worker_shelf.gd")
const ROLE_KO := {"elite": "정예", "leader": "부대장", "bench": "대기 용병"}

@onready var _facility_list: VBoxContainer = %FacilityList
@onready var _worker_list: VBoxContainer = %WorkerList
@onready var _mercenary_list: VBoxContainer = %MercenaryList
@onready var _close_button: Button = %CloseButton
@onready var _inn_level_label: Label = %InnLevelLabel
@onready var _capacity_label: Label = %CapacityLabel
@onready var _upgrade_button: Button = %UpgradeButton
@onready var _upgrade_cost_label: Label = %UpgradeCostLabel
@onready var _upgrade_reason_label: Label = %UpgradeReasonLabel

const DEFENSE_ZONES := [
	MercenaryData.DefenseZone.NONE,
	MercenaryData.DefenseZone.NORTH,
	MercenaryData.DefenseZone.EAST,
	MercenaryData.DefenseZone.SOUTH,
	MercenaryData.DefenseZone.WEST,
]

var _facility_capacity := {}
var _assign_buttons := {}
var _unassign_buttons := {}

const WORKPLACE_GROUPS := {
	WorkerData.Job.LUMBERJACK: "lumberyards",
	WorkerData.Job.MINER: "quarries",
	WorkerData.Job.FARMER: "farms",
}

const WORKPLACE_LABELS := {
	WorkerData.Job.LUMBERJACK: "Lumberyard",
	WorkerData.Job.MINER: "Quarry",
	WorkerData.Job.FARMER: "Farm",
}


var k := 1.0
var selected_id := ""
var _tabs: TabContainer
var _sign: Array
var _hall: Control
var _studio := preload("res://scripts/facility_stage_3d.gd").new()
var _residents := {}
var _card: PanelContainer
var _card_box: VBoxContainer
var _compact_card := false
var _level_table: GridContainer
var _manage_workers: Button


func _ready() -> void:
	set_meta("own_theme", true)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_layout()
	add_to_group("inn_roster_ui")
	WorkerRoster.workers_changed.connect(_refresh)
	MercenaryRoster.mercenaries_changed.connect(_refresh_mercenaries)
	InnCapacity.level_changed.connect(_on_inn_level_changed)
	VillageResources.changed.connect(_on_resource_changed)
	_close_button.pressed.connect(_close)
	_upgrade_button.pressed.connect(_on_upgrade_pressed)
	_refresh_inn_upgrade()
	_refresh_facilities()
	_refresh_mercenaries()
	visible = false
	visibility_changed.connect(_show_guests)


func _scroll(child: Control, name_text: String, target: Node) -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.name = name_text
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	target.add_child(scroll)
	child.reparent(scroll, false)  # reparent는 owner를 지켜 %이름 조회가 유지된다
	child.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return scroll


func _move(node: Control, parent: Node) -> Control:
	node.reparent(parent, false)  # owner 유지(%InnLevelLabel 등)
	return node


func _build_layout() -> void:
	add_child(_studio)
	add_child(Kit.shade(0.54, 0.32))
	_hall = Control.new()
	_hall.name = "Hall"
	_hall.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hall.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_hall)
	_sign = Kit.signboard(self, "여관", "")
	_card = Kit.board(self, "Sign")
	_card_box = VBoxContainer.new()
	_card.add_child(_card_box)
	var panel: Panel = $Panel
	panel.set_meta("keep_style", true)
	move_child(panel, -1)
	$Panel/Title.hide()
	var margin := MarginContainer.new()
	margin.name = "Margin"
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.add_child(margin)
	_tabs = TabContainer.new()
	_tabs.name = "InnTabs"
	margin.add_child(_tabs)
	# 1) 용병 명단
	_scroll(_mercenary_list, "용병 명단", _tabs)
	# 2) 주민·시설(기존 배치 기능 보존)
	var people := VBoxContainer.new()
	people.name = "주민·시설"
	_tabs.add_child(people)
	Kit.label(people, "일터 자리", "Head")
	_manage_workers = Button.new()
	_manage_workers.name = "ManageResidents"
	_manage_workers.text = "마을에서 고용·재배치"
	_manage_workers.pressed.connect(_open_worker_board)
	people.add_child(_manage_workers)
	var fac_scroll: Control = _move($Panel/FacilityScroll, people)
	fac_scroll.size_flags_vertical = Control.SIZE_FILL
	Kit.label(people, "주민", "Head")
	var worker_scroll: Control = _move($Panel/WorkerScroll, people)
	worker_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	# 3) 여관 확장
	var grow := VBoxContainer.new()
	grow.name = "여관 확장"
	_tabs.add_child(grow)
	Kit.label(grow, "단계별 정원", "Head")
	Kit.label(grow, "벌목장·채석장 일꾼과 일반병의 정원은 민가에서 늘립니다.", "Small", true)
	_level_table = GridContainer.new()
	_level_table.columns = 4
	grow.add_child(_level_table)
	grow.add_child(HSeparator.new())
	var upgrade_box: Control = _move($Panel/UpgradeBox, grow)
	upgrade_box.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_inn_level_label.theme_type_variation = "Head"
	_upgrade_button.theme_type_variation = "Primary"
	_upgrade_reason_label.theme_type_variation = "Bad"
	# 판 오른쪽 위 닫기. 탭 줄과 겹치지 않게 마지막에 올린다.
	move_child.call_deferred(_card, -1)
	panel.move_child(_close_button, -1)
	_close_button.text = "×"
	_close_button.tooltip_text = "닫기 (Esc)"
	_close_button.focus_mode = Control.FOCUS_NONE
	_close_button.theme_type_variation = "Round"
	_tabs.tab_changed.connect(func(idx):
		_card.visible = idx == 0
		_size_panel())
	get_viewport().size_changed.connect(_fit_panel)
	_fit_panel()


func _fit_panel() -> void:
	var view := get_viewport_rect().size
	k = Kit.scale_for(view)
	theme = Kit.theme(Kit.ROOM, k)
	var width := minf(548 * k, view.x * 0.37)
	var panel: Panel = $Panel
	panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	panel.add_theme_stylebox_override("panel", theme.get_stylebox("panel", "Board"))
	panel.position = Vector2(view.x - width - 28 * k, 64 * k)
	panel.size.x = width
	_size_panel()
	for side in ["left", "right", "top", "bottom"]:
		panel.get_node("Margin").add_theme_constant_override("margin_" + side, roundi(18 * k))
	_close_button.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_close_button.size = Vector2.ONE * 36 * k
	_close_button.position = Vector2(width - 24 * k, -12 * k)
	_level_table.add_theme_constant_override("h_separation", roundi(26 * k))
	(_facility_list.get_parent() as Control).custom_minimum_size.y = 150 * k
	_upgrade_button.custom_minimum_size = Vector2(200, 0) * k
	_sign[0].position = Vector2(28, 26) * k
	_sign[0].size = Vector2.ZERO
	# 낮은 창에서는 통로에 선 손님의 발과 호버 이름 아래에 상세판을 둔다.
	_compact_card = view.y < 680.0
	if _compact_card:
		_card_box.add_theme_constant_override("separation", 2)
	else:
		_card_box.remove_theme_constant_override("separation")
	_card.custom_minimum_size.x = 268 * k
	Kit.hang(_card, k, 0.0)
	_place_card.call_deferred()
	if is_visible_in_tree():
		_studio.arrange(panel.position.x)
		_refresh_mercenaries()


## 명단은 방 수만큼만, 다른 쪽은 화면 높이만큼 편다.
func _size_panel() -> void:
	var full := get_viewport_rect().size.y - 92 * k
	var rooms := maxi(InnCapacity.get_mercenary_capacity(), MercenaryRoster.get_count())
	$Panel.size.y = minf(full, (100 + 84 * rooms) * k) if _tabs.current_tab == 0 else full


func _place_card() -> void:
	# 해상도가 작아질 때 이전 글꼴로 계산한 간판 크기를 남기지 않는다.
	(_sign[0] as Control).reset_size()
	_card.reset_size()
	_card.position = Vector2(40 * k, get_viewport_rect().size.y - (18 if _compact_card else 40) * k - _card.size.y)


func _refresh_summary() -> void:
	if _level_table == null:
		return
	var alive := _alive()
	var needs: int = alive.filter(func(m): return MercCare3D.is_wounded(m) or MercCare3D.is_fatigued(m)).size()
	_sign[1].text = "여관 레벨 %d" % InnCapacity.get_level()
	var residents := "일꾼 %d명" % WorkerRoster.get_count() if _management_hud() != null else "주민 %d / %d" % [WorkerRoster.get_count(), InnCapacity.get_worker_capacity()]
	_sign[2].text = "용병 %d / %d  ·  %s%s" % [MercenaryRoster.get_count(), InnCapacity.get_mercenary_capacity(), residents,
		"\n돌봐야 할 용병 %d명" % needs if needs > 0 else ""]
	_sign[0].size = Vector2.ZERO
	Kit.clear(_level_table)
	for text in ["단계", "용병", "주민", "비용"]:
		Kit.label(_level_table, text, "Small")
	for row in InnCapacity.INN_LEVELS:
		var current: bool = int(row.level) == InnCapacity.get_level()
		for text in ["레벨 %d%s" % [row.level, " (지금)" if current else ""], str(row.mercenary_capacity), str(row.worker_capacity), "목재 %d" % row.cost if int(row.cost) > 0 else "없음"]:
			Kit.label(_level_table, text, "Accent" if current else "")


func _alive() -> Array:
	return MercenaryRoster.get_mercenaries().filter(func(m): return m.alive)


# ── 방 안의 용병들 ───────────────────────────────────────────

## 고른 용병은 복도 앞에 크게, 나머지는 방문 앞과 통로 양옆에 선다.
func _seat_people() -> void:
	Kit.clear(_hall)
	Kit.clear(_card_box)
	var people := _alive()
	for id in _residents.keys():
		if not people.any(func(m): return m.id == id):
			_residents[id].queue_free()
			_residents.erase(id)
		else:
			_residents[id].hide()
	_card.visible = _tabs.current_tab == 0
	if people.is_empty():
		selected_id = ""
		Kit.label(_card_box, "아직 묵는 용병이 없습니다", "Head")
		Kit.label(_card_box, "주점에서 용병을 고용하면 이곳에 머뭅니다.", "Small", true)
		_place_card.call_deferred()
		return
	if not people.any(func(m): return m.id == selected_id):
		selected_id = people[0].id
	var view := get_viewport_rect().size
	var room := ($Panel as Panel).position.x
	var others := people.filter(func(m): return m.id != selected_id)
	var crowded := others.size() > 6
	var first := mini(others.size(), 6)
	var near_aisle := [0.139, 0.91, 0.272, 0.774, 0.396]
	for i in mini(others.size(), first + near_aisle.size()):
		var spot: Vector2
		var tall := 0.182 if crowded else 0.214
		if i < first:
			spot = Vector2(lerpf(0.098, 0.952, (i + 0.5) / first), 0.407 + 0.006 * (i % 2))
		else:
			spot = Vector2(near_aisle[i - first], 0.635)
			tall = 0.19
		_person(others[i], Vector2(spot.x * room, spot.y * view.y), tall * view.y, false)
	var hero: MercenaryData = MercenaryRoster.get_mercenary(selected_id)
	_person(hero, Vector2(0.583 * room, 0.892 * view.y), 0.367 * view.y, true)
	_fill_card(hero)


## 화면의 같은 발 위치에서 바닥과 만나는 곳에 본편 용병을 세운다.
## 마을에 아직 3D 모습이 없는 용병은 도감의 그림을 쓴다.
func _place_guest(id: String, look: String, feet: Vector2, tall: float, front: bool) -> bool:
	if _studio.camera == null or (look != "field_alchemist" and not Guest.asset_paths(look)[0].begins_with(MercModel3D.DIR)):
		return false
	var camera: Camera3D = _studio.camera
	var point := _studio.screen_to_world(feet)
	var floor_hit = Plane(Vector3.UP, 0.048).intersects_ray(camera.project_ray_origin(point), camera.project_ray_normal(point))
	if floor_hit == null:
		return false
	var position_3d: Vector3 = floor_hit
	var person: Guest = _residents.get(id)
	if person != null and person.look != look:
		person.queue_free()
		person = null
	if person == null:
		person = Guest.new()
		_studio.room.add_child(person)
		person.setup(look, -1, false)
		_residents[id] = person
	person.position = position_3d
	var unit := feet.y - _studio.project(position_3d + Vector3.UP * Guest.HEIGHT).y
	person.scale = Vector3.ONE * clampf(tall / maxf(1, unit), 0.53, 1.07)
	person.visible = true
	person.face_player(front)
	return true


func _show_guests() -> void:
	if is_visible_in_tree():
		_studio.present(&"inn", ($Panel as Panel).position.x)
		_seat_people()
	else:
		_residents.clear()
		_studio.dismiss()


func _person(m: MercenaryData, feet: Vector2, tall: float, front: bool) -> void:
	var look := Kit.look_of(get_tree(), m.id)
	var figure: Texture2D = null if _place_guest(m.id, look, feet, tall, front) else Kit.figure(look)
	var b := Button.new()
	b.name = "Guest_" + m.id
	b.focus_mode = Control.FOCUS_NONE
	for state in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	var width := tall * 0.63 if front else minf(tall * 0.72, ($Panel as Panel).position.x * 0.126)
	b.tooltip_text = m.display_name + ("  부상" if MercCare3D.is_wounded(m) else "")
	b.size = Vector2(width, tall + 30 * k)
	b.position = feet - Vector2(b.size.x / 2, tall)
	b.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR if figure != null and figure.get_width() > 120 else CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	b.draw.connect(_draw_person.bind(b, figure, m.display_name, MercCare3D.is_wounded(m), tall, front))
	b.pressed.connect(func():
		if front:
			_open_detail(m.id)
		else:
			_choose_guest(m.id))
	_hall.add_child(b)


func _draw_person(b: Button, figure: Texture2D, title: String, hurt: bool, tall: float, front: bool) -> void:
	var middle := b.size.x / 2
	b.draw_set_transform(Vector2(middle, tall - 6 * k), 0, Vector2(1, 0.2))
	b.draw_circle(Vector2.ZERO, tall * 0.3, Color(0, 0, 0, 0.42))
	b.draw_set_transform(Vector2.ZERO)
	if figure != null:
		var side := figure.get_size() * tall / figure.get_height()
		var lift := 6 * k if b.is_hovered() and not front else 0.0
		b.draw_texture_rect(figure, Rect2(Vector2(middle - side.x / 2, -lift), side), false, Color(1.12, 1.08, 1.0) if b.is_hovered() else Color.WHITE if front else Color(0.88, 0.82, 0.78))
	if front or not b.is_hovered():
		return
	var points := maxi(12, roundi(16 * k))
	var text := title + ("  부상" if hurt else "")
	while text.length() > 2 and Style.BODY.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x > b.size.x - 12 * k:
		text = text.left(text.length() - 2) + "…"
	var w := Style.BODY.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x
	var left := clampf(middle - w / 2 - 8 * k, -b.position.x, $Panel.position.x - b.position.x - w - 16 * k)
	var plate := Rect2(left, tall + 2 * k, w + 16 * k, 26 * k)
	b.draw_rect(plate, Color(0.1, 0.05, 0.03, 0.82))
	b.draw_string(Style.BODY, plate.position + Vector2(8, 19) * k, text, HORIZONTAL_ALIGNMENT_LEFT, -1, points, Style.BAD if hurt else Style.BONE)


func _fill_card(m: MercenaryData) -> void:
	Kit.label(_card_box, m.display_name, "Title")
	Kit.label(_card_box, "%s %s, 레벨 %d" % [MercCandidates.GRADE_NAMES.get(str(m.get_meta("grade", "common")), "일반"), m.get_class_name_ko(), m.level], "Small")
	if not _compact_card:
		var bar := _hp_bar(m)
		bar.custom_minimum_size.y = 12 * k
		_card_box.add_child(bar)
	Kit.label(_card_box, "체력 %d / %d" % [MercCare3D.hp(m), m.max_hp])
	Kit.label(_card_box, _condition(m), "Bad" if MercCare3D.is_wounded(m) or MercCare3D.is_fatigued(m) else "Good")
	var more := Button.new()
	more.name = "OpenBook"
	more.text = "장부에서 자세히 보기"
	more.focus_mode = Control.FOCUS_NONE
	more.pressed.connect(_open_detail.bind(m.id))
	_card_box.add_child(more)
	_place_card.call_deferred()


func _open_detail(merc_id: String) -> void:
	close()
	MercDetailWindow3D.open_in(get_tree(), merc_id)


func _hp_bar(m: MercenaryData) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 6 * k)
	bar.max_value = 1.0
	bar.step = 0.0
	bar.value = MercCare3D.hp_ratio(m) if m.alive else 0.0
	if bar.value < 0.5:
		bar.add_theme_stylebox_override("fill", Style.flat(Kit.ROOM.BAD, 0))
	return bar


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


## 직업별로 배치 가능한 시설 그룹을 모은다.
func _get_facilities_for_job(job: int) -> Array[Node]:
	var out: Array[Node] = []
	var group_name: String = WORKPLACE_GROUPS.get(job, "")
	if group_name.is_empty():
		return out
	for f in get_tree().get_nodes_in_group(group_name):
		if is_instance_valid(f):
			out.append(f)
	return out


## worker를 배치할 대상 시설을 고른다. 이미 배치된 worker는 배치하지 않는다.
func _pick_target(worker: WorkerData) -> Node:
	if worker == null or worker.is_assigned():
		return null
	if WorkerRoster.get_actor(worker) != null:
		return null
	if _management_hud() != null:
		for site in WorkerBoard.sites(get_tree()):
			if WorkerBoard.job_of(site) == worker.job and WorkerBoard.block_reason(worker, site).is_empty():
				return site
		return null
	for f in _get_facilities_for_job(worker.job):
		if _facility_capacity.get(f, 0) > _get_facility_filled(f):
			return f
	return null


func _get_facility_filled(facility: Node) -> int:
	return WorkerRoster.get_workers_for_workplace(facility).size()


func _management_hud() -> Node:
	var hud := get_tree().get_first_node_in_group("command_hud_3d")
	return hud if hud != null and hud.has_method("toggle_workers") else null


func _open_worker_board() -> void:
	var hud := _management_hud()
	if hud == null or GameTime.get_phase() != GameTime.Phase.DAY or UnitCommand3D.battle_on(get_tree()):
		return
	close()
	hud._set_view(false)
	if not hud.workers_open:
		hud.toggle_workers()


## 목록에는 내부 노드 이름 대신 일터 종류와 마을에서의 순서를 쓴다.
const JOB_KO := {
	WorkerData.Job.LUMBERJACK: "벌목꾼",
	WorkerData.Job.MINER: "광부",
	WorkerData.Job.FARMER: "농부",
}
const SITE_KO := {
	WorkerData.Job.LUMBERJACK: "벌목장",
	WorkerData.Job.MINER: "채석장",
	WorkerData.Job.FARMER: "농장",
}


func _site_name(facility: Node) -> String:
	for job in WORKPLACE_GROUPS:
		if facility.is_in_group(WORKPLACE_GROUPS[job]):
			var peers := _get_facilities_for_job(job)
			var title: String = SITE_KO[job]
			return "%s %d" % [title, peers.find(facility) + 1] if peers.size() > 1 else title
	return "일터"


func _refresh_facilities() -> void:
	_facility_capacity.clear()
	Kit.clear(_facility_list)
	var local := _management_hud() != null
	var facilities: Array = []
	if local:
		facilities = WorkerBoard.sites(get_tree())
	else:
		for group in WORKPLACE_GROUPS.values():
			facilities.append_array(get_tree().get_nodes_in_group(group))
	for f in facilities:
		if not is_instance_valid(f):
			continue
		var cap: int = f.get_slot_capacity() if f.has_method("get_slot_capacity") else 0
		_facility_capacity[f] = cap
		var title: String = WorkerBoard.title_of(f) if local else _site_name(f)
		Kit.label(_facility_list, "%s  %d / %d" % [title, _get_facility_filled(f), cap])
	_manage_workers.visible = local
	_manage_workers.disabled = local and (GameTime.get_phase() != GameTime.Phase.DAY or UnitCommand3D.battle_on(get_tree()))
	_manage_workers.tooltip_text = "전투가 끝난 낮에 배치할 수 있습니다." if _manage_workers.disabled else "마을에서 일꾼을 고용하고 일터를 옮깁니다."


func _refresh() -> void:
	_refresh_facilities()
	Kit.clear(_worker_list)
	_assign_buttons.clear()
	_unassign_buttons.clear()
	var local := _management_hud() != null
	if WorkerRoster.get_count() == 0:
		Kit.label(_worker_list, "고용한 일꾼이 없습니다.", "Small")
	for w in WorkerRoster.get_workers():
		var row := HBoxContainer.new()
		var info := Label.new()
		if local:
			var place: Node = w.get_workplace()
			var at: String = WorkerBoard.title_of(place) if place is Workplace3D else ("돌아오는 중" if WorkerRoster.get_actor(w) != null else "휴식")
			info.text = "%s  ·  %s" % [WorkerBoard.worker_name(w), at]
			info.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			info.clip_text = true
			info.tooltip_text = info.text
		else:
			info.text = "%s (%s) · %s" % [w.display_name, JOB_KO.get(w.job, "일꾼"), _status_text(w, true)]
			info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var target := _pick_target(w)
		var assign := Button.new()
		assign.text = "배치"
		assign.pressed.connect(_on_assign_pressed.bind(w))
		assign.disabled = target == null
		var unassign := Button.new()
		unassign.text = "해제"
		unassign.pressed.connect(_on_unassign_pressed.bind(w))
		unassign.disabled = not w.is_assigned()
		if local:
			assign.disabled = assign.disabled or _manage_workers.disabled
			assign.visible = not w.is_assigned()
			unassign.visible = w.is_assigned()
			unassign.text = "휴식"
			unassign.disabled = _manage_workers.disabled
			if target != null:
				assign.text = WorkerBoard.title_of(target) + " 배치"
			else:
				assign.text = "배치 대기"
				assign.tooltip_text = "배치할 수 있는 일터가 없습니다." if not _manage_workers.disabled else _manage_workers.tooltip_text
		_assign_buttons[w.id] = assign
		_unassign_buttons[w.id] = unassign
		row.add_child(info)
		row.add_child(assign)
		row.add_child(unassign)
		_worker_list.add_child(row)
	_refresh_inn_upgrade()
	_refresh_mercenaries()


## TASK-014-1: 용병 보유/대기 상태 최소 표시. 방 안의 모습과 명단을 함께 다시 그린다.
## 용병은 Worker와 달리 생산시설 배치 대상이 아니므로 표시만 제공한다.
func _refresh_mercenaries() -> void:
	_refresh_summary()
	_seat_people()
	Kit.clear(_mercenary_list)
	_size_panel()
	if MercenaryRoster.get_count() == 0:
		Kit.label(_mercenary_list, "보유 용병 없음")
	for m in MercenaryRoster.get_mercenaries():
		var card := PanelContainer.new()
		card.name = "Room_" + m.id
		_mercenary_list.add_child(card)
		var row := HBoxContainer.new()
		card.add_child(row)
		var select := Button.new()
		select.name = "Select_" + m.id
		select.flat = true
		select.focus_mode = Control.FOCUS_NONE
		select.alignment = HORIZONTAL_ALIGNMENT_LEFT
		select.icon = Style.portrait(Kit.look_of(get_tree(), m.id))
		select.expand_icon = true
		select.add_theme_constant_override("icon_max_width", roundi(58 * k))
		select.custom_minimum_size = Vector2(0, 60 * k)
		select.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		select.clip_text = true
		select.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		select.text = m.display_name + "\n" + m.get_class_name_ko() + "  ·  " + _condition(m)
		select.tooltip_text = "%s  ·  %s  ·  레벨 %d" % [m.display_name, MercCandidates.GRADE_NAMES.get(m.get_meta("grade", ""), "일반"), m.level]
		select.disabled = not m.alive
		row.add_child(select)
		if not m.alive:
			continue
		select.pressed.connect(_choose_guest.bind(m.id))
		if MercCare3D.is_wounded(m) or MercCare3D.is_fatigued(m):
			select.add_theme_color_override("font_color", Kit.ROOM.BAD)
		if MercCare3D.is_wounded(m):
			var side := VBoxContainer.new()
			side.custom_minimum_size.x = 86 * k
			side.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(side)
			side.add_child(_hp_bar(m))
			Kit.label(side, "%d / %d" % [MercCare3D.hp(m), m.max_hp], "Small")
		var detail_button := Button.new()
		detail_button.text = "상세"
		detail_button.name = "Detail_" + m.id
		detail_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		detail_button.pressed.connect(_open_detail.bind(m.id))
		row.add_child(detail_button)
	for i in InnCapacity.get_mercenary_capacity() - MercenaryRoster.get_count():
		var room := PanelContainer.new()
		room.custom_minimum_size.y = 76 * k
		room.modulate.a = 0.6
		_mercenary_list.add_child(room)
		Kit.label(room, "빈 방", "Small").horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mark_guest()


func _choose_guest(id: String) -> void:
	_tabs.current_tab = 0
	if id == selected_id:
		return
	selected_id = id
	_seat_people()
	_mark_guest()


func _mark_guest() -> void:
	for card in _mercenary_list.get_children():
		if card is PanelContainer:
			if card.name == "Room_" + selected_id:
				card.add_theme_stylebox_override("panel", Style.flat(Kit.ROOM.HOVER, 4 * k, Kit.ROOM.ACCENT, 1))
			else:
				card.remove_theme_stylebox_override("panel")


func _condition(m: MercenaryData) -> String:
	if not m.alive or MercCare3D.in_bed(m) or MercCare3D.in_bath(m):
		return _mercenary_status_text(m)
	var notes := _mercenary_detail_text(m)
	return notes if not notes.is_empty() else "대기"


## TASK-014-2: 여관에서 용병 defense assignment(N/E/S/W)를 변경하는 최소 UI.
## 현재 지정된 zone 버튼은 disabled로 표시하고, 다른 zone 버튼을 누르면
## MercenaryData.defense_zone을 갱신한다.
func _build_defense_zone_row(m: MercenaryData) -> Control:
	var row := HBoxContainer.new()
	var hint := Label.new()
	hint.text = "방어:"
	row.add_child(hint)
	for zone in DEFENSE_ZONES:
		var btn := Button.new()
		btn.text = "없음" if zone == MercenaryData.DefenseZone.NONE else DefensePosts3D.zone_gate_name(zone).left(1)
		btn.disabled = (m.defense_zone == zone)
		btn.pressed.connect(_on_defense_zone_pressed.bind(m, zone))
		row.add_child(btn)
	return row


func _on_defense_zone_pressed(m: MercenaryData, zone: int) -> void:
	if m == null or m.defense_zone == zone:
		return
	m.set_defense_zone(zone)
	MercenaryRoster.mercenaries_changed.emit()
	_refresh_mercenaries()


func _mercenary_status_text(m: MercenaryData) -> String:
	if not m.alive:
		return "사망"
	if MercCare3D.in_bed(m):
		return "치료 중"
	if MercCare3D.in_bath(m):
		return "목욕 중"
	return "대기"


## 역할(정예·부대장·대기)과 부상·피로를 한 줄로(방어 방향은 2026-12-02 결정으로 표시하지 않는다).
func _mercenary_detail_text(m: MercenaryData) -> String:
	if not m.alive:
		return "추모관에 기록이 있습니다"
	var parts: Array[String] = []
	var squads := get_tree().get_first_node_in_group("squad_roster_3d")
	if squads != null:
		parts.append(ROLE_KO.get(squads.role_of(m.id), "명단 밖"))
	if MercCare3D.is_wounded(m):
		parts.append("부상")
	if MercCare3D.is_fatigued(m):
		parts.append("피로")
	return ", ".join(parts)


func _status_text(w: WorkerData, localized := false) -> String:
	if not w.is_assigned():
		return "미배치"
	var f := w.get_workplace()
	if not is_instance_valid(f):
		return "미배치"
	if localized:
		return _site_name(f)
	var label: String = WORKPLACE_LABELS.get(w.job, "Workplace")
	return "%s %s" % [label, f.name]


func _on_assign_pressed(w: WorkerData) -> void:
	var target := _pick_target(w)
	if target == null:
		return
	if _management_hud() != null and target is Workplace3D:
		if not _manage_workers.disabled:
			WorkerBoard.move(w, target)
	else:
		WorkerRoster.assign(w, target)
	_refresh()


func _on_unassign_pressed(w: WorkerData) -> void:
	if _management_hud() != null:
		if not _manage_workers.disabled:
			WorkerBoard.move(w, null)
	else:
		WorkerRoster.unassign(w)
	_refresh()


## TASK-022-3: 여관 업그레이드 섹션 갱신.
## 레벨/주민·용병 용량/업그레이드 비용/불가 사유를 InnCapacity 데이터에서 읽어 표시한다.
func _refresh_inn_upgrade() -> void:
	var level: int = InnCapacity.get_level()
	var max_level: int = InnCapacity.get_max_level()
	var worker_cap: int = InnCapacity.get_worker_capacity()
	var merc_cap: int = InnCapacity.get_mercenary_capacity()
	var worker_cur: int = WorkerRoster.get_count()
	var merc_cur: int = MercenaryRoster.get_count()
	_inn_level_label.text = "여관 Lv.%d / %d" % [level, max_level]
	_capacity_label.text = "주민 %d/%d · 용병 %d/%d" \
		% [worker_cur, worker_cap, merc_cur, merc_cap]
	var local := _management_hud() != null
	_inn_level_label.visible = not local
	_capacity_label.visible = not local
	_upgrade_button.visible = not local or InnCapacity.can_upgrade()
	_upgrade_cost_label.visible = _upgrade_button.visible
	if InnCapacity.can_upgrade():
		var cost: int = InnCapacity.get_upgrade_cost()
		_upgrade_button.disabled = not InnCapacity.can_afford_upgrade()
		_upgrade_button.text = "업그레이드"
		_upgrade_cost_label.text = "비용: 목재 %d" % cost
		_upgrade_reason_label.text = "목재 부족" if _upgrade_button.disabled else ""
	else:
		_upgrade_button.disabled = true
		_upgrade_button.text = "업그레이드"
		_upgrade_cost_label.text = "비용: -"
		_upgrade_reason_label.text = "최대 레벨에 도달했습니다." if local else "최대 레벨 (업그레이드 불가)"
		_upgrade_reason_label.theme_type_variation = "Good" if local else "Bad"


func _on_inn_level_changed(_level: int, _worker_capacity: int, _mercenary_capacity: int) -> void:
	_refresh()


func _on_resource_changed(resource_id: String, _amount: int) -> void:
	if resource_id == "wood":
		_refresh_inn_upgrade()


func _on_upgrade_pressed() -> void:
	if InnCapacity.upgrade():
		SoundBank.play(self, "ui_confirm")


func open() -> void:
	_fit_panel()
	_refresh()
	visible = true


func close() -> void:
	visible = false


func _close() -> void:
	close()
