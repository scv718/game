extends RefCounted
class_name FortressLayout3D

## 통합(2026-10-27): 변방 분지 크로스로드의 평면 배치(단일 소스). 컨셉아트 3장 기준.
## 성벽·관문(TownWall3D), 산맥(Mountains3D), 지면(GroundTiles3D), 마을 채움(TownFill3D), 테스트가
## 모두 이 값을 읽는다.
##
## 방향(WorldMap.DIRECTION_ROLES와 일치):
##   - 서쪽 = 주 위협. 눈 덮인 서쪽 산맥이 분지를 막고, 가운데 고개에 사각 탑 방벽과 관문.
##     방벽 바깥(고개 안)은 목책·망루·화톳불이 있는 메마른 전선, 고개 너머는 오염 지대와 포탈.
##   - 북쪽 = 보조 위협. 북쪽 산맥 고개에 관문, 그 너머에 균열.
##   - 동쪽 = 왕도(후방). 개울과 돌다리, 동남쪽 채석장.
##   - 남쪽 = 농장 지대(밀밭·풍차·농가).
##   - 마을(컨셉아트 2): 12각 마을 성벽 안의 계획된 마을. 사방 성문에서 들어온 큰길이 중앙 분수
##     광장에서 만나고, 위아래 골목 두 줄이 구획을 나눈다. 집은 길을 따라 늘어서 길을 바라본다.
##     거점 = 북쪽 중앙의 영주 저택(낮은 벽돌 담장 정원), 진입로가 광장으로 곧장 이어진다.
##     핵심 상점은 광장 둘레 큰길·골목에 정면을 둔다. 군사 구역과 밭은 성 밖이다.
## 좌표: x = 동쪽(+), z = 남쪽(+), 마을 중심(SettlementCenter) 원점, 단위 = world unit.
## 2026-10-28: 영지 전체를 1.4배로 넓혔다(위치·산 크기). 건물 실제 크기와 광장 반경은 그대로다.

## 서쪽 고개 방벽(남북 직선). 중간 꼭짓점마다 탑, 가운데 관문. 양 끝은 고개 절벽에 박힌다.
const WEST_WALL := [Vector2(-106.4, -42), Vector2(-106.4, -21), Vector2(-106.4, 21), Vector2(-106.4, 42)]
const WEST_GATES := [Vector2(-106.4, 0)]
## 북쪽 고개 관문(동서 직선)
const NORTH_WALL := [Vector2(-36.4, -131.6), Vector2(-18.2, -131.6), Vector2(18.2, -131.6), Vector2(36.4, -131.6)]
const NORTH_GATES := [Vector2(0, -131.6)]
## 마을 성벽(12각). 성문은 큰길이 지나는 네 곳(서·동·남·북). 핵심 건물 위치는 main_3d.tscn과 맞춘다.
const TOWN_WALL := [
	Vector2(-64.4, -30.8), Vector2(-44.8, -56), Vector2(-16.8, -61.6), Vector2(19.6, -61.6), Vector2(47.6, -53.2), Vector2(67.2, -28),
	Vector2(67.2, 28), Vector2(47.6, 56), Vector2(16.8, 64.4), Vector2(-16.8, 64.4), Vector2(-44.8, 56), Vector2(-64.4, 30.8),
]
const TOWN_GATES := [Vector2(-64.4, 0), Vector2(67.2, 0), Vector2(0, 64.4), Vector2(-28, -59.4)]
## 거점(0, -27) = 영주 저택. 낮은 벽돌 담장으로 두르고 남쪽 철문으로 광장과 잇는다.
const ESTATE := [Vector2(-14, -51.8), Vector2(14, -51.8), Vector2(14, -23.8), Vector2(-14, -23.8)]
const ESTATE_GATES := [Vector2(0, -23.8)]
const ESTATE_REF := Vector2(0, -37.8)

