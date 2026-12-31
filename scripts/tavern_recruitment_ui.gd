extends Control
class_name TavernRecruitmentUI

## 마을과 주점이 공유하는 고용 처리. 게시판에서 빠르게 고용하거나 실내로 돌아가 용병을 살펴본다.
signal profile_requested(id: String)

const Kit := preload("res://scripts/window_kit.gd")
const Guest := preload("res://scripts/tavern_guest_3d.gd")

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
var _in_room := false
var _models := {}  # 오늘 미고용 인물의 장면·동작 참조만 유지
var _pending: Array[String] = []
var _queued := false
var k := 1.0
@onready var _margin: MarginContainer = $Margin
@onready var _capacity: Label = %Capacity


func _ready() -> void:
	set_meta("own_theme", true)
	process_mode = PROCESS_MODE_ALWAYS
	set_process(false)
	_margin.set_meta("own_theme", true)
	_margin.texture_filter = TEXTURE_FILTER_LINEAR
	add_to_group("recruitment_ui")
	GameTime.phase_changed.connect(func(_phase, _day):
		_queue_models()
		if visible:
			_refresh_candidate_states.call_deferred()
	)
	WorkerRoster.workers_changed.connect(_refresh_candidate_states)
	MercenaryRoster.mercenaries_changed.connect(_refresh_candidate_states)
	InnCapacity.level_changed.connect(func(_level: int, _workers: int, _mercs: int): _refresh_candidate_states())
	_close_button.pressed.connect(_close)
	_build_candidate_list()
	var title := $Margin/Panel/Content/Heading/Title as Label
	title.text = "고용 게시판"
	title.theme_type_variation = "Title"
	_capacity.theme_type_variation = "Num"
	$Margin/Panel.theme_type_variation = "Board"
	$Margin/Panel.set_meta("keep_style", true)
	$Margin/Panel/Content/Hint.text = "새 용병은 매일 아침 찾아옵니다. 정예 자리가 차면 부대 편성에서 부대장으로 세울 수 있습니다."
	$Margin/Panel/Content/Hint.theme_type_variation = "Small"
	$Shade.color = Color("0a080bbb")
	# HUD의 고정 노드 경로를 유지하면서 주점과 전경 버튼 위에 목록을 띄운다.
	var layer := CanvasLayer.new()
	layer.layer = 42
	layer.name = "RecruitmentLayer"
	add_child(layer)
	$Shade.reparent(layer, false)
	_margin.reparent(layer, false)
	visibility_changed.connect(func(): layer.visible = visible)
	layer.visible = visible
	VillageResources.changed.connect(func(key: String, _amount: int):
		if visible and key == "gold":
			_refresh_candidate_states.call_deferred()
	)
	get_viewport().size_changed.connect(_fit)
	_fit()
	visible = false


## 동기 로드로 클릭 시 화면이 멎지 않도록 오늘 필요한 모델만 백그라운드에서 읽는다.
func _queue_models() -> void:
	if not _queued:
		_queued = true
		prepare_models.call_deferred()


func prepare_models(entering := false) -> void:
	_queued = false
	if not is_inside_tree() or get_tree().get_first_node_in_group("core_buildings_3d") == null:
		return
	var wanted: Array[String] = []
	if entering or GameTime.get_phase() == GameTime.Phase.DAY:
		wanted.append_array(Guest.asset_paths(Guest.HOST))
		for c in MercCandidates.today(get_tree()):
			if MercenaryRoster.get_mercenary(str(c.id)) == null:
				wanted.append_array(Guest.asset_paths(str(c.look)))
	for path in _models.keys():
		if path not in wanted:
			_models.erase(path)
	for path in wanted:
		if not _models.has(path):
			_models[path] = null
			if not _pending.has(path) and ResourceLoader.load_threaded_request(path) == OK:
				_pending.append(path)
	_collect_models(entering)


func _process(_delta: float) -> void:
	_collect_models(false)


func _collect_models(wait: bool) -> void:
	for i in range(_pending.size() - 1, -1, -1):
		var path := _pending[i]
		if not wait and ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			continue
		var resource := ResourceLoader.load_threaded_get(path)
		_pending.remove_at(i)
		if _models.has(path):
			_models[path] = resource
	set_process(not _pending.is_empty())


func _exit_tree() -> void:
	_models.clear()
	_collect_models(true)


func _fit() -> void:
	var view := get_viewport_rect().size
	k = Kit.scale_for(view)
	_margin.theme = Kit.theme(Kit.ROOM, k)
	_merc_key = ""
	_rebuild_merc_candidates()
	var side := maxi(12, int((view.x - 780.0 * k) * 0.5))
	var spare := maxi(12, int((view.y - 600.0 * k) * 0.5))
	_margin.add_theme_constant_override("margin_left", side)
	_margin.add_theme_constant_override("margin_right", side)
	_margin.add_theme_constant_override("margin_top", spare)
	_margin.add_theme_constant_override("margin_bottom", spare)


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
	separator.text = "오늘 온 정예 용병"
	separator.theme_type_variation = "Small"
	_candidate_list.add_child(separator)
	_merc_box = VBoxContainer.new()
	_candidate_list.add_child(_merc_box)
	_refresh_candidate_states()


