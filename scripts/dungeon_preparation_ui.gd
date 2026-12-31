extends Control
class_name DungeonPreparationUI

## 원정 준비 창.
## 왼쪽: 던전 정보(위험도·예상 보상), 오른쪽: 용병 카드를 눌러 파티 편성.
## 아래: 식량·물약 고르기, 준비 상태, 출발 버튼.
## 검증 규칙은 DungeonPreparationService가 그대로 맡고, 이 창은 결과를 한국어로 보여 준다.
## Root scene node는 CanvasLayer이며 이 스크립트는 child Control에 있다.

const DESIGN := preload("res://scripts/command_theme.gd")
const WOOD_FRAME := Color("49504a")
const WOOD_DARK := Color(0.11, 0.085, 0.065, 0.96)
const CARD := Color(0.16, 0.125, 0.09, 1.0)
const CARD_ON := Color(0.27, 0.21, 0.11, 1.0)
const GOOD := Color("8ea578")
const BAD := Color("cc8a7e")
const DIM := Color(0.6, 0.57, 0.5)
const MAX_POTIONS := 3
const ItemIcons := preload("res://scripts/item_icons.gd")

const FOOD_NAMES := {
	"berry": "산딸기", "apple": "사과", "carrot": "당근", "stew": "스튜", "crop": "곡물", "meat": "고기",
	"meal_cooked_meat": "구운 고기", "meal_hearty_stew": "든든한 스튜", "cooked_stew": "스튜",
	"meal_carrot_soup": "당근 수프", "meal_apple_pie": "사과 파이",
	"meal_mooncap_stew": "달빛버섯 스튜",
}
const REWARD_NAMES := {"arcane_dust": "비전 가루", "ghost_essence": "유령 정수", "mooncap": "달빛버섯", "gold": "골드", "wood": "목재", "stone": "석재"}
const DUNGEON_NAMES := {"ne_ruins": "북동쪽 폐허", "ne_crypt": "폐허 지하 묘실"}
const STATE_NAMES := {"DISCOVERED": "발견됨", "READY": "출발 가능", "IN_PROGRESS": "원정 중", "CLEARED": "정복함", "FAILED": "실패"}
const GRADE_NAMES := {"common": "일반", "rare": "레어", "unique": "유니크", "epic": "에픽", "legendary": "레전더리"}
const GRADE_COLORS := {"common": "c9c2b0", "rare": "6fa8dc", "unique": "b07ad8", "epic": "e0a040", "legendary": "e86a5a"}

var _dungeon_title_label: Label
var _dungeon_info_label: Label
var _risk_label: Label
var _reward_label: RichTextLabel
var _party_header: Label
var _party_list: GridContainer
var _food_row: HFlowContainer
var _potion_rows: Dictionary = {}
var _status_label: Label
var _depart_button: Button
var _scout_button: Button
var _close_button: Button
var _auto_retreat_check: CheckBox
var _site_tabs: HBoxContainer
var _site_buttons: Dictionary = {}
var _encounter_panel: PanelContainer
var _encounter_status: Label
var _encounter_buttons: Array[Button] = []
var _encounter_result_id := ""
var _runtime: Node

var _dungeon_id := ""
var _is_open := false


func _ready() -> void:
	add_to_group("dungeon_preparation_ui")
	_build()
	_resolve_manager()
	ExplorationManager.exploration_started.connect(_on_ruins_exploration_changed)
	ExplorationManager.region_discovered.connect(_on_ruins_exploration_changed)
	GameTime.phase_changed.connect(func(_phase: int, _day: int):
		if _is_open:
			open())
	_connect_encounter_hud.call_deferred()
	visible = false


func _resolve_manager() -> void:
	# autoload 참조는 호출 시점에 조회해 테스트(SceneTree standalone)에서도 안전하다.
	var manager := _manager()
	if manager == null:
		return
	manager.preparation_changed.connect(_on_preparation_changed)
	manager.run_started.connect(_on_run_started)


