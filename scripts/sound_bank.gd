extends RefCounted
class_name SoundBank

## 사운드 ID 표(2026-11-16, 노트 11 사운드 목록). 게임 코드는 AudioManager.play_id("work_chop", 위치)처럼 ID만 부른다.
## 파일: res://assets/audio/<dir>/<id>_NN.wav (NN = 01..n). 파일이 아직 없는 ID는 조용히 건너뛴다(정식 음원 대기).
##
## 필드: dir 폴더, n 변형 수, bus 버스, db 기본 음량, pitch 음높이 무작위 폭(±비율),
##       max 같은 ID 동시 재생 수, cd 같은 ID 최소 간격(초), pri 중요도(0 낮음·1 보통·2 높음), pos 화면 위치 반영 여부.
## 중요도 2(높음)는 동시 제한·쿨다운·화면 밖 생략을 무시하고 항상 울리며, 울릴 때 음악을 잠깐 낮춘다(더킹).

const PRI_LOW := 0
const PRI_NORMAL := 1
const PRI_HIGH := 2

const DEFS := {
	# UI
	"ui_click": {"dir": "ui", "n": 2, "bus": "UI", "db": -8.0, "pitch": 0.03, "max": 2, "cd": 0.03, "pri": 1, "pos": false},
	"ui_error": {"dir": "ui", "n": 1, "bus": "UI", "db": -6.0, "pitch": 0.0, "max": 1, "cd": 0.25, "pri": 1, "pos": false},
	"ui_command": {"dir": "ui", "n": 1, "bus": "UI", "db": -6.0, "pitch": 0.02, "max": 1, "cd": 0.08, "pri": 1, "pos": false},
	# 2026-11-30 P1-B (ElevenLabs 무료 테스트음): 관리 창 열기/닫기, 고용·강화 성공, 용병 고용
	"ui_open": {"dir": "ui", "n": 1, "bus": "UI", "db": -10.0, "pitch": 0.02, "max": 1, "cd": 0.1, "pri": 1, "pos": false},
	"ui_close": {"dir": "ui", "n": 1, "bus": "UI", "db": -11.0, "pitch": 0.02, "max": 1, "cd": 0.1, "pri": 1, "pos": false},
	"ui_confirm": {"dir": "ui", "n": 1, "bus": "UI", "db": -7.0, "pitch": 0.0, "max": 1, "cd": 0.15, "pri": 1, "pos": false},
	"hire_merc": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -5.0, "pitch": 0.0, "max": 1, "cd": 0.2, "pri": 1, "pos": false},
	# 생산
	"work_chop": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -10.0, "pitch": 0.06, "max": 3, "cd": 0.15, "pri": 0, "pos": true},
	"work_mine": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -13.0, "pitch": 0.06, "max": 3, "cd": 0.15, "pri": 0, "pos": true},
	"build_place": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -4.0, "pitch": 0.04, "max": 2, "cd": 0.1, "pri": 1, "pos": false},
	# 전투 — 아군
	"merc_sword_swing": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -9.0, "pitch": 0.08, "max": 4, "cd": 0.07, "pri": 0, "pos": true},
	"musket_shot": {"dir": "sfx", "n": 2, "bus": "SFX", "db": -9.0, "pitch": 0.1, "max": 5, "cd": 0.04, "pri": 1, "pos": true},   # 2026-12-04 란 무기고(합성음)
	"merc_bow_shot": {"dir": "sfx", "n": 2, "bus": "SFX", "db": -10.0, "pitch": 0.08, "max": 4, "cd": 0.07, "pri": 0, "pos": true},
	"merc_magic_cast": {"dir": "sfx", "n": 2, "bus": "SFX", "db": -11.0, "pitch": 0.05, "max": 3, "cd": 0.08, "pri": 0, "pos": true},
	"merc_death": {"dir": "sfx", "n": 1, "bus": "SFX", "db": 0.0, "pitch": 0.0, "max": 2, "cd": 0.0, "pri": 2, "pos": true},
	# 2026-11-24 ElevenLabs 테스트음(무료 요금제 — 출시 전 유료로 재생성). 전사=망치, 창병=창, 마법사 화염 스킬.
	"merc_hammer_swing": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -8.0, "pitch": 0.08, "max": 3, "cd": 0.08, "pri": 0, "pos": true},
	"merc_spear_thrust": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -9.0, "pitch": 0.08, "max": 4, "cd": 0.07, "pri": 0, "pos": true},
	"skill_fireball": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -6.0, "pitch": 0.05, "max": 2, "cd": 0.1, "pri": 1, "pos": true},
	# 적이 목책·성벽·성문을 칠 때
	"hit_palisade": {"dir": "sfx", "n": 3, "bus": "SFX", "db": -9.0, "pitch": 0.07, "max": 3, "cd": 0.12, "pri": 0, "pos": true},
	"hit_wall": {"dir": "sfx", "n": 3, "bus": "SFX", "db": -9.0, "pitch": 0.07, "max": 3, "cd": 0.12, "pri": 0, "pos": true},
	"hit_gate": {"dir": "sfx", "n": 3, "bus": "SFX", "db": -7.0, "pitch": 0.06, "max": 2, "cd": 0.15, "pri": 1, "pos": true},
	# 전투 — 적
	"hit_flesh": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -10.0, "pitch": 0.08, "max": 4, "cd": 0.06, "pri": 0, "pos": true},
	"enemy_death_small": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -9.0, "pitch": 0.08, "max": 4, "cd": 0.12, "pri": 0, "pos": true},
	"enemy_death_big": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -4.0, "pitch": 0.03, "max": 2, "cd": 0.12, "pri": 1, "pos": true},
	"troll_roar": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -2.0, "pitch": 0.0, "max": 1, "cd": 0.0, "pri": 2, "pos": true},
	# 게임 흐름
	"event_wave_horn": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -3.0, "pitch": 0.0, "max": 1, "cd": 0.0, "pri": 2, "pos": false},
	"event_night_bell": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -5.0, "pitch": 0.0, "max": 1, "cd": 0.0, "pri": 1, "pos": false},
	"event_dawn_bell": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -6.0, "pitch": 0.0, "max": 1, "cd": 0.0, "pri": 1, "pos": false},
	"event_portal_surge": {"dir": "sfx", "n": 1, "bus": "Ambient", "db": -3.0, "pitch": 0.0, "max": 1, "cd": 0.0, "pri": 1, "pos": false},
	"gate_breach": {"dir": "sfx", "n": 1, "bus": "SFX", "db": 0.0, "pitch": 0.0, "max": 1, "cd": 0.0, "pri": 2, "pos": true},
	"building_collapse": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -2.0, "pitch": 0.03, "max": 2, "cd": 0.0, "pri": 2, "pos": true},
	# 2026-12-10 새 순간(칩튠 합성 tools/audio/synth_skill_sfx.py, 노트 11 §11). 스킬은 ElementSkills3D가 속성·"sfx" 키로 고른다.
	"skill_lightning": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -7.0, "pitch": 0.05, "max": 2, "cd": 0.1, "pri": 1, "pos": true},
	"skill_ice": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -8.0, "pitch": 0.05, "max": 2, "cd": 0.1, "pri": 1, "pos": true},
	"skill_water": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -7.0, "pitch": 0.05, "max": 2, "cd": 0.1, "pri": 1, "pos": true},
	"skill_earth": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -6.0, "pitch": 0.05, "max": 2, "cd": 0.1, "pri": 1, "pos": true},
	"skill_wind": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -8.0, "pitch": 0.05, "max": 2, "cd": 0.1, "pri": 1, "pos": true},
	"skill_arrow_volley": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -8.0, "pitch": 0.05, "max": 2, "cd": 0.1, "pri": 1, "pos": true},
	"skill_void": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -7.0, "pitch": 0.03, "max": 2, "cd": 0.1, "pri": 1, "pos": true},
	"skill_void_collapse": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -4.0, "pitch": 0.02, "max": 1, "cd": 0.2, "pri": 1, "pos": true},
	"skill_knight_smash": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -5.0, "pitch": 0.04, "max": 2, "cd": 0.1, "pri": 1, "pos": true},
	"skill_knight_undying": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -4.0, "pitch": 0.0, "max": 1, "cd": 0.5, "pri": 1, "pos": true},
	"skill_blade_wave": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -7.0, "pitch": 0.06, "max": 3, "cd": 0.06, "pri": 1, "pos": true},
	"skill_execute": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -6.0, "pitch": 0.04, "max": 2, "cd": 0.1, "pri": 1, "pos": true},
	"skill_arcane_mark": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -7.0, "pitch": 0.02, "max": 1, "cd": 0.2, "pri": 1, "pos": true},
	"ballista_shot": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -7.0, "pitch": 0.06, "max": 2, "cd": 0.1, "pri": 0, "pos": true},
	"soldier_death": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -8.0, "pitch": 0.06, "max": 3, "cd": 0.12, "pri": 1, "pos": true},
	"torch_snuff": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -6.0, "pitch": 0.05, "max": 2, "cd": 0.12, "pri": 1, "pos": true},
	"enemy_dread_bell": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -4.0, "pitch": 0.0, "max": 1, "cd": 2.0, "pri": 1, "pos": true},
	"enemy_wraith_wail": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -12.0, "pitch": 0.08, "max": 2, "cd": 1.0, "pri": 0, "pos": true},
	"enemy_gaze": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -11.0, "pitch": 0.06, "max": 2, "cd": 0.3, "pri": 0, "pos": true},
	"expedition_depart": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -6.0, "pitch": 0.0, "max": 1, "cd": 0.5, "pri": 1, "pos": false},
	"expedition_return": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -6.0, "pitch": 0.0, "max": 1, "cd": 0.5, "pri": 1, "pos": false},
	# 2026-12-10 2차: 노트 11 §3 P2/P3 중 게임에 순간이 있는 것(같은 합성 스크립트).
	"ui_coin": {"dir": "ui", "n": 1, "bus": "UI", "db": -12.0, "pitch": 0.04, "max": 1, "cd": 0.2, "pri": 0, "pos": false},
	"ui_select_unit": {"dir": "ui", "n": 1, "bus": "UI", "db": -12.0, "pitch": 0.04, "max": 1, "cd": 0.08, "pri": 0, "pos": false},
	"ui_time_speed": {"dir": "ui", "n": 1, "bus": "UI", "db": -12.0, "pitch": 0.0, "max": 1, "cd": 0.1, "pri": 0, "pos": false},
	"ui_save": {"dir": "ui", "n": 1, "bus": "UI", "db": -10.0, "pitch": 0.0, "max": 1, "cd": 0.5, "pri": 1, "pos": false},
	"ui_hover": {"dir": "ui", "n": 1, "bus": "UI", "db": -24.0, "pitch": 0.03, "max": 1, "cd": 0.05, "pri": 0, "pos": false},
	"hire_worker": {"dir": "ui", "n": 1, "bus": "UI", "db": -8.0, "pitch": 0.0, "max": 1, "cd": 0.2, "pri": 1, "pos": false},
	"gate_open": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -9.0, "pitch": 0.04, "max": 1, "cd": 0.3, "pri": 1, "pos": true},
	"gate_close": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -8.0, "pitch": 0.04, "max": 1, "cd": 0.3, "pri": 1, "pos": true},
	"building_hit": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -10.0, "pitch": 0.07, "max": 3, "cd": 0.12, "pri": 0, "pos": true},
	"work_farm": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -14.0, "pitch": 0.06, "max": 2, "cd": 0.15, "pri": 0, "pos": true},
	"work_tree_fall": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -9.0, "pitch": 0.05, "max": 1, "cd": 0.3, "pri": 0, "pos": true},
	"resource_drop": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -14.0, "pitch": 0.06, "max": 2, "cd": 0.15, "pri": 0, "pos": true},
	"food_shortage": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -8.0, "pitch": 0.0, "max": 1, "cd": 10.0, "pri": 1, "pos": false},
	"merc_hurt": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -12.0, "pitch": 0.08, "max": 3, "cd": 0.12, "pri": 0, "pos": true},
	"ghost_return": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -7.0, "pitch": 0.0, "max": 1, "cd": 0.5, "pri": 1, "pos": false},
	"potion_drink": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -9.0, "pitch": 0.05, "max": 2, "cd": 0.15, "pri": 0, "pos": true},
	"hit_armor": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -11.0, "pitch": 0.08, "max": 4, "cd": 0.06, "pri": 0, "pos": true},
	"enemy_arrow": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -12.0, "pitch": 0.08, "max": 4, "cd": 0.07, "pri": 0, "pos": true},
	"wolf_howl": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -10.0, "pitch": 0.06, "max": 1, "cd": 4.0, "pri": 0, "pos": true},
	"goblin_shout": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -11.0, "pitch": 0.08, "max": 1, "cd": 4.0, "pri": 0, "pos": true},
	"slime_squish": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -13.0, "pitch": 0.1, "max": 2, "cd": 0.25, "pri": 0, "pos": true},
	"spider_hiss": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -13.0, "pitch": 0.08, "max": 2, "cd": 0.25, "pri": 0, "pos": true},
	"skeleton_rattle": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -13.0, "pitch": 0.08, "max": 2, "cd": 0.25, "pri": 0, "pos": true},
	"ghoul_moan": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -13.0, "pitch": 0.08, "max": 2, "cd": 0.4, "pri": 0, "pos": true},
	"event_threat_up": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -9.0, "pitch": 0.0, "max": 1, "cd": 1.0, "pri": 1, "pos": false},
	"event_scout_return": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -8.0, "pitch": 0.0, "max": 1, "cd": 0.5, "pri": 1, "pos": false},
	"jingle_victory": {"dir": "music", "n": 1, "bus": "Music", "db": -4.0, "pitch": 0.0, "max": 1, "cd": 0.0, "pri": 1, "pos": false},
}

