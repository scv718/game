extends RefCounted

## 대륙 지도의 길목·길·값(2026-12-24). 좌표는 ui/maps/continent.webp(3200x2300) 기준이다.
## 바탕 그림은 D:/game-art/world-map-20261224/draw_ingame_base.py로 다시 뽑는다. 땅 이름은 모두 가칭이고 저장에는 id만 남는다.

# ── 조정할 숫자 ──────────────────────────────────────────────

## 길 한 곳을 잇는 값 = 기본 + 마을에서 길을 따라 잰 거리(그림 100칸)마다 더하는 값. 5 단위로 맞춘다.
# 2026-12-24 석재 생산 3분의 1과 시장 하루 총액에 맞춰 석재는 약 40%, 골드는 절반으로 낮췄다.
const COST_BASE := {"wood": 20, "stone": 10, "gold": 5}
const COST_PER_100 := {"wood": 12, "stone": 6, "gold": 4}

## 상단: 맡길 수 있는 골드(마지막이 한도), 두 도시 사이 길 100칸마다 붙는 이익, 하루에 가는 거리.
const STAKES := [50, 100, 200, 300]
const PROFIT_PER_100 := 0.03
const TRAVEL_PER_DAY := 500.0

## 길 잇는 일행(2026-12-24 승인): 한 번에 보내는 팀 수, 이은 길과 새 길에서 하루에 가는 거리. 돌아오는 길은 절반이고 하루를 넘지 않는다.
const PARTY_MAX := 2
const LINKED_PER_DAY := 1500.0
const NEW_PER_DAY := 750.0
const ESCORT_MAX := 2
## 도적: 길 100칸마다 더하는 위험, 새 길의 배수, 여행 한 번의 한도.
const RISK_PER_100 := {"plain": 0.01, "snow": 0.015, "sea": 0.015, "forest": 0.02, "mountain": 0.02, "marsh": 0.02, "desert": 0.02}
const NEW_RISK := 1.5
const RISK_MAX := 0.4
const BANDIT := {"name": "도적", "hp": 50, "dmg": 6, "interval": 1.4, "ranged": false}
const BANDIT_COUNTS := [[600.0, 2], [1200.0, 3], [INF, 4]]   # 마을에서 이 거리 안이면 몇 명
const WIN_GOLD := 15
const LOSE_GOLD := 0.5          # 일행이 지면 실은 골드의 이만큼을 더 낸다
const CARAVAN_KEEP := 0.9       # 상단이 만나면 맡긴 돈의 이만큼만 돌아온다
const DOWN_HP := 0.2            # 쓰러진 호위의 체력. 죽지는 않는다
const TIRED_NIGHTS := 3         # 이만큼 밤을 넘기면 원정 피로를 받는다
const TIRED := 0.1
## 이벤트가 생길 가능성(이틀 밤 이상 걸리는 일행만). 글과 숫자는 road_events.gd.
const EVENT_CHANCE := 0.5

## 땅 종류. 적지 않은 길목은 평지다. 길은 양 끝 가운데 더 험한 쪽을 따른다.
const LANDS := {
	"mountain": ["wind_gate", "laden", "herb_pass", "red_gate", "pine_pass", "pine_foot", "dunkel", "iron_fort", "sealed_mine", "ne_port", "north_cape"],
	"forest": ["oak_fort", "oak_top", "bernha", "pinewind"],
	"snow": ["north_village", "frost_fort", "ice_ferry", "blind_light", "snow_foot", "ice_field", "grey_tower"],
	"desert": ["sarhan", "sand_fort", "three_wells", "glass_spire", "red_sail", "salt_flat", "dune_foot"],
	"marsh": ["reed_fort", "sunken_temple", "mist_edge", "mist_ferry", "marsh_top"],
}