func _connect_encounter_hud() -> void:
	_runtime = get_tree().get_first_node_in_group("dungeon_runtime")
	if _runtime == null:
		return
	_encounter_panel = PanelContainer.new()
	_encounter_panel.name = "ExpeditionCombat"
	_encounter_panel.add_theme_stylebox_override("panel", _frame(WOOD_DARK, WOOD_FRAME, 10))
	get_parent().add_child(_encounter_panel)
	_encounter_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_encounter_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_encounter_panel.offset_right = -14
	_encounter_panel.offset_top = 52
	var column := VBoxContainer.new()
	_encounter_panel.add_child(column)
	_encounter_status = _label("", column, 14, DESIGN.GOLD)
	var actions := HBoxContainer.new()
	column.add_child(actions)
	for option in [["집결", TacticalCommandUI.Command.REGROUP], ["집중 공격", TacticalCommandUI.Command.FOCUS_TARGET], ["철수", TacticalCommandUI.Command.RETREAT]]:
		var button := _button(option[0], actions)
		button.pressed.connect(_runtime.apply_tactical_command.bind(option[1]))
		_encounter_buttons.append(button)
	_encounter_panel.hide()
	_runtime.encounter_started.connect(_show_encounter)
	_runtime.run_outcome.connect(_show_encounter_result)
	_runtime.encounter_ended.connect(func(_id: String):
		if _encounter_result_id.is_empty():
			_encounter_panel.hide())


func _process(_delta: float) -> void:
	if not is_instance_valid(_runtime) or not _runtime.is_run_active():
		return
	var retreating: bool = _runtime.is_retreating()
	var status := "철수 중" if retreating else "폐허 원정"
	_encounter_status.text = "%s  ·  생존 %d  ·  적 %d  ·  물약 %d" % [
		status, _runtime.get_alive_party_count(), _runtime.get_alive_enemy_count(), _runtime.get_packed_potion_count()]
	for button in _encounter_buttons:
		button.disabled = retreating


func _show_encounter(_id: String) -> void:
	close()
	_encounter_result_id = ""
	var selection := get_tree().get_first_node_in_group("world_selection_3d")
	if selection != null:
		selection.clear_selection()
	for button in _encounter_buttons:
		button.show()
	_encounter_panel.show()


func _show_encounter_result(outcome: int, dungeon_id: String) -> void:
	var survivors: int = _runtime.get_alive_party_count()
	var run_id: String = _runtime.get_run_id()
	_encounter_result_id = run_id
	match outcome:
		DungeonRuntime.Outcome.VICTORY:
			var claim: Dictionary = _dungeons().get_run_reward(run_id)
			var rewards: Array[String] = []
			for entry in claim.get("entries", []):
				rewards.append("%s ×%d" % [REWARD_NAMES.get(entry.id, entry.id), entry.amount])
			var result := " · ".join(rewards) if claim.get("status", "") == DungeonManager.REWARD_SETTLED else "보상 입고 대기"
			_encounter_status.text = "정복 · 귀환 %d명\n%s" % [survivors, result]
			if dungeon_id == ExplorationManager.RUINS_DUNGEON and _dungeons().get_completion_count(dungeon_id) == 1:
				_encounter_status.text += "\n폐허 지하 묘실이 열렸습니다."
		DungeonRuntime.Outcome.RETREAT:
			_encounter_status.text = "철수 · 귀환 %d명" % survivors
		DungeonRuntime.Outcome.DEFEAT:
			_encounter_status.text = "원정대 전멸"
	for button in _encounter_buttons:
		button.hide()
	get_tree().create_timer(7.0).timeout.connect(func():
		if is_instance_valid(_runtime) and not _runtime.is_run_active() and _runtime.get_last_run_id() == run_id:
			_encounter_panel.hide())


func _manager() -> Node:
	return get_node_or_null("/root/DungeonPreparationManager")


func _dungeons() -> Node:
	return get_node_or_null("/root/DungeonManager")


func _roster() -> Node:
	return get_node_or_null("/root/MercenaryRoster")


func _resources() -> Node:
	return get_node_or_null("/root/VillageResources")


func _has_manager() -> bool:
	return _manager() != null and _dungeons() != null


# ── 화면 구성 ──────────────────────────────────────────────

func _frame(bg: Color = WOOD_DARK, border: Color = WOOD_FRAME, margin: int = 10) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(2)
	box.set_corner_radius_all(2)
	box.set_content_margin_all(margin)
	return box


func _label(text: String, parent: Node, size: int = 14, color: Color = DESIGN.TEXT) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label


