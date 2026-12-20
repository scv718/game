extends Node
class_name SoundEvents3D

## 게임 사건 → 사운드(2026-11-16, 노트 11 사운드 목록). main_3d에 하나 둔다.
## - 음악: 시간이 아니라 게임 상태로 고른다(pick_music). 보스 > 웨이브 전투 > 던전 > 밤 > 낮.
## - 해질녘 연출: 종 → 음악이 잦아듦(DUSK_FADE) → 정적(DUSK_SILENCE) → (웨이브 밤이면) 포탈 울림 → 나팔 → 상태 음악.
## - 환경음: 시간대와 카메라 위치, 던전 화면에 맞춰 전환한다.
## - 효과음: 용병 공격·사망, 적 피격·사망, 건설·오류, 명령, 버튼 클릭을 노드 신호에서 받아 AudioManager.play_id로 낸다.
##   일꾼 도끼질·곡괭이질은 WorkerSprite3D가 작업 모션의 타격 프레임에서 직접 부른다.

enum Music { NONE, DAY, NIGHT_CALM, NIGHT_WAVE, BOSS, DUNGEON }
const MUSIC_IDS := {
	Music.DAY: "bgm_day",
	Music.NIGHT_CALM: "bgm_night_calm",
	Music.NIGHT_WAVE: "bgm_night_wave",
	Music.BOSS: "bgm_boss",
	Music.DUNGEON: "bgm_dungeon",
}

## 그 상태 곡 파일이 아직 없을 때 대신 틀 곡(보스 → 웨이브 전투, 던전 → 조용한 밤). 보스전이 무음이 되지 않게.
const MUSIC_FALLBACK := {
	Music.BOSS: Music.NIGHT_WAVE,
	Music.DUNGEON: Music.NIGHT_CALM,
}

const DUSK_FADE := 4.0
const DUSK_SILENCE := 4.0
const SURGE_TO_HORN := 1.6
const MUSIC_FADE := 2.5
const BATTLE_FADE := 0.8
const SCAN_INTERVAL := 0.5
## 포탈 환경음: 카메라가 보는 지점에서 포탈까지 거리(월드 유닛). NEAR 이하 최대, FAR 이상 무음.
const PORTAL_NEAR := 250.0
const PORTAL_FAR := 1000.0
const PORTAL_SURGE_BOOST_DB := 6.0
const SILENT_DB := -60.0

var music_state: int = Music.NONE
## 해질녘 연출 중이면 true(그동안 음악은 비워 둔다).
var dusk_active := false
var in_dungeon := false
var wave_alive := 0
var boss_alive := 0

var _music: AudioStreamPlayer = null
var _music_old: AudioStreamPlayer = null
var _music_base_db := 0.0
var _music_gain := 1.0
var _music_fade: Tween
var _current_id := ""
var _day_id := "bgm_day"
var _resume_at := {}
var _cue: AudioStreamPlayer
var _defeated := false
var _encounter_open := false
var _expedition: Node
var _expedition_boss := false
var _ambience: Node
var _amb_village: AudioStreamPlayer = null
var _amb_portal: AudioStreamPlayer = null
var _amb_night: AudioStreamPlayer = null
## 열고 닫을 때 ui_open/ui_close가 나는 관리 창 그룹(command_hud의 모달 창 목록과 같다).
const WINDOW_GROUPS := ["recruitment_ui", "inn_roster_ui", "village_supply_ui", "world_map_overlay", "operations_board_3d", "tavern_interior_ui", "shop_interior_ui"]
var _portal_boost_db := 0.0
var _scan_left := 0.0
var _dusk_serial := 0
var _wave_night_pending := false
var _audio: Node = null


