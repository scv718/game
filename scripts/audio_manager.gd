extends Node

## TASK-049-1 Asset / License Audit + Audio Bus.
## 전역(autoload) AudioManager. Runtime 전체가 공유하는 최소 오디오 기반을 제공한다.
##
## - Bus foundation: Master / Music / SFX / Ambient / UI 다섯 버스를 보장한다.
##   project 설정 `audio/default_bus_layout.tres`(audio/default_bus_layout.tres)가
##   기본 레이아웃이며, 이 스크립트는 startup 시 누락된 버스를 idempotent하게
##   복구한다(설정 파일 누락/일부 누락에도 foundation이 깨지지 않게).
## - volume setting hook: 설정 화면/저장 시스템이 부를 수 있는 최소 API.
##   db(-80..0)와 linear(0..1) 두 표현을 제공하고 `user://audio_settings.cfg`로
##   최소 persist/restore를 지원한다. 게임 Save/Load 시스템(TASK-046)이 생기면
##   이 ConfigFile을 그 시스템으로 대체/흡수하면 된다.
## - playback foundation: event-driven one-shot 재생(SFX/UI)과 유지형 재생
##   (Music/Ambient)만 제공한다. per-frame playback 금지(태스크 TASK-049-2)는
##   이 계층이 아니라 호출 측 정책이므로 이 파일에는 per-frame 폴링이 없다.
##
## 다섯 설정 버스 아래 방향별 효과음 버스를 두고, 모든 출력은 Master에서 제한한다.

## 버스 순서 단일 소스. Master는 AudioServer가 항상 index 0으로 보장한다.
const BUS_ORDER := ["Master", "Music", "SFX", "Ambient", "UI"]

## volume setting hook의 기본 볼륨(db).
const DEFAULT_VOLUME_DB := 0.0

## linear volume slider의 하한(0.0은 완전 무음으로 해석).
const MIN_VOLUME_LINEAR := 0.0
const MAX_VOLUME_LINEAR := 1.0

## 최소 볼륨(db). 그 이하 linear는 무음으로 간주한다(-inf 대비 안전 처리).
const MIN_VOLUME_DB := -80.0

const SETTINGS_PATH := "user://audio_settings.cfg"
const SETTINGS_SECTION := "audio"

## volume_changed: set_volume_db()/set_volume_linear() 호출마다 emit.
signal volume_changed(bus_name: String, volume_db: float)
## 2026-11-21 옵션 '소리 끄기': Master 버스 음소거(볼륨 값은 그대로 두어 다시 켜면 원래 크기).
signal mute_changed(muted: bool)

## one-shot(완료 시 자동 free) 재생 중인 player.
var _one_shots: Array[AudioStreamPlayer] = []
## 유지형(Music/Ambient) 재생 중인 player. stop_loops()/stop_all()로 해제.
var _loops: Array[AudioStreamPlayer] = []


func _ready() -> void:
	add_to_group("audio_manager")
	process_mode = Node.PROCESS_MODE_ALWAYS   # 2026-11-16: 일시정지 중에도 UI 소리·더킹 복귀가 멈추지 않게
	_ensure_buses()
	load_volumes()


## 버스 레이아웃 보장. default_bus_layout.tres가 정상 반영된 경우 아무것도
## 하지 않고, 누락 버스만 Master 다음 순서로 추가한다. 재호출해도 안전하다.
func _ensure_buses() -> void:
	# 이 프로젝트의 기존 사용자 정의 키는 Godot 4의 audio/buses/default_bus_layout과 다르다.
	# 엔진이 Master만 만들었을 때에도 패닝과 리미터가 들어 있는 레이아웃을 먼저 적용한다.
	if AudioServer.bus_count == 1:
		var path := str(ProjectSettings.get_setting("audio/default_bus_layout", "res://audio/default_bus_layout.tres"))
		if ResourceLoader.exists(path):
			var layout := load(path) as AudioBusLayout
			if layout != null:
				AudioServer.set_bus_layout(layout)
	if AudioServer.get_bus_name(0) != &"Master":
		AudioServer.set_bus_name(0, &"Master")
	var existing := {}
	for i in AudioServer.bus_count:
		existing[AudioServer.get_bus_name(i)] = true
	for bus_name in BUS_ORDER:
		if bus_name == "Master" or existing.has(bus_name):
			continue
		AudioServer.add_bus()
		var idx := AudioServer.bus_count - 1
		AudioServer.set_bus_name(idx, bus_name)
		existing[bus_name] = true


