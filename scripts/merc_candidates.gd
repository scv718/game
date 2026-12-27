extends RefCounted
class_name MercCandidates

## 주점 정예 용병 후보(2026-11-05). 매일 아침 바뀐다(날짜로 고정된 난수라 같은 날에는 같다).
## 후보 수 = 2 + 주점 레벨. 등급 확률은 주점 레벨이 오를수록 좋아진다. 비용은 골드(프로토타입 수치).
## 기획 6장: 정예 용병은 이름·등급·레벨을 개별 관리, 등급 = 일반/레어/유니크/에픽/레전더리.

const TRAITS := preload("res://scripts/merc_traits_3d.gd")
const GRADES := ["common", "rare", "unique", "epic", "legendary"]
const GRADE_NAMES := {"common": "일반", "rare": "레어", "unique": "유니크", "epic": "에픽", "legendary": "레전더리"}
const GRADE_COLORS := {"common": "c9c2b0", "rare": "6fa8dc", "unique": "b07ad8", "epic": "e0a040", "legendary": "e86a5a"}
## [체력, 공격력, 골드]
const GRADE_STATS := {"common": [100, 10, 20], "rare": [130, 13, 40], "unique": [165, 16, 70], "epic": [210, 20, 110], "legendary": [270, 26, 160]}
## 주점 레벨별 등급 가중치(common, rare, unique, epic, legendary)
const WEIGHTS := {1: [60, 30, 9, 1, 0], 2: [40, 35, 18, 6, 1], 3: [25, 33, 25, 13, 4]}
## 직업(2026-11-05): 검사 50% · 궁수 25% · 마법사 25%. 외형은 직업에 맞는 것만 쓴다.
## 원거리(궁수·마법사)는 체력이 낮고(×0.75) 멀리서 쏜다. 감시탑에 올릴 수 있다.
## 2026-11-21 사용자: "에린·이브는 힐러, 유나·하람은 마법사, 루카는 도적, 로웬은 창병, 제나는 전사(도끼)".
## 직업 확률(합 100). 외형이 다 나간 직업은 건너뛰고 남은 직업에서 고른다.
const CLASS_WEIGHTS := {
	MercenaryData.MercClass.SWORDSMAN: 34, MercenaryData.MercClass.WARRIOR: 8, MercenaryData.MercClass.LANCER: 8,
	MercenaryData.MercClass.ROGUE: 8, MercenaryData.MercClass.ARCHER: 16, MercenaryData.MercClass.MAGE: 16,
	MercenaryData.MercClass.HEALER: 10,
}
## 검사 외 직업의 외형. 여기 없는 외형은 모두 검사다.
const CLASS_LOOKS := {
	MercenaryData.MercClass.ARCHER: ["crossbow_ranger", "navy_musketeer", "feather_orbin"],   # 2026-12-03 짐승귀 궁수(비앙) 뺌(사용자: 수인 싫음). 예전 저장용 시트·이름은 남김
	MercenaryData.MercClass.MAGE: ["greatstaff_mage", "dusk_cartographer", "mothbound_scholar", "rune_artificer", "temple_healer", "battle_medic",
		"w2_spark_girl", "s2_tempest_witch", "f1_tsundere", "m1_lighter", "moon_selene", "eclipse_noxia"],
	MercenaryData.MercClass.HEALER: ["grove_herbalist", "field_alchemist"],
	MercenaryData.MercClass.ROGUE: ["dagger_shadow_scout", "shadow_neb"],
	MercenaryData.MercClass.LANCER: ["polearm_lancer"],
	MercenaryData.MercClass.WARRIOR: ["shortwand_elven_mage", "immortal_knight", "kardin_blade", "banner_harna"],
}


## 이 직업의 외형들(검사 = 다른 직업에 들지 않은 나머지).
static func looks_for_class(c: int) -> Array:
	if CLASS_LOOKS.has(c):
		return (CLASS_LOOKS[c] as Array).duplicate()
	var taken := []
	for k in CLASS_LOOKS:
		taken.append_array(CLASS_LOOKS[k])
	return MercSprite3D.LOOKS.filter(func(l): return not taken.has(l))


## 외형의 직업.
static func class_of_look(look: String) -> int:
	for k in CLASS_LOOKS:
		if look in CLASS_LOOKS[k]:
			return k
	return MercenaryData.MercClass.SWORDSMAN