func _button(text: String, parent: Node) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_stylebox_override("normal", _frame(CARD, WOOD_FRAME, 6))
	button.add_theme_stylebox_override("hover", _frame(CARD_ON, DESIGN.GOLD, 6))
	button.add_theme_stylebox_override("pressed", _frame(CARD_ON, DESIGN.GOLD, 6))
	button.add_theme_stylebox_override("disabled", _frame(Color(0.1, 0.09, 0.08, 1), Color(0.3, 0.26, 0.2), 6))
	button.add_theme_color_override("font_disabled_color", DIM)
	parent.add_child(button)
	return button


func _section(title: String, parent: Node) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	parent.add_child(box)
	_label(title, box, 15, DESIGN.GOLD)
	return box


func _build() -> void:
	for child in get_children():
		if child.name != "Backdrop":
			child.queue_free()
	mouse_filter = Control.MOUSE_FILTER_STOP

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	panel.name = "Window"
	panel.custom_minimum_size = Vector2(780, 0)
	panel.set_meta("keep_style", true)
	panel.add_theme_stylebox_override("panel", _frame(WOOD_DARK, WOOD_FRAME, 14))
	center.add_child(panel)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	panel.add_child(root)

	# 제목 줄
	var title_row := HBoxContainer.new()
	root.add_child(title_row)
	_dungeon_title_label = _label("원정 준비", title_row, 20, DESIGN.GOLD)
	_dungeon_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_close_button = _button("✕", title_row)
	_close_button.tooltip_text = "닫기 (P / Esc)"
	_close_button.custom_minimum_size = Vector2(34, 30)
	_close_button.pressed.connect(close)
	_site_tabs = HBoxContainer.new()
	root.add_child(_site_tabs)
	for dungeon_id in DUNGEON_NAMES:
		var site := _button(DUNGEON_NAMES[dungeon_id], _site_tabs)
		site.pressed.connect(open_dungeon.bind(dungeon_id))
		_site_buttons[dungeon_id] = site
	_dungeon_info_label = _label("", root, 13, DIM)
	_dungeon_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 14)
	root.add_child(body)

	# 왼쪽: 던전 정보 + 보급
	var left_panel := PanelContainer.new()
	left_panel.custom_minimum_size = Vector2(260, 0)
	left_panel.set_meta("keep_style", true)
	left_panel.add_theme_stylebox_override("panel", _frame(Color(0.08, 0.065, 0.05, 1), Color(0.35, 0.27, 0.17)))
	body.add_child(left_panel)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 12)
	left_panel.add_child(left)
	var danger := _section("위험도", left)
	_risk_label = _label("-", danger, 18, BAD)
	var reward := _section("예상 보상", left)
	_reward_label = RichTextLabel.new()
	_reward_label.bbcode_enabled = true
	_reward_label.fit_content = true
	_reward_label.scroll_active = false
	_reward_label.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_reward_label.add_theme_font_size_override("normal_font_size", 13)
	_reward_label.text = "-"
	reward.add_child(_reward_label)
	_reward_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var food := _section("식량 · 조리 음식은 인원당 1개", left)
	_food_row = HFlowContainer.new()
	_food_row.add_theme_constant_override("h_separation", 4)
	food.add_child(_food_row)
	var potion := _section("전투 물약 · 최대 %d개" % MAX_POTIONS, left)
	var scroll_bottles := ScrollContainer.new()
	scroll_bottles.custom_minimum_size.y = 124
	scroll_bottles.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	potion.add_child(scroll_bottles)
	var bottles := VBoxContainer.new()
	bottles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll_bottles.add_child(bottles)
	for potion_id in PotionData.combat_ids():
		var potion_row := HBoxContainer.new()
		potion_row.add_theme_constant_override("separation", 4)
		bottles.add_child(potion_row)
		ItemIcons.add_icon(potion_row, potion_id, 24)
		var definition := PotionData.get_definition(potion_id)
		var label := _label("", potion_row, 13)
		label.tooltip_text = definition.description
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var minus := _button("−", potion_row)
		minus.pressed.connect(_change_potions.bind(-1, potion_id))
		var plus := _button("+", potion_row)
		plus.pressed.connect(_change_potions.bind(1, potion_id))
		_potion_rows[potion_id] = {"label": label, "minus": minus, "plus": plus}
	_label("용병별 전투당 한 병 · 미사용분 귀환", potion, 12, DIM)

	# 오른쪽: 파티 편성
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 6)
	body.add_child(right)
	_party_header = _label("파티", right, 15, DESIGN.GOLD)
	_label("용병 카드를 눌러 넣거나 뺍니다.", right, 12, DIM)
	_auto_retreat_check = CheckBox.new()
	_auto_retreat_check.text = "아군 체력 25% 이하에서 자동 철수"
	right.add_child(_auto_retreat_check)
	_auto_retreat_check.toggled.connect(_set_auto_retreat)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 300)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(scroll)
	_party_list = GridContainer.new()
	_party_list.columns = 2
	_party_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_party_list.add_theme_constant_override("h_separation", 6)
	_party_list.add_theme_constant_override("v_separation", 6)
	scroll.add_child(_party_list)

	# 아래: 상태 + 출발
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 10)
	root.add_child(footer)
	_status_label = _label("", footer, 14, BAD)
	_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_scout_button = _button("폐허 정찰 시작", footer)
	_scout_button.custom_minimum_size = Vector2(140, 42)
	_scout_button.hide()
	_scout_button.pressed.connect(func(): ExplorationManager.start_exploration(ExplorationManager.RUINS_REGION))
	_depart_button = _button("출발", footer)
	_depart_button.custom_minimum_size = Vector2(140, 42)
	_depart_button.add_theme_font_size_override("font_size", 17)
	_depart_button.disabled = true
	_depart_button.pressed.connect(_on_depart_pressed)


