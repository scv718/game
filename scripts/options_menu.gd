extends CanvasLayer

const Kit := preload("res://scripts/window_kit.gd")

signal closed

@export var from_title := false

@onready var panel: Control = $Backdrop/Panel
@onready var title_label: Label = %TitleLabel
@onready var speed_label: Label = %SpeedLabel
@onready var speed_value: Label = %SpeedValue
@onready var speed_slider: HSlider = %SpeedSlider
@onready var language_label: Label = %LanguageLabel
@onready var language_select: OptionButton = %LanguageSelect
@onready var controls_label: Label = %ControlsLabel
@onready var resume_button: Button = %ResumeButton

var _was_paused := false
## 게임 속도(일시정지 / ×1 / ×2). 화면 HUD에서 옮겨 왔다. Space 키로도 일시정지를 토글한다(CommandHUD).
var speed_buttons: Array[Button] = []
const GAME_SPEEDS := [0.0, 1.0, 2.0]
var _page_buttons: Dictionary = {}
var _quit_button: Button
var _quit_prompt: CenterContainer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("blocks_world_input")
	add_to_group("options_menu")
	visible = false
	_apply_design()
	speed_slider.value_changed.connect(_on_speed_changed)
	language_select.item_selected.connect(_on_language_selected)
	resume_button.pressed.connect(close)
	if from_title:
		_build_display(resume_button.get_parent(), speed_slider.get_parent().get_index() + 1)
	else:
		_build_game_speed()
		_quit_button = Button.new()
		_quit_button.name = "QuitGame"
		_quit_button.pressed.connect(_ask_quit)
		resume_button.get_parent().add_child(_quit_button)
	_build_pages()
	get_viewport().size_changed.connect(_fit_options)
	panel.minimum_size_changed.connect(_fit_options, CONNECT_DEFERRED)   # 줄바꿈 글의 높이는 한 번 그린 뒤에 정해진다
	GameTime.time_scale_changed.connect(func(_scale: float): _refresh_game_speed())
	GameSettings.language_changed.connect(_refresh_text)
	_refresh_controls()
	_refresh_text()
	GameSettings.call_deferred("apply_to_current_scene")


# 시설 선택은 HUD가 키 처리 중에 해제한다. 같은 Esc가 뒤이어 옵션까지 열지 않게 한다.
func _unhandled_key_input(event: InputEvent) -> void:
	if from_title or visible or not event.is_action_pressed("ui_cancel"):
		return
	var hud := get_tree().get_first_node_in_group("command_hud_3d")
	if hud == null or not is_instance_valid(hud.selected_building) or _other_window() != hud.context_panel:
		return
	hud.close_context()
	var selection := get_tree().get_first_node_in_group("world_selection_3d")
	if selection != null:
		selection.clear_selection()
	get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("ui_cancel"):
		return
	if visible:
		close()
		get_viewport().set_input_as_handled()
		return
	if from_title:
		return
	if _close_other_window():
		get_viewport().set_input_as_handled()
		return
	open()
	get_viewport().set_input_as_handled()


func open() -> void:
	_was_paused = get_tree().paused
	visible = true
	get_tree().paused = true
	_refresh_controls()
	_refresh_save()
	_refresh_audio()
	_show_page("Display" if from_title else "Game")
	resume_button.grab_focus()


func _ask_quit() -> void:
	if _quit_prompt != null:
		return
	var ko := GameSettings.locale == "ko"
	_quit_prompt = CenterContainer.new()
	_quit_prompt.name = "QuitPrompt"
	_quit_prompt.theme = panel.theme
	$Backdrop.add_child(_quit_prompt)
	_quit_prompt.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var card := PanelContainer.new()
	card.theme_type_variation = "Board"
	_quit_prompt.add_child(card)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 16)
	card.add_child(content)
	var title := Label.new()
	title.text = "게임을 종료할까요?" if ko else "Quit the game?"
	title.theme_type_variation = "Title"
	content.add_child(title)
	var warning := Label.new()
	warning.text = "마지막 저장 이후의 진행 내용은 사라질 수 있습니다." if ko else "Progress since your last save may be lost."
	content.add_child(warning)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 12)
	content.add_child(actions)
	var cancel := Button.new()
	cancel.name = "CancelQuit"
	cancel.text = "취소" if ko else "Cancel"
	cancel.pressed.connect(close)
	actions.add_child(cancel)
	var confirm := Button.new()
	confirm.name = "ConfirmQuit"
	confirm.text = "종료" if ko else "Quit"
	confirm.theme_type_variation = "Primary"
	confirm.pressed.connect(get_tree().quit)
	actions.add_child(confirm)
	for button in [cancel, confirm]:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size = Vector2(150, 40)
	panel.hide()
	cancel.grab_focus()


