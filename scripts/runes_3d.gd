extends RefCounted
class_name Runes3D

const Combat := preload("res://scripts/rune_combat_3d.gd")
const Config := preload("res://scripts/rune_config_3d.gd")
## 2026-12-23 룬 재기획(D:/game-art/rune-redesign-20261223/REPORT.md). 원소로 된 룬의 이름표 = 원소 글자를 정렬한 것(f 불, w 물, a 바람, e 대지).
## 이름표를 글자로 바로 풀지 말고 elements_of로 묻는다: 원소로 표현되지 않는 특별 룬이 생기면 DEFS에 "elements": ""를 적는다.
## 합성 룬도 재료가 된다. 무엇이 나오는지는 combine 한 곳에서 정한다. 룬에는 레벨이 없다. 끼운 룬끼리 저절로 합쳐지지 않는다.
## 첫 버전 14종 + 공방 2·3레벨의 10종. 수치와 켜고 끄는 스위치는 모두 rune_config_3d.gd에 있고, 설명의 {…}는 그 수치로 채운다(desc_of·skill_of).
const ELEMENTS := {
	"f": {"name": "불", "color": Color("f67530"), "trait": "피해 쪽", "sheet": "fire"},
	"w": {"name": "물", "color": Color("56aaff"), "trait": "방해와 회복 쪽", "sheet": "water"},
	"a": {"name": "바람", "color": Color("74e496"), "trait": "속도와 여러 적 쪽", "sheet": "wind"},
	"e": {"name": "대지", "color": Color("e2ae47"), "trait": "보호와 무게 쪽", "sheet": "earth"},
}
const BASE := ["f", "w", "a", "e"]
## recipe가 없는 룬은 원소 글자를 그대로 합친 것(공방 1레벨). desc = 평타와 저절로, skill = 속성 없는 스킬에 붙었을 때.
const DEFS := {
	"f": {"name": "불", "use": "강적", "color": Color("f67530"), "desc": "맞은 적이 {sec}초 동안 불탄다(1초마다 {dot%})", "skill": "맞은 적 모두 {skill_sec}초 불탄다"},
	"w": {"name": "물", "use": "지원", "color": Color("56aaff"), "desc": "맞은 적이 {sec}초 동안 움직임도 공격도 {slow%} 느려진다", "skill": "맞은 적 모두 느려진다"},
	"a": {"name": "바람", "use": "강적", "color": Color("74e496"), "desc": "평타 {nth}번마다 곧바로 한 번 더 친다({hit%})", "skill": "쓴 뒤 다음 평타가 바로 나간다"},
	"e": {"name": "대지", "use": "버티기", "color": Color("e2ae47"), "desc": "싸우는 동안 {every}초마다 돌 껍질(최대 체력 {shell%})이 생겨 피해를 먼저 받는다", "skill": "돌 껍질이 바로 다시 생긴다"},
	"ff": {"name": "백열", "use": "강적", "color": Color("ffd9a0"), "desc": "같은 적을 {full}번 때리면 하얗게 달아올라 터진다({hit%})", "skill": "맞은 적의 달아오름이 {skill_add}칸 찬다"},
	"ww": {"name": "서리", "use": "강적", "color": Color("a4ecff"), "desc": "같은 적을 {full}번 때리면 {sec}초 얼어붙는다(정예 절반, 보스 4분의 1)", "skill": "맞은 적 모두 한 칸씩 언다"},
	"aa": {"name": "칼바람", "use": "떼", "color": Color("b8f5a0"), "desc": "평타가 뒤로 꿰뚫어 한 줄의 적 {count}명까지 벤다({hit%})", "skill": "바람 칼날이 한 줄 더 나간다"},
	"ee": {"name": "반석", "use": "버티기", "color": Color("b3a184"), "desc": "{after}초 동안 제자리에 서 있으면 받는 피해가 {guard%} 줄고 밀리지 않는다", "skill": "바로 굳고, {anchor}초 동안 움직여도 풀리지 않는다"},
	"fw": {"name": "안개", "use": "버티기", "color": Color("dce4ef"), "desc": "싸우는 동안 {every}초마다 {sec}초씩 몸이 흐려져 공격이 모두 빗나간다", "skill": "자신과 곁 아군 한 명이 흐려진다"},
	"af": {"name": "들불", "use": "떼", "color": Color("ff8438"), "desc": "맞은 적의 불이 곁으로 옮겨 붙는다(1초 {dot%}씩 {sec}초, {count}명까지)", "skill": "맞은 적 모두에게서 불이 번진다(8명까지)"},
	"ef": {"name": "용암", "use": "떼", "color": Color("fd4c2c"), "desc": "{every}초마다 맞은 자리에 용암이 {sec}초 고인다(1초 {dot%})", "skill": "용암이 더 넓게 고인다"},
	"aw": {"name": "물보라", "use": "버티기", "color": Color("65caff"), "desc": "{every}초마다 맞은 적과 곁의 적까지 {count}명을 뒤로 밀친다", "skill": "맞은 적 모두 밀친다"},
	"ew": {"name": "진흙", "use": "지원", "color": Color("b19874"), "desc": "{every}초마다 맞은 적과 곁의 적까지 {count}명이 {sec}초 동안 발이 묶인다", "skill": "맞은 적 모두 {skill_sec}초 묶인다"},
	"ae": {"name": "모래바람", "use": "버티기", "color": Color("e9c772"), "desc": "{every}초마다 맞은 적과 곁의 적까지 {count}명이 {sec}초 동안 눈이 가려 공격이 {blind%} 빗나간다", "skill": "{skill_count}명까지 눈을 가린다"},
	"spring": {"name": "온천", "use": "지원", "color": Color("ffd98c"), "level": 2, "recipe": ["fw", "f", "w"], "elements": "ffww",
		"desc": "싸우는 동안 {every}초마다 곁의 가장 다친 아군 {count}명이 체력 {heal%} 회복", "skill": "바로 한 번 회복시킨다"},
	"volt": {"name": "뇌전", "use": "떼", "color": Color("cf9cff"), "level": 2, "recipe": ["f", "a", "a"], "elements": "aaf",
		"desc": "평타가 곁의 적 {count}명에게 차례로 튄다({hit%}씩)", "skill": "{skill_count}명에게 튄다"},
	"cloud": {"name": "먹구름", "use": "지원", "color": Color("8492ad"), "level": 2, "recipe": ["w", "w", "a"], "elements": "aww",
		"desc": "{every}초마다 맞은 적 위에 구름이 {sec}초 뜬다. 그 아래 적 {count}명의 공격력 {weaken%} 감소", "skill": "{skill_count}명까지 덮는다"},
	"mirage": {"name": "신기루", "use": "버티기", "color": Color("f0d8a8"), "level": 2, "recipe": ["f", "a", "e"], "elements": "aef",
		"desc": "싸우는 동안 {every}초마다 가짜 분신이 {sec}초 서서 가까운 적 {count}명을 끌어간다(보스는 속지 않는다)", "skill": "바로 하나 세운다"},
	"avalanche": {"name": "눈사태", "use": "떼", "color": Color("eaf6ff"), "level": 2, "recipe": ["w", "a", "e"], "elements": "aew",
		"desc": "{every}초마다 눈더미가 앞으로 굴러가 적 {count}명까지 {sec}초 넘어뜨린다", "skill": "바로 한 번 굴린다"},
	"eruption": {"name": "분화", "use": "떼", "color": Color("ff5a2a"), "level": 3, "recipe": ["ef", "fw", "f", "e"], "elements": "eefffw",
		"desc": "{every}초마다 맞은 자리가 솟구쳐 터지고({hit%}) 불덩이 {balls}개가 흩어진다({ball_hit%})", "skill": "바로 한 번 터진다"},
	"storm": {"name": "뇌우", "use": "떼", "color": Color("9d86ff"), "level": 3, "recipe": ["cloud", "volt", "w", "a"], "elements": "aaaafwww",
		"desc": "{every}초마다 비구름이 {sec}초 머문다. 1초마다 안의 적 {count}명에게 번개({hit%})", "skill": "바로 비구름을 부른다"},
	"glass": {"name": "유리", "use": "버티기", "color": Color("bff3f0"), "level": 3, "recipe": ["fw", "volt", "a", "e"], "elements": "aaaeffw",
		"desc": "싸우는 동안 {every}초마다 유리막. 맞으면 깨지며 체력 {shield%}까지 막고, 때린 적과 곁의 {count}명에게 파편({hit%})", "skill": "유리막이 바로 다시 생긴다"},
	"blackbolt": {"name": "흑뢰", "use": "강적", "color": Color("c0304a"), "level": 3, "recipe": ["fw", "ef", "eruption"], "elements": "eeefffffww",
		"desc": "{every}초마다 가까운 적 가운데 체력이 가장 많은 적에게 검은 번개({hit%})", "skill": "바로 한 번 떨어진다"},
	"typhoon": {"name": "태풍", "use": "떼", "color": Color("7fc4c9"), "level": 3, "recipe": ["fw", "storm", "cloud"], "elements": "aaaaaffwwwwww",
		"desc": "{every}초마다 태풍이 {sec}초 선다. 적 {count}명을 가운데로 끌고 1초마다 {dot%}", "skill": "바로 하나 세운다"},
}
## 스킬에 붙는 반응은 가장 많이 든 원소가 정한다. 개수가 같은 룬만 손으로 정했다.
const REACT_TIE := {"fw": "w", "af": "f", "ef": "e", "aw": "a", "ew": "e", "ae": "e", "spring": "w", "mirage": "a", "avalanche": "w"}
## 옛 룬 → 들어 있던 원소(RUNES.md 끝의 표). 새 룬이 없는 구성은 기본 룬으로 나눠 돌려준다.
const LEGACY := {
	"fire": "f", "water": "w", "wind": "a", "earth": "e",
	"steam": "fw", "sandstorm": "ae", "firestorm": "af", "lava": "ef", "squall": "aw", "mud": "ew",
	"tempest": "aefw", "obsidian": "aefw", "downpour": "aefw", "haze": "affw", "geyser": "efww", "ash": "aeff", "swamp": "aeww",
}
## 부대장의 룬이 부대원에게 퍼지는 세기.
const SQUAD_SHARE := 0.5