# ── 열기·닫기 ──────────────────────────────────────────────

func _unhandled_input(event: InputEvent) -> void:
	# 2026-11-23: P키·원정대 회관은 노드 지도 원정 창(ExpeditionUI3D)이 맡는다. 이 옛 창은 키로 열지 않는다.
	if _is_open and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func open() -> void:
	if _dungeon_id == "":
		_dungeon_id = _pick_default_dungeon()
	_is_open = true
	visible = true
	if _dungeon_id == "":
		_show_empty()
		return
	_ensure_preparation()
	_refresh()


func _show_empty() -> void:
	_site_tabs.hide()
	_dungeon_title_label.text = "원정 준비"
	var scouting: bool = ExplorationManager.is_exploring(ExplorationManager.RUINS_REGION)
	_dungeon_info_label.text = "정찰이 끝나면 용병과 보급품을 골라 출발할 수 있습니다." if scouting else "아직 발견한 던전이 없습니다. 북동쪽 폐허를 정찰하세요."
	_risk_label.text = "-"
	_reward_label.text = "-"
	_party_header.text = "파티"
	for child in _party_list.get_children():
		_party_list.remove_child(child)
		child.queue_free()
	for child in _food_row.get_children():
		_food_row.remove_child(child)
		child.queue_free()
	_status_label.text = ""
	_auto_retreat_check.hide()
	_scout_button.text = "정찰 중" if scouting else "폐허 정찰 시작"
	_scout_button.disabled = GameTime.get_phase() != GameTime.Phase.DAY or not ExplorationManager.can_start_exploration(ExplorationManager.RUINS_REGION)
	if not scouting and GameTime.get_phase() != GameTime.Phase.DAY:
		_status_label.text = "정찰과 출발은 낮에 가능합니다."
	_scout_button.show()
	_depart_button.disabled = true
	_depart_button.hide()


func _on_ruins_exploration_changed(region_id: String) -> void:
	if _is_open and _dungeon_id.is_empty() and region_id == ExplorationManager.RUINS_REGION:
		open()


func close() -> void:
	_is_open = false
	visible = false


func toggle() -> void:
	if _is_open:
		close()
	else:
		open()


func is_open() -> bool:
	return _is_open


## 특정 dungeon으로 준비 화면을 연다. instance가 없으면 열지 않는다.
func open_dungeon(dungeon_id: String) -> void:
	if not _has_manager() or _dungeons().get_dungeon(dungeon_id) == null:
		return
	_dungeon_id = dungeon_id
	open()


func get_dungeon_id() -> String:
	return _dungeon_id


func _pick_default_dungeon() -> String:
	if not _has_manager():
		return ""
	ExplorationManager.register_discovered_ruins()
	var dungeons: Array = _dungeons().get_active_dungeons()
	if not dungeons.is_empty():
		return (dungeons[0] as DungeonDefinition).dungeon_id
	var ruins: DungeonDefinition = _dungeons().get_dungeon(ExplorationManager.RUINS_DUNGEON)
	return ruins.dungeon_id if ruins != null else ""