## -- 버스 조회 --

func get_bus_index(bus_name: String) -> int:
	for i in AudioServer.bus_count:
		if String(AudioServer.get_bus_name(i)) == bus_name:
			return i
	return -1


func bus_exists(bus_name: String) -> bool:
	return get_bus_index(bus_name) >= 0


func get_buses() -> PackedStringArray:
	var out := PackedStringArray()
	for i in AudioServer.bus_count:
		out.append(String(AudioServer.get_bus_name(i)))
	return out


## -- volume setting hook --

func get_volume_db(bus_name: String) -> float:
	var idx := get_bus_index(bus_name)
	if idx < 0:
		push_error("AudioManager: unknown bus '%s'" % bus_name)
		return NAN
	return AudioServer.get_bus_volume_db(idx)


func set_volume_db(bus_name: String, volume_db: float) -> void:
	var idx := get_bus_index(bus_name)
	if idx < 0:
		push_error("AudioManager: unknown bus '%s'" % bus_name)
		return
	AudioServer.set_bus_volume_db(idx, clampf(volume_db, MIN_VOLUME_DB, 0.0))
	volume_changed.emit(bus_name, volume_db)


## linear(0..1) volume setting hook. 0 = 무음, 1 = 0db.
func get_volume_linear(bus_name: String) -> float:
	var db := get_volume_db(bus_name)
	if is_nan(db):
		return NAN
	return db_to_linear(db)


func set_volume_linear(bus_name: String, linear: float) -> void:
	set_volume_db(bus_name, linear_to_db(clampf(linear, MIN_VOLUME_LINEAR, MAX_VOLUME_LINEAR)))


## 일괄 설정(설정 화면/저장 시스템용). 알려진 버스만 반영하고 미지 버스는 무시한다.
func set_volumes(volumes: Dictionary) -> void:
	for bus_name in volumes:
		if bus_exists(String(bus_name)):
			set_volume_db(String(bus_name), float(volumes[bus_name]))


func get_volumes() -> Dictionary:
	var out := {}
	for bus_name in BUS_ORDER:
		out[bus_name] = get_volume_db(bus_name)
	return out


func reset_volumes() -> void:
	for bus_name in BUS_ORDER:
		set_volume_db(bus_name, DEFAULT_VOLUME_DB)


func is_muted() -> bool:
	return AudioServer.is_bus_mute(0)


func set_muted(muted: bool, persist := true) -> void:
	if muted == is_muted():
		return
	AudioServer.set_bus_mute(0, muted)
	mute_changed.emit(muted)
	if persist:
		save_volumes()


func save_volumes() -> void:
	var cfg := ConfigFile.new()
	for bus_name in BUS_ORDER:
		cfg.set_value(SETTINGS_SECTION, bus_name, get_volume_db(bus_name))
	cfg.set_value(SETTINGS_SECTION, "muted", is_muted())
	var err := cfg.save(SETTINGS_PATH)
	if err != OK:
		push_error("AudioManager: failed to save volume settings (%s)" % error_string(err))


func load_volumes() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return
	for bus_name in BUS_ORDER:
		if cfg.has_section_key(SETTINGS_SECTION, bus_name):
			set_volume_db(bus_name, float(cfg.get_value(SETTINGS_SECTION, bus_name)))
	set_muted(bool(cfg.get_value(SETTINGS_SECTION, "muted", false)), false)