## 룬 공방
const SMITH_NAME := "룬 공방"
const SMITH_TYPE := "svc_runesmith"
const META_LEVEL := "upgrade_level"
const MAX_LEVEL := 3
const LEVEL_COSTS := {2: {"gold": 80, "stone": 30}, 3: {"gold": 150, "stone": 40, "arcane_dust": 3}}
## 제단 칸은 올린 룬의 개수로 센다(기본 룬이든 합성 룬이든 한 칸). 새 기능을 끄면(Config.on) 2칸만 쓴다. 올린 레벨은 그대로 남는다.
const LEVEL_EFFECTS := {1: "제단 2칸", 2: "제단 3칸", 3: "제단 4칸"}
const LOCK_REASON := "룬 %d개를 합치는 조합이 아직 준비되지 않았습니다"
const NOT_READY := "더 섞이지 않는다. 다른 룬을 올려 보세요"
const RUNE_SOURCE_HINT := "기본 룬은 던전의 정예와 보스에게서 얻습니다. 처음 해 보는 조합은 재료가 들지 않고, 나누면 만들 때 쓴 룬을 모두 돌려받습니다."
const FUSE_COST := {"gold": 60, "runebloom": 2}
const SPLIT_COST := {"gold": 20}

## 룬 재료(2026-12-11, 사용자: "룬 재료는 농사·던전·시장에서"). 이름·수치·가격은 임시값(미확정).
## 룬꽃 = 농장 작물(CropData.PLANTINGS) · 던전 보물 상자, 마력 결정 = 던전 정예·보스.
## 시장 판매 조건은 아직 미정(시장 레벨 또는 마을 규모). 임시로 기존 TownScale3D 마을 규모 단계를 쓴다 — market_block 한 곳만 바꾸면 된다.
const MATERIALS := {
	"runebloom": {"name": "룬꽃", "buy": 15, "sell": 6, "town_tier": 0},
	"mana_crystal": {"name": "마력 결정", "buy": 60, "sell": 20, "town_tier": 1},
}