func _ready() -> void:
	add_to_group("sound_events_3d")
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_audio = get_node_or_null("/root/AudioManager")
	var time := get_node_or_null("/root/GameTime")
	if time != null:
		_day_id = "bgm_day" if int(time.get_day_number()) % 2 == 1 else "bgm_day_road"
		time.phase_changed.connect(_on_phase_changed)
	var waves := get_node_or_null("/root/WaveManager")
	if waves != null:
		waves.wave_triggered.connect(_on_wave_triggered)
	var expedition := get_node_or_null("/root/DungeonExpedition")
	if expedition != null and expedition.has_signal("expedition_ended"):
		_expedition = expedition
		_expedition_state = int(expedition.get("state"))
		expedition.changed.connect(_on_expedition_changed.bind(expedition))
		expedition.expedition_ended.connect(_on_expedition_end)
	if time != null and time.has_signal("time_scale_changed"):
		time.time_scale_changed.connect(func(_s): _play("ui_time_speed"))
	var threat := get_node_or_null("/root/ThreatSystem")
	if threat != null:
		threat.threat_changed.connect(_on_threat_changed)
	var explore := get_node_or_null("/root/ExplorationManager")
	if explore != null:
		explore.region_discovered.connect(func(_r): _play("event_scout_return"))
	var food := get_node_or_null("/root/PopulationConsumption")
	if food != null and food.has_signal("consumption_tick"):
		food.consumption_tick.connect(func(r: Dictionary): if int(r.get("shortage", 0)) > 0: _play("food_shortage"))
	var res := get_node_or_null("/root/VillageResources")
	if res != null:
		res.changed.connect(func(rid: String, _a): if rid == "gold": _play("ui_coin"))
	get_tree().node_added.connect(_on_node_added)
	call_deferred("_late_wire")


func _late_wire() -> void:
	for n in get_tree().get_nodes_in_group("enemies_3d"):
		_wire(n)
	for n in get_tree().root.find_children("*", "", true, false):
		_wire(n)
	var runtime := get_parent().get_node_or_null("DungeonRuntime") if get_parent() != null else null
	if runtime != null and runtime.has_signal("encounter_started"):
		runtime.encounter_started.connect(_on_encounter.bind(true).unbind(1))
		runtime.encounter_ended.connect(_on_encounter.bind(false).unbind(1))
		runtime.run_outcome.connect(_on_dungeon_outcome)
	_amb_village = _start_loop("amb_day_village")
	if _amb_village != null and not is_night():
		_amb_village.volume_db = float(SoundBank.LOOPS.amb_day_village.db)
	_amb_portal = _start_loop("amb_portal")
	_amb_night = _start_loop("amb_night")
	_ambience = preload("res://scripts/world_ambience_3d.gd").new()
	add_child(_ambience)
	_ambience.setup(_start_loop)
	_scan()
	refresh_music(true)


## 음악 우선순위 표(노트 11 §1). 위에서부터 처음 맞는 곡.
static func pick_music(boss: bool, wave: bool, dungeon: bool, night: bool) -> int:
	if boss:
		return Music.BOSS
	if wave:
		return Music.NIGHT_WAVE
	if dungeon:
		return Music.DUNGEON
	if night:
		return Music.NIGHT_CALM
	return Music.DAY


func is_night() -> bool:
	var time := get_node_or_null("/root/GameTime")
	return time != null and int(time.get_phase()) == 1


## 상태를 다시 보고 곡이 바뀌어야 하면 바꾼다. 같은 곡이면 그대로 둔다. 해질녘 연출 중에는 비워 둔다.
func refresh_music(instant := false) -> void:
	if dusk_active or _defeated:
		return
	var want := pick_music(boss_alive > 0 or _expedition_boss, wave_alive > 0, in_dungeon, is_night())
	if want == music_state and is_instance_valid(_music):
		return
	var battle := want == Music.NIGHT_WAVE or want == Music.BOSS
	_switch_music(want, 0.0 if instant else (BATTLE_FADE if battle else MUSIC_FADE))


func current_music_id() -> String:
	return _current_id


static func resolve_music_id(state: int) -> String:
	var s := state
	for i in 2:
		var id: String = MUSIC_IDS.get(s, "")
		if id != "" and ResourceLoader.exists(SoundBank.loop_path(id)):
			return id
		if not MUSIC_FALLBACK.has(s):
			break
		s = MUSIC_FALLBACK[s]
	return ""


