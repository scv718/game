extends RefCounted

## 룬의 스위치와 모든 수치. 여기 숫자만 고치면 효과와 게임 안 설명이 함께 바뀐다(모두 임시값, 사용자가 해 보고 정한다).
## 설계: D:/game-art/rune-redesign-20261223/v2/SPEC.md

## false로 바꾸면 새 룬 10종, 반응, 조합식 없는 조합이 모두 꺼지고 첫 버전 14종만 있던 때처럼 돈다.
## 꺼 둔 동안에도 저장된 새 룬은 사라지지 않고, 다시 켜면 그대로 나타난다.
static var on := true

## hit·dot = 용병 기본 공격력에 대한 비율(dot은 1초마다), sec = 이어지는 초, every = 몇 초마다, radius = 칸, count = 건드리는 적 수.
## skill_로 시작하는 값은 속성 없는 스킬에 붙었을 때.
const RUNES := {
	# ── 첫 버전 14종 ──
	"f": {"dot": 0.3, "sec": 3.0, "skill_sec": 2.0},
	"w": {"slow": 0.25, "sec": 2.0},
	"a": {"nth": 3, "hit": 0.7},
	"e": {"every": 8.0, "shell": 0.2},
	"ff": {"full": 5, "skill_add": 2, "hit": 2.0},
	"ww": {"full": 3, "sec": 2.5},
	"aa": {"count": 3, "hit": 0.22},
	"ee": {"after": 2.0, "guard": 0.3, "anchor": 3.0},
	"fw": {"every": 5.0, "sec": 1.5},
	"af": {"count": 5, "dot": 0.15, "sec": 3.0},
	"ef": {"every": 6.0, "dot": 0.3, "sec": 3, "radius": 2.5, "count": 5, "skill_radius": 3.75, "skill_count": 8},
	"aw": {"every": 3.0, "count": 3, "push": 3.2},
	"ew": {"every": 5.0, "count": 3, "sec": 3.0, "skill_sec": 1.0},
	"ae": {"every": 4.0, "count": 5, "blind": 0.35, "sec": 3.0, "skill_count": 8},
	# ── 공방 2레벨 ──
	"spring": {"every": 5.0, "count": 3, "heal": 0.05},
	"volt": {"count": 3, "skill_count": 5, "hit": 0.25},
	"cloud": {"every": 6.0, "sec": 4.0, "radius": 3.5, "count": 4, "skill_count": 8, "weaken": 0.25},
	"mirage": {"every": 12.0, "sec": 4.0, "count": 3, "radius": 9.0},
	"avalanche": {"every": 8.0, "count": 8, "sec": 1.0, "length": 10.0, "width": 3.0},
	# ── 공방 3레벨 ──
	"eruption": {"every": 10.0, "hit": 1.2, "radius": 3.0, "count": 8, "balls": 3, "ball_hit": 0.4},
	"storm": {"every": 12.0, "sec": 6, "radius": 5.0, "count": 3, "hit": 0.45},
	"glass": {"every": 8.0, "shield": 0.15, "count": 3, "hit": 0.6},
	"blackbolt": {"every": 8.0, "hit": 3.0, "radius": 9.0},
	"typhoon": {"every": 15.0, "sec": 4, "radius": 6.0, "count": 8, "dot": 0.25, "pull": 2.0},
}
## 큰 룬끼리 한 용병 안에서 띄우는 초.
const BIG := ["eruption", "storm", "blackbolt", "typhoon", "avalanche"]
const BIG_GAP := 1.0
## 부대원에게 퍼지지 않고 부대장만 쓰는 룬.
const LEADER_ONLY := ["mirage", "blackbolt", "storm", "typhoon", "eruption", "avalanche"]