## -- playback foundation --

## 이벤트 기반 재생의 단일 진입점. 버스가 없으면 Master로 폴백하고 오류를
## 기록한다(오류 은폐 금지, 큐 운영 규칙 준수). one_shot=true면 재생 완료 시
## player가 자동으로 해제된다. 반환된 player는 호출 측이 volume/pitch를
## 사전 설정하고 finished 연결에 쓸 수 있다.
func play_on_bus(
	bus_name: String,
	stream: AudioStream,
	volume_db := 0.0,
	pitch_scale := 1.0,
	one_shot := true
) -> AudioStreamPlayer:
	var idx := get_bus_index(bus_name)
	if idx < 0:
		push_error("AudioManager: cannot play on unknown bus '%s'" % bus_name)
		idx = 0
	if stream == null:
		push_error("AudioManager: cannot play a null stream on '%s'" % bus_name)
		return null
	var player := AudioStreamPlayer.new()
	player.name = "Playback_%s_%d" % [bus_name, _one_shots.size() + _loops.size()]
	player.stream = stream
	player.bus = AudioServer.get_bus_name(idx)
	player.volume_db = clampf(volume_db, MIN_VOLUME_DB, 0.0)
	player.pitch_scale = pitch_scale
	add_child(player)
	if one_shot:
		_one_shots.append(player)
		player.finished.connect(_on_one_shot_finished.bind(player))
	else:
		_loops.append(player)
	player.play()
	return player


func play_sfx(stream: AudioStream, volume_db := 0.0, pitch_scale := 1.0) -> AudioStreamPlayer:
	return play_on_bus("SFX", stream, volume_db, pitch_scale, true)


func play_ui(stream: AudioStream, volume_db := 0.0, pitch_scale := 1.0) -> AudioStreamPlayer:
	return play_on_bus("UI", stream, volume_db, pitch_scale, true)


## 유지형 재생(Music/Ambient). 반환 player를 보관하고 stop_loops()/stop_all()로
## 해제한다. one-shot이 아니므로 finished 시 자동 해제되지 않는다.
func play_music(stream: AudioStream, volume_db := 0.0) -> AudioStreamPlayer:
	return play_on_bus("Music", stream, volume_db, 1.0, false)


func play_title_music(title: Node) -> void:
	var stream := SoundBank.load_loop("bgm_title")
	if stream == null:
		return
	var player := play_music(stream, float(SoundBank.LOOPS.bgm_title.db))
	player.name = "Music_bgm_title"
	title.tree_exiting.connect(_end_title_music.bind(player), CONNECT_ONE_SHOT)


func _end_title_music(player: AudioStreamPlayer) -> void:
	if not is_instance_valid(player) or not is_inside_tree():
		return
	_loops.erase(player)
	var fade := player.create_tween().set_ignore_time_scale(true)
	fade.tween_property(player, "volume_linear", 0.0, 0.56)
	fade.tween_callback(player.queue_free)


func play_ambient(stream: AudioStream, volume_db := 0.0) -> AudioStreamPlayer:
	return play_on_bus("Ambient", stream, volume_db, 1.0, false)


func stop_loops() -> void:
	for player in _loops:
		if is_instance_valid(player):
			player.stop()
			player.queue_free()
	_loops.clear()


func stop_one_shot(player: AudioStreamPlayer) -> void:
	if is_instance_valid(player) and player in _one_shots:
		player.stop()
		_on_one_shot_finished(player)


func stop_one_shots() -> void:
	for player in _one_shots:
		if is_instance_valid(player):
			player.stop()
			player.queue_free()
	_one_shots.clear()
	_id_players.clear()
	_id_frame.clear()
	_player_pri.clear()


func stop_all() -> void:
	stop_loops()
	stop_one_shots()


## 활성 재생 개수(진단/테스트용).
func get_active_playback_count() -> int:
	return _one_shots.size() + _loops.size()