func _switch_music(state: int, fade: float) -> void:
	var id := resolve_music_id(state)
	if state == Music.DAY and ResourceLoader.exists(SoundBank.loop_path(_day_id)):
		id = _day_id
	if is_instance_valid(_music) and id == _current_id:
		music_state = state
		return
	var stream := SoundBank.load_loop(id)
	if stream == null:
		return
	if _music != null and (music_state == Music.DUNGEON or state == Music.DUNGEON):
		_resume_at[_current_id] = _music.get_playback_position()
	_fade_out_music(fade)
	music_state = state
	_current_id = id
	_music = AudioStreamPlayer.new()
	_music.name = "Music_" + id
	_music.stream = stream
	_music.bus = &"Music"
	_music_base_db = float(SoundBank.LOOPS[id].db)
	_music_gain = 0.0 if fade > 0.0 else 1.0
	_music.volume_linear = db_to_linear(_music_base_db) * _music_gain
	add_child(_music)
	_music.play(float(_resume_at.get(id, 0.0)))
	_resume_at.erase(id)
	if fade > 0.0:
		_music_fade = create_tween().set_ignore_time_scale(true)
		_music_fade.tween_property(self, "_music_gain", 1.0, fade).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _fade_out_music(sec: float) -> void:
	if _music_fade != null and _music_fade.is_valid():
		_music_fade.kill()
	music_state = Music.NONE
	_current_id = ""
	if _music == null:
		return
	if is_instance_valid(_music_old):
		_music_old.queue_free()
	_music_old = _music
	_music = null
	_music_old.name = "Fading_" + str(_music_old.get_instance_id())
	var fade := _music_old.create_tween().set_ignore_time_scale(true)
	fade.tween_property(_music_old, "volume_linear", 0.0, maxf(sec, 0.05)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	fade.tween_callback(_music_old.queue_free)


func _advance_day_track() -> void:
	if music_state != Music.DAY or not is_instance_valid(_music):
		return
	if _music.get_playback_position() < _music.stream.get_length() - MUSIC_FADE:
		return
	_day_id = "bgm_day_road" if _current_id == "bgm_day" else "bgm_day"
	_switch_music(Music.DAY, MUSIC_FADE)


func _start_loop(id: String) -> AudioStreamPlayer:
	var stream := SoundBank.load_loop(id)
	if stream == null:
		return null
	var p := AudioStreamPlayer.new()
	p.name = "Loop_" + id
	p.stream = stream
	p.bus = str(SoundBank.LOOPS[id].bus)
	p.volume_db = SILENT_DB
	add_child(p)
	p.play()
	return p


var _cue_db := 0.0


func _process(delta: float) -> void:
	var elapsed := delta / maxf(Engine.time_scale, 0.001)
	var cue_active := is_instance_valid(_cue) and _cue.playing
	_cue_db = move_toward(_cue_db, -8.0 if cue_active else 0.0, (45.0 if cue_active else 6.0) * elapsed)
	if _music != null:
		var duck := float(_audio.music_duck_db) if _audio != null else 0.0
		_music.volume_linear = db_to_linear(_music_base_db + minf(_cue_db, duck)) * _music_gain
		_advance_day_track()
	var outside := 0.0
	if is_instance_valid(_ambience):
		_ambience.update_mix(elapsed, in_dungeon)
		outside = _ambience.outside_db
	var night := is_night()
	if _amb_village != null:
		var target := float(SoundBank.LOOPS.amb_day_village.db) + outside if not night and not in_dungeon else SILENT_DB
		_amb_village.volume_db = move_toward(_amb_village.volume_db, target, 15.0 * elapsed)
	if _amb_night != null:
		var target := float(SoundBank.LOOPS.amb_night.db) + outside if night and not in_dungeon else SILENT_DB
		_amb_night.volume_db = move_toward(_amb_night.volume_db, target, 12.0 * elapsed)
	if _amb_portal != null:
		_amb_portal.volume_db = portal_volume_db() if not in_dungeon else SILENT_DB
	_scan_left -= elapsed
	if _scan_left <= 0.0:
		_scan_left = SCAN_INTERVAL
		_scan()
		refresh_music()


## 포탈 환경음 음량: 가장 가까운 포탈이 화면 중심에서 멀수록 작게.
func portal_volume_db() -> float:
	var base := float(SoundBank.LOOPS.amb_portal.db) + _portal_boost_db
	var ctrl := get_tree().get_first_node_in_group("camera_controller_3d") as Node3D
	var portals := _portals()
	if ctrl == null or portals.is_empty():
		return SILENT_DB
	var best := INF
	for p in portals:
		best = minf(best, WorldCoords3D.distance_xz((p as Node3D).global_position, ctrl.global_position))
	var k := clampf((best - PORTAL_NEAR) / (PORTAL_FAR - PORTAL_NEAR), 0.0, 1.0)
	return lerpf(base, SILENT_DB, k * k)


## 2026-11-16 성능: 포탈 노드는 한 번 찾아 둔다(매 프레임 월드 트리 전체를 find_child로 훑으면 80마리 웨이브에서 50→66fps 차이).
var _portal_cache: Array = []


## 2026-11-24 성능: 북쪽 포탈이 빠져 포탈이 1개라 "2개 찾으면 캐시" 조건이 안 맞아 매 프레임 월드를 다시 훑었다.
## 이제 찾은 게 있으면 그대로 쓰고, 없거나 사라졌을 때만 PORTAL_REFIND초마다 다시 찾는다.
const PORTAL_REFIND := 2.0
var _portal_refind_ms := -100000


func _portals() -> Array:
	var before := _portal_cache.size()
	_portal_cache = _portal_cache.filter(func(n): return is_instance_valid(n))
	if not _portal_cache.is_empty() and _portal_cache.size() == before:
		return _portal_cache
	var now := Time.get_ticks_msec()
	if now - _portal_refind_ms < int(PORTAL_REFIND * 1000.0):
		return _portal_cache
	_portal_refind_ms = now
	_portal_cache = _find_portals()
	return _portal_cache


func _find_portals() -> Array:
	var out := []
	var world := get_tree().get_first_node_in_group("natural_world_3d")
	if world == null:
		return out
	# 서쪽은 균열 그림 판이 화면 맞춤으로 남쪽에 밀려 있어, 판 대신 출현 지점 쪽 포탈 노드를 소리 위치로 쓴다.
	var west := world.get_parent().get_node_or_null("DistantPortal") if world.get_parent() != null else null
	if west is Node3D:
		out.append(west)
	var north := world.find_child("NorthVortex", true, false)
	if north is Node3D:
		out.append(north)
	return out


func _camera() -> Camera3D:
	var ctrl := get_tree().get_first_node_in_group("camera_controller_3d")
	if ctrl == null:
		return null
	if ctrl is Camera3D:
		return ctrl
	var c := ctrl.find_children("*", "Camera3D", true, false)
	return c[0] as Camera3D if not c.is_empty() else null


func _scan() -> void:
	_update_dungeon()
	var waves := 0
	var bosses := 0
	for e in get_tree().get_nodes_in_group("enemies_3d"):
		if not is_instance_valid(e) or e.is_queued_for_deletion() or e.get("alive") == false or not e.has_meta("tier"):
			continue
		if e is EnemyActor3D and not e.has_meta("_sfx_arrived"):
			_roar_if_boss(e)
		waves += 1
		if str(e.get_meta("tier")) == "boss":
			bosses += 1
	var spawner := get_tree().get_first_node_in_group("first_encounter_spawner_3d")
	if spawner != null and is_night():
		waves += int(spawner.surge_status().waiting)
	if wave_alive > 0 and waves == 0 and not dusk_active and not _defeated:
		_jingle("jingle_victory")
	wave_alive = waves
	boss_alive = bosses


## ---------------- 낮밤·웨이브 ----------------

func _on_phase_changed(phase: int, day: int) -> void:
	if _defeated:
		return
	if phase == 1:
		if wave_alive > 0:
			_play("event_night_bell")
			return
		start_dusk()
	else:
		_day_id = "bgm_day" if day % 2 == 1 else "bgm_day_road"
		_resume_at.clear()
		dusk_active = false
		_dusk_serial += 1
		_scan()
		_play("event_dawn_bell")
		if wave_alive == 0 and not in_dungeon and not is_instance_valid(_cue):
			_jingle("jingle_dawn")
		refresh_music()


func _on_wave_triggered(_wave_index: int, _night: int) -> void:
	# 같은 순간 낮밤 신호가 먼저/나중에 올 수 있어 한 프레임 미뤄 해질녘 연출 여부를 본다.
	call_deferred("_handle_wave")


func _handle_wave() -> void:
	if dusk_active:
		_wave_night_pending = true   # 해질녘 연출 끝에서 포탈 울림 → 나팔
	else:
		_play("event_wave_horn")
		refresh_music()


## 해질녘 연출. 단계마다 serial을 확인해 도중에 아침이 오면 멈춘다.
func start_dusk() -> void:
	_dusk_serial += 1
	var serial := _dusk_serial
	dusk_active = true
	var waves := get_node_or_null("/root/WaveManager")
	_wave_night_pending = waves != null and waves.has_method("is_wave_night") and waves.is_wave_night()
	_play("event_night_bell")
	_fade_out_music(DUSK_FADE)
	await _wait(DUSK_FADE + DUSK_SILENCE)
	if serial != _dusk_serial:
		return
	if _wave_night_pending:
		_play("event_portal_surge")
		var t := create_tween().set_ignore_time_scale(true)
		t.tween_property(self, "_portal_boost_db", PORTAL_SURGE_BOOST_DB, 0.8)
		t.tween_interval(2.0)
		t.tween_property(self, "_portal_boost_db", 0.0, 2.0)
		await _wait(SURGE_TO_HORN)
		if serial != _dusk_serial:
			return
		_play("event_wave_horn")
	_wave_night_pending = false
	dusk_active = false
	_scan()
	refresh_music()


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec, false, false, true).timeout


