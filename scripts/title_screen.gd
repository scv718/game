extends Control

const GAME_SCENE := "res://scenes/main_3d.tscn"
const DESIGN := preload("res://scripts/command_theme.gd")

@onready var menu: VBoxContainer = %MainMenu
@onready var slots: VBoxContainer = %LoadMenu
@onready var options: CanvasLayer = $OptionsMenu
@onready var status: Label = %Status

var _message := ""


func _ready() -> void:
	get_tree().paused = true
	_apply_design()
	var audio := get_node_or_null("/root/AudioManager")
	if audio != null and not SaveGame3D.has_pending_load():
		audio.play_title_music(self)
		for button: BaseButton in find_children("*", "BaseButton", true, false):
			button.pressed.connect(audio.play_ui_click)
	%NewGame.pressed.connect(_enter_game)
	%LoadGame.pressed.connect(_show_slots)
	%Options.pressed.connect(_show_options)
	%Quit.pressed.connect(func(): get_tree().quit())
	%Manual.pressed.connect(_load_slot.bind("manual"))
	%Auto.pressed.connect(_load_slot.bind("auto"))
	%Back.pressed.connect(_show_menu)
	options.closed.connect(_close_options)
	GameSettings.language_changed.connect(_refresh_text)
	_refresh_text()
	%NewGame.grab_focus()
	if SaveGame3D.has_pending_load():
		_enter_game.call_deferred()


func _unhandled_input(event: InputEvent) -> void:
	if slots.visible and event.is_action_pressed("ui_cancel"):
		_show_menu()
		get_viewport().set_input_as_handled()


func _show_slots() -> void:
	SoundBank.play(self, "ui_open")
	_message = ""
	_refresh_text()
	menu.hide()
	slots.show()
	if not %Manual.disabled:
		%Manual.grab_focus()
	elif not %Auto.disabled:
		%Auto.grab_focus()
	else:
		%Back.grab_focus()


func _show_menu() -> void:
	SoundBank.play(self, "ui_close")
	_message = ""
	_refresh_text()
	slots.hide()
	menu.show()
	%LoadGame.grab_focus()


func _show_options() -> void:
	SoundBank.play(self, "ui_open")
	menu.hide()
	options.open()


func _close_options() -> void:
	SoundBank.play(self, "ui_close")
	menu.show()
	%Options.grab_focus()


func _load_slot(slot: String) -> void:
	if SaveGame3D.queue_load(slot):
		_enter_game()
	else:
		SoundBank.play(self, "ui_error")
		_message = "save"
		_refresh_text()


func _enter_game() -> void:
	var tree := get_tree()
	var result := tree.change_scene_to_file(GAME_SCENE)
	if result == OK:
		tree.paused = false
	else:
		SaveGame3D.take_pending_load()
		_message = "scene"
		_refresh_text()


func _refresh_text(_locale: String = "") -> void:
	%Title.text = _text("황혼의 성채", "Twilight Citadel")
	%NewGame.text = _text("새 게임", "New Game")
	%LoadGame.text = _text("불러오기", "Load Game")
	%Options.text = GameSettings.text("options")
	%Quit.text = _text("게임 종료", "Quit Game")
	%Back.text = _text("뒤로", "Back")
	%SlotHeading.text = %LoadGame.text
	_update_slot(%Manual, "manual", _text("수동 저장", "Manual Save"))
	_update_slot(%Auto, "auto", _text("아침 자동 저장", "Morning Autosave"))
	match _message:
		"save":
			status.text = _text("저장 파일을 불러올 수 없습니다.", "Could not open the save.")
		"scene":
			status.text = _text("게임을 시작할 수 없습니다.", "Could not start the game.")
		_:
			status.text = ""
	status.visible = not status.text.is_empty()


func _update_slot(button: Button, slot: String, label: String) -> void:
	var info := SaveGame3D.slot_info(slot)
	button.disabled = info.get("old", true)
	if info.is_empty():
		button.text = "%s  ·  %s" % [label, _text("저장 없음", "Empty")]
		button.tooltip_text = ""
	else:
		button.text = "%s  ·  %s" % [label, _text(SaveGame3D.OLD_SAVE, "Old town save, cannot open") if info.old else _text("%d일차", "Day %d") % int(info.day)]
		button.tooltip_text = str(info.saved_at)


func _text(ko: String, en: String) -> String:
	return ko if GameSettings.locale == "ko" else en


## 2026-12-03 UI v0.2(docs/design/screens/21_title_settings): 공통 토큰. 제목은 기본 글자색, 짧은 강조선,
## 버튼은 왼쪽 정렬 1px 테두리(새 게임만 강조 테두리). 배경 그림·메뉴 순서·동작은 그대로.
func _apply_design() -> void:
	theme = DESIGN.create()
	%Title.add_theme_color_override("font_color", DESIGN.TEXT)
	%Title.add_theme_font_size_override("font_size", 40)
	$Content/Rule.color = DESIGN.ACCENT
	status.add_theme_color_override("font_color", DESIGN.BAD)
	for button in find_children("*", "Button", true, false):
		if not $Content.is_ancestor_of(button):
			continue
		var primary: bool = button.name == "NewGame"
		var normal := DESIGN.box(Color(DESIGN.PANEL, 0.94), DESIGN.ACCENT if primary else DESIGN.EDGE, 12)
		var hover := DESIGN.box(Color("564330"), DESIGN.ACCENT, 12)
		var focus := DESIGN.box(Color.TRANSPARENT, DESIGN.ACCENT, 12)
		var disabled := DESIGN.box(Color(DESIGN.PANEL, 0.6), Color(DESIGN.EDGE, 0.4), 12)
		button.add_theme_stylebox_override("normal", normal)
		button.add_theme_stylebox_override("hover", hover)
		button.add_theme_stylebox_override("pressed", hover)
		button.add_theme_stylebox_override("focus", focus)
		button.add_theme_stylebox_override("disabled", disabled)
		button.add_theme_font_size_override("font_size", 16)
		button.add_theme_color_override("font_color", DESIGN.TEXT)
		button.add_theme_color_override("font_hover_color", DESIGN.TEXT)
		button.add_theme_color_override("font_focus_color", DESIGN.TEXT)
		button.add_theme_color_override("font_disabled_color", DESIGN.DISABLED_TEXT)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.custom_minimum_size.y = 44