## 스킬의 속성 + 스킬 칸 룬의 원소 → 반응. %는 기본 공격력 × 스킬 위력에 대한 비율.
## way: body 맞은 적의 몸 / spot 땅 한 곳 / spread 맞은 적에서 곁으로 / ally 우리 편.
const REACTIONS := {
	"lightning+f": {"way": "spot", "delay": 0.2, "hit": 0.2, "radius": 3.0, "count": 8, "text": "맞은 자리의 공기가 터져 {count}명까지 {hit%}"},
	"lightning+w": {"way": "spread", "hit": 0.2, "radius": 3.0, "count": 4, "sec": 0.4, "text": "곁의 적까지 {count}명이 동시에 감전된다({hit%}, {sec}초 움찔)"},
	"lightning+a": {"way": "spot", "every": 0.5, "sec": 2.0, "hit": 0.2, "radius": 5.0, "count": 1, "text": "전기 구슬이 {sec}초 떠서 {every}초마다 가까운 적을 쏜다({hit%})"},
	"lightning+e": {"way": "spread", "radius": 4.0, "count": 5, "pull": 1.5, "text": "곁의 적 {count}명을 맞은 적 쪽으로 끌어당긴다"},
	"fire+f": {"way": "body", "count": 8, "dot": 0.15, "one_dot": 0.25, "sec": 4.0, "text": "파란 불이 {sec}초 붙는다(1초 {dot%}, 한 명이면 {one_dot%})"},
	"fire+w": {"way": "spot", "hit": 0.2, "radius": 3.0, "count": 8, "push": 2.5, "text": "증기가 터져 {count}명까지 밀어내고 {hit%}"},
	"fire+a": {"way": "spot", "every": 1.0, "sec": 3.0, "hit": 0.15, "radius": 3.0, "count": 8, "text": "불회오리가 {sec}초 선다(1초 {hit%})"},
	"fire+e": {"way": "body", "count": 4, "sec": 1.0, "hit": 0.2, "radius": 3.0, "near": 3, "text": "{count}명까지 {sec}초 굳고, 깨지며 곁의 {near}명에게 {hit%}"},
	"water+f": {"way": "spot", "every": 1.0, "sec": 3.0, "hit": 0.15, "radius": 3.0, "count": 8, "text": "끓는 물이 {sec}초 고인다(1초 {hit%})"},
	"water+w": {"way": "spot", "delay": 0.8, "hit": 0.2, "radius": 3.0, "count": 8, "slow": 0.25, "sec": 2.0, "text": "물결이 한 번 더 지나가 {hit%}, {sec}초 느려진다"},
	"water+a": {"way": "body", "count": 4, "sec": 0.8, "hit": 0.2, "text": "{count}명까지 {sec}초 떠오르고, 떨어질 때 {hit%}"},
	"water+e": {"way": "spot", "every": 0.5, "sec": 3.0, "radius": 3.0, "count": 8, "slow": 0.5, "text": "땅이 {sec}초 꺼져 이동이 {slow%} 느려진다"},
	"ice+f": {"way": "body", "count": 8, "crack": 0.15, "sec": 4.0, "text": "{sec}초 동안 받는 피해가 {crack%} 늘어난다"},
	"ice+w": {"way": "spread", "radius": 4.0, "count": 4, "sec": 1.0, "text": "곁의 적 {count}명이 {sec}초 발이 얼어붙는다"},
	"ice+a": {"way": "spot", "every": 0.5, "sec": 3.0, "radius": 3.0, "count": 8, "chill": 0.35, "text": "눈보라가 {sec}초 불어 공격이 {chill%} 느려진다"},
	"ice+e": {"way": "spot", "every": 1.0, "sec": 3.0, "hit": 0.15, "radius": 3.0, "count": 8, "text": "얼음 가시가 {sec}초 솟는다(1초 {hit%})"},
	"wind+f": {"way": "spot", "every": 0.5, "sec": 2.0, "dot": 0.15, "burn": 2.0, "width": 1.3, "radius": 3.0, "count": 8, "text": "맞은 적까지 불길이 {sec}초 남아 닿으면 불탄다(1초 {dot%})"},
	"wind+w": {"way": "ally", "count": 3, "heal": 0.04, "text": "가장 다친 아군 {count}명이 체력 {heal%} 회복"},
	"wind+a": {"way": "ally", "count": 2, "text": "자신과 곁의 아군 {count}명의 다음 평타가 바로 나간다"},
	"wind+e": {"way": "spot", "every": 1.0, "sec": 3.0, "hit": 0.15, "radius": 3.0, "count": 8, "text": "돌바람이 {sec}초 돈다(1초 {hit%})"},
	"earth+f": {"way": "spot", "every": 0.6, "sec": 1.2, "hit": 0.2, "radius": 3.0, "count": 8, "text": "갈라진 틈에서 불이 두 번 솟는다({hit%}씩)"},
	"earth+w": {"way": "body", "count": 8, "push": 2.0, "slow": 0.25, "sec": 2.0, "text": "젖은 흙에 쓸려 가고 {sec}초 느려진다"},
	"earth+a": {"way": "spot", "radius": 3.0, "count": 8, "blind": 0.3, "sec": 3.0, "text": "먼지가 피어 {count}명까지 {sec}초 눈이 가린다(공격 {blind%} 빗나감)"},
	"earth+e": {"way": "ally", "count": 2, "shell": 0.1, "text": "자신과 곁의 아군 {count}명에게 돌 껍질(체력 {shell%})"},
}
## 광역과 자신 둘레 스킬의 자리 반응은 스킬 범위만큼 퍼지되 이 반경까지.
const AREA_CAP := 4.5

## 치료할 때(스킬 칸 룬의 원소).
const HEALING := {
	"f": {"dot": 0.3, "sec": 3.0, "text": "치료받은 아군의 다음 평타에 불이 붙는다"},
	"w": {"share": 0.5, "text": "치료의 {share%}가 곁의 아군 한 명에게도 간다"},
	"a": {"text": "치료받은 아군의 다음 평타가 바로 나간다"},
	"e": {"shell": 0.08, "text": "치료받은 아군에게 돌 껍질(체력 {shell%})"},
}

## 화면에 땅에 남는 룬 효과와 반응은 이만큼까지. 넘으면 오래된 것부터 꺼진다.
const GROUND_LIMIT := 6
const ALLY_REACH := 8.0


## {hit%} = 백분율, {sec} = 숫자.
static func fill(text: String, numbers: Dictionary) -> String:
	var words := {}
	for key: String in numbers:
		if not numbers[key] is String:
			words[key] = ("%.2f" % numbers[key]).rstrip("0").rstrip(".")
			words[key + "%"] = "%d%%" % roundi(numbers[key] * 100.0)
	return text.format(words)
