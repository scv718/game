extends RefCounted
class_name SoundBank

## 사운드 ID 표(2026-11-16, 노트 11 사운드 목록). 게임 코드는 AudioManager.play_id("work_chop", 위치)처럼 ID만 부른다.
## 필드: dir 폴더, n 변형 수, bus 버스, db 기본 음량, pitch 음높이 무작위 폭(±비율),
##       max 같은 ID 동시 재생 수, cd 같은 ID 최소 간격(초), pri 중요도(0 낮음·1 보통·2 높음), pos 화면 위치 반영 여부.
## 중요도 2(높음)는 동시 제한·쿨다운·화면 밖 생략을 무시하고 항상 울리며, 울릴 때 음악을 잠깐 낮춘다(더킹).

const PRI_LOW := 0
const PRI_NORMAL := 1
const PRI_HIGH := 2

const DEFS := {
	"hire_worker": {"dir": "ui", "n": 1, "bus": "UI", "db": -8.0, "pitch": 0.0, "max": 1, "cd": 0.2, "pri": 1, "pos": false},
	"ui_click": {"dir": "ui", "n": 2, "bus": "UI", "db": -8.0, "pitch": 0.03, "max": 2, "cd": 0.03, "pri": 1, "pos": false},
	"ui_close": {"dir": "ui", "n": 1, "bus": "UI", "db": -8.0, "pitch": 0.02, "max": 1, "cd": 0.1, "pri": 1, "pos": false},
	"ui_coin": {"dir": "ui", "n": 2, "bus": "UI", "db": -12.0, "pitch": 0.04, "max": 1, "cd": 0.48, "pri": 0, "pos": false},
	"ui_command": {"dir": "ui", "n": 1, "bus": "UI", "db": -5.5, "pitch": 0.02, "max": 1, "cd": 0.08, "pri": 1, "pos": false},
	"ui_confirm": {"dir": "ui", "n": 1, "bus": "UI", "db": -7.0, "pitch": 0.0, "max": 1, "cd": 0.15, "pri": 1, "pos": false},
	"ui_error": {"dir": "ui", "n": 1, "bus": "UI", "db": -6.0, "pitch": 0.0, "max": 1, "cd": 0.25, "pri": 1, "pos": false},
	"ui_hover": {"dir": "ui", "n": 1, "bus": "UI", "db": -23.0, "pitch": 0.03, "max": 1, "cd": 0.15, "pri": 0, "pos": false},
	"ui_open": {"dir": "ui", "n": 1, "bus": "UI", "db": -8.0, "pitch": 0.02, "max": 1, "cd": 0.1, "pri": 1, "pos": false},
	"ui_save": {"dir": "ui", "n": 1, "bus": "UI", "db": -10.0, "pitch": 0.0, "max": 1, "cd": 0.5, "pri": 1, "pos": false},
	"ui_select_unit": {"dir": "ui", "n": 2, "bus": "UI", "db": -9.0, "pitch": 0.04, "max": 1, "cd": 0.08, "pri": 0, "pos": false},
	"ui_time_speed": {"dir": "ui", "n": 1, "bus": "UI", "db": -9.0, "pitch": 0.0, "max": 1, "cd": 0.1, "pri": 0, "pos": false},
	"ballista_shot": {"dir": "sfx", "n": 2, "bus": "SFX", "db": -7.0, "pitch": 0.06, "max": 2, "cd": 0.1, "pri": 0, "pos": true},
	"build_place": {"dir": "sfx", "n": 2, "bus": "SFX", "db": -6.5, "pitch": 0.04, "max": 2, "cd": 0.1, "pri": 1, "pos": false},
	"building_collapse": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -4.0, "pitch": 0.03, "max": 2, "cd": 0.0, "pri": 2, "pos": true},
	"building_hit": {"dir": "sfx", "n": 3, "bus": "SFX", "db": -12.0, "pitch": 0.049, "max": 3, "cd": 0.12, "pri": 0, "pos": true},
	"enemy_arrow": {"dir": "sfx", "n": 2, "bus": "SFX", "db": -12.0, "pitch": 0.08, "max": 4, "cd": 0.07, "pri": 0, "pos": true},
	"enemy_death_big": {"dir": "sfx", "n": 2, "bus": "SFX", "db": -7.0, "pitch": 0.03, "max": 2, "cd": 0.12, "pri": 1, "pos": true},
	"enemy_death_small": {"dir": "sfx", "n": 3, "bus": "SFX", "db": -12.0, "pitch": 0.049, "max": 4, "cd": 0.14, "pri": 0, "pos": true},
	"enemy_dread_bell": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -4.0, "pitch": 0.0, "max": 1, "cd": 2.0, "pri": 1, "pos": true},
	"enemy_gaze": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -11.0, "pitch": 0.06, "max": 2, "cd": 0.3, "pri": 0, "pos": true},
	"enemy_wraith_wail": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -12.0, "pitch": 0.08, "max": 2, "cd": 1.0, "pri": 0, "pos": true},
	"event_dawn_bell": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -5.5, "pitch": 0.0, "max": 1, "cd": 0.0, "pri": 1, "pos": false},
	"event_night_bell": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -5.0, "pitch": 0.0, "max": 1, "cd": 0.0, "pri": 1, "pos": false},
	"event_portal_surge": {"dir": "sfx", "n": 1, "bus": "Ambient", "db": -5.0, "pitch": 0.0, "max": 1, "cd": 0.0, "pri": 1, "pos": false},
	"event_scout_return": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -8.0, "pitch": 0.0, "max": 1, "cd": 0.5, "pri": 1, "pos": false},
	"event_threat_up": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -9.0, "pitch": 0.0, "max": 1, "cd": 1.0, "pri": 1, "pos": false},
	"event_wave_horn": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -3.0, "pitch": 0.0, "max": 1, "cd": 0.0, "pri": 2, "pos": false},
	"expedition_depart": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -6.0, "pitch": 0.0, "max": 1, "cd": 0.5, "pri": 1, "pos": false},
	"expedition_return": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -6.0, "pitch": 0.0, "max": 1, "cd": 0.5, "pri": 1, "pos": false},
	"food_shortage": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -8.0, "pitch": 0.0, "max": 1, "cd": 10.0, "pri": 1, "pos": false},
	"gate_breach": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -4.0, "pitch": 0.0, "max": 1, "cd": 0.0, "pri": 2, "pos": true},
	"gate_close": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -9.0, "pitch": 0.04, "max": 1, "cd": 0.3, "pri": 1, "pos": true},
	"gate_open": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -9.0, "pitch": 0.04, "max": 1, "cd": 0.3, "pri": 1, "pos": true},
	"ghost_return": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -7.0, "pitch": 0.0, "max": 1, "cd": 0.5, "pri": 1, "pos": false},
	"ghoul_moan": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -13.0, "pitch": 0.08, "max": 2, "cd": 0.4, "pri": 0, "pos": true},
	"goblin_shout": {"dir": "sfx", "n": 2, "bus": "SFX", "db": -11.0, "pitch": 0.08, "max": 1, "cd": 4.0, "pri": 0, "pos": true},
	"hire_merc": {"dir": "sfx", "n": 2, "bus": "UI", "db": -6.5, "pitch": 0.0, "max": 1, "cd": 0.2, "pri": 1, "pos": false},
	"hit_armor": {"dir": "sfx", "n": 3, "bus": "SFX", "db": -12.0, "pitch": 0.049, "max": 4, "cd": 0.06, "pri": 0, "pos": true},
	"hit_flesh": {"dir": "sfx", "n": 3, "bus": "SFX", "db": -12.0, "pitch": 0.049, "max": 4, "cd": 0.06, "pri": 0, "pos": true},
	"hit_gate": {"dir": "sfx", "n": 3, "bus": "SFX", "db": -7.0, "pitch": 0.06, "max": 2, "cd": 0.15, "pri": 1, "pos": true},
	"hit_palisade": {"dir": "sfx", "n": 3, "bus": "SFX", "db": -12.0, "pitch": 0.07, "max": 3, "cd": 0.12, "pri": 0, "pos": true},
	"hit_wall": {"dir": "sfx", "n": 3, "bus": "SFX", "db": -12.0, "pitch": 0.07, "max": 3, "cd": 0.12, "pri": 0, "pos": true},
	"merc_bow_shot": {"dir": "sfx", "n": 3, "bus": "SFX", "db": -12.0, "pitch": 0.049, "max": 4, "cd": 0.07, "pri": 0, "pos": true},
	"merc_dagger": {"dir": "sfx", "n": 3, "bus": "SFX", "db": -12.0, "pitch": 0.049, "max": 4, "cd": 0.07, "pri": 0, "pos": true},
	"merc_death": {"dir": "sfx", "n": 2, "bus": "SFX", "db": -2.5, "pitch": 0.0, "max": 2, "cd": 0.0, "pri": 2, "pos": true},
	"merc_hammer_swing": {"dir": "sfx", "n": 2, "bus": "SFX", "db": -12.0, "pitch": 0.08, "max": 3, "cd": 0.08, "pri": 0, "pos": true},
	"merc_hurt": {"dir": "sfx", "n": 3, "bus": "SFX", "db": -13.0, "pitch": 0.049, "max": 3, "cd": 0.175, "pri": 0, "pos": true},
	"merc_magic_cast": {"dir": "sfx", "n": 2, "bus": "SFX", "db": -12.0, "pitch": 0.05, "max": 3, "cd": 0.08, "pri": 0, "pos": true},
	"merc_spear_thrust": {"dir": "sfx", "n": 2, "bus": "SFX", "db": -12.0, "pitch": 0.08, "max": 4, "cd": 0.07, "pri": 0, "pos": true},
	"merc_sword_swing": {"dir": "sfx", "n": 3, "bus": "SFX", "db": -12.0, "pitch": 0.049, "max": 4, "cd": 0.07, "pri": 0, "pos": true},
	"musket_shot": {"dir": "sfx", "n": 3, "bus": "SFX", "db": -11.0, "pitch": 0.054, "max": 4, "cd": 0.067, "pri": 1, "pos": true},
	"potion_drink": {"dir": "sfx", "n": 2, "bus": "SFX", "db": -9.0, "pitch": 0.05, "max": 2, "cd": 0.15, "pri": 0, "pos": true},
	"resource_drop": {"dir": "sfx", "n": 2, "bus": "SFX", "db": -14.0, "pitch": 0.06, "max": 2, "cd": 0.15, "pri": 0, "pos": true},
	"skeleton_rattle": {"dir": "sfx", "n": 2, "bus": "SFX", "db": -13.0, "pitch": 0.08, "max": 2, "cd": 0.25, "pri": 0, "pos": true},
	"skill_arcane_mark": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -7.0, "pitch": 0.02, "max": 1, "cd": 0.2, "pri": 1, "pos": true},
	"skill_arrow_volley": {"dir": "sfx", "n": 2, "bus": "SFX", "db": -9.0, "pitch": 0.05, "max": 2, "cd": 0.1, "pri": 1, "pos": true},
	"skill_axe": {"dir": "sfx", "n": 2, "bus": "SFX", "db": -9.0, "pitch": 0.06, "max": 3, "cd": 0.06, "pri": 1, "pos": true},
	"skill_blade_wave": {"dir": "sfx", "n": 3, "bus": "SFX", "db": -9.0, "pitch": 0.06, "max": 3, "cd": 0.06, "pri": 1, "pos": true},
	"skill_dagger": {"dir": "sfx", "n": 2, "bus": "SFX", "db": -9.0, "pitch": 0.06, "max": 3, "cd": 0.06, "pri": 1, "pos": true},
	"skill_earth": {"dir": "sfx", "n": 2, "bus": "SFX", "db": -6.0, "pitch": 0.05, "max": 2, "cd": 0.1, "pri": 1, "pos": true},
	"skill_execute": {"dir": "sfx", "n": 2, "bus": "SFX", "db": -7.0, "pitch": 0.04, "max": 2, "cd": 0.1, "pri": 1, "pos": true},
	"skill_fire_wall": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -7.5, "pitch": 0.027, "max": 2, "cd": 0.27, "pri": 1, "pos": true},
	"skill_fireball": {"dir": "sfx", "n": 2, "bus": "SFX", "db": -8.5, "pitch": 0.05, "max": 2, "cd": 0.1, "pri": 1, "pos": true},
	"skill_frost_field": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -7.5, "pitch": 0.027, "max": 2, "cd": 0.27, "pri": 1, "pos": true},
	"skill_ice": {"dir": "sfx", "n": 2, "bus": "SFX", "db": -8.5, "pitch": 0.05, "max": 2, "cd": 0.1, "pri": 1, "pos": true},
	"skill_knight_smash": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -7.5, "pitch": 0.04, "max": 2, "cd": 0.1, "pri": 1, "pos": true},
	"skill_knight_undying": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -7.0, "pitch": 0.0, "max": 1, "cd": 0.5, "pri": 1, "pos": true},
	"skill_lightning": {"dir": "sfx", "n": 2, "bus": "SFX", "db": -8.5, "pitch": 0.05, "max": 2, "cd": 0.1, "pri": 1, "pos": true},
	"skill_shadow_decoy": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -8.5, "pitch": 0.027, "max": 2, "cd": 0.27, "pri": 1, "pos": true},
	"skill_shield": {"dir": "sfx", "n": 2, "bus": "SFX", "db": -9.0, "pitch": 0.06, "max": 3, "cd": 0.06, "pri": 1, "pos": true},
	"skill_storm": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -7.5, "pitch": 0.027, "max": 2, "cd": 0.27, "pri": 1, "pos": true},
	"skill_tide": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -7.5, "pitch": 0.027, "max": 2, "cd": 0.27, "pri": 1, "pos": true},
	"skill_void": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -7.0, "pitch": 0.03, "max": 2, "cd": 0.1, "pri": 1, "pos": true},
	"skill_void_collapse": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -7.0, "pitch": 0.02, "max": 1, "cd": 0.2, "pri": 1, "pos": true},
	"skill_water": {"dir": "sfx", "n": 2, "bus": "SFX", "db": -8.5, "pitch": 0.05, "max": 2, "cd": 0.1, "pri": 1, "pos": true},
	"skill_wind": {"dir": "sfx", "n": 2, "bus": "SFX", "db": -8.5, "pitch": 0.05, "max": 2, "cd": 0.1, "pri": 1, "pos": true},
	"slime_squish": {"dir": "sfx", "n": 2, "bus": "SFX", "db": -13.0, "pitch": 0.1, "max": 2, "cd": 0.25, "pri": 0, "pos": true},
	"soldier_death": {"dir": "sfx", "n": 2, "bus": "SFX", "db": -8.0, "pitch": 0.06, "max": 3, "cd": 0.12, "pri": 1, "pos": true},
	"spider_hiss": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -13.0, "pitch": 0.08, "max": 2, "cd": 0.25, "pri": 0, "pos": true},
	"torch_snuff": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -6.0, "pitch": 0.05, "max": 2, "cd": 0.12, "pri": 1, "pos": true},
	"troll_roar": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -4.0, "pitch": 0.0, "max": 1, "cd": 0.0, "pri": 2, "pos": true},
	"wolf_howl": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -10.0, "pitch": 0.06, "max": 1, "cd": 4.0, "pri": 0, "pos": true},
	"work_chop": {"dir": "sfx", "n": 3, "bus": "SFX", "db": -13.0, "pitch": 0.049, "max": 3, "cd": 0.23, "pri": 0, "pos": true},
	"work_farm": {"dir": "sfx", "n": 2, "bus": "SFX", "db": -14.0, "pitch": 0.06, "max": 2, "cd": 0.15, "pri": 0, "pos": true},
	"work_mine": {"dir": "sfx", "n": 3, "bus": "SFX", "db": -13.0, "pitch": 0.049, "max": 3, "cd": 0.23, "pri": 0, "pos": true},
	"work_tree_fall": {"dir": "sfx", "n": 1, "bus": "SFX", "db": -9.0, "pitch": 0.05, "max": 1, "cd": 0.3, "pri": 0, "pos": true},
	"jingle_dawn": {"dir": "music", "n": 1, "bus": "Music", "db": -7.0, "pitch": 0.0, "max": 1, "cd": 0.0, "pri": 1, "pos": false},
	"jingle_defeat": {"dir": "music", "n": 1, "bus": "Music", "db": -3.0, "pitch": 0.0, "max": 1, "cd": 0.0, "pri": 1, "pos": false},
	"jingle_victory": {"dir": "music", "n": 1, "bus": "Music", "db": -5.5, "pitch": 0.0, "max": 1, "cd": 0.0, "pri": 1, "pos": false},
}

