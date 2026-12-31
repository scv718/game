extends RefCounted
class_name ElementSkills3D

## 속성 스킬(2026-12-01 사용자 확정, 노트 02 결정 기록).
## - 캐릭터(외형)마다 속성이 정해져 있다. 속성이 배정되지 않은 사격 직업은 예전 등급 스킬(RangedSkills3D.SKILLS)을 쓴다.
## - 2026-12-04 사용자 확정: 정예마다 스킬 5칸. 1 패시브 · 2 액티브 · 3 액티브 · 4 패시브 · 5 액티브(SLOT_KINDS).
##   등급이 고유 칸 수를 정한다(UNIQUE_SLOTS, 고유는 패시브 칸부터). 나머지는 속성 공용 스킬.
##   공용 액티브 3칸(2·3·5)의 단계는 예전 등급표(SLOT_TIERS) 그대로. 고유 스킬이 아직 없는 캐릭터의 고유 칸은 공용으로 채운다.
## - 단계: basic(기본, 속성마다 3개) · mid(중급) · high(상급). 궁극은 아직 없다.
## - 2026-12-09 사용자: 자연 속성은 없앤다(스킬 5종·가시덤불 3D 제거, 그림 파일은 남김).
## - 2026-12-09 바람·대지 스킬 추가. 2026-12-13 노엘에게 바람, 테오·하람에게 대지 배정.

const VFX := preload("res://scripts/vfx_player_3d.gd")
const BashCue := preload("res://scripts/vfx/bash_cue.gd")
const FX := preload("res://scripts/vfx/skill_playback.gd")
const FOE_FALL := preload("res://scripts/vfx/foe_fall.gd")
const MARKS := preload("res://scripts/vfx/battle_marks.gd")
const METEOR := preload("res://scripts/vfx/skill_meteor.gd")
const FIRE_BARRIER := preload("res://scripts/vfx/skill_fire_barrier.gd")
const PRO := preload("res://scripts/vfx/skill_pro.gd")
const SHADOW_DECOY := preload("res://scripts/shadow_decoy_3d.gd")
const FRACTURE := preload("res://scripts/weakness_fracture_3d.gd")
const LOW_SMOKE := preload("res://scripts/low_smoke_3d.gd")
const RETREAT_WEDGE := preload("res://scripts/retreat_wedge_3d.gd")
const SIDESTEP := preload("res://scripts/sidestep_thrust_3d.gd")
const SPLIT_RIDGE := preload("res://scripts/split_ridge_3d.gd")
const VOLLEY_CORDON := preload("res://scripts/volley_cordon_3d.gd")
const IRON_STANDARD := preload("res://scripts/iron_standard_3d.gd")
const BRACE := preload("res://scripts/brace_strike_3d.gd")
const COVER := preload("res://scripts/cover_uppercut_3d.gd")
const WEIGHT_BREAK := preload("res://scripts/weight_break_3d.gd")
const FIXED_SHOT := preload("res://scripts/fixed_shot_3d.gd")
const SIEGE_WEDGE := preload("res://scripts/siege_wedge_3d.gd")
const BURN_TICKS := preload("res://scripts/burn_ticks_3d.gd")
const EMBER_TRANSFER := preload("res://scripts/ember_transfer_3d.gd")
const ECLIPSE_SUTURE := preload("res://scripts/eclipse_suture_3d.gd")
const FROST_BOLT := preload("res://scripts/frost_trace_bolt_3d.gd")
const LEGEND := preload("res://scripts/legendary_kits_3d.gd")
const RANKS := preload("res://scripts/skill_ranks_3d.gd")

const LOOK_ELEMENTS := {
	"greatstaff_mage": "water", "mothbound_scholar": "water", "w2_spark_girl": "water",
	"f1_tsundere": "fire", "m1_lighter": "fire",
	"s2_tempest_witch": "lightning", "moon_selene": "lightning",
	"dusk_cartographer": "wind", "temple_healer": "ice", "battle_medic": "earth", "rune_artificer": "earth",
	"navy_musketeer": "arcane",  # 2026-12-04 란 전용(마탄: 등 뒤 마법진 + 떠오른 조총)
	"immortal_knight": "void",  # 2026-12-06 발테르(무속성, ImmortalKnight3D)
	"kardin_blade": "void",  # 2026-12-06 카르딘(무속성, KardinBlade3D)
}
const ELEMENT_NAMES := {"lightning": "번개", "fire": "불", "water": "물", "ice": "얼음", "earth": "대지", "wind": "바람", "arcane": "마탄", "void": "무속성"}
const ELEMENT_COLORS := {"lightning": Color("c69bff"), "fire": Color("ffb066"), "water": Color("7cc8ff"), "ice": Color("bfeaff"), "earth": Color("c8a070"), "wind": Color("cfe3d6"), "arcane": Color("ffd27a"), "void": Color("b48cff")}
## shortcut: 레벨 상한·경험치가 미정이라 지금 최대 Lv10 안에서 임시로 1·3·5·7·10. 레벨 체계가 정해지면 바꾼다.
const UNLOCK_LEVELS := [1, 3, 5, 7, 10]
const SLOT_KINDS := ["passive", "active", "active", "passive", "active"]
const ACTIVE_SLOTS := [1, 2, 4]
## 등급별 고유 칸(칸 번호 0~4). 일반 5/0 · 레어 4/1 · 유니크 3/2 · 에픽 2/3 · 레전더리 0/5.
const UNIQUE_SLOTS := {"common": [], "rare": [0], "unique": [0, 3], "epic": [0, 3, 4], "legendary": [0, 1, 2, 3, 4]}
## 캐릭터 고유 스킬(칸 번호 → 스킬 id). 여기 없는 고유 칸은 공용으로 채운다.
const LOOK_SKILLS := {
	"navy_musketeer": {0: "r_arsenal", 1: "r_sentence", 2: "r_barrage", 3: "r_zone", 4: "r_judgment"},
	"immortal_knight": {0: "k_aegis", 1: "k_counter", 2: "k_smash", 3: "k_oath", 4: "k_undying"},
	"kardin_blade": {0: "c_instinct", 1: "c_wave", 2: "c_execute", 3: "c_afterimage", 4: "c_behead"},
}
## 검사 외형별 Lv1·3·5·7·10 무기 기술. 등급과 관계없이 같은 외형은 같은 기술을 쓴다.
const SWORDSMAN_SKILLS := {
	"rustcloak_swordsman": ["sword_mastery", "sword_quick_cut", "sword_sweep", "sword_focus", "sword_heavy_cut"],
	"rose_sash_duelist": ["sword_mastery", "sword_lunge", "sword_pierce", "sword_focus", "sword_finisher"],
	"night_courier": ["sword_mastery", "sword_quick_cut", "sword_hamstring", "sword_focus", "sword_pierce"],
	"mountain_warder": ["sword_mastery", "sword_pommel", "sword_heavy_cut", "sword_focus", "sword_round_cut"],
	"crimson_berserker": ["sword_mastery", "sword_heavy_cut", "sword_round_cut", "sword_focus", "sword_finisher"],
	"fortress_guardian": ["sword_mastery", "sword_pommel", "sword_sweep", "sword_focus", "sword_hold_line"],
	"iron_vanguard": ["sword_mastery", "sword_lunge", "sword_sweep", "sword_focus", "sword_pierce"],
	"shield_bulwark": ["sword_mastery", "sword_shield_bash", "sword_shield_push", "sword_focus", "sword_hold_line"],
	"m1_bastard": ["sword_mastery", "sword_quick_cut", "sword_heavy_cut", "sword_focus", "sword_finisher"],
	"m2_veteran": ["sword_mastery", "sword_pommel", "sword_pierce", "sword_focus", "sword_heavy_cut"],
	"m3_knight": ["sword_mastery", "sword_lunge", "sword_hold_line", "sword_focus", "sword_finisher"],
	"f2_wanderer": ["sword_mastery", "sword_quick_cut", "sword_hamstring", "sword_focus", "sword_round_cut"],
}
## 궁수 외형별 Lv1·3·5·7·10 궁술(2026-12-16). 세오는 쇠뇌라 한 발이 무거운 쪽, 비앙(예전 저장)은 여러 발 쪽.
## 표에 없는 궁수 외형은 예전 등급 스킬(RangedSkills3D)을 쓴다. 남은 기술(다리 쏘기·발묶음·일제 사격)은 새 궁수 몫.
const ARCHER_SKILLS := {
	"feather_orbin": ["bow_legend_read", "bow_legend_heel", "bow_legend_guide", "bow_legend_survey", "bow_legend_cordon"],
	"crossbow_ranger": ["bow_mastery", "bow_aimed", "bow_pierce", "bow_watch", "bow_snipe"],
	"beastkin_archer": ["bow_mastery", "bow_split", "bow_fan", "bow_focus", "bow_rain"],
}
const CLASS_LOADOUTS := {
	MercenaryData.MercClass.SWORDSMAN: SWORDSMAN_SKILLS,
	MercenaryData.MercClass.ARCHER: ARCHER_SKILLS,
	MercenaryData.MercClass.MAGE: {"f1_tsundere": ["p_mastery", "f_lance", "f_blockade", "p_focus", "f_ignite"]},
	MercenaryData.MercClass.WARRIOR: {
		"shortwand_elven_mage": ["sword_mastery", "axe_hook", "axe_sunder", "arms_focus", "axe_rend"],
		"banner_harna": ["axe_legend_ranks", "axe_legend_lead", "axe_legend_beat", "axe_legend_reply", "axe_iron_standard"],
	},
	MercenaryData.MercClass.LANCER: {"polearm_lancer": ["sword_mastery", "sword_lunge", "sword_pommel", "arms_focus", "sword_pierce"]},
	MercenaryData.MercClass.ROGUE: {"dagger_shadow_scout": ["sword_mastery", "dagger_twin", "dagger_slow", "arms_focus", "dagger_interrupt"]},
}
const ARROW_COLOR := Color("ffd27a")
## 등급별 공용 액티브 단계.
const SLOT_TIERS := {
	"common": ["basic", "basic", "basic"], "rare": ["basic", "basic", "mid"], "unique": ["basic", "mid", "mid"],
	"epic": ["basic", "mid", "high"], "legendary": ["mid", "high", "high"],
}
## 중급이 하나뿐인 불·번개 유니크의 마지막 칸에 넣을 미사용 기본 기술.
const UNIQUE_MID_FALLBACKS := {"fire": "f_ignite", "lightning": "l_shock"}
## 레벨업: 정예가 밤을 넘기면 아침에 1 오른다(MercenaryRoster3D). 최대 레벨.
const MAX_LEVEL := 10
const TIER_NAMES := {"basic": "기본", "mid": "중급", "high": "상급", "passive": "패시브", "unique": "고유"}

