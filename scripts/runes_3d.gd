extends RefCounted
class_name Runes3D

## 룬 시스템(2026-11-18, 사용자 결정). 장비 그림은 바뀌지 않으므로, 정예·부대장의 개성은 룬(속성 부여 + 발밑 오오라)으로 보인다.
## - 기본 룬 넷: 불(화상) · 물(둔화) · 바람(공격·이동 빠름) · 대지(받는 피해 감소).
## - 상반 룬 반응: 상반되는 룬을 함께 끼면 효과가 각각 붙지 않고 새 효과로 바뀐다.
##     불 + 물 = 수증기(안개: 적 공격이 빗나감) · 바람 + 대지 = 모래폭풍(주변 적에게 튀는 피해 + 둔화)
##   처음 반응을 일으키면 룬 도감에 오른다.
## - 룬 공방(svc_runesmith): Lv.1 룬 새기기(재료로 기본 룬), Lv.2 합성(도감에 오른 반응을 룬 하나로 → 슬롯 1칸 확보),
##   Lv.3 상위 합성(수증기 + 모래폭풍 = 폭풍).
## - 슬롯: 정예 2칸(에픽·레전더리 3칸), 부대장 1칸. 부대장의 룬은 부대원에게 절반 세기로 퍼진다.
## - 망령: 룬을 낀 용병이 죽으면 망령이 룬과 오오라를 가지고 돌아온다. 그 망령을 잡으면 룬을 떨군다.
## 보관: VillageResources "rune_<id>"(저장에 그대로 실림). 장착: MercenaryData meta "runes" = "fire,water"(저장에 실림).
## 도감: VillageResources "rune_known_<reaction>" = 1.

const BASE := ["fire", "water", "wind", "earth"]
const FUSED := ["steam", "sandstorm", "tempest"]
const DEFS := {
	"fire": {"name": "불의 룬", "color": Color(1.0, 0.45, 0.15), "desc": "공격하면 화상(3초간 피해의 25%씩)"},
	"water": {"name": "물의 룬", "color": Color(0.3, 0.6, 1.0), "desc": "공격하면 적을 2초간 30% 둔화"},
	"wind": {"name": "바람의 룬", "color": Color(0.45, 0.95, 0.55), "desc": "공격 간격 -20% · 이동 속도 +15%"},
	"earth": {"name": "대지의 룬", "color": Color(0.85, 0.65, 0.25), "desc": "받는 피해 -20%"},
	"steam": {"name": "수증기의 룬", "color": Color(0.85, 0.9, 0.95), "desc": "안개: 적의 공격 25%가 빗나감"},
	"sandstorm": {"name": "모래폭풍의 룬", "color": Color(0.9, 0.78, 0.45), "desc": "공격하면 곁의 적에게 35% 피해가 튀고 둔화"},
	"tempest": {"name": "폭풍의 룬", "color": Color(0.7, 0.55, 1.0), "desc": "공격이 곁의 적 둘에게 50%로 번지고, 적 공격 20% 빗나감"},
}
## 상반 반응: [룬 a, 룬 b, 결과]. 결과는 합성 룬 id와 같다.
const REACTIONS := [["fire", "water", "steam"], ["wind", "earth", "sandstorm"]]
## 상위 합성(룬 공방 Lv.3): 합성 룬 둘 → 상위 룬. 장착 반응으로는 일어나지 않는다(합성 전용).
const UPPER := [["steam", "sandstorm", "tempest"]]

## 효과 세기(1.0 기준).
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
const LEVEL_EFFECTS := {1: "룬 새기기(재료로 기본 룬)", 2: "룬 합성(도감에 오른 반응 → 룬 하나)", 3: "상위 합성(수증기 + 모래폭풍 = 폭풍)"}
const CARVE_COST := {"gold": 40, "stone": 15, "arcane_dust": 1}
const FUSE_COST := {"gold": 60, "runebloom": 2}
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
	res.spend(res_key(id), 1)
	var list := equipped(m)
	list.append(id)
	_store(m, list)
	var discovered := ""
	for r in resolve(list).reactions:
		if not is_known(tree, r):
			res.add("rune_known_" + r, 1)
			discovered = r
	_refresh_actor(tree, m)
	return {"ok": true, "discovered": discovered}


## 슬롯 index의 룬을 빼서 보관함으로 돌려준다.
static func unequip(tree: SceneTree, m: MercenaryData, index: int) -> bool:
	var list := equipped(m)
	if index < 0 or index >= list.size():
		return false
	var id: String = list[index]
	list.remove_at(index)
	_store(m, list)
	tree.root.get_node("VillageResources").add(res_key(id), 1)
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
	for rx in REACTIONS:
		while left.has(rx[0]) and left.has(rx[1]):
			left.erase(rx[0])
			left.erase(rx[1])
			left.append(rx[2])
			reactions.append(rx[2])
	return {"active": left, "reactions": reactions}


