extends RefCounted
class_name ElementSkills3D

## 속성 스킬(2026-12-01 사용자 확정, 노트 02 결정 기록).
## - 캐릭터(외형)마다 속성이 정해져 있다. 속성이 없는 캐릭터(노엘·테오·하람·비앙 등)는 예전 등급 스킬(RangedSkills3D.SKILLS)을 쓴다.
## - 2026-12-04 사용자 확정: 정예마다 스킬 5칸. 1 패시브 · 2 액티브 · 3 액티브 · 4 패시브 · 5 액티브(SLOT_KINDS).
##   등급이 고유 칸 수를 정한다(UNIQUE_SLOTS, 고유는 패시브 칸부터). 나머지는 속성 공용 스킬.
##   공용 액티브 3칸(2·3·5)의 단계는 예전 등급표(SLOT_TIERS) 그대로. 고유 스킬이 아직 없는 캐릭터의 고유 칸은 공용으로 채운다.
## - 단계: basic(기본, 속성마다 3개) · mid(중급) · high(상급). 궁극은 아직 없다.
## - 대지 속성은 맡은 캐릭터가 없어 이번엔 넣지 않았다(돌벽은 길막기라 따로 작업).

const VFX := preload("res://scripts/vfx_player_3d.gd")

const LOOK_ELEMENTS := {
	"mothbound_scholar": "water", "greatstaff_mage": "water", "crossbow_ranger": "ice",
	"w2_spark_girl": "lightning", "s2_tempest_witch": "lightning", "f1_tsundere": "fire", "m1_lighter": "fire",
	"navy_musketeer": "arcane",  # 2026-12-04 란 전용(마탄: 등 뒤 마법진 + 떠오른 조총)
	"moon_selene": "void",  # 2026-12-06 셀레나 전용(무속성 공간 마법, VoidSpace3D)
	"immortal_knight": "void",  # 2026-12-06 발테르(무속성, ImmortalKnight3D)
	"kardin_blade": "void",  # 2026-12-06 카르딘(무속성, KardinBlade3D)
}
const ELEMENT_NAMES := {"lightning": "번개", "fire": "불", "water": "물", "ice": "얼음", "arcane": "마탄", "void": "무속성"}
const ELEMENT_COLORS := {"lightning": Color("c69bff"), "fire": Color("ffb066"), "water": Color("7cc8ff"), "ice": Color("bfeaff"), "arcane": Color("ffd27a"), "void": Color("b48cff")}
## shortcut: 레벨 상한·경험치가 미정이라 지금 최대 Lv10 안에서 임시로 1·3·5·7·10. 레벨 체계가 정해지면 바꾼다.
const UNLOCK_LEVELS := [1, 3, 5, 7, 10]
const SLOT_KINDS := ["passive", "active", "active", "passive", "active"]
const ACTIVE_SLOTS := [1, 2, 4]
## 등급별 고유 칸(칸 번호 0~4). 일반 5/0 · 레어 4/1 · 유니크 3/2 · 에픽 2/3 · 레전더리 0/5.
const UNIQUE_SLOTS := {"common": [], "rare": [0], "unique": [0, 3], "epic": [0, 3, 4], "legendary": [0, 1, 2, 3, 4]}
## 캐릭터 고유 스킬(칸 번호 → 스킬 id). 여기 없는 고유 칸은 공용으로 채운다.
const LOOK_SKILLS := {
	"navy_musketeer": {0: "r_arsenal", 1: "r_sentence", 2: "r_barrage", 3: "r_zone", 4: "r_judgment"},
	"moon_selene": {0: "s_cut", 1: "s_prison", 2: "s_compress", 3: "s_veil", 4: "s_collapse"},
	"immortal_knight": {0: "k_aegis", 1: "k_counter", 2: "k_smash", 3: "k_oath", 4: "k_undying"},
	"kardin_blade": {0: "c_instinct", 1: "c_wave", 2: "c_execute", 3: "c_afterimage", 4: "c_behead"},
}
## 2026-12-01 사용자 "새 표". 레전더리는 란(마탄)뿐.
const SLOT_TIERS := {
	"common": ["basic", "basic", "basic"], "rare": ["basic", "basic", "mid"], "unique": ["basic", "mid", "mid"],
	"epic": ["basic", "mid", "high"], "legendary": ["mid", "high", "high"],
}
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
	"l_bolt": {"name": "전격탄", "element": "lightning", "tier": "basic", "kind": "single", "power": 1.7, "cooldown": 5.0, "proj": "bolt_lightning", "hit": "chain_hit"},
	"l_shock": {"name": "전기 충격", "element": "lightning", "tier": "basic", "kind": "single", "power": 1.2, "stun": 0.8, "cooldown": 7.0, "hit": "chain_hit"},
	"l_discharge": {"name": "방전", "element": "lightning", "tier": "basic", "kind": "self_aoe", "power": 1.0, "radius": 4.0, "cooldown": 8.0, "vfx": "fx_discharge", "hit": "chain_hit"},
	"l_chain": {"name": "라이트닝 체인", "element": "lightning", "tier": "mid", "kind": "chain", "power": 1.6, "count": 6, "cooldown": 10.0, "vfx": "chain_strike", "hit": "chain_hit"},
	"l_storm": {"name": "보라 낙뢰", "element": "lightning", "tier": "high", "kind": "area", "power": 2.6, "radius": 5.5, "stun": 0.5, "delay": 0.3, "cooldown": 15.0, "vfx": "aoe_lightning"},
	# 불 — 폭발·화상·지속 범위
	"f_lance": {"name": "화염창", "element": "fire", "tier": "basic", "kind": "single", "power": 2.0, "cooldown": 6.0, "hit": "fire_lance_rare"},
	"f_fireball": {"name": "화염구", "element": "fire", "tier": "basic", "kind": "proj_aoe", "power": 1.4, "radius": 2.5, "cooldown": 7.0, "proj": "fire_lance_rare", "vfx": "fx_fire_burst"},
	"f_ignite": {"name": "발화", "element": "fire", "tier": "basic", "kind": "single", "power": 0.8, "burn": [0.5, 4.0], "cooldown": 7.0, "hit": "fx_burn"},
	"f_wall": {"name": "불장막", "element": "fire", "tier": "mid", "kind": "area", "power": 1.3, "radius": 4.5, "burn": [0.35, 3.0], "cooldown": 11.0, "vfx": "aoe_fire_wall"},
	"f_meteor": {"name": "메테오", "element": "fire", "tier": "high", "kind": "area", "power": 3.0, "radius": 6.0, "delay": 0.75, "cooldown": 16.0, "vfx": "aoe_meteor"},
	# 물 — 밀치기·끌어모으기·관통(진형 붕괴)
	"w_bolt": {"name": "물탄", "element": "water", "tier": "basic", "kind": "single", "power": 1.6, "cooldown": 5.0, "proj": "bolt_water", "hit": "fx_water_splash"},
	"w_spray": {"name": "물보라", "element": "water", "tier": "basic", "kind": "cone", "power": 1.0, "reach": 9.0, "angle": 70.0, "cooldown": 7.0, "hit": "fx_water_splash"},
	"w_jet": {"name": "물줄기", "element": "water", "tier": "basic", "kind": "line", "power": 1.2, "count": 6, "width": 1.4, "cooldown": 7.0, "proj": "bolt_water", "hit": "fx_water_splash"},
	"w_geyser": {"name": "물기둥", "element": "water", "tier": "mid", "kind": "single", "power": 1.8, "stun": 1.5, "cooldown": 9.0, "hit": "water_geyser"},
	"w_wave": {"name": "해일", "element": "water", "tier": "mid", "kind": "cone", "power": 1.4, "reach": 11.0, "angle": 60.0, "push": 5.0, "delay": 0.4, "cooldown": 11.0, "vfx": "water_wave"},
	"w_vortex": {"name": "소용돌이", "element": "water", "tier": "high", "kind": "area", "power": 2.2, "radius": 5.5, "pull": true, "cooldown": 15.0, "vfx": "water_vortex"},
	# 얼음 — 감속·빙결(진격 저지)
	"i_lance": {"name": "서리창", "element": "ice", "tier": "basic", "kind": "single", "power": 1.8, "slow": [0.6, 2.0], "cooldown": 6.0, "hit": "frost_lance_rare"},
	"i_bolt": {"name": "냉기탄", "element": "ice", "tier": "basic", "kind": "single", "power": 1.2, "slow": [0.45, 3.0], "cooldown": 6.0, "proj": "frost_lance_rare", "hit": "fx_frost_burst"},
	"i_burst": {"name": "서리 분출", "element": "ice", "tier": "basic", "kind": "self_aoe", "power": 0.8, "radius": 4.5, "slow": [0.5, 3.0], "cooldown": 9.0, "vfx": "fx_frost_burst", "frost_ground": true},
	"i_spikes": {"name": "얼음 송곳", "element": "ice", "tier": "mid", "kind": "area", "power": 1.6, "radius": 4.5, "slow": [0.5, 3.0], "delay": 0.5, "cooldown": 11.0, "vfx": "aoe_ice_spikes"},
	"i_prison": {"name": "서리 감옥", "element": "ice", "tier": "high", "kind": "area", "power": 2.0, "radius": 5.0, "stun": 1.2, "slow": [0.4, 4.0], "cooldown": 15.0, "vfx": "frost_prison_unique"},
	# 공용 패시브(속성마다 칸 1·칸 4). 새 그림 없이 스킬 수치만 바꾼다. mod: power(위력 배수) · cooldown(쿨타임 배수)
	"p_mastery": {"name": "속성 숙련", "tier": "passive", "kind": "passive", "slot": 0, "mod": {"power": 1.1}, "cooldown": 0.0, "note": "스킬 위력 +10%"},
	"p_focus": {"name": "속성 집중", "tier": "passive", "kind": "passive", "slot": 3, "mod": {"cooldown": 0.85}, "cooldown": 0.0, "note": "스킬 쿨타임 -15%"},
	# 란(navy_musketeer) 고유 — 마총술사: 등 뒤 황금 무기고(총 2~6정)를 스킬마다 다른 형태로 운용한다.
	"r_arsenal": {"name": "황금 무기고", "element": "arcane", "tier": "unique", "kind": "passive", "cooldown": 0.0,
		"note": "등 뒤 마법진과 머스킷 상시 소환. 평타 대신 총들이 각자 적을 쏜다. 칸이 열릴수록 총 +1(2~6정)", "power": 0.55},
	"r_sentence": {"name": "사형선고", "element": "arcane", "tier": "unique", "kind": "sentence", "power": 0.9, "mark": [1.5, 6.0], "cooldown": 12.0,
		"note": "가장 강한 적에 표식(받는 피해 +50%, 6초). 모든 총이 그 적을 집중 사격"},
	"r_barrage": {"name": "황금 탄막", "element": "arcane", "tier": "unique", "kind": "barrage", "power": 1.2, "width": 1.6, "count": 8, "cooldown": 10.0,
		"note": "총들이 머리 위에 일렬로 서서 앞으로 차례차례 관통탄"},
	"r_zone": {"name": "절대 사수구역", "element": "arcane", "tier": "unique", "kind": "passive", "slow": [0.7, 1.5], "mod": {"arsenal_rate": 0.75}, "cooldown": 0.0,
		"note": "무기고가 아군 가까이 온 적을 먼저 노린다. 맞은 적 감속, 사격 주기 -25%"},
	"r_judgment": {"name": "황금의 심판", "element": "arcane", "tier": "unique", "kind": "judgment", "power": 1.6, "radius": 2.5, "cooldown": 20.0,
		"note": "마법진이 커지고 총마다 폭발탄, 마지막에 모든 총이 일제 사격"},
	# 셀레나(moon_selene) 고유 — 공간의 지배자(2026-12-06 사용자 초안, 칸 순서는 패시브·액티브 규칙에 맞춰 사용자 확정). 그림·규칙 VoidSpace3D.
	"s_cut": {"name": "공간 절단", "element": "void", "tier": "unique", "kind": "passive", "power": 1.15, "pierce": 0.5, "cooldown": 0.0,
		"note": "평타가 공간을 벤다: 위력 +15%, 적 방어의 절반 무시"},
	"s_prison": {"name": "차원 감옥", "element": "void", "tier": "unique", "kind": "prison", "power": 0.6, "stun": 4.0, "cooldown": 14.0,
		"note": "가장 위협적인(체력 많은) 적을 4초 동안 다른 공간에 가둔다 · 대지 룬: 시간 +50%"},
	"s_compress": {"name": "공간 압축", "element": "void", "tier": "unique", "kind": "compress", "power": 0.5, "radius": 10.0, "pull": 0.9, "stun": 1.0,
		"cooldown": 12.0, "vfx": "void_compress", "note": "넓게 퍼진 적을 한 점으로 끌어모은다(1초 경직) · 물 룬: 모인 적 둔화 · 바람 룬: 범위 +30%"},
	"s_veil": {"name": "허수의 장막", "element": "void", "tier": "unique", "kind": "passive", "block_every": 1.2, "cooldown": 0.0,
		"note": "주변 아군에게 오는 적 원거리 공격을 1.2초마다 하나 공간 너머로 지운다"},
	"s_collapse": {"name": "차원 붕괴", "element": "void", "tier": "unique", "kind": "collapse", "power": 3.2, "radius": 8.0, "delay": 1.0,
		"cooldown": 20.0, "vfx": "void_collapse", "note": "범위 공간을 붕괴시켜 막대한 광역 피해 · 불 룬: 이어서 화염 폭발"},
	# 발테르(immortal_knight) 고유 — 불멸의 기사(2026-12-06 사용자 초안, 칸 순서는 규칙에 맞춰 맹세·분쇄 맞바꿈). 규칙 ImmortalKnight3D.
	# kind "trigger" = 조건이 맞을 때 스스로 발동(try_cast가 쓰지 않음).
	"k_aegis": {"name": "불멸의 갑주", "element": "void", "tier": "unique", "kind": "passive", "cooldown": 0.0,
		"note": "최대 체력 30%의 보호막(주변 16 안 우리 용병·부대 병사는 각자 10%). 3초 동안 맞지 않으면 다시 차오른다"},
	"k_counter": {"name": "파멸의 반격", "element": "void", "tier": "unique", "kind": "trigger", "power": 2.2, "radius": 5.5, "cooldown": 4.0,
		"note": "보호막이 깨지는 순간 주변 모든 적에게 대검 참격"},
	"k_smash": {"name": "대지 분쇄", "element": "void", "tier": "unique", "kind": "smash", "power": 1.8, "reach": 7.0, "angle": 100.0, "stun": 1.2,
		"cooldown": 12.0, "vfx": "knight_smash", "note": "대검으로 땅을 내려쳐 앞쪽 적을 넘어뜨리고(1.2초) 광역 피해"},
	"k_oath": {"name": "기사의 맹세", "element": "void", "tier": "unique", "kind": "passive", "cooldown": 0.0,
		"note": "주변(8) 아군이 받는 피해의 30%를 대신 받는다(보호막으로 받아 반격으로 돌려준다)"},
	"k_undying": {"name": "죽음을 거부하는 자", "element": "void", "tier": "unique", "kind": "trigger", "seconds": 5.0, "power": 1.0, "radius": 4.0,
		"cooldown": 90.0, "note": "치명상을 받으면 5초 동안 체력이 1 아래로 내려가지 않고 평타가 광역 참격. 끝나면 보통처럼 죽을 수 있다"},
	# 카르딘(kardin_blade, 가칭) 고유 — 흑철의 검귀(2026-12-06 사용자 초안, 칸 순서 그대로). 규칙 KardinBlade3D.
	"c_instinct": {"name": "살육 본능", "element": "void", "tier": "unique", "kind": "passive", "power": 1.5, "cooldown": 0.0,
		"note": "적을 처치하면 평타 대기시간 초기화, 다음 평타 +50%"},
	"c_wave": {"name": "흑철참", "element": "void", "tier": "unique", "kind": "wave", "power": 1.6, "length": 13.0, "width": 1.8, "speed": 30.0,
		"cooldown": 8.0, "note": "대검을 휘둘러 앞으로 검기를 날린다. 직선 위 적 모두 관통"},
	"c_execute": {"name": "처형", "element": "void", "tier": "unique", "kind": "execute", "reach": 5.0, "threshold": 0.3, "power": 2.5, "boss_bonus": 1.5,
		"cooldown": 6.0, "note": "체력 30% 이하 일반 적은 즉사. 보스·정예는 큰 피해(+50%)"},
	"c_afterimage": {"name": "검귀의 잔상", "element": "void", "tier": "unique", "kind": "passive", "power": 0.4, "delay": 0.15, "cooldown": 0.0,
		"note": "평타마다 검의 잔상이 뒤따라 한 번 더 벤다(40%)"},
	"c_behead": {"name": "만인의 참수", "element": "void", "tier": "unique", "kind": "behead", "radius": 6.0, "power": 1.2, "strikes": 5, "max_strikes": 12,
		"gap": 0.12, "cooldown": 18.0, "note": "주변 적을 차례로 5번 벤다. 처치할 때마다 한 번 더(한 번에 최대 12번)"},
}