static func name_of(id: String) -> String:
	return str(DEFS[id].name) + "의 룬" if DEFS.has(id) else str(MATERIALS.get(id, {}).get("name", id))


static func short_name(id: String) -> String:
	return str(DEFS[id].name) if DEFS.has(id) else id


## 자원 id(골드·석재·비전 가루·룬 재료·"rune_<id>") → 보이는 이름.
static func label_of(res_id: String) -> String:
	return {"gold": "골드", "stone": "석재", "arcane_dust": "비전 가루"}.get(res_id, name_of(res_id.trim_prefix("rune_")))


## 비용 한 줄(룬 재료 이름 포함). TownBuilder3D.cost_text와 같은 모양.
static func cost_text(cost: Dictionary) -> String:
	return " · ".join(PackedStringArray(cost.keys().map(func(k): return "%s %d" % [label_of(k), int(cost[k])])))


## 시장에서 이 룬 재료를 지금 팔 수 있는지("" = 판다). 룬 재료가 아니면 늘 "".
static func market_block(tree: SceneTree, id: String) -> String:
	if not MATERIALS.has(id):
		return ""
	var need := int(MATERIALS[id].town_tier)
	return "" if TownScale3D.tier(tree) >= need else "마을 규모 '%s'부터 판매" % TownScale3D.tier_name(need)


## 시장 가격표에 더할 룬 재료 가격 {id: {buy, sell}}.
static func market_prices() -> Dictionary:
	var out := {}
	for id in MATERIALS:
		out[id] = {"buy": int(MATERIALS[id].buy), "sell": int(MATERIALS[id].sell)}
	return out


static func desc_of(id: String) -> String:
	return Config.fill(DEFS[id].desc, Config.RUNES[id])


static func skill_of(id: String) -> String:
	return Config.fill(DEFS[id].skill, Config.RUNES[id])


## 지금 쓰는 룬인가. 새 기능을 끄면 새 룬 10종은 보관만 된다(잃지 않는다).
static func is_live(id: String) -> bool:
	return is_rune(id) and (Config.on or not DEFS[id].has("recipe"))