func _on_one_shot_finished(player: AudioStreamPlayer) -> void:
	if not is_instance_valid(player):
		_one_shots.erase(player)
		return
	player.finished.disconnect(_on_one_shot_finished.bind(player))
	_one_shots.erase(player)
	_player_pri.erase(player.get_instance_id())
	if player.has_meta("sound_id"):
		var id := str(player.get_meta("sound_id"))
		if _id_players.has(id):
			_id_players[id].erase(player)
			if _id_players[id].is_empty():
				_id_players.erase(id)
		if _id_frame.has(id) and _id_frame[id].player == player:
			_id_frame.erase(id)
	player.queue_free()

## ---------------------------------------------------------------------------
## 2026-11-16 사운드 ID 재생 규칙(노트 11 사운드 목록 §5).
## play_id(id, 월드 위치)가 단일 진입점. SoundBank 표를 보고 아래 순서로 걸러낸 뒤 재생한다.
##   1) 같은 프레임 묶기: 이번 프레임에 같은 ID가 이미 울렸으면 새로 내지 않고 그 소리를 +2dB 한 번 키운다.
##   2) 화면 위치: 화면 안 0dB, 화면 밖은 멀수록 줄이고, 화면 반 이상 벗어난 낮은 중요도 소리는 생략.
##   3) 중요도 낮음·보통: 쿨다운, 같은 ID 동시 수, 전체 효과음 수(MAX_SFX_VOICES) 제한.
##      중요도 높음: 제한 무시. 자리가 없으면 낮은 중요도 소리를 끊는다. 울릴 때 음악 더킹.
##   4) 음높이 ±pitch 무작위, 변형 중 무작위 하나.
## ---------------------------------------------------------------------------

const MAX_SFX_VOICES := 24
const OFFSCREEN_SKIP := 0.5        # 화면 밖으로 화면 크기의 이 비율 넘게 벗어나면 낮은 중요도는 생략
const OFFSCREEN_MIN_DB := -18.0    # 화면 밖 감쇠 최대치
const HIGH_PRI_MIN_DB := -6.0      # 중요도 높음은 화면 밖이어도 이 이상 줄이지 않는다
const MERGE_BOOST_DB := 2.0
const DUCK_MUSIC_DB := -8.0
const DUCK_LOW_DB := -6.0
const DUCK_ATTACK := 0.1
const DUCK_RELEASE := 1.5

## 음악 담당(SoundEvents3D)이 매 프레임 음악 음량에 더하는 값. 더킹 중 음수.
var music_duck_db := 0.0
## 중요도 낮음 효과음에 더하는 값(용병 사망 때 일반 타격음을 낮춘다).
var low_duck_db := 0.0

var _bank_cache := {}              # id -> Array[AudioStream]
var _last_variant := {}
const PAN_BUSES := ["SFX_FarLeft", "SFX_Left", "SFX", "SFX_Right", "SFX_FarRight"]
var _id_last_ms := {}              # id -> 마지막 재생 시각(ms)
var _id_frame := {}                # id -> {frame, player, boosted}
var _id_players := {}              # id -> Array[AudioStreamPlayer]
var _player_pri := {}              # player instance id -> pri
var _last_ui_frame := -1
var _duck_tween: Tween = null
var _low_duck_tween: Tween = null
var _rng := RandomNumberGenerator.new()
## 테스트용: 마지막으로 거절된 이유(“cooldown”, “max”, “voices”, “offscreen”, “merged”, “missing”).
var last_skip_reason := ""


