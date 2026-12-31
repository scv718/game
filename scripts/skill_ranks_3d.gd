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
		"text": "우리 원거리 용병을 노리는 적에게 평타·엇갈린 칼끝·발목 그림자 피해 +{bonus}",
		"third": "네브가 때린 그 적이 쓰러지면 엇갈린 칼끝 재사용 시간 초기화"},
	"dagger_legend_cross": {
		1: {"power": 0.8, "back": 0.8, "power_back": 0.45}, 3: {"power": 1.2, "back": 1.2, "power_back": 0.7, "leap": 5.0},
		"text": "앞에서 {power}, 등 뒤 그림자 {power_back} 피해 · 다른 아군을 노리는 적이면 뒤쪽 칼 {back}",
		"third": "그림자가 곁의 다른 적에게 이동해 추가 베기"},
	"dagger_legend_ankle": {
		1: {"power": 0.5, "bind": 0.6}, 3: {"power": 1.0, "bind": 1.1, "count": 2},
		"text": "후열을 쫓는 일반 근접 적에게 {power} 피해 · {bind} 이동 불가",
		"third": "대상 2명으로 증가"},
	"dagger_legend_turned": {
		1: {"bonus": 0.2, "window": 2.5}, 3: {"bonus": 0.5, "wound": 0.2},
		"text": "미끼나 발목 그림자에 걸린 적에게 {window} 표식 · 엇갈린 칼끝의 뒤쪽 칼 피해 +{bonus}",
		"third": "표식이 끝까지 유지 · 표식 동안 모든 아군이 그 적에게 주는 피해 +20%"},
	"dagger_legend_decoy": {
		1: {"duration": 0.9, "cooldown": 22.0}, 3: {"duration": 1.4, "burst": 1.6, "burst_radius": 4.0},
		"text": "후열을 쫓는 일반 근접 적 둘을 {duration} 동안 빈 측면으로 유인",
		"third": "허상이 사라질 때 폭발, 곁의 적에게 1.6배 피해"},
	"s_moon_needle": {
		1: {"power": 0.22}, 3: {"power": 0.40, "hops": 2},
		"text": "평타 적중 시 곁의 다른 적에게 평타의 {power} 피해",
		"third": "바늘 대상 2명으로 증가"},
	"s_tack": {
		1: {"power": 0.8, "share": 0.20}, 3: {"power": 1.2, "count": 3},
		"text": "가까운 적들에게 {power} 피해, {duration} 동안 실로 연결 · 하나가 받은 피해의 {share}를 나머지에게도 전달",
		"third": "연결 대상 3명으로 증가"},
	"s_knot": {
		1: {"power": 1.2, "cap": 1.4}, 3: {"power": 1.8, "again": 0.6},
		"text": "체력이 가장 많은 적에게 {duration} 동안 매듭 설치 · 폭발 시 {power} 피해 + 그동안 받은 피해의 일부(최대 {cap})",
		"third": "폭발한 매듭이 곁의 다른 적에게 60% 위력으로 1회 이동"},
	"s_dark_seam": {
		1: {"limit": 1, "radius": 5.0}, 3: {"limit": 3, "power": 1.0},
		"text": "실로 묶인 적이 쓰러지면 가까운 적에게 실 이동 · 시침질마다 {limit}",
		"third": "실이 옮겨 간 적에게 1.0배 피해"},
	"s_eclipse_suture": {
		1: {"power": 1.25, "root": 0.6, "cooldown": 28.0}, 3: {"power": 1.8, "echo": 0.6},
		"text": "두 갈래로 온 무리가 만나는 자리에 {power} 피해 · {root} 이동 불가",
		"third": "0.5초 뒤 같은 자리에 60% 위력으로 1회 추가 피해"},
}
const LABELS := {
	"power": ["피해", "x"], "back": ["다른 아군을 노리는 적의 뒤쪽 칼", "x"], "power_back": ["뒤쪽 칼", "x"], "bonus": ["추가 피해", "%"],
	"window": ["표식", "s"], "cooldown": ["재사용 시간", "s"], "bind": ["이동 불가", "s"], "duration": ["지속", "s"], "share": ["피해 전달", "%"],
	"cap": ["쌓인 피해 한도", "x"], "limit": ["실 이동", "n"], "radius": ["거리", ""], "root": ["이동 불가", "s"],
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
		return "사용한 점수 없음"
	var yard := TrainingGround3D.find(tree)
	if yard == null or SiegeTarget3D.is_destroyed(yard):
		return "훈련장 필요"
	var clock := tree.root.get_node("GameTime")
	if clock.get_phase() != clock.Phase.DAY:
		return "낮에만 가능"
	if not tree.root.get_node("VillageResources").has("gold", reset_cost(merc)):
		return "골드 부족"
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
		def.note = _fill(STEPS[id].text, def) + (" · " + STEPS[id].third if rank == MAX_RANK else "")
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
	return line + " · 새 효과: " + STEPS[id].third if rank + 1 == MAX_RANK else line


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
		"n": return "%d회" % roundi(value)
	return str(value).trim_suffix(".0")