const LOOPS := {
	"bgm_title": {"dir": "music", "bus": "Music", "db": -5.5},
	"bgm_day": {"dir": "music", "bus": "Music", "db": -6.5},
	"bgm_day_road": {"dir": "music", "bus": "Music", "db": -6.5},
	"bgm_night_calm": {"dir": "music", "bus": "Music", "db": -6.5},
	"bgm_night_wave": {"dir": "music", "bus": "Music", "db": -7.5},
	"bgm_boss": {"dir": "music", "bus": "Music", "db": -7.0},
	"bgm_dungeon": {"dir": "music", "bus": "Music", "db": -6.0},
	"amb_day_village": {"dir": "ambient", "bus": "Ambient", "db": -12.5},
	"amb_night": {"dir": "ambient", "bus": "Ambient", "db": -14.0},
	"amb_portal": {"dir": "ambient", "bus": "Ambient", "db": -10.0},
	"amb_forest": {"dir": "ambient", "bus": "Ambient", "db": -12.0},
	"amb_river": {"dir": "ambient", "bus": "Ambient", "db": -11.0},
	"amb_corruption": {"dir": "ambient", "bus": "Ambient", "db": -12.0},
	"amb_dungeon": {"dir": "ambient", "bus": "Ambient", "db": -12.0},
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


static func loop_path(id: String) -> String:
	var def: Dictionary = LOOPS.get(id, {})
	if def.is_empty():
		return ""
	return "res://assets/audio/%s/%s_01.ogg" % [def.dir, id]


static func load_loop(id: String) -> AudioStreamOggVorbis:
	var path := loop_path(id)
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	var stream := load(path) as AudioStreamOggVorbis
	if stream != null:
		stream.loop = true
	return stream
