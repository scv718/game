extends RefCounted
class_name Runes3D

const Combat := preload("res://scripts/rune_combat_3d.gd")
const BASE := ["fire", "water", "wind", "earth"]
const FUSED := ["steam", "sandstorm", "firestorm", "lava", "squall", "mud", "haze", "geyser", "ash", "swamp", "tempest", "obsidian", "downpour"]
const DEFS := {
	"fire": {"name": "불의 룬", "color": Color("f67530"), "desc": "평타 화상 25%씩 3초", "skill": "첫 적중 화상 12.5%씩 3초"},
	"water": {"name": "물의 룬", "color": Color("56aaff"), "desc": "이동 −30% 2초", "skill": "이동 −15% 2초"},
	"wind": {"name": "바람의 룬", "color": Color("74e496"), "desc": "공격 간격 -20% · 이동 +15%", "skill": "돌진·도약 +10% 또는 다음 평타 대기 −10%"},
	"earth": {"name": "대지의 룬", "color": Color("e2ae47"), "desc": "받는 피해 −20%", "skill": "방어막 +15% 또는 최대 HP 4% 보호 3초"},
	"steam": {"name": "수증기의 룬", "color": Color("dce4ef"), "desc": "직접 공격 회피 25%", "skill": "적중 후 2초간 회피 +10%p"},
	"sandstorm": {"name": "모래폭풍의 룬", "color": Color("e9c772"), "desc": "주변 35% 피해·둔화", "skill": "주변 3명 25% 피해·둔화"},
	"firestorm": {"name": "불꽃 돌풍의 룬", "color": Color("ff8438"), "desc": "주변 1명까지 화상 12.5%씩 2초", "skill": "주변 2명까지 화상"},
	"lava": {"name": "용암의 룬", "color": Color("fd4c2c"), "desc": "반경 2.5 용암 12%씩 3초", "skill": "반경 3 용암"},
	"squall": {"name": "비바람의 룬", "color": Color("65caff"), "desc": "주변 2명까지 이동 −25% 2초", "skill": "이동 −30%·공격 속도 −10%"},
	"mud": {"name": "진흙의 룬", "color": Color("b19874"), "desc": "이동 −20%·다음 직접타 +15%", "skill": "주변 1명까지 표식"},
	"haze": {"name": "열안개의 룬", "color": Color("ffaf95"), "desc": "회피 15%·회피 후 4초 내 다음 공격 화상 15%씩 2초", "skill": "충전 화상 반경 4"},
	"geyser": {"name": "열수의 룬", "color": Color("55efed"), "desc": "열수 10%씩 3초·이동 −20%", "skill": "첫 틱 공격 속도 −15%"},
	"ash": {"name": "화산재의 룬", "color": Color("b799a2"), "desc": "주변 2명 25% 피해·공격력 −15%", "skill": "주변 3명 30% 피해·공격력 −15%"},
	"swamp": {"name": "늪의 룬", "color": Color("78ab68"), "desc": "주변 2명까지 둔화 30%·다음 직접타 +10%", "skill": "반경 4·표식 3초"},
	"tempest": {"name": "폭풍의 룬", "color": Color("bc91ff"), "desc": "회피 20%·주변 2명 50% 연쇄·회피 후 4초 내 연쇄 둔화", "skill": "35% 연쇄·충전 소모 시 이동 −20%"},
	"obsidian": {"name": "흑요석의 룬", "color": Color("9585bf"), "desc": "피격 후 HP 8% 보호 3초·다음 타격 25% 추가", "skill": "방어막 생성 시에도 발동·적중으로 소모"},
	"downpour": {"name": "열비의 룬", "color": Color("e775a5"), "desc": "열비 10%씩 3초·이동 −25%", "skill": "첫 틱 주변 2명 20% 추가"},
}
const REACTIONS := [
	["fire", "water", "steam"],
	["wind", "earth", "sandstorm"],
	["fire", "wind", "firestorm"],
	["fire", "earth", "lava"],
	["water", "wind", "squall"],
	["water", "earth", "mud"],
]
const UPPER := [
	["steam", "sandstorm", "tempest"],
	["firestorm", "mud", "obsidian"],
	["lava", "squall", "downpour"],
	["steam", "firestorm", "haze"],
	["steam", "squall", "haze"],
	["firestorm", "squall", "haze"],
	["steam", "lava", "geyser"],
	["steam", "mud", "geyser"],
	["lava", "mud", "geyser"],
	["firestorm", "lava", "ash"],
	["firestorm", "sandstorm", "ash"],
	["lava", "sandstorm", "ash"],
	["squall", "mud", "swamp"],
	["squall", "sandstorm", "swamp"],
	["mud", "sandstorm", "swamp"],
]