static func element_of_look(look: String) -> String:
	return str(LOOK_ELEMENTS.get(look, ""))


## 이 속성·단계의 공용 액티브 id(표 순서).
static func pool(element: String, tier: String) -> Array:
	return SKILLS.keys().filter(func(id): return SKILLS[id].get("element", "") == element and SKILLS[id].tier == tier and SKILLS[id].kind != "passive")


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
			out.append(ids[k % ids.size()] if not ids.is_empty() else "")
	return out


## 정예의 스킬 칸: [{id, def, unlock}]. 속성 없는 캐릭터는 예전 등급 스킬 1개(Lv1).
static func slots_for(merc: MercenaryData) -> Array:
	if merc == null:
		return []
	var look := MercSprite3D.look_for(merc.id)
	var element := element_of_look(look)
	if element == "":
		var old := RangedSkills3D.skill_for(merc)
		return [] if old.is_empty() else [{"id": "legacy", "def": old, "unlock": 1}]
	var grade := str(merc.get_meta("grade", "common"))
	var out: Array = []
	var ids := slot_ids(element, grade, look)
	for i in ids.size():
		if str(ids[i]) != "":
			out.append({"id": ids[i], "def": SKILLS[ids[i]], "unlock": UNLOCK_LEVELS[i]})
	return out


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


