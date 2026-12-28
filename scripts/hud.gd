extends CanvasLayer

const SUN_ICON := preload("res://ui/icons/sun.png")
## 통합(2026-10-27): 3D HUD 아래쪽 탭 바(RimWorld식 평평한 글자 버튼). 누르면 해당 단축키 action을
## 그대로 보내 기존 화면(건설·지도·원정 준비·사망 기록부·옵션)이 자기 입력 처리로 열린다.
const BOTTOM_TABS := [
	["build", {"ko": "건설", "en": "Build"}, "B"],
	["world_map", {"ko": "지도", "en": "Map"}, "M"],
	["dungeon_prep", {"ko": "원정 준비", "en": "Expedition"}, "P"],
	["death_ledger", {"ko": "사망 기록부", "en": "Ledger"}, "L"],
	["ui_cancel", {"ko": "메뉴", "en": "Menu"}, "Esc"],
]
const MOON_ICON := preload("res://ui/icons/moon.png")

@onready var wood_label: Label = %WoodLabel
@onready var stone_label: Label = %StoneLabel
@onready var food_label: Label = %FoodLabel
@onready var meal_label: Label = %MealLabel
@onready var daytime_label: Label = %DayTimeLabel
@onready var day_progress_bar: ProgressBar = %DayProgressBar
@onready var interact_label: Label = %InteractLabel
@onready var build_label: Label = %BuildLabel
@onready var feedback_label: Label = %FeedbackLabel
@onready var food_warning_label: Label = %FoodWarningLabel
@onready var _compat_wood_label: Label = $WoodLabel
@onready var _compat_stone_label: Label = $StoneLabel
@onready var _compat_food_label: Label = $FoodLabel
@onready var _compat_meal_label: Label = $MealLabel
@onready var _compat_daytime_label: Label = $DayTimeLabel
@onready var threat_label: Label = %ThreatLabel
@onready var threat_direction_label: Label = %ThreatDirectionLabel
@onready var threat_gauge: ProgressBar = %ThreatGauge
@onready var wave_label: Label = %WaveLabel

var _feedback_timer: SceneTreeTimer = null
var _current_workplace: Node = null
var _current_interactable: Node = null
var _daytime_timer: SceneTreeTimer = null

const DAYTIME_REFRESH_INTERVAL := 0.25
const BUILD_TYPE_HINTS := {
	"lumberyard": "Lumberyard - Wood 10",
	"quarry": "Quarry (needs Stone Deposit) - Wood 10",
	"wall": "Wall (16px segment) - Wood 2",
	"gate": "Gate (48px corridor) - Wood 5",
}
## TASK-018-3: shortage/raw-fallback 경고 색. 부족은 선명한 빨강(명확한 경고),
## raw ingredient 소비는 호박색(비효율 소비 안내)으로 구분한다.
const SHORTAGE_WARN_COLOR := Color(1.0, 0.42, 0.35)
const RAW_WARN_COLOR := Color(1.0, 0.72, 0.3)
const THREAT_ALERT_COLOR := Color(0.96, 0.42, 0.36, 1.0)
const THREAT_NORMAL_COLOR := Color(0.78, 0.82, 0.85, 1.0)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# TASK-CTRL-001-4: Player proximity prompt 대신 마우스 선택(WorldSelection) 기반
	# interaction prompt로 전환. 선택된 건물/시설의 prompt를 표시한다.
	var selection := get_tree().get_first_node_in_group("world_selection")
	if selection != null and selection.has_signal("selection_changed"):
		selection.selection_changed.connect(_on_interactable_changed)
	VillageResources.changed.connect(_on_resources_changed)
	_on_resources_changed("wood", VillageResources.get_amount("wood"))
	_on_resources_changed("stone", VillageResources.get_amount("stone"))
	_on_resources_changed("gold", VillageResources.get_amount("gold"))
	_refresh_food_labels()
	_build_bottom_tabs()
	# TASK-018-3: 인구 소비 tick 결과로 Food shortage / raw fallback 경고를 갱신.
	var pc := get_tree().root.get_node_or_null("PopulationConsumption")
	if pc != null and pc.has_signal("consumption_tick"):
		pc.consumption_tick.connect(_on_consumption_tick)
		if pc.has_method("get_last_tick"):
			_update_food_warning(pc.get_last_tick())
	GameTime.phase_changed.connect(_on_phase_changed)
	_refresh_daytime()
	ThreatSystem.threat_changed.connect(_on_threat_changed)
	WaveManager.schedule_changed.connect(_on_wave_schedule_changed)
	WaveManager.wave_triggered.connect(_on_wave_triggered)
	GameSettings.language_changed.connect(_on_language_changed)
	_refresh_threat()
	_schedule_daytime_refresh()
	_on_interactable_changed(null)
	var placement: Node = get_tree().get_first_node_in_group("building_placement")
	if placement:
		placement.mode_changed.connect(_on_placement_mode_changed)
		placement.feedback.connect(_on_placement_feedback)
		placement.building_type_changed.connect(_on_building_type_changed)
		_on_placement_mode_changed(placement._active)
		_on_building_type_changed(placement._building_type)
	_on_language_changed(GameSettings.locale)
	if has_node("TacticalCommandUI3D"):
		var command_hud := Control.new()
		command_hud.set_script(preload("res://scripts/pc_command_hud_3d.gd"))
		add_child.call_deferred(command_hud)


