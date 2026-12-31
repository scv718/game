extends RefCounted

## 네브·녹시아 스킬 단계. 다섯 기술을 1레벨부터 쓰고, 레벨이 오를 때 얻는 1점으로 기술을 3단계까지 올린다.
## 단계 구성이 있는 외형만 이 규칙을 쓴다. 나머지는 ElementSkills3D의 레벨별 해금 그대로다.
## 2단계 = SKILLS의 수치. 1단계와 3단계는 아래 표가 덮어쓴다.
## 단계는 용병 meta 한 줄("11213")이라 저장 형식이 바뀌지 않는다. 옛 저장에는 meta가 없어 전부 1단계, 점수는 레벨 - 1점으로 열린다.

## 영입 외형과 옛 저장 키를 같은 성장표로 조회한다. 실제 외형과 특성은 바꾸지 않는다.
const KIT_KEYS := {
	"shadow_neb": "legend_neb",
	"eclipse_noxia": "legend_noxia",
}
const KITS := {
	"legend_neb": ["dagger_legend_footfall", "dagger_legend_cross", "dagger_legend_ankle", "dagger_legend_turned", "dagger_legend_decoy"],
	"legend_noxia": ["s_moon_needle", "s_tack", "s_knot", "s_dark_seam", "s_eclipse_suture"],
}
## 자동 배분 순서(칸 번호). 앞에서부터 한 단계씩 올린다.
const AUTO := {
	"legend_neb": [1, 1, 0, 2, 0, 3, 2, 4, 3, 4],
	"legend_noxia": [1, 2, 1, 2, 0, 3, 0, 3, 4, 4],
}
const META := &"skill_ranks"
const MAX_RANK := 3
const RESET_GOLD_PER_POINT := 5

## text = 지금 단계 설명, third = 3단계에서 새로 생기는 효과. {이름}은 그 단계의 수치로 채운다.
const STEPS := {
	"dagger_legend_footfall": {
		1: {"bonus": 0.15}, 3: {"bonus": 0.30, "hunt": true},
		"text": "우리 원거리 용병을 노리는 적에게 평타와 새 기술 피해 +{bonus}.",
		"third": "네브가 때린 그 적이 쓰러지면 엇갈린 칼끝을 바로 다시 쓴다."},
	"dagger_legend_cross": {
		1: {"power": 0.8, "back": 0.8, "power_back": 0.45}, 3: {"power": 1.2, "back": 1.2, "power_back": 0.7, "leap": 5.0},
		"text": "앞에서 {power}, 그림자가 등 뒤에서 {power_back}. 적이 다른 아군을 노리면 뒤쪽 칼은 {back}.",
		"third": "그림자가 곁의 다른 적에게 건너가 한 번 더 벤다."},
	"dagger_legend_ankle": {
		1: {"power": 0.5, "bind": 0.6}, 3: {"power": 1.0, "bind": 1.1, "count": 2},
		"text": "후열을 쫓는 일반 근접 적의 발목을 물어 {power} 피해, {bind} 동안 이동을 막는다.",
		"third": "한 번에 두 적을 문다."},
	"dagger_legend_turned": {
		1: {"bonus": 0.2, "window": 2.5}, 3: {"bonus": 0.5, "wound": 0.2},
		"text": "미끼나 발목 그림자에 걸린 적은 {window} 동안 등을 보인다. 엇갈린 칼끝의 뒤쪽 칼 +{bonus}.",
		"third": "표식이 끝까지 남고, 그동안 모든 아군이 그 적에게 20% 더 아프게 친다."},
	"dagger_legend_decoy": {
		1: {"duration": 0.9, "cooldown": 22.0}, 3: {"duration": 1.4, "burst": 1.6, "burst_radius": 4.0},
		"text": "후열을 쫓는 일반 근접 적 둘을 {duration} 동안 빈 측면으로 꾀어낸다.",
		"third": "허상이 사라질 때 터져 곁의 적에게 1.6배 피해."},
	"s_moon_needle": {
		1: {"power": 0.22}, 3: {"power": 0.40, "hops": 2},
		"text": "평타가 맞으면 바늘이 곁의 다른 적을 꿰어 평타의 {power} 피해.",
		"third": "바늘이 한 번 더 건너가 적 둘을 꿴다."},
	"s_tack": {
		1: {"power": 0.8, "share": 0.20}, 3: {"power": 1.2, "count": 3},
		"text": "가까운 적들을 실로 {duration} 묶고 {power} 피해. 하나가 받은 피해의 {share}가 나머지에게도 들어간다.",
		"third": "둘이 아니라 셋을 묶는다."},
	"s_knot": {
		1: {"power": 1.2, "cap": 1.4}, 3: {"power": 1.8, "again": 0.6},
		"text": "체력이 가장 많은 적에게 {duration} 동안 매듭을 건다. 터질 때 {power} + 그동안 받은 피해의 일부(최대 {cap}).",
		"third": "터진 매듭이 곁의 다른 적에게 60% 세기로 한 번 더 걸린다."},
	"s_dark_seam": {
		1: {"limit": 1, "radius": 5.0}, 3: {"limit": 3, "power": 1.0},
		"text": "실로 묶인 적이 쓰러지면 남은 실이 가까운 적에게 옮겨 간다. 시침질마다 {limit}.",
		"third": "옮겨 꿰인 적도 1.0배 피해를 받는다."},
	"s_eclipse_suture": {
		1: {"power": 1.25, "root": 0.6, "cooldown": 28.0}, 3: {"power": 1.8, "echo": 0.6},
		"text": "두 갈래로 온 무리가 만나는 자리를 꿰매 {power} 피해, {root} 동안 이동을 막는다.",
		"third": "꿰맨 자리가 0.5초 뒤 60% 세기로 한 번 더 닫힌다."},
}
const LABELS := {
	"power": ["피해", "x"], "back": ["다른 아군을 노리는 적의 뒤쪽 칼", "x"], "power_back": ["뒤쪽 칼", "x"], "bonus": ["추가 피해", "%"],
	"window": ["표식", "s"], "cooldown": ["대기", "s"], "bind": ["묶기", "s"], "duration": ["지속", "s"], "share": ["나눔", "%"],
	"cap": ["쌓인 피해 한도", "x"], "limit": ["옮기기", "n"], "radius": ["거리", ""], "root": ["묶기", "s"],
}