## 땅에서 스킬을 쓰는 용병: 마법사 + 고유 스킬이 있는 캐릭터(란은 궁수지만 스킬로 싸운다).
static func casts_on_ground(merc: MercenaryData) -> bool:
	return merc != null and (merc.merc_class == MercenaryData.MercClass.MAGE or LOOK_SKILLS.has(MercSprite3D.look_for(merc.id)))


## 쿨타임이 끝난 열린 액티브 중 높은 칸부터 하나 쓴다. cds = {스킬 id: 남은 초}. 쓰면 그 스킬 이름, 못 쓰면 "".
static func try_cast(merc: MercenaryData, cds: Dictionary, origin: Vector3, base_damage: int, reach: float, parent: Node, caster: Node3D = null) -> String:
	var list := unlocked(merc).filter(func(s): return not s.def.get("kind", "") in ["passive", "trigger"])
	list.reverse()
	var dmg := roundi(base_damage * passive_mod(merc, "power"))
	for s in list:
		if float(cds.get(s.id, 0.0)) > 0.0:
			continue
		var def: Dictionary = s.def
		var hits := 0
		if s.id == "legacy":
			hits = RangedSkills3D.cast(def, origin, base_damage, reach, parent)
		elif str(def.get("kind", "")) == "prison":
			hits = VoidSpace3D.prison(def, origin, dmg, reach, parent, merc)
		elif str(def.get("kind", "")) == "compress":
			hits = VoidSpace3D.compress(def, origin, dmg, reach, parent, merc)
		elif str(def.get("kind", "")) == "collapse":
			hits = VoidSpace3D.collapse(def, origin, dmg, reach, parent, merc)
		elif str(def.get("kind", "")) == "smash":
			hits = ImmortalKnight3D.smash(def, merc, origin, dmg, reach, parent)
		elif str(def.get("kind", "")) == "wave":
			hits = KardinBlade3D.wave(def, origin, dmg, reach, parent, caster)
		elif str(def.get("kind", "")) == "execute":
			hits = KardinBlade3D.execute(def, origin, dmg, reach, parent, caster)
		elif str(def.get("kind", "")) == "behead":
			hits = KardinBlade3D.behead(def, origin, dmg, reach, parent, caster)
		elif str(def.get("element", "")) == "arcane":
			hits = Arsenal3D.cast(def, merc, origin, dmg, reach, parent, caster)
		else:
			hits = cast(def, origin, dmg, reach, parent, caster)
		if hits > 0:
			cds[s.id] = float(def.cooldown) * passive_mod(merc, "cooldown")
			return str(def.name)
	return ""