## 반복 재생(음악·환경음). SoundEvents3D가 직접 관리한다.
const LOOPS := {
	"bgm_day": {"dir": "music", "bus": "Music", "db": -10.0},
	"bgm_night_calm": {"dir": "music", "bus": "Music", "db": -10.0},
	"bgm_night_wave": {"dir": "music", "bus": "Music", "db": -8.0},
	"bgm_boss": {"dir": "music", "bus": "Music", "db": -8.0},
	"bgm_dungeon": {"dir": "music", "bus": "Music", "db": -10.0},
	"amb_day_village": {"dir": "ambient", "bus": "Ambient", "db": -14.0},
	"amb_portal": {"dir": "ambient", "bus": "Ambient", "db": -6.0},
	"amb_night": {"dir": "ambient", "bus": "Ambient", "db": -18.0},
}


## 자동 로드 이름(AudioManager)을 직접 쓰면 단독 실행 스크립트에서 컴파일이 깨져서, 노드 경로로 찾아 울린다.
static func play(from: Node, id: String, pos: Variant = null) -> void:
	var audio := from.get_node_or_null("/root/AudioManager") if from != null and from.is_inside_tree() else null
	if audio != null:
		audio.play_id(id, pos)


static func get_def(id: String) -> Dictionary:
	return DEFS.get(id, {})