## 특산품: 여기 적힌 곳끼리 상단이 오간다. 무역에만 쓰는 이름이고 마을 자원이 아니다.
const SPECIALTY := {
	"home": "변경 벌꿀", "capital": "왕실 비단", "laden": "산양 모직", "clam_bay": "자개 빗", "harben": "붉은 도자기",
	"gull_port": "말린 청어", "ice_ferry": "바다표범 가죽", "mirse": "민물 진주", "dunkel": "은 장신구", "ne_port": "호박 구슬",
	"bernha": "참나무 술통", "orpe": "새벽 산호", "willow": "버들 바구니", "mist_ferry": "늪 향초", "salmar": "훈제 연어",
	"muren": "보리술", "sarhan": "유리 세공품", "red_sail": "향신료", "salt_isle": "굵은 소금",
}

# ── 길목 ─────────────────────────────────────────────────────

const HOME := "home"
## 이웃 나라. 휴전 전에는 새로 이을 수 없다(WorldRoads.neighbor_open).
const NEIGHBOR := ["red_gate", "harben", "gull_port", "tern_isle"]
## 새 마을은 SITES에 한 줄(종류 hamlet 작은 마을, town 중간 마을), LAND에 길 한 줄을 더하면 된다.
## 보통 길목(tower·village·fort·hamlet·town)이 아닌 곳. 지도에 이름판으로 표시하고 한 줄 설명이 있다.
const SPECIAL := ["home", "capital", "city", "port", "ruin", "north"]

