extends RefCounted
class_name TownScale3D

## 마을 규모(2026-11-18). 사용자 결정: 병사 상한은 훈련장이 정하므로(2026-12-12) 민가를 지을 이유 —
## 서 있는 민가 수로 마을 규모 단계가 오르고, 단계가 오르면 주점 정예 후보의 고등급 확률이 오른다.
## 나중에 왕도 상인(방문 빈도·고급 상인)도 같은 단계를 쓴다.
## 무너진 민가는 세지 않는다(공성으로 민가가 깨지면 단계가 내려갈 수 있다).
## 설계 의도(사용자 확인): 넓게 지을수록 성벽이 길어지고 수리비가 늘어 지키기 어려워진다.

const TIERS := [
	{"name": "촌락", "houses": 0},
	{"name": "마을", "houses": 10},
	{"name": "읍", "houses": 20},
	{"name": "도시", "houses": 35},
]
## 단계별 정예 등급 가중치 보정(common, rare, unique, epic, legendary). 주점 레벨 가중치에 더한다.
const GRADE_SHIFT := [
	[0, 0, 0, 0, 0],
	[-8, 4, 3, 1, 0],
	[-16, 6, 6, 3, 1],
	[-24, 8, 9, 5, 2],
]


static func tier(tree: SceneTree) -> int:
	var houses := SquadCapacity.house_count(tree) if tree != null else 0
	var t := 0
	for i in TIERS.size():
		if houses >= int(TIERS[i].houses):
			t = i
	return t


static func tier_name(t: int) -> String:
	return str(TIERS[clampi(t, 0, TIERS.size() - 1)].name)


## 다음 단계까지 필요한 민가 수(최고 단계면 -1).
static func next_houses(t: int) -> int:
	return int(TIERS[t + 1].houses) if t + 1 < TIERS.size() else -1


## 주점 레벨 가중치에 마을 규모 보정을 더한 가중치. 일반 등급은 최소 5.
static func shift_weights(weights: Array, t: int) -> Array:
	var shift: Array = GRADE_SHIFT[clampi(t, 0, GRADE_SHIFT.size() - 1)]
	var out: Array = []
	for i in weights.size():
		out.append(maxi(5 if i == 0 else 0, int(weights[i]) + int(shift[i])))
	return out


## 한 줄 설명: "마을 규모: 촌락 (민가 6) · 다음 마을 10채"
static func describe(tree: SceneTree) -> String:
	var t := tier(tree)
	var text := "마을 규모: %s (민가 %d)" % [tier_name(t), SquadCapacity.house_count(tree)]
	var nxt := next_houses(t)
	if nxt > 0:
		text += " · 다음 %s %d채" % [tier_name(t + 1), nxt]
	return text