static func variant_path(dir: String, id: String, index: int) -> String:
	return "res://assets/audio/%s/%s_%02d.wav" % [dir, id, index]


## ID의 변형 음원 목록. 없는 파일은 빼고, 하나도 없으면 빈 배열.
static func load_variants(id: String) -> Array:
	var def := get_def(id)
	if def.is_empty():
		return []
	var out := []
	for i in range(1, int(def.get("n", 1)) + 1):
		var path := variant_path(str(def.dir), id, i)
		if ResourceLoader.exists(path):
			var s := load(path) as AudioStream
			if s != null:
				out.append(s)
	return out


## 반복 음원 하나(첫 변형). 반복 구간을 처음~끝으로 맞춘다. 없으면 null.
static func load_loop(id: String) -> AudioStream:
	var def: Dictionary = LOOPS.get(id, {})
	if def.is_empty():
		return null
	for ext in ["ogg", "wav"]:
		var path := "res://assets/audio/%s/%s_01.%s" % [def.dir, id, ext]
		if not ResourceLoader.exists(path):
			continue
		var s := load(path) as AudioStream
		if s is AudioStreamWAV:
			var w := s as AudioStreamWAV
			w.loop_mode = AudioStreamWAV.LOOP_FORWARD
			w.loop_begin = 0
			w.loop_end = int(w.get_length() * w.mix_rate)
		elif s is AudioStreamOggVorbis:
			(s as AudioStreamOggVorbis).loop = true
		return s
	return null