func _ensure_preparation() -> void:
	var manager := _manager()
	if manager != null and not manager.has_preparation(_dungeon_id):
		manager.create_preparation(_dungeon_id)


func _prep() -> DungeonPreparation:
	var manager := _manager()
	return manager.get_preparation(_dungeon_id) if manager != null else null


# ── 조작 ───────────────────────────────────────────────────

## 용병 카드 클릭: 파티에 있으면 빼고, 없으면 넣는다.
func toggle_member(member_id: String) -> Dictionary:
	if _dungeon_id == "" or _manager() == null:
		return {"ok": false, "reason": "no dungeon"}
	_ensure_preparation()
	var prep := _prep()
	var result: Dictionary
	if prep != null and prep.has_member(member_id):
		result = {"ok": _manager().remove_member(_dungeon_id, member_id)}
	else:
		result = _manager().add_member(_dungeon_id, member_id)
	_refresh()
	return result


func select_food(food_id: String) -> void:
	if _dungeon_id == "" or _manager() == null:
		return
	_ensure_preparation()
	var prep := _prep()
	if prep != null and prep.get_food_slot() == food_id:
		food_id = ""
	_manager().set_food_slot(_dungeon_id, food_id)
	_refresh()


func _change_potions(delta: int, potion_id := "healing_potion") -> void:
	if _dungeon_id == "" or _manager() == null:
		return
	_ensure_preparation()
	var prep := _prep()
	if prep == null:
		return
	var ids := prep.get_potion_slots()
	if delta > 0 and ids.size() < MAX_POTIONS and ids.count(potion_id) < _potion_stock(potion_id):
		ids.append(potion_id)
	elif delta < 0:
		ids.erase(potion_id)
	_manager().set_potion_slots(_dungeon_id, ids)
	_refresh()


func _potion_count() -> int:
	var prep := _prep()
	return prep.get_potion_slots().size() if prep != null else 0


func _potion_stock(potion_id: String) -> int:
	var res := _resources()
	return int(res.get_amount(PotionCraftService.STOCK_PREFIX + potion_id)) if res != null else 0


func _on_depart_pressed() -> void:
	if _dungeon_id == "" or _manager() == null:
		return
	var result: Dictionary = _manager().depart(_dungeon_id)
	if not result.get("ok", false):
		_refresh()
		return
	_show_departed()


func _show_departed() -> void:
	_depart_button.text = "출발함"
	_depart_button.disabled = true
	_status_label.text = "원정대가 던전으로 출발했습니다."
	_status_label.add_theme_color_override("font_color", GOOD)


func _on_preparation_changed(dungeon_id: String) -> void:
	if _is_open and dungeon_id == _dungeon_id:
		_refresh()


func _on_run_started(dungeon_id: String) -> void:
	if _is_open and dungeon_id == _dungeon_id:
		_show_departed()


func _set_auto_retreat(enabled: bool) -> void:
	var prep := _prep()
	if prep != null:
		var metadata := prep.get_metadata()
		metadata["auto_retreat"] = enabled
		prep.set_metadata(metadata)


# ── 화면 갱신 ──────────────────────────────────────────────

func _refresh() -> void:
	if not _has_manager() or _dungeon_id == "":
		return
	var dungeon: DungeonDefinition = _dungeons().get_dungeon(_dungeon_id)
	if dungeon == null:
		return
	_site_tabs.visible = _dungeons().get_dungeon("ne_crypt") != null
	for id in _site_buttons:
		_site_buttons[id].disabled = id == _dungeon_id
	var meta: Dictionary = dungeon.get_metadata()
	var min_party := int(meta.get("required_party_min", 1))
	var max_party := int(meta.get("required_party_max", 4))
	_dungeon_title_label.text = "원정 준비 · %s" % DUNGEON_NAMES.get(dungeon.dungeon_id, dungeon.display_name)
	_dungeon_info_label.text = "%d단계 던전 · %s · 파티 %d~%d명" % [
		dungeon.tier, STATE_NAMES.get(dungeon.get_state_name(), dungeon.get_state_name()), min_party, max_party]
	var risk := int(_manager().get_dungeon_risk(_dungeon_id))
	_risk_label.text = "%s  %d" % ["★".repeat(clampi(risk, 0, 5)) + "☆".repeat(maxi(0, 5 - risk)), risk]
	_reward_label.text = _reward_text(dungeon)

	var prep := _prep()
	_auto_retreat_check.show()
	_auto_retreat_check.disabled = dungeon.get_state() == DungeonDefinition.DungeonState.IN_PROGRESS
	_auto_retreat_check.set_pressed_no_signal(prep != null and bool(prep.get_metadata().get("auto_retreat", false)))
	_rebuild_party(prep, max_party)
	_rebuild_food(prep)
	var potions := prep.get_potion_slots() if prep != null else []
	for potion_id in _potion_rows:
		var row: Dictionary = _potion_rows[potion_id]
		var count := potions.count(potion_id)
		var stock := _potion_stock(potion_id)
		var name := PotionData.get_definition(potion_id).display_name
		row.label.text = "%s %d/%d" % [name, count, stock]
		row.minus.disabled = count == 0
		row.plus.disabled = potions.size() >= MAX_POTIONS or count >= stock

	_refresh_status(_manager().validate(_dungeon_id), dungeon)