static func live_ids() -> Array:
	return DEFS.keys().filter(is_live)


## 이 룬이 스킬에 붙을 때의 원소.
static func react_of(id: String) -> String:
	if REACT_TIE.has(id):
		return REACT_TIE[id]
	var counts := BASE.map(func(c): return elements_of(id).count(c))
	return BASE[counts.find(counts.max())]


static func color_of(id: String) -> Color:
	return DEFS.get(id, {}).get("color", Color.WHITE)


static func is_rune(id: String) -> bool:
	return DEFS.has(id)


static func res_key(id: String) -> String:
	return "rune_" + id


# ── 장착 ─────────────────────────────────────────────────────

static func equipped(m: MercenaryData) -> Array:
	if m == null:
		return []
	var raw := str(m.get_meta("runes", ""))
	if raw == "":
		return []
	return Array(raw.split(",", false)).filter(func(r): return is_rune(r))


static func _store(m: MercenaryData, runes: Array) -> void:
	m.set_meta("runes", ",".join(PackedStringArray(runes)))


## 슬롯 수: 부대장 1칸, 정예 2칸(에픽·레전더리 3칸).
static func slot_count(m: MercenaryData, is_leader: bool) -> int:
	if m == null:
		return 0
	if is_leader:
		return 1
	var grade := str(m.get_meta("grade", "common"))
	return 3 if grade in ["epic", "legendary"] else 2


static func equip_block(tree: SceneTree, m: MercenaryData, id: String, is_leader: bool) -> String:
	if m == null or not is_live(id):
		return "룬 없음"
	var res := tree.root.get_node_or_null("VillageResources")
	if res == null or res.get_amount(res_key(id)) <= 0:
		return "가진 룬이 없습니다"
	if equipped(m).size() >= slot_count(m, is_leader):
		return "슬롯이 가득 찼습니다"
	if equipped(m).has(id):
		return "같은 룬은 하나만 켜집니다"
	return ""


## 보관함에서 꺼내 낀다.
static func equip(tree: SceneTree, m: MercenaryData, id: String, is_leader: bool) -> Dictionary:
	var block := equip_block(tree, m, id, is_leader)
	if block != "":
		return {"ok": false, "reason": block}
	var res := tree.root.get_node("VillageResources")
	var list := equipped(m)
	list.append(id)
	if not res.apply_transaction({res_key(id): 1}, {}, "", _write_slots.bind(m, list, leader_slot(m))).ok:
		return {"ok": false, "reason": "장착 실패"}
	_refresh_actor(tree, m)
	return {"ok": true}


## 슬롯 index의 룬을 빼서 보관함으로 돌려준다.
static func _write_slots(m: MercenaryData, list: Array, slot: int) -> bool:
	_store(m, list)
	m.set_meta("leader_rune", slot)
	return true


static func unequip(tree: SceneTree, m: MercenaryData, index: int) -> bool:
	var list := equipped(m)
	if index < 0 or index >= list.size():
		return false
	var id: String = list[index]
	list.remove_at(index)
	var slot := leader_slot(m)
	slot = 0 if slot == index else (slot - 1 if slot > index else slot)
	if not tree.root.get_node("VillageResources").apply_transaction({}, {res_key(id): 1}, "", _write_slots.bind(m, list, slot)).ok:
		return false
	_refresh_actor(tree, m)
	return true


## 죽은 용병의 룬을 떼어 낸다(망령이 가져간다). 떼어 낸 목록을 돌려준다.
static func strip(m: MercenaryData) -> Array:
	var list := equipped(m)
	if m != null:
		m.remove_meta("runes")
	return list


static func _refresh_actor(tree: SceneTree, m: MercenaryData) -> void:
	for a in tree.get_nodes_in_group("mercenaries_3d"):
		if is_instance_valid(a) and a.get("merc_data") == m and a.has_method("refresh_runes"):
			a.refresh_runes()
	var squads := tree.get_first_node_in_group("squad_roster_3d")
	if squads != null and squads.has_method("refresh_squad_runes"):
		squads.refresh_squad_runes()


# ── 작동하는 룬 ───────────────────────────────────────────────

static func active(tree: SceneTree, m: MercenaryData) -> Array:
	var list := equipped(m)
	if list.is_empty():
		return []
	var squads := tree.get_first_node_in_group("squad_roster_3d")
	if squads != null and squads.has_method("role_of") and squads.role_of(m.id) == "leader":
		return [list[leader_slot(m)]].filter(is_live)
	return unique(list.filter(is_live)).slice(0, slot_count(m, false))


## 스킬에 붙는 룬 = 켜진 첫 룬("" = 없음).
static func skill_rune(tree: SceneTree, m: MercenaryData) -> String:
	var list := active(tree, m)
	return "" if list.is_empty() else str(list[0])


