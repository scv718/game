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
	_wrap_mercenary_list_in_scroll.call_deferred()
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
		var info := Label.new()
		info.text = "%s · %s Lv.%d · %s" % [m.display_name, MercCandidates.GRADE_NAMES.get(m.get_meta("grade", ""), "검사"), m.level, _mercenary_status_text(m)]
		block.add_child(info)
		block.add_child(_build_defense_zone_row(m))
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
	var status := "대기" if m.alive else "사망"
	return "%s · 방어 %s" % [status, ZONE_KO.get(m.defense_zone, "?")]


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
	InnCapacity.upgrade()


func open() -> void:
	_refresh()
	_refresh_mercenaries()
	_refresh_inn_upgrade()
	visible = true


func close() -> void:
	visible = false


func _close() -> void:
	close()