func close() -> void:
	if _quit_prompt != null:
		_quit_prompt.hide()
		_quit_prompt.queue_free()
		_quit_prompt = null
		panel.show()
		_quit_button.grab_focus()
		return
	visible = false
	if _audio() != null and mute_check != null:
		_audio().save_volumes()
	get_tree().paused = _was_paused or GameTime.get_time_scale() == GameTime.TIME_SCALE_PAUSE
	closed.emit()


func is_open() -> bool:
	return visible


func _other_window() -> Node:
	for group_name in ["kingdom_letters_ui", "merc_detail_window", "world_map_overlay", "dungeon_preparation_ui", "expedition_ui", "care_ui", "death_ledger_view", "recruitment_ui", "inn_roster_ui", "village_supply_ui", "night_prep_ui"]:
		for node in get_tree().get_nodes_in_group(group_name):
			if node is Control and node.is_visible_in_tree():
				return node
			# 왕국 서신이나 치료소처럼 CanvasLayer 자체를 숨기지 않는 창도 있다.
			if node is CanvasLayer and node.has_method("is_open") and node.is_open():
				return node
	var hud := get_tree().get_first_node_in_group("command_hud_3d")
	if hud != null and is_instance_valid(hud.squad_window) and hud.squad_window.is_visible_in_tree():
		return hud.squad_window
	var placement := get_tree().get_first_node_in_group("building_placement_3d")
	if placement != null and placement.is_catalog_open():
		return placement
	var field := get_tree().get_first_node_in_group("field_huds")
	if field != null and field.has_open_popup():
		return field
	if hud != null and is_instance_valid(hud.context_panel) and hud.context_panel.is_visible_in_tree():
		return hud.context_panel
	return null


func _close_other_window() -> bool:
	var window := _other_window()
	if window == null:
		return false
	var hud := get_tree().get_first_node_in_group("command_hud_3d")
	if hud != null and window == hud.squad_window:
		hud.toggle_squad_window()
	elif hud != null and window == hud.context_panel:
		hud.close_context()
	elif window.is_in_group("building_placement_3d"):
		window._toggle_catalog()
	else:
		window.close()
	return true


func _build_pages() -> void:
	var column := resume_button.get_parent() as VBoxContainer
	column.add_theme_constant_override("separation", 10)
	var tabs := HBoxContainer.new()
	tabs.name = "OptionsTabs"
	column.add_child(tabs)
	column.move_child(tabs, title_label.get_index() + 1)
	for id in ["Game", "Display", "Audio"]:
		if (id == "Game" and from_title) or (id == "Audio" and mute_check == null):
			continue
		var tab := Button.new()
		tab.name = "Options_" + id
		tab.toggle_mode = true
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.pressed.connect(_show_page.bind(id))
		tabs.add_child(tab)
		_page_buttons[id] = tab
	controls_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if is_instance_valid(save_status):
		save_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_show_page("Display" if from_title else "Game")


func _show_page(id: String) -> void:
	for key in _page_buttons:
		_page_buttons[key].set_pressed_no_signal(key == id)
	var column := resume_button.get_parent()
	for row in column.get_children():
		var key := str(row.name)
		if key in ["GameSpeedRow", "SaveRow", "SaveStatus", "QuitGame"]:
			row.visible = id == "Game"
		elif key in ["DisplayRow", "FieldHUDScale", "ConfineMouse", "LanguageRow", "SpeedRow"]:
			row.visible = id == "Display"
		elif key == "MuteAll" or key.begins_with("Volume_"):
			row.visible = id == "Audio"
		elif key == "ToggleBattleDetail":
			row.visible = id == "Display" and _battle_view != null and _battle_view.battle_detail_available()
			if row.visible:
				row.set_pressed_no_signal(_battle_view.is_battle_detailed())
	controls_label.visible = id == ("Display" if from_title else "Game")
	_fit_options()