## id: [이름, 자리, 종류, 이름표 방향(b 아래, t 위, l 왼쪽, r 오른쪽), 특별한 곳의 한 줄 설명]
const SITES := {
	"home": ["우리 마을", Vector2(806, 1204), "home", "b", "서쪽 끝을 지키는 우리 마을입니다."],
	"capital": ["왕도", Vector2(1622, 1172), "capital", "b", "왕국의 수도입니다. 대륙의 큰길이 모두 이곳에서 만납니다."],
	"old_beacon": ["옛 봉화대", Vector2(888, 1178), "tower", "t", ""],
	"river_store": ["강나루 창고", Vector2(985, 1222), "village", "b", ""],
	"fork_inn": ["갈림길 여관", Vector2(1108, 1168), "village", "t", ""],
	"wind_gate": ["바람목 관문", Vector2(1240, 1108), "fort", "t", ""],
	"ne_ruins": ["북동 유적", Vector2(892, 1072), "ruin", "t", "오래된 석상이 지키는 유적입니다. 탐험은 원정 준비(P)에서 떠납니다."],
	"herb_pass": ["약초 고개", Vector2(1078, 1012), "village", "t", ""],
	"old_observatory": ["버려진 관측소", Vector2(1056, 1392), "tower", "b", ""],
	"laden": ["라덴", Vector2(1402, 1190), "city", "b", "등뼈 산맥을 넘어온 짐이 처음 모이는 도시입니다."],
	"clam_bay": ["조개만", Vector2(842, 1488), "port", "b", "서쪽 바다의 작은 항구 도시입니다."],
	"watch_cape": ["망루 곶", Vector2(878, 1668), "tower", "r", ""],
	"pine_pass": ["솔고개", Vector2(1196, 1496), "village", "b", ""],
	"harben": ["하르벤", Vector2(900, 660), "city", "r", "이웃 나라의 도시입니다."],
	"red_gate": ["붉은 문", Vector2(1010, 812), "fort", "r", ""],
	"gull_port": ["갈매기항", Vector2(830, 776), "port", "l", "이웃 나라의 항구입니다. 물새섬으로 배가 다닙니다."],
	"north_village": ["북쪽 마을", Vector2(1296, 372), "north", "b", "눈 덮인 북쪽 땅에서 버티는 마을입니다."],
	"frost_fort": ["서릿길 성채", Vector2(1512, 408), "fort", "r", ""],
	"ice_ferry": ["얼음나루", Vector2(1640, 266), "port", "t", "얼음 바다로 나가는 북쪽 항구입니다."],
	"blind_light": ["눈먼 등대", Vector2(1196, 268), "tower", "t", ""],
	"mirse": ["미르세", Vector2(1500, 852), "city", "t", "호숫가의 도시입니다."],
	"bell_abbey": ["종탑 수도원", Vector2(1868, 772), "tower", "t", ""],
	"grey_tower": ["회색탑", Vector2(1744, 640), "fort", "r", ""],
	"fallen_castle": ["무너진 성터", Vector2(1916, 1296), "ruin", "b", "왕국 평원에 남은 옛 성의 터입니다."],
	"dunkel": ["둔켈", Vector2(2180, 768), "city", "b", "갱도 산맥 아래의 광산 도시입니다."],
	"iron_fort": ["쇠문 성채", Vector2(2296, 664), "fort", "t", ""],
	"ne_port": ["북동 항구", Vector2(2110, 318), "port", "t", "갱도 산맥 북쪽의 항구입니다."],
	"sealed_mine": ["막힌 갱도", Vector2(2560, 860), "ruin", "r", "입구가 무너져 막힌 옛 갱도입니다."],
	"oak_fort": ["참나무 요새", Vector2(2128, 1078), "fort", "t", ""],
	"bernha": ["베른하", Vector2(2474, 1080), "city", "b", "참나무 숲 동쪽의 큰 도시입니다."],
	"orpe": ["오르페", Vector2(2738, 1130), "port", "b", "새벽 바다를 마주한 동쪽 끝 항구입니다."],
	"pinewind": ["솔바람 마을", Vector2(2320, 1300), "village", "r", ""],
	"willow": ["물버들", Vector2(2066, 1560), "city", "t", "평원과 안개 늪 사이에 있는 도시입니다."],
	"reed_fort": ["갈대 요새", Vector2(2214, 1622), "fort", "r", ""],
	"sunken_temple": ["가라앉은 사원", Vector2(2470, 1610), "ruin", "t", "늪에 반쯤 잠긴 옛 사원입니다."],
	"mist_ferry": ["안개나루", Vector2(2500, 1838), "port", "b", "안개 늪 끝의 항구입니다."],
	"salmar": ["살마르", Vector2(1886, 1668), "port", "l", "왕도에서 흘러온 강이 바다와 만나는 항구입니다."],
	"muren": ["무르엔", Vector2(1560, 1452), "city", "b", "왕도 남쪽의 곡창 도시입니다."],
	"sarhan": ["사르한", Vector2(1580, 1866), "city", "b", "유리 사막에서 가장 큰 도시입니다."],
	"sand_fort": ["모래벽 성채", Vector2(1394, 1844), "fort", "t", ""],
	"three_wells": ["세 우물", Vector2(1196, 1836), "village", "t", ""],
	"glass_spire": ["유리 첨탑", Vector2(1478, 2040), "ruin", "b", "모래 속에 솟은 옛 유적입니다."],
	"red_sail": ["붉은 돛 항구", Vector2(1742, 1996), "port", "b", "더운 바다를 오가는 배가 모이는 항구입니다."],
	"rock_isle": ["바위섬", Vector2(2958, 762), "village", "b", ""],
	"salt_isle": ["소금섬", Vector2(398, 1562), "port", "b", "소금을 굽는 섬 항구입니다."],
	"tern_isle": ["물새섬", Vector2(432, 758), "village", "b", ""],
	"mist_edge": ["안개 끝 마을", Vector2(2708, 1544), "hamlet", "r", ""],
	"snow_foot": ["눈밑 마을", Vector2(1064, 476), "hamlet", "l", ""],
	"ice_field": ["얼음벌 마을", Vector2(1796, 428), "hamlet", "r", ""],
	"plain_end": ["들머리", Vector2(2120, 1352), "town", "b", ""],
	"marsh_top": ["늪머리", Vector2(2528, 1412), "town", "r", ""],
	"oak_top": ["숲머리", Vector2(2276, 944), "town", "r", ""],
	"hill_farm": ["언덕 농가", Vector2(2048, 908), "hamlet", "l", ""],
	"salt_flat": ["소금벌 마을", Vector2(1760, 1808), "hamlet", "t", ""],
	"lake_road": ["호수길 마을", Vector2(1604, 992), "town", "r", ""],
	"west_shore": ["서쪽 갯마을", Vector2(740, 1016), "hamlet", "l", ""],
	"north_cape": ["북동 곶 마을", Vector2(2264, 308), "hamlet", "r", ""],
	"dune_foot": ["모래기슭", Vector2(1328, 2096), "hamlet", "l", ""],
	"pine_foot": ["솔밑 마을", Vector2(1232, 1364), "hamlet", "r", ""],
	"river_farm": ["강변 마을", Vector2(1664, 1364), "town", "l", ""],
}