func _reward_text(dungeon: DungeonDefinition) -> String:
	var lines: Array = []
	var table: DungeonRewardTable = _dungeons().get_reward_table_for_dungeon(_dungeon_id)
	if table != null:
		for entry in table.get_entries():
			var id := str(entry.get("id", "?"))
			lines.append("%s%s ×%s" % [ItemIcons.inline_icon(id), REWARD_NAMES.get(id, id), str(entry.get("amount", 0))])
	var threat: int = _dungeons().get_threat_reward(dungeon.dungeon_id)
	if threat > 0 and not WaveManager.is_dungeon_clear_applied(dungeon.dungeon_id):
		lines.append("첫 정복 시 위협도 -%d" % threat)
	return "\n".join(lines) if not lines.is_empty() else "알 수 없음"


func _rebuild_party(prep: DungeonPreparation, max_party: int) -> void:
	for child in _party_list.get_children():
		_party_list.remove_child(child)
		child.queue_free()
	var count := prep.get_member_count() if prep != null else 0
	_party_header.text = "파티 %d / %d" % [count, max_party]
	var roster := _roster()
	if roster == null:
		return
	var busy: Dictionary = _manager().get_unavailable_member_ids()
	var mercs: Array = roster.get_alive()
	if mercs.is_empty():
		_label("고용한 용병이 없습니다. 주점에서 용병을 고용하세요.", _party_list, 13, DIM)
		return
	for m in mercs:
		var selected: bool = prep != null and prep.has_member(m.id)
		var away: bool = busy.has(m.id) and str(busy[m.id]) != _dungeon_id
		_party_list.add_child(_member_card(m, selected, away, count >= max_party))


func _member_card(m: MercenaryData, selected: bool, away: bool, full: bool) -> Button:
	var card := Button.new()
	card.name = "Card_" + m.id
	card.focus_mode = Control.FOCUS_NONE
	card.toggle_mode = true
	card.button_pressed = selected
	card.custom_minimum_size = Vector2(230, 64)
	card.alignment = HORIZONTAL_ALIGNMENT_LEFT
	var grade := str(m.get_meta("grade", "common"))
	var edge := Color(GRADE_COLORS.get(grade, "c9c2b0"))
	card.add_theme_stylebox_override("normal", _frame(CARD, edge.darkened(0.45), 8))
	card.add_theme_stylebox_override("hover", _frame(CARD, edge, 8))
	card.add_theme_stylebox_override("pressed", _frame(CARD_ON, DESIGN.GOLD, 8))
	card.add_theme_stylebox_override("hover_pressed", _frame(CARD_ON, DESIGN.GOLD, 8))
	card.add_theme_stylebox_override("disabled", _frame(Color(0.09, 0.08, 0.07, 1), Color(0.25, 0.22, 0.18), 8))
	var mark := "✔ " if selected else ""
	var note := ""
	if away:
		note = "  · 다른 원정 중"
	elif not selected and full:
		note = "  · 자리 없음"
	card.text = "%s%s  [%s]\nLv.%d  체력 %d  공격 %d%s" % [
		mark, m.display_name, GRADE_NAMES.get(grade, grade), m.level, m.max_hp, m.attack_damage, note]
	card.disabled = away or (not selected and full)
	card.pressed.connect(toggle_member.bind(m.id))
	return card


