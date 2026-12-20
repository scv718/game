extends SceneTree

## 황혼의 성채 3D 음향 통합. 타이틀에서 새 게임으로 들어가 실제 카메라와 웨이브를 쓴다.
## 아침 자동 저장이 발생하므로 사용자 데이터 디렉터리를 분리해 실행한다.
var checks := 0
var failures := 0
var audio: Node
var ev: Node
var clock: Node
var cam: Node3D


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, msg: String) -> void:
	checks += 1
	if not ok:
		failures += 1
	print(("PASS: " if ok else "FAIL: ") + msg)


func _wait(sec: float) -> void:
	await create_timer(sec, true, false, true).timeout


func _bank() -> void:
	var sb = load("res://scripts/sound_bank.gd")
	var count := 0
	var invalid := []
	for id in sb.DEFS:
		var streams: Array = sb.load_variants(id)
		if streams.size() != sb.DEFS[id].n:
			invalid.append(id)
		for stream in streams:
			count += 1
			if not stream is AudioStreamWAV or stream.loop_mode != AudioStreamWAV.LOOP_DISABLED \
					or stream.mix_rate != 44100 or not stream.stereo or stream.get_length() < 0.035:
				invalid.append(id)
	_check(invalid.is_empty() and count >= 150, "%d stereo 44.1 kHz one-shots, invalid %s" % [count, invalid])
	var tracks := 0
	var ambiences := 0
	for id in sb.LOOPS:
		var stream: AudioStream = sb.load_loop(id)
		if stream == null or not stream.loop:
			invalid.append(id)
		elif sb.LOOPS[id].bus == "Music":
			tracks += 1
		else:
			ambiences += 1
	_check(invalid.is_empty() and tracks >= 7 and ambiences >= 7, "%d music tracks, %d ambient loops" % [tracks, ambiences])
	_check(AudioServer.get_bus_effect_count(0) > 0 and AudioServer.get_bus_effect(0, 0) is AudioEffectHardLimiter \
			and AudioServer.get_bus_effect(0, 0).ceiling_db <= -1.0, "master limiter is active at startup")
	for bus in ["SFX_FarLeft", "SFX_Left", "SFX_Right", "SFX_FarRight"]:
		var index := AudioServer.get_bus_index(bus)
		_check(index > 0 and AudioServer.get_bus_send(index) == &"SFX" and AudioServer.get_bus_effect_count(index) > 0 \
				and AudioServer.get_bus_effect(index, 0) is AudioEffectPanner, "%s follows effects slider" % bus)
	var prev := ""
	var repeats := 0
	for i in 12:
		audio.reset_sound_state()
		var player: AudioStreamPlayer = audio.play_id("work_chop")
		if player == null or player.stream.resource_path == prev:
			repeats += 1
		if player != null:
			prev = player.stream.resource_path
			audio.stop_one_shot(player)
	_check(repeats == 0 and audio.active_count("work_chop") == 0, "no repeated takes or dangling stopped voices")
	audio.reset_sound_state()


func _crowd() -> void:
	var sb = load("res://scripts/sound_bank.gd")
	var ids := []
	for id in sb.DEFS:
		if sb.DEFS[id].bus == "SFX" and sb.DEFS[id].pri == sb.PRI_LOW:
			audio._streams_for(id)
			ids.append(id)
	audio._streams_for("event_wave_horn")
	for i in audio.MAX_SFX_VOICES:
		audio.play_id(ids[i])
	_check(audio.sfx_voice_count() == audio.MAX_SFX_VOICES, "ordinary voices fill the budget")
	_check(audio.play_id("expedition_depart") == null and audio.last_skip_reason == "voices", "ordinary overflow is refused")
	var horn: AudioStreamPlayer = audio.play_id("event_wave_horn")
	_check(horn != null and audio.sfx_voice_count() == audio.MAX_SFX_VOICES and audio.active_count(ids[0]) == 0,
			"the horn displaces a low-priority voice at capacity")
	audio.stop_one_shots()
	audio.reset_sound_state()
	_check(audio.sfx_voice_count() == 0 and audio._player_pri.is_empty() and audio._id_players.is_empty(), "no dangling occupancy")