## 성벽 고리: 점, 닫힘, 성문, 크기 배율, 바깥 판정 기준점(이 점에서 먼 쪽이 바깥), 양식(TownWall3D.STYLES)
const RINGS := [
	{"name": "west_wall", "points": WEST_WALL, "closed": false, "gates": WEST_GATES, "scale": 1.25, "ref": Vector2.ZERO, "style": "fortress"},
	{"name": "north_wall", "points": NORTH_WALL, "closed": false, "gates": NORTH_GATES, "scale": 1.15, "ref": Vector2.ZERO, "style": "fortress"},
	{"name": "town_wall", "points": TOWN_WALL, "closed": true, "gates": TOWN_GATES, "scale": 1.0, "ref": Vector2.ZERO, "style": "fortress"},
	{"name": "estate", "points": ESTATE, "closed": true, "gates": ESTATE_GATES, "scale": 1.0, "ref": ESTATE_REF, "style": "garden"},
]
## 무너진 구간: [고리 이름, 변 번호, 변 안 구간 번호]. 서쪽 방벽은 늘 보수 중이다.
const BROKEN := [["west_wall", 0, 0], ["west_wall", 2, 0]]

## 산맥: [종류, 중심 xz, y 회전(도), 배율]. 분지에 닿는 앞줄은 절벽 고원(plateau_*: 평평한 윗면 + 수직
## 절벽, 위에서 높이가 잘 읽힌다), 뒷줄(x <= -128 또는 z <= -128)만 뾰족한 설산(mountain_*). 서쪽 고개(z -14..14)와
## 북쪽 고개(x -14..14)는 비워 둔다. 충돌은 Mountains3D가 몸통 크기 상자로 만든다.
const MOUNTAINS := [
	# 서쪽 산맥 - 북쪽 능선
	["plateau_pass", Vector2(-117.6, -36.4), 0, 1.4], ["plateau_a", Vector2(-145.6, -72.8), 90, 1.4],
	["plateau_b", Vector2(-134.4, -120.4), 90, 1.4], ["plateau_a", Vector2(-156.8, -173.6), 80, 1.5],
	["mountain_b", Vector2(-210, -56), 70, 1.7], ["mountain_a", Vector2(-221.2, -134.4), 95, 1.7],
	["plateau_pass", Vector2(-165.2, -33.6), 10, 1.5], ["plateau_pass", Vector2(-198.8, -30.8), -20, 1.4],
	# 서쪽 산맥 - 남쪽 능선
	["plateau_pass", Vector2(-117.6, 36.4), 180, 1.4], ["plateau_a", Vector2(-145.6, 75.6), 95, 1.4],
	["plateau_b", Vector2(-137.2, 126), 85, 1.4], ["plateau_a", Vector2(-159.6, 182), 100, 1.5],
	["mountain_b", Vector2(-210, 61.6), 110, 1.7], ["mountain_a", Vector2(-224, 140), 85, 1.7],
	["plateau_pass", Vector2(-165.2, 33.6), 170, 1.5], ["plateau_pass", Vector2(-198.8, 30.8), 200, 1.4],
	["plateau_c", Vector2(-117.6, 151.2), 60, 1.4],
	# 북쪽 산맥(동서) - 고개 서쪽·동쪽
	["plateau_pass", Vector2(-39.2, -140), 90, 1.4], ["plateau_a", Vector2(-78.4, -159.6), 5, 1.4],
	["plateau_b", Vector2(-100.8, -140), -10, 1.3], ["plateau_pass", Vector2(39.2, -140), -90, 1.4],
	["plateau_a", Vector2(78.4, -162.4), -5, 1.4], ["plateau_b", Vector2(131.6, -151.2), 10, 1.4],
	["plateau_c", Vector2(176.4, -134.4), 0, 1.4], ["mountain_a", Vector2(-47.6, -210), 15, 1.7],
	["mountain_a", Vector2(56, -212.8), -15, 1.7], ["plateau_pass", Vector2(-33.6, -179.2), 70, 1.4],
	["plateau_pass", Vector2(33.6, -179.2), -70, 1.4],
	# 능선 사이 빈틈 메우기(앞줄 낮은 봉우리 + 뒷줄 큰 봉우리)
	["plateau_c", Vector2(-120.4, -61.6), 90, 1.3], ["mountain_b", Vector2(-182, -98), 60, 1.5],
	["plateau_c", Vector2(-126, -156.8), 70, 1.4], ["mountain_b", Vector2(-193.2, -210), 90, 1.7],
	["plateau_c", Vector2(-120.4, 61.6), 90, 1.3], ["mountain_b", Vector2(-182, 100.8), 120, 1.5],
	["plateau_b", Vector2(-126, 98), 100, 1.3], ["mountain_b", Vector2(-193.2, 212.8), 90, 1.7],
	["plateau_b", Vector2(-145.6, -165.2), 20, 1.4], ["plateau_c", Vector2(-64.4, -137.2), 0, 1.3],
	["plateau_c", Vector2(64.4, -140), 0, 1.3], ["mountain_b", Vector2(109.2, -187.6), 0, 1.7],
	["mountain_b", Vector2(-109.2, -198.8), 0, 1.7], ["mountain_a", Vector2(165.2, -184.8), 0, 1.5],
]

