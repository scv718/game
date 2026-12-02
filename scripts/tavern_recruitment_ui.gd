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
var _merc_box: VBoxContainer
var _merc_key := ""


func _ready() -> void:
	theme = preload("res://scripts/command_theme.gd").create()
	add_to_group("recruitment_ui")
	WorkerRoster.workers_changed.connect(_refresh_candidate_states)
	MercenaryRoster.mercenaries_changed.connect(_refresh_candidate_states)
	InnCapacity.level_changed.connect(func(_level: int, _workers: int, _mercs: int): _refresh_candidate_states())
	_close_button.pressed.connect(_close)
	_build_candidate_list()
	# 2026-12-03 UI v0.2: HUD 위·아래 바 사이 가운데 1120×640 창, 제목 18px
	$Margin/Panel/Content/Heading/Title.add_theme_font_size_override("font_size", 18)
	get_viewport().size_changed.connect(_fit)
	_fit()
	visible = false


func _fit() -> void:
	var view := get_viewport_rect().size
	var margin: MarginContainer = $Margin
	var side := maxf(24.0, (view.x - 1120.0) / 2.0)
	var spare := maxf(12.0, (view.y - 52.0 - 57.0 - 640.0) / 2.0)
	margin.add_theme_constant_override("margin_left", int(side))
	margin.add_theme_constant_override("margin_right", int(side))
	margin.add_theme_constant_override("margin_top", int(52.0 + spare))
	margin.add_theme_constant_override("margin_bottom", int(57.0 + spare))


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func _build_candidate_list() -> void:
	# 2026-11-19 사용자: "용병 고용 창의 무료 벌목꾼·광부는 테스트용이니 없애라".
	# 일꾼은 채석장·벌목장에서 골드로 고용하고(새 게임엔 광부·벌목꾼 하나씩 기본 배치),
	# 여관 창에는 정예 용병만 보인다. 예전 후보 버튼은 옛 테스트가 일꾼을 만드는 데만 쓰도록 숨겨 둔다.
	var worker_grid := GridContainer.new()
	worker_grid.name = "LegacyWorkerCandidates"
	worker_grid.visible = false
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
		name_label.text = "%s %s\n생산시설 배치 · 무료" % [roles[c.job], String(c.id).right(1)]
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var hire_button := Button.new()
		hire_button.text = "고용"
		hire_button.pressed.connect(_on_hire_pressed.bind(c.id))
		_hire_buttons[c.id] = hire_button
		row.add_child(name_label)
		row.add_child(hire_button)
	# 2026-11-05: 정예 용병 후보는 매일 바뀌는 여러 명(MercCandidates). 등급·외형·골드 비용이 있다.
	var separator := Label.new()
	separator.text = "정예 용병 · 오늘의 후보"
	separator.add_theme_color_override("font_color", Color("c1af87"))
	_candidate_list.add_child(separator)
	_merc_box = VBoxContainer.new()
	_candidate_list.add_child(_merc_box)
	_refresh_candidate_states()


func _refresh_candidate_states() -> void:
	var caption := get_node_or_null("%Capacity") as Label
	if caption != null:
		caption.text = "용병 %d / %d   ·   골드 %d" % [MercenaryRoster.get_count(), InnCapacity.get_mercenary_capacity(), VillageResources.get_amount("gold")]
	for c in CANDIDATES:
		var btn: Button = _hire_buttons.get(c.id)
		if btn == null:
			continue
		if WorkerRoster.get_worker(c.id) != null:
			btn.disabled = true
			btn.text = "고용됨"
		else:
			btn.disabled = WorkerRoster.get_count() >= InnCapacity.get_worker_capacity()
			btn.text = "정원 부족" if btn.disabled else "고용"
	_rebuild_merc_candidates()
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


## 오늘의 정예 용병 후보 카드(초상·이름·등급·능력치·골드 비용).
func _rebuild_merc_candidates() -> void:
	if _merc_box == null or not is_inside_tree():
		return
	var candidates := MercCandidates.today(get_tree())
	var key := "%s/%d/%d/%d" % [JSON.stringify(candidates.map(func(c): return c.id)), MercenaryRoster.get_count(), InnCapacity.get_mercenary_capacity(), VillageResources.get_amount("gold")]
	if key == _merc_key:
		return
	_merc_key = key
	for child in _merc_box.get_children():
		_merc_box.remove_child(child)
		child.queue_free()
	for c in candidates:
		var card := PanelContainer.new()
		_merc_box.add_child(card)
		var row := HBoxContainer.new()
		card.add_child(row)
		var portrait := TextureRect.new()
		portrait.custom_minimum_size = Vector2(56, 56)
		portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		var atlas := AtlasTexture.new()
		atlas.atlas = load(MercSprite3D.sheet_path(String(c.look)))
		atlas.region = MercSprite3D.portrait_region(atlas.atlas)
		portrait.texture = atlas
		row.add_child(portrait)
		var info := Label.new()
		var merc_class := int(c.get("merc_class", MercenaryData.MercClass.SWORDSMAN))
		info.text = "%s  ·  %s %s\n체력 %d · 공격 %d · 골드 %d%s" % [c.name, MercCandidates.GRADE_NAMES[c.grade], MercenaryData.CLASS_NAMES_KO.get(merc_class, "검사"),
			c.max_hp, c.attack_damage, c.cost, (" · 원거리 · 감시탑 가능" if MercenaryData.class_is_shooter(merc_class) else (" · 후방 치료" if MercenaryData.class_is_ranged(merc_class) else ""))]
		info.add_theme_color_override("font_color", Color(MercCandidates.GRADE_COLORS[c.grade]))
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info)
		var btn := Button.new()
		var hired := MercenaryRoster.get_mercenary(String(c.id)) != null
		var full := MercenaryRoster.get_count() >= InnCapacity.get_mercenary_capacity()
		var poor := VillageResources.get_amount("gold") < int(c.cost)
		btn.text = "고용됨" if hired else ("정원 부족" if full else ("골드 부족" if poor else "고용 · 골드 %d" % int(c.cost)))
		btn.disabled = hired or full or poor
		btn.pressed.connect(hire_candidate.bind(String(c.id)))
		_mercenary_hire_buttons[String(c.id)] = btn
		row.add_child(btn)


func hire_candidate(candidate_id: String) -> bool:
	if MercenaryRoster.get_mercenary(candidate_id) != null:
		return false
	for c in MercCandidates.today(get_tree()):
		if c.id != candidate_id:
			continue
		if MercenaryRoster.get_count() >= InnCapacity.get_mercenary_capacity() or not VillageResources.spend("gold", int(c.cost)):
			return false
		var m := MercCandidates.to_mercenary(c)
		m.set_meta("grade", c.grade)
		# 바로 밤 방어에 나가도록 기본 방어 위치를 서쪽(습격 방향)으로 둔다. 여관에서 바꿀 수 있다.
		m.set_defense_zone(MercenaryData.DefenseZone.WEST)
		MercenaryRoster.add_mercenary(m)
		SoundBank.play(self, "hire_merc")
		_merc_key = ""
		_refresh_candidate_states()
		return true
	return false