## kind: single(한 명) · proj_aoe(맞은 자리 소폭발) · self_aoe(시전자 주변) · area(가장 붐비는 곳) · chain(튀는 번개)
##       cone(앞 부채꼴) · line(직선 관통)
## delay: 피해가 들어가는 시점(초, 그림이 땅에 닿을 때)
## 효과: stun(초) · slow([배율, 초]) · burn([초당 피해 배율, 초]) · push(밀어내는 거리) · pull(끌어모으기)
## power는 정예 공격력 배수. 수치는 프로토타입(조정 가능).
const SKILLS := {
	# 번개 — 순간 피해·경직·연쇄
	"l_bolt": {"name": "전격탄", "element": "lightning", "tier": "basic", "kind": "single", "power": 1.7, "cooldown": 5.0, "proj": "bolt_lightning", "hit": "fx_spark_hit", "light": [0.75, 0.5, 1.0, 5.0, 5.0, 0.0, 0.3]},
	"l_shock": {"name": "전기 충격", "element": "lightning", "tier": "basic", "kind": "single", "power": 1.2, "stun": 0.8, "cooldown": 7.0, "hit": "chain_hit", "light": [0.75, 0.5, 1.0, 6.0, 5.0, 0.0, 0.3]},
	"l_discharge": {"name": "방전", "element": "lightning", "tier": "basic", "kind": "self_aoe", "power": 1.0, "radius": 4.0, "cooldown": 8.0, "vfx": "fx_discharge", "hit": "chain_hit", "light": [0.75, 0.5, 1.0, 10.0, 9.0, 0.08, 0.5]},
	"l_chain": {"name": "라이트닝 체인", "element": "lightning", "tier": "mid", "kind": "chain", "power": 1.6, "count": 6, "cooldown": 10.0, "vfx": "chain_strike", "hit": "chain_hit", "light": [0.75, 0.5, 1.0, 3.0, 4.0, 0.0, 0.3]},  # 2026-12-23 번개 줄기가 먼저 보이게 광채판·화면 물듦 없이 작게
	"l_storm": {"name": "보라 낙뢰", "element": "lightning", "tier": "high", "kind": "area", "power": 2.6, "radius": 5.5, "stun": 0.5, "delay": 0.3, "cooldown": 15.0, "vfx": "aoe_lightning", "sfx": "skill_storm", "ground3d": "storm"},
	# 불 — 폭발·화상·지속 범위
	"f_lance": {"name": "화염창", "element": "fire", "tier": "basic", "kind": "single", "power": 2.0, "cooldown": 6.0, "hit": "fire_lance_rare", "light": [1.0, 0.55, 0.2, 6.0, 5.0, 0.0, 0.4]},
	"f_fireball": {"name": "화염구", "element": "fire", "tier": "basic", "kind": "proj_aoe", "power": 1.4, "radius": 2.5, "cooldown": 7.0, "proj": "bolt_fireball", "vfx": "fx_fire_burst", "mark": [0.14, 0.08, 0.05, 1.6, 1.5], "light": [1.0, 0.55, 0.2, 10.0, 7.0, 0.06, 0.6]},
	"f_ignite": {"name": "발화", "element": "fire", "tier": "basic", "kind": "single", "power": 0.8, "burn": [0.5, 4.0], "cooldown": 7.0, "hit": "fx_burn", "light": [1.0, 0.55, 0.2, 4.0, 4.0, 0.0, 0.6]},
	"f_ember_transfer": {"name": "불씨 전이", "element": "fire", "tier": "mid", "kind": "ember_transfer", "candidate": true,
		"power": 1.25, "tick_power": 0.22, "ticks": 2, "radius": 3.6, "hop_time": 0.16, "cooldown": 8.0, "sfx": "skill_fireball",
		"note": "화상이 남은 적을 공격하고 가장 가까운 불타지 않는 적 하나에게 불씨를 옮긴다. 옮겨 붙은 불은 다시 번지지 않는다."},
	"f_wall": {"name": "불장막", "element": "fire", "tier": "mid", "kind": "area", "power": 1.3, "radius": 4.5, "burn": [0.35, 3.0], "cooldown": 11.0, "vfx": "aoe_fire_wall", "sfx": "skill_fire_wall", "mark": [0.14, 0.08, 0.05, 4.0, 2.5], "light": [1.0, 0.55, 0.2, 10.0, 11.0, 0.06, 1.6]},
	"f_blockade": {"name": "화염 봉쇄", "element": "fire", "tier": "unique", "kind": "fire_barrier", "sfx": "skill_fire_wall", "power": 0.82, "burn": [0.31, 3.0], "width": 10.0, "depth": 3.2, "duration": 3.0, "cooldown": 11.0, "note": "3초 동안 가로로 이어진 불길. 불길에 닿은 적은 한 번 화상을 입는다."},
	"f_meteor": {"name": "메테오", "element": "fire", "tier": "high", "kind": "area", "power": 3.0, "radius": 6.0, "delay": 0.75, "cooldown": 16.0, "vfx": "aoe_meteor", "ground3d": "meteor"},
	# 물 — 밀치기·끌어모으기·관통(진형 붕괴)
	"w_bolt": {"name": "물탄", "element": "water", "tier": "basic", "kind": "single", "power": 1.6, "cooldown": 5.0, "proj": "bolt_water", "hit": "fx_water_splash"},
	"w_spray": {"name": "물보라", "element": "water", "tier": "basic", "kind": "cone", "power": 1.0, "reach": 9.0, "angle": 70.0, "cooldown": 7.0, "vfx": "water_spray", "hit": "fx_water_splash_small"},
	"w_jet": {"name": "물줄기", "element": "water", "tier": "basic", "kind": "line", "power": 1.2, "count": 6, "width": 1.4, "cooldown": 7.0, "proj": "bolt_water_jet", "hit": "fx_water_splash_small"},
	"w_geyser": {"name": "물기둥", "element": "water", "tier": "mid", "kind": "single", "power": 1.8, "stun": 1.5, "cooldown": 9.0, "hit": "water_geyser", "mark": [0.1, 0.2, 0.35, 1.4, 2.0]},
	"w_wave": {"name": "해일", "element": "water", "tier": "mid", "kind": "wave_zone", "sfx": "skill_tide", "power": 1.4, "reach": 11.0, "width": 28.0, "depth": 22.0, "push": 5.0, "delay": 0.4, "travel": 0.88, "cooldown": 13.0},  # 2026-12-24 쿨 11→13(사용자 승인). 2026-12-23 범위 10.8x7.5→20x16→28x22(v3, 사용자 "더 커도 괜찮아"), 솟음 0.4초·달림 0.88초(평균 초속 25m, 가속)
	"w_vortex": {"name": "소용돌이", "element": "water", "tier": "high", "kind": "area", "power": 2.2, "radius": 5.5, "pull": true, "cooldown": 15.0, "vfx": "water_vortex", "sfx": "skill_tide", "mark": [0.1, 0.2, 0.35, 4.5, 2.5]},
	# 얼음 — 감속·빙결(진격 저지)
	"i_lance": {"name": "서리창", "element": "ice", "tier": "basic", "kind": "single", "power": 1.8, "slow": [0.6, 2.0], "cooldown": 6.0, "hit": "frost_lance_rare", "light": [0.55, 0.8, 1.0, 5.0, 5.0, 0.0, 0.35]},
	"i_bolt": {"name": "냉기탄", "element": "ice", "tier": "basic", "kind": "single", "power": 1.2, "slow": [0.45, 3.0], "cooldown": 6.0, "proj": "frost_bolt_small", "hit": "fx_frost_burst", "light": [0.55, 0.8, 1.0, 6.0, 5.0, 0.0, 0.4]},
	"i_frost_trace": {"name": "서리 자국", "element": "ice", "tier": "basic", "kind": "frost_trace", "candidate": true,
		"power": 1.0, "radius": 1.25, "duration": 1.8, "slow_factor": 0.82, "thaw": 0.25, "cooldown": 5.0,
		"note": "평타 위력으로 맞힌 땅에 서리가 1.8초 남는다. 직접 맞은 적을 뺀 일반 적을 18% 늦추고 0.25초에 걸쳐 풀린다."},
	"i_burst": {"name": "서리 분출", "element": "ice", "tier": "basic", "kind": "self_aoe", "power": 0.8, "radius": 4.5, "slow": [0.5, 3.0], "cooldown": 9.0, "vfx": "fx_frost_burst", "sfx": "skill_frost_field", "ground3d": "frost_burst", "light": [0.55, 0.8, 1.0, 9.0, 10.0, 0.05, 0.7]},
	"i_spikes": {"name": "얼음 송곳", "element": "ice", "tier": "mid", "kind": "area", "power": 1.6, "radius": 4.5, "slow": [0.5, 3.0], "delay": 0.5, "cooldown": 11.0, "vfx": "aoe_ice_spikes", "sfx": "skill_frost_field", "ground3d": "spikes", "light": [0.55, 0.8, 1.0, 9.0, 10.0, 0.05, 0.7]},
	"i_prison": {"name": "서리 감옥", "element": "ice", "tier": "high", "kind": "area", "power": 2.0, "radius": 5.0, "stun": 1.2, "slow": [0.4, 4.0], "cooldown": 15.0, "vfx": "frost_prison_unique", "sfx": "skill_frost_field", "ground3d": "prison", "light": [0.55, 0.8, 1.0, 10.0, 11.0, 0.06, 1.2]},
	# 공용 패시브(속성마다 칸 1·칸 4). 새 그림 없이 스킬 수치만 바꾼다. mod: power(위력 배수) · cooldown(쿨타임 배수)
	# 대지 — 전선 통제(2026-11-30 단계표: 기본 돌 탄환·낙석·지면 충격 / 중급 대지 가시 / 상급 어스퀘이크). 수치는 프로토타입.
	"e_bolt": {"name": "돌 탄환", "element": "earth", "tier": "basic", "kind": "single", "power": 1.7, "cooldown": 6.0, "proj": "bolt_earth", "hit": "fx_rock_hit"},
	"e_rockfall": {"name": "낙석", "element": "earth", "tier": "basic", "kind": "area", "power": 1.5, "radius": 2.5, "delay": 0.35, "cooldown": 7.0, "vfx": "fx_rock_impact", "mark": [0.24, 0.18, 0.1, 1.8, 1.5]},
	"e_slam": {"name": "지면 충격", "element": "earth", "tier": "basic", "kind": "cone", "power": 1.1, "reach": 6.0, "angle": 90.0, "stun": 0.8, "cooldown": 8.0, "vfx": "fx_rock_hit", "ground3d": "slam"},
	"e_spikes": {"name": "대지 가시", "element": "earth", "tier": "mid", "kind": "area", "power": 1.7, "radius": 4.5, "stun": 0.6, "delay": 0.3, "cooldown": 11.0, "vfx": "fx_rock_impact", "ground3d": "earth_spikes"},
	"e_split_ridge": {"name": "갈라지는 둔덕", "element": "earth", "tier": "high", "kind": "split_ridge", "candidate": true,
		"delay": 0.32, "angle": 30.0, "length": 5.0, "travel": 0.50, "width": 1.35, "power": 1.25, "push": 1.3, "duration": 0.18, "cooldown": 13.0,
		"note": "다가오거나 전열에 모인 적 셋을 보고 두 줄의 흙판을 일으킨다. 각 적은 한 번만 맞고 보스와 공성 적은 밀리지 않는다."},
	"e_quake": {"name": "어스퀘이크", "element": "earth", "tier": "high", "kind": "area", "power": 2.4, "radius": 6.0, "stun": 1.0, "delay": 0.4, "cooldown": 15.0, "vfx": "fx_rock_hit", "ground3d": "quake"},

	# 바람 — 빠른 견제·진형 흔들기(2026-12-09 초안). 회오리·돌풍은 월드 좌표의 나선형 띠로 그린다.
	# 물(해일 크게 밀기·소용돌이 크게 끌기)과 달리 짧게 밀고, 띄워(경직) 살짝 모은다.
	"a_blade": {"name": "바람 칼날", "element": "wind", "tier": "basic", "kind": "single", "power": 1.6, "cooldown": 5.0, "proj": "bolt_wind", "hit": "fx_wind_hit"},
	"a_gust": {"name": "돌풍", "element": "wind", "tier": "basic", "kind": "cone", "power": 0.9, "reach": 7.0, "angle": 70.0, "push": 2.5, "cooldown": 7.0, "vfx": "wind_gust"},
	"a_swirl": {"name": "선풍", "element": "wind", "tier": "basic", "kind": "self_aoe", "power": 0.9, "radius": 4.0, "stun": 0.4, "cooldown": 8.0, "vfx": "fx_wind_swirl"},
	"a_tornado": {"name": "회오리", "element": "wind", "tier": "mid", "kind": "area", "power": 1.5, "radius": 4.0, "stun": 1.0, "pull": 0.35, "delay": 0.3, "cooldown": 11.0, "vfx": "aoe_tornado"},
	"a_gale": {"name": "광풍", "element": "wind", "tier": "high", "kind": "area", "power": 2.3, "radius": 6.0, "stun": 0.6, "slow": [0.5, 3.0], "delay": 0.4, "cooldown": 15.0, "vfx": "aoe_tornado", "ground3d": "gale"},

	"p_mastery": {"name": "속성 숙련", "tier": "passive", "kind": "passive", "slot": 0, "mod": {"power": 1.1}, "cooldown": 0.0, "note": "스킬 위력 +10%"},
	"p_focus": {"name": "속성 집중", "tier": "passive", "kind": "passive", "slot": 3, "mod": {"cooldown": 0.85}, "cooldown": 0.0, "note": "스킬 쿨타임 -15%"},
	# 검사 — 근접 무기 타격, 전방 베기, 직선 찌르기, 방패 제압.
	"sword_mastery": {"name": "무기 숙련", "tier": "passive", "kind": "passive", "mod": {"power": 1.1}, "cooldown": 0.0},
	"sword_focus": {"name": "검술 집중", "tier": "passive", "kind": "passive", "mod": {"cooldown": 0.85}, "cooldown": 0.0},
	"arms_focus": {"name": "무기 집중", "tier": "passive", "kind": "passive", "mod": {"cooldown": 0.85}, "cooldown": 0.0},
	"sword_quick_cut": {"name": "빠른 베기", "tier": "basic", "kind": "single", "power": 1.35, "cooldown": 4.0, "art": "quick_cut", "delay": 0.1, "art_sfx": "skill_blade_wave"},
	"sword_lunge": {"name": "정면 찌르기", "tier": "basic", "kind": "single", "power": 1.6, "cooldown": 5.0, "art": "lunge", "delay": 0.14, "art_sfx": "skill_blade_wave"},
	"sword_pommel": {"name": "자루 치기", "tier": "basic", "kind": "single", "power": 1.1, "stun": 0.6, "cooldown": 6.0, "hit": "hit_spark", "art": "pommel", "delay": 0.08, "art_sfx": "skill_shield"},
	"sword_shield_bash": {"name": "방패 강타", "tier": "basic", "kind": "single", "power": 1.05, "stun": 0.7, "push": 1.2, "cooldown": 7.0, "hit": "hit_spark", "art": "shield_bash", "delay": 0.16, "art_sfx": "skill_shield"},
	"sword_hamstring": {"name": "다리 베기", "tier": "mid", "kind": "single", "power": 1.25, "slow": [0.65, 2.0], "cooldown": 7.0, "hit": "shadow_strike_rare", "art": "hamstring", "delay": 0.15, "art_sfx": "skill_blade_wave"},
	"sword_sweep": {"name": "가로 베기", "tier": "mid", "kind": "cone", "power": 1.15, "angle": 110.0, "cooldown": 8.0, "art": "sweep", "delay": 0.18, "art_sfx": "skill_blade_wave"},
	"sword_pierce": {"name": "관통 찌르기", "tier": "mid", "kind": "line", "power": 1.45, "width": 0.75, "count": 3, "cooldown": 8.0, "art": "pierce", "delay": 0.16, "art_sfx": "skill_blade_wave"},
	"sword_shield_push": {"name": "방패 밀어내기", "tier": "mid", "kind": "cone", "power": 0.9, "angle": 85.0, "push": 1.6, "cooldown": 9.0, "hit": "hit_spark", "art": "shield_push", "delay": 0.14, "art_sfx": "skill_shield"},
	"sword_heavy_cut": {"name": "내려 베기", "tier": "mid", "kind": "cone", "power": 1.7, "angle": 55.0, "cooldown": 10.0, "hit": "crimson_cleave_unique", "art": "heavy_cut", "delay": 0.32, "art_sfx": "skill_knight_smash"},
	"sword_round_cut": {"name": "회전 베기", "tier": "high", "kind": "self_aoe", "power": 1.25, "radius": 4.5, "cooldown": 12.0, "art": "round_cut", "delay": 0.34, "art_sfx": "skill_blade_wave"},
	"sword_hold_line": {"name": "전열 끊기", "tier": "high", "kind": "cone", "power": 1.15, "angle": 95.0, "stun": 0.8, "cooldown": 12.0, "hit": "ground_slam", "art": "hold_line", "delay": 0.3, "art_sfx": "skill_knight_smash"},
	"sword_finisher": {"name": "결정타", "tier": "high", "kind": "single", "power": 2.3, "cooldown": 13.0, "hit": "critical_burst", "art": "finisher", "delay": 0.34, "art_sfx": "skill_execute"},
	"axe_cover_uppercut": {"name": "교대 올려치기", "tier": "mid", "kind": "cover_uppercut", "candidate": true,
		"element": "", "power": 1.10, "radius": EnemyActor3D.ATTACK_RANGE, "duration": 1.2, "cooldown": 9.0,
		"note": "옆에서 싸우는 아군의 체력 비율이 더 낮으면 공격자를 올려친다. 1.2초 안에 그 적이 아군에게 가하는 다음 근접 평타를 한 번 대신 받는다."},
	"axe_weight_break": {"name": "무게 꺾기", "tier": "mid", "kind": "weight_break", "candidate": true,
		"power": 1.20, "push": 1.4, "duration": 0.16, "cooldown": 12.0,
		"note": "아군 전열을 향해 돌격하는 근접 적 하나를 받아친다. 돌격을 끝내고 옆으로 최대 1.4유닛 비껴낸다."},
	"axe_brace_strike": {"name": "버팀 일격", "tier": "basic", "kind": "brace_strike", "candidate": true,
		"power": 0.95, "radius": 3.0, "duration": 0.85, "reduction": 0.25, "cooldown": 6.0,
		"note": "방어 지점 근처에서 맞붙은 적을 자루로 친다. 0.85초 안에 그 적에게 받는 첫 근접 체력 피해를 25% 줄인다."},
	"axe_iron_standard": {"name": "철기 군령", "tier": "unique", "kind": "iron_standard", "candidate": true,
		"radius": 10.0, "limit": 3, "duration": 2.0, "bonus": 0.30, "cooldown": 22.0,
		"note": "가까이서 싸우는 근접 동료가 둘 이상이면 군기를 꽂는다. 최대 세 명의 첫 근접 평타가 2초 안에 적중하면 30% 강해진다."},
	"axe_pressure_reversal": {"name": "압박 반전", "tier": "high", "kind": "pressure_reversal", "candidate": true,
		"power": 0.85, "windup": 0.25, "push": 1.8, "duration": 0.18, "cooldown": 13.0, "sfx": "skill_shield",
		"note": "같은 아군을 에워싼 근접 적 둘을 동시에 타격하고 아군의 좌우로 벌린다."},
	"axe_hook": {"name": "도끼 걸기", "tier": "basic", "kind": "single", "power": 1.10, "pull_distance": 1.45, "cooldown": 5.0, "art": "axe_hook", "delay": 0.19, "art_sfx": "skill_axe", "note": "도끼 날로 앞의 적 하나를 잡아당긴다."},
	"axe_sunder": {"name": "갑주 깨기", "tier": "mid", "kind": "single", "power": 1.42, "expose_armor": 3.0, "cooldown": 9.0, "art": "axe_sunder", "delay": 0.26, "art_sfx": "skill_axe", "note": "갑주가 있는 적을 내려쳐 잠시 방어력을 낮춘다."},
	"axe_rend": {"name": "전열 파쇄", "tier": "high", "kind": "cone", "power": 1.65, "angle": 84.0, "stun": 0.65, "push": 1.3, "min_targets": 2, "cooldown": 12.0, "art": "axe_rend", "delay": 0.37, "art_sfx": "skill_axe", "note": "두 명 이상 모인 앞줄을 도끼로 내려쳐 밀어낸다."},
	"dagger_twin": {"name": "쌍날 찌르기", "tier": "basic", "kind": "single", "power": 0.75, "echo": 0.14, "cooldown": 4.5, "art": "dagger_twin", "delay": 0.10, "art_sfx": "skill_dagger", "note": "대상을 두 번 찌른다. 두 번째 타격 전 적이 근접 범위를 벗어나면 빗나간다."},
	"dagger_slow": {"name": "힘줄 끊기", "tier": "mid", "kind": "single", "power": 1.03, "slow": [0.52, 2.25], "cooldown": 7.5, "art": "dagger_low", "delay": 0.15, "art_sfx": "skill_dagger", "note": "다리를 낮게 베어 진격을 늦춘다."},
	"dagger_interrupt": {"name": "틈새 급습", "tier": "high", "kind": "single", "power": 1.7, "stun": 1.1, "target_roles": [MonsterRoles3D.Role.ASSASSIN, MonsterRoles3D.Role.DISRUPTOR, MonsterRoles3D.Role.SUPPORT], "only_roles": true, "cooldown": 11.0, "art": "dagger_interrupt", "delay": 0.17, "art_sfx": "skill_dagger", "note": "가까운 암살자·교란병·지원병을 찔러 행동을 끊고 한 걸음 물러선다."},
	"dagger_sidestep": {"name": "비껴 찌르기", "tier": "basic", "kind": "sidestep_thrust", "candidate": true,
		"power": 1.0, "distance": 1.6, "duration": 0.16, "cooldown": 6.0, "sfx": "skill_dagger",
		"note": "자신을 노리는 근접 적을 찌르고 옆뒤로 최대 1.6유닛 물러난다. 양쪽이 비면 방어점에 가까운 쪽을 택한다."},
	"dagger_low_smoke": {"name": "낮은 연막", "tier": "mid", "kind": "low_smoke", "candidate": true,
		"reach": 9.0, "window": 1.0, "windup": 0.24, "radius": 2.4, "duration": 2.5, "limit": 2, "reduction": 0.35, "cooldown": 10.0,
		"note": "방금 적 사격에 맞은 아군 자리에 연막을 던진다. 바깥에서 안으로 들어오는 일반 사격 두 발의 체력 피해를 35% 줄인다."},
	"dagger_retreat_wedge": {"name": "퇴로 쐐기", "tier": "high", "kind": "retreat_wedge", "candidate": true,
		"radius": 12.0, "windup": 0.30, "behind": 1.4, "width": 5.0, "duration": 2.0,
		"limit": 3, "factor": 0.58, "slow": 0.9, "cooldown": 14.0,
		"note": "후퇴하는 후열 뒤에 단검 두 자루로 선을 긋는다. 선을 넘은 추격자 최대 셋을 0.9초 동안 감속한다."},
	"dagger_weakness_fracture": {"name": "약점 실금", "tier": "mid", "kind": "weakness_fracture", "candidate": true,
		"power": 1.10, "duration": 2.4, "bonus": 1.35, "half_angle": 55.0, "cooldown": 10.0, "sfx": "skill_dagger",
		"note": "함께 싸우는 아군 쪽에 실금을 새긴다. 그 방향에서 다른 아군이 맞힌 근접 평타 한 번을 강화한다."},
	# 네브의 그림자 미끼. 발동에 성공한 경우에만 기존 쿨타임 경로를 탄다.
	"dagger_legend_decoy": {"name": "그림자 미끼", "tier": "unique", "kind": "shadow_decoy", "sfx": "skill_shadow_decoy", "radius": 16.0, "duration": 1.2, "lockout": 5.0, "cooldown": 18.0, "note": "후열을 추격 중인 일반 근접 적 둘을 1.2초간 빈 측면으로 유인한다. 같은 적은 5초간 다시 유인할 수 없다."},
	# 궁수 — 2026-12-16 궁술(무속성). 화살이 실제로 날아가 꽂힐 때 피해("arrows"). multi = 가까운 N명에게 한 발씩.
	"bow_mastery": {"name": "궁술 숙련", "tier": "passive", "kind": "passive", "mod": {"power": 1.1}, "cooldown": 0.0},
	"bow_focus": {"name": "사격 집중", "tier": "passive", "kind": "passive", "mod": {"cooldown": 0.85}, "cooldown": 0.0},
	"bow_watch": {"name": "공성 사냥꾼", "tier": "passive", "kind": "passive", "mod": {"cooldown": 0.85}, "cooldown": 0.0, "note": "스킬 재사용 -15%. 저격은 사거리 안 공성병, 지원병, 지휘관을 우선한다."},
	"bow_aimed": {"name": "조준 사격", "tier": "basic", "kind": "single", "fx": "aimed", "power": 1.7, "cooldown": 5.0, "arrows": true, "hit": "hit_spark", "sfx": "merc_bow_shot"},
	"bow_fixed_shot": {"name": "사선 고정", "tier": "basic", "kind": "fixed_shot", "power": 1.35, "width": 0.45, "cooldown": 5.0, "windup": 0.18, "arrows": true, "sfx": "merc_bow_shot", "note": "짧게 조준한 뒤 한 발을 직선으로 쏜다. 먼저 만난 적 한 명에게만 피해를 준다."},
	"bow_split": {"name": "갈래 화살", "tier": "basic", "kind": "multi", "power": 1.0, "count": 3, "cooldown": 6.0, "arrows": true, "sfx": "skill_arrow_volley"},
	"bow_leg": {"name": "다리 쏘기", "tier": "basic", "kind": "single", "power": 1.2, "slow": [0.55, 2.5], "cooldown": 6.0, "arrows": true, "hit": "hit_spark", "sfx": "merc_bow_shot"},
	"bow_pierce": {"name": "관통 화살", "tier": "mid", "kind": "line", "power": 1.5, "width": 1.0, "count": 4, "cooldown": 8.0, "arrows": true, "hit": "piercing_thrust", "sfx": "merc_bow_shot"},
	"bow_fan": {"name": "부채 사격", "tier": "mid", "kind": "cone", "power": 1.1, "reach": 16.0, "angle": 60.0, "cooldown": 9.0, "arrows": true, "sfx": "skill_arrow_volley"},
	"bow_pin": {"name": "발묶음 화살", "tier": "mid", "kind": "single", "power": 1.4, "stun": 1.2, "cooldown": 9.0, "arrows": true, "hit": "hit_spark", "sfx": "merc_bow_shot"},
	"bow_path_snare": {"name": "길목 멈춤살", "tier": "mid", "kind": "path_snare", "candidate": true, "arrows": true,
		"power": 0.75, "radius": 1.1, "lead": 0.45, "windup": 0.18, "duration": 3.0, "bind": 0.6, "cooldown": 8.0,
		"sfx": "merc_bow_shot", "note": "후열이나 방어 지점으로 오는 적 앞에 화살을 꽂는다. 3초 안에 처음 밟은 일반 근접 적 하나에게 피해를 주고 0.6초 동안 이동을 막는다."},
	"bow_siege_wedge": {"name": "공성 쐐기살", "tier": "high", "kind": "siege_wedge", "candidate": true, "arrows": true,
		"shot_power": 1.0, "duration": 2.5, "reduction": 0.35, "cooldown": 12.0,
		"note": "마을 수비 중 성문이나 시설을 공격하는 공성병에게 쇠뇌를 쏜다. 적중 후 2.5초 안에 같은 시설을 치는 다음 일반 공격 한 번의 피해를 35% 줄인다."},
	"bow_return_fire": {"name": "맞불 사격", "tier": "mid", "kind": "return_fire", "candidate": true, "arrows": true,
		"power": 1.20, "window": 1.4, "hold": 0.45, "duration": 3.0, "cooldown": 11.0,
		"sfx": "merc_bow_shot", "note": "같은 방어 구역 아군을 막 맞힌 사수에게 반격한다. 3초 안에 준비된 다음 일반 사격 한 번을 0.45초 늦춘다."},
	"bow_rain": {"name": "화살비", "tier": "high", "kind": "area", "power": 1.9, "radius": 5.0, "delay": 0.45, "cooldown": 14.0, "vfx": "arrow_rain", "ground3d": "volley", "sfx": "skill_arrow_volley"},
	"bow_snipe": {"name": "저격", "tier": "high", "kind": "single", "power": 3.0, "cooldown": 13.0, "arrows": true, "hit": "critical_burst", "sfx": "skill_execute", "target_roles": [MonsterRoles3D.Role.SIEGE, MonsterRoles3D.Role.SUPPORT, MonsterRoles3D.Role.COMMANDER], "role_passive": "bow_watch"},
	"bow_barrage": {"name": "일제 사격", "tier": "high", "kind": "multi", "power": 1.3, "count": 6, "cooldown": 13.0, "arrows": true, "sfx": "skill_arrow_volley"},
	"bow_legend_cordon": {"name": "삼중 화살막", "tier": "unique", "kind": "volley_cordon", "power": 2.15, "radius": 3.6, "spacing": 4.3, "delay": 0.58, "gap": 0.24, "slow": [0.45, 2.2], "cooldown": 20.0, "ground3d": "volley", "sfx": "skill_arrow_volley", "note": "길목을 따라 세 차례 황금 화살이 이동하며 진입을 막는다. 겹친 범위에 있는 적도 한 번만 맞는다."},
	# 레전더리 네 명의 기술 16개(규칙 LegendaryKits). 네브와 녹시아는 단계 성장표로 배정한다. 5번 칸은 철기 군령·그림자 미끼·삼중 화살막·월식 봉합.
	"axe_legend_ranks": {"name": "전열의 선두", "tier": "unique", "kind": "passive", "candidate": true, "radius": 8.0, "limit": 3, "bonus": 0.06, "cooldown": 0.0,
		"note": "가까이서 싸우는 근접 동료 한 명마다 평타와 새 기술 피해 +6%(최대 +18%)."},
	"axe_legend_lead": {"name": "선두의 일격", "tier": "unique", "kind": "legend_harna_lead", "candidate": true, "power": 1.6, "joint": 2.1, "stun": 0.5, "cooldown": 6.0, "sfx": "skill_axe",
		"note": "군기 창으로 찌른다. 다른 근접 동료도 노리는 적이면 더 아프고 0.5초 경직시킨다."},
	"axe_legend_beat": {"name": "박자 맞추기", "tier": "unique", "kind": "legend_harna_beat", "candidate": true, "power": 0.9, "radius": 10.0, "limit": 2, "advance": 0.3, "floor": 0.5, "cooldown": 11.0, "sfx": "skill_shield",
		"note": "표적을 치며 신호를 보낸다. 가장 오래 기다릴 근접 동료 둘의 공격 대기를 0.3초 줄인다."},
	"axe_legend_reply": {"name": "응답하는 전열", "tier": "unique", "kind": "passive", "candidate": true, "window": 4.0, "refund": 1.5, "cooldown": 0.0,
		"note": "박자 맞추기나 철기 군령을 받은 동료가 4초 안에 공격하면 선두의 일격 대기가 1.5초 줄어든다."},
	"dagger_legend_footfall": {"name": "발소리 듣기", "tier": "unique", "kind": "passive", "candidate": true, "bonus": 0.25, "cooldown": 0.0,
		"note": "우리 원거리 용병을 노리는 적에게 주는 평타와 새 기술 피해 +25%."},
	"dagger_legend_cross": {"name": "엇갈린 칼끝", "tier": "unique", "kind": "legend_neb_cross", "candidate": true, "power": 1.1, "power_back": 0.6, "back": 1.1, "echo": 0.34, "cooldown": 5.0, "sfx": "skill_dagger",
		"note": "앞에서 찌르고 그림자가 등 뒤에서 한 번 더 벤다. 적이 다른 아군을 노리면 뒤쪽 칼이 강해진다."},
	"dagger_legend_ankle": {"name": "발목 그림자", "tier": "unique", "kind": "legend_neb_ankle", "candidate": true, "power": 0.8, "radius": 14.0, "travel": 0.16, "bind": 0.9, "cooldown": 10.0, "sfx": "skill_shadow_decoy",
		"note": "후열을 쫓는 일반 근접 적 하나의 발목을 그림자로 물어 0.9초 동안 이동을 막는다."},
	"dagger_legend_turned": {"name": "돌아선 등", "tier": "unique", "kind": "passive", "candidate": true, "window": 3.0, "bonus": 0.4, "cooldown": 0.0,
		"note": "미끼나 발목 그림자에 걸린 적은 3초 동안 등을 보인다. 엇갈린 칼끝의 뒤쪽 칼이 한 번 40% 강해진다."},
	"bow_legend_read": {"name": "진격 읽기", "tier": "unique", "kind": "passive", "candidate": true, "bonus": 0.20, "cooldown": 0.0,
		"note": "방어 지점으로 다가오는 적에게 주는 평타와 새 기술 피해 +20%."},
	"bow_legend_heel": {"name": "발치 꿰기", "tier": "unique", "kind": "legend_orbin_heel", "candidate": true, "power": 2.0, "radius": 1.3, "delay": 0.35, "cooldown": 6.0, "sfx": "merc_bow_shot",
		"note": "방어 지점에 가장 가까운 적의 다음 발밑을 쏜다. 그사이 멈추거나 방향을 바꾸면 빗나간다."},
	"bow_legend_guide": {"name": "길잡이 살", "tier": "unique", "kind": "legend_orbin_guide", "candidate": true, "power": 0.6, "radius": 3.0, "limit": 5, "min_targets": 2, "ahead": 0.9, "delay": 0.3, "duration": 4.0, "slow": [0.65, 1.5], "cooldown": 12.0, "sfx": "skill_arrow_volley",
		"note": "길목에 금색 깃을 4초 세운다. 처음 지나는 적 다섯까지 피해를 주고 1.5초 동안 늦춘다."},
	"bow_legend_survey": {"name": "측량한 길", "tier": "unique", "kind": "passive", "candidate": true, "window": 4.0, "bonus": 0.30, "refund": 2.0, "cooldown": 0.0,
		"note": "길잡이 살에 닿은 적에게는 발치 꿰기가 빗나가지 않고 30% 강하다. 맞히면 삼중 화살막 대기 2초 감소."},
	"s_moon_needle": {"name": "달그늘 바늘", "element": "void", "tier": "unique", "kind": "passive", "candidate": true, "radius": 4.0, "power": 0.35, "cooldown": 0.0,
		"note": "평타가 맞으면 바늘이 곁의 다른 적 하나를 더 꿰어 35% 피해를 준다."},
	"s_tack": {"name": "시침질", "element": "void", "tier": "unique", "kind": "legend_noxia_tack", "candidate": true, "power": 1.1, "radius": 8.0, "leash": 14.0, "duration": 5.0, "share": 0.30, "cooldown": 9.0, "sfx": "skill_void",
		"note": "가까운 두 적을 실로 5초 묶는다. 한쪽이 받은 피해의 30%가 다른 쪽에도 들어간다."},
	"s_knot": {"name": "조여드는 매듭", "element": "void", "tier": "unique", "kind": "legend_noxia_knot", "candidate": true, "power": 1.6, "duration": 2.5, "slow_factor": 0.6, "gather": 0.25, "cap": 2.0, "radius": 3.0, "cooldown": 13.0, "sfx": "skill_arcane_mark",
		"note": "체력이 가장 많은 적에게 매듭을 건다. 2.5초 동안 받은 피해가 쌓였다가 매듭과 함께 터진다."},
	"s_dark_seam": {"name": "어두운 솔기", "element": "void", "tier": "unique", "kind": "passive", "candidate": true, "radius": 6.0, "limit": 2, "cooldown": 0.0,
		"note": "실로 묶인 적이 쓰러지면 남은 실이 가까운 적에게 옮겨 간다(시침질마다 두 번)."},
	# 란(navy_musketeer) 고유 — 마총술사: 등 뒤 황금 무기고(총 2~6정)를 스킬마다 다른 형태로 운용한다.
	"r_arsenal": {"name": "황금 무기고", "element": "arcane", "tier": "unique", "kind": "passive", "cooldown": 0.0,
		"note": "등 뒤 마법진과 머스킷 상시 소환. 평타 대신 총들이 각자 적을 쏜다. 칸이 열릴수록 총 +1(2~6정)", "power": 0.55},
	"r_sentence": {"name": "사형선고", "element": "arcane", "tier": "unique", "kind": "sentence", "sfx": "skill_arcane_mark", "power": 0.9, "mark": [1.5, 6.0], "cooldown": 12.0,
		"note": "가장 강한 적에 표식(받는 피해 +50%, 6초). 모든 총이 그 적을 집중 사격"},
	"r_barrage": {"name": "황금 탄막", "element": "arcane", "tier": "unique", "kind": "barrage", "power": 1.2, "width": 1.6, "count": 8, "cooldown": 10.0,
		"note": "총들이 머리 위에 일렬로 서서 앞으로 차례차례 관통탄"},
	"r_zone": {"name": "절대 사수구역", "element": "arcane", "tier": "unique", "kind": "passive", "slow": [0.7, 1.5], "mod": {"arsenal_rate": 0.75}, "cooldown": 0.0,
		"note": "무기고가 아군 가까이 온 적을 먼저 노린다. 맞은 적 감속, 사격 주기 -25%"},
	"r_judgment": {"name": "황금의 심판", "element": "arcane", "tier": "unique", "kind": "judgment", "sfx": "skill_arcane_mark", "power": 1.6, "radius": 2.5, "cooldown": 20.0,
		"note": "마법진이 커지고 총마다 폭발탄, 마지막에 모든 총이 일제 사격"},
	# 기존 공간 마법 캡처 도구가 직접 참조하는 정의. 현재 용병의 스킬 칸에는 배정하지 않는다.
	"s_cut": {"name": "공간 절단", "element": "void", "tier": "unique", "kind": "passive", "power": 1.15, "pierce": 0.5, "cooldown": 0.0,
		"note": "평타가 공간을 벤다: 위력 +15%, 적 방어의 절반 무시"},
	"s_prison": {"name": "차원 감옥", "element": "void", "tier": "unique", "kind": "prison", "sfx": "skill_void", "power": 0.6, "stun": 4.0, "cooldown": 14.0,
		"note": "가장 위협적인(체력 많은) 적을 4초 동안 다른 공간에 가둔다 · 대지 룬: 시간 +50%"},
	"s_compress": {"name": "공간 압축", "element": "void", "tier": "unique", "kind": "compress", "sfx": "skill_void", "power": 0.5, "radius": 10.0, "pull": 0.9, "stun": 1.0,
		"cooldown": 12.0, "vfx": "void_compress", "note": "넓게 퍼진 적을 한 점으로 끌어모은다(1초 경직) · 물 룬: 모인 적 둔화 · 바람 룬: 범위 +30%"},
	"s_eclipse_suture": {"name": "월식 봉합", "element": "void", "tier": "unique", "kind": "eclipse_suture", "candidate": true,
		"warning": 0.35, "duration": 1.5, "min_angle": 45.0, "entry_radius": 2.2, "slow_factor": 0.7, "slow_time": 0.35,
		"radius": 3.0, "tighten": 0.16, "power": 1.65, "root": 0.8, "cooldown": 24.0,
		"note": "두 갈래로 접근하는 무리 앞에 초승달을 새긴다. 양쪽을 지난 적이 만나면 그 자리에 남은 적을 타격하고 0.8초간 이동을 멈춘다."},
	"s_veil": {"name": "허수의 장막", "element": "void", "tier": "unique", "kind": "passive", "block_every": 1.2, "cooldown": 0.0,
		"note": "주변 아군에게 오는 적 원거리 공격을 1.2초마다 하나 공간 너머로 지운다"},
	"s_collapse": {"name": "차원 붕괴", "element": "void", "tier": "unique", "kind": "collapse", "sfx": "skill_void_collapse", "power": 3.2, "radius": 8.0, "delay": 1.0,
		"cooldown": 20.0, "vfx": "void_collapse", "note": "범위 공간을 붕괴시켜 막대한 광역 피해 · 불 룬: 이어서 화염 폭발"},
	# 발테르(immortal_knight) 고유 — 불멸의 기사(2026-12-06 사용자 초안, 칸 순서는 규칙에 맞춰 맹세·분쇄 맞바꿈). 규칙 ImmortalKnight3D.
	# kind "trigger" = 조건이 맞을 때 스스로 발동(try_cast가 쓰지 않음).
	"k_aegis": {"name": "불멸의 갑주", "element": "void", "tier": "unique", "kind": "passive", "cooldown": 0.0,
		"note": "최대 체력 30%의 보호막(주변 16 안 우리 용병·부대 병사는 각자 10%). 3초 동안 맞지 않으면 다시 차오른다"},
	"k_counter": {"name": "파멸의 반격", "element": "void", "tier": "unique", "kind": "trigger", "sfx": "skill_knight_smash", "power": 2.2, "radius": 5.5, "cooldown": 4.0,
		"note": "보호막이 깨지는 순간 주변 모든 적에게 대검 참격"},
	"k_smash": {"name": "대지 분쇄", "element": "void", "tier": "unique", "kind": "smash", "sfx": "skill_knight_smash", "power": 1.8, "reach": 7.0, "angle": 100.0, "stun": 1.2,
		"cooldown": 12.0, "vfx": "knight_smash", "note": "대검으로 땅을 내려쳐 앞쪽 적을 넘어뜨리고(1.2초) 광역 피해"},
	"k_oath": {"name": "기사의 맹세", "element": "void", "tier": "unique", "kind": "passive", "cooldown": 0.0,
		"note": "주변(8) 아군이 받는 피해의 30%를 대신 받는다(보호막으로 받아 반격으로 돌려준다)"},
	"k_undying": {"name": "죽음을 거부하는 자", "element": "void", "tier": "unique", "kind": "trigger", "sfx": "skill_knight_undying", "seconds": 5.0, "power": 1.0, "radius": 4.0,
		"cooldown": 90.0, "note": "치명상을 받으면 5초 동안 체력이 1 아래로 내려가지 않고 평타가 광역 참격. 끝나면 보통처럼 죽을 수 있다"},
	# 카르딘(kardin_blade, 가칭) 고유 — 흑철의 검귀(2026-12-06 사용자 초안, 칸 순서 그대로). 규칙 KardinBlade3D.
	"c_instinct": {"name": "살육 본능", "element": "void", "tier": "unique", "kind": "passive", "power": 1.5, "cooldown": 0.0,
		"note": "적을 처치하면 평타 대기시간 초기화, 다음 평타 +50%"},
	"c_wave": {"name": "흑철참", "element": "void", "tier": "unique", "kind": "wave", "sfx": "skill_blade_wave", "power": 1.6, "length": 13.0, "width": 1.8, "speed": 30.0,
		"cooldown": 8.0, "note": "대검을 휘둘러 앞으로 검기를 날린다. 직선 위 적 모두 관통"},
	"c_execute": {"name": "처형", "element": "void", "tier": "unique", "kind": "execute", "sfx": "skill_execute", "reach": 5.0, "threshold": 0.3, "power": 2.5, "boss_bonus": 1.5,
		"cooldown": 6.0, "note": "체력 30% 이하 일반 적은 즉사. 보스·정예는 큰 피해(+50%)"},
	"c_afterimage": {"name": "검귀의 잔상", "element": "void", "tier": "unique", "kind": "passive", "power": 0.4, "delay": 0.15, "cooldown": 0.0,
		"note": "평타마다 검의 잔상이 뒤따라 한 번 더 벤다(40%)"},
	"c_behead": {"name": "만인의 참수", "element": "void", "tier": "unique", "kind": "behead", "sfx": "skill_blade_wave", "radius": 6.0, "power": 1.2, "strikes": 5, "max_strikes": 12,
		"gap": 0.12, "cooldown": 18.0, "note": "주변 적을 차례로 5번 벤다. 처치할 때마다 한 번 더(한 번에 최대 12번)"},
}