## 정예: 이 룬을 첫 칸(스킬 칸)으로 옮긴다. 부대장은 켠 룬(select_leader)이 곧 스킬 칸이다.
static func to_front(tree: SceneTree, m: MercenaryData, index: int) -> bool:
	var list := equipped(m)
	if index <= 0 or index >= list.size():
		return false
	list.push_front(list.pop_at(index))
	_store(m, list)
	_refresh_actor(tree, m)
	return true


## 같은 룬은 한 용병에게 하나만 켜진다.
static func unique(list: Array) -> Array:
	var out: Array = []
	for id in list:
		if not out.has(id):
			out.append(id)
	return out


static func leader_slot(m: MercenaryData) -> int:
	var slot := int(m.get_meta("leader_rune", 0))
	return slot if slot >= 0 and slot < equipped(m).size() else 0


static func select_leader(tree: SceneTree, m: MercenaryData, slot: int) -> bool:
	var squads := tree.get_first_node_in_group("squad_roster_3d")
	var time := tree.root.get_node("GameTime")
	if time.get_phase() != time.Phase.DAY or squads == null or squads.role_of(m.id) != "leader":
		return false
	if slot < 0 or slot >= equipped(m).size():
		return false
	m.set_meta("leader_rune", slot)
	_refresh_actor(tree, m)
	return true


static func effects_for(list: Array, power := 1.0) -> Dictionary:
	var fx := {}
	for id in list:
		fx[id] = power
	return fx


## 반응 이름: "번개 + 물".
static func reaction_name(key: String) -> String:
	var pair := key.split("+")
	return "%s + %s" % [ElementSkills3D.ELEMENT_NAMES[pair[0]], ELEMENTS[pair[1]].name]


## 용병 창: 스킬 칸 룬이 이 용병의 스킬(치료사는 치료)에 하는 일. 룬이 없거나 새 기능이 꺼져 있으면 "".
static func skill_line(tree: SceneTree, m: MercenaryData) -> String:
	var id := skill_rune(tree, m)
	if id == "" or not Config.on:
		return ""
	var letter := react_of(id)
	if m.merc_class == MercenaryData.MercClass.HEALER:
		return "치료: %s · %s" % [ELEMENTS[letter].name, Config.fill(Config.HEALING[letter].text, Config.HEALING[letter])]
	var kinds := unique(ElementSkills3D.unlocked(m).filter(func(s): return not s.def.get("kind", "") in ["passive", "trigger"]).map(func(s): return str(s.def.get("element", ""))))
	if kinds.is_empty():   # 아직 열린 스킬이 없으면 타고난 속성으로 미리 알려 준다
		kinds = [str(ElementSkills3D.element_of_look(MercSprite3D.look_for(m.id)))]
	var lines: Array = []
	for element in kinds:
		var key := "%s+%s" % [element, letter]
		if Config.REACTIONS.has(key):
			lines.append("스킬: %s · %s" % [reaction_name(key), Config.fill(Config.REACTIONS[key].text, Config.REACTIONS[key])])
	if lines.size() < kinds.size():
		lines.append("스킬: %s · %s" % [name_of(id), skill_of(id)])
	return "\n".join(PackedStringArray(lines))


static func describe(list: Array) -> String:
	return "\n".join(PackedStringArray(list.map(func(id): return "%s · %s\n스킬 · %s" % [name_of(id), desc_of(id), skill_of(id)])))


## 룬에 든 원소 글자들. 원소로 표현되지 않는 룬이면 빈 배열.
static func elements_of(id: String) -> Array:
	return Array(str(DEFS[id].get("elements", id)).split("", false)) if is_rune(id) else []


## 룬에 이 원소가 들어 있는가(룬 원소를 보는 스킬이 쓴다).
static func has_element(id: String, element: String) -> bool:
	return elements_of(id).has(element)


static func _near(tree: SceneTree, group: String, origin: Vector3, radius: float, skip: Node, limit: int) -> Array:
	var out: Array = []
	for e in tree.get_nodes_in_group(group):
		if e == skip or not is_instance_valid(e) or e.is_queued_for_deletion() or e.get("alive") == false:
			continue
		if WorldCoords3D.distance_xz(e.global_position, origin) <= radius:
			out.append(e)
	out.sort_custom(func(a, b): return WorldCoords3D.distance_xz(a.global_position, origin) < WorldCoords3D.distance_xz(b.global_position, origin))
	return out.slice(0, limit)


## 화상: 대상에 붙는 작은 타이머 노드가 1초마다 피해를 준다(새로 걸리면 더 센 쪽·긴 쪽으로 갱신).
static func burn(target: Node, per_second: int, seconds: float) -> void:
	if not target.has_method("take_damage"):
		return
	var node: Node = target.get_node_or_null("RuneBurn")
	if node != null and node.is_queued_for_deletion():
		node.name = "ExpiredRuneBurn"
		node = null
	if node == null:
		node = preload("res://scripts/rune_burn_3d.gd").new()
		node.name = "RuneBurn"
		target.add_child(node)
	node.refresh(per_second, seconds)


