extends SceneTree

## 사운드 P1-A(2026-11-16, 노트 11): 사운드 ID 재생 규칙, 상태 기반 음악 선택, 해질녘 연출, 게임 신호 연결.

## 클래스 이름으로 직접 참조하면 autoload(GameTime)보다 먼저 컴파일돼 오류 줄이 찍혀서, 실행 중에 불러온다.
var SE: GDScript = null
var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
	print(("PASS: " if value else "FAIL: ") + message)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _played_since(audio: Node, id: String, since_ms: int) -> bool:
	return int(audio._id_last_ms.get(id, -1)) >= since_ms


func _run() -> void:
	SE = load("res://scripts/sound_events_3d.gd")
	var audio: Node = root.get_node("AudioManager")
	var M = SE.Music

	# 1) 음악 우선순위 표
	_check(SE.pick_music(false, false, false, false) == M.DAY, "day with no combat -> bgm_day")
	_check(SE.pick_music(false, false, false, true) == M.NIGHT_CALM, "night with no combat -> bgm_night_calm")
	_check(SE.pick_music(false, true, false, false) == M.NIGHT_WAVE, "wave still alive in the morning keeps battle music")
	_check(SE.pick_music(false, true, true, true) == M.NIGHT_WAVE, "wave beats dungeon")
	_check(SE.pick_music(false, false, true, true) == M.DUNGEON, "dungeon beats night")
	_check(SE.pick_music(true, true, true, true) == M.BOSS, "boss beats everything")

	# 2) P1-A 음원이 모두 있다
	for id in ["ui_click", "ui_error", "ui_command", "work_chop", "work_mine", "merc_sword_swing", "merc_bow_shot",
			"merc_magic_cast", "hit_flesh", "enemy_death_small", "merc_death", "event_wave_horn", "build_place",
			"event_night_bell", "event_portal_surge"]:
		var n := SoundBank.load_variants(id).size()
		_check(n == int(SoundBank.get_def(id).n), "%s has all %d variants (found %d)" % [id, int(SoundBank.get_def(id).n), n])
	for id in ["amb_day_village", "amb_portal"]:
		var s := SoundBank.load_loop(id)
		_check(s is AudioStreamWAV and (s as AudioStreamWAV).loop_mode == AudioStreamWAV.LOOP_FORWARD, "%s loads as a forward loop" % id)
	for id in ["bgm_day", "bgm_night_calm", "bgm_night_wave"]:
		var ms := SoundBank.load_loop(id)
		_check(ms is AudioStreamOggVorbis and (ms as AudioStreamOggVorbis).loop, "%s loads as a looping ogg" % id)
	_check(SoundBank.load_loop("bgm_boss") == null, "bgm_boss has no file yet")
	_check(SE.resolve_music_id(M.BOSS) == "bgm_night_wave", "boss fight falls back to the battle track")
	_check(SE.resolve_music_id(M.DUNGEON) == "bgm_night_calm", "dungeon falls back to the calm night track")
	_check(SE.resolve_music_id(M.DAY) == "bgm_day", "day resolves to its own track")

	# 3) 재생 규칙 (카메라 없는 상태: 화면 감쇠 없음)
	audio.reset_sound_state()
	var p1: AudioStreamPlayer = audio.play_id("hit_flesh")
	_check(p1 != null and p1.bus == &"SFX", "hit_flesh plays on the SFX bus")
	var base_db := p1.volume_db if p1 != null else 0.0
	var p2: AudioStreamPlayer = audio.play_id("hit_flesh")
	_check(p2 == null and audio.last_skip_reason == "merged", "second hit in the same frame is merged")
	_check(p1 != null and p1.volume_db > base_db, "merged hit makes the first one louder")
	audio._id_frame.erase("hit_flesh")   # 프레임 묶기만 풀고 쿨다운은 그대로
	_check(audio.play_id("hit_flesh") == null and audio.last_skip_reason == "cooldown", "hit right after is blocked by cooldown")
	for i in 3:
		audio.reset_sound_state()
		await _frames(1)
		audio.play_id("hit_flesh")
	audio.reset_sound_state()
	await _frames(1)
	_check(audio.active_count("hit_flesh") == 4, "four hit_flesh voices at once (got %d)" % audio.active_count("hit_flesh"))
	_check(audio.play_id("hit_flesh") == null and audio.last_skip_reason == "max", "fifth hit_flesh is refused by the per-sound cap")
	# 중요도 높음: 제한 무시 + 더킹
	var deaths := 0
	for i in 3:
		await _frames(1)
		if audio.play_id("merc_death") != null:
			deaths += 1
	_check(deaths == 3, "merc_death ignores cooldown and cap (played %d/3)" % deaths)
	await _frames(4)
	_check(audio.music_duck_db < -1.0, "merc_death ducks music (duck %.1f dB)" % audio.music_duck_db)
	_check(audio.low_duck_db < -1.0, "merc_death also lowers ordinary hits (%.1f dB)" % audio.low_duck_db)
	# UI: 같은 프레임에 명령음이 나면 클릭은 생략
	audio.reset_sound_state()
	await _frames(1)
	var t0 := Time.get_ticks_msec()
	audio.play_ui_click()
	audio.play_id("ui_command")
	await _frames(2)
	_check(not _played_since(audio, "ui_click", t0), "click is dropped when a command sound plays in the same frame")
	audio.reset_sound_state()
	await _frames(1)
	t0 = Time.get_ticks_msec()
	audio.play_ui_click()
	await _frames(2)
	_check(_played_since(audio, "ui_click", t0), "plain button click plays")
	# 건설 안내문 분류
	_check(SE.feedback_sound("Not enough Wood") == "ui_error", "'Not enough Wood' -> error sound")
	_check(SE.feedback_sound("Invalid position") == "ui_error", "'Invalid position' -> error sound")
	_check(SE.feedback_sound("Wall built") == "build_place", "'Wall built' -> build sound")
	_check(SE.feedback_sound("픽셀 건물 건설 완료") == "build_place", "Korean build message -> build sound")
	_check(SE.feedback_sound("Rotation 90°") == "", "rotation hint is silent")

	# 4) 실제 게임 화면
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _frames(40)
	var ev: Node = get_first_node_in_group("sound_events_3d")
	_check(ev != null, "SoundEvents3D is in the main scene")
	_check(ev.music_state == M.DAY and ev.current_music_id() == "bgm_day", "day starts with the day music state")
	var mp: Node = ev.get_node_or_null("Music_bgm_day")
	_check(mp != null and mp.playing and mp.bus == &"Music", "day music is actually playing on the Music bus")
	_check(ev.get_node_or_null("Loop_amb_day_village") != null and ev.get_node_or_null("Loop_amb_portal") != null, "village and portal ambience loops run")
	await _frames(30)
	var village: AudioStreamPlayer = ev.get_node("Loop_amb_day_village")
	_check(village.volume_db > -30.0, "village ambience is audible by day (%.1f dB)" % village.volume_db)
	# 화면 밖 판정: 카메라를 마을에 두고 아주 먼 곳의 일반 타격은 생략, 용병 사망은 줄여서라도 울린다
	var cam_ctl := get_first_node_in_group("camera_controller_3d")
	cam_ctl.position = Vector3(0, 0, 0)
	await _frames(5)
	audio.reset_sound_state()
	await _frames(1)
	_check(audio.play_id("hit_flesh", Vector3(5000, 0, 5000)) == null and audio.last_skip_reason == "offscreen", "far off-screen hit is skipped")
	var far_death: AudioStreamPlayer = audio.play_id("merc_death", Vector3(5000, 0, 5000))
	_check(far_death != null and far_death.volume_db >= float(SoundBank.get_def("merc_death").db) - 6.01, "far off-screen merc death still plays, at most 6 dB quieter")
	# 서쪽 단일 전선: 월드의 서쪽 포탈에서만 거리 기반 환경음이 난다.
	var west := main.get_node_or_null("World3D/WorldContent3D/DistantPortal") as Node3D
	_check(west != null and ev._portals() == [west], "the west portal is the only portal ambience source")
	_check(main.find_child("NorthVortex", true, false) == null, "the north portal is absent from the main scene")
	var portal_loop := ev.get_node_or_null("Loop_amb_portal") as AudioStreamPlayer
	_check(portal_loop != null and portal_loop.playing and portal_loop.bus == &"Ambient", "the portal loop plays on the Ambient bus")
	if west != null and portal_loop != null:
		var portal_far := portal_loop.volume_db
		_check(is_equal_approx(portal_far, SE.SILENT_DB), "portal hum is silent from the village (%.1f dB)" % portal_far)
		cam_ctl.position = Vector3(west.global_position.x + 500.0, 0, west.global_position.z)
		await _frames(10)
		var portal_mid := portal_loop.volume_db
		cam_ctl.position = Vector3(west.global_position.x + 200.0, 0, west.global_position.z)
		await _frames(10)
		var portal_near := portal_loop.volume_db
		_check(portal_mid > portal_far and portal_mid < portal_near, "portal hum grows as the camera approaches the west portal (%.1f -> %.1f -> %.1f dB)" % [portal_far, portal_mid, portal_near])
		_check(is_equal_approx(portal_near, float(SoundBank.LOOPS.amb_portal.db)), "west portal hum reaches its normal volume nearby (%.1f dB)" % portal_near)
	cam_ctl.position = Vector3(0, 0, 0)
	await _frames(5)
	# 일꾼 타격 프레임
	var holder := Node3D.new()
	main.add_child(holder)
	holder.global_position = Vector3(0, 0, 0)
	var sprite := WorkerSprite3D.attach(holder, "lumberjack")
	_check(sprite != null, "lumberjack sprite attaches")
	if sprite != null:
		audio.reset_sound_state()
		await _frames(1)
		t0 = Time.get_ticks_msec()
		sprite.play(&"work_south")
		var hit := sprite.sprite_frames.get_frame_count(&"work_south") / 2
		sprite.frame = (hit + 1) % sprite.sprite_frames.get_frame_count(&"work_south")
		sprite.frame = hit
		_check(_played_since(audio, "work_chop", t0), "chop sound on the axe hit frame")
		audio.reset_sound_state()
		await _frames(1)
		t0 = Time.get_ticks_msec()
		sprite.play(&"walk_south")
		sprite.frame = 0
		sprite.frame = 1
		_check(not _played_since(audio, "work_chop", t0), "no chop sound while walking")
	# 버튼 연결
	var btn := Button.new()
	main.add_child(btn)
	await _frames(1)
	_check(btn.has_meta("_sfx_wired"), "new buttons are wired for click sound")

	# 5) 해질녘 → 밤
	audio.reset_sound_state()
	t0 = Time.get_ticks_msec()
	time.advance(time.get_phase_duration() + 0.1)
	await _frames(3)
	_check(ev.dusk_active, "dusk sequence starts at nightfall")
	_check(ev.music_state == M.NONE, "music fades to silence during dusk")
	_check(_played_since(audio, "event_night_bell", t0), "evening bell rings at nightfall")
	var wave_night: bool = root.get_node("WaveManager").is_wave_night()
	await create_timer(SE.DUSK_FADE + SE.DUSK_SILENCE + SE.SURGE_TO_HORN + 0.8, true, false, true).timeout
	await _frames(2)
	_check(not ev.dusk_active, "dusk sequence ends")
	_check(_played_since(audio, "event_wave_horn", t0) == wave_night, "wave horn plays only on a wave night (wave night=%s)" % wave_night)
	_check(_played_since(audio, "event_portal_surge", t0) == wave_night, "portal surge plays only on a wave night")
	if wave_night:
		var bell_ms := int(audio._id_last_ms.get("event_night_bell", -1))
		var surge_ms := int(audio._id_last_ms.get("event_portal_surge", -1))
		var horn_ms := int(audio._id_last_ms.get("event_wave_horn", -1))
		_check(bell_ms < surge_ms and surge_ms < horn_ms, "the dusk bell is followed by the portal surge and then the wave horn")
	var want = SE.pick_music(ev.boss_alive > 0, ev.wave_alive > 0, ev.in_dungeon, true)
	_check(ev.get_node_or_null("Music_" + ev.current_music_id()) != null, "night music player exists for %s" % ev.current_music_id())
	_check(ev.music_state == want, "after dusk the music follows game state (state %d, want %d, wave alive %d)" % [ev.music_state, want, ev.wave_alive])
	# 적 신호 연결
	var enemies := get_nodes_in_group("enemies_3d")
	if not enemies.is_empty():
		var e: Node3D = enemies[0]
		_check(e.has_meta("_sfx_wired"), "spawned enemies are wired for sound")
		cam_ctl.position = Vector3(e.global_position.x, 0, e.global_position.z)
		await _frames(5)
		audio.reset_sound_state()
		await _frames(1)
		t0 = Time.get_ticks_msec()
		e.hit_taken.emit(1)
		_check(_played_since(audio, "hit_flesh", t0), "enemy hit plays hit_flesh")
	for m in get_tree_mercs():
		_check(m.has_meta("_sfx_wired"), "mercenary actors are wired for sound")
		break

	# 6) 아침: 전투가 남아 있으면 전투 음악 유지
	time.advance(time.get_phase_duration() + 0.1)
	await _frames(3)
	await create_timer(0.7, true, false, true).timeout
	var want_day = SE.pick_music(ev.boss_alive > 0, ev.wave_alive > 0, ev.in_dungeon, false)
	_check(ev.music_state == want_day, "morning music follows state (wave alive %d -> state %d)" % [ev.wave_alive, ev.music_state])

	print("SOUND_EVENTS_3D checks=%d failures=%d" % [checks, failures])
	quit(1 if failures > 0 else 0)


func get_tree_mercs() -> Array:
	return root.find_children("*", "", true, false).filter(func(n): return n.get_script() == load("res://scripts/mercenary_actor_3d.gd"))