## ---------------- 노드 신호 연결 ----------------

func _on_node_added(node: Node) -> void:
	_wire(node)


func _wire(node: Node) -> void:
	if node == null or node.has_meta("_sfx_wired"):
		return
	if node is MercenaryActor3D:
		node.set_meta("_sfx_wired", true)
		node.attack_performed.connect(func(_t): _play(merc_attack_id(node), _pos(node)))
		node.died.connect(func(m): _play(merc_death_id(m), _pos(m)))
		node.hit_taken.connect(func(_a): _play("merc_hurt", _pos(node)))
	elif node is EnemyActor3D:
		node.set_meta("_sfx_wired", true)
		node.hit_taken.connect(func(_a): _play(enemy_hit_id(node), _pos(node)))
		node.died.connect(func(e): _play(enemy_death_id(e), _pos(e)))
		_roar_if_boss.call_deferred(node)   # tier 메타는 들어온 뒤에 붙을 수 있다
		node.attack_performed.connect(func(t):
			var sid := enemy_attack_id(node, t)
			if sid != "":
				_play(sid, _pos(t) if structure_hit_id(t) != "" else _pos(node)))
	elif node is CoreBuilding3D:
		node.set_meta("_sfx_wired", true)
		node.defense_failed.connect(_on_defense_failed)
	elif node is Gate3D:
		node.set_meta("_sfx_wired", true)
		node.breached.connect(func(g): _play("gate_breach", _pos(g)))
		node.gate_state_changed.connect(func(g, open): _play("gate_open" if open else "gate_close", _pos(g)))
	elif node is BaseButton:
		node.set_meta("_sfx_wired", true)
		node.pressed.connect(_on_button_pressed)
		node.mouse_entered.connect(func(): if not node.disabled: _play("ui_hover"))
	elif node is Farmer3D or node is Lumberjack3D:
		node.set_meta("_sfx_wired", true)
		if node is Farmer3D:
			node.work_anim_started.connect(func(_a): _play("work_farm", _pos(node)))
		node.carry_prop_changed.connect(func(attached, _r): if not attached: _play("resource_drop", _pos(node)))
	elif node is GhostSpawnMix:
		node.set_meta("_sfx_wired", true)
		node.ghost_spawned.connect(func(_id): _play("ghost_return"))
	elif node is WorldSelection3D:
		node.set_meta("_sfx_wired", true)
		node.selection_changed.connect(func(it): if it is MercenaryActor3D: _play("ui_select_unit"))
	elif node is UnitCommand3D:
		node.set_meta("_sfx_wired", true)
		node.units_selected.connect(func(): _play("ui_select_unit"))
		node.order_issued.connect(func(): _play("ui_command"))
	elif node is SaveGame3D:
		node.set_meta("_sfx_wired", true)
		node.saved.connect(func(_slot): _play("ui_save"))
	elif node is TacticalCommandUI3D:
		node.set_meta("_sfx_wired", true)
		node.command_issued.connect(func(_c, _a): _play("ui_command"))
	elif (node is Control or node is CanvasLayer) and node.get_script() != null:
		if node.is_node_ready():
			_wire_window(node)
		elif not node.has_meta("_sfx_win_wait"):
			node.set_meta("_sfx_win_wait", true)
			node.ready.connect(_wire_window.bind(node), CONNECT_ONE_SHOT)   # 그룹은 _ready에서 붙는다
	elif node.is_in_group("building_placement_3d") and node.has_signal("feedback"):
		node.set_meta("_sfx_wired", true)
		node.feedback.connect(_on_feedback)