# ── 룬 공방 ──────────────────────────────────────────────────

static func find_smith(tree: SceneTree) -> Node3D:
	if tree == null:
		return null
	for node in tree.get_nodes_in_group("service_buildings_3d"):
		if is_instance_valid(node) and str(node.get_meta("service_type", "")) == SMITH_TYPE:
			return node
	return null


static func is_smith(node: Variant) -> bool:
	# 건물 앞 간판도 같은 service_type 메타를 달고 있다. 간판까지 세면 저장할 때 레벨이 1로 덮인다.
	return is_instance_valid(node) and node is Node and node.is_in_group("service_buildings_3d") and str((node as Node).get_meta("service_type", "")) == SMITH_TYPE


static func smith_level(tree: SceneTree) -> int:
	var s := find_smith(tree)
	return int(s.get_meta(META_LEVEL, 1)) if s != null else 1


static func _cost_block(tree: SceneTree, cost: Dictionary) -> String:
	var res := tree.root.get_node_or_null("VillageResources")
	for k in cost:
		if res == null or res.get_amount(k) < int(cost[k]):
			return "%s 부족" % name_of(k) if MATERIALS.has(k) else "재료 부족"
	return ""


static func _smith_block(tree: SceneTree) -> String:
	var s := find_smith(tree)
	if s == null:
		return "룬 공방이 없습니다"
	if SiegeTarget3D.is_destroyed(s):
		return "먼저 고치세요"
	return ""


static func craft_id() -> String:
	return "rune:%d:%d" % [Time.get_ticks_usec(), Engine.get_process_frames()]


## 이 룬을 만드는 조합식. 나누면 이 재료가 그대로 나온다.
static func recipe_of(id: String) -> Array:
	return DEFS[id].get("recipe", elements_of(id))


## 제단에 올린 룬들 → {"id": 나올 룬, "left": 돌려받는 기본 룬들, "opened": 풀리는 큰 룬들}. 더 섞이지 않으면 {}.
## 결과 규칙은 여기 한 곳에만 있다(SPEC 2-1): 조합식이 있으면 그 룬. 없으면 든 원소의 비율이 가장 닮은 룬이고 남는 원소는 기본 룬으로 돌아온다.
## 올린 룬과 같은 룬, 올린 개수로 열리지 않는 레벨, 원소가 모자란 룬은 빠진다. 같은 룬끼리만 올린 조합은 조합식이 있을 때만 합쳐진다.
static func mix(parts: Array) -> Dictionary:
	var sorted := parts.duplicate()
	sorted.sort()
	for id in live_ids():
		var recipe := recipe_of(id).duplicate()
		recipe.sort()
		if recipe.size() > 1 and recipe == sorted:
			return {"id": id, "left": [], "opened": []}
	if not Config.on or parts.size() < 2 or unique(parts).size() == 1 or not parts.all(is_live):
		return {}
	var have: Array = []
	for part in parts:
		have.append_array(elements_of(part))
	var best := ""
	var best_far := 0
	for id in live_ids():
		var inside := elements_of(id)
		if inside.size() < 2 or int(DEFS[id].get("level", 1)) >= parts.size() or parts.has(id) or BASE.any(func(c): return inside.count(c) > have.count(c)):
			continue
		var far := 0   # 비율 차이의 합 × 두 원소 수. 분수를 만들지 않아 어긋나지 않는다.
		for c in BASE:
			far += absi(inside.count(c) * have.size() - have.count(c) * inside.size())
		var size := elements_of(best).size() if best != "" else 0
		# 더 닮은 룬, 같으면 원소를 더 많이 담는 룬, 그것도 같으면 표에서 앞선 룬.
		if best == "" or far * size < best_far * inside.size() or (far * size == best_far * inside.size() and inside.size() > size):
			best = id
			best_far = far
	if best == "":
		return {}
	var left := have
	for c in elements_of(best):
		left.erase(c)
	return {"id": best, "left": left, "opened": unique(parts.filter(func(p): return elements_of(p).size() > elements_of(best).size()))}


static func combine(parts: Array) -> String:
	return mix(parts).get("id", "")


## 지금 제단에 올릴 수 있는 룬 수.
static func altar_slots(tree: SceneTree) -> int:
	return mini(smith_level(tree), ready_level()) + 1


static func ready_level() -> int:
	return MAX_LEVEL if Config.on else 1


## 처음 만들어 보는 조합인가.
static func is_known(tree: SceneTree, id: String) -> bool:
	var res := tree.root.get_node_or_null("VillageResources")
	return id in BASE or (res != null and res.get_amount("rune_known_" + id) > 0)