## 게이트: [이름, 자리, 이 길목까지 이어지면 지도에 나타남, 한 줄 설명]. 우리 것만 처음부터 보인다.
const GATES := {
	"gate_w": ["서쪽 게이트", Vector2(712, 1168), "home", "밤마다 이 게이트에서 나온 적이 우리 도시의 두 앞문으로 몰려옵니다."],
	"gate_n": ["북쪽 게이트", Vector2(1432, 318), "frost_fort", "눈밭 위에 열린 또 다른 게이트입니다."],
	"gate_ne": ["북동 게이트", Vector2(2412, 618), "iron_fort", "갱도 산맥에 열린 또 다른 게이트입니다."],
	"gate_se": ["남동 게이트", Vector2(2300, 1748), "reed_fort", "안개 늪에 열린 또 다른 게이트입니다."],
	"gate_s": ["남쪽 게이트", Vector2(1300, 1948), "sand_fort", "유리 사막에 열린 또 다른 게이트입니다."],
}

## 바탕 그림에 적힌 지역 이름의 자리(가운데 x, y, 너비, 높이). 보통 길목 이름은 이것을 가리지 않는다.
const REGION_NAMES := [
	[900, 948, 230, 48], [935, 568, 220, 46], [1430, 515, 180, 56], [2440, 440, 290, 90], [1885, 1222, 242, 50],
	[1240, 872, 206, 44], [2230, 1180, 170, 46], [2580, 1000, 182, 38], [2465, 1702, 208, 70], [1326, 2028, 254, 52],
]

# ── 길 ───────────────────────────────────────────────────────