const BURN_RATIO := 0.25
const BURN_SECONDS := 3.0
const SLOW_FACTOR := 0.7
const SLOW_SECONDS := 2.0
const WIND_INTERVAL := 0.2
const WIND_MOVE := 0.15
const EARTH_GUARD := 0.2
const STEAM_EVADE := 0.25
const SAND_SPLASH := 0.35
const SAND_RADIUS := 3.0
const TEMPEST_CHAIN := 0.5
const TEMPEST_TARGETS := 2
const TEMPEST_RADIUS := 5.0
const TEMPEST_EVADE := 0.2
## 부대장의 룬이 부대원에게 퍼지는 세기.
const SQUAD_SHARE := 0.5

## 룬 공방
const SMITH_NAME := "룬 공방"
const SMITH_TYPE := "svc_runesmith"
const META_LEVEL := "upgrade_level"
const MAX_LEVEL := 3
const LEVEL_COSTS := {2: {"gold": 80, "stone": 30}, 3: {"gold": 150, "stone": 40, "arcane_dust": 3}}
const LEVEL_EFFECTS := {1: "룬 새기기(재료로 기본 룬)", 2: "룬 합성(도감에 오른 반응 → 룬 하나)", 3: "상위 합성 7종 · 조합식 15개"}
const CARVE_COST := {"gold": 40, "stone": 15, "arcane_dust": 1}
const FUSE_COST := {"gold": 60, "runebloom": 2}
const TRI_COST := {"gold": 90, "runebloom": 2, "mana_crystal": 1}
const UPPER_COST := {"gold": 120, "arcane_dust": 2, "mana_crystal": 1}

## 룬 재료(2026-12-11, 사용자: "룬 재료는 농사·던전·시장에서"). 이름·수치·가격은 임시값(미확정).
## 룬꽃 = 농장 작물(CropData.PLANTINGS) · 던전 보물 상자, 마력 결정 = 던전 정예·보스.
## 시장 판매 조건은 아직 미정(시장 레벨 또는 마을 규모). 임시로 기존 TownScale3D 마을 규모 단계를 쓴다 — market_block 한 곳만 바꾸면 된다.
const MATERIALS := {
	"runebloom": {"name": "룬꽃", "buy": 15, "sell": 6, "town_tier": 0},
	"mana_crystal": {"name": "마력 결정", "buy": 60, "sell": 20, "town_tier": 1},
}


static func name_of(id: String) -> String:
	return str(DEFS.get(id, MATERIALS.get(id, {})).get("name", id))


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
	if m == null or not is_rune(id):
		return "룬 없음"
	var res := tree.root.get_node_or_null("VillageResources")
	if res == null or res.get_amount(res_key(id)) <= 0:
		return "가진 룬이 없습니다"
	if equipped(m).size() >= slot_count(m, is_leader):
		return "슬롯이 가득 찼습니다"
	return ""


## 보관함에서 꺼내 낀다. 반응을 처음 일으키면 도감에 올리고 그 반응 id를 돌려준다(없으면 "").
static func equip(tree: SceneTree, m: MercenaryData, id: String, is_leader: bool) -> Dictionary:
	var block := equip_block(tree, m, id, is_leader)
	if block != "":
		return {"ok": false, "reason": block}
	var res := tree.root.get_node("VillageResources")
	var list := equipped(m)
	list.append(id)
	var discovered := ""
	var grants := {}
	for r in resolve(list).reactions:
		if not is_known(tree, r):
			grants["rune_known_" + r] = 1
			discovered = r
	if not res.apply_transaction({res_key(id): 1}, grants, "", _write_slots.bind(m, list, leader_slot(m))).ok:
		return {"ok": false, "reason": "장착 실패"}
	_refresh_actor(tree, m)
	return {"ok": true, "discovered": discovered}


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