func play_id(id: String, world_pos: Variant = null) -> AudioStreamPlayer:
	last_skip_reason = ""
	var def := SoundBank.get_def(id)
	if def.is_empty():
		push_warning("AudioManager: unknown sound id '%s'" % id)
		last_skip_reason = "unknown"
		return null
	if get_tree().paused and def.bus != "UI" and id != "jingle_defeat":
		last_skip_reason = "paused"
		return null
	var pri := int(def.get("pri", SoundBank.PRI_LOW))
	var frame := Engine.get_process_frames()
	var now := Time.get_ticks_msec()
	var vol := float(def.get("db", 0.0))
	var bus := str(def.bus)
	var distance := 0.0
	if world_pos is Vector3 and bool(def.get("pos", false)):
		var uv := _screen_position(world_pos)
		distance = uv.distance_squared_to(Vector2(0.5, 0.5))
		var off := _outside(uv)
		if off > OFFSCREEN_SKIP and pri == SoundBank.PRI_LOW:
			last_skip_reason = "offscreen"
			return null
		if bus == "SFX" and pri != SoundBank.PRI_HIGH:
			var channel: String = PAN_BUSES[clampi(floori(uv.x * 5.0), 0, 4)]
			if bus_exists(channel):
				bus = channel
		var att := lerpf(0.0, OFFSCREEN_MIN_DB, clampf(off / OFFSCREEN_SKIP, 0.0, 1.0)) if off > 0.0 else 0.0
		if off > OFFSCREEN_SKIP:
			att = OFFSCREEN_MIN_DB - 6.0
		if pri == SoundBank.PRI_HIGH:
			att = maxf(att, HIGH_PRI_MIN_DB)
		vol += att
	if pri == SoundBank.PRI_LOW:
		vol += low_duck_db
	var merged: Dictionary = _id_frame.get(id, {})
	if not merged.is_empty() and int(merged.frame) == frame and is_instance_valid(merged.player):
		var mp: AudioStreamPlayer = merged.player
		if distance < merged.distance:
			mp.bus = bus
			merged.distance = distance
			merged.db = vol
		mp.volume_db = minf(float(merged.db) + MERGE_BOOST_DB, 0.0)
		last_skip_reason = "merged"
		return null
	_prune(id)
	if pri < SoundBank.PRI_HIGH:
		if now - int(_id_last_ms.get(id, -1000000)) < int(float(def.get("cd", 0.0)) * 1000.0):
			last_skip_reason = "cooldown"
			return null
		if (_id_players.get(id, []) as Array).size() >= int(def.get("max", 4)):
			last_skip_reason = "max"
			return null
		if def.bus == "SFX" and sfx_voice_count() >= MAX_SFX_VOICES:
			last_skip_reason = "voices"
			return null
	elif sfx_voice_count() >= MAX_SFX_VOICES:
		_steal_low_voice()
	var streams := _streams_for(id)
	if streams.is_empty():
		last_skip_reason = "missing"
		return null
	var p := float(def.get("pitch", 0.0))
	var pitch := 1.0 + (_rng.randf_range(-p, p) if p > 0.0 else 0.0)
	var index := _rng.randi_range(0, streams.size() - 1)
	if streams.size() > 1 and _last_variant.get(id, -1) == index:
		index = (index + _rng.randi_range(1, streams.size() - 1)) % streams.size()
	var player := play_on_bus(bus, streams[index], vol, pitch, true)
	if player == null:
		return null
	_last_variant[id] = index
	if def.bus != "UI" and id != "jingle_defeat":
		player.process_mode = Node.PROCESS_MODE_PAUSABLE
	player.set_meta("sound_id", id)
	if not _id_players.has(id):
		_id_players[id] = []
	(_id_players[id] as Array).append(player)
	_player_pri[player.get_instance_id()] = pri
	_id_last_ms[id] = Time.get_ticks_msec()
	_id_frame[id] = {"frame": frame, "player": player, "distance": distance, "db": vol}
	if def.bus == "UI":
		_last_ui_frame = frame
	if pri == SoundBank.PRI_HIGH:
		duck(id == "merc_death")
	return player


## 버튼 클릭음. 같은 프레임에 다른 UI 소리(명령·오류)가 나면 클릭은 생략한다(프레임 끝에 판단).
func play_ui_click() -> void:
	call_deferred("_deferred_click", Engine.get_process_frames())


