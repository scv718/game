extends Control
class_name TavernRecruitmentUI

## TASK-011-3 주점 Worker 고용 프로토타입 UI.
## TASK-014-1 용병 고용 후보 1명을 별도 섹션으로 추가한다.
## TASK-019-2 Farmer 고용 후보 2명(Farmer A/B)을 추가한다.
## 고정된 프로토타입 후보 목록(Lumberjack A/B, Miner A/B, Farmer A/B)을 표시하고,
## 고용 시 WorkerData를 WorkerRoster에 정확히 1회 추가한다.
## 용병 후보는 고용 시 MercenaryData를 MercenaryRoster에 정확히 1회 추가한다.
## 경제/Gold 시스템이 없으므로 고용 비용은 임시로 0이며 비용 시스템은 만들지 않는다.
## 고용 직후 월드 Worker/전투 Actor는 생성하지 않는다.

const CANDIDATES := [
	{ "id": "lumberjack_A", "name": "Lumberjack A", "job": WorkerData.Job.LUMBERJACK },
	{ "id": "lumberjack_B", "name": "Lumberjack B", "job": WorkerData.Job.LUMBERJACK },
	{ "id": "miner_A", "name": "Miner A", "job": WorkerData.Job.MINER },
	{ "id": "miner_B", "name": "Miner B", "job": WorkerData.Job.MINER },
	{ "id": "farmer_A", "name": "Farmer A", "job": WorkerData.Job.FARMER },
	{ "id": "farmer_B", "name": "Farmer B", "job": WorkerData.Job.FARMER },
]

## TASK-014-1: 고정 Mercenary 후보 1명. prototype 고용 비용 0.
const MERCENARY_CANDIDATES := [
	{ "id": "mercenary_A", "name": "Mercenary A", "merc_class": MercenaryData.MercClass.SWORDSMAN },
]

@onready var _candidate_list: VBoxContainer = %CandidateList
@onready var _close_button: Button = %CloseButton

var _hire_buttons := {}
var _mercenary_hire_buttons := {}


func _ready() -> void:
	theme = preload("res://scripts/command_theme.gd").create()
	add_to_group("recruitment_ui")
	WorkerRoster.workers_changed.connect(_refresh_candidate_states)
	MercenaryRoster.mercenaries_changed.connect(_refresh_candidate_states)
	InnCapacity.level_changed.connect(func(_level: int, _workers: int, _mercs: int): _refresh_candidate_states())
	_close_button.pressed.connect(_close)
	_build_candidate_list()
	visible = false


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func _build_candidate_list() -> void:
	var workers_title := Label.new()
	workers_title.text = "주민 · 생산 인력"
	workers_title.add_theme_color_override("font_color", Color("b89b65"))
	_candidate_list.add_child(workers_title)
	var worker_grid := GridContainer.new()
	worker_grid.columns = 2
	worker_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_candidate_list.add_child(worker_grid)
	for c in CANDIDATES:
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		worker_grid.add_child(card)
		var row := HBoxContainer.new()
		card.add_child(row)
		var name_label := Label.new()
		var roles := {WorkerData.Job.LUMBERJACK: "벌목꾼", WorkerData.Job.MINER: "광부", WorkerData.Job.FARMER: "농부"}
		name_label.text = "%s %s\n생산시설 배치 · 고용 비용 0" % [roles[c.job], String(c.id).right(1)]
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var hire_button := Button.new()
		hire_button.text = "고용 (0)"
		hire_button.pressed.connect(_on_hire_pressed.bind(c.id))
		_hire_buttons[c.id] = hire_button
		row.add_child(name_label)
		row.add_child(hire_button)
	# TASK-014-1: 용병 고용 후보 섹션 (Worker와 구분해 별도 표시).
	var separator := Label.new()
	separator.text = "용병"
	separator.add_theme_color_override("font_color", Color("b89b65"))
	_candidate_list.add_child(separator)
	for c in MERCENARY_CANDIDATES:
		var card := PanelContainer.new()
		_candidate_list.add_child(card)
		var row := HBoxContainer.new()
		card.add_child(row)
		var portrait := TextureRect.new()
		portrait.custom_minimum_size = Vector2(56, 56)
		portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		var atlas := AtlasTexture.new()
		atlas.atlas = load(MercSprite3D.sheet_path(MercSprite3D.look_for(c.id)))
		atlas.region = Rect2(20, 18, 48, 48)
		portrait.texture = atlas
		row.add_child(portrait)
		var name_label := Label.new()
		name_label.text = "%s · 검사\n자동전투 / 방어 배치 · 고용 비용 0" % c.name
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var hire_button := Button.new()
		hire_button.text = "고용 (0)"
		hire_button.pressed.connect(_on_mercenary_hire_pressed.bind(c.id))
		_mercenary_hire_buttons[c.id] = hire_button
		row.add_child(name_label)
		row.add_child(hire_button)
	_refresh_candidate_states()


func _refresh_candidate_states() -> void:
	var caption := get_node_or_null("%Capacity") as Label
	if caption != null:
		caption.text = "주민 %d / %d   ·   용병 %d / %d   |   비용은 현재 게임 규칙에 따라 표시됩니다." % [WorkerRoster.get_count(), InnCapacity.get_worker_capacity(), MercenaryRoster.get_count(), InnCapacity.get_mercenary_capacity()]
	for c in CANDIDATES:
		var btn: Button = _hire_buttons.get(c.id)
		if btn == null:
			continue
		if WorkerRoster.get_worker(c.id) != null:
			btn.disabled = true
			btn.text = "고용됨"
		else:
			btn.disabled = WorkerRoster.get_count() >= InnCapacity.get_worker_capacity()
			btn.text = "정원 부족" if btn.disabled else "고용 (0)"
	for c in MERCENARY_CANDIDATES:
		var btn: Button = _mercenary_hire_buttons.get(c.id)
		if btn == null:
			continue
		if MercenaryRoster.get_mercenary(c.id) != null:
			btn.disabled = true
			btn.text = "고용됨"
		else:
			btn.disabled = MercenaryRoster.get_count() >= InnCapacity.get_mercenary_capacity()
			btn.text = "정원 부족" if btn.disabled else "고용 (0)"


func _on_hire_pressed(candidate_id: String) -> void:
	if WorkerRoster.get_worker(candidate_id) != null:
		return
	for c in CANDIDATES:
		if c.id != candidate_id:
			continue
		var worker := WorkerData.new(c.id, c.name, c.job)
		WorkerRoster.add_worker(worker)
		break
	_refresh_candidate_states()


## TASK-014-1: 용병 고용. 중복 고용은 거부하고 MercenaryRoster에 정확히 1회 추가한다.
## 고용 직후 월드 전투 Actor는 spawn하지 않는다.
func _on_mercenary_hire_pressed(candidate_id: String) -> void:
	if MercenaryRoster.get_mercenary(candidate_id) != null:
		return
	for c in MERCENARY_CANDIDATES:
		if c.id != candidate_id:
			continue
		var mercenary := MercenaryData.new(c.id, c.name, c.merc_class)
		MercenaryRoster.add_mercenary(mercenary)
		break
	_refresh_candidate_states()


func open() -> void:
	_refresh_candidate_states()
	visible = true


func close() -> void:
	visible = false


func _close() -> void:
	close()
