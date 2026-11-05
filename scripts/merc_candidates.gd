extends RefCounted
class_name MercCandidates

## 주점 정예 용병 후보(2026-11-05). 매일 아침 바뀐다(날짜로 고정된 난수라 같은 날에는 같다).
## 후보 수 = 2 + 주점 레벨. 등급 확률은 주점 레벨이 오를수록 좋아진다. 비용은 골드(프로토타입 수치).
## 기획 6장: 정예 용병은 이름·등급·레벨을 개별 관리, 등급 = 일반/레어/유니크/에픽/레전더리.

const GRADES := ["common", "rare", "unique", "epic", "legendary"]
const GRADE_NAMES := {"common": "일반", "rare": "레어", "unique": "유니크", "epic": "에픽", "legendary": "레전더리"}
const GRADE_COLORS := {"common": "c9c2b0", "rare": "6fa8dc", "unique": "b07ad8", "epic": "e0a040", "legendary": "e86a5a"}
## [체력, 공격력, 골드]
const GRADE_STATS := {"common": [100, 10, 20], "rare": [130, 13, 40], "unique": [165, 16, 70], "epic": [210, 20, 110], "legendary": [270, 26, 160]}
## 주점 레벨별 등급 가중치(common, rare, unique, epic, legendary)
const WEIGHTS := {1: [60, 30, 9, 1, 0], 2: [40, 35, 18, 6, 1], 3: [25, 33, 25, 13, 4]}
const NAMES := ["아린", "세오", "루카", "미렐", "다온", "카일", "에린", "하준", "노엘", "시아", "레온", "유나", "테오", "비앙", "로웬", "하람", "이브", "칼렌", "제나", "도윤"]


static func today(tree: SceneTree) -> Array:
	var time := tree.root.get_node("GameTime")
	var day: int = time.get_day_number()
	var level := 1
	for b in tree.get_nodes_in_group("core_buildings_3d"):
		if b.get_core_type() == "tavern":
			level = int(b.get_meta("upgrade_level", 1))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7919 * day + 31 * level
	var looks: Array = MercSprite3D.LOOKS.duplicate()
	var out: Array = []
	for i in 2 + level:
		var grade := _roll(rng, WEIGHTS.get(level, WEIGHTS[3]))
		var stats: Array = GRADE_STATS[grade]
		var look: String = looks.pop_at(rng.randi() % looks.size())
		out.append({
			"id": "merc_d%d_%d" % [day, i],
			"name": NAMES[rng.randi() % NAMES.size()],
			"grade": grade,
			"look": look,
			"max_hp": stats[0],
			"attack_damage": stats[1],
			"cost": stats[2],
		})
	return out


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
	var m := MercenaryData.new(String(c.id), String(c.name))
	m.max_hp = int(c.max_hp)
	m.attack_damage = int(c.attack_damage)
	MercSprite3D.assign_look(m.id, String(c.look))
	return m