func _deferred_click(frame: int) -> void:
	if _last_ui_frame == frame:
		return
	play_id("ui_click")


## 음악 −8dB(0.1초) 후 1.5초에 걸쳐 복귀. also_low면 중요도 낮은 효과음도 −6dB.
func duck(also_low := false) -> void:
	if _duck_tween != null and _duck_tween.is_valid():
		_duck_tween.kill()
	_duck_tween = create_tween().set_ignore_time_scale(true)
	_duck_tween.tween_property(self, "music_duck_db", DUCK_MUSIC_DB, DUCK_ATTACK)
	_duck_tween.tween_property(self, "music_duck_db", 0.0, DUCK_RELEASE)
	if also_low:
		if _low_duck_tween != null and _low_duck_tween.is_valid():
			_low_duck_tween.kill()
		_low_duck_tween = create_tween().set_ignore_time_scale(true)
		_low_duck_tween.tween_property(self, "low_duck_db", DUCK_LOW_DB, DUCK_ATTACK)
		_low_duck_tween.tween_interval(0.8)
		_low_duck_tween.tween_property(self, "low_duck_db", 0.0, DUCK_RELEASE)
		for id in _id_players:
			for pl in _id_players[id]:
				if is_instance_valid(pl) and int(_player_pri.get(pl.get_instance_id(), 1)) == SoundBank.PRI_LOW:
					if not pl.has_meta("ducked"):
						pl.set_meta("ducked", true)
						pl.volume_db += DUCK_LOW_DB


## 화면 밖으로 벗어난 정도(화면 크기 비율). 화면 안이면 0. 카메라가 없으면 0.
func screen_offset(world_pos: Vector3) -> float:
	return _outside(_screen_position(world_pos))


func _screen_position(world_pos: Vector3) -> Vector2:
	var cam := _game_camera()
	if cam == null:
		return Vector2(0.5, 0.5)
	var size := cam.get_viewport().get_visible_rect().size
	if size.x <= 0.0 or size.y <= 0.0:
		return Vector2(0.5, 0.5)
	return cam.unproject_position(world_pos) / size


func _outside(u: Vector2) -> float:
	return maxf(0.0, maxf(maxf(-u.x, u.x - 1.0), maxf(-u.y, u.y - 1.0)))


func sfx_voice_count() -> int:
	var n := 0
	for player in _one_shots:
		if is_instance_valid(player) and player.playing and String(player.bus) in PAN_BUSES:
			n += 1
	return n


func active_count(id: String) -> int:
	_prune(id)
	return (_id_players.get(id, []) as Array).size()


## 테스트용: 쿨다운·프레임 기록을 지운다.
func reset_sound_state() -> void:
	_id_last_ms.clear()
	_id_frame.clear()
	_last_ui_frame = -1


func _streams_for(id: String) -> Array:
	if not _bank_cache.has(id):
		_bank_cache[id] = SoundBank.load_variants(id)
	return _bank_cache[id]


func _prune(id: String) -> void:
	if not _id_players.has(id):
		return
	var alive := []
	for pl in _id_players[id]:
		if is_instance_valid(pl) and not pl.is_queued_for_deletion() and pl.playing:
			alive.append(pl)
		elif is_instance_valid(pl):
			_player_pri.erase(pl.get_instance_id())
	_id_players[id] = alive


func _steal_low_voice() -> void:
	for player in _one_shots:
		if is_instance_valid(player) and String(player.bus) in PAN_BUSES \
				and int(_player_pri.get(player.get_instance_id(), 1)) == SoundBank.PRI_LOW:
			stop_one_shot(player)
			return


func _game_camera() -> Camera3D:
	var ctrl := get_tree().get_first_node_in_group("camera_controller_3d")
	if ctrl != null:
		if ctrl is Camera3D:
			return ctrl
		var c := ctrl.get_node_or_null("Camera3D") as Camera3D
		if c != null:
			return c
	return get_viewport().get_camera_3d()