func _wire_window(node: Node) -> void:
	if not is_instance_valid(node) or node.has_meta("_sfx_wired"):
		return
	# 원정·치료는 레이어 전체를 숨기지 않고 내부 창만 접는다.
	if node is ExpeditionUI3D or node is CareUI3D:
		var panel := node.get("_window") as Control
		if panel != null:
			node.set_meta("_sfx_wired", true)
			panel.visibility_changed.connect(func():
				_play("ui_open" if panel.visible else "ui_close")
				if node is ExpeditionUI3D:
					_update_dungeon()
					refresh_music())
		return
	if node is CanvasLayer:
		if node.is_in_group("options_menu"):
			node.set_meta("_sfx_wired", true)
			node.visibility_changed.connect(func(): _play("ui_open" if node.visible else "ui_close"))
		return
	for g in WINDOW_GROUPS:
		if node.is_in_group(g):
			node.set_meta("_sfx_wired", true)
			node.visibility_changed.connect(func(): _play("ui_open" if node.visible else "ui_close"))
			return


func _roar_if_boss(enemy: Node) -> void:
	if not is_instance_valid(enemy) or enemy.has_meta("_sfx_arrived"):
		return
	if enemy is EnemyActor3D and (not enemy.is_in_group("enemies_3d") or not enemy.alive):
		return
	enemy.set_meta("_sfx_arrived", true)
	if enemy.has_meta("tier") and str(enemy.get_meta("tier")) == "boss":
		_play("troll_roar", _pos(enemy))
	var sid: String = ARRIVAL_SFX.get(str(enemy.get("sprite_look")), "")
	if sid != "":
		_play(sid, _pos(enemy))