# ── 반응 ─────────────────────────────────────────────────────

## 장착 목록 → 실제로 작동하는 룬(상반 반응 적용) + 일어난 반응.
static func resolve(list: Array) -> Dictionary:
	var left := list.duplicate()
	var reactions: Array = []
	var pairs: Array = []
	for rx in REACTIONS:
		while left.has(rx[0]) and left.has(rx[1]):
			var a := left.find(rx[0])
			var b := left.find(rx[1])
			pairs.append([a, b, rx[2]])
			left[a] = null
			left[b] = null
			reactions.append(rx[2])
	return {"active": left.filter(func(id): return id != null) + reactions, "reactions": reactions, "pairs": pairs}


static func active(tree: SceneTree, m: MercenaryData) -> Array:
	var list := equipped(m)
	if list.is_empty():
		return []
	var squads := tree.get_first_node_in_group("squad_roster_3d")
	if squads != null and squads.has_method("role_of") and squads.role_of(m.id) == "leader":
		return [list[leader_slot(m)]]
	return list.slice(0, slot_count(m, false))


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


static func preview(tree: SceneTree, list: Array, id: String) -> String:
	for pair in resolve(list + [id]).pairs:
		if list.size() == pair[0] or list.size() == pair[1]:
			return "두 기본 효과 대체 · " + describe([pair[2]]) if is_known(tree, pair[2]) else "장착하면 새 반응을 발견합니다"
	return describe([id])


static func effects_for(list: Array, power := 1.0) -> Dictionary:
	var fx := {}
	for id in resolve(list).active:
		fx[id] = float(fx.get(id, 0.0)) + power
	return fx


static func is_known(tree: SceneTree, reaction: String) -> bool:
	var res := tree.root.get_node_or_null("VillageResources")
	return res != null and res.get_amount("rune_known_" + reaction) > 0


static func known_reactions(tree: SceneTree) -> Array:
	return REACTIONS.map(func(rx): return rx[2]).filter(func(r): return is_known(tree, r))


static func describe(list: Array) -> String:
	var r := resolve(list)
	var parts: Array = []
	for id in r.active:
		parts.append("%s · %s\n스킬 · %s" % [name_of(id), DEFS[id].desc, DEFS[id].skill])
	return "\n".join(PackedStringArray(parts))


# ── 전투 효과(공격하는 쪽 / 맞는 쪽) ───────────────────────────

## 공격자의 룬 효과를 맞은 적에게 건다. attacker: 효과를 가진 Node3D, damage: 이번 타격 피해.
static func on_hit(fx: Dictionary, attacker: Node3D, target: Node, damage: int) -> void:
	if fx.is_empty() or not is_instance_valid(target) or not (target is Node3D):
		return
	Combat.trigger(attacker, target, damage, fx)


static func evade_chance(fx: Dictionary) -> float:
	return minf(0.6, 0.15 * float(fx.get("haze", 0.0)) + STEAM_EVADE * float(fx.get("steam", 0.0)) + TEMPEST_EVADE * float(fx.get("tempest", 0.0)))


## 맞는 쪽: 받는 피해 배율(대지).
static func guard_multiplier(fx: Dictionary) -> float:
	return maxf(0.4, 1.0 - EARTH_GUARD * float(fx.get("earth", 0.0)))


static func interval_multiplier(fx: Dictionary) -> float:
	return maxf(0.5, 1.0 - WIND_INTERVAL * float(fx.get("wind", 0.0)))


static func move_multiplier(fx: Dictionary) -> float:
	return 1.0 + WIND_MOVE * float(fx.get("wind", 0.0))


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
	return is_instance_valid(node) and node is Node and str((node as Node).get_meta("service_type", "")) == SMITH_TYPE