static func element_of_look(look: String) -> String:
	return str(LOOK_ELEMENTS.get(look, ""))


static var _pools := {}   # SKILLS는 바뀌지 않으므로 한 번만 고른다(돌려준 배열은 고치지 않는다)


## 이 속성·단계의 공용 액티브 id(표 순서).
static func pool(element: String, tier: String) -> Array:
	var key := element + "/" + tier
	if not _pools.has(key):
		_pools[key] = SKILLS.keys().filter(func(id): return SKILLS[id].get("element", "") == element and SKILLS[id].tier == tier \
			and SKILLS[id].kind != "passive" and not SKILLS[id].get("candidate", false))
	return _pools[key]


## 등급·속성·캐릭터로 정해지는 5칸(열림 여부와 관계없이). 공용 액티브 칸은 같은 단계끼리 표 순서대로 서로 다른 스킬.
static func slot_ids(element: String, grade: String, look: String = "") -> Array:
	var tiers: Array = SLOT_TIERS.get(grade, SLOT_TIERS["common"])
	var own: Dictionary = LOOK_SKILLS.get(look, {})
	var unique_slots: Array = UNIQUE_SLOTS.get(grade, [])
	var used := {}
	var out: Array = []
	for i in SLOT_KINDS.size():
		if i in unique_slots and own.has(i):
			out.append(own[i])
		elif SLOT_KINDS[i] == "passive":
			out.append("p_mastery" if i == 0 else "p_focus")
		else:
			var tier: String = tiers[ACTIVE_SLOTS.find(i)]
			var ids := pool(element, tier)
			var k := int(used.get(tier, 0))
			used[tier] = k + 1
			if grade == "unique" and tier == "mid" and k >= ids.size() and UNIQUE_MID_FALLBACKS.has(element):
				out.append(UNIQUE_MID_FALLBACKS[element])
			else:
				out.append(ids[k % ids.size()] if not ids.is_empty() else "")
	return out


## 정예의 스킬 칸: [{id, def, unlock}]. 전용 구성이 없는 무속성 사격 직업은 예전 등급 스킬 1개(Lv1).
static func slots_for(merc: MercenaryData) -> Array:
	if merc == null:
		return []
	var ranked := RANKS.slots(merc)   # 네브·녹시아의 단계별 스킬
	if not ranked.is_empty():
		return ranked
	var look := MercSprite3D.look_for(merc.id)
	var ids := _fixed_slots(look, merc.merc_class)
	if ids.is_empty():
		var element := element_of_look(look)
		if element == "":
			var old := RangedSkills3D.skill_for(merc)
			return [] if old.is_empty() else [{"id": "legacy", "def": old, "unlock": 1}]
		var grade := str(merc.get_meta("grade", "common"))
		# 고용된 마법사는 현재 캐릭터의 스킬 구성을 쓴다. 저장의 등급과 능력치는 보존한다.
		if merc.merc_class == MercenaryData.MercClass.MAGE:
			grade = str(MercCandidates.LOOK_GRADES.get(look, grade))
		ids = slot_ids(element, grade, look)
	var out: Array = []
	for i in ids.size():
		if str(ids[i]) != "":
			out.append({"id": ids[i], "def": SKILLS[ids[i]], "unlock": UNLOCK_LEVELS[i]})
	return out


static func _fixed_slots(look: String, merc_class: int) -> Array:
	var by_look: Dictionary = CLASS_LOADOUTS.get(merc_class, {})
	return by_look.get(look, [])


## 지금 쓸 수 있는(열린) 스킬.
static func unlocked(merc: MercenaryData) -> Array:
	return slots_for(merc).filter(func(s): return merc.level >= int(s.unlock))


static func has_unlocked(merc: MercenaryData, id: String) -> bool:
	return merc != null and unlocked(merc).any(func(s): return s.id == id)


## 열린 패시브들의 배수(power · cooldown · arsenal_rate). 없으면 1.
static func passive_mod(merc: MercenaryData, key: String) -> float:
	var m := 1.0
	for s in unlocked(merc):
		if s.def.get("kind", "") == "passive":
			m *= float((s.def.get("mod", {}) as Dictionary).get(key, 1.0))
	return m


## 땅에서 스킬을 쓰는 용병: 마법사, 무기 기술이 있는 검사, 고유 스킬이 있는 캐릭터.
static func casts_on_ground(merc: MercenaryData) -> bool:
	if merc == null:
		return false
	var look := MercSprite3D.look_for(merc.id)
	return merc.merc_class == MercenaryData.MercClass.MAGE or LOOK_SKILLS.has(look) or not RANKS.kit_of(merc).is_empty() \
		or not _fixed_slots(look, merc.merc_class).is_empty()


## 쿨타임이 끝난 열린 액티브 중 높은 칸부터 하나 쓴다. cds = {스킬 id: 남은 초}. 쓰면 그 스킬 이름, 못 쓰면 "".
static func try_cast(merc: MercenaryData, cds: Dictionary, origin: Vector3, base_damage: int, reach: float, parent: Node, caster: Node3D = null, weapon_target: Node3D = null, tower: Node3D = null) -> String:
	return _try_cast_slots(unlocked(merc), merc, cds, origin, base_damage, reach, parent, caster, weapon_target, tower)


static func _try_cast_slots(slots: Array, merc: MercenaryData, cds: Dictionary, origin: Vector3, base_damage: int, reach: float, parent: Node, caster: Node3D = null, weapon_target: Node3D = null, tower: Node3D = null) -> String:
	var list := slots.filter(func(s): return not s.def.get("kind", "") in ["passive", "trigger"])
	if list.is_empty():
		return ""
	list.reverse()
	var dmg := roundi(base_damage * passive_mod(merc, "power"))
	for s in list:
		# 60Hz에서 5초를 빼면 약 1e-14초가 남아 서리 자국이 한 공격 차례 늦어질 수 있다.
		var remaining := float(cds.get(s.id, 0.0))
		if remaining > 0.0 and not (s.id in ["i_frost_trace", "axe_weight_break", "axe_cover_uppercut", "dagger_retreat_wedge", "bow_legend_cordon", "dagger_sidestep", "e_split_ridge", "dagger_low_smoke"] and is_zero_approx(remaining)):
			continue
		var def: Dictionary = s.def.duplicate()
		def.rune_action = Runes3D.Combat.action(tower if tower != null else caster, true, def, passive_mod(merc, "power"))
		if def.get("kind") in ["fixed_shot", "path_snare", "return_fire"] and weapon_target == null:
			continue  # 조준을 마친 공격 차례에서만 발사한다.
		if tower != null and def.get("kind") == "split_ridge":
			continue
		var hits := 0
		var cast_plays_sound := false
		if s.id == "legacy":
			hits = RangedSkills3D.cast(def, origin, base_damage, reach, parent, caster)
		elif def.get("kind") == "frost_trace":
			# 현재 지상 공격의 실제 표적과 평타 위력을 그대로 쓴다.
			if tower == null and caster is MercenaryActor3D:
				hits = FROST_BOLT.fire(caster, caster._target, def, reach, base_damage)
		elif def.get("kind") == "ember_transfer":
			# 첫 타격에는 위력 패시브를, 전이 화상에는 원래 공격력의 22%를 적용한다.
			hits = EMBER_TRANSFER.cast(def, origin, base_damage, reach, parent, caster, dmg)
		elif str(def.get("kind", "")) == "smash":
			hits = ImmortalKnight3D.smash(def, merc, origin, dmg, reach, parent, caster)
		elif str(def.get("kind", "")) == "wave":
			hits = KardinBlade3D.wave(def, origin, dmg, reach, parent, caster)
		elif str(def.get("kind", "")) == "execute":
			hits = KardinBlade3D.execute(def, origin, dmg, reach, parent, caster)
		elif str(def.get("kind", "")) == "behead":
			hits = KardinBlade3D.behead(def, origin, dmg, reach, parent, caster)
		elif str(def.get("element", "")) == "arcane":
			hits = Arsenal3D.cast(def, merc, origin, dmg, reach, parent, caster)
		else:
			var roles: Array = def.get("target_roles", [])
			if def.has("role_passive") and not has_unlocked(merc, str(def.role_passive)):
				roles = []
			# 감시탑의 궁수는 지상 배우가 없다. 예측 사격 두 기술만 탑을 시전자로 받는다.
			var source := tower if tower != null and s.id in ["bow_legend_heel", "bow_legend_guide"] else caster
			hits = cast(def, origin, dmg, reach, parent, source, weapon_target, roles)
			cast_plays_sound = true
		if hits == WEIGHT_BREAK.MISSED and def.get("kind") in [WEIGHT_BREAK.KIND, COVER.KIND]:
			return str(def.name)  # 회피는 한 차례만 사용한다. 대기나 두 번째 평타는 없다.
		if hits > 0:
			var cooldown := float(def.cooldown) * passive_mod(merc, "cooldown")
			if caster is MercenaryActor3D:
				cooldown = caster.meal_spell_cooldown(cooldown)
			cds[s.id] = cooldown
			if s.id in ["axe_iron_standard", "dagger_legend_decoy"] and is_instance_valid(caster):
				LEGEND.after_cast(caster, s.id)
			if def.has("sfx") and not cast_plays_sound:
				_play_sound(def, origin, parent.get_tree())   # 고유 스킬(cast()를 거치지 않음)
			return str(def.name)
	return ""


## 칸 설명 한 줄씩: "Lv5 화염구 (기본·7초)" · 패시브는 "Lv1 속성 숙련 (패시브)".
static func describe(element: String, grade: String, look: String = "", merc_class := -1) -> Array:
	if merc_class == -1:
		merc_class = MercenaryData.MercClass.ARCHER if ARCHER_SKILLS.has(look) else MercCandidates.class_of_look(look)
	var ids := _fixed_slots(look, merc_class)
	if ids.is_empty():
		if element.is_empty():
			return []
		ids = slot_ids(element, grade, look)
	var out: Array = []
	for i in ids.size():
		var d: Dictionary = SKILLS.get(ids[i], {})
		if d.is_empty():
			continue
		if d.kind == "passive":
			out.append("Lv%d %s (%s)" % [UNLOCK_LEVELS[i], d.name, "고유 패시브" if d.tier == "unique" else "패시브"])
		else:
			out.append("Lv%d %s (%s · %d초)" % [UNLOCK_LEVELS[i], d.name, TIER_NAMES[d.tier], int(d.cooldown)])
	return out


static func tick(cds: Dictionary, delta: float) -> void:
	for id in cds:
		cds[id] = maxf(0.0, float(cds[id]) - delta)