## 칸 설명 한 줄씩: "Lv5 화염구 (기본·7초)" · 패시브는 "Lv1 속성 숙련 (패시브)".
static func describe(element: String, grade: String, look: String = "") -> Array:
	var ids := slot_ids(element, grade, look)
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


## 속성 스킬 한 번. 맞힌 적 수를 돌려준다(0이면 안 쓴 것으로 본다).
## caster: 그림이 따라다닐 시전자(없으면 제자리).
static func cast(def: Dictionary, origin: Vector3, base_damage: int, reach: float, parent: Node, caster: Node3D = null) -> int:
	if def.is_empty() or not is_instance_valid(parent) or not parent.is_inside_tree():
		return 0
	var tree := parent.get_tree()
	var near := RangedSkills3D.enemies_in_range(tree, origin, reach)
	if near.is_empty():
		return 0
	var dmg := maxi(1, roundi(base_damage * float(def.get("power", 1.0))))
	var color: Color = ELEMENT_COLORS.get(str(def.get("element", "")), Color.WHITE)
	var first: Node3D = near[0]
	var dir := Vector3(first.global_position.x - origin.x, 0.0, first.global_position.z - origin.z).normalized()
	var hits: Array = []
	var center := origin
	match str(def.get("kind", "")):
		"single":
			hits = [first]
		"proj_aoe":
			center = first.global_position
			hits = EnemyGrid3D.near(tree, center, float(def.get("radius", 2.5)))
		"self_aoe":
			hits = EnemyGrid3D.near(tree, origin, float(def.get("radius", 4.0)))
		"area":
			center = RangedSkills3D._densest(near, float(def.get("radius", 4.0)))
			hits = EnemyGrid3D.near(tree, center, float(def.get("radius", 4.0)))
		"chain":
			hits = _chain(near, int(def.get("count", 6)))
		"cone":
			var cos_half := cos(deg_to_rad(float(def.get("angle", 60.0)) / 2.0))
			for e in RangedSkills3D.enemies_in_range(tree, origin, float(def.get("reach", reach))):
				var rel := Vector3(e.global_position.x - origin.x, 0.0, e.global_position.z - origin.z)
				if rel.length() < 0.5 or rel.normalized().dot(dir) >= cos_half:
					hits.append(e)
		"line":
			var d2 := Vector2(dir.x, dir.z)
			for e in near:
				var rel := Vector2(e.global_position.x - origin.x, e.global_position.z - origin.z)
				if rel.dot(d2) > 0.0 and absf(rel.cross(d2)) <= float(def.get("width", 1.4)):
					hits.append(e)
				if hits.size() >= int(def.get("count", 6)):
					break
	if hits.is_empty():
		return 0
	# 큰 그림(범위 이펙트)
	var vfx := str(def.get("vfx", ""))
	if vfx != "":
		match str(def.get("kind", "")):
			"area", "self_aoe":
				if def.get("frost_ground", false):
					_frost_crystals(center, float(def.get("radius", 4.0)), parent)
					_frost_ground(center, float(def.get("radius", 4.0)), parent)
				else:
					_fx(vfx, center + Vector3.UP * 0.05, parent)
			"cone":
				_fx(vfx, first.global_position, parent, 1, dir)
			"chain":
				_fx(vfx, hits[0].global_position, parent)
	# 날아가는 투사체가 있으면 닿을 때 피해, 없으면 바로
	var proj := str(def.get("proj", ""))
	# delay: 떨어지는 그림(메테오·낙뢰·송곳)이 땅에 닿는 순간에 피해.
	var delay := float(def.get("delay", 0.0))
	if proj != "":
		delay = _fly(proj, origin + Vector3.UP * 1.2, first.global_position + Vector3.UP * 1.0, parent)
	elif str(def.get("kind", "")) == "chain":
		_chain_lines(origin, hits, parent, color)
	if delay > 0.0:
		tree.create_timer(delay).timeout.connect(_land.bind(def, hits, center, dmg, dir, parent))
		if str(def.get("kind", "")) == "proj_aoe" and vfx != "":
			tree.create_timer(delay).timeout.connect(func(): if is_instance_valid(parent): _fx(vfx, center + Vector3.UP * 0.05, parent))
	else:
		_land(def, hits, center, dmg, dir, parent)
	_play_sound(def, origin, tree)
	return hits.size()


