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

## 2026-12-03 UI v0.2(docs/design/screens/08_inn): 1120×640 관리창, 헤더·요약 3칸·탭(용병 명단 / 주민·시설 / 여관 확장).
## 기존 배치·업그레이드 로직과 노드는 그대로 두고 배치만 다시 짠다.
const DESIGN := preload("res://scripts/command_theme.gd")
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


## 2026-11-05 UI 정리: 방어 위치 한국어, 용병 목록은 스크롤(창 밖으로 넘치지 않게).
const ZONE_KO := {MercenaryData.DefenseZone.NONE: "없음", MercenaryData.DefenseZone.NORTH: "북",
	MercenaryData.DefenseZone.EAST: "동", MercenaryData.DefenseZone.SOUTH: "남", MercenaryData.DefenseZone.WEST: "서"}


var _tabs: TabContainer
var _header_sub: Label
var _summary := {}
var _level_table: GridContainer


func _wrap_mercenary_list_in_scroll() -> void:
	if _mercenary_list.get_parent() is ScrollContainer:
		return
	var scroll := ScrollContainer.new()
	scroll.name = "MercenaryScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.offset_left = _mercenary_list.offset_left
	scroll.offset_top = _mercenary_list.offset_top
	scroll.offset_right = _mercenary_list.offset_right
	scroll.offset_bottom = _mercenary_list.offset_bottom
	var panel := _mercenary_list.get_parent()
	panel.add_child(scroll)
	_mercenary_list.reparent(scroll, false)
	_mercenary_list.position = Vector2.ZERO
	_mercenary_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _ready() -> void:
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


func _scroll(child: Control, name_text: String) -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.name = name_text
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if child.get_parent() != null:
		child.get_parent().remove_child(child)
	scroll.add_child(child)
	child.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return scroll


func _move(node: Control, parent: Node) -> Control:
	node.get_parent().remove_child(node)
	parent.add_child(node)
	return node


func _build_layout() -> void:
	theme = DESIGN.create()
	var panel: Panel = $Panel
	panel.set_meta("keep_style", true)
	panel.add_theme_stylebox_override("panel", DESIGN.panel_box(0))
	var backdrop := ColorRect.new()
	backdrop.name = "Backdrop"
	backdrop.color = Color(0, 0, 0, 0.45)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)
	move_child(backdrop, 0)
	$Panel/Title.hide()
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	panel.add_child(margin)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	margin.add_child(root)
	var head := HBoxContainer.new()
	root.add_child(head)
	var title := DESIGN.heading(Label.new(), 18)
	title.text = "여관"
	head.add_child(title)
	_header_sub = DESIGN.muted(Label.new(), 12)
	_header_sub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_header_sub.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(_header_sub)
	_move(_close_button, head)
	_close_button.text = "닫기  Esc"
	_close_button.custom_minimum_size = Vector2(96, 30)
	root.add_child(HSeparator.new())
	var cards := HBoxContainer.new()
	cards.add_theme_constant_override("separation", 8)
	root.add_child(cards)
	for entry in [["merc", "보유 용병 / 여관 정원"], ["worker", "주민 / 여관 주민 정원"], ["care", "관리 필요 (부상·피로)"]]:
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", DESIGN.box(DESIGN.CARD, Color(DESIGN.EDGE, 0.6), 10))
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.set_meta("keep_style", true)
		cards.add_child(card)
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 0)
		card.add_child(col)
		var name_label := DESIGN.muted(Label.new(), 12)
		name_label.text = entry[1]
		col.add_child(name_label)
		var value := DESIGN.heading(Label.new(), 18)
		col.add_child(value)
		_summary[entry[0]] = value
	_tabs = TabContainer.new()
	_tabs.name = "InnTabs"
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(_tabs)
	# 1) 용병 명단
	var roster_scroll := _scroll(_mercenary_list, "MercenaryScroll")
	roster_scroll.name = "용병 명단"
	_mercenary_list.add_theme_constant_override("separation", 6)
	_tabs.add_child(roster_scroll)
	# 2) 주민·시설(기존 배치 기능 보존)
	var people := VBoxContainer.new()
	people.name = "주민·시설"
	people.add_theme_constant_override("separation", 8)
	_tabs.add_child(people)
	var fac_title := DESIGN.muted(Label.new(), 12)
	fac_title.text = "생산 시설 자리 (시설 일꾼은 민가에 삽니다 · 작전판에서도 배치)"
	people.add_child(fac_title)
	var fac_scroll: Control = _move($Panel/FacilityScroll, people)
	fac_scroll.custom_minimum_size = Vector2(0, 90)
	fac_scroll.size_flags_vertical = Control.SIZE_FILL
	people.add_child(HSeparator.new())
	var worker_title := DESIGN.muted(Label.new(), 12)
	worker_title.text = "주민 · 기존 배치 / 해제"
	people.add_child(worker_title)
	var worker_scroll: Control = _move($Panel/WorkerScroll, people)
	worker_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_worker_list.add_theme_constant_override("separation", 4)
	# 3) 여관 확장
	var grow := VBoxContainer.new()
	grow.name = "여관 확장"
	grow.add_theme_constant_override("separation", 10)
	_tabs.add_child(grow)
	var table_title := DESIGN.muted(Label.new(), 12)
	table_title.text = "단계별 정원 (여관 확장은 시설 일꾼·일반병 상한을 늘리지 않습니다)"
	grow.add_child(table_title)
	_level_table = GridContainer.new()
	_level_table.columns = 4
	_level_table.add_theme_constant_override("h_separation", 24)
	_level_table.add_theme_constant_override("v_separation", 6)
	grow.add_child(_level_table)
	grow.add_child(HSeparator.new())
	var upgrade_box: Control = _move($Panel/UpgradeBox, grow)
	upgrade_box.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_upgrade_button.custom_minimum_size = Vector2(200, 32)
	_upgrade_reason_label.add_theme_color_override("font_color", DESIGN.BAD)
	get_viewport().size_changed.connect(_fit_panel)
	_fit_panel()