## 작동하는 룬 → 효과 세기 사전(같은 룬은 겹쳐 쌓인다). power: 1.0 = 본인, SQUAD_SHARE = 부대원.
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
		parts.append("%s — %s" % [name_of(id), DEFS[id].desc])
	return "\n".join(PackedStringArray(parts))


# ── 전투 효과(공격하는 쪽 / 맞는 쪽) ───────────────────────────

## 공격자의 룬 효과를 맞은 적에게 건다. attacker: 효과를 가진 Node3D, damage: 이번 타격 피해.
static func on_hit(fx: Dictionary, attacker: Node3D, target: Node, damage: int) -> void:
	if fx.is_empty() or not is_instance_valid(target) or not (target is Node3D):
		return
	if fx.has("fire"):
		burn(target, maxi(1, roundi(damage * BURN_RATIO * float(fx.fire))), BURN_SECONDS)
	if fx.has("water"):
		RangedSkills3D._slow(target, 1.0 - (1.0 - SLOW_FACTOR) * minf(2.0, float(fx.water)), SLOW_SECONDS)
	var tree := attacker.get_tree() if attacker.is_inside_tree() else null
	if tree == null:
		return
	var foes_group := "enemies_3d" if target.is_in_group("enemies_3d") else "mercenaries_3d"
	if fx.has("sandstorm"):
		for e in _near(tree, foes_group, (target as Node3D).global_position, SAND_RADIUS, target, 99):
			e.take_damage(maxi(1, roundi(damage * SAND_SPLASH * float(fx.sandstorm))))
			RangedSkills3D._slow(e, 0.8, 1.5)
	if fx.has("tempest"):
		for e in _near(tree, foes_group, (target as Node3D).global_position, TEMPEST_RADIUS, target, TEMPEST_TARGETS):
			RangedSkills3D.shot((target as Node3D).global_position + Vector3.UP, e.global_position + Vector3.UP, attacker.get_parent(), color_of("tempest"))
			e.take_damage(maxi(1, roundi(damage * TEMPEST_CHAIN * float(fx.tempest))))


## 맞는 쪽: 빗나갈 확률(안개·폭풍).
static func evade_chance(fx: Dictionary) -> float:
	return minf(0.6, STEAM_EVADE * float(fx.get("steam", 0.0)) + TEMPEST_EVADE * float(fx.get("tempest", 0.0)))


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
		if e == skip or not is_instance_valid(e) or e.get("alive") == false:
			continue
		if WorldCoords3D.distance_xz(e.global_position, origin) <= radius:
			out.append(e)
			if out.size() >= limit:
				break
	return out


## 화상: 대상에 붙는 작은 타이머 노드가 1초마다 피해를 준다(새로 걸리면 더 센 쪽·긴 쪽으로 갱신).
static func burn(target: Node, per_second: int, seconds: float) -> void:
	if not target.has_method("take_damage"):
		return
	var node: Node = target.get_node_or_null("RuneBurn")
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


static func _pay(tree: SceneTree, cost: Dictionary) -> void:
	var res := tree.root.get_node("VillageResources")
	for k in cost:
		res.spend(k, int(cost[k]))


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


static func carve(tree: SceneTree, id: String) -> bool:
	if carve_block(tree, id) != "":
		return false
	_pay(tree, CARVE_COST)
	tree.root.get_node("VillageResources").add(res_key(id), 1)
	return true


## 합성 재료: 반응(또는 상위 합성)의 두 룬.
static func recipe_of(result: String) -> Array:
	for rx in REACTIONS + UPPER:
		if rx[2] == result:
			return [rx[0], rx[1]]
	return []


static func fuse_block(tree: SceneTree, result: String) -> String:
	var recipe := recipe_of(result)
	if recipe.is_empty():
		return "합성할 수 없는 룬"
	var upper := UPPER.any(func(rx): return rx[2] == result)
	var b := _smith_block(tree, 3 if upper else 2)
	if b != "":
		return b
	if not upper and not is_known(tree, result):
		return "먼저 장착해서 반응을 발견하세요"
	if upper and not (is_known(tree, recipe[0]) and is_known(tree, recipe[1])):
		return "두 반응을 모두 발견해야 합니다"
	var res := tree.root.get_node("VillageResources")
	for r in recipe:
		var need := 2 if recipe[0] == recipe[1] else 1
		if res.get_amount(res_key(r)) < need:
			return "%s이(가) 없습니다" % name_of(r)
	return _cost_block(tree, UPPER_COST if upper else FUSE_COST)


static func fuse(tree: SceneTree, result: String) -> bool:
	if fuse_block(tree, result) != "":
		return false
	var upper := UPPER.any(func(rx): return rx[2] == result)
	_pay(tree, UPPER_COST if upper else FUSE_COST)
	var res := tree.root.get_node("VillageResources")
	for r in recipe_of(result):
		res.spend(res_key(r), 1)
	res.add(res_key(result), 1)
	if upper and not is_known(tree, result):
		res.add("rune_known_" + result, 1)
	return true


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
	_pay(tree, next_cost(tree))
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
