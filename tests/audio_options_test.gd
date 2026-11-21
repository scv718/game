extends SceneTree

## 2026-11-21 소리 옵션: ESC 메뉴의 '소리 끄기'와 전체·음악·효과음·환경음 크기 슬라이더, 저장·복원.
## 실제 게임의 user://audio_settings.cfg를 건드리므로 시작 전 내용을 보관했다가 끝에 되돌린다.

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
	var audio := root.get_node("AudioManager")
	var path: String = audio.SETTINGS_PATH
	var backup := FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""
	var had_file := FileAccess.file_exists(path)
	var old_muted: bool = audio.is_muted()
	var old_volumes: Dictionary = audio.get_volumes()
	root.get_node("GameTime").set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 20:
		await process_frame
	var menu := main.get_node("OptionsMenu")
	audio.set_muted(false, false)
	menu.open()
	await process_frame
	_check(menu.mute_check != null and menu.mute_check.text == "소리 끄기", "ESC menu has a mute-all checkbox")
	_check(menu.volume_sliders.size() == 4 and menu.volume_sliders.has("Master") and menu.volume_sliders.has("Music") and menu.volume_sliders.has("SFX") and menu.volume_sliders.has("Ambient"), "ESC menu has master / music / effects / ambient sliders")

	menu.volume_sliders["Music"].value = 40
	_check(absf(audio.get_volume_linear("Music") - 0.4) < 0.01 and menu.volume_values["Music"].text == "40%", "music slider sets the Music bus to 40%")
	menu.volume_sliders["SFX"].value = 60
	_check(absf(audio.get_volume_linear("SFX") - 0.6) < 0.01 and absf(audio.get_volume_linear("UI") - 0.6) < 0.01, "effects slider moves SFX and UI together")
	menu.volume_sliders["Master"].value = 0
	_check(audio.get_volume_db("Master") <= audio.MIN_VOLUME_DB + 0.1, "master at 0% is silent")
	menu.volume_sliders["Master"].value = 80

	menu.mute_check.button_pressed = true
	_check(audio.is_muted() and AudioServer.is_bus_mute(0), "mute-all mutes the Master bus")
	_check(not menu.volume_sliders["Music"].editable and menu.volume_values["Music"].text == "꺼짐", "sliders lock and read '꺼짐' while muted")
	_check(absf(audio.get_volume_linear("Music") - 0.4) < 0.01, "muting keeps the chosen volumes")
	menu.close()
	var cfg := ConfigFile.new()
	cfg.load(path)
	_check(cfg.get_value("audio", "muted", false) == true and absf(db_to_linear(float(cfg.get_value("audio", "Music", 0.0))) - 0.4) < 0.01, "mute and volumes are saved")

	# 저장된 설정을 다시 읽으면 그대로 돌아온다
	audio.set_muted(false, false)
	audio.set_volume_linear("Music", 1.0)
	audio.load_volumes()
	_check(audio.is_muted() and absf(audio.get_volume_linear("Music") - 0.4) < 0.01, "saved settings load back (muted, music 40%)")
	menu.open()
	await process_frame
	menu.mute_check.button_pressed = false
	_check(not audio.is_muted() and menu.volume_sliders["Music"].editable and menu.volume_values["Music"].text == "40%", "unmuting restores sound at the same volumes")
	menu.close()

	# 원래 설정 복원
	audio.set_volumes(old_volumes)
	audio.set_muted(old_muted, false)
	if had_file:
		var f := FileAccess.open(path, FileAccess.WRITE)
		f.store_string(backup)
		f.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("AUDIO_OPTIONS_ASSERTIONS=%d/%d" % [checks - failures, checks])
	print("AUDIO_OPTIONS_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