## 액티브 스킬 한 번. 무기 기술은 현재 공격 표적을 기준으로 조준한다.
static func cast(def: Dictionary, origin: Vector3, base_damage: int, reach: float, parent: Node, caster: Node3D = null, weapon_target: Node3D = null, target_roles: Array = []) -> int:
	if def.is_empty() or not is_instance_valid(parent) or not parent.is_inside_tree():
		return 0
	if not def.has("rune_action"):
		def = def.duplicate()
		def.rune_action = Runes3D.Combat.action(caster, true, def)
	var tree := parent.get_tree()
	if def.get("kind") == "frost_trace":
		# 장착한 지상 마법사의 발사 표식에서만 허용한다.
		return FROST_BOLT.fire(caster, weapon_target, def, reach, base_damage)
	if def.get("kind") == "eclipse_suture":
		return ECLIPSE_SUTURE.cast(def, caster, reach, base_damage)
	if def.get("kind") == "split_ridge":
		return SPLIT_RIDGE.fire(def, caster, reach, base_damage)
	if str(def.get("kind", "")).begins_with(LEGEND.PREFIX):
		var landed := LEGEND.cast(def, caster, weapon_target, base_damage, reach)
		if landed > 0:
			_play_sound(def, origin, tree)
		return landed
	if def.get("kind") == "iron_standard":
		return IRON_STANDARD.plant(def, caster)
	if def.get("kind") == "weight_break":
		return WEIGHT_BREAK.strike(def, caster, weapon_target, base_damage)
	if def.get("kind") == "brace_strike":
		return BRACE.strike(def, caster, weapon_target, base_damage)
	if def.get("kind") == COVER.KIND:
		return COVER.strike(def, caster, weapon_target, base_damage)
	if def.get("kind") == SIDESTEP.KIND:
		if not SIDESTEP.strike(def, caster, weapon_target, base_damage):
			return 0
		_play_sound(def, origin, tree)
		return 1
	if def.get("kind") == "weakness_fracture":
		if not FRACTURE.strike(def, caster, weapon_target, base_damage):
			return 0
		_play_sound(def, origin, tree)
		return 1
	# Prepared actions compare their original definitions, then bind runes at release.
	if def.get("kind") in ["pressure_reversal", "path_snare", "retreat_wedge", "low_smoke"]:
		def = def.duplicate()
		def.erase("rune_action")
	if def.get("kind") == LOW_SMOKE.KIND:
		return LOW_SMOKE.plant(caster, def)
	if def.get("kind") == "retreat_wedge":
		return RETREAT_WEDGE.plant(caster, def)
	if def.get("kind") == "pressure_reversal":
		if not is_instance_valid(caster) or not caster.has_method("_land_pressure_reversal"):
			return 0
		var count: int = caster._land_pressure_reversal(def, base_damage)
		if count > 0:
			_play_sound(def, origin, tree)
		return count
	if def.get("kind") == "shadow_decoy":
		var distracted := SHADOW_DECOY.cast(def, parent, caster)
		if distracted > 0:
			_play_sound(def, origin, tree)
		return distracted
	if def.get("kind") == "ember_transfer":
		var sent := EMBER_TRANSFER.cast(def, origin, base_damage, reach, parent, caster, base_damage)
		if sent > 0:
			_play_sound(def, origin, tree)
		return sent
	if def.get("kind") == SIEGE_WEDGE.KIND:
		return SIEGE_WEDGE.fire(caster, weapon_target, def, base_damage)
	if def.get("kind") == "return_fire":
		if not caster is MercenaryActor3D or caster._return_aim == null \
				or not caster._return_aim.release(caster, weapon_target, def, base_damage):
			return 0
		_play_sound(def, origin, tree)
		return 1
	if def.get("kind") == "path_snare":
		if not caster is MercenaryActor3D or not caster._release_path_snare(def, base_damage):
			return 0
		_play_sound(def, origin, tree)
		return 1
	if def.get("kind") == "fixed_shot":
		if not FIXED_SHOT.release(def, origin, base_damage, reach, parent, caster, weapon_target):
			return 0
		_play_sound(def, origin, tree)
		return 1  # 발사 후 빗나가거나 문이 닫혀도 사용한 한 발이다.
	if def.get("kind") == "wave_zone":
		return _cast_wave_zone(def, origin, base_damage, reach, parent, caster)
	if def.get("kind") == "fire_barrier":
		return _cast_fire_barrier(def, origin, base_damage, reach, parent, caster)
	if def.get("kind") == "volley_cordon":
		if caster is MercenaryActor3D:
			return VOLLEY_CORDON.fire(def, origin, base_damage, reach, parent, caster)
		# 시전자 없는 고정 지점 시연은 기존 표적과 낙하 순서를 유지한다.
		return _cast_volley_cordon(def, origin, base_damage, reach, parent, caster)
	# Prepared skills above match the original definition at release. Only
	# generic hits below need this flag when the target lifts after selection.
	if caster is MercenaryActor3D and caster.merc_data != null and not caster.merc_data.is_ranged():
		def = def.duplicate()
		def["_melee"] = true
	var near := RangedSkills3D.enemies_in_range(tree, origin, reach)
	if def.get("_melee", false):
		near = near.filter(_ground_contact)
	if weapon_target != null:
		if is_instance_valid(caster) and caster.has_method("_can_reach"):
			near = near.filter(Callable(caster, "_can_reach"))
		if not near.has(weapon_target):
			return 0
		near.erase(weapon_target)
		near.push_front(weapon_target)
	if near.is_empty():
		return 0
	var dmg := maxi(1, roundi(base_damage * float(def.get("power", 1.0))))
	var ink := FX.Contact.steel_for(caster) if def.has("art") else ""
	if def.get("art") in ["sweep", "lunge", "pierce"] and not PRO.legacy and FX.CRUSH.wields(caster):
		ink = "blunt"   # 명중 그림도 베인 자국 대신 충격으로
	var first: Node3D = near[0]
	if def.get("only_roles", false) and target_roles.is_empty():
		target_roles = def.target_roles
	for role in target_roles:
		var index := near.find_custom(func(enemy):
			return enemy.get("role") == role and (not is_instance_valid(caster)
				or not caster.has_method("_can_reach") or caster._can_reach(enemy)))
		if index >= 0:
			first = near[index]
			break
	if def.get("only_roles", false) and not target_roles.has(first.get("role")):
		return 0
	if def.has("expose_armor") and (not first.has_method("apply_armor_exposure") or float(first.get("armor")) >= 1.0):
		return 0
	var dir := Vector3(first.global_position.x - origin.x, 0.0, first.global_position.z - origin.z).normalized()
	var hits: Array = []
	var center := origin
	match str(def.get("kind", "")):
		"single":
			hits = [first]
		"multi":
			hits = near.slice(0, int(def.get("count", 3)))
		"proj_aoe":
			center = first.global_position
			hits = EnemyGrid3D.near(tree, center, float(def.get("radius", 2.5)))
		"self_aoe":
			var radius := float(def.get("radius", 4.0))
			if weapon_target == null:
				hits = EnemyGrid3D.near(tree, origin, radius)
			else:
				hits = near.filter(func(e): return WorldCoords3D.distance_xz(origin, e.global_position) <= radius)
		"area":
			center = RangedSkills3D._densest(near, float(def.get("radius", 4.0)))
			hits = EnemyGrid3D.near(tree, center, float(def.get("radius", 4.0)))
		"chain":
			hits = _chain(near, int(def.get("count", 6)))
		"cone":
			var cos_half := cos(deg_to_rad(float(def.get("angle", 60.0)) / 2.0))
			var cone_targets := RangedSkills3D.enemies_in_range(tree, origin, float(def.reach)) if def.has("reach") else near
			for e in cone_targets:
				var rel := Vector3(e.global_position.x - origin.x, 0.0, e.global_position.z - origin.z)
				if rel.length() < 0.5 or rel.normalized().dot(dir) >= cos_half:
					hits.append(e)
		"line":
			var d2 := Vector2(dir.x, dir.z)
			for e in near:
				var rel := Vector2(e.global_position.x - origin.x, e.global_position.z - origin.z)
				if e == weapon_target or (rel.dot(d2) > 0.0 and absf(rel.cross(d2)) <= float(def.get("width", 1.4))):
					hits.append(e)
				if hits.size() >= int(def.get("count", 6)):
					break
	# An area or cone can perform its own query after the initial selection.
	if def.get("_melee", false):
		hits = hits.filter(_ground_contact)
	if hits.size() < int(def.get("min_targets", 1)):
		return 0
	if def.get("arrows", false) and def.get("kind") == "line":
		_cast_piercing_bolt(def, origin, dir, dmg, reach, parent, caster)
		return hits.size()
	if def.has("art"):  # 검사 기술: 시전자가 직접 움직이며 벤다(피해는 아래 delay에)
		if caster is MercenaryActor3D and caster._model3d != null:
			caster._model3d.resolve_selected(str(def.art), float(def.get("delay", 0.0)))
		var bash: BashCue
		if def.art == "shield_bash" and caster is MercenaryActor3D and caster._vfx_look == "shield_bulwark":
			bash = BashCue.for_tree(tree)
			if bash != null:
				bash.listen()
		SwordArts3D.perform(def, caster, origin, dir, first, reach, parent)
		if bash != null:
			def = def.duplicate()
			def["_bash_sound"] = bash.finish_listening(origin)
	# 큰 그림(범위 이펙트)
	var vfx := str(def.get("vfx", ""))
	if vfx != "":
		match str(def.get("kind", "")):
			"area", "self_aoe":
				# 마법진은 바닥 판정 크기, 그 위의 속성별 모양은 월드 공간의 메시다.
				var r := float(def.get("radius", 4.0))
				var delay0 := float(def.get("delay", 0.0))
				match str(def.get("ground3d", "")):
					"frost_burst":
						_frost_crystals(center, r, parent)
						if PRO.legacy:
							_frost_ground(center, r, parent)
							_circle_fx(center, r, 0.18, str(def.get("element", "")), parent, false, true)
						else:  # 2026-12-24 4묶음: 몸에서 확 퍼지는 냉기 고리와 얼어붙은 원판
							PRO.frost_burst(parent, center, r)
					"storm":
						if PRO.legacy:
							_lightning_storm(center, r, delay0, parent)
						else:  # 2026-12-24 4묶음: 마법진 없이 바닥 전기 금(예고)·낙뢰 다섯 줄기(공용 _bolt 그대로)·불티·전기 고리
							PRO.storm_field(parent, center, r, delay0)
							_storm_bolts(center, r, delay0, parent)
					"spikes":
						_ice_spikes(center, r, delay0, parent)
						if PRO.legacy:
							_circle_fx(center, r, delay0, str(def.get("element", "")), parent, false, true)
						else:  # 2026-12-24 4묶음: 서리 금(예고)·얼음 조각·냉기
							PRO.ice_spikes(parent, center, r, delay0)
					"prison":
						_frost_prison(center, r, float(def.get("stun", 1.0)), parent, PRO.legacy)
						if not PRO.legacy:  # 2026-12-24 4묶음: 얼어붙는 바닥 금·얼음 충격 고리·냉기
							PRO.frost_prison(parent, center, r, float(def.get("stun", 1.0)))
					"earth_spikes":
						_earth_spikes(center, r, delay0, parent)
						if PRO.legacy:
							_circle_fx(center, r, delay0, str(def.get("element", "")), parent, false, true)
						else:  # 2026-12-24 4묶음: 갈라지는 땅(예고)·튀는 돌·흙먼지
							PRO.earth_spikes(parent, center, r, delay0)
					"quake":
						if PRO.legacy:
							_earthquake(center, r, delay0, parent)
						else:  # 2026-12-24 1묶음: 갈라지는 땅과 흙먼지 충격파(skill_pro.gd)
							PRO.earthquake(parent, center, r, delay0)
					"volley":  # 화살비: 마법진 없이 쏟아지는 화살만
						FX.Projectile.rain(parent, center, r, delay0)
					"gale":
						if PRO.legacy:
							_wind_gale(center, r, parent)
							_circle_fx(center, r, delay0, str(def.get("element", "")), parent, true, true)
						else:  # 2026-12-24 3묶음: 판 전체를 쓰는 바람 띠 + 깔때기 넷
							PRO.gale(parent, center, r, delay0)
					"meteor":
						if SmoothVfx3D.enabled:  # 2026-12-14 시험: 도트 없는 화면용 매끈한 3D 메테오
							SmoothVfx3D.meteor(center, r, delay0, parent)
						else:
							METEOR.play(parent, center, r, delay0)
					_:
						match vfx:
							"aoe_fire_wall":  # 2026-12-23 상용 게임식(연속 그림 입자·바닥 자국)으로 다시 만듦
								if PRO.legacy:
									FX.Fire.flames(parent, center, r, 1.85, true)
								else:
									PRO.fire_curtain(parent, center, r)
							"water_vortex":
								if PRO.legacy:
									FX.Currents.spiral(parent, center, r, "pool")
								else:  # 2026-12-24 1묶음: 가운데로 감겨 꺼지는 물 나선
									PRO.vortex(parent, center, r)
							"fx_wind_swirl":
								if PRO.legacy:
									FX.Currents.spiral(parent, center, r, "swirl")
								else:  # 2026-12-24 1묶음: 몸 둘레를 도는 바람 날
									PRO.swirl(parent, center, r)
							"aoe_tornado":
								if PRO.legacy:
									FX.Currents.spiral(parent, center, r, "funnel")
								else:  # 2026-12-24 3묶음: 서서 도는 깔때기 바람 기둥
									PRO.tornado(parent, center, r, delay0)
							"fx_rock_impact":
								if PRO.legacy:
									FX.Fire.fall(parent, center, r, delay0, false)
								else:  # 2026-12-26 낙석 전용 그림(먼지가 용병을 덮지 않게 낮게 깐다)
									FX.SHOT.rockfall(parent, center, r, delay0)
							"fx_discharge":
								if not PRO.legacy:  # 2026-12-24 1묶음: 퍼지는 전기 고리(맞은 적 연결 번개는 release 그대로)
									PRO.discharge(parent, center, r)
							_:
								_fx(vfx, center + Vector3.UP * 0.05, parent)
						if PRO.legacy or not vfx in ["aoe_fire_wall", "water_vortex", "fx_wind_swirl", "fx_discharge", "aoe_tornado", "fx_rock_impact"]:  # 새 모양은 이펙트 자체가 범위를 그린다
							_circle_fx(center, r, delay0, str(def.get("element", "")), parent, false, true)
			"cone":
				var pro_cone: bool = not PRO.legacy and (str(def.get("ground3d", "")) == "slam" or vfx in ["water_spray", "wind_gust"])
				if pro_cone:  # 2026-12-24 3묶음: 새 모양이 부채꼴 범위를 스스로 그린다(갈라지는 땅 / 몰아치는 바람 / 흩뿌리는 물)
					var cone_reach := float(def.get("reach", reach))
					var cone_angle := float(def.get("angle", 60.0))
					if str(def.get("ground3d", "")) == "slam":
						PRO.earth_slam(parent, origin, dir, cone_reach, cone_angle)
					elif vfx == "water_spray":
						FX.SHOT.spray(parent, origin, dir, cone_reach, cone_angle)
					else:
						FX.SHOT.gust(parent, origin, dir, cone_reach, cone_angle)
				else:
					FX.Currents.sector(parent, origin, dir, float(def.get("reach", reach)), float(def.get("angle", 60.0)), float(def.get("delay", 0.15)), str(def.get("element", "")))
				if pro_cone:
					pass
				elif str(def.get("ground3d", "")) == "slam":  # 지면 충격: 맞은 자리 바닥이 갈라지고 돌이 튄다
					_earth_slam(first.global_position, parent)
				elif vfx in ["water_spray", "wind_gust"]:
					FX.Currents.fan(parent, origin, dir, float(def.reach), float(def.angle), vfx == "water_spray", 0.18)
				else:
					_fx(vfx, first.global_position, parent, 1, dir)
	# 기존 높이와 속도로 비행 시간을 계산한다. 보이는 무기 위치나 카메라 각도가 판정을 바꾸지 않는다.
	var delay := float(def.get("delay", 0.0))
	var from := origin + Vector3.UP * 1.2
	if def.has("proj"):
		delay = clampf(from.distance_to(first.global_position + Vector3.UP) / RangedSkills3D.ORB_SPEED, 0.12, 0.8)
	elif def.get("arrows", false):
		for e in hits:
			delay = maxf(delay, clampf(from.distance_to(e.global_position + Vector3.UP) / RangedSkills3D.SHOT_SPEED, 0.12, 0.8))
	FX.release(def, parent, origin, caster, hits, center, dir, delay)
	if str(def.get("kind", "")) == "proj_aoe" and PRO.legacy:   # 2026-12-24 5묶음: 새 방식은 마법진 원판 없이 터짐만
		_circle_fx(center, float(def.get("radius", 2.5)), delay, str(def.get("element", "")), parent, false, true)
	if str(def.get("kind", "")) == "line" and not def.has("art") and not def.has("arrows") and not PRO.legacy and str(def.get("proj", "")) == "bolt_water_jet":
		PRO.jet(parent, origin, dir, reach, float(def.get("width", 1.4)))   # 2026-12-24 3묶음: 고압 물줄기
	elif str(def.get("kind", "")) == "line" and not def.has("art") and not def.has("arrows"):
		FX.Currents.channel(parent, origin, dir, reach, float(def.get("width", 1.4)) * 2.0, str(def.get("element", "")))
	if delay > 0.0:
		# 전술 일시정지 중에는 날아가는 메시와 피해 예약이 함께 멈춰야 한다.
		if str(def.get("kind", "")) in ["area", "proj_aoe"]:
			tree.create_timer(delay, false, true).timeout.connect(_land_in_area.bind(def, center, dmg, dir, parent, ink))
		else:
			var impact_timer := tree.create_timer(delay, false)
			var presentation := def
			if def.has("art") and caster is MercenaryActor3D and caster._model3d != null:
				var model := caster._model3d as MercModel3D
				model.follow_art(impact_timer, str(def.art), first)
				if def.art == "shield_bash" and model._brace_step > 0.0:
					presentation = def.duplicate()
					presentation["_bash_contact"] = model.bash_contact.bind(model._art_serial)
			impact_timer.timeout.connect(_land.bind(presentation, hits, center, dmg, dir, parent, ink))
	else:
		_land(def, hits, center, dmg, dir, parent, ink)
	if def.has("echo"):
		var caster_ref: WeakRef = weakref(caster) if is_instance_valid(caster) else null
		var echo_timer := tree.create_timer(delay + float(def.echo), false, true)
		if caster is MercenaryActor3D and caster._model3d != null:
			caster._model3d.follow_echo(echo_timer)
		echo_timer.timeout.connect(_land_echo.bind(def, first, origin, reach, dmg, dir, parent, caster_ref, ink))
	if not def.has("art"):
		_play_sound(def, origin, tree)
	return hits.size()


static func _land_in_area(def: Dictionary, center: Vector3, dmg: int, dir: Vector3, parent: Variant, ink: String) -> void:
	if not is_instance_valid(parent) or not parent.is_inside_tree() or parent.is_queued_for_deletion():
		return
	if def.get("ground3d") == "meteor":
		FX.CRUSH.impact_sound(parent, center)
	var hits := EnemyGrid3D.near(parent.get_tree(), center, float(def.get("radius", 4.0)))
	_land(def, hits, center, dmg, dir, parent, ink)


static func _land_echo(def: Dictionary, enemy: Variant, origin: Vector3, reach: float, damage: int, dir: Vector3,
		parent: Variant, caster_ref: WeakRef, ink: String) -> void:
	if not is_instance_valid(enemy) or not enemy.is_inside_tree() or not enemy.get("alive"):
		return
	var caster := caster_ref.get_ref() as Node3D if caster_ref != null else null
	if caster_ref != null and (not is_instance_valid(caster) or not caster.is_inside_tree() or caster.get("alive") == false):
		return
	var source: Vector3 = caster.global_position if is_instance_valid(caster) and caster.is_inside_tree() else origin
	if WorldCoords3D.distance_xz(source, enemy.global_position) > reach:
		return
	if is_instance_valid(caster) and caster.has_method("_can_reach") and not caster._can_reach(enemy):
		return
	if PRO.legacy and is_instance_valid(parent) and parent.is_inside_tree():   # 새 방식은 둘째 찌르기도 THRUST가 그린다
		FX.Blade.cut(parent, FX.Contact.impact(enemy), "rose", -0.42, 0.57)
	_land(def, [enemy], origin, damage, dir, parent, ink)


## 이륙 전에 예약한 근접 타격도 실제 접촉 시점에 검사한다.
static func _ground_contact(enemy: Variant) -> bool:
	return is_instance_valid(enemy) and not (enemy is EnemyActor3D and enemy.is_airborne())