func _title() -> void:
	var title = load("res://scenes/title_screen.tscn").instantiate()
	root.add_child(title)
	current_scene = title
	for i in 5:
		await process_frame
	var music := audio.get_node_or_null("Music_bgm_title") as AudioStreamPlayer
	_check(paused and music != null and music.playing and not music.stream_paused, "title theme runs while title pauses simulation")
	title.get_node("%LoadGame").pressed.emit()
	await process_frame
	_check(audio._id_last_ms.has("ui_open") and not audio._id_last_ms.has("ui_click"), "load menu opens without a second click")
	title.get_node("%Back").pressed.emit()
	await process_frame
	_check(audio._id_last_ms.has("ui_close"), "load menu closes with sound")
	title.get_node("%NewGame").pressed.emit()
	await scene_changed
	for i in 12:
		await process_frame
	await _wait(0.8)
	ev = get_first_node_in_group("sound_events_3d")
	cam = get_first_node_in_group("camera_controller_3d")
	_check(not paused and not is_instance_valid(music) and audio._loops.is_empty(), "title music is released after entering play")
	_check(ev.current_music_id() == "bgm_day" and ev._music.playing, "the first town theme begins")
	var options := get_first_node_in_group("options_menu")
	audio.reset_sound_state()
	options.open()
	_check(paused and audio._id_last_ms.has("ui_open"), "game options are audible on pause")
	options.close()
	_check(not paused and audio._id_last_ms.has("ui_close"), "closing the options resumes play")


func _position(x: float) -> Vector3:
	var lens: Camera3D = cam.get_camera()
	return lens.project_position(lens.get_viewport().get_visible_rect().size * Vector2(x, 0.5), 50.0)


func _space() -> void:
	audio.reset_sound_state()
	var shot: AudioStreamPlayer = audio.play_id("hit_armor", _position(0.04))
	_check(shot != null and shot.bus == &"SFX_FarLeft", "left-side armor impact")
	var merged: AudioStreamPlayer = audio.play_id("hit_armor", _position(0.72))
	_check(merged == null and shot != null and shot.bus == &"SFX_Right" and audio.active_count("hit_armor") == 1,
			"one voice per frame favors the closer hit")
	var base := cam.position
	var zone: Node = ev._ambience
	var river_x: float = zone._world.river_x(0.0)
	cam.position = Vector3(river_x, base.y, 0)
	zone.update_mix(1.0, false)
	_check(zone._players.amb_river.volume_db > -13.0 and not zone._players.amb_river.stream_paused, "river follows the real river bed")
	var found := false
	for cell in zone._canopy:
		var p: Vector2 = (Vector2(cell) + Vector2(0.5, 0.5)) * zone.CELL
		if zone.forest_at(p) > 0.8 and not zone.FRONTIER.is_corrupt(p):
			cam.position = Vector3(p.x, base.y, p.y)
			zone.update_mix(1.0, false)
			found = true
			break
	_check(found and zone._players.amb_forest.volume_db > -16.0, "tree batches become audible (%d cells)" % zone._canopy.size())
	cam.position = Vector3(-1400.0, base.y, 0)
	zone.update_mix(2.0, false)
	_check(zone._players.amb_corruption.volume_db > -14.0 and zone.outside_db < -15.0, "corrupted frontier suppresses village ambience")
	cam.position = base
	zone.update_mix(3.0, false)
	_check(zone._targets.amb_corruption == 0.0 and zone._players.amb_corruption.volume_db <= -59.0, "frontier fades away back home")
	clock.set_time_scale(0.0)
	await process_frame
	_check(ev._music.stream_paused and audio.play_id("merc_magic_cast") == null and audio.last_skip_reason == "paused", "tactical pause suspends battle and score")
	_check(audio.play_id("ui_confirm") != null, "interface stays audible on pause")
	var hire: AudioStreamPlayer = audio.play_id("hire_merc")
	_check(hire != null and hire.bus == &"UI" and not hire.stream_paused, "tavern recruitment confirmation works while paused")
	clock.set_time_scale(1.0)
	await process_frame
	_check(not ev._music.stream_paused, "unpausing resumes score")


func _dungeon() -> void:
	ev._music.seek(ev._music.stream.get_length() - 1.7)
	await _wait(0.4)
	_check(ev.current_music_id() == "bgm_day_road", "town playlist advances before looping")
	var ex: Node = root.get_node("DungeonExpedition")
	var ui := get_first_node_in_group("expedition_ui")
	var roster := root.get_node("MercenaryRoster")
	ex.set_auto_explore(false)
	root.get_node("DungeonManager").create_dungeon("ne_ruins")
	var tank := MercenaryData.new("sound_guard", "Guard", MercenaryData.MercClass.SWORDSMAN)
	tank.max_hp = 4000
	tank.attack_damage = 400
	roster.add_mercenary(tank)
	ex.begin_draft("ne_ruins")
	_check(ui != null and ex.draft_add(tank.id) == "" and ex.depart() == "", "party departs through the expedition manager")
	if ui == null or ex.state != ex.State.OUTBOUND:
		return
	ex.step(20.5)
	_check(ex.state == ex.State.CHOOSING and not ev.in_dungeon, "background party keeps the town score")
	ev._music.seek(33.0)
	await _wait(0.15)
	audio.reset_sound_state()
	ui.open()
	_check(audio._id_last_ms.has("ui_open") and ev.in_dungeon, "opening expedition updates sound immediately")
	await _wait(0.8)
	_check(ev.current_music_id() == "bgm_dungeon" and ev._music.playing, "opening the expedition changes the score")
	_check(ev._ambience._players.amb_dungeon.volume_db > -20.0, "cave ambience fades in")
	ui.close()
	_check(audio._id_last_ms.has("ui_close") and not ev.in_dungeon, "closing expedition restores the town immediately")
	await _wait(0.7)
	_check(ev.current_music_id() == "bgm_day_road" and ev._music.get_playback_position() > 32.0, "closing the map resumes the town at the saved bar")
	ex.return_home()
	ex.step(25.0)
	_check(ex.state == ex.State.IDLE and audio._id_last_ms.has("expedition_return"), "expedition returns with a cue")
	await _wait(2.7)
	_check(ev.find_children("*", "AudioStreamPlayer", false, false).size() == 8, "rapid switches leave one score and seven ambience players")