## 아래쪽 탭 바 버튼을 (다시) 만든다. 2D HUD에는 BottomBar가 없으므로 있을 때만.
func _build_bottom_tabs() -> void:
	var tabs := get_node_or_null("BottomBar/Tabs") as HBoxContainer
	if tabs == null:
		return
	for c in tabs.get_children():
		c.queue_free()
	for tab in BOTTOM_TABS:
		var b := Button.new()
		b.text = "%s  %s" % [tab[1].get(GameSettings.locale, tab[1]["en"]), tab[2]]
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(120, 24)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 13)
		b.pressed.connect(_send_action.bind(String(tab[0])))
		tabs.add_child(b)
	if has_node("CommandHUD"):
		$CommandHUD._build_navigation()


func _send_action(action: String) -> void:
	for pressed in [true, false]:
		var ev := InputEventAction.new()
		ev.action = action
		ev.pressed = pressed
		Input.parse_input_event(ev)


func _on_language_changed(_locale: String) -> void:
	_build_bottom_tabs()
	_on_resources_changed("gold", VillageResources.get_amount("gold"))
	_on_resources_changed("wood", VillageResources.get_amount("wood"))
	_on_resources_changed("stone", VillageResources.get_amount("stone"))
	_refresh_food_labels()
	_refresh_daytime()
	_refresh_threat()
	if _current_interactable != null:
		_refresh_interact_label()
	var placement: Node = get_tree().get_first_node_in_group("building_placement")
	if placement != null:
		_on_building_type_changed(placement._building_type)


func _on_resources_changed(resource_id: String, _amount: int) -> void:
	if resource_id == "wood":
		wood_label.text = "%s: %d" % [GameSettings.text("wood"), VillageResources.get_amount("wood")]
		_compat_wood_label.text = wood_label.text
	elif resource_id == "stone":
		stone_label.text = "%s: %d" % [GameSettings.text("stone"), VillageResources.get_amount("stone")]
		_compat_stone_label.text = stone_label.text
	elif resource_id == "gold":
		var gold_label := get_node_or_null("%GoldLabel") as Label
		if gold_label != null:
			gold_label.text = "%s: %d" % ["골드" if GameSettings.locale == "ko" else "Gold",
				VillageResources.get_amount("gold")]
	elif _is_food_resource(resource_id):
		_refresh_food_labels()


## TASK-018-3: Food 총재고(FOOD_DEFS 전체 합)를 HUD에 표시한다.
func _food_total() -> int:
	var total := 0
	for food_id in VillageResources.FOOD_DEFS.keys():
		total += VillageResources.get_food(str(food_id))
	for raw_id in CookingRecipes.RAW_EFFICIENCY.keys():
		total += VillageResources.get_amount(str(raw_id))
	return total