## 2026-12-10 새 몬스터가 나타날 때(종지기 공포 종 · 망령 울음).
const ARRIVAL_SFX := {"funeral_bellkeeper": "enemy_dread_bell", "wandering_wraith": "enemy_wraith_wail",
	"wolf": "wolf_howl", "goblin_warrior": "goblin_shout", "goblin_archer": "goblin_shout"}
## 2026-12-10 종류별 공격 소리(노트 11 §3-5). 여기 없는 원거리 역할은 enemy_arrow.
const ENEMY_ATTACK_SFX := {"corrupted_slime": "slime_squish", "giant_spider": "spider_hiss", "skeleton_warrior": "skeleton_rattle",
	"ghoul": "ghoul_moan", "the_watcher": "enemy_gaze"}


## 적이 칠 때: 구조물 재질 > 종류별 소리 > 원거리 화살 > 그 밖의 건물(유닛 아님) 피격.
static func enemy_attack_id(enemy: Node, target: Variant) -> String:
	var sid := structure_hit_id(target)
	if sid != "":
		return sid
	var look := str(enemy.get("sprite_look"))
	if ENEMY_ATTACK_SFX.has(look):
		return ENEMY_ATTACK_SFX[look]
	if int(enemy.get("role")) == MonsterRoles3D.Role.RANGED:
		return "enemy_arrow"
	if target is Node3D and is_instance_valid(target) and not (target as Node).is_in_group("mercenaries_3d"):
		return "building_hit"
	return ""


## 호위병(방패·갑옷)은 쇳소리, 나머지는 살.
static func enemy_hit_id(enemy: Node) -> String:
	return "hit_armor" if int(enemy.get("role")) == MonsterRoles3D.Role.GUARD else "hit_flesh"


var _threat_step := -1


## 위협도가 4단계(25%씩) 중 한 단계 올라설 때.
func _on_threat_changed(current: float, max_threat: float) -> void:
	var step := int(current / maxf(max_threat, 1.0) * 4.0)
	if _threat_step >= 0 and step > _threat_step:
		_play("event_threat_up")
	_threat_step = step


## 정예 용병은 영구 사망 종(merc_death), 부대 병사·성벽 궁수는 가벼운 소리(soldier_death).
static func merc_death_id(merc: Node) -> String:
	if merc != null and (merc.is_in_group("squad_actors_3d") or merc.is_in_group(WallGarrison3D.GROUP)):
		return "soldier_death"
	return "merc_death"


var _expedition_state := 0


## 원정 출발(대기 → 가는 길)·귀환(expedition_ended).
func _on_expedition_changed(ex: Node) -> void:
	var st := int(ex.get("state"))
	if _expedition_state == 0 and st == 1:
		_play("expedition_depart")
	_expedition_state = st
	_update_dungeon()
	refresh_music()