func _fit_options() -> void:
	if not is_node_ready() or not visible:
		return
	var view := get_viewport().get_visible_rect().size
	var k := Kit.scale_for(view)
	panel.theme = Kit.theme(Kit.ROOM, k)
	panel.add_theme_stylebox_override("panel", panel.theme.get_stylebox("panel", "Board"))
	var column := resume_button.get_parent() as VBoxContainer
	column.add_theme_constant_override("separation", roundi(11 * k))
	for side in ["left", "top", "right", "bottom"]:
		column.get_parent().add_theme_constant_override("margin_" + side, roundi(10 * k))
	for row in column.get_children():
		if row is HBoxContainer and row.name != "OptionsTabs":
			row.add_theme_constant_override("separation", roundi(8 * k))
			(row.get_child(0) as Control).custom_minimum_size.x = 110 * k
	for button in [resume_button, _quit_button]:
		if button != null:
			button.custom_minimum_size.y = 44 * k
	panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	panel.custom_minimum_size = Vector2(620, 0) * k
	panel.size = Vector2(620, 420) * k
	panel.position = Vector2((view.x - panel.size.x) * 0.5, maxf(8.0, (view.y - maxf(panel.size.y, panel.get_combined_minimum_size().y)) * 0.42)).round()


func _build_game_speed() -> void:
	var row := HBoxContainer.new()
	row.name = "GameSpeedRow"
	row.add_theme_constant_override("separation", 8)
	var label := Label.new()
	label.text = "게임 속도"
	label.custom_minimum_size.x = 120
	row.add_child(label)
	for value in GAME_SPEEDS:
		var button := Button.new()
		button.text = "일시정지" if value == 0.0 else "×%d" % int(value)
		button.toggle_mode = true
		button.focus_mode = Control.FOCUS_NONE
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(_set_game_speed.bind(value))
		row.add_child(button)
		speed_buttons.append(button)
	var column := resume_button.get_parent()
	column.add_child(row)
	column.move_child(row, speed_slider.get_parent().get_index())
	_refresh_game_speed()
	_build_display(column, row.get_index() + 1)


## 화면 모드(창 / 전체화면)와 마우스 가두기. F11 · Alt+Enter로도 전환된다.
var display_buttons: Array[Button] = []
const FieldScale := preload("res://ui/field_hud/preference.gd")
var _scale_row: HBoxContainer
var confine_check: CheckBox
var _battle_view: Node
var _detail_check: CheckBox


func _build_display(column: Node, index: int) -> void:
	var row := HBoxContainer.new()
	row.name = "DisplayRow"
	row.add_theme_constant_override("separation", 8)
	var label := Label.new()
	label.text = "화면"
	label.custom_minimum_size.x = 120
	row.add_child(label)
	for full in [false, true]:
		var button := Button.new()
		button.text = "전체화면 (F11)" if full else "창모드"
		button.toggle_mode = true
		button.focus_mode = Control.FOCUS_NONE
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(_set_fullscreen.bind(full))
		row.add_child(button)
		display_buttons.append(button)
	column.add_child(row)
	column.move_child(row, index)
	confine_check = CheckBox.new()
	confine_check.name = "ConfineMouse"
	confine_check.text = "마우스를 게임 창에 가두기  (Alt+Tab으로 해제)"
	confine_check.focus_mode = Control.FOCUS_NONE
	confine_check.toggled.connect(func(on: bool): GameSettings.set_confine_mouse(on))
	column.add_child(confine_check)
	column.move_child(confine_check, index + 1)
	GameSettings.display_changed.connect(_refresh_display)
	_refresh_display()
	_scale_row = FieldScale.add_row(column, index + 2)
	var next := index + 3
	if not from_title:
		_battle_view = get_node_or_null("../VillageOverview3D")
		if _battle_view != null:
			_detail_check = CheckBox.new()
			_detail_check.name = "ToggleBattleDetail"
			_detail_check.focus_mode = Control.FOCUS_NONE
			_detail_check.toggled.connect(_battle_view.set_battle_detail)
			column.add_child(_detail_check)
			column.move_child(_detail_check, next)
			next += 1
	next = _build_audio(column, next)
	if not from_title:
		_build_save(column, next)


## 2026-11-21 소리: 전체 끄기 + 전체·음악·효과음·환경음 크기(0~100%). AudioManager가 user://audio_settings.cfg에 저장한다.
## 효과음 슬라이더는 SFX와 UI 버스를 함께 움직인다.
const AUDIO_ROWS := [["Master", "전체 음량"], ["Music", "음악"], ["SFX", "효과음"], ["Ambient", "환경음"]]
var mute_check: CheckBox
var volume_sliders := {}
var volume_values := {}