func _is_food_resource(resource_id: String) -> bool:
	if VillageResources.is_food(resource_id):
		return true
	if CookingRecipes.get_raw_efficiency(resource_id) > 0.0:
		return true
	for recipe_id in CookingRecipes.get_all_recipe_ids():
		var recipe := CookingRecipes.get_recipe(recipe_id)
		if recipe != null and str(recipe.output) == resource_id:
			return true
	return false


func _meal_total() -> int:
	var total := 0
	for recipe_id in CookingRecipes.get_all_recipe_ids():
		var recipe := CookingRecipes.get_recipe(recipe_id)
		if recipe != null:
			total += VillageResources.get_amount(str(recipe.output))
	return total


func _refresh_food_labels() -> void:
	food_label.text = "%s: %d" % [GameSettings.text("food"), _food_total()]
	meal_label.text = "%s: %d" % [GameSettings.text("meal"), _meal_total()]
	_compat_food_label.text = food_label.text
	_compat_meal_label.text = meal_label.text


## TASK-018-3: 소비 tick 결과를 Food 경고 라벨에 반영한다.
## SHORTAGE → 붉은 경고(부족량 표기), RAW_FALLBACK → 호박색(비효율 raw 소비 안내),
## OK → 숨김. Label(mouse_filter IGNORE)이라 월드 입력을 차단하지 않는다.
func _on_consumption_tick(result: Dictionary) -> void:
	_update_food_warning(result)


func _update_food_warning(result: Dictionary) -> void:
	var pc := get_tree().root.get_node_or_null("PopulationConsumption")
	if pc == null or result.is_empty():
		food_warning_label.visible = false
		return
	var state := int(result.get("state", pc.TickState.OK))
	if state == pc.TickState.SHORTAGE:
		food_warning_label.text = ("식량 부족: 오늘 -%d" if GameSettings.locale == "ko" else "Food Shortage: -%d today") \
				% int(result.get("shortage", 0))
		food_warning_label.add_theme_color_override("font_color", SHORTAGE_WARN_COLOR)
		food_warning_label.visible = true
	elif state == pc.TickState.RAW_FALLBACK:
		food_warning_label.text = ("날재료로 버팀: %d (효율 낮음)" if GameSettings.locale == "ko" else "Raw ingredients eaten: %d (low efficiency)") \
				% int(result.get("consumed_raw", 0))
		food_warning_label.add_theme_color_override("font_color", RAW_WARN_COLOR)
		food_warning_label.visible = true
	else:
		food_warning_label.visible = false


func _on_phase_changed(_phase: int, _day_number: int) -> void:
	_refresh_daytime()
	_refresh_threat()


func _schedule_daytime_refresh() -> void:
	_daytime_timer = get_tree().create_timer(DAYTIME_REFRESH_INTERVAL)
	_daytime_timer.timeout.connect(_on_daytime_refresh_timeout)


func _on_daytime_refresh_timeout() -> void:
	if not is_inside_tree():
		return
	_refresh_daytime()
	_refresh_threat()
	_schedule_daytime_refresh()


func _refresh_daytime() -> void:
	var phase_key := "night" if GameTime.get_phase() == GameTime.Phase.NIGHT else "day"
	daytime_label.text = "%s %d  %d%%" % [
		GameSettings.text(phase_key),
		GameTime.get_day_number(),
		int(GameTime.get_phase_progress() * 100.0),
	]
	_compat_daytime_label.text = daytime_label.text
	day_progress_bar.value = GameTime.get_phase_progress() * 100.0
	# 3D HUD 상단 바의 해/달 아이콘(2D hud.tscn에는 없으므로 있을 때만).
	var day_icon := get_node_or_null("StatusPanel/DayIcon") as TextureRect
	if day_icon != null:
		day_icon.texture = MOON_ICON if phase_key == "night" else SUN_ICON


func _on_threat_changed(_current: float, _max_threat: float) -> void:
	_refresh_threat()