func _update_dungeon() -> void:
	in_dungeon = _encounter_open
	_expedition_boss = false
	if _expedition == null or not _expedition.state in [
			_expedition.State.CHOOSING, _expedition.State.IN_NODE, _expedition.State.NODE_DONE]:
		return
	var ui := get_tree().get_first_node_in_group("expedition_ui")
	if ui != null and not ui.is_open():
		return
	in_dungeon = true
	_expedition_boss = _expedition.state == _expedition.State.IN_NODE and _expedition.map != null \
		and _expedition.map.node_type(_expedition.current_node) == DungeonNodeMap.BOSS


func _on_expedition_end(summary: Dictionary) -> void:
	if summary.get("wiped", false):
		_jingle("jingle_defeat")
	elif summary.get("boss", false):
		_jingle("jingle_victory")
	else:
		_play("expedition_return")


func _on_dungeon_outcome(outcome: int, _id: String) -> void:
	if outcome == DungeonRuntime.Outcome.VICTORY:
		_jingle("jingle_victory")
	elif outcome == DungeonRuntime.Outcome.DEFEAT:
		_jingle("jingle_defeat")


func _on_defense_failed(_core: Node) -> void:
	_defeated = true
	_dusk_serial += 1
	dusk_active = false
	_fade_out_music(0.4)
	_jingle("jingle_defeat")


func _jingle(id: String) -> void:
	if _audio == null:
		return
	if is_instance_valid(_cue) and _cue.playing:
		if id != "jingle_defeat":
			return
		if _cue.get_meta("sound_id", "") == id:
			return
		_audio.stop_one_shot(_cue)
	_cue = _audio.play_id(id)


func _on_encounter(active: bool) -> void:
	_encounter_open = active
	_update_dungeon()
	refresh_music()


func _on_button_pressed() -> void:
	if _audio != null:
		_audio.play_ui_click()


func _on_feedback(text: String) -> void:
	var id := feedback_sound(text)
	if id != "":
		_play(id)


static func merc_attack_id(merc: Node) -> String:
	var data = merc.get("merc_data")
	if data == null:
		return "merc_sword_swing"
	match int(data.merc_class):
		MercenaryData.MercClass.ARCHER:
			return "merc_bow_shot"
		MercenaryData.MercClass.MAGE, MercenaryData.MercClass.HEALER:
			return "merc_magic_cast"
		MercenaryData.MercClass.WARRIOR:
			return "merc_hammer_swing"
		MercenaryData.MercClass.LANCER:
			return "merc_spear_thrust"
		MercenaryData.MercClass.ROGUE:
			return "merc_dagger"
	return "merc_sword_swing"


## 적이 친 대상이 구조물이면 그 재질 소리(2026-11-24): 성문 → hit_gate, 목책 → hit_palisade,
## 돌 성벽·거점 → hit_wall. 유닛이나 그 밖의 건물은 "".
static func structure_hit_id(target: Variant) -> String:
	if not (target is Node) or not is_instance_valid(target):
		return ""
	var t: Node = target
	if t is Gate3D or t.is_in_group("gates_3d"):
		return "hit_gate"
	if SiegeTarget3D.is_palisade(t):
		return "hit_palisade"
	if t is Wall3D or t is CoreBuilding3D or t.is_in_group(SiegeTarget3D.WALL_SEGMENT_GROUP):
		return "hit_wall"
	return ""


static func enemy_death_id(enemy: Node) -> String:
	if enemy != null and enemy.has_meta("tier") and str(enemy.get_meta("tier")) in ["boss", "elite"]:
		return "enemy_death_big"
	return "enemy_death_small"


## 건설 배치 안내문 → 소리. 성공은 건설음, 실패(자원 부족·위치 오류)는 오류음, 그 외 안내는 무음.
## (임시: 배치 코드에 성공/실패 신호가 따로 없어 안내문으로 구분한다.)
static func feedback_sound(text: String) -> String:
	var t := text.to_lower()
	for k in ["not enough", "invalid", "no ", "already", "unavailable", "부족", "불가", "없"]:
		if t.contains(k):
			return "ui_error"
	for k in [" built", "건설 완료", "removed"]:
		if t.contains(k):
			return "build_place"
	return ""


func _pos(n: Node) -> Variant:
	return (n as Node3D).global_position if n is Node3D and n.is_inside_tree() else null


func _play(id: String, pos: Variant = null) -> void:
	if _audio == null:
		return
	_audio.play_id(id, pos)
	if id == "enemy_death_big" and _audio.last_skip_reason == "missing":
		_audio.play_id("enemy_death_small", pos)