## 길 [시작, 끝, 반폭, 포장 여부]. 마을 안 큰길·골목은 흙길, 자갈은 광장·저택 진입로뿐.
const ROADS := [
	# 동서 큰길: 서쪽 고개 → 군사 구역 → 서문 → 광장 → 동문 → 돌다리 → 왕도
	[Vector2(-215, 12), Vector2(-168, 2.8), 1.8, false], [Vector2(-168, 2.8), Vector2(-106.4, 0), 2.0, false],
	[Vector2(-106.4, 0), Vector2(-64.4, 0), 2.0, false], [Vector2(-64.4, 0), Vector2(-7, 0), 2.0, false],
	[Vector2(7, 0), Vector2(67.2, 0), 2.0, false], [Vector2(67.2, 0), Vector2(89.6, 11.2), 2.0, false],
	[Vector2(89.6, 11.2), Vector2(114.8, 14), 2.0, false], [Vector2(114.8, 14), Vector2(280, 1.4), 1.8, false],
	# 남북: 북쪽 고개 → 북문 → 서쪽 남북길(넓은 주점 자리를 비켜 x=-24) → 큰길 / 광장 → 남문 → 농장
	[Vector2(-12, -212), Vector2(-8.4, -189), 1.6, false], [Vector2(-8.4, -189), Vector2(0, -131.6), 1.8, false],
	[Vector2(0, -131.6), Vector2(-16.8, -98), 1.8, false], [Vector2(-16.8, -98), Vector2(-28, -59.4), 1.8, false],
	[Vector2(-28, -59.4), Vector2(-33.6, -47.6), 1.6, false], [Vector2(-33.6, -47.6), Vector2(-33.6, 0), 1.6, false],
	[Vector2(0, 7), Vector2(0, 64.4), 1.8, false], [Vector2(0, 64.4), Vector2(4.2, 109.2), 1.6, false],
	[Vector2(4.2, 109.2), Vector2(0, 175), 1.4, false],
	# 골목: 북쪽 줄(저택 양옆), 남쪽 줄
	[Vector2(-56, -25.2), Vector2(-15.4, -25.2), 1.2, false], [Vector2(15.4, -25.2), Vector2(58.8, -25.2), 1.2, false],
	[Vector2(-56, 28), Vector2(58.8, 28), 1.2, false], [Vector2(15.4, -25.2), Vector2(15.4, 0), 1.1, false],
	# 저택 진입로(자갈): 현관 계단 → 철문 → 광장
	[Vector2(0, -30.8), Vector2(0, -23.8), 1.4, true], [Vector2(0, -23.8), Vector2(0, -7), 1.6, true],
	# 채석장 길, 군사 구역 골목(막사·묘지 / 훈련장)
	[Vector2(117.6, 14), Vector2(184.8, 86.8), 1.3, false],
	[Vector2(-84, 0), Vector2(-84, -50.4), 1.2, false], [Vector2(-84, 0), Vector2(-84, 44.8), 1.2, false],
]
## 길을 따라 집을 늘어세우는 구간: [시작, 끝, 양쪽(0) / 왼쪽(1) / 오른쪽(-1)]. 집 정면은 길을 본다.
const STREETS := [
	[Vector2(-61.6, 0), Vector2(-11.2, 0), 0], [Vector2(11.2, 0), Vector2(64.4, 0), 0],
	[Vector2(0, 11.2), Vector2(0, 61.6), 0], [Vector2(-33.6, -44.8), Vector2(-33.6, -2.8), 0],
	[Vector2(-61.6, -25.2), Vector2(-15.4, -25.2), 0], [Vector2(15.4, -25.2), Vector2(61.6, -25.2), 0],
	[Vector2(-61.6, 28), Vector2(61.6, 28), 0],
]
## 광장(중심 xz, 반지름): 분수대(반지름 3.3)를 두르는 둥근 자갈 광장.
const PLAZA := Vector3(0.0, 0.0, 7.0)
## 마을 공터(중심 xz, 반지름): 이 안의 풀은 밟혀 메마른 톤.
const VILLAGE := Vector3(0.0, 2.8, 64.4)
## 군사 구역(마을 성벽과 서쪽 방벽 사이): 흙이 드러난 땅.
const MILITARY := Rect2(-103.6, -64.4, 35, 126)
## 오염: 서쪽 고개 바깥(x < 이 값)과 북쪽 고개 바깥(z < 이 값)에서 점점 짙어진다.
const CORRUPT_WEST_X := -134.4
const CORRUPT_NORTH_Z := -156.8
## 동쪽 개울: x = STREAM.x + STREAM.y * sin(z * STREAM.z), 반폭 STREAM_HALF
const STREAM := Vector3(98.0, 9.8, 0.025)
const STREAM_HALF := 3.8
## 밭: [중심 xz, 반폭 xz, 작물(0 밀 / 1 채소 / 2 밀·이랑 남북 / 3 채소·이랑 남북)]
const FIELDS := [
	[Vector2(35, 92.4), Vector2(23.8, 15.4), 0], [Vector2(-19.6, 137.2), Vector2(15.4, 16.8), 3],
	[Vector2(33.6, 140), Vector2(18.2, 14), 2], [Vector2(-36.4, 89.6), Vector2(12.6, 11.2), 1],
]