static func _land(def: Dictionary, hits: Array, center: Vector3, dmg: int, dir: Vector3, parent: Node) -> void:
	if not is_instance_valid(parent):
		return
	var hit_vfx := str(def.get("hit", ""))
	for e in hits:
		if not is_instance_valid(e) or not e.get("alive"):
			continue
		if hit_vfx != "":
			# 불 붙은 반복(발화)은 적을 따라다니게 적 아래에 붙인다.
			var burn_secs := float((def.get("burn", [0, 0]) as Array)[1])
			var host: Node = e if hit_vfx == "fx_burn" else parent
			_fx(hit_vfx, e.global_position + Vector3.UP * 1.0, host, maxi(1, int(burn_secs / 0.8)) if hit_vfx == "fx_burn" else 1, dir)
		if e.has_method("take_damage"):
			e.take_damage(dmg)
		if def.has("slow"):
			RangedSkills3D._slow(e, float(def.slow[0]), float(def.slow[1]))
		if def.has("stun"):
			stun(e, float(def.stun))
		if def.has("burn"):
			_burn(e, maxi(1, roundi(dmg * float(def.burn[0]))), float(def.burn[1]))
		if def.has("push"):
			_shove(e, e.global_position + dir * float(def.push), 0.3)
		if def.get("pull", false):   # true = 0.6, 숫자면 그만큼(공간 압축 0.9)
			var pull = def.pull
			_shove(e, e.global_position.lerp(Vector3(center.x, e.global_position.y, center.z), 0.6 if pull is bool else float(pull)), 0.6)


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
	var tree := e.get_tree()
	for i in int(seconds):
		tree.create_timer(1.0 + i).timeout.connect(func():
			if is_instance_valid(e) and e.get("alive") and e.has_method("take_damage"):
				e.take_damage(per_tick))


