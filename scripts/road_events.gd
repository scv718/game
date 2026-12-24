extends RefCounted

## 길 위의 이벤트(2026-12-24 승인): 이틀 밤 이상 걸리는 일행에게 낮에만 묻는다. 규칙은 world_roads.gd.
## land = 나오는 땅(world_roads_data.gd의 땅 종류, 비어 있으면 어디나).
## 선택지: give 마을 창고에서 내는 것, get 돌아올 때 받는 것, late 늦는 날(-1은 하루 일찍), tired 호위 피로, need 있어야 하는 호위("any"는 누구나).
## "그냥 지나간다"는 모든 이벤트에 저절로 붙는다. 결과는 고르기 전에 그대로 보여 주고 운에 맡기지 않는다.

const LIST := {
	"bridge": {"name": "무너진 다리", "land": ["plain"],
		"text": "큰비에 다리가 무너졌습니다. 건너편에 발이 묶인 장사꾼들이 손을 흔듭니다.",
		"choices": [{"text": "다리를 고친다", "give": {"wood": 20}, "get": {"gold": 60}}]},
	"lantern": {"name": "피난민의 등불", "land": [],
		"text": "등불 하나를 든 가족이 서쪽에서 걸어옵니다. 밤이 무서워 낮에만 걷는다고 합니다.",
		"choices": [{"text": "먹을 것을 나눈다", "give": {"crop": 10}, "get": {"herb": 8}},
			{"text": "다음 마을까지 데려다준다", "get": {"gold": 50}, "late": 1, "need": "any"}]},
	"cart": {"name": "주인 없는 수레", "land": ["desert", "plain"],
		"text": "수레와 짐이 그대로 있습니다. 싸운 자국은 없고, 발자국은 한쪽으로만 나 있습니다.",
		"choices": [{"text": "짐을 모두 싣는다", "get": {"gold": 60}, "late": 1},
			{"text": "가벼운 것만 챙긴다", "get": {"gold": 20}}]},
	"shelter": {"name": "눈에 묻힌 대피소", "land": ["snow"],
		"text": "눈 속 대피소에서 등짐장수 둘이 떨고 있습니다. 어젯밤 북쪽 하늘이 보랏빛이었다고 합니다.",
		"choices": [{"text": "장작을 나눈다", "give": {"wood": 15}, "get": {"mooncap": 10}}]},
	"knocking": {"name": "돌 속의 두드림", "land": ["mountain"],
		"text": "무너진 갱도 안에서 두드리는 소리가 납니다. 세 번, 쉬고, 두 번. 근처 사람들은 저 굴이 십 년 전에 막혔다고 합니다.",
		"choices": [{"text": "돌을 치우고 들어간다", "get": {"stone": 40}, "late": 1},
			{"text": "틈을 벌린다", "get": {"stone": 20}, "need": "swordsman"}]},
	"follower": {"name": "따라오는 불빛", "land": ["marsh"],
		"text": "안개 속 불빛 하나가 일행과 같은 빠르기로 따라옵니다. 멈추면 같이 멈춥니다.",
		"choices": [{"text": "늪 길잡이를 구한다", "give": {"gold": 20}, "late": -1},
			{"text": "불빛을 붙잡는다", "get": {"arcane_dust": 4}, "need": "mage"}]},
	"glass": {"name": "유리가 된 모래", "land": ["desert"],
		"text": "어젯밤까지 모래였던 땅이 유리로 굳어 있습니다. 아직 따뜻합니다.",
		"choices": [{"text": "천천히 캔다", "get": {"gold": 50}, "late": 1},
			{"text": "밤새 캔다", "get": {"gold": 40}, "tired": 1, "need": "any"}]},
	"capsized": {"name": "뒤집힌 배", "land": ["sea"],
		"text": "배 한 척이 뒤집힌 채 떠 있습니다. 돛은 멀쩡하고, 구명줄은 모두 안쪽에서 끊겨 있습니다.",
		"choices": [{"text": "배를 뜯는다", "get": {"wood": 40}, "late": 1},
			{"text": "어부를 부른다", "give": {"gold": 15}, "get": {"wood": 25}}]},
	"doors": {"name": "이름을 적은 문", "land": ["forest", "plain"],
		"text": "해가 있는데도 집집마다 문을 잠갔습니다. 문에는 모두 같은 이름이 적혀 있습니다. 사흘 전에 묻은 사람의 이름이라고 합니다.",
		"choices": [{"text": "울타리를 고쳐 준다", "give": {"wood": 20}, "get": {"herb": 20}},
			{"text": "밤을 함께 샌다", "get": {"gold": 40}, "tired": 1, "need": "any"}]},
	"soldiers": {"name": "무기를 내린 병사들", "land": [],
		"text": "굶주린 병사 넷이 길을 막았다가 무기를 내립니다. 지키던 곳 이름을 묻자 서로 얼굴만 봅니다.",
		"choices": [{"text": "먹을 것을 준다", "give": {"crop": 15}, "late": -1},
			{"text": "숨긴 짐을 산다", "give": {"gold": 20}, "get": {"wood": 25}}]},
}
const NAMES := {"wood": "목재", "stone": "석재", "gold": "골드", "crop": "작물", "herb": "약초", "mooncap": "달빛버섯", "arcane_dust": "비전 가루"}
const NEED_KO := {"any": "호위", "swordsman": "검사 호위", "mage": "마법사 호위"}


## 이 땅에서 나올 수 있는 이벤트.
static func pool(land: String) -> Array:
	return LIST.keys().filter(func(id): return LIST[id].land.is_empty() or land in LIST[id].land)


static func goods(amounts: Dictionary) -> String:
	return ", ".join(amounts.keys().map(func(id): return "%s %d" % [NAMES[id], amounts[id]]))


## 고르기 전에 보여 주는 결과 한 줄.
static func result_line(choice: Dictionary) -> String:
	var parts := PackedStringArray()
	if choice.has("give"):
		parts.append(goods(choice.give) + " 냄")
	if choice.has("get"):
		parts.append(goods(choice.get) + " 얻음")
	if choice.get("late", 0) != 0:
		parts.append("하루 늦음" if choice.late > 0 else "하루 일찍 돌아옴")
	if choice.has("tired"):
		parts.append("호위 피로 10%")
	return ", ".join(parts)