## 장면이 먼저 끝나면 타이머에 바인딩된 부모가 무효가 된다. Node로 변환하기 전에 확인한다.
static func _land(def: Dictionary, hits: Array, center: Vector3, dmg: int, dir: Vector3, parent: Variant, ink := "steel") -> void:
	if not is_instance_valid(parent) or not parent.is_inside_tree() or parent.is_queued_for_deletion():
		return
	if def.get("_melee", false):
		hits = hits.filter(_ground_contact)
	if not def.get("rune_action", {}).is_empty() and Runes3D.Combat.owner_of(def.rune_action) == null:
		return
	var fireball: bool = def.get("kind") == "proj_aoe" and def.get("element") == "fire" and not PRO.legacy   # 2026-12-25 화염구 전용 폭발(자국도 스스로 그린다)
	if def.has("light") and not hits.is_empty():  # 2026-12-07 맞는 순간 주변을 밝힌다(사용자: 메테오 전후 비교에서 "아래가 훨 좋다")
		var lt: Array = def.light
		var area := str(def.get("kind", "")) in ["area", "proj_aoe", "self_aoe"]
		var at: Vector3 = center if area or not is_instance_valid(hits[0]) else (hits[0] as Node3D).global_position
		_impact_glow(at, Color(lt[0], lt[1], lt[2]), float(lt[3]) * (0.55 if fireball else 1.0), float(lt[4]), float(lt[5]), float(lt[6]), parent)
	if def.has("mark") and not fireball:  # 바닥 자국(그을음·젖은 땅): 범위 스킬은 가운데, 단일 스킬은 맞은 적 발밑
		var m: Array = def.mark
		var spots: Array = [center] if def.get("kind", "") in ["area", "proj_aoe", "self_aoe"] else hits.filter(func(e): return is_instance_valid(e)).map(func(e): return e.global_position)
		for at in spots:
			_ground_patch(at, float(m[3]), parent, _patch_tex(), Color(m[0], m[1], m[2]), 1.0, 0.15, float(m[4]), 1.0)
	if str(def.get("kind", "")) == "proj_aoe":
		if fireball:
			FX.FIREBALL.burst(parent, center, float(def.get("radius", 2.5)))
		else:
			FX.Contact.burst(parent, center + FX.Geo.view(parent).y * 2.35, str(def.element), 1.38)
			if not PRO.legacy:
				PRO.impact(parent, center, center + Vector3.UP, str(def.element), float(def.get("radius", 2.5)) * 0.8)
	Runes3D.Combat.Reactions.aim(def.get("rune_action", {}), hits, center)
	for e in hits:
		if not is_instance_valid(e) or not e.get("alive"):
			continue
		FX.land(def, parent, e, (e.global_position - center).normalized() if def.get("art") == "round_cut" else dir, ink)
		if def.has("expose_armor") and e.has_method("apply_armor_exposure"):
			e.apply_armor_exposure(float(def.expose_armor))
		if e.has_method("take_damage"):
			if def.has("_bash_sound"):
				Runes3D.Combat.direct(def.get("rune_action", {}), e, dmg, null, def._bash_sound)
			else:
				Runes3D.Combat.direct(def.get("rune_action", {}), e, dmg)
		if def.has("slow"):
			RangedSkills3D._slow(e, float(def.slow[0]), float(def.slow[1]))
		if def.has("stun"):
			stun(e, float(def.stun))
		if def.has("burn"):
			_burn(e, maxi(1, roundi(dmg * float(def.burn[0]))), float(def.burn[1]))
		if def.has("push"):
			var respect_solids: bool = def.get("kind") == "wave_zone" or str(def.get("art", "")).begins_with("axe_")
			_shove(e, e.global_position + dir * float(def.push), 0.3, respect_solids)
		if def.has("pull_distance"):
			var stop_distance := maxf(0.0, WorldCoords3D.distance_xz(center, e.global_position) - 1.2)
			var pull_distance := minf(float(def.pull_distance), stop_distance)
			if pull_distance > 0.0:
				_shove(e, e.global_position - dir * pull_distance, 0.19, true)
		if def.get("pull", false):   # true = 0.6, 숫자면 그만큼(공간 압축 0.9)
			var pull = def.pull
			_shove(e, e.global_position.lerp(Vector3(center.x, e.global_position.y, center.z), 0.6 if pull is bool else float(pull)), 0.6)
	Runes3D.Combat.Reactions.settle(def.get("rune_action", {}))


## 경직: 그동안 움직이지도 공격하지도 않는다(EnemyActor3D._physics_process가 stun_until을 본다).
static func stun(e: Node, seconds: float) -> void:
	if not is_instance_valid(e):
		return
	var until := Time.get_ticks_msec() + int(seconds * 1000.0)
	e.set_meta("stun_until", maxi(until, int(e.get_meta("stun_until", 0))))


static func is_stunned(e: Node) -> bool:
	return e.has_meta("stun_until") and Time.get_ticks_msec() < int(e.get_meta("stun_until"))


## 화상: 1초마다 per_tick 피해, seconds초 동안.
static func _burn(e: Node, per_tick: int, seconds: float) -> void:
	BURN_TICKS.add(e, per_tick, seconds)


static func _shove(e: Node3D, to: Vector3, seconds: float, respect_solids := false) -> void:
	# A position tween must never retain an airborne Y after landing.
	if e is EnemyActor3D and e.is_airborne():
		e._specials.interrupt()
		to.y = e.global_position.y
		respect_solids = true
	if respect_solids and e is PhysicsBody3D:
		var collision := KinematicCollision3D.new()
		if (e as PhysicsBody3D).test_move(e.global_transform, to - e.global_position, collision):
			to = e.global_position + collision.get_travel()
	var tw := e.create_tween()
	tw.tween_property(e, "global_position", Vector3(to.x, e.global_position.y, to.z), seconds).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


static func _chain(near: Array, count: int) -> Array:
	var hits: Array = []
	var current: Node3D = near[0]
	var left: Array = near.duplicate()
	while current != null and hits.size() < count:
		hits.append(current)
		left.erase(current)
		var next: Node3D = null
		var best := 6.0
		for e in left:
			var d := WorldCoords3D.distance_xz(e.global_position, current.global_position)
			if d < best:
				best = d
				next = e
		current = next
	return hits


static func _direction_out(caster: Node3D, origin: Vector3, center: Vector3) -> Vector3:
	var forward := (center - WorldCoords3D.flatten(origin)).normalized()
	if is_instance_valid(caster) and caster.has_method("get_defense_zone"):
		var zone := int(caster.call("get_defense_zone"))
		var zone_name := str(MercenaryData.DEFENSE_NAMES.get(zone, "")).to_lower()
		forward = WorldCoords3D.DIRECTION_XZ.get(zone_name, forward)
	return Vector3.FORWARD if forward.is_zero_approx() else forward


static func _cast_fire_barrier(def: Dictionary, origin: Vector3, base_damage: int, reach: float, parent: Node, caster: Node3D) -> int:
	var tree := parent.get_tree()
	var near := RangedSkills3D.enemies_in_range(tree, origin, reach)
	if near.is_empty():
		return 0
	var width := float(def.width)
	var depth := float(def.depth)
	var duration := float(def.duration)
	var center := WorldCoords3D.flatten(RangedSkills3D._densest(near, width * 0.5))
	var normal := _direction_out(caster, origin, center)
	var edge := center - normal * depth * 0.5
	var size := Vector2(depth, width * 0.5)
	var targets := _strip_targets(tree, edge, normal, size)
	var hit := {}
	var damage := maxi(1, roundi(base_damage * float(def.power)))
	FIRE_BARRIER.play(parent, center, normal, width, depth, duration)
	var barrier := parent.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	barrier.tween_method(func(_time: float):
		for enemy in _strip_targets(tree, edge, normal, size):
			var id: int = enemy.get_instance_id()
			if not hit.has(id):
				hit[id] = true
				FX.Contact.burst(parent, FX.Contact.impact(enemy, 1.3), "fire", 0.62)
				_land(def, [enemy], center, damage, normal, parent), 0.0, duration, duration)
	_play_sound(def, origin, tree)
	return maxi(1, targets.size())


static func _cast_volley_cordon(def: Dictionary, origin: Vector3, base_damage: int, reach: float, parent: Node, caster: Node3D) -> int:
	var tree := parent.get_tree()
	var near := RangedSkills3D.enemies_in_range(tree, origin, reach)
	if near.is_empty():
		return 0
	var radius := float(def.radius)
	var center := WorldCoords3D.flatten(RangedSkills3D._densest(near, radius))
	var forward := _direction_out(caster, origin, center)
	var spacing := float(def.spacing)
	var damage := maxi(1, roundi(base_damage * float(def.power)))
	var struck := {}
	for i in 3:
		var landing := center + forward * spacing * (i - 1)
		var delay := float(def.delay) + i * float(def.gap)
		FX.Projectile.volley_warning(parent, landing, radius, delay)
		FX.Projectile.rain(parent, landing, radius, delay, "snipe")
		tree.create_timer(delay, false, true).timeout.connect(_land_volley_cordon.bind(def, parent, landing, forward, damage, struck))
	return near.size()


static func _land_volley_cordon(def: Dictionary, parent: Variant, center: Vector3, dir: Vector3, damage: int, struck: Dictionary) -> void:
	if not is_instance_valid(parent) or not parent.is_inside_tree() or parent.is_queued_for_deletion():
		return
	var hits := EnemyGrid3D.near(parent.get_tree(), center, float(def.radius))
	var fresh := []
	for enemy in hits:
		var id: int = enemy.get_instance_id()
		if not struck.has(id):
			struck[id] = true
			fresh.append(enemy)
	FX.Contact.burst(parent, center + Vector3.UP * 0.38, "sun", float(def.radius) * 0.55)
	_play_sound(def, center, parent.get_tree())
	_land(def, fresh, center, damage, dir, parent)


static func _cast_wave_zone(def: Dictionary, origin: Vector3, base_damage: int, reach: float, parent: Node, caster: Node3D) -> int:
	var tree := parent.get_tree()
	var near := RangedSkills3D.enemies_in_range(tree, origin, maxf(reach, float(def.reach)))
	if near.is_empty():
		return 0
	var half_width := float(def.width) * 0.5
	var depth := float(def.depth)
	var center := WorldCoords3D.flatten(RangedSkills3D._densest(near, half_width))
	var forward := _direction_out(caster, origin, center)
	var start := center - forward * depth * 0.5
	var wait := float(def.delay)
	var travel := float(def.travel)
	var damage := maxi(1, roundi(base_damage * float(def.power)))
	var state := {"front": -0.001, "hit": {}}
	var size := Vector2(depth, half_width)
	if PRO.legacy:  # 2026-12-23 새 해일은 유리 상자 같은 바닥 테두리 없이 파도 자체가 범위를 그린다
		FX.Currents.wave_zone(parent, start, forward, depth, half_width * 2.0, wait + travel)
	_wave_front(parent, start, forward, size, wait, travel,
		_hit_swept_strip.bind(def, parent, start, forward, size, damage, state))
	_play_sound(def, origin, tree)
	return maxi(1, _strip_targets(tree, start, forward, size).size())


static func _cast_piercing_bolt(def: Dictionary, origin: Vector3, dir: Vector3, damage: int, reach: float, parent: Node, caster: Node3D) -> void:
	if dir.is_zero_approx():
		return
	var muzzle := FX.Contact.source(caster, origin + Vector3.UP * 1.2, dir)
	var start := muzzle
	var model := caster.get("_model3d") as MercModel3D if is_instance_valid(caster) else null
	if model and model._pierce and model.released_now():
		start = model._pierce.source(dir)
	var length := maxf(0.01, reach - Vector3(start.x - origin.x, 0.0, start.z - origin.z).dot(dir))
	var end := start + dir * length
	var travel := length / RangedSkills3D.SHOT_SPEED
	var size := Vector2(length, float(def.width))
	var state := {"front": -0.001, "hit": {}}
	# 화살 홈에서 출발한 화면의 볼트가 원래 관통선을 넘어서 먼저 맞아 보이지 않게 한다.
	var offset := muzzle - start
	var join_at := minf(length, maxf(3.0, 1.7 * maxf(0.0, offset.dot(dir)) + 1.0))
	if PRO.legacy:
		FX.Contact.burst(parent, muzzle, "sun", 0.52)
	else:   # 2026-12-25 관통 화살 전용 그림
		FX.PIERCE.shoot(parent, muzzle, start, end, travel, join_at)
	state.flight = FX.Projectile.fly(parent, muzzle, end, travel, "pierce", 1.0, null, 0.0, 3.0, null, func(t: float):
		if not offset.is_zero_approx() and is_instance_valid(state.flight):
			var remaining := 1.0 - smoothstep(0.0, join_at, t * length)
			var bolt := state.flight as MeshInstance3D
			bolt.global_position = start.lerp(end, t) + offset * remaining
		_hit_swept_strip(t * length, def, parent, start, dir, size, damage, state))
	_play_sound(def, origin, parent.get_tree())


static func _strip_targets(tree: SceneTree, start: Vector3, forward: Vector3, size: Vector2) -> Array:
	var side := forward.cross(Vector3.UP)
	var center := start + forward * size.x * 0.5
	var radius := Vector2(size.x * 0.5, size.y).length()
	return EnemyGrid3D.near(tree, center, radius).filter(func(e):
		var offset: Vector3 = e.global_position - start
		var along := offset.dot(forward)
		return along >= 0.0 and along <= size.x and absf(offset.dot(side)) <= size.y)


static func _hit_swept_strip(front: float, def: Dictionary, parent: Node, start: Vector3, forward: Vector3,
		size: Vector2, damage: int, state: Dictionary) -> void:
	var back := float(state.front)
	if is_equal_approx(back, front):
		return
	state.front = front
	var hit: Dictionary = state.hit
	var limit := int(def.get("count", 0))
	if limit > 0 and hit.size() >= limit:
		return
	var band_start := start + forward * back
	var band := Vector2(front - back, size.y)
	# 2026-12-23 해일 v3: 초승달 앞선. 양 끝은 뒤처진 만큼 늦게 맞고, 마지막(무너짐)에 범위 안 남은 적을 모두 덮친다.
	var crescent: bool = def.get("kind") == "wave_zone" and not PRO.legacy
	if crescent:
		band_start = start
		band = Vector2(front, size.y)
	var targets := _strip_targets(parent.get_tree(), band_start, forward, band)
	if crescent and front < size.x - 0.001:
		var side := forward.cross(Vector3.UP)
		targets = targets.filter(func(e):
			var o: Vector3 = e.global_position - start
			return o.dot(forward) <= front - PRO.wave_lag(absf(o.dot(side)) / size.y, size.x))
	if limit > 0:
		targets.sort_custom(func(a, b):
			return (a.global_position - start).dot(forward) < (b.global_position - start).dot(forward))
	for e in targets:
		var id: int = e.get_instance_id()
		if hit.has(id):
			continue
		hit[id] = true
		if def.get("kind") == "wave_zone":
			FX.Contact.burst(parent, FX.Contact.impact(e, 1.2), "water", 0.71)
		_land(def, [e], start, damage, forward, parent)
		if limit > 0 and hit.size() >= limit:
			break