func _rebuild_food(prep: DungeonPreparation) -> void:
	for child in _food_row.get_children():
		_food_row.remove_child(child)
		child.queue_free()
	var current := prep.get_food_slot() if prep != null else ""
	var res := _resources()
	var shown := 0
	var meal_catalog := preload("res://scripts/meal_catalog.gd")
	var ids: Array = res.food_ids() if res != null else FOOD_NAMES.keys()
	for food_id in ids:
		if food_id == "cooked_stew":
			continue
		var amount := 0
		if res != null and res.has_method("get_food_count"):
			amount = int(res.get_food_count(food_id))
		if amount <= 0 and food_id != current:
			continue
		var label: String = meal_catalog.meal_name(food_id) if meal_catalog.is_meal(food_id) else str(FOOD_NAMES.get(food_id, food_id))
		var button := _button("%s ×%d" % [label, amount], _food_row)
		var efficiency: int = res.get_food_efficiency(food_id) if res != null else 0
		button.tooltip_text = "원정대 공격력 +%.1f%%" % (DungeonManager.food_attack_bonus(efficiency) * 100.0)
		if meal_catalog.is_meal(food_id):
			button.tooltip_text = meal_catalog.describe(food_id)
		button.icon = ItemIcons.texture_for(food_id)
		button.add_theme_constant_override("icon_max_width", 20)
		button.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		button.toggle_mode = true
		button.button_pressed = food_id == current
		button.add_theme_stylebox_override("pressed", _frame(CARD_ON, DESIGN.GOLD, 6))
		button.pressed.connect(select_food.bind(food_id))
		shown += 1
	if shown == 0:
		var text := "보유 식량 없음" if current == "" else "%s (재고 없음)" % FOOD_NAMES.get(current, current)
		_label(text, _food_row, 13, DIM)


func _issue_text(issue: Dictionary, dungeon: DungeonDefinition) -> String:
	var meta: Dictionary = dungeon.get_metadata()
	var code := int(issue.get("code", -1))
	var codes: Dictionary = DungeonPreparationService.IssueCode
	var state_name := dungeon.get_state_name()
	var texts := {
		codes.PARTY_EMPTY: "파티에 넣을 용병을 고르세요",
		codes.PARTY_TOO_SMALL: "용병이 최소 %d명 필요합니다" % int(meta.get("required_party_min", 1)),
		codes.PARTY_TOO_LARGE: "파티는 최대 %d명입니다" % int(meta.get("required_party_max", 4)),
		codes.MEMBER_DEAD: "죽은 용병이 파티에 있습니다",
		codes.MEMBER_UNAVAILABLE: "다른 원정에 나간 용병이 있습니다",
		codes.MEMBER_MISSING: "명단에 없는 용병이 있습니다",
		codes.MEMBER_DUPLICATE: "같은 용병이 두 번 들어 있습니다",
		codes.NIGHT_DEPARTURE: "낮에만 출발할 수 있습니다",
		codes.FOOD_UNAVAILABLE: "선택한 식량의 재고가 부족합니다",
		codes.POTIONS_UNAVAILABLE: "준비한 물약의 재고가 부족합니다",
		codes.RESTING: "오늘 정복한 곳입니다. 다음 날 다시 갈 수 있습니다",
		codes.OTHER_EXPEDITION: "다른 원정대가 귀환한 뒤 출발할 수 있습니다",
		codes.DUNGEON_NOT_PREPARABLE: "지금은 이 던전에 갈 수 없습니다 (%s)" % STATE_NAMES.get(state_name, state_name),
	}
	return str(texts.get(code, issue.get("message", "?")))


func _refresh_status(report: Dictionary, dungeon: DungeonDefinition) -> void:
	_scout_button.hide()
	_depart_button.show()
	_depart_button.text = "출발"
	if report.get("valid", false):
		_status_label.text = "준비 완료 · 출발할 수 있습니다"
		_status_label.add_theme_color_override("font_color", GOOD)
		_depart_button.disabled = false
		return
	var lines: Array = []
	for issue in report.get("issues", []):
		var text := _issue_text(issue, dungeon)
		if text not in lines:
			lines.append(text)
	# 파티가 비었을 때는 '최소 N명' 안내 하나로 충분하다.
	if lines.size() > 1 and lines[0] == "파티에 넣을 용병을 고르세요":
		lines.remove_at(0)
	_status_label.text = " · ".join(lines)
	_status_label.add_theme_color_override("font_color", BAD)
	_depart_button.disabled = true