func _audio() -> Node:
	return get_node_or_null("/root/AudioManager")


func _build_audio(column: Node, index: int) -> int:
	var audio := _audio()
	if audio == null:
		return index
	mute_check = CheckBox.new()
	mute_check.name = "MuteAll"
	mute_check.text = "소리 끄기"
	mute_check.focus_mode = Control.FOCUS_NONE
	mute_check.toggled.connect(func(on: bool):
		audio.set_muted(on)
		_refresh_audio())
	column.add_child(mute_check)
	column.move_child(mute_check, index)
	index += 1
	for row_def in AUDIO_ROWS:
		var bus: String = row_def[0]
		var row := HBoxContainer.new()
		row.name = "Volume_%s" % bus
		row.add_theme_constant_override("separation", 8)
		var label := Label.new()
		label.text = row_def[1]
		label.custom_minimum_size.x = 120
		row.add_child(label)
		var slider := HSlider.new()
		slider.name = "Slider"
		slider.min_value = 0
		slider.max_value = 100
		slider.step = 5
		slider.focus_mode = Control.FOCUS_NONE
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slider.value_changed.connect(_on_volume_changed.bind(bus))
		slider.drag_ended.connect(func(_changed: bool): audio.save_volumes())
		row.add_child(slider)
		var value := Label.new()
		value.custom_minimum_size.x = 48
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(value)
		column.add_child(row)
		column.move_child(row, index)
		index += 1
		volume_sliders[bus] = slider
		volume_values[bus] = value
	_refresh_audio()
	return index


func _on_volume_changed(value: float, bus: String) -> void:
	var audio := _audio()
	if audio == null:
		return
	audio.set_volume_linear(bus, value / 100.0)
	if bus == "SFX":
		audio.set_volume_linear("UI", value / 100.0)
	volume_values[bus].text = "%d%%" % int(value)


## 슬라이더를 끌다 놓지 않고 클릭·키로 바꾼 경우에도 저장되도록 메뉴를 닫을 때 한 번 더 저장한다.
func _refresh_audio() -> void:
	var audio := _audio()
	if audio == null or mute_check == null:
		return
	var muted: bool = audio.is_muted()
	mute_check.set_pressed_no_signal(muted)
	for bus in volume_sliders:
		var v := int(round(clampf(audio.get_volume_linear(bus), 0.0, 1.0) * 100.0))
		volume_sliders[bus].set_value_no_signal(v)
		volume_sliders[bus].editable = not muted
		volume_values[bus].text = "꺼짐" if muted else "%d%%" % v


## 저장/불러오기. 저장은 낮에만, 불러오기는 게임을 다시 띄워 저장 시점으로 돌아간다.
var save_button: Button
var load_buttons := {}
var save_status: Label


func _build_save(column: Node, index: int) -> void:
	var row := HBoxContainer.new()
	row.name = "SaveRow"
	row.add_theme_constant_override("separation", 8)
	var label := Label.new()
	label.text = "저장"
	label.custom_minimum_size.x = 120
	row.add_child(label)
	save_button = Button.new()
	save_button.text = "지금 저장"
	save_button.focus_mode = Control.FOCUS_NONE
	save_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save_button.pressed.connect(_on_save_pressed)
	row.add_child(save_button)
	for slot in ["manual", "auto"]:
		var button := Button.new()
		button.focus_mode = Control.FOCUS_NONE
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(_on_load_pressed.bind(slot))
		row.add_child(button)
		load_buttons[slot] = button
	column.add_child(row)
	column.move_child(row, index)
	save_status = Label.new()
	save_status.name = "SaveStatus"
	save_status.theme_type_variation = "Small"
	column.add_child(save_status)
	column.move_child(save_status, index + 1)
	_refresh_save()


func _save_service() -> Node:
	return get_tree().get_first_node_in_group("save_game_3d")


func _on_save_pressed() -> void:
	var service := _save_service()
	if service == null:
		return
	if service.save_slot("manual"):
		save_status.text = "저장했습니다 · %d일차" % GameTime.get_day_number()
	else:
		save_status.text = service.last_error
	_refresh_save(false)


func _on_load_pressed(slot: String) -> void:
	var service := _save_service()
	if service == null or not SaveGame3D.has_slot(slot):
		return
	save_status.text = "불러오는 중… 게임을 다시 시작합니다"
	if not service.request_load(slot):
		save_status.text = "저장 파일을 불러올 수 없습니다"
		_refresh_save(false)