static func smith_level(tree: SceneTree) -> int:
	var s := find_smith(tree)
	return int(s.get_meta(META_LEVEL, 1)) if s != null else 1


static func _cost_block(tree: SceneTree, cost: Dictionary) -> String:
	var res := tree.root.get_node_or_null("VillageResources")
	for k in cost:
		if res == null or res.get_amount(k) < int(cost[k]):
			return "%s 부족" % name_of(k) if MATERIALS.has(k) else "재료 부족"
	return ""


static func _smith_block(tree: SceneTree, need_level: int) -> String:
	var s := find_smith(tree)
	if s == null:
		return "룬 공방이 없습니다"
	if SiegeTarget3D.is_destroyed(s):
		return "먼저 고치세요"
	if smith_level(tree) < need_level:
		return "룬 공방 Lv.%d 필요" % need_level
	return ""


static func carve_block(tree: SceneTree, id: String) -> String:
	if not id in BASE:
		return "새길 수 없는 룬"
	var b := _smith_block(tree, 1)
	return b if b != "" else _cost_block(tree, CARVE_COST)


static func craft_id() -> String:
	return "rune:%d:%d" % [Time.get_ticks_usec(), Engine.get_process_frames()]


static func carve(tree: SceneTree, id: String, request := "") -> bool:
	if not id in BASE or _smith_block(tree, 1) != "":
		return false
	return tree.root.get_node("VillageResources").apply_transaction(CARVE_COST, {res_key(id): 1}, request).ok


static func combination(a: String, b: String) -> String:
	for rx in REACTIONS + UPPER:
		if (a == rx[0] and b == rx[1]) or (a == rx[1] and b == rx[0]):
			return rx[2]
	return ""


static func price(result: String) -> Dictionary:
	if result in ["tempest", "obsidian", "downpour"]:
		return UPPER_COST
	return TRI_COST if result in ["haze", "geyser", "ash", "swamp"] else FUSE_COST


static func recipe_of(result: String) -> Array:
	for rx in REACTIONS + UPPER:
		if rx[2] == result:
			return [rx[0], rx[1]]
	return []


static func fuse_block(tree: SceneTree, result: String, selected: Array = [], check_stock := true) -> String:
	var recipe := recipe_of(result) if selected.is_empty() else selected
	if recipe.size() != 2 or result == "" or combination(recipe[0], recipe[1]) != result:
		return "합성할 수 없는 룬"
	var upper := UPPER.any(func(rx): return rx[2] == result)
	var b := _smith_block(tree, 3 if upper else 2)
	if b != "":
		return b
	if not upper and not is_known(tree, result):
		return "먼저 장착해서 반응을 발견하세요"
	if upper and not (is_known(tree, recipe[0]) and is_known(tree, recipe[1])):
		return "두 반응을 모두 발견해야 합니다"
	if not check_stock:
		return ""
	var res := tree.root.get_node("VillageResources")
	for r in recipe:
		var need := 2 if recipe[0] == recipe[1] else 1
		if res.get_amount(res_key(r)) < need:
			return "%s이(가) 없습니다" % name_of(r)
	return _cost_block(tree, price(result))


static func fuse(tree: SceneTree, result: String, selected: Array = [], request := "") -> bool:
	if fuse_block(tree, result, selected, false) != "":
		return false
	var recipe := recipe_of(result) if selected.is_empty() else selected
	var cost := price(result).duplicate()
	for id in recipe:
		cost[res_key(id)] = 1
	var grants := {res_key(result): 1}
	if recipe[0] in FUSED:
		grants["rune_known_" + result] = 1
	return tree.root.get_node("VillageResources").apply_transaction(cost, grants, request).ok


static func next_cost(tree: SceneTree) -> Dictionary:
	return LEVEL_COSTS.get(smith_level(tree) + 1, {})


static func upgrade_block(tree: SceneTree) -> String:
	if smith_level(tree) >= MAX_LEVEL:
		return "최고 레벨"
	var b := _smith_block(tree, 1)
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
	for id in BASE + FUSED:
		var n: int = res.get_amount(res_key(id))
		if n > 0:
			out[id] = n
	return out