static var _defs := {}


static func _kit_key(merc: MercenaryData) -> String:
	var look := MercSprite3D.look_for(merc.id)
	return KIT_KEYS.get(look, look)


static func kit_of(merc: MercenaryData) -> Array:
	return KITS.get(_kit_key(merc), []) if merc != null else []


## 단계 다섯 개. 저장 값이 없거나 깨졌거나 레벨보다 많이 쓴 기록이면 전부 1단계.
static func ranks(merc: MercenaryData) -> Array[int]:
	var out: Array[int] = [1, 1, 1, 1, 1]
	var saved := str(merc.get_meta(META, ""))
	if saved.length() != out.size():
		return out
	var read: Array[int] = []
	for c in saved:
		read.append(int(c))
	if read.any(func(r): return r < 1 or r > MAX_RANK) or _spent(read) > merc.level - 1:
		return out
	return read


static func _spent(list: Array[int]) -> int:
	return list.reduce(func(sum, r): return sum + r - 1, 0)


static func points(merc: MercenaryData) -> int:
	return maxi(0, merc.level - 1 - _spent(ranks(merc)))


static func raise(merc: MercenaryData, slot: int) -> bool:
	var list := ranks(merc)
	if kit_of(merc).is_empty() or slot < 0 or slot >= list.size() or list[slot] >= MAX_RANK or points(merc) <= 0:
		return false
	list[slot] += 1
	merc.set_meta(META, "".join(list.map(str)))
	return true


## 이미 찍은 것은 그대로 두고 남은 점수만 추천 순서로 쓴다.
static func auto(merc: MercenaryData) -> void:
	var seen := {}
	for slot: int in AUTO.get(_kit_key(merc), []):
		seen[slot] = int(seen.get(slot, 1)) + 1
		if ranks(merc)[slot] < seen[slot]:
			raise(merc, slot)


static func reset_cost(merc: MercenaryData) -> int:
	return _spent(ranks(merc)) * RESET_GOLD_PER_POINT


## 되돌릴 수 없으면 이유, 할 수 있으면 "".
static func reset_block(tree: SceneTree, merc: MercenaryData) -> String:
	if reset_cost(merc) == 0:
		return "쓴 점수가 없습니다"
	var yard := TrainingGround3D.find(tree)
	if yard == null or SiegeTarget3D.is_destroyed(yard):
		return "훈련장이 필요합니다"
	var clock := tree.root.get_node("GameTime")
	if clock.get_phase() != clock.Phase.DAY:
		return "낮에만 할 수 있습니다"
	if not tree.root.get_node("VillageResources").has("gold", reset_cost(merc)):
		return "골드가 부족합니다"
	return ""


static func reset(tree: SceneTree, merc: MercenaryData) -> bool:
	if reset_block(tree, merc) != "" or not tree.root.get_node("VillageResources").spend("gold", reset_cost(merc)):
		return false
	merc.remove_meta(META)
	return true


## ElementSkills3D.slots_for와 같은 모양에 rank만 더한다. 이 규칙을 쓰지 않는 용병이면 빈 배열.
static func slots(merc: MercenaryData) -> Array:
	var ids := kit_of(merc)
	if ids.is_empty():
		return []
	var list := ranks(merc)
	return range(ids.size()).map(func(i): return {"id": ids[i], "def": def_at(ids[i], list[i]), "unlock": 1, "rank": list[i]})


static func def_at(id: String, rank: int) -> Dictionary:
	var key := id + str(rank)
	if not _defs.has(key):
		var def: Dictionary = ElementSkills3D.SKILLS[id].duplicate(true)
		def.merge(STEPS[id].get(rank, {}), true)
		def.note = _fill(STEPS[id].text, def) + (" " + STEPS[id].third if rank == MAX_RANK else "")
		_defs[key] = def
	return _defs[key]


## 다음 단계에서 달라지는 점. 끝까지 올렸으면 "".
static func next_change(id: String, rank: int) -> String:
	if rank >= MAX_RANK:
		return ""
	var now := def_at(id, rank)
	var next := def_at(id, rank + 1)
	var out: Array[String] = []
	for key in LABELS:
		if now.has(key) and now[key] != next[key]:
			out.append("%s %s → %s" % [LABELS[key][0], _show(key, now[key]), _show(key, next[key])])
	var line := ", ".join(out)
	return line + ". 새 효과: " + STEPS[id].third if rank + 1 == MAX_RANK else line


static func _fill(text: String, def: Dictionary) -> String:
	var values := {}
	for key in LABELS:
		if def.has(key):
			values[key] = _show(key, def[key])
	return text.format(values)


static func _show(key: String, value: float) -> String:
	match LABELS[key][1]:
		"x": return "%s배" % str(snappedf(value, 0.01))
		"%": return "%d%%" % roundi(value * 100.0)
		"s": return "%s초" % str(snappedf(value, 0.1)).trim_suffix(".0")
		"n": return "%d번" % roundi(value)
	return str(value).trim_suffix(".0")