static func _wave_front(parent: Node, start: Vector3, forward: Vector3, size: Vector2, wait: float,
		travel: float, on_step: Callable = Callable()) -> void:
	if not PRO.legacy:  # 2026-12-23 해일 다시 만듦: 말린 파도 몸통·물 셰이더·찢긴 물보라(skill_pro.gd)
		PRO.tidal_wave(parent, start, forward, size, wait, travel, on_step)
		return
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segments := 24
	var half_width := size.y
	var sweep := 0.28
	var setbacks := [0.22, 0.36, 0.17, 0.0, 0.28, 0.75, 1.44, 2.70]
	var heights := [0.06, 0.72, 1.75, 2.67, 2.51, 1.48, 0.46, 0.06]
	var crest := [Color("2cb9c78c"), Color("124f7db8"), Color("2497baca"), Color("81d8e7d6"),
		Color("b9eee1c5"), Color("55c2ccc5"), Color("23768b8c"), Color("2bc0cc00")]
	for slice in segments + 1:
		var across := lerpf(-1.0, 1.0, float(slice) / segments)
		var taper := 1.0 - pow(absf(across), 3.0)
		var profile := FX.Currents.wave_profile(across, sweep)
		for row in setbacks.size():
			var height := lerpf(0.08, float(heights[row]), profile.y)
			var tint: Color = crest[row]
			tint.a *= smoothstep(0.0, 0.40, taper)
			surface.set_color(tint)
			surface.add_vertex(Vector3(across * half_width, height, profile.x - float(setbacks[row])))
	var wave := _make_vfx_mesh(parent, surface, setbacks.size(), segments + 1)
	wave.global_basis = Basis(Vector3.UP.cross(forward), Vector3.UP, forward)
	wave.global_position = start
	wave.visible = false
	wave.add_to_group(&"skill_vfx_3d")
	var tween := wave.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tween.tween_interval(wait)
	tween.tween_callback(func():
		wave.show()
		FX.Currents.foam(wave, half_width, sweep, travel))
	tween.tween_method(func(front: float):
		wave.global_position = start + forward * front
		wave.scale.y = lerpf(0.40, 1.0, smoothstep(0.0, 0.35, front / size.x))
		if on_step.is_valid():
			on_step.call(front), 0.0, size.x, travel)
	tween.tween_property(wave, "scale:y", 0.25, 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.parallel().tween_property(wave, "transparency", 1.0, 0.30)
	tween.tween_callback(wave.queue_free)


static var _vfx_mesh_mat: StandardMaterial3D


static func _make_vfx_mesh(parent: Node, surface: SurfaceTool, columns: int, rows: int) -> MeshInstance3D:
	for row in rows - 1:
		for column in columns - 1:
			var a := row * columns + column
			var b := a + columns
			for index in [a, b, a + 1, a + 1, b, b + 1]:
				surface.add_index(index)
	if _vfx_mesh_mat == null:  # 2026-12-16 줄기마다 새 재질이면 번개 사슬이 매번 ~13ms 멈췄다. 같이 쓰고 사라짐은 transparency로
		_vfx_mesh_mat = StandardMaterial3D.new()
		_vfx_mesh_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_vfx_mesh_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_vfx_mesh_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_vfx_mesh_mat.vertex_color_use_as_albedo = true
		_vfx_mesh_mat.render_priority = 2
	var instance := MeshInstance3D.new()
	instance.mesh = surface.commit()
	instance.material_override = _vfx_mesh_mat
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.top_level = true
	parent.add_child(instance)
	return instance


## 2026-12-07 서리 분출: 범위만큼 바닥에 서리 데칼(가장자리 페더링)이 번지고, 얼음 가루가 바깥으로 퍼진다.
static var _frost_tex: ImageTexture
static var _crystal_mesh: ArrayMesh
static var _crystal_mat: ShaderMaterial


## 바닥에 눕힌 판(서리 자국·경고 원·그을음). Decal 노드는 적·이펙트 그림(Sprite3D)에도 찍혀 뭉개져서 판으로 그린다.
## grow초 동안 35%→100%로 번지며 peak_a까지 진해지고, hold초 머문 뒤 fade초에 걸쳐 사라진다.
static func _ground_patch(center: Vector3, radius: float, parent: Node, tex: Texture2D, tint: Color, peak_a: float, grow: float, hold: float, fade: float) -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(radius * 2.0, radius * 2.0)
	var pmat := StandardMaterial3D.new()
	pmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pmat.albedo_texture = tex
	pmat.albedo_color = Color(tint, 0.0)
	pmat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	pmat.render_priority = 1  # 반투명 땅보다 나중에 그린다. 캐릭터는 깊이로 앞에 남는다
	var decal := MeshInstance3D.new()
	decal.mesh = plane
	decal.material_override = pmat
	decal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(decal)
	decal.global_position = center + Vector3.UP * 0.04
	decal.scale = Vector3(0.35, 1, 0.35)
	var tw := decal.create_tween()
	tw.tween_property(pmat, "albedo_color:a", peak_a, minf(0.12, grow))
	tw.parallel().tween_property(decal, "scale", Vector3.ONE, grow).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_interval(hold)
	tw.tween_property(pmat, "albedo_color:a", 0.0, fade)
	tw.tween_callback(decal.queue_free)


## 2026-12-14 보라 낙뢰 애니풍 마법진(사용자 확정 방향): 떨어지기 전(delay) 실제 반경만큼
## 마법진이 그려지며 안쪽 문양이 돌고, 닿는 순간 빛기둥과 번개 다섯 줄기가 내리꽂히며,
## 그을음·잔향이 남는다. 에셋 없이 절차적 메쉬+셰이더만 사용(마법진 반경=실제 범위).
const _STORM_VIOLET := Color(0.42, 0.12, 1.0)
const _STORM_LAV := Color(0.72, 0.42, 1.0)
const _STORM_WHITE := Color(1.0, 0.97, 1.0)


## 2026-12-24 4묶음: 마법진 없이 낙뢰 줄기만(_lightning_storm과 같은 자리·간격).
static func _storm_bolts(center: Vector3, radius: float, delay: float, parent: Node) -> void:
	var rng := RandomNumberGenerator.new()
	var count := 5
	for i in count:
		var at := center
		if i > 0:
			var a := TAU * (i + rng.randf_range(-0.25, 0.25)) / (count - 1)
			at = center + Vector3(cos(a), 0, sin(a)) * radius * rng.randf_range(0.35, 0.8)
		parent.get_tree().create_timer(delay + i * 0.06, false).timeout.connect(func():
			if is_instance_valid(parent) and parent.is_inside_tree():
				_bolt(at, parent))


static func _lightning_storm(center: Vector3, radius: float, delay: float, parent: Node) -> void:
	var root := Node3D.new()
	parent.add_child(root)
	root.global_transform = Transform3D(Basis.IDENTITY, center)
	var mats: Array = []  # [재질, 기본 알파] — 마법진 전체 페이드용
	var circle := _storm_circle(radius, mats)
	root.add_child(circle)
	var glow := _storm_ground_glow(radius * 1.18, _STORM_VIOLET)
	root.add_child(glow)
	var mote_mats: Array = []
	var motes := _storm_motes(radius, mote_mats)
	root.add_child(motes)
	var form := maxf(delay, 0.18)
	circle.scale = Vector3(0.55, 1.0, 0.55)
	var tw := root.create_tween()
	tw.set_parallel(true)
	tw.tween_property(circle, "scale", Vector3.ONE, form).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_method(_storm_set_alpha.bind(mats), 0.0, 1.0, minf(form, 0.22))
	tw.tween_method(_storm_set_shader_alpha.bind(glow), 0.0, 0.55, form)
	tw.tween_property(circle.get_node("Inner"), "rotation:y", 1.5, delay + 1.75).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(circle.get_node("Outer"), "rotation:y", -0.6, delay + 1.75).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(motes, "position:y", 2.6, delay + 1.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	# 잔향: 타격 뒤 마법진이 옅어지며 사라진다
	var fade := root.create_tween()
	fade.tween_interval(delay + 0.35)
	fade.tween_method(_storm_set_alpha.bind(mats), 1.0, 0.4, 0.5)
	fade.tween_method(_storm_set_alpha.bind(mats), 0.4, 0.0, 0.9)
	var glow_fade := root.create_tween()
	glow_fade.tween_interval(delay + 0.1)
	glow_fade.tween_method(_storm_set_shader_alpha.bind(glow), 0.55, 0.95, 0.08)
	glow_fade.tween_method(_storm_set_shader_alpha.bind(glow), 0.95, 0.12, 0.55)
	glow_fade.tween_method(_storm_set_shader_alpha.bind(glow), 0.12, 0.0, 1.1)
	var mote_fade := root.create_tween()
	mote_fade.tween_interval(delay + 0.6)
	mote_fade.tween_method(_storm_set_alpha.bind(mote_mats), 1.0, 0.0, 0.9)
	root.create_tween().tween_interval(delay).finished.connect(_storm_strike.bind(root, radius))
	var rng := RandomNumberGenerator.new()
	var count := 5
	for i in count:
		var at := center
		if i > 0:
			var a := TAU * (i + rng.randf_range(-0.25, 0.25)) / (count - 1)
			at = center + Vector3(cos(a), 0, sin(a)) * radius * rng.randf_range(0.35, 0.8)
		root.create_tween().tween_interval(delay + i * 0.06).finished.connect(_bolt.bind(at, parent))
	root.create_tween().tween_interval(delay + 3.0).finished.connect(root.queue_free)


## 닿는 순간: 빛기둥 세 겹 + 충격파 고리 + 불꽃 + 그을음 + 빛.
static func _storm_strike(root: Node3D, radius: float) -> void:
	if not is_instance_valid(root):
		return
	var rng := RandomNumberGenerator.new()
	# 그을음 자국(일반 블렌드 어두운 원판)
	var scorch_mats: Array = []
	var scorch := _storm_ring(0.01, radius * 0.92, 0.09, Color(0.05, 0.03, 0.08), 0.32, scorch_mats, 1.0)
	(scorch.material_override as StandardMaterial3D).blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	root.add_child(scorch)
	var scorch_tw := root.create_tween()
	scorch_tw.tween_interval(0.4)
	scorch_tw.tween_method(_storm_set_alpha.bind(scorch_mats), 1.0, 0.0, 2.2)
	# 빛기둥
	for spec in [[0.58, 2.9, _STORM_VIOLET, 0.5], [0.33, 2.6, _STORM_LAV, 0.7], [0.16, 2.3, _STORM_WHITE, 1.0]]:
		var pillar := _storm_pillar(radius * spec[0], radius * spec[1], spec[2])
		pillar.scale = Vector3(0.75, 1.0, 0.75)
		root.add_child(pillar)
		var ptw := root.create_tween()
		ptw.set_parallel(true)
		ptw.tween_property(pillar, "scale", Vector3(1.05, 1.0, 1.05), 0.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		ptw.tween_method(_storm_set_shader_alpha.bind(pillar), spec[3], 0.0, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	# 충격파 고리
	var wave_mats: Array = []
	var wave := _storm_ring(radius * 0.86, radius * 0.98, 0.16, _STORM_LAV, 0.85, wave_mats, 1.0)
	root.add_child(wave)
	var wtw := root.create_tween()
	wtw.set_parallel(true)
	wtw.tween_property(wave, "scale", Vector3(1.75, 1.0, 1.75), 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	wtw.tween_method(_storm_set_alpha.bind(wave_mats), 1.0, 0.0, 0.5)
	# 불꽃
	for spec in [[48, 0.8, 1.2, _STORM_LAV, 0.9], [24, 0.45, 1.55, _STORM_WHITE, 0.95]]:
		var spark_mats: Array = []
		var sparks := _storm_sparks(int(spec[0]), radius * spec[1], radius * spec[2], spec[3], spec[4], spark_mats, rng)
		root.add_child(sparks)
		var stw := root.create_tween()
		stw.set_parallel(true)
		stw.tween_property(sparks, "scale", Vector3(1.35, 0.7, 1.35), 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		stw.tween_method(_storm_set_alpha.bind(spark_mats), 1.0, 0.0, 0.5)
	var light := OmniLight3D.new()
	light.light_color = _STORM_VIOLET
	light.light_energy = 2.6
	light.omni_range = radius * 3.6
	light.position = Vector3(0, 3.5, 0)
	root.add_child(light)
	root.create_tween().tween_property(light, "light_energy", 0.0, 0.4)


static func _storm_set_alpha(mult: float, mats: Array) -> void:
	for entry in mats:
		var m: StandardMaterial3D = entry[0]
		if is_instance_valid(m):
			m.albedo_color.a = float(entry[1]) * mult


static func _storm_set_shader_alpha(value: float, mi: MeshInstance3D) -> void:
	if is_instance_valid(mi):
		(mi.material_override as ShaderMaterial).set_shader_parameter("alpha", value)
		# 2026-12-23 다 사라진 빛기둥이 남아 있으면 빛 번짐(glow)에 흰 공으로 번졌다. 0이면 그리지 않는다.
		mi.visible = value > 0.001


## 마법진 계열 재질. render_priority 10 필수: PixelView3D 외곽선 패스(화면 텍스처를
## 다시 그리는 전면 쿼드, 우선순위 0)보다 먼저 그리면 통째로 덮여 안 보인다.
## 기존 이펙트 그림(_fx)도 같은 이유로 10을 쓴다. (2026-12-15 실게임 검수에서 발견)
static func _storm_mat(color: Color, base_alpha: float, mats: Array, start_mult: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = Color(color.r, color.g, color.b, base_alpha * start_mult)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.render_priority = 10
	mats.append([m, base_alpha])
	return m


static func _storm_mesh(verts: PackedVector3Array, mat: Material) -> MeshInstance3D:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## 정점색을 쓰는 합본 메시(마법진처럼 조각이 많은 것을 노드 하나로).
## 조각별 투명도는 색에 미리 곱해 넣고, 전체 페이드는 재질 알파로 조절한다.
static func _storm_vcolor_mesh(verts: PackedVector3Array, colors: PackedColorArray, mats: Array) -> MeshInstance3D:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := _storm_mat(Color.WHITE, 1.0, mats)
	mat.vertex_color_use_as_albedo = true
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


static func _storm_quad_geo(verts: PackedVector3Array, colors: PackedColorArray, p: Array, color: Color) -> void:
	for idx in [0, 1, 2, 0, 2, 3]:
		verts.append(p[idx])
		colors.append(color)


## 납작한 고리(annulus) 지오메트리를 배열에 덧붙인다.
static func _storm_ring_geo(verts: PackedVector3Array, colors: PackedColorArray, r_in: float, r_out: float, y: float, color: Color, seg: int = 96) -> void:
	for i in seg:
		var a0 := TAU * float(i) / seg
		var a1 := TAU * float(i + 1) / seg
		_storm_quad_geo(verts, colors, [
			Vector3(cos(a0) * r_in, y, sin(a0) * r_in),
			Vector3(cos(a0) * r_out, y, sin(a0) * r_out),
			Vector3(cos(a1) * r_out, y, sin(a1) * r_out),
			Vector3(cos(a1) * r_in, y, sin(a1) * r_in),
		], color)


## 두 점 사이 납작한 띠(마법진 다각형 변, 룬 틱) 지오메트리를 배열에 덧붙인다.
static func _storm_strip_geo(verts: PackedVector3Array, colors: PackedColorArray, a: Vector3, b: Vector3, width: float, color: Color) -> void:
	var dir := (b - a).normalized()
	var side := Vector3(-dir.z, 0, dir.x) * width * 0.5
	_storm_quad_geo(verts, colors, [a - side, a + side, b + side, b - side], color)


## 납작한 고리 하나(충격파·그을음용 단독 노드).
static func _storm_ring(r_in: float, r_out: float, y: float, color: Color, alpha: float, mats: Array, start_mult: float = 0.0, seg: int = 96) -> MeshInstance3D:
	var verts := PackedVector3Array()
	for i in seg:
		var a0 := TAU * float(i) / seg
		var a1 := TAU * float(i + 1) / seg
		var p := [
			Vector3(cos(a0) * r_in, y, sin(a0) * r_in),
			Vector3(cos(a0) * r_out, y, sin(a0) * r_out),
			Vector3(cos(a1) * r_out, y, sin(a1) * r_out),
			Vector3(cos(a1) * r_in, y, sin(a1) * r_in),
		]
		for idx in [0, 1, 2, 0, 2, 3]:
			verts.append(p[idx])
	return _storm_mesh(verts, _storm_mat(color, alpha, mats, start_mult))


## 마법진: 바깥 고리+룬 틱(Outer, 천천히 역회전)과 안쪽 문양(Inner, 회전).
## 바깥 고리 바깥쪽 끝이 스킬 반경과 정확히 맞는다.
## 조각마다 노드를 만들면 발동 때 끊겨서(2026-12-15 검수) Outer/Inner 각 메시 하나로 합친다.
static func _storm_circle(radius: float, mats: Array, col_main: Color = _STORM_VIOLET, col_sub: Color = _STORM_LAV) -> Node3D:
	var s := radius / 7.05
	var g := Node3D.new()
	var outer_verts := PackedVector3Array()
	var outer_colors := PackedColorArray()
	_storm_ring_geo(outer_verts, outer_colors, 6.6 * s, 7.05 * s, 0.12, col_main)
	_storm_ring_geo(outer_verts, outer_colors, 6.15 * s, 6.35 * s, 0.12, Color(col_sub.r * 0.9, col_sub.g * 0.9, col_sub.b * 0.9))
	for i in 36:
		var a := TAU * float(i) / 36.0
		var d := Vector3(cos(a), 0, sin(a))
		var len := (0.55 if i % 3 == 0 else 0.3) * s
		_storm_strip_geo(outer_verts, outer_colors, d * (6.3 * s - len) + Vector3(0, 0.12, 0), d * 6.3 * s + Vector3(0, 0.12, 0), 0.17 * s, col_sub)
	var outer := _storm_vcolor_mesh(outer_verts, outer_colors, mats)
	outer.name = "Outer"
	g.add_child(outer)
	var inner_verts := PackedVector3Array()
	var inner_colors := PackedColorArray()
	_storm_ring_geo(inner_verts, inner_colors, 4.95 * s, 5.25 * s, 0.12, col_main)
	_storm_ring_geo(inner_verts, inner_colors, 1.6 * s, 1.85 * s, 0.12, col_sub)
	for flip in [0.0, PI / 6.0]:
		for i in 6:
			var a0: float = flip + TAU * float(i) / 6.0
			var a1: float = flip + TAU * float(i + 1) / 6.0
			var p0 := Vector3(cos(a0) * 5.05 * s, 0.12, sin(a0) * 5.05 * s)
			var p1 := Vector3(cos(a1) * 5.05 * s, 0.12, sin(a1) * 5.05 * s)
			_storm_strip_geo(inner_verts, inner_colors, p0, p1, 0.19 * s, Color(col_main.r * 0.9, col_main.g * 0.9, col_main.b * 0.9))
	var inner := _storm_vcolor_mesh(inner_verts, inner_colors, mats)
	inner.name = "Inner"
	g.add_child(inner)
	return g


## 빛기둥·바닥빛 셰이더는 한 번만 만들어 재사용한다(발동마다 새로 만들면 컴파일 끊김).
static var _glow_shader: Shader
static var _pillar_shader: Shader


static func _storm_ground_glow(radius: float, color: Color) -> MeshInstance3D:
	var plane := PlaneMesh.new()
	plane.size = Vector2(radius * 2.0, radius * 2.0)
	if _glow_shader == null:
		_glow_shader = Shader.new()
		_glow_shader.code = """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform vec4 col : source_color;
uniform float alpha;
void fragment() {
	float d = distance(UV, vec2(0.5)) * 2.0;
	float a = pow(clamp(1.0 - d, 0.0, 1.0), 1.8) * alpha;
	ALBEDO = col.rgb;
	ALPHA = a;
}
"""
	var sm := ShaderMaterial.new()
	sm.shader = _glow_shader
	sm.render_priority = 10
	sm.set_shader_parameter("col", color)
	sm.set_shader_parameter("alpha", 0.0)
	var mi := MeshInstance3D.new()
	mi.mesh = plane
	mi.material_override = sm
	mi.position = Vector3(0, 0.1, 0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


static func _storm_pillar(radius: float, height: float, color: Color) -> MeshInstance3D:
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius * 0.82
	cyl.bottom_radius = radius
	cyl.height = height
	cyl.radial_segments = 48
	cyl.cap_top = false
	cyl.cap_bottom = false
	if _pillar_shader == null:
		_pillar_shader = Shader.new()
		_pillar_shader.code = """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform vec4 col : source_color;
uniform float alpha;
uniform float height;
varying float h;
varying float u;
void vertex() {
	h = clamp((VERTEX.y + height * 0.5) / height, 0.0, 1.0);
	u = UV.x;
}
void fragment() {
	float vertical = smoothstep(0.0, 0.12, h) * pow(max(1.0 - h, 1e-4), 1.35);
	float streak = 0.75 + 0.25 * sin(u * 113.0);
	ALBEDO = col.rgb;
	ALPHA = alpha * vertical * streak;
}
"""
	var sm := ShaderMaterial.new()
	sm.shader = _pillar_shader
	sm.render_priority = 11  # 이펙트 그림(10) 위에 더한다(_impact_glow와 같은 층)
	sm.set_shader_parameter("col", color)
	sm.set_shader_parameter("alpha", 0.0)
	sm.set_shader_parameter("height", height)
	var mi := MeshInstance3D.new()
	mi.mesh = cyl
	mi.material_override = sm
	mi.position = Vector3(0, height * 0.5, 0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## 불꽃 조각들을 메시 하나로 합친다(조각마다 노드+메시를 만들면 발동 때 끊긴다).
static func _storm_sparks(count: int, spread: float, up: float, color: Color, alpha: float, mats: Array, rng: RandomNumberGenerator) -> MeshInstance3D:
	var corners := [
		Vector3(-1, -1, -1), Vector3(1, -1, -1), Vector3(1, 1, -1), Vector3(-1, 1, -1),
		Vector3(-1, -1, 1), Vector3(1, -1, 1), Vector3(1, 1, 1), Vector3(-1, 1, 1),
	]
	var faces := [0, 1, 2, 0, 2, 3, 5, 4, 7, 5, 7, 6, 4, 0, 3, 4, 3, 7,
		1, 5, 6, 1, 6, 2, 3, 2, 6, 3, 6, 7, 4, 5, 1, 4, 1, 0]
	var verts := PackedVector3Array()
	for i in count:
		var a := rng.randf() * TAU
		var r := rng.randf_range(0.4, spread)
		var half := Vector3(0.065, rng.randf_range(0.5, 1.3), 0.065)
		var basis := Basis.from_euler(Vector3(sin(a) * rng.randf_range(0.25, 0.8), 0, -cos(a) * rng.randf_range(0.25, 0.8)))
		var center := Vector3(cos(a) * r, rng.randf_range(0.4, up), sin(a) * r)
		for idx in faces:
			verts.append(center + basis * (corners[idx] * half))
	return _storm_mesh(verts, _storm_mat(color, alpha, mats, 1.0))


## 떠오르는 먼지 알갱이들을 메시 하나로 합친다.
static var _mote_base_verts: PackedVector3Array
static var _mote_base_index: PackedInt32Array


static func _storm_motes(radius: float, mats: Array, color: Color = _STORM_LAV) -> MeshInstance3D:
	if _mote_base_verts.is_empty():
		var sphere := SphereMesh.new()
		sphere.radius = 1.0
		sphere.height = 2.0
		sphere.radial_segments = 10
		sphere.rings = 6
		var arrays := sphere.get_mesh_arrays()
		_mote_base_verts = arrays[Mesh.ARRAY_VERTEX]
		_mote_base_index = arrays[Mesh.ARRAY_INDEX]
	var rng := RandomNumberGenerator.new()
	var verts := PackedVector3Array()
	for i in 30:
		var rad := rng.randf_range(0.13, 0.28)
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf()) * radius * 0.88
		var center := Vector3(cos(a) * r, rng.randf_range(0.3, radius * 0.65), sin(a) * r)
		if _mote_base_index.is_empty():
			for v in _mote_base_verts:
				verts.append(center + v * rad)
		else:
			for idx in _mote_base_index:
				verts.append(center + _mote_base_verts[idx] * rad)
	return _storm_mesh(verts, _storm_mat(color, 0.95, mats, 1.0))


## 2026-12-16 나머지 속성 스킬에도 마법진 언어 확장(사용자 요청 "모든 스킬들").
## 상급 4종(보라 낙뢰·메테오·서리 감옥·어스퀘이크)은 전용 연출 유지, 나머지는
## 등급에 맞춰 강도를 낮춘 공용 마법진/부채꼴/직선 패턴을 쓴다. 기본 스킬은
## 자주 나가므로 빛기둥 없이 고리+충격파+불꽃까지만.
static func _circle_palette(element: String) -> Array:
	match element:
		"fire":
			return [_METEOR_MAIN, _METEOR_SUB, _METEOR_WHITE]
		"ice":
			return [_PRISON_MAIN, _PRISON_SUB, _PRISON_WHITE]
		"earth":
			return [_QUAKE_MAIN, _QUAKE_SUB, _QUAKE_WHITE]
		"water":
			return [Color(0.08, 0.42, 1.0), Color(0.38, 0.82, 1.0), Color(0.9, 0.98, 1.0)]
		"wind":
			return [Color(0.12, 0.88, 0.58), Color(0.55, 1.0, 0.82), Color(0.92, 1.0, 0.96)]
		_:
			return [_STORM_VIOLET, _STORM_LAV, _STORM_WHITE]


## 공용 마법진: form초 동안 실제 반경만큼 그려지며 돌고, 닿는 순간 충격파와
## 불꽃이 터진다(pillar면 빛기둥 추가). 피해 타이밍은 건드리지 않는다.
static func _circle_fx(center: Vector3, radius: float, form: float, element: String, parent: Node, pillar: bool, motes: bool) -> void:
	if not is_instance_valid(parent):
		return
	var pal := _circle_palette(element)
	var root := Node3D.new()
	parent.add_child(root)
	root.global_transform = Transform3D(Basis.IDENTITY, center)
	var mats: Array = []
	var circle := _storm_circle(radius, mats, pal[0], pal[1])
	root.add_child(circle)
	var glow := _storm_ground_glow(radius * 1.18, pal[0])
	root.add_child(glow)
	var mote_mats: Array = []
	var mote_node: MeshInstance3D = null
	if motes:
		mote_node = _storm_motes(radius, mote_mats, pal[1])
		root.add_child(mote_node)
	form = maxf(form, 0.12)
	circle.scale = Vector3(0.55, 1.0, 0.55)
	var tw := root.create_tween()
	tw.set_parallel(true)
	tw.tween_property(circle, "scale", Vector3.ONE, form).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_method(_storm_set_alpha.bind(mats), 0.0, 1.0, minf(form, 0.2))
	tw.tween_method(_storm_set_shader_alpha.bind(glow), 0.0, 0.45, form)
	tw.tween_property(circle.get_node("Inner"), "rotation:y", 1.3, form + 1.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(circle.get_node("Outer"), "rotation:y", -0.5, form + 1.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if mote_node != null:
		tw.tween_property(mote_node, "position:y", 1.6, form + 1.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	var fade := root.create_tween()
	fade.tween_interval(form + 0.35)
	fade.tween_method(_storm_set_alpha.bind(mats), 1.0, 0.3, 0.45)
	fade.tween_method(_storm_set_alpha.bind(mats), 0.3, 0.0, 0.8)
	var glow_fade := root.create_tween()
	glow_fade.tween_interval(form)
	glow_fade.tween_method(_storm_set_shader_alpha.bind(glow), 0.45, 0.8, 0.08)
	glow_fade.tween_method(_storm_set_shader_alpha.bind(glow), 0.8, 0.0, 0.9)
	if mote_node != null:
		var mote_fade := root.create_tween()
		mote_fade.tween_interval(form + 0.4)
		mote_fade.tween_method(_storm_set_alpha.bind(mote_mats), 1.0, 0.0, 0.8)
	root.create_tween().tween_interval(form).finished.connect(_circle_burst.bind(root, radius, pal, pillar))
	root.create_tween().tween_interval(form + 2.4).finished.connect(root.queue_free)


static func _circle_burst(root: Node3D, radius: float, pal: Array, pillar: bool) -> void:
	if not is_instance_valid(root):
		return
	var rng := RandomNumberGenerator.new()
	if pillar:
		for spec in [[0.55, 1.7, pal[0], 0.5], [0.3, 1.4, pal[2], 0.65]]:
			var p := _storm_pillar(radius * spec[0], radius * spec[1], spec[2])
			p.scale = Vector3(0.75, 1.0, 0.75)
			root.add_child(p)
			var ptw := root.create_tween()
			ptw.set_parallel(true)
			ptw.tween_property(p, "scale", Vector3(1.05, 1.0, 1.05), 0.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			ptw.tween_method(_storm_set_shader_alpha.bind(p), spec[3], 0.0, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	var wave_mats: Array = []
	var wave := _storm_ring(radius * 0.86, radius * 0.98, 0.16, pal[1], 0.85, wave_mats, 1.0)
	root.add_child(wave)
	var wtw := root.create_tween()
	wtw.set_parallel(true)
	wtw.tween_property(wave, "scale", Vector3(1.6, 1.0, 1.6), 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	wtw.tween_method(_storm_set_alpha.bind(wave_mats), 1.0, 0.0, 0.5)
	var spark_mats: Array = []
	var sparks := _storm_sparks(clampi(int(radius * 9.0), 14, 52), radius * 0.85, radius * 0.35 + 0.6, pal[1], 0.9, spark_mats, rng)
	root.add_child(sparks)
	var stw := root.create_tween()
	stw.set_parallel(true)
	stw.tween_property(sparks, "scale", Vector3(1.35, 0.7, 1.35), 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	stw.tween_method(_storm_set_alpha.bind(spark_mats), 1.0, 0.0, 0.5)


static func _bolt(at: Vector3, parent: Node) -> void:
	if not is_instance_valid(parent):
		return
	var variant := absi(hash(at)) % 7
	var offset := FX.Geo.view(parent).x * (variant - 3.0) * 0.65
	FX.Lightning.arc(parent, at + Vector3.UP * 16.0 + offset, at + Vector3.UP * 0.2, variant, 0.0, 1.24)
	_impact_glow(at, Color(0.75, 0.5, 1.0), 10.0, 7.0, 0.0, 0.3, parent)
	_ground_patch(at, 1.8, parent, _patch_tex(), Color(1.0, 0.92, 1.0), 1.0, 0.04, 0.06, 0.18)  # 닿는 순간 섬광
	_ground_patch(at, 1.3, parent, _patch_tex(), Color(0.16, 0.08, 0.22), 0.75, 0.08, 1.2, 0.8)  # 그을음


## 서리 분출은 기존 4면 결정이 바깥으로 솟는 순서를 유지하고, 각 면의 높이와 각도에 따라 서리와 반사를 칠한다.
static func _frost_crystals(center: Vector3, radius: float, parent: Node) -> void:
	var rng := RandomNumberGenerator.new()
	var rings := [[0.8, 4], [1.9, 7], [3.0, 10], [radius * 0.88, 13]]
	for ring in rings:
		var r: float = ring[0]
		var n: int = ring[1]
		for i in n:
			var a := TAU * (i + rng.randf_range(-0.3, 0.3)) / n
			var d := r + rng.randf_range(-0.25, 0.25)
			var out := Vector3(cos(a), 0, sin(a))
			# 바깥으로 15~35도 눕히고, 바깥 결정일수록 낮게. 안쪽부터 바깥으로 번지며 솟는다.
			var basis := Basis(out.cross(Vector3.UP).normalized(), -deg_to_rad(rng.randf_range(15, 35))) * Basis(Vector3.UP, rng.randf() * TAU)
			var h := lerpf(3.0, 1.3, d / radius) * rng.randf_range(0.75, 1.2)
			_crystal(parent, center + out * d, basis, rng.randf_range(0.8, 1.3), h, d / radius * 0.22, 0.75 - d / radius * 0.22)


## 각진 결정 하나를 pos에 세워 rise초 뒤 솟게 하고 hold초 머문 뒤 땅으로 꺼뜨린다. kind: ice(얼음) · rock(갈색 바위) · stone(대지 돌 가시) · boulder(대지 돌덩이).
static func _crystal(parent: Node, pos: Vector3, basis: Basis, w: float, h: float, rise: float, hold: float, kind := "ice") -> MeshInstance3D:
	_ensure_crystal()
	var c := MeshInstance3D.new()
	c.mesh = _rock_mesh if kind in ["rock", "boulder"] else _crystal_mesh
	c.material_override = {"rock": _rock_mat, "stone": _stone_mat, "boulder": _stone_mat}.get(kind, _crystal_mat)
	c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(c)
	c.global_position = pos
	c.global_basis = basis
	c.scale = Vector3(w * 0.3, 0.01, w * 0.3)
	var tw := c.create_tween()
	tw.tween_interval(rise)
	tw.tween_property(c, "scale", Vector3(w, h, w), 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(maxf(hold, 0.0))
	tw.tween_property(c, "scale", Vector3(w * 0.6, 0.01, w * 0.6), 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(c.queue_free)
	return c


## 결정과 바위 메시 및 재질. 면마다 평평한 법선이라 면 단위로 색이 끊긴다.
static var _rock_mesh: ArrayMesh
static var _rock_mat: ShaderMaterial
static var _stone_mat: ShaderMaterial


static func _ensure_crystal() -> void:
	if _crystal_mesh != null:
		return
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.0
	cyl.bottom_radius = 0.55
	cyl.height = 1.0
	cyl.radial_segments = 6
	cyl.rings = 1
	_crystal_mesh = _flat_mesh(cyl, Vector3(0, 0.5, 0))  # 밑면이 기준점(땅에서 솟게)
	var ball := SphereMesh.new()
	ball.radius = 0.5
	ball.height = 0.8
	ball.radial_segments = 6
	ball.rings = 3
	_rock_mesh = _flat_mesh(ball, Vector3(0, 0.3, 0))
	var outline := ShaderMaterial.new()
	outline.shader = preload("res://shaders/frost_crystal_outline.gdshader")
	outline.set_shader_parameter("width", 0.045)
	_crystal_mat = ShaderMaterial.new()
	_crystal_mat.shader = preload("res://shaders/skill_facets.gdshader")
	_crystal_mat.next_pass = outline
	var rock_line := ShaderMaterial.new()
	rock_line.shader = outline.shader
	rock_line.set_shader_parameter("color", Color(0.14, 0.09, 0.06))
	rock_line.set_shader_parameter("width", 0.06)
	_rock_mat = ShaderMaterial.new()
	_rock_mat.shader = _crystal_mat.shader
	_rock_mat.set_shader_parameter("frost", 0.0)
	_rock_mat.set_shader_parameter("dark", Color(0.27, 0.19, 0.13))
	_rock_mat.set_shader_parameter("mid", Color(0.45, 0.35, 0.26))
	_rock_mat.set_shader_parameter("light", Color(0.62, 0.53, 0.42))
	_rock_mat.set_shader_parameter("tip", Color(0.62, 0.53, 0.42))
	_rock_mat.next_pass = rock_line
	# 2026-12-09 사용자 "대지가 다른 게임 같다": 대지 돌(가시·돌덩이)은 채석장·유적과 같은 석재 팔레트(877666·655953·ad9780),
	# 테두리는 마을 그림의 가장 어두운 흙색. 메테오 바위(_rock_mat)는 그대로.
	var stone_line := ShaderMaterial.new()
	stone_line.shader = outline.shader
	stone_line.set_shader_parameter("color", Color("2e271e"))
	stone_line.set_shader_parameter("width", 0.05)
	_stone_mat = ShaderMaterial.new()
	_stone_mat.shader = _crystal_mat.shader
	_stone_mat.set_shader_parameter("frost", 0.0)
	_stone_mat.set_shader_parameter("dark", Color("4a3f36"))
	_stone_mat.set_shader_parameter("mid", Color("655953"))
	_stone_mat.set_shader_parameter("light", Color("877666"))
	_stone_mat.set_shader_parameter("tip", Color("ad9780"))
	_stone_mat.next_pass = stone_line


static func _flat_mesh(src: PrimitiveMesh, offset: Vector3) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.append_from(src, 0, Transform3D(Basis(), offset))
	st.deindex()
	var arr := st.commit_to_arrays()
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var nrm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	for t in range(0, v.size(), 3):
		var fn := (v[t + 2] - v[t]).cross(v[t + 1] - v[t]).normalized()
		if fn.dot(nrm[t] + nrm[t + 1] + nrm[t + 2]) < 0.0:
			fn = -fn  # 감는 방향과 상관없이 원래(부드러운) 법선 쪽으로
		nrm[t] = fn
		nrm[t + 1] = fn
		nrm[t + 2] = fn
	arr[Mesh.ARRAY_NORMAL] = nrm
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return mesh


## 2026-12-07 얼음 송곳 3D: 떨어지는 동안(delay) 범위에 옅은 서리가 깔리고, 하늘에서 거꾸로 선 고드름이 범위 곳곳에
## 내리꽂힌다. 꽂힌 자리마다 결정 세 개가 솟고 서리가 남는다.
static func _ice_spikes(center: Vector3, radius: float, delay: float, parent: Node) -> void:
	_ensure_crystal()
	_ground_patch(center, radius, parent, _patch_tex(), Color(0.8, 0.92, 1.0), 0.45, maxf(delay, 0.1), 1.0, 0.8)
	var rng := RandomNumberGenerator.new()
	var count := 9
	for i in count:
		var spot := center
		if i > 0:
			var a := TAU * (i + rng.randf_range(-0.3, 0.3)) / (count - 1)
			spot = center + Vector3(cos(a), 0, sin(a)) * radius * rng.randf_range(0.35, 0.85)
		var h := rng.randf_range(2.2, 3.0)
		var lag := rng.randf_range(0.0, 0.12)
		var ice := _crystal(parent, spot + Vector3.UP * 10.0, Basis(Vector3.RIGHT, PI), 1.1 if PRO.legacy else 0.3, h if PRO.legacy else h * 2.0, 0.0, delay + lag + 0.45)   # 새것(검토 2차): 마름모 보석 → 길고 뾰족한 고드름
		var tw := ice.create_tween()  # 거꾸로 선 고드름이 떨어져 끝이 땅에 박힌다
		var wait := lag
		var fall := maxf(delay, 0.1)
		if not PRO.legacy:  # 2026-12-24: 위에서 보면 공중에 뜬 오각형 아이콘 → 마지막 0.18초에 빛 꼬리를 끌며 내리꽂힌다(박히는 시점 그대로)
			wait = lag + maxf(fall - 0.18, 0.0)
			fall = minf(fall, 0.18)
			ice.visible = false
			# 검토 2차: 빛 꼬리가 막대처럼 보였다 → 꼬리 없음
		tw.tween_interval(wait)
		tw.tween_callback(ice.show)
		tw.tween_property(ice, "global_position", spot + Vector3.UP * h * 0.75, fall).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		for k in 3:
			var out := Vector3(cos(k * TAU / 3.0 + i), 0, sin(k * TAU / 3.0 + i))
			if PRO.legacy:
				_crystal(parent, spot + out * 0.45, Basis(out.cross(Vector3.UP).normalized(), -0.5) , 0.7, rng.randf_range(0.8, 1.3), delay + lag, 0.6)
			else:  # 새것: 둥근 컵 무더기로 보였다 → 가늘고 길게 바깥으로 누운 깨진 조각
				_crystal(parent, spot + out * 0.5, Basis(out.cross(Vector3.UP).normalized(), -0.95), 0.42, rng.randf_range(1.3, 1.9), delay + lag, 0.6)


## 2026-12-15 서리 감옥 애니풍 마법진(보라 낙뢰·메테오와 같은 기법, 얼음 팔레트):
## 딜레이가 없는 스킬이라 피해 타이밍은 그대로 두고, 결정 벽이 솟는 순간 실제 반경만큼
## 마법진이 그려져 경직(hold) 동안 천천히 돌며 유지되다 벽이 꺼질 때 함께 옅어진다.
const _PRISON_MAIN := Color(0.05, 0.35, 1.0)
const _PRISON_SUB := Color(0.35, 0.8, 1.0)
const _PRISON_WHITE := Color(0.93, 0.99, 1.0)


static func _frost_prison_circle(center: Vector3, radius: float, hold: float, parent: Node) -> void:
	var root := Node3D.new()
	parent.add_child(root)
	root.global_transform = Transform3D(Basis.IDENTITY, center)
	var mats: Array = []
	var circle := _storm_circle(radius, mats, _PRISON_MAIN, _PRISON_SUB)
	for entry in mats:  # 결정 벽에 가려지지 않고, 흰 서리 바닥 위에서도 읽히게 일반 혼합으로 위에 그린다
		var m := entry[0] as StandardMaterial3D
		m.no_depth_test = true
		m.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
		entry[1] = float(entry[1]) * 0.85
	root.add_child(circle)
	var glow := _storm_ground_glow(radius * 1.18, _PRISON_MAIN)
	root.add_child(glow)
	var mote_mats: Array = []
	var motes := _storm_motes(radius, mote_mats, _PRISON_SUB)
	root.add_child(motes)
	circle.scale = Vector3(0.55, 1.0, 0.55)
	var tw := root.create_tween()
	tw.set_parallel(true)
	tw.tween_property(circle, "scale", Vector3.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_method(_storm_set_alpha.bind(mats), 0.0, 1.0, 0.22)
	tw.tween_method(_storm_set_shader_alpha.bind(glow), 0.0, 0.45, 0.35)
	tw.tween_property(circle.get_node("Inner"), "rotation:y", 1.2, hold + 1.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(circle.get_node("Outer"), "rotation:y", -0.5, hold + 1.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(motes, "position:y", 1.6, hold + 1.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	# 잔향: 경직이 풀리고 결정 벽이 꺼질 때 마법진도 함께 옅어진다
	var fade := root.create_tween()
	fade.tween_interval(hold + 0.25)
	fade.tween_method(_storm_set_alpha.bind(mats), 1.0, 0.35, 0.4)
	fade.tween_method(_storm_set_alpha.bind(mats), 0.35, 0.0, 0.8)
	var glow_fade := root.create_tween()
	glow_fade.tween_interval(hold + 0.1)
	glow_fade.tween_method(_storm_set_shader_alpha.bind(glow), 0.45, 0.1, 0.55)
	glow_fade.tween_method(_storm_set_shader_alpha.bind(glow), 0.1, 0.0, 0.9)
	var mote_fade := root.create_tween()
	mote_fade.tween_interval(hold + 0.3)
	mote_fade.tween_method(_storm_set_alpha.bind(mote_mats), 1.0, 0.0, 0.8)
	# 솟는 순간: 옅은 얼음 빛기둥 + 충격파 고리 + 얼음 파편(결정 벽을 가리지 않게 낮고 옅게)
	var rng := RandomNumberGenerator.new()
	for spec in [[0.55, 1.5, _PRISON_MAIN, 0.35], [0.32, 1.25, _PRISON_SUB, 0.4], [0.15, 1.0, _PRISON_WHITE, 0.55]]:
		var pillar := _storm_pillar(radius * spec[0], radius * spec[1], spec[2])
		pillar.scale = Vector3(0.75, 1.0, 0.75)
		root.add_child(pillar)
		var ptw := root.create_tween()
		ptw.set_parallel(true)
		ptw.tween_property(pillar, "scale", Vector3(1.05, 1.0, 1.05), 0.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		ptw.tween_method(_storm_set_shader_alpha.bind(pillar), spec[3], 0.0, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	var wave_mats: Array = []
	var wave := _storm_ring(radius * 0.86, radius * 0.98, 0.16, _PRISON_SUB, 0.85, wave_mats, 1.0)
	root.add_child(wave)
	var wtw := root.create_tween()
	wtw.set_parallel(true)
	wtw.tween_property(wave, "scale", Vector3(1.6, 1.0, 1.6), 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	wtw.tween_method(_storm_set_alpha.bind(wave_mats), 1.0, 0.0, 0.5)
	for spec in [[40, 0.8, 0.9, _PRISON_SUB, 0.9], [20, 0.45, 1.2, _PRISON_WHITE, 0.95]]:
		var spark_mats: Array = []
		var sparks := _storm_sparks(int(spec[0]), radius * spec[1], radius * spec[2], spec[3], spec[4], spark_mats, rng)
		root.add_child(sparks)
		var stw := root.create_tween()
		stw.set_parallel(true)
		stw.tween_property(sparks, "scale", Vector3(1.3, 0.7, 1.3), 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		stw.tween_method(_storm_set_alpha.bind(spark_mats), 1.0, 0.0, 0.5)
	root.create_tween().tween_interval(hold + 2.2).finished.connect(root.queue_free)


## 2026-12-07 서리 감옥 3D: 범위 가장자리를 따라 높은 결정 벽이 안쪽으로 기울어 솟아 가두고(경직 동안), 깨지듯 꺼진다.
static func _frost_prison(center: Vector3, radius: float, hold: float, parent: Node, circle := true) -> void:
	_ensure_crystal()
	if circle:  # 2026-12-24 4묶음: 새 방식(PRO)은 마법진 대신 얼어붙는 바닥 금을 쓴다
		_frost_prison_circle(center, radius, hold, parent)
	var rng := RandomNumberGenerator.new()
	var n := 18
	for i in n:
		var a := TAU * (i + rng.randf_range(-0.2, 0.2)) / n
		var out := Vector3(cos(a), 0, sin(a))
		var basis := Basis(out.cross(Vector3.UP).normalized(), deg_to_rad(rng.randf_range(12, 25))) * Basis(Vector3.UP, rng.randf() * TAU)
		_crystal(parent, center + out * radius * rng.randf_range(0.82, 0.92), basis, rng.randf_range(1.1, 1.5), rng.randf_range(3.2, 4.2), i * 0.012, hold + 0.3)
	for i in 6:  # 안쪽 작은 결정
		var a := rng.randf() * TAU
		_crystal(parent, center + Vector3(cos(a), 0, sin(a)) * radius * rng.randf_range(0.2, 0.6), Basis(Vector3.UP, rng.randf() * TAU), 0.8, rng.randf_range(1.0, 1.6), 0.1, hold)
	_ground_patch(center, radius, parent, _patch_tex(), Color.WHITE, 0.85, 0.25, hold + 0.6, 1.2)
	_frost_dust(center, radius, parent)


## 2026-12-09 대지 가시(대지 중급) 3D: 흙 자국·균열 위로 뾰족한 돌 가시가 안쪽부터 솟았다 가라앉는다(단단한 모양 = 3D, 먼지 = 2D).
static func _earth_spikes(center: Vector3, radius: float, delay: float, parent: Node) -> void:
	_ensure_crystal()
	_ground_patch(center, radius, parent, _patch_tex(), Color("3a2c20"), 0.85, maxf(delay, 0.1), 1.2, 1.0)
	_ground_patch(center, radius * 0.9, parent, _crack_tex(), Color.WHITE, 1.0, maxf(delay, 0.1), 1.2, 1.0)
	var rng := RandomNumberGenerator.new()
	for i in 14:
		var d := radius * sqrt(rng.randf()) * 0.85
		var a := rng.randf() * TAU
		var out := Vector3(cos(a), 0, sin(a))
		var basis := Basis(out.cross(Vector3.UP).normalized(), -deg_to_rad(rng.randf_range(8, 35))) * Basis(Vector3.UP, rng.randf() * TAU)
		_crystal(parent, center + out * d, basis, rng.randf_range(0.5, 1.0), rng.randf_range(1.2, 2.4), delay + d / radius * 0.2, 0.8, "stone")
		if i % 3 == 0:  # 밑동에 깨진 돌 조각
			_crystal(parent, center + out * (d + 0.5), Basis(Vector3(rng.randf(), 1.0, rng.randf()).normalized(), rng.randf() * TAU), 0.45, 0.4, delay + d / radius * 0.2, 0.8, "boulder")
	for i in 2:
		var a := rng.randf() * TAU
		FX.Contact.burst(parent, center + Vector3(cos(a), 0.4, sin(a)) * radius * 0.45, "earth", 0.94, delay)


## 어스퀘이크는 지면의 균열·흙 자국과 튀어 오르는 돌조각을 남긴다.
## + 흙·바위 조각이 솟았다 가라앉음(3D 바위) + 화면 흔들림. 지형 자체는 길찾기 때문에 바꾸지 않는다.
## 2026-12-15 어스퀘이크 애니풍 마법진(보라 낙뢰·메테오·서리 감옥과 같은 기법):
## 흔들리기 전(delay) 실제 반경만큼 대지 마법진이 그려지며 돌고, 닿는 순간
## 먼지 충격파와 흙 파편이 터진다. 균열·바위·흔들림 등 기존 연출은 그대로.
const _QUAKE_MAIN := Color(0.95, 0.55, 0.12)
const _QUAKE_SUB := Color(1.0, 0.78, 0.38)
const _QUAKE_WHITE := Color(1.0, 0.95, 0.85)


static func _earthquake_circle(center: Vector3, radius: float, delay: float, parent: Node) -> void:
	var root := Node3D.new()
	parent.add_child(root)
	root.global_transform = Transform3D(Basis.IDENTITY, center)
	var mats: Array = []
	var circle := _storm_circle(radius, mats, _QUAKE_MAIN, _QUAKE_SUB)
	root.add_child(circle)
	var glow := _storm_ground_glow(radius * 1.18, _QUAKE_MAIN)
	root.add_child(glow)
	var mote_mats: Array = []
	var motes := _storm_motes(radius, mote_mats, _QUAKE_SUB)
	root.add_child(motes)
	var form := maxf(delay, 0.18)
	circle.scale = Vector3(0.55, 1.0, 0.55)
	var tw := root.create_tween()
	tw.set_parallel(true)
	tw.tween_property(circle, "scale", Vector3.ONE, form).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_method(_storm_set_alpha.bind(mats), 0.0, 1.0, minf(form, 0.22))
	tw.tween_method(_storm_set_shader_alpha.bind(glow), 0.0, 0.45, form)
	tw.tween_property(circle.get_node("Inner"), "rotation:y", 1.4, delay + 1.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(circle.get_node("Outer"), "rotation:y", -0.55, delay + 1.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(motes, "position:y", 1.8, delay + 1.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	var fade := root.create_tween()
	fade.tween_interval(delay + 0.4)
	fade.tween_method(_storm_set_alpha.bind(mats), 1.0, 0.35, 0.5)
	fade.tween_method(_storm_set_alpha.bind(mats), 0.35, 0.0, 0.9)
	var glow_fade := root.create_tween()
	glow_fade.tween_interval(delay + 0.05)
	glow_fade.tween_method(_storm_set_shader_alpha.bind(glow), 0.45, 0.85, 0.08)
	glow_fade.tween_method(_storm_set_shader_alpha.bind(glow), 0.85, 0.1, 0.6)
	glow_fade.tween_method(_storm_set_shader_alpha.bind(glow), 0.1, 0.0, 1.1)
	var mote_fade := root.create_tween()
	mote_fade.tween_interval(delay + 0.6)
	mote_fade.tween_method(_storm_set_alpha.bind(mote_mats), 1.0, 0.0, 0.9)
	root.create_tween().tween_interval(delay).finished.connect(_earthquake_burst.bind(root, radius))
	root.create_tween().tween_interval(delay + 3.0).finished.connect(root.queue_free)


## 닿는 순간: 먼지 충격파 고리 두 겹 + 흙 파편. 빛기둥 대신 낮고 넓게 터진다(대지 정체성).
static func _earthquake_burst(root: Node3D, radius: float) -> void:
	if not is_instance_valid(root):
		return
	var rng := RandomNumberGenerator.new()
	for spec in [[0.86, 0.98, _QUAKE_SUB, 0.85, 1.75, 0.55], [0.6, 0.68, _QUAKE_MAIN, 0.7, 2.1, 0.7]]:
		var wave_mats: Array = []
		var wave := _storm_ring(radius * spec[0], radius * spec[1], 0.16, spec[2], spec[3], wave_mats, 1.0)
		root.add_child(wave)
		var wtw := root.create_tween()
		wtw.set_parallel(true)
		wtw.tween_property(wave, "scale", Vector3(spec[4], 1.0, spec[4]), spec[5]).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		wtw.tween_method(_storm_set_alpha.bind(wave_mats), 1.0, 0.0, spec[5])
	for spec in [[52, 0.85, 0.85, _QUAKE_SUB, 0.9], [26, 0.5, 1.15, _QUAKE_WHITE, 0.9]]:
		var spark_mats: Array = []
		var sparks := _storm_sparks(int(spec[0]), radius * spec[1], radius * spec[2], spec[3], spec[4], spark_mats, rng)
		root.add_child(sparks)
		var stw := root.create_tween()
		stw.set_parallel(true)
		stw.tween_property(sparks, "scale", Vector3(1.4, 0.65, 1.4), 0.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		stw.tween_method(_storm_set_alpha.bind(spark_mats), 1.0, 0.0, 0.6)


static func _earthquake(center: Vector3, radius: float, delay: float, parent: Node) -> void:
	_ensure_crystal()
	_earthquake_circle(center, radius, delay, parent)
	_ground_patch(center, radius, parent, _patch_tex(), Color("3a2c20"), 0.55, maxf(delay, 0.1), 2.5, 1.5)
	_ground_patch(center, radius, parent, _crack_tex(), Color.WHITE, 1.0, maxf(delay, 0.1) + 0.15, 2.5, 1.5)
	var rng := RandomNumberGenerator.new()
	for i in 16:
		var d := radius * sqrt(rng.randf()) * 0.9
		var a := rng.randf() * TAU
		_crystal(parent, center + Vector3(cos(a), 0, sin(a)) * d, Basis(Vector3(rng.randf(), 1.0, rng.randf()).normalized(), rng.randf() * TAU),
			rng.randf_range(0.9, 1.6), rng.randf_range(0.9, 1.5), delay + rng.randf_range(0.0, 0.35), 0.9, "boulder")
	for i in 4:
		var a := rng.randf() * TAU
		var spot := center + Vector3(cos(a), 0.4, sin(a)) * radius * rng.randf_range(0.2, 0.7)
		FX.Contact.burst(parent, spot, "earth", 1.12, delay + i * 0.08)
	_shake(parent, 0.35, 0.9, delay)


## 지면 충격(대지 기본): 어스퀘이크를 작게 — 맞은 자리 바닥이 갈라지고 돌 조각이 튀었다 가라앉으며 먼지가 인다.
static func _earth_slam(at: Vector3, parent: Node) -> void:
	_ensure_crystal()
	_ground_patch(at, 2.0, parent, _crack_tex(), Color.WHITE, 1.0, 0.12, 1.0, 0.8)
	var rng := RandomNumberGenerator.new()
	for i in 5:
		var a := rng.randf() * TAU
		_crystal(parent, at + Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.3, 1.4), Basis(Vector3(rng.randf(), 1.0, rng.randf()).normalized(), rng.randf() * TAU),
			rng.randf_range(0.4, 0.7), rng.randf_range(0.35, 0.6), rng.randf_range(0.0, 0.1), 0.4, "boulder")
	FX.Contact.burst(parent, at + Vector3.UP * 0.4, "earth", 0.93)
	_shake(parent, 0.12, 0.3)


## 땅에 눕히는 도트 균열(가운데에서 갈래로 뻗는 금, 끝으로 갈수록 옅다). 색이 구워져 있어 tint는 흰색으로 쓴다.
static var _crack_img: ImageTexture


static func _crack_tex() -> ImageTexture:
	if _crack_img == null:
		var img := Image.create(96, 96, false, Image.FORMAT_RGBA8)
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		var stack: Array = []
		for i in 7:
			stack.append([Vector2(47.5, 47.5), TAU * (i + rng.randf_range(-0.3, 0.3)) / 7.0, 46.0])
		while not stack.is_empty():
			var b: Array = stack.pop_back()
			var p: Vector2 = b[0]
			var ang: float = b[1]
			var left: float = b[2]
			while left > 0.0:
				ang += rng.randf_range(-0.45, 0.45)
				p += Vector2(cos(ang), sin(ang))
				left -= 1.0
				var d := p.distance_to(Vector2(47.5, 47.5)) / 48.0
				if p.x < 0 or p.y < 0 or p.x >= 96 or p.y >= 96 or d > 0.98:
					break
				# 금은 2픽셀(어두운 틈 + 아래쪽 밝은 흙 턱): 1픽셀 어두운 선은 흙 자국 위에서 안 보였다.
				var fade := 1.0 - d * 0.5
				img.set_pixel(int(p.x), int(p.y), Color(0.13, 0.1, 0.07, fade))
				if int(p.y) + 1 < 96 and img.get_pixel(int(p.x), int(p.y) + 1).a < 0.5:
					img.set_pixel(int(p.x), int(p.y) + 1, Color(0.6, 0.49, 0.38, fade * 0.9))
				if left > 12.0 and rng.randf() < 0.035:
					stack.append([p, ang + rng.randf_range(0.5, 0.9) * (1.0 if rng.randf() < 0.5 else -1.0), left * 0.55])
		_crack_img = ImageTexture.create_from_image(img)
	return _crack_img


## 화면 흔들림: 지금 카메라의 h/v_offset만 잠깐 흔든다(카메라 위치·조작은 건드리지 않음).
static func _shake(parent: Node, strength: float, seconds: float, after: float = 0.0) -> void:
	var cam := parent.get_viewport().get_camera_3d() if is_instance_valid(parent) and parent.is_inside_tree() else null
	if cam == null:
		return
	var tw := cam.create_tween()
	# 카메라는 정지 중에도 도는 노드라, 흔들림만 정지를 따르게 한다(2026-12-23).
	tw.set_pause_mode(Tween.TWEEN_PAUSE_STOP)
	tw.tween_interval(after)
	var steps := int(seconds / 0.05)
	for i in steps:
		var k := strength * (1.0 - float(i) / steps)
		tw.tween_property(cam, "h_offset", randf_range(-k, k), 0.05)
		tw.parallel().tween_property(cam, "v_offset", randf_range(-k, k), 0.05)
	tw.tween_property(cam, "h_offset", 0.0, 0.05)
	tw.parallel().tween_property(cam, "v_offset", 0.0, 0.05)


## 2026-12-09 광풍(바람 상급 초안): 범위 둘레에 회오리 세 개가 차례로 서고 가운데에서 바람이 바깥으로 휘돈다. 바닥엔 옅은 흙먼지 자국.
static func _wind_gale(center: Vector3, radius: float, parent: Node) -> void:
	_ground_patch(center, radius * 0.8, parent, _patch_tex(), Color("896d57"), 0.35, 0.2, 0.8, 0.8)
	FX.Currents.spiral(parent, center, radius, "swirl")
	for i in 3:
		var a := TAU * i / 3.0 + 0.4
		var spot := center + Vector3(cos(a), 0, sin(a)) * radius * 0.5 + Vector3.UP * 0.05
		FX.Currents.spiral(parent, spot, radius * 0.44, "funnel", i * 0.1)


## 이펙트가 주변을 밝히는 빛: rise초 동안 peak까지 밝아졌다가 fall초에 걸쳐 꺼진다(그림자 없음, 땅·캐릭터를 물들인다).
static func _effect_light(pos: Vector3, color: Color, peak: float, light_range: float, rise: float, fall: float, parent: Node) -> void:
	var l := OmniLight3D.new()
	l.light_color = color
	l.omni_range = light_range
	l.omni_attenuation = 1.2
	l.light_energy = 0.0
	l.shadow_enabled = false
	parent.add_child(l)
	l.global_position = pos + Vector3.UP * 2.0
	var tw := l.create_tween()
	tw.tween_property(l, "light_energy", peak, maxf(rise, 0.01)).set_ease(Tween.EASE_IN)
	tw.tween_property(l, "light_energy", 0.0, fall).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_callback(l.queue_free)


## 맞는 순간 빛 한 벌: 땅을 물들이는 빛 + (센 스킬은) 번지는 광채 + (wash>0이면) 화면 물듦.
static func _impact_glow(at: Vector3, color: Color, peak: float, light_range: float, wash: float, fall: float, parent: Node) -> void:
	_effect_light(at, color, peak, light_range, 0.03, fall, parent)
	if peak >= 8.0:
		_glow_card(at + Vector3.UP * 1.0, color, light_range * 0.8, minf(fall, 0.6), parent)
	if wash > 0.0:
		_screen_wash(parent, color, wash, 0.4)


## 번지는 광채: 카메라를 보는 둥근 빛 판을 더하기 혼합으로 그려 밝은 가운데가 하얗게 날아가 보이게 한다.
static var _glow_tex: GradientTexture2D
static var _glow_quad: QuadMesh
static var _glow_mats: Dictionary = {}  # Color → StandardMaterial3D


static func _glow_card(pos: Vector3, color: Color, size: float, dur: float, parent: Node) -> void:
	if _glow_tex == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.35, Color(1, 1, 1, 0.45))
		_glow_tex = GradientTexture2D.new()
		_glow_tex.gradient = g
		_glow_tex.fill = GradientTexture2D.FILL_RADIAL
		_glow_tex.fill_from = Vector2(0.5, 0.5)
		_glow_tex.fill_to = Vector2(1.0, 0.5)
		_glow_tex.width = 64
		_glow_tex.height = 64
	# 2026-12-16 판마다 새 재질을 붙이면 붙일 때마다 ~11ms 멈췄다(낙뢰는 줄기마다). 색별 재질·판 하나를 같이 쓰고
	# 크기는 scale, 사라짐은 판의 transparency로 한다.
	if _glow_quad == null:
		_glow_quad = QuadMesh.new()
		_glow_quad.size = Vector2.ONE
	var m: StandardMaterial3D = _glow_mats.get(color)
	if m == null:
		m = StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		m.billboard_keep_scale = true
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.albedo_texture = _glow_tex
		m.albedo_color = color
		m.no_depth_test = true
		m.render_priority = 11  # 이펙트 그림(10) 위에 더한다
		_glow_mats[color] = m
	var card := MeshInstance3D.new()
	card.mesh = _glow_quad
	card.material_override = m
	card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(card)
	card.global_position = pos
	card.scale = Vector3.ONE * size * 0.5
	var tw := card.create_tween()
	tw.tween_property(card, "scale", Vector3.ONE * size, 0.12).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(card, "transparency", 1.0, dur).set_ease(Tween.EASE_IN)
	tw.tween_callback(card.queue_free)


static var _wash_mat: CanvasItemMaterial


## 재질을 쓸 때마다 만들면, 다 쓴 뒤 엔진이 셰이더까지 버려 다음번에 다시 준비한다 → 하나를 계속 쥐고 있는다.
static func _wash_rect(color: Color, alpha: float) -> ColorRect:
	if _wash_mat == null:
		_wash_mat = CanvasItemMaterial.new()
		_wash_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.color = Color(color, alpha)
	rect.material = _wash_mat
	return rect


## 화면 전체가 잠깐 그 색으로 물든다(더하기 혼합, HUD 아래 · 게임 화면 위).
static func _screen_wash(parent: Node, color: Color, alpha: float, dur: float) -> void:
	var layer := CanvasLayer.new()
	layer.layer = -9  # PixelView3D 화면(-10) 바로 위, HUD 아래
	var rect := _wash_rect(color, alpha)
	layer.add_child(rect)
	parent.get_tree().root.add_child(layer)
	var tw := rect.create_tween()
	tw.tween_property(rect, "color:a", 0.0, dur).set_ease(Tween.EASE_OUT)
	tw.tween_callback(layer.queue_free)


const _METEOR_MAIN := Color(1.0, 0.32, 0.06)
const _METEOR_SUB := Color(1.0, 0.62, 0.2)
const _METEOR_WHITE := Color(1.0, 0.92, 0.75)


static func _frost_ground(center: Vector3, radius: float, parent: Node) -> void:
	_ground_patch(center, radius, parent, _patch_tex(), Color.WHITE, 0.8, 0.3, 1.8, 1.2)
	_frost_dust(center, radius, parent)


## 가장자리가 노이즈로 번지는 둥근 얼룩(흰색, tint로 서리·그을음 색을 입힌다).
static func _patch_tex() -> ImageTexture:
	if _frost_tex == null:
		var noise := FastNoiseLite.new()
		noise.frequency = 0.09
		var img := Image.create(96, 96, false, Image.FORMAT_RGBA8)
		for y in 96:
			for x in 96:
				var d := Vector2(x - 47.5, y - 47.5).length() / 48.0
				var a := (1.0 - smoothstep(0.55, 1.0, d)) * clampf(0.55 + noise.get_noise_2d(x, y) * 0.9, 0.0, 1.0)
				img.set_pixel(x, y, Color(0.86, 0.95, 1.0, a))
		_frost_tex = ImageTexture.create_from_image(img)
	return _frost_tex


static func _frost_dust(center: Vector3, radius: float, parent: Node) -> void:
	var dust := GPUParticles3D.new()
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.6
	pm.direction = Vector3(1, 0, 0)
	pm.spread = 180.0
	pm.flatness = 1.0  # 바닥과 나란히 둥글게 퍼진다
	pm.initial_velocity_min = radius * 1.4
	pm.initial_velocity_max = radius * 2.2
	pm.damping_min = radius * 1.6
	pm.damping_max = radius * 2.4
	pm.gravity = Vector3(0, 0.6, 0)
	pm.scale_min = 0.6
	pm.scale_max = 1.4
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 1, 1, 1))
	ramp.set_color(1, Color(0.6, 0.85, 1.0, 0))
	var ramp_tex := GradientTexture1D.new()
	ramp_tex.gradient = ramp
	pm.color_ramp = ramp_tex
	dust.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.24, 0.24)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.vertex_color_use_as_albedo = true
	quad.material = mat
	dust.draw_pass_1 = quad
	dust.amount = 120
	dust.lifetime = 1.2
	dust.one_shot = true
	dust.explosiveness = 0.85
	dust.local_coords = false
	parent.add_child(dust)
	dust.global_position = center + Vector3.UP * 0.4
	dust.emitting = true
	dust.finished.connect(dust.queue_free)


## 2026-12-16 첫 발동 끊김 제거: 스킬마다 처음 쓸 때 그림·셰이더·파티클·소리를 만드느라 20~40ms, 첫 낙뢰는 프레임이
## ~200ms까지 멈췄다. 게임 시작 때 안 보이는 작은 화면(별도 World3D, 흔들림도 그 카메라에만)에서 한 번씩 그려 둔다.
## 피해·소리 재생·진짜 화면 물들이기(_screen_wash)는 부르지 않는다. 한 번만 돈다.
static var _warmed := false


static func warm_up(tree: SceneTree) -> void:
	if _warmed or tree == null:
		return
	_warmed = true
	BashCue.for_tree(tree)
	# 같은 월드(안개·그림자·환경이 같아야 실제 화면용 셰이더가 만들어진다)의 게임 카메라에서 먼 곳을 따로 비춘다.
	# 땅 밑은 안 된다: 깊이 무시(no_depth_test) 그림이 땅을 뚫고 게임 화면에 보인다.
	var vp := SubViewport.new()
	vp.size = Vector2i(96, 96)
	vp.world_3d = tree.root.world_3d
	vp.msaa_3d = tree.root.msaa_3d
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var cam := Camera3D.new()
	vp.add_child(cam)
	tree.root.add_child(vp)
	var c := Vector3(5000, 0, 5000)
	cam.look_at_from_position(c + Vector3(0, 14, 12), c)
	var dummy := Node3D.new()  # 번개 사슬이 겨눌 자리
	vp.add_child(dummy)
	dummy.position = c + Vector3(3, 0, 0)
	var audio := tree.root.get_node_or_null("AudioManager")
	var ids := {}
	for def in SKILLS.values():
		if audio != null and audio.has_method("_streams_for") and sound_id(def) != "":
			audio._streams_for(sound_id(def))
	for id in VFX.EFFECTS.keys() + VFX.ADVANCED_EFFECTS.keys():
		ids[id] = true
	var steps: Array[Callable] = [
		func(): _frost_crystals(c, 4.5, vp); _frost_ground(c, 4.5, vp),
		func(): _lightning_storm(c, 5.5, 0.3, vp),
		func(): _ice_spikes(c, 4.5, 0.5, vp),
		func(): _frost_prison(c, 5.0, 1.2, vp),
		func(): _earth_spikes(c, 4.5, 0.3, vp),
		func(): _earthquake(c, 6.0, 0.4, vp),
		func(): _earth_slam(c, vp),
		func(): _wind_gale(c, 6.0, vp),
		func(): METEOR.play(vp, c, 6.0, 0.0),
		func(): METEOR.play(vp, c, 6.0, 0.75),
		func(): _wave_front(vp, c, Vector3.RIGHT, Vector2(7.5, 5.4), 0.24, 0.50),
		func(): FX.Lightning.chain(vp, c, [dummy]),
		func(): FX.Projectile.rain(vp, c, 5.0, 0.45),
		func(): FX.Projectile.pin(dummy),
		func(): FX.Currents.spiral(vp, c, 5.5, "pool"),
		func(): FX.Currents.spiral(vp, c, 4.0, "funnel"),
		func(): FX.Fire.flames(vp, c, 4.5, 1.85, true),
		func(): PRO.fire_curtain(vp, c, 4.5); PRO.fire_strip(vp, c, Vector3.FORWARD, 10.0, 3.2, 0.6),  # 상용식 불 재료
		func(): _effect_light(c, Color.WHITE, 9.0, 8.0, 0.03, 0.3, vp); _glow_card(c, Color.WHITE, 6.0, 0.3, vp),
		func(): SwordArts3D._swoosh(c, Vector3.RIGHT, 3.0, 0.0, 90.0, 0.1, vp); SwordArts3D._ring(c, 1.0, 2.0, vp, 0.0, 0.2); _glow_card(c, SwordArts3D.EDGE, 3.0, 0.2, vp),
	]  # ArcaneVolley3D(마탄)는 총소리를 내서 뺐다
	# 공용 셰이더를 한 번 그려 두고, 각 속성의 메시도 여러 프레임에 걸쳐 준비한다.
	for kind in ["arrow", "snipe", "pierce", "iron", "bullet", "fire", "water", "ice", "wind", "earth", "lightning"]:
		steps.append(func(): FX.Projectile.fly(vp, c, dummy.position, 0.3, kind))
	for kind in FX.Contact.COLORS:
		steps.append(func(): FX.Contact.burst(vp, c, kind))
	for kind in ["steel", "silver", "iron", "rose", "sun"]:
		steps.append(func(): FX.Blade.cut(vp, c, kind, -0.5, 0.81))
	for id in ids:
		steps.append(func(): _fx(id, c, vp))
	# 2026-12-24 HITCH.md: 엔진이 만드는 입자 처리 셰이더(모양 × 진행 방향 정렬 × 크기 곡선)와 무기 기술 베기 재질은
	# 처음 쓰는 조합마다 10~16ms씩 컴파일돼 첫 사용이 멈칫했다 → 조합마다 한 번씩만 미리 그린다.
	for kind in ["spark", "smoke", "spray", "ember"]:
		for shape in [0.3, [1.0, 0.5], Vector3(0.5, 0.0, 0.5)]:
			steps.append(func(): PRO.emitter(vp, kind, Transform3D(Basis.IDENTITY, c), shape, 2, 0.2, Vector2(0.1, 0.2), Vector2(1.0, 2.0)))
	steps.append(func(): preload("res://scripts/vfx/skill_pro_arms.gd")._slash(vp, PRO.VOL.wall(0.0), Transform3D(Basis.IDENTITY, c), Color.WHITE, 0.1, 0.0))
	steps.append(func(): SwordArts3D.SWEEP.warm(vp, c, dummy))
	steps.append(func(): FX.FIREBALL.warm(vp, c))
	steps.append(func(): FX.PIERCE.warm(vp, c, dummy))
	steps.append(func(): SwordArts3D.ROUND.warm(vp, c))
	steps.append(func(): FX.CRUSH.warm(vp, c, dummy))
	steps.append(func(): vp.add_child(_wash_rect(Color.WHITE, 0.1)))   # 화면 물들이기 재질: 진짜 화면이 아니라 이 작은 화면에만 칠한다
	steps.append(func(): FX.CUTS.warm(vp, c, dummy))
	steps.append(func(): FX.SHOT.warm(vp, c, dummy))
	steps.append(func(): FX.THRUST.warm(vp, c, dummy))
	steps.append(func(): FX.CLOSE.warm(vp, c, dummy))
	steps.append(func(): FOE_FALL.play(vp, c, 3.0))
	steps.append(func(): MARKS.warm(vp, c))
	for def in SKILLS.values():  # 빛 판 재질은 색별로 하나씩
		if def.has("light"):
			var lt: Array = def.light
			steps.append(func(): _glow_card(c, Color(lt[0], lt[1], lt[2]), 4.0, 0.2, vp))
	for f in steps:  # 한 프레임에 하나씩: 시작 화면이 한 번에 길게 멈추지 않게
		f.call()
		await tree.process_frame
	await tree.create_timer(4.0).timeout  # 늦게 터지는 단계(지연 피해 시점의 그림)까지 그려지고 정리되게
	vp.queue_free()


## 이펙트 그림은 카메라를 향해 기울어 서 있어, 기준점 아래(바닥 원·물결 아래쪽)가 땅에 묻혀 잘렸다. 땅에 가려지지 않게 그린다.
static func _fx(id: String, pos: Vector3, parent: Node, loops: int = 1, facing: Vector3 = Vector3.ZERO) -> VfxPlayer3D:
	var p := VFX.play(id, pos, parent, loops, facing)
	if p != null:
		p.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED  # 반투명 단계로 옮겨 땅 다음에 그린다
		p.no_depth_test = true
		p.render_priority = 10
	return p


## 스킬 소리: 표의 "sfx" 키, 없으면 속성별(SKILL_SFX).
const SKILL_SFX := {"fire": "skill_fireball", "lightning": "skill_lightning", "ice": "skill_ice", "water": "skill_water", "earth": "skill_earth", "wind": "skill_wind"}


static func sound_id(def: Dictionary) -> String:
	if def.has("art_sfx"):
		return str(def.art_sfx)
	return str(def.get("sfx", SKILL_SFX.get(str(def.get("element", "")), "")))


static func _play_sound(def: Dictionary, origin: Vector3, tree: SceneTree) -> void:
	var audio := tree.root.get_node_or_null("AudioManager")
	if audio != null and audio.has_method("play_id") and sound_id(def) != "":
		audio.play_id(sound_id(def), origin)