## 도감 쪽: 가장 많이 든 원소. 고르게 들었거나 원소가 없으면 균형("=").
static func page_of(id: String) -> String:
	var counts := BASE.map(func(c): return elements_of(id).count(c))
	var most: int = counts.max()
	return BASE[counts.find(most)] if counts.count(most) == 1 else "="


## 모르는 조합에 보여 줄 성격 한 줄.
static func hint(id: String) -> String:
	var page := page_of(id)
	if page == "=":
		return "원소가 고르다 · 뜻밖의 것"
	var e: Dictionary = ELEMENTS[page]
	return "%s %s · %s" % [e.name, "원소만 들었다" if unique(elements_of(id)).size() == 1 else "원소가 가장 많다", e.trait]


## 조합식이 아닌 조합을 해 본 적이 있다는 표시. 안에 룬 이름표를 정렬해 적는다.
const MIX_KEY := "rune_mix_"


static func mix_key(parts: Array) -> String:
	var sorted := parts.duplicate()
	sorted.sort()
	return MIX_KEY + "+".join(PackedStringArray(sorted))


static func is_recipe(parts: Array) -> bool:
	var made := combine(parts)
	return made != "" and mix_key(recipe_of(made)) == mix_key(parts)


## 해 본 조합인가(이름까지 미리 보여 준다).
static func is_seen(tree: SceneTree, parts: Array) -> bool:
	if is_recipe(parts):
		return is_known(tree, combine(parts))
	return tree.root.get_node("VillageResources").get_amount(mix_key(parts)) > 0


## 도감: 이 룬이 나온, 조합식 말고 직접 찾은 조합들.
static func found_mixes(tree: SceneTree, id: String) -> Array:
	var out: Array = []
	for key in tree.root.get_node("VillageResources")._amounts:
		if str(key).begins_with(MIX_KEY):
			var parts := Array(str(key).trim_prefix(MIX_KEY).split("+"))
			if combine(parts) == id:
				out.append(parts)
	return out


static func fuse_cost(tree: SceneTree, parts: Array) -> Dictionary:
	return FUSE_COST if is_seen(tree, parts) else {}


## 합칠 수 없는 이유("" = 합칠 수 있다). check_stock을 끄면 룬과 재료가 있는지는 보지 않는다(거래가 확인한다).
static func fuse_block(tree: SceneTree, parts: Array, check_stock := true) -> String:
	if parts.size() < 2 or not parts.all(func(id): return is_rune(id)):
		return "룬을 둘 이상 올리세요"
	var b := _smith_block(tree)
	if b != "":
		return b
	if parts.size() > altar_slots(tree):
		return "칸이 모자랍니다"
	var id := combine(parts)
	if id == "":
		return NOT_READY
	if not check_stock:
		return ""
	for part in unique(parts):
		if tree.root.get_node("VillageResources").get_amount(res_key(part)) < parts.count(part):
			return "%s이 모자랍니다" % name_of(part)
	return _cost_block(tree, fuse_cost(tree, parts))


## 합친다. 만든 룬의 이름표를 돌려준다(못 만들면 ""). request가 같으면 두 번 처리하지 않는다.
static func fuse(tree: SceneTree, parts: Array, request := "") -> String:
	if fuse_block(tree, parts, false) != "":
		return ""
	var made := mix(parts)
	var id: String = made.id
	var cost := fuse_cost(tree, parts).duplicate()
	for part in parts:
		cost[res_key(part)] = int(cost.get(res_key(part), 0)) + 1
	var grants := _count_runes([id] + made.left)
	if not is_known(tree, id):
		grants["rune_known_" + id] = 1
	if not is_recipe(parts) and not is_seen(tree, parts):
		grants[mix_key(parts)] = 1
	return id if tree.root.get_node("VillageResources").apply_transaction(cost, grants, request).ok else ""


static func split_block(tree: SceneTree, id: String) -> String:
	if not is_live(id) or recipe_of(id).size() < 2:
		return "나눌 수 없는 룬"
	var b := _smith_block(tree)
	if b != "":
		return b
	if tree.root.get_node("VillageResources").get_amount(res_key(id)) <= 0:
		return "%s이 모자랍니다" % name_of(id)
	return _cost_block(tree, SPLIT_COST)


## 룬을 조합식의 재료로 되돌린다.
static func split(tree: SceneTree, id: String, request := "") -> bool:
	if split_block(tree, id) != "":
		return false
	return tree.root.get_node("VillageResources").apply_transaction(SPLIT_COST.merged({res_key(id): 1}), _count_runes(recipe_of(id)), request).ok


static func _count_runes(ids: Array) -> Dictionary:
	var out := {}
	for id in ids:
		out[res_key(id)] = int(out.get(res_key(id), 0)) + 1
	return out