const RANGED_HP := 0.75
const NAMES := ["아린", "세오", "루카", "미렐", "다온", "카일", "에린", "하준", "노엘", "시아", "레온", "유나", "테오", "비앙", "로웬", "하람", "이브", "칼렌", "제나", "도윤"]
## 2026-11-19 사용자: "용병은 더 뽑을 거라 이름은 고정, 중복 캐릭터 안 나오게".
## 외형(캐릭터) = 고정 이름. 새 외형을 추가하면 여기에 이름을 붙인다(없으면 NAMES에서 외형 순서로).
const LOOK_NAMES := {
	"feather_orbin": "오르빈", "eclipse_noxia": "녹시아", "banner_harna": "하르나", "shadow_neb": "네브",
	"dusk_cartographer": "노엘", "rustcloak_swordsman": "카일", "mothbound_scholar": "미렐", "rose_sash_duelist": "시아",
	"night_courier": "다온", "beastkin_archer": "비앙", "mountain_warder": "도윤", "field_alchemist": "이브",
	"rune_artificer": "테오", "crimson_berserker": "레온", "temple_healer": "유나", "battle_medic": "하람",
	"grove_herbalist": "에린", "fortress_guardian": "하준", "iron_vanguard": "칼렌", "greatstaff_mage": "아린",
	"shortwand_elven_mage": "제나", "crossbow_ranger": "세오", "dagger_shadow_scout": "루카", "polearm_lancer": "로웬",
	"shield_bulwark": "바르크",
	# 2026-12-01 새 용병. 이름은 임시(사용자가 정하면 바꾼다).
	"m1_bastard": "루드", "m2_veteran": "가렛", "m3_knight": "세릭", "f2_wanderer": "리아",
	"w2_spark_girl": "피오", "s2_tempest_witch": "모라", "f1_tsundere": "레나", "m1_lighter": "바스",
	"navy_musketeer": "란",  # 2026-12-04 사용자 지정
	"moon_selene": "셀레나",  # 2026-12-06
	"immortal_knight": "발테르", "kardin_blade": "카르딘",  # 2026-12-06 카르딘은 가칭
}
## 캐릭터별 고정 등급(2026-12-01 사용자, Mercs Dev Roster에서 분류). 여기 없는 캐릭터는 예전처럼 그날 굴린 등급.
const LOOK_GRADES := {
	"feather_orbin": "legendary", "eclipse_noxia": "legendary", "banner_harna": "legendary", "shadow_neb": "legendary",
	"m3_knight": "epic", "f2_wanderer": "epic", "m2_veteran": "rare", "m1_bastard": "rare",
	"rustcloak_swordsman": "common", "night_courier": "common", "mountain_warder": "common", "fortress_guardian": "rare",
	"iron_vanguard": "common", "shortwand_elven_mage": "common",
	"greatstaff_mage": "common", "dusk_cartographer": "common", "temple_healer": "common", "battle_medic": "common",
	"m1_lighter": "rare", "mothbound_scholar": "rare", "rune_artificer": "rare",
	"f1_tsundere": "unique", "s2_tempest_witch": "unique", "w2_spark_girl": "unique", "moon_selene": "unique",
	"crossbow_ranger": "rare",
	"navy_musketeer": "legendary", "immortal_knight": "legendary", "kardin_blade": "legendary",
}


## 이 캐릭터가 이 등급으로 나올 수 있는가(고정 등급이 없으면 아무 등급).
static func look_fits_grade(look: String, grade: String) -> bool:
	return not LOOK_GRADES.has(look) or LOOK_GRADES[look] == grade
## 게임마다 다른 후보(2026-11-19): 새 게임 시작 때 정하고 저장에 실린다. 0이면(테스트) 날짜만으로 정해진다.
static var game_seed := 0


static func name_of_look(look: String) -> String:
	if LOOK_NAMES.has(look):
		return str(LOOK_NAMES[look])
	var i := MercSprite3D.LOOKS.find(look)
	return str(NAMES[i % NAMES.size()]) if i >= 0 else look


## 고용한 용병의 등급(id → 등급). 죽어서 로스터에서 빠진 뒤에도 등급을 알기 위해 저장에 싣는다.
static var hired_grades := {}
## 죽은 캐릭터 중 이 등급들은 다시 후보로 나올 수 있다(2026-11-20 사용자: "일반이랑 그 위 단계까지는 나오고 나머지는 안 나오게").
const RETURNING_GRADES := ["common", "rare"]


## 후보에서 뺄 캐릭터(외형):
## - 지금 데리고 있는(살아 있는) 용병의 캐릭터 → 중복 없음
## - 죽은 용병 중 유니크 이상이던 캐릭터 → 다시 안 나옴(일반·레어는 다시 나올 수 있음)
## 고용 기록은 MercSprite3D.assigned_looks(용병 id → 외형, 저장에 실림).
## except_prefix로 시작하는 id(오늘 후보에서 고용한 용병)는 뺀다. 그래야 고용해도 오늘 후보 목록이 바뀌지 않는다.
static func owned_looks(tree: SceneTree, except_prefix := "") -> Dictionary:
	var alive := {}
	var roster := tree.root.get_node_or_null("MercenaryRoster")
	if roster != null:
		for m in roster.get_mercenaries():
			if m.alive:
				alive[String(m.id)] = true
				hired_grades[String(m.id)] = str(m.get_meta("grade", hired_grades.get(String(m.id), "common")))
	var out := {}
	for merc_id in MercSprite3D.assigned_looks:
		if except_prefix != "" and String(merc_id).begins_with(except_prefix):
			continue
		if alive.has(String(merc_id)) or not (str(hired_grades.get(String(merc_id), "common")) in RETURNING_GRADES):
			out[MercSprite3D.assigned_looks[merc_id]] = true
	return out
	for m in roster.get_mercenaries():
		if not m.alive or (except_prefix != "" and String(m.id).begins_with(except_prefix)):
			continue
		out[MercSprite3D.look_for(m.id)] = true
	return out