static func _shove(e: Node3D, to: Vector3, seconds: float) -> void:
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


static func _chain_lines(origin: Vector3, hits: Array, parent: Node, color: Color) -> void:
	var from := origin + Vector3.UP * 1.2
	for e in hits:
		var to: Vector3 = e.global_position + Vector3.UP * 1.0
		RangedSkills3D.shot(from, to, parent, color)
		from = to


## 투사체 그림을 from→to로 날린다. 걸리는 초를 돌려준다.
static func _fly(proj: String, from: Vector3, to: Vector3, parent: Node) -> float:
	var flight := clampf(from.distance_to(to) / RangedSkills3D.ORB_SPEED, 0.12, 0.8)
	var p := _fx(proj, from, parent, 99, to - from)
	if p == null:
		return RangedSkills3D.orb(from, to, parent, Color.WHITE)
	var tw := p.create_tween()
	tw.tween_property(p, "global_position", to, flight)
	tw.tween_callback(p.queue_free)
	return flight


## 2026-12-07 서리 분출: 범위만큼 바닥에 서리 데칼(가장자리 페더링)이 번지고, 얼음 가루가 바깥으로 퍼진다.
static var _frost_tex: ImageTexture
static var _crystal_mesh: ArrayMesh
static var _crystal_mat: ShaderMaterial