## 길목 id와 지나는 점을 차례로 적는다. 두 길목 사이가 길 하나다.
const LAND := [
	["home", "old_beacon", "river_store", "fork_inn", Vector2(1172, 1128), "wind_gate", Vector2(1310, 1140), "laden", Vector2(1515, 1200), "capital"],
	["old_beacon", "ne_ruins"],
	["fork_inn", Vector2(1112, 1090), "herb_pass"],
	["river_store", Vector2(1010, 1310), "old_observatory", Vector2(950, 1450), "clam_bay", Vector2(850, 1580), "watch_cape"],
	["old_observatory", Vector2(1120, 1450), "pine_pass", Vector2(1380, 1450), "muren"],
	["home", Vector2(850, 1000), Vector2(905, 900), "red_gate", Vector2(970, 740), "harben", "gull_port"],
	["laden", Vector2(1430, 1000), "mirse", Vector2(1600, 780), "grey_tower", Vector2(1660, 540), "frost_fort", Vector2(1400, 420), "north_village", "blind_light"],
	["frost_fort", Vector2(1580, 330), "ice_ferry"],
	["capital", Vector2(1740, 980), "bell_abbey", Vector2(2020, 800), "dunkel", Vector2(2230, 700), "iron_fort", Vector2(2240, 480), "ne_port"],
	["capital", Vector2(1860, 1130), "oak_fort", Vector2(2300, 1090), "bernha", Vector2(2600, 1080), "orpe"],
	["dunkel", Vector2(2330, 900), Vector2(2430, 960), "bernha"],
	["iron_fort", Vector2(2420, 740), "sealed_mine"],
	["oak_fort", Vector2(2230, 1200), "pinewind", Vector2(2210, 1460), "willow", Vector2(1980, 1600), "salmar"],
	["willow", "reed_fort", Vector2(2350, 1660), "sunken_temple", Vector2(2540, 1720), "mist_ferry"],
	["capital", Vector2(1600, 1310), "muren", Vector2(1700, 1570), "salmar"],
	["capital", Vector2(1780, 1230), "fallen_castle"],
	["muren", Vector2(1500, 1590), Vector2(1488, 1700), "sand_fort", Vector2(1290, 1830), "three_wells"],
	["sand_fort", Vector2(1480, 1880), "sarhan", Vector2(1660, 1920), "red_sail"],
	["sarhan", Vector2(1540, 1970), "glass_spire"],
	["herb_pass", Vector2(1040, 920), "red_gate"],
	["pine_pass", Vector2(1186, 1640), Vector2(1200, 1745), "three_wells"],
	["glass_spire", Vector2(1620, 2040), "red_sail"],
	["sealed_mine", Vector2(2530, 970), "bernha"],
	["fallen_castle", Vector2(1955, 1420), "willow"],
	["sunken_temple", "mist_edge", "mist_ferry"],
	["harben", "snow_foot", "north_village"],
	["ice_ferry", "ice_field", "frost_fort"],
	["fallen_castle", "plain_end", "pinewind"],
	["pinewind", "marsh_top", "sunken_temple"],
	["dunkel", "oak_top", "oak_fort"],
	["bell_abbey", "hill_farm", "oak_fort"],
	["salmar", "salt_flat", "sarhan"],
	["mirse", "lake_road", "capital"],
	["home", "west_shore", "gull_port"],
	["ne_port", "north_cape"],
	["glass_spire", "dune_foot"],
	["pine_pass", "pine_foot", "old_observatory"],
	["muren", "river_farm", "fallen_castle"],
]
const SEA := [
	["gull_port", Vector2(690, 820), Vector2(560, 800), "tern_isle"],
	["clam_bay", Vector2(700, 1530), Vector2(560, 1600), "salt_isle"],
	["watch_cape", Vector2(740, 1690), Vector2(600, 1640), "salt_isle"],
	["watch_cape", Vector2(1000, 1790), Vector2(1070, 1810), "three_wells"],
	["blind_light", Vector2(1060, 330), Vector2(850, 440), Vector2(700, 620), "gull_port"],
	["ice_ferry", Vector2(1800, 215), Vector2(1950, 250), "ne_port"],
	["orpe", Vector2(2850, 1040), Vector2(2880, 900), "rock_isle"],
	["ne_port", Vector2(2300, 170), Vector2(2700, 240), Vector2(2900, 560), "rock_isle"],
	["orpe", Vector2(2860, 1250), Vector2(2840, 1420), Vector2(2830, 1650), Vector2(2680, 1900), "mist_ferry"],
	["mist_ferry", Vector2(2400, 2000), Vector2(2150, 1990), Vector2(1990, 1850), "salmar"],
	["salmar", Vector2(1960, 1820), Vector2(1900, 1980), "red_sail"],
]

static var _roads: Array = []
static var _distance := {}


## [{a, b, sea, points(부드러운 곡선), length}]
static func roads() -> Array:
	if _roads.is_empty():
		for route in LAND:
			_split(route, false)
		for route in SEA:
			_split(route, true)
	return _roads


static func _split(route: Array, sea: bool) -> void:
	var spots: Array = route.map(func(p): return SITES[p][1] if p is String else p)
	var from: String = route[0]
	var line := PackedVector2Array([spots[0]])
	for i in route.size() - 1:
		for step in range(1, 15):
			line.append((spots[i] as Vector2).cubic_interpolate(spots[i + 1], spots[maxi(i - 1, 0)], spots[mini(i + 2, spots.size() - 1)], step / 14.0))
		if route[i + 1] is String:
			var length := 0.0
			for j in line.size() - 1:
				length += line[j].distance_to(line[j + 1])
			_roads.append({"a": from, "b": route[i + 1], "sea": sea, "points": line, "length": length})
			from = route[i + 1]
			line = PackedVector2Array([spots[i + 1]])