static func today(tree: SceneTree) -> Array:
	var time := tree.root.get_node("GameTime")
	var day: int = time.get_day_number()
	var level := 1
	for b in tree.get_nodes_in_group("core_buildings_3d"):
		if b.get_core_type() == "tavern":
			level = int(b.get_meta("upgrade_level", 1))
	# 2026-11-18: 마을 규모(서 있는 민가 수) 단계가 오르면 고등급 확률이 오른다.
	var town_tier := TownScale3D.tier(tree)
	var weights: Array = TownScale3D.shift_weights(WEIGHTS.get(level, WEIGHTS[3]), town_tier)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7919 * day + 31 * level + 977 * town_tier + 104729 * game_seed
	# 같은 캐릭터(외형)는 한 번에 한 명만: 이미 데리고 있는 용병과 오늘 다른 후보의 외형은 뺀다.
	var owned := owned_looks(tree, "merc_d%d_" % day)
	var pools := {}
	for c in CLASS_WEIGHTS:
		pools[c] = looks_for_class(c)
	for c in pools:
		pools[c] = pools[c].filter(func(l): return not owned.has(l))
	var out: Array = []
	for i in 2 + level:
		var grade := _roll(rng, weights)
		var merc_class := _roll_class(rng)
		# 2026-12-01: 캐릭터마다 등급이 고정이라, 굴린 등급에 맞는 캐릭터에서 고른다.
		# 뽑은 직업에 맞는 캐릭터가 없으면 같은 등급의 다른 직업에서, 그래도 없으면 남은 아무 캐릭터(그 캐릭터의 등급으로).
		var fits := func(l): return look_fits_grade(l, grade)
		if (pools[merc_class] as Array).filter(fits).is_empty():
			var same: Array = pools.keys().filter(func(c): return not (pools[c] as Array).filter(fits).is_empty())
			var left: Array = pools.keys().filter(func(c): return not (pools[c] as Array).is_empty())
			if same.is_empty() and left.is_empty():
				break
			merc_class = same[rng.randi() % same.size()] if not same.is_empty() else left[rng.randi() % left.size()]
		var pool: Array = pools[merc_class]
		var choices: Array = pool.filter(fits)
		if choices.is_empty():
			choices = pool
		var look: String = choices[rng.randi() % choices.size()]
		pool.erase(look)
		grade = str(LOOK_GRADES.get(look, grade))
		var stats: Array = GRADE_STATS[grade]
		var id := "merc_d%d_%d" % [day, i]
		var traits := TRAITS.born(id, look, merc_class)
		out.append({
			"id": id,
			"name": name_of_look(look),
			"grade": grade,
			"merc_class": merc_class,
			"look": look,
			"max_hp": MercenaryData.class_hp(merc_class, stats[0], RANGED_HP),
			"attack_damage": stats[1],
			"cost": TRAITS.price(stats[2], traits),
			"traits": traits,
		})
	return out


static func _roll_class(rng: RandomNumberGenerator) -> int:
	var total := 0
	for c in CLASS_WEIGHTS:
		total += int(CLASS_WEIGHTS[c])
	var r := rng.randi() % maxi(1, total)
	for c in CLASS_WEIGHTS:
		r -= int(CLASS_WEIGHTS[c])
		if r < 0:
			return c
	return MercenaryData.MercClass.SWORDSMAN


static func _roll(rng: RandomNumberGenerator, weights: Array) -> String:
	var total := 0
	for w in weights:
		total += int(w)
	var r := rng.randi() % maxi(1, total)
	for i in weights.size():
		r -= int(weights[i])
		if r < 0:
			return GRADES[i]
	return "common"


## 후보를 실제 용병 데이터로 만든다(외형 고정).
static func to_mercenary(c: Dictionary) -> MercenaryData:
	var m := MercenaryData.new(String(c.id), String(c.name), int(c.get("merc_class", MercenaryData.MercClass.SWORDSMAN)))
	m.max_hp = int(c.max_hp)
	m.attack_damage = int(c.attack_damage)
	MercSprite3D.assign_look(m.id, String(c.look))
	TRAITS.ensure(m)   # 후보에 적힌 것과 같은 특성(id와 외형으로 정해진다)
	hired_grades[m.id] = str(c.get("grade", "common"))
	return m
