extends RefCounted
class_name CoreUpgrades

## 핵심 건물 업그레이드(2026-11-05, 사용자: "여관·주점 같은 것들도 업그레이드 기능"). 레벨 1~3, 프로토타입 수치.
## - 여관: 기존 InnCapacity(용병·주민 보유 한도, 목재 50/100)를 그대로 쓴다.
## - 주점: 부대장 효과 강화(2026-11-17 정예 5명 밖 용병이 부대장, SquadRoster3D.leader_bonus).
## - 장비점: 일반병 공격력 +2.  잡화점: 일반병 체력 +15.  (SquadRoster3D.soldier_stats)
## - 성: 내구도 +200, 업그레이드 때 다 고친다.
## 레벨은 건물 노드 meta "upgrade_level"(여관 제외).

const MAX_LEVEL := 3
const COSTS := {
	"tavern": [{"wood": 40, "gold": 20}, {"wood": 80, "gold": 50}],
	"grocery": [{"wood": 30, "gold": 15}, {"wood": 60, "gold": 40}],
	"equipment": [{"wood": 30, "stone": 10}, {"wood": 60, "stone": 30}],
	"keep": [{"wood": 60, "stone": 20}, {"wood": 120, "stone": 50}],
}
const EFFECTS := {
	"tavern": "부대장 효과 +(병사 체력 10%·공격 1)",
	"grocery": "일반병 체력 +15",
	"equipment": "일반병 공격력 +2",
	"keep": "성 내구도 +200",
	"inn": "용병·주민 보유 한도 증가",
}


static func level_of(building: Node) -> int:
	if building.get_core_type() == "inn":
		return building.get_level()
	return int(building.get_meta("upgrade_level", 1))


static func supports(building: Node) -> bool:
	return building != null and building.has_method("get_core_type") and (building.get_core_type() in COSTS or building.get_core_type() == "inn")


static func next_cost(building: Node) -> Dictionary:
	var core_type: String = building.get_core_type()
	if core_type == "inn":
		var inn := building.get_node("/root/InnCapacity")
		return {"wood": inn.get_upgrade_cost()} if inn.can_upgrade() else {}
	var level := level_of(building)
	if level >= MAX_LEVEL or not COSTS.has(core_type):
		return {}
	return COSTS[core_type][level - 1]


## 업그레이드할 수 없으면 이유, 할 수 있으면 "".
static func block_reason(building: Node) -> String:
	if not supports(building):
		return "업그레이드 없음"
	var time := building.get_node("/root/GameTime")
	if time.get_phase() != time.Phase.DAY:
		return "낮에만 업그레이드"
	var cost := next_cost(building)
	if cost.is_empty():
		return "최고 레벨"
	# 예약 땅을 다 쓰는 마지막 단계: 옛 저장 등으로 땅 안에 다른 건물이 있으면 막는다(지우지 않음)
	if level_of(building) + 1 == MAX_LEVEL and building.has_method("lot_blocked") and building.lot_blocked():
		return "부지에 건물 있음"
	var res := building.get_node("/root/VillageResources")
	for id in cost:
		if res.get_amount(id) < int(cost[id]):
			return "%s 부족" % {"wood": "목재", "stone": "석재", "gold": "골드"}.get(id, id)
	return ""


static func upgrade(building: Node) -> bool:
	if block_reason(building) != "":
		return false
	var core_type: String = building.get_core_type()
	if core_type == "inn":
		# 모델은 InnCapacity.level_changed로 바뀐다. 먼지 효과만 여기서.
		var ok: bool = building.get_node("/root/InnCapacity").upgrade()
		if ok and building.has_method("_play_upgrade_burst"):
			building._play_upgrade_burst()
		return ok
	var res := building.get_node("/root/VillageResources")
	for id in next_cost(building):
		res.spend(id, int(next_cost(building)[id]))
	var level := level_of(building) + 1
	building.set_upgrade_level(level, true)
	if core_type == "keep":
		building.max_hp += 200
		building.current_hp = building.max_hp
		building.set_visual_integrity(1.0)
		building.health_changed.emit(building.current_hp, building.max_hp)
	return true