## 2026-12-07 사용자 확정(2D 그림·매끈한 3D·도트풍 3D 비교 후): 서리 분출 본체는 도트풍 3D 결정.
## 4면 각진 결정이 시전자 둘레에서 바깥으로 차례로 솟았다가 땅으로 꺼진다. 색은 3단 팔레트+디더링+남색 테두리.
static func _frost_crystals(center: Vector3, radius: float, parent: Node) -> void:
	if _crystal_mesh == null:
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.0
		cyl.bottom_radius = 0.55
		cyl.height = 1.0
		cyl.radial_segments = 4
		cyl.rings = 1
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.append_from(cyl, 0, Transform3D(Basis(), Vector3(0, 0.5, 0)))  # 밑면이 기준점(땅에서 솟게)
		st.deindex()
		var arr := st.commit_to_arrays()
		# 면마다 평평한 명암(각진 결정): 삼각형마다 면 법선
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
		_crystal_mesh = ArrayMesh.new()
		_crystal_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		_crystal_mat = ShaderMaterial.new()
		_crystal_mat.shader = preload("res://shaders/frost_crystal_pixel.gdshader")
		var outline := ShaderMaterial.new()
		outline.shader = preload("res://shaders/frost_crystal_outline.gdshader")
		_crystal_mat.next_pass = outline
	var mesh := _crystal_mesh
	var mat := _crystal_mat
	var rng := RandomNumberGenerator.new()
	var rings := [[0.8, 4], [1.9, 7], [3.0, 10], [radius * 0.88, 13]]
	for ring in rings:
		var r: float = ring[0]
		var n: int = ring[1]
		for i in n:
			var a := TAU * (i + rng.randf_range(-0.3, 0.3)) / n
			var d := r + rng.randf_range(-0.25, 0.25)
			var out := Vector3(cos(a), 0, sin(a))
			var c := MeshInstance3D.new()
			c.mesh = mesh
			c.material_override = mat
			c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(c)
			c.global_position = center + out * d
			# 바깥으로 15~35도 눕히고, 바깥 결정일수록 낮게
			c.global_basis = Basis(out.cross(Vector3.UP).normalized(), -deg_to_rad(rng.randf_range(15, 35))) * Basis(Vector3.UP, rng.randf() * TAU)
			var h := lerpf(3.0, 1.3, d / radius) * rng.randf_range(0.75, 1.2)
			var w := rng.randf_range(0.8, 1.3)
			c.scale = Vector3(w * 0.3, 0.01, w * 0.3)
			var tw := c.create_tween()
			tw.tween_interval(d / radius * 0.22)  # 안쪽부터 바깥으로 번지며 솟는다
			tw.tween_property(c, "scale", Vector3(w, h, w), 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tw.tween_interval(0.75 - d / radius * 0.22)
			tw.tween_property(c, "scale", Vector3(w * 0.6, 0.01, w * 0.6), 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			tw.tween_callback(c.queue_free)


static func _frost_ground(center: Vector3, radius: float, parent: Node) -> void:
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
	# Decal 노드는 적·이펙트 그림(Sprite3D)에도 찍혀 하얗게 뭉개져서, 바닥에 눕힌 판으로 그린다.
	var plane := PlaneMesh.new()
	plane.size = Vector2(radius * 2.0, radius * 2.0)
	var pmat := StandardMaterial3D.new()
	pmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pmat.albedo_texture = _frost_tex
	pmat.albedo_color = Color(1, 1, 1, 0)
	pmat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	pmat.render_priority = 1  # 반투명 땅보다 나중에 그린다. 캐릭터는 깊이로 앞에 남는다
	var decal := MeshInstance3D.new()
	decal.mesh = plane
	decal.material_override = pmat
	decal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(decal)
	decal.global_position = center + Vector3.UP * 0.04
	decal.scale = Vector3(0.35, 1, 0.35)
	var tw := decal.create_tween()
	tw.tween_property(pmat, "albedo_color:a", 0.8, 0.12)
	tw.parallel().tween_property(decal, "scale", Vector3.ONE, 0.3).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_interval(1.8)
	tw.tween_property(pmat, "albedo_color:a", 0.0, 1.2)
	tw.tween_callback(decal.queue_free)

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


## 이펙트 그림은 카메라를 향해 기울어 서 있어, 기준점 아래(바닥 원·물결 아래쪽)가 땅에 묻혀 잘렸다. 땅에 가려지지 않게 그린다.
static func _fx(id: String, pos: Vector3, parent: Node, loops: int = 1, facing: Vector3 = Vector3.ZERO) -> VfxPlayer3D:
	var p := VFX.play(id, pos, parent, loops, facing)
	if p != null:
		p.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED  # 반투명 단계로 옮겨 땅 다음에 그린다
		p.no_depth_test = true
		p.render_priority = 10
	return p


static func _play_sound(def: Dictionary, origin: Vector3, tree: SceneTree) -> void:
	var audio := tree.root.get_node_or_null("AudioManager")
	if audio != null and audio.has_method("play_id") and str(def.get("element", "")) == "fire":
		audio.play_id("skill_fireball", origin)