func _fit_panel() -> void:
	var view := get_viewport_rect().size
	var w := minf(1120.0, view.x - 80.0)
	var h := minf(640.0, view.y - 52.0 - 57.0 - 32.0)
	var panel: Panel = $Panel
	panel.offset_left = -w / 2.0
	panel.offset_right = w / 2.0
	panel.offset_top = -h / 2.0
	panel.offset_bottom = h / 2.0


func _refresh_summary() -> void:
	if _header_sub == null:
		return
	var alive: Array = MercenaryRoster.get_mercenaries().filter(func(m): return m.alive)
	var needs: int = alive.filter(func(m): return MercCare3D.is_wounded(m) or MercCare3D.is_fatigued(m)).size()
	_header_sub.text = "Lv.%d / %d  ·  용병 정원 %d  ·  주민 정원 %d" % [InnCapacity.get_level(), InnCapacity.get_max_level(), InnCapacity.get_mercenary_capacity(), InnCapacity.get_worker_capacity()]
	_summary.merc.text = "%d / %d" % [MercenaryRoster.get_count(), InnCapacity.get_mercenary_capacity()]
	if MercenaryRoster.get_count() != alive.size():
		_summary.merc.text += "  (생존 %d)" % alive.size()
	_summary.worker.text = "%d / %d" % [WorkerRoster.get_count(), InnCapacity.get_worker_capacity()]
	_summary.care.text = "%d명" % needs
	_summary.care.add_theme_color_override("font_color", DESIGN.BAD if needs > 0 else DESIGN.TEXT)
	for child in _level_table.get_children():
		_level_table.remove_child(child)
		child.queue_free()
	for text in ["단계", "용병 정원", "주민 정원", "비용"]:
		_level_table.add_child(DESIGN.muted(_cell(text), 12))
	for row in InnCapacity.INN_LEVELS:
		var current: bool = int(row.level) == InnCapacity.get_level()
		for text in ["Lv.%d%s" % [row.level, "  (지금)" if current else ""], str(row.mercenary_capacity), str(row.worker_capacity), "목재 %d" % row.cost if int(row.cost) > 0 else "—"]:
			var cell := _cell(text)
			if current:
				cell.add_theme_color_override("font_color", DESIGN.ACCENT)
			_level_table.add_child(cell)


func _cell(text: String) -> Label:
	var label := Label.new()
	label.text = text
	return label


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
	for f in _get_facilities_for_job(worker.job):
		if _facility_capacity.get(f, 0) > _get_facility_filled(f):
			return f
	return null


func _get_facility_filled(facility: Node) -> int:
	return WorkerRoster.get_workers_for_workplace(facility).size()


func _refresh_facilities() -> void:
	_facility_capacity.clear()
	for child in _facility_list.get_children():
		child.queue_free()
	var facilities: Array[Node] = []
	facilities.append_array(get_tree().get_nodes_in_group("lumberyards"))
	facilities.append_array(get_tree().get_nodes_in_group("quarries"))
	facilities.append_array(get_tree().get_nodes_in_group("farms"))
	for f in facilities:
		if not is_instance_valid(f):
			continue
		var cap: int = f.get_slot_capacity() if f.has_method("get_slot_capacity") else 0
		_facility_capacity[f] = cap
		var row := HBoxContainer.new()
		var label := Label.new()
		label.text = "%s %d/%d" % [f.get_worker_label() if f.has_method("get_worker_label") else str(f.name), _get_facility_filled(f), cap]
		row.add_child(label)
		_facility_list.add_child(row)