static func ring_edges(ring: Dictionary) -> Array:
	var pts: Array = ring["points"]
	var out := []
	var n := pts.size()
	var count := n if ring["closed"] else n - 1
	for i in count:
		out.append([pts[i], pts[(i + 1) % n]])
	return out


static func seg_distance(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var h := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
	return (p - a - ab * h).length()


## 가장 가까운 성벽·담장 중심선까지 거리(모든 고리).
static func wall_distance(p: Vector2) -> float:
	var best := INF
	for ring in RINGS:
		for e in ring_edges(ring):
			best = minf(best, seg_distance(p, e[0], e[1]))
	return best


## 가장 가까운 길/광장 가장자리까지 거리(음수 = 길 위).
static func road_distance(p: Vector2) -> float:
	var best := INF
	for r in ROADS:
		best = minf(best, seg_distance(p, r[0], r[1]) - float(r[2]))
	return minf(best, p.distance_to(Vector2(PLAZA.x, PLAZA.y)) - PLAZA.z)


static func stream_x(z: float) -> float:
	return STREAM.x + STREAM.y * sin(z * STREAM.z)


static func in_stream(p: Vector2, margin := 0.0) -> bool:
	return absf(p.x - stream_x(p.y)) < STREAM_HALF + margin


static func in_field(p: Vector2, margin := 0.0) -> bool:
	for f in FIELDS:
		var c: Vector2 = f[0]
		var h: Vector2 = f[1]
		if absf(p.x - c.x) < h.x + margin and absf(p.y - c.y) < h.y + margin:
			return true
	return false


## 산 몸통(충돌 상자와 같은 크기) 안인지. 배치 회피용.
static func in_mountain(p: Vector2, margin := 0.0) -> bool:
	for m in MOUNTAINS:
		var half: Vector2 = Mountains3D.body_half(m[0]) * float(m[3]) + Vector2(margin, margin)
		var local := (p - (m[1] as Vector2)).rotated(deg_to_rad(float(m[2])))
		if absf(local.x) < half.x and absf(local.y) < half.y:
			return true
	return false


static func inside_town(p: Vector2) -> bool:
	return Geometry2D.is_point_in_polygon(p, PackedVector2Array(TOWN_WALL))


static func inside_estate(p: Vector2) -> bool:
	return Geometry2D.is_point_in_polygon(p, PackedVector2Array(ESTATE))
