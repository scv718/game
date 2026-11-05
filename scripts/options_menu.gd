extends CanvasLayer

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


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("blocks_world_input")
	visible = false
	speed_slider.value_changed.connect(_on_speed_changed)
	language_select.item_selected.connect(_on_language_selected)
	resume_button.pressed.connect(close)
	_build_game_speed()
	GameTime.time_scale_changed.connect(func(_scale: float): _refresh_game_speed())
	GameSettings.language_changed.connect(_refresh_text)
	_refresh_controls()
	_refresh_text()
	GameSettings.call_deferred("apply_to_current_scene")


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("ui_cancel"):
		return
	if visible:
		close()
		get_viewport().set_input_as_handled()
		return
	if _another_modal_is_open():
		return
	open()
	get_viewport().set_input_as_handled()


func open() -> void:
	_was_paused = get_tree().paused
	visible = true
	get_tree().paused = true
	_refresh_controls()
	resume_button.grab_focus()


func close() -> void:
	visible = false
	get_tree().paused = _was_paused or GameTime.get_time_scale() == GameTime.TIME_SCALE_PAUSE


func is_open() -> bool:
	return visible


func _another_modal_is_open() -> bool:
	for node in get_tree().get_nodes_in_group("world_map_overlay"):
		if node != self and node.has_method("is_open") and node.is_open():
			return true
	return false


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
var confine_check: CheckBox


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
	confine_check.text = "마우스가 게임 창 밖으로 나가지 않게 (Alt+Tab으로 벗어나기)"
	confine_check.focus_mode = Control.FOCUS_NONE
	confine_check.toggled.connect(func(on: bool): GameSettings.set_confine_mouse(on))
	column.add_child(confine_check)
	column.move_child(confine_check, index + 1)
	GameSettings.display_changed.connect(_refresh_display)
	_refresh_display()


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
	title_label.text = GameSettings.text("options")
	speed_label.text = GameSettings.text("camera_speed")
	language_label.text = GameSettings.text("language")
	controls_label.text = GameSettings.text("controls")
	resume_button.text = GameSettings.text("resume")
	language_select.set_item_text(0, GameSettings.text("korean"))
	language_select.set_item_text(1, GameSettings.text("english"))
	_refresh_speed_value(GameSettings.camera_speed_multiplier)


func _on_speed_changed(value: float) -> void:
	GameSettings.set_camera_speed(value)
	_refresh_speed_value(value)


func _refresh_speed_value(value: float) -> void:
	speed_value.text = "%d%%" % int(round(value * 100.0))


func _on_language_selected(index: int) -> void:
	GameSettings.set_language("ko" if index == 0 else "en")