func _refresh() -> void:
	_refresh_facilities()
	for child in _worker_list.get_children():
		child.queue_free()
	_assign_buttons.clear()
	_unassign_buttons.clear()
	for w in WorkerRoster.get_workers():
		var row := HBoxContainer.new()
		var info := Label.new()
		info.text = "%s (%s) - %s" % [w.display_name, w.get_job_name(), _status_text(w)]
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var assign := Button.new()
		assign.text = "배치"
		assign.pressed.connect(_on_assign_pressed.bind(w))
		assign.disabled = _pick_target(w) == null
		var unassign := Button.new()
		unassign.text = "해제"
		unassign.pressed.connect(_on_unassign_pressed.bind(w))
		unassign.disabled = not w.is_assigned()
		_assign_buttons[w.id] = assign
		_unassign_buttons[w.id] = unassign
		row.add_child(info)
		row.add_child(assign)
		row.add_child(unassign)
		_worker_list.add_child(row)
	_refresh_inn_upgrade()
	_refresh_mercenaries()
	_refresh_summary()


## TASK-014-1: 용병 보유/대기 상태 최소 표시.
## 용병은 Worker와 달리 생산시설 배치 대상이 아니므로 표시만 제공한다.
func _refresh_mercenaries() -> void:
	for child in _mercenary_list.get_children():
		child.queue_free()
	if MercenaryRoster.get_count() == 0:
		var empty := Label.new()
		empty.text = "보유 용병 없음"
		_mercenary_list.add_child(empty)
		return
	for m in MercenaryRoster.get_mercenaries():
		var block := VBoxContainer.new()
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", DESIGN.box(DESIGN.CARD, Color(DESIGN.EDGE, 0.5), 6))
		block.add_child(card)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		card.add_child(row)
		var portrait := TextureRect.new()
		portrait.custom_minimum_size = Vector2(44, 44)
		portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		var sheet = load(MercSprite3D.sheet_path(MercSprite3D.look_for(m.id)))
		if sheet is Texture2D:
			var atlas := AtlasTexture.new()
			atlas.atlas = sheet
			atlas.region = MercSprite3D.portrait_region(sheet)
			portrait.texture = atlas
		if not m.alive:
			portrait.modulate = Color(1, 1, 1, 0.35)
		row.add_child(portrait)
		var names := VBoxContainer.new()
		names.add_theme_constant_override("separation", 0)
		names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(names)
		var info := Label.new()
		info.text = "%s · %s %s Lv.%d · %s" % [m.display_name, MercCandidates.GRADE_NAMES.get(m.get_meta("grade", ""), "일반"), m.get_class_name_ko(), m.level, _mercenary_status_text(m)]
		names.add_child(info)
		var detail := DESIGN.muted(Label.new(), 12)
		detail.text = _mercenary_detail_text(m)
		names.add_child(detail)
		var hp_box := VBoxContainer.new()
		hp_box.custom_minimum_size = Vector2(160, 0)
		hp_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(hp_box)
		var hp_text := DESIGN.muted(Label.new(), 12)
		hp_text.text = "HP %d / %d" % [MercCare3D.hp(m) if m.alive else 0, m.max_hp]
		hp_box.add_child(hp_text)
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0, 5)
		bar.max_value = 1.0
		bar.step = 0.0
		bar.value = MercCare3D.hp_ratio(m) if m.alive else 0.0
		if bar.value < 0.5:
			bar.add_theme_stylebox_override("fill", DESIGN.bar_fill(DESIGN.BAD))
		hp_box.add_child(bar)
		if m.alive:
			var detail_button := Button.new()
			detail_button.text = "상세"
			detail_button.name = "Detail_" + m.id
			detail_button.custom_minimum_size = Vector2(64, 30)
			detail_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			detail_button.pressed.connect(func():
				close()
				MercDetailWindow3D.open_in(get_tree(), m.id))
			row.add_child(detail_button)
		_mercenary_list.add_child(block)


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
		btn.text = ZONE_KO.get(zone, "?")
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


## 역할(정예·부대장·대기)과 부상·피로·방어 위치를 한 줄로.
func _mercenary_detail_text(m: MercenaryData) -> String:
	if not m.alive:
		return "기록부에서 사망 기록을 볼 수 있습니다"
	var parts: Array[String] = []
	var squads := get_tree().get_first_node_in_group("squad_roster_3d")
	if squads != null:
		parts.append(ROLE_KO.get(squads.role_of(m.id), "명단 밖"))
	if MercCare3D.is_wounded(m):
		parts.append("부상")
	if MercCare3D.is_fatigued(m):
		parts.append("피로")
	parts.append("방어 %s" % ZONE_KO.get(m.defense_zone, "없음"))
	return " · ".join(parts)


func _status_text(w: WorkerData) -> String:
	if not w.is_assigned():
		return "미배치"
	var f := w.get_workplace()
	if not is_instance_valid(f):
		return "Unassigned"
	var label: String = WORKPLACE_LABELS.get(w.job, "Workplace")
	return "%s %s" % [label, f.name]


func _on_assign_pressed(w: WorkerData) -> void:
	var target := _pick_target(w)
	if target == null:
		return
	WorkerRoster.assign(w, target)
	_refresh()


func _on_unassign_pressed(w: WorkerData) -> void:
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
		_upgrade_reason_label.text = "최대 레벨 (업그레이드 불가)"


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
	_refresh_mercenaries()
	_refresh_inn_upgrade()
	visible = true


func close() -> void:
	visible = false


func _close() -> void:
	close()

