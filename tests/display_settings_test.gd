extends SceneTree

## 화면 설정: ESC 메뉴의 창모드/전체화면, 마우스 가두기 옵션과 저장, F11 전환.

var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
	print(("PASS: " if condition else "FAIL: ") + message)


func _run() -> void:
	var settings := root.get_node("GameSettings")
	var old_full: bool = settings.fullscreen
	var old_confine: bool = settings.confine_mouse
	root.get_node("GameTime").set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 20:
		await process_frame
	var menu := main.get_node("OptionsMenu")
	_check(menu.display_buttons.size() == 2, "ESC menu has windowed / fullscreen buttons")
	_check(menu.confine_check != null and menu.confine_check.text.contains("마우스"), "ESC menu has mouse confine option")

	settings.set_fullscreen(false)
	menu.display_buttons[1].emit_signal("pressed")
	_check(settings.fullscreen, "fullscreen button turns fullscreen on")
	_check(menu.display_buttons[1].button_pressed and not menu.display_buttons[0].button_pressed, "buttons show fullscreen selected")
	var cfg := ConfigFile.new()
	cfg.load(settings.SETTINGS_PATH)
	_check(cfg.get_value("display", "fullscreen", false) == true, "fullscreen choice is saved")

	var f11 := InputEventKey.new()
	f11.keycode = KEY_F11
	f11.pressed = true
	settings._input(f11)
	_check(not settings.fullscreen, "F11 toggles back to windowed")
	var alt_enter := InputEventKey.new()
	alt_enter.keycode = KEY_ENTER
	alt_enter.alt_pressed = true
	alt_enter.pressed = true
	settings._input(alt_enter)
	_check(settings.fullscreen, "Alt+Enter toggles fullscreen")
	settings.set_fullscreen(false)
	_check(menu.display_buttons[0].button_pressed, "menu follows hotkey changes")

	menu.confine_check.button_pressed = false
	_check(not settings.confine_mouse and not settings.wants_mouse_confined(), "unchecking stops confining the mouse")
	menu.confine_check.button_pressed = true
	_check(settings.confine_mouse, "checking enables mouse confine")
	cfg.load(settings.SETTINGS_PATH)
	_check(cfg.get_value("display", "confine_mouse", false) == true, "confine choice is saved")
	_check(settings.wants_mouse_confined() == root.has_focus(), "mouse confined only while the game window has focus")

	settings.set_fullscreen(old_full)
	settings.set_confine_mouse(old_confine)
	print("DISPLAY_SETTINGS checks=%d failures=%d" % [checks, failures])
	print("DISPLAY_SETTINGS_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(1 if failures > 0 else 0)