static func next_cost(tree: SceneTree) -> Dictionary:
	return LEVEL_COSTS.get(smith_level(tree) + 1, {})


static func upgrade_block(tree: SceneTree) -> String:
	if smith_level(tree) >= MAX_LEVEL:
		return "최고 레벨"
	if smith_level(tree) >= ready_level():
		return LOCK_REASON % (smith_level(tree) + 2)
	var b := _smith_block(tree)
	return b if b != "" else _cost_block(tree, next_cost(tree))


static func upgrade(tree: SceneTree) -> bool:
	if upgrade_block(tree) != "":
		return false
	if not tree.root.get_node("VillageResources").apply_transaction(next_cost(tree), {}).ok:
		return false
	var s := find_smith(tree)
	s.set_meta(META_LEVEL, smith_level(tree) + 1)
	return true


## 보관 중인 룬 {id: 개수}(0개는 뺀다).
static func stock(tree: SceneTree) -> Dictionary:
	var out := {}
	var res := tree.root.get_node_or_null("VillageResources")
	if res == null:
		return out
	for id in live_ids():
		var n: int = res.get_amount(res_key(id))
		if n > 0:
			out[id] = n
	return out


# ── 옛 저장 바꾸기 ────────────────────────────────────────────

## 옛 룬 하나 → 새 룬들. 같은 구성의 새 룬이 있으면 그것 하나, 없으면 기본 룬으로 나눈다. 새 이름표는 그대로.
static func from_legacy(id: String) -> Array:
	if not LEGACY.has(id):
		return [id]
	return [LEGACY[id]] if is_rune(LEGACY[id]) else Array(str(LEGACY[id]).split(""))


## 저장 데이터(SaveGame3D)의 옛 룬을 새 이름표로 바꾼다: 보관함, 도감, 용병이 낀 룬, 돌아오지 않은 망령의 룬.
## 이미 바뀐 저장에는 아무 일도 하지 않는다. {"changed": 바뀐 것이 있는가, "split": 기본 룬으로 나뉜 룬 수}를 돌려준다.
static func migrate_save(data: Dictionary) -> Dictionary:
	var done := {"changed": false, "split": 0}
	var res: Dictionary = data.get("resources", {})
	var add := func(id: String, n: int) -> void: res[res_key(id)] = int(res.get(res_key(id), 0)) + n
	var convert := func(list: Array) -> Array:   # 옛 룬마다 새 룬들
		return list.map(func(old):
			var now := from_legacy(old)
			done.changed = done.changed or LEGACY.has(old)
			done.split += 1 if now.size() > 1 else 0
			for id in now:
				if is_rune(id) and not id in BASE:
					res["rune_known_" + id] = 1   # 가진 룬은 도감에도 있다
			return now)
	for old in LEGACY:
		var known := "rune_known_" + str(old)
		if int(res.get(known, 0)) > 0 and is_rune(LEGACY[old]):
			res["rune_known_" + str(LEGACY[old])] = 1
		done.changed = done.changed or res.has(known)
		res.erase(known)
		var n := int(res.get(res_key(old), 0))
		res.erase(res_key(old))
		if n > 0:
			for id in convert.call([old])[0]:
				add.call(id, n)
			done.split += (n - 1) if not is_rune(LEGACY[old]) else 0
	for entry in data.get("mercs", []):
		var meta: Dictionary = entry.get("__meta", {})
		var list := Array(str(meta.get("runes", "")).split(",", false))
		if not list.any(func(id): return LEGACY.has(id)):
			continue
		var chosen := int(meta.get("leader_rune", 0))
		var kept: Array = []
		meta["leader_rune"] = 0
		var now: Array = convert.call(list)
		for i in now.size():
			if now[i].size() == 1:
				if i == chosen:
					meta["leader_rune"] = kept.size()
				kept.append(now[i][0])
			else:   # 나뉜 룬은 칸에 다 들어가지 않으므로 보관함으로 뺀다
				for id in now[i]:
					add.call(id, 1)
		meta["runes"] = ",".join(PackedStringArray(kept))
	for record in data.get("ledger", {}).get("records", []):
		var meta: Dictionary = record.get("metadata", {})
		for key in ["runes", "active_runes"]:
			var list := Array(str(meta.get(key, "")).split(",", false))
			if not list.any(func(id): return LEGACY.has(id)):
				continue
			var flat: Array = []
			var before: int = done.split
			for now in convert.call(list):
				flat.append_array(now)
			done.split = before   # 망령이 들고 있는 룬은 보관함으로 나뉘어 들어온 것이 아니다
			# 망령은 모두 가지고 오되 켜진 룬은 용병 칸 수(3)까지.
			meta[key] = ",".join(PackedStringArray(unique(flat).slice(0, 3) if key == "active_runes" else flat))
	return done