func _refresh_save(update_status := true) -> void:
	if save_button == null:
		return
	var service := _save_service()
	var reason: String = service.save_block_reason() if service != null else "저장 기능을 찾을 수 없습니다"
	save_button.disabled = reason != ""
	save_button.tooltip_text = reason
	for slot in load_buttons:
		var info := SaveGame3D.slot_info(slot)
		var slot_name := "수동 저장" if slot == "manual" else "아침 자동 저장"
		var button: Button = load_buttons[slot]
		button.disabled = info.get("old", true) or service == null
		button.text = "%s 불러오기 · %d일차" % [slot_name, int(info.day)] if not info.is_empty() else "%s 없음" % slot_name
		if info.get("old", false):
			button.text = "%s · %s" % [slot_name, SaveGame3D.OLD_SAVE]
		button.tooltip_text = "저장 시각 %s · 지금 진행은 사라집니다" % info.saved_at if not info.is_empty() else ""
	if update_status:
		save_status.text = "낮에 저장할 수 있습니다. 매일 아침 자동으로 저장합니다." if reason == "" else reason


func _set_fullscreen(full: bool) -> void:
	GameSettings.set_fullscreen(full)
	_refresh_display()


func _refresh_display() -> void:
	for i in display_buttons.size():
		display_buttons[i].set_pressed_no_signal(GameSettings.fullscreen == (i == 1))
	if confine_check != null:
		confine_check.set_pressed_no_signal(GameSettings.confine_mouse)


func _set_game_speed(value: float) -> void:
	GameTime.set_time_scale(value)
	# 메뉴를 닫을 때 고른 속도를 따른다(메뉴가 걸어 둔 정지는 되살리지 않는다).
	_was_paused = false
	if visible:
		get_tree().paused = true
	_refresh_game_speed()


func _refresh_game_speed() -> void:
	for i in speed_buttons.size():
		speed_buttons[i].set_pressed_no_signal(is_equal_approx(GameTime.get_time_scale(), GAME_SPEEDS[i]))


func _refresh_controls() -> void:
	_refresh_game_speed()
	speed_slider.set_value_no_signal(GameSettings.camera_speed_multiplier)
	language_select.select(0 if GameSettings.locale == "ko" else 1)
	_refresh_speed_value(GameSettings.camera_speed_multiplier)


func _refresh_text(_locale: String = "") -> void:
	FieldScale.localize(_scale_row, GameSettings.locale == "ko")
	var tab_names := {"Game": "게임", "Display": "화면 및 조작", "Audio": "소리"}
	for key in _page_buttons:
		_page_buttons[key].text = tab_names[key] if GameSettings.locale == "ko" else key
	if _detail_check != null:
		_detail_check.text = "이번 전투에서 지형과 건물 상세 표시" if GameSettings.locale == "ko" else "Detailed terrain and buildings for this battle"
	title_label.text = GameSettings.text("options")
	speed_label.text = GameSettings.text("camera_speed")
	language_label.text = GameSettings.text("language")
	controls_label.text = GameSettings.text("controls")
	resume_button.text = GameSettings.text("resume")
	if from_title:
		resume_button.text = "뒤로" if GameSettings.locale == "ko" else "Back"
	else:
		_quit_button.text = "게임 종료" if GameSettings.locale == "ko" else "Quit Game"
	language_select.set_item_text(0, GameSettings.text("korean"))
	language_select.set_item_text(1, GameSettings.text("english"))
	_refresh_speed_value(GameSettings.camera_speed_multiplier)
	_fit_options.call_deferred()


func _on_speed_changed(value: float) -> void:
	GameSettings.set_camera_speed(value)
	_refresh_speed_value(value)


func _refresh_speed_value(value: float) -> void:
	speed_value.text = "%d%%" % int(round(value * 100.0))


func _on_language_selected(index: int) -> void:
	GameSettings.set_language("ko" if index == 0 else "en")


func _apply_design() -> void:
	panel.set_meta("keep_style", true)
	panel.set_meta("own_theme", true)
	title_label.theme_type_variation = "Title"
	title_label.remove_theme_color_override("font_color")
	title_label.remove_theme_font_size_override("font_size")
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	controls_label.theme_type_variation = "Small"
	controls_label.remove_theme_color_override("font_color")
	controls_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	resume_button.theme_type_variation = "Primary"