func _on_wave_schedule_changed(_nights_until_wave: int, _wave_index: int) -> void:
	_refresh_threat()


func _on_wave_triggered(_wave_index: int, _night_number: int) -> void:
	_refresh_threat()


func _refresh_threat() -> void:
	var ratio: float = ThreatSystem.get_ratio()
	threat_gauge.max_value = 100.0
	threat_gauge.value = ratio * 100.0
	threat_label.text = "%s %d%%" % [GameSettings.text("threat"), int(ratio * 100.0)]
	var growing := ThreatSystem.is_auto_growing() and GameTime.get_time_scale() > 0.0
	threat_direction_label.text = "!" if ratio >= 1.0 else ("▲" if growing else "")
	var nights: int = WaveManager.get_nights_until_wave()
	var forced := ratio >= WaveManager.wave_threshold_ratio
	if GameTime.get_phase() == GameTime.Phase.NIGHT and WaveManager.is_wave_night():
		wave_label.text = GameSettings.text("wave_now")
		_set_wave_alert(true)
	elif forced or nights <= 0:
		wave_label.text = GameSettings.text("wave_next")
		_set_wave_alert(true)
	elif nights == 1:
		wave_label.text = GameSettings.text("wave_one")
		_set_wave_alert(false)
	else:
		wave_label.text = GameSettings.text("wave_many", [nights])
		_set_wave_alert(false)


func _set_wave_alert(alert: bool) -> void:
	wave_label.add_theme_color_override("font_color",
		THREAT_ALERT_COLOR if alert else THREAT_NORMAL_COLOR)


func _on_interactable_changed(interactable: Node) -> void:
	_disconnect_workplace()
	_current_interactable = interactable
	if interactable:
		interact_label.text = ("클릭 - %s" if GameSettings.locale == "ko" else "Click - %s") % interactable.prompt
		interact_label.visible = true
		var workplace: Node = null
		if interactable.has_method("get_lumberyard"):
			workplace = interactable.get_lumberyard()
		elif interactable.has_method("get_quarry"):
			workplace = interactable.get_quarry()
		if is_instance_valid(workplace) and workplace.has_signal("workers_changed") \
				and not workplace.workers_changed.is_connected(_refresh_interact_label):
			_current_workplace = workplace
			workplace.workers_changed.connect(_refresh_interact_label)
	else:
		interact_label.visible = false


func _disconnect_workplace() -> void:
	if is_instance_valid(_current_workplace) \
			and _current_workplace.workers_changed.is_connected(_refresh_interact_label):
		_current_workplace.workers_changed.disconnect(_refresh_interact_label)
	_current_workplace = null


func _refresh_interact_label(_filled: int = 0, _capacity: int = 0) -> void:
	if not is_instance_valid(_current_interactable):
		return
	interact_label.text = ("클릭 - %s" if GameSettings.locale == "ko" else "Click - %s") % _current_interactable.prompt


func _on_placement_mode_changed(active: bool) -> void:
	build_label.visible = active
	feedback_label.visible = false


func _on_building_type_changed(building_type: String) -> void:
	build_label.text = "%s\n%s" % [_localized_building_hint(building_type),
		GameSettings.text("build_help")]


func _localized_building_hint(building_type: String) -> String:
	if GameSettings.locale != "ko":
		return BUILD_TYPE_HINTS.get(building_type, building_type)
	var hints := {
		"lumberyard": "벌목장 - 무료", "quarry": "채석장 (석재 매장지 필요) - 무료",
		"wall": "성벽 - 무료", "gate": "성문 - 무료", "farm": "농장 - 무료"}
	return hints.get(building_type, building_type)


func _on_placement_feedback(text: String) -> void:
	feedback_label.text = text
	feedback_label.visible = true
	if _feedback_timer:
		_feedback_timer.timeout.disconnect(_hide_feedback)
	_feedback_timer = get_tree().create_timer(2.0)
	_feedback_timer.timeout.connect(_hide_feedback)


func _hide_feedback() -> void:
	feedback_label.visible = false