func _refresh_candidate_states() -> void:
	var caption := _capacity
	if caption != null:
		caption.text = "용병 %d / %d     골드 %d" % [MercenaryRoster.get_count(), InnCapacity.get_mercenary_capacity(), VillageResources.get_amount("gold")]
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


static func hire_worker_candidate(candidate_id: String) -> WorkerData:
	for c in CANDIDATES:
		if c.id == candidate_id:
			var worker := WorkerData.new(c.id, c.name, c.job)
			return worker if WorkerRoster.add_worker(worker) else null
	return null


func _on_hire_pressed(candidate_id: String) -> void:
	hire_worker_candidate(candidate_id)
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


func open(in_room := false) -> void:
	_in_room = in_room
	_close_button.text = "주점으로  Esc" if _in_room else "닫기  Esc"
	_refresh_candidate_states()
	visible = true


func close() -> void:
	visible = false


func _close() -> void:
	close()


## 오늘의 정예 용병 후보 카드(직업 문장·이름·등급·능력치·골드 비용).
func _rebuild_merc_candidates() -> void:
	if _merc_box == null or not is_inside_tree():
		return
	var candidates := MercCandidates.today(get_tree())
	var key := "%s/%s/%d/%d/%d" % [str(_in_room), JSON.stringify(candidates), MercenaryRoster.get_count(), InnCapacity.get_mercenary_capacity(), VillageResources.get_amount("gold")]
	if key == _merc_key:
		return
	_merc_key = key
	_queue_models()
	for child in _merc_box.get_children():
		_merc_box.remove_child(child)
		child.queue_free()
	_mercenary_hire_buttons.clear()
	for c in candidates:
		var card := Kit.board(_merc_box, "Card")
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", roundi(14 * k))
		card.add_child(row)
		var kind := int(c.merc_class)
		var ink := Color(MercCandidates.GRADE_COLORS[c.grade]).lightened(0.25)
		var hole := Kit.board(row, "Socket")
		hole.size_flags_vertical = SIZE_SHRINK_CENTER
		Kit.picture(hole, Kit.Style.portrait(str(c.look)), Vector2.ONE * 66 * k)
		var names := VBoxContainer.new()
		names.size_flags_horizontal = SIZE_EXPAND_FILL
		names.alignment = BoxContainer.ALIGNMENT_CENTER
		names.add_theme_constant_override("separation", roundi(2 * k))
		row.add_child(names)
		var line := HBoxContainer.new()
		names.add_child(line)
		Kit.label(line, str(c.name), "Head")
		Kit.label(line, "%s %s" % [MercCandidates.GRADE_NAMES[c.grade], MercenaryData.CLASS_NAMES_KO[kind]]).add_theme_color_override("font_color", ink)
		Kit.label(names, "체력 %d, 공격력 %d, %s" % [c.max_hp, c.attack_damage,
				"감시탑에 설 수 있음" if MercenaryData.class_is_shooter(kind) else ("뒤에서 치료" if MercenaryData.class_is_ranged(kind) else "근접")], "Small")
		MercCandidates.TRAITS.chips(names, c.traits, MercCandidates.TRAITS.COLORS)
		var id := str(c.id)
		var hired := MercenaryRoster.get_mercenary(id) != null
		var full := MercenaryRoster.get_count() >= InnCapacity.get_mercenary_capacity()
		var poor := VillageResources.get_amount("gold") < int(c.cost)
		if not hired:
			var price := Kit.price(row, "gold", int(c.cost), k)
			price.get_parent().size_flags_vertical = SIZE_SHRINK_CENTER
			if poor:
				price.add_theme_color_override("font_color", Kit.ROOM.BAD)
		if _in_room and not hired:
			var look := Button.new()
			look.text = "살펴보기"
			look.focus_mode = FOCUS_NONE
			look.size_flags_vertical = SIZE_SHRINK_CENTER
			look.pressed.connect(_inspect.bind(id))
			row.add_child(look)
		var btn := Button.new()
		btn.text = "고용됨" if hired else ("정원 부족" if full else ("골드 부족" if poor else "고용"))
		btn.theme_type_variation = "Primary"
		btn.focus_mode = FOCUS_NONE
		btn.size_flags_vertical = SIZE_SHRINK_CENTER
		btn.pressed.connect(hire_candidate.bind(id))
		btn.custom_minimum_size.x = 118 * k
		btn.disabled = hired or full or poor
		row.add_child(btn)
		_mercenary_hire_buttons[id] = btn
	if candidates.is_empty():
		Kit.label(_merc_box, "오늘은 새로 찾아온 용병이 없습니다.")


func _inspect(id: String) -> void:
	close()
	profile_requested.emit(id)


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