func _clear_surge() -> void:
	for enemy in get_nodes_in_group("enemies_3d"):
		if enemy.has_meta("tier") and enemy.alive:
			enemy.take_damage(2000000)
	ev._scan()
	ev.refresh_music()


func _battle() -> void:
	var spawner := get_first_node_in_group("first_encounter_spawner_3d")
	spawner.force_wave_scaling = true
	root.get_node("WaveManager")._wave_index = 9
	clock.advance(clock.get_phase_duration() + 0.1)
	await process_frame
	_check(ev.dusk_active and audio._id_last_ms.has("event_night_bell"), "dusk opens with the bell")
	_check(not audio._id_last_ms.has("troll_roar"), "hidden final-surge boss is silent")
	await _wait(4.6)
	_check(ev.dusk_active and not is_instance_valid(ev._music_old) and ev._music == null, "the bell leaves an ambience-only gap")
	await _wait(5.7)
	_check(audio._id_last_ms.has("event_portal_surge") and audio._id_last_ms.has("event_wave_horn") \
			and audio._id_last_ms.event_wave_horn > audio._id_last_ms.event_portal_surge, "portal builds into horn")
	_check(ev.current_music_id() == "bgm_night_wave" and ev.boss_alive == 0, "wave ten begins with regular battle music")
	var cmd := get_first_node_in_group("unit_command_3d")
	var units: Array = cmd.units()
	if not units.is_empty():
		cmd.select([units[0]])
		_check(audio._id_last_ms.has("ui_select_unit"), "selection produces confirmation")
		audio.reset_sound_state()
		cmd.order_move(units[0].global_position + Vector3(2, 0, 0))
		_check(audio._id_last_ms.has("ui_command") and not audio._id_last_ms.has("ui_select_unit"), "orders do not repeat selection sound")
	else:
		_check(false, "commandable units available for order audio")
	_clear_surge()
	_check(spawner.surge_status().waiting > 0 and ev.current_music_id() == "bgm_night_wave" \
			and not audio._id_last_ms.has("jingle_victory"), "no false victory during wave gap")
	spawner.release_next_surge()
	_clear_surge()
	_check(not audio._id_last_ms.has("troll_roar"), "second surge still holds the boss")
	spawner.release_next_surge()
	ev._scan()
	ev.refresh_music()
	_check(ev.boss_alive == 1 and ev.current_music_id() == "bgm_boss" and audio._id_last_ms.has("troll_roar"), "the visible boss roars and starts the boss theme")
	var first: int = audio._id_last_ms.get("troll_roar", -1)
	await _wait(0.7)
	_check(first == audio._id_last_ms.get("troll_roar", -2), "rescanning a boss never repeats its roar")
	_clear_surge()
	_check(ev.current_music_id() == "bgm_night_calm" and audio.active_count("jingle_victory") == 1, "victory and quiet night only after final enemy")
	await _wait(5.5)
	clock.advance(clock.get_phase_duration() + 0.1)
	await process_frame
	_check(ev.current_music_id() == "bgm_day_road" and audio._id_last_ms.has("jingle_dawn"), "day two begins with dawn motif and alternate theme")
	var keep := get_first_node_in_group("world3d").get_node("Keep")
	keep.take_damage(keep.max_hp * 10)
	await process_frame
	_check(paused and ev._defeated and ev.current_music_id().is_empty(), "losing the keep ends the active score")
	_check(audio.active_count("jingle_dawn") == 0 and audio.active_count("jingle_defeat") == 1 \
			and not ev._cue.stream_paused, "defeat interrupts dawn and survives the game-over pause")


func _run() -> void:
	audio = root.get_node("AudioManager")
	clock = root.get_node("GameTime")
	clock.set_auto_advance(false)
	root.get_node("ThreatSystem").set_auto_grow(false)
	_bank()
	_crowd()
	await _title()
	await _space()
	await _dungeon()
	await _battle()
	print("SOUND_CITADEL checks=%d failures=%d" % [checks, failures])
	print("SOUND_CITADEL_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