static func neighbors(id: String) -> Array:
	return roads().filter(func(r): return id in [r.a, r.b]).map(func(r): return r.b if r.a == id else r.a)


## from에서 길을 따라 잰 가장 짧은 거리 {id: 거리}. allowed(id)가 참인 곳만 지난다.
static func distances(from: String, allowed: Callable) -> Dictionary:
	return _spread(from, func(road, to): return road.length if allowed.call(to) else INF)


## weight(길, 들어갈 길목) = 그 길의 무게. INF면 지나지 않는다.
static func _spread(from: String, weight: Callable) -> Dictionary:
	var out := {from: 0.0}
	var again := true
	while again:
		again = false
		for r in roads():
			for way in [[r.a, r.b], [r.b, r.a]]:
				if out.has(way[0]):
					var far: float = out[way[0]] + weight.call(r, way[1])
					if far < out.get(way[1], INF) - 0.0001:
						out[way[1]] = far
						again = true
	return out


## from에서 to까지 가장 가벼운 길을 차례로 [{a: 떠나는 곳, b: 닿는 곳, road}]. 갈 수 없으면 [].
static func legs(from: String, to: String, weight: Callable) -> Array:
	var far := _spread(from, weight)
	var out := []
	var at := to
	while at != from and far.has(at):
		for r in roads():
			var before: String = r.a if r.b == at else r.b if r.a == at else ""
			if far.has(before) and absf(far[before] + weight.call(r, at) - far[at]) < 0.001:
				out.push_front({"a": before, "b": at, "road": r})
				at = before
				break
	return out


static func leg_points(leg: Dictionary) -> PackedVector2Array:
	var points: PackedVector2Array = leg.road.points.duplicate()
	if leg.road.a != leg.a:
		points.reverse()
	return points


## from에서 to까지 가장 짧은 길의 점들. 이어져 있지 않으면 빈 줄.
static func path(from: String, to: String, allowed: Callable) -> PackedVector2Array:
	var line := PackedVector2Array()
	for leg in legs(from, to, func(road, next): return road.length if allowed.call(next) else INF):
		line.append_array(leg_points(leg))
	return line


## 두 길목을 바로 잇는 길.
static func road_between(a: String, b: String) -> Dictionary:
	for r in roads():
		if r.a == a and r.b == b or r.a == b and r.b == a:
			return r
	return {}


static func land(road: Dictionary) -> String:
	if road.sea:
		return "sea"
	var worst := "plain"
	for id in [road.a, road.b]:
		for kind in LANDS:
			if id in LANDS[kind] and RISK_PER_100[kind] > RISK_PER_100[worst]:
				worst = kind
	return worst


## 길 하나를 지날 때 도적을 만날 가능성.
static func road_risk(road: Dictionary, is_new: bool) -> float:
	return RISK_PER_100[land(road)] * road.length / 100.0 * (NEW_RISK if is_new else 1.0)


## 우리 쪽 길목의 값은 이웃 나라를 지름길로 치지 않고 잰다. 휴전 뒤에도 값은 그대로다.
static func cost(id: String) -> Dictionary:
	var out := {}
	for resource in COST_BASE:
		out[resource] = maxi(5, snappedi(COST_BASE[resource] + COST_PER_100[resource] * home_distance(id) / 100.0, 5))
	return out


static func home_distance(id: String) -> float:
	if _distance.is_empty():
		_distance = distances(HOME, func(_id): return true)
		_distance.merge(distances(HOME, func(other): return not other in NEIGHBOR), true)
	return _distance[id]


static func is_special(id: String) -> bool:
	return SITES[id][2] in SPECIAL
