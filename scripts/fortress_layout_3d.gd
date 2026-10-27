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
##   - 마을: 성벽 없이 숲속 공터에 열린 마을. 분수 광장, 넉넉한 간격의 목골조 집, 곡선 흙길.
##     거점 = 영주 저택(낮은 벽돌 담장 정원).
## 좌표: x = 동쪽(+), z = 남쪽(+), 마을 중심(SettlementCenter) 원점, 단위 = world unit.

## 서쪽 고개 방벽(남북 직선). 중간 꼭짓점마다 탑, 가운데 관문. 양 끝은 고개 절벽에 박힌다.
const WEST_WALL := [Vector2(-76, -30), Vector2(-76, -15), Vector2(-76, 15), Vector2(-76, 30)]
const WEST_GATES := [Vector2(-76, 0)]
## 북쪽 고개 관문(동서 직선)
const NORTH_WALL := [Vector2(-26, -94), Vector2(-13, -94), Vector2(13, -94), Vector2(26, -94)]
const NORTH_GATES := [Vector2(0, -94)]
## 거점(25, -3) = 영주 저택. 낮은 벽돌 담장으로 두르고 남쪽 철문 하나로 드나든다.
const ESTATE := [Vector2(15, -11), Vector2(35, -11), Vector2(35, 9), Vector2(15, 9)]
const ESTATE_GATES := [Vector2(25, 9)]
const ESTATE_REF := Vector2(25, -1)

## 성벽 고리: 점, 닫힘, 성문, 크기 배율, 바깥 판정 기준점(이 점에서 먼 쪽이 바깥), 양식(TownWall3D.STYLES)
const RINGS := [
	{"name": "west_wall", "points": WEST_WALL, "closed": false, "gates": WEST_GATES, "scale": 1.0, "ref": Vector2.ZERO, "style": "fortress"},
	{"name": "north_wall", "points": NORTH_WALL, "closed": false, "gates": NORTH_GATES, "scale": 0.9, "ref": Vector2.ZERO, "style": "fortress"},
	{"name": "estate", "points": ESTATE, "closed": true, "gates": ESTATE_GATES, "scale": 1.0, "ref": ESTATE_REF, "style": "garden"},
]
## 무너진 구간: [고리 이름, 변 번호, 변 안 구간 번호]. 서쪽 방벽은 늘 보수 중이다.
const BROKEN := [["west_wall", 0, 0], ["west_wall", 2, 0]]

## 산맥: [종류, 중심 xz, y 회전(도), 배율]. 분지에 닿는 앞줄은 절벽 고원(plateau_*: 평평한 윗면 + 수직
## 절벽, 위에서 높이가 잘 읽힌다), 뒷줄(x <= -128 또는 z <= -128)만 뾰족한 설산(mountain_*). 서쪽 고개(z -14..14)와
## 북쪽 고개(x -14..14)는 비워 둔다. 충돌은 Mountains3D가 몸통 크기 상자로 만든다.
const MOUNTAINS := [
	# 서쪽 산맥 - 북쪽 능선
	["plateau_pass", Vector2(-84, -26), 0, 1.0], ["plateau_a", Vector2(-104, -52), 90, 1.0],
	["plateau_b", Vector2(-96, -86), 90, 1.0], ["plateau_a", Vector2(-112, -124), 80, 1.1],
	["mountain_b", Vector2(-150, -40), 70, 1.2], ["mountain_a", Vector2(-158, -96), 95, 1.2],
	["plateau_pass", Vector2(-118, -24), 10, 1.1], ["plateau_pass", Vector2(-142, -22), -20, 1.0],
	# 서쪽 산맥 - 남쪽 능선
	["plateau_pass", Vector2(-84, 26), 180, 1.0], ["plateau_a", Vector2(-104, 54), 95, 1.0],
	["plateau_b", Vector2(-98, 90), 85, 1.0], ["plateau_a", Vector2(-114, 130), 100, 1.1],
	["mountain_b", Vector2(-150, 44), 110, 1.2], ["mountain_a", Vector2(-160, 100), 85, 1.2],
	["plateau_pass", Vector2(-118, 24), 170, 1.1], ["plateau_pass", Vector2(-142, 22), 200, 1.0],
	["plateau_c", Vector2(-84, 108), 60, 1.0],
	# 북쪽 산맥(동서) - 고개 서쪽·동쪽
	["plateau_pass", Vector2(-28, -100), 90, 1.0], ["plateau_a", Vector2(-56, -114), 5, 1.0],
	["plateau_b", Vector2(-72, -100), -10, 0.9], ["plateau_pass", Vector2(28, -100), -90, 1.0],
	["plateau_a", Vector2(56, -116), -5, 1.0], ["plateau_b", Vector2(94, -108), 10, 1.0],
	["plateau_c", Vector2(126, -96), 0, 1.0], ["mountain_a", Vector2(-34, -150), 15, 1.2],
	["mountain_a", Vector2(40, -152), -15, 1.2], ["plateau_pass", Vector2(-24, -128), 70, 1.0],
	["plateau_pass", Vector2(24, -128), -70, 1.0],
	# 능선 사이 빈틈 메우기(앞줄 낮은 봉우리 + 뒷줄 큰 봉우리)
	["plateau_c", Vector2(-86, -44), 90, 0.9], ["mountain_b", Vector2(-130, -70), 60, 1.1],
	["plateau_c", Vector2(-90, -112), 70, 1.0], ["mountain_b", Vector2(-138, -150), 90, 1.2],
	["plateau_c", Vector2(-86, 44), 90, 0.9], ["mountain_b", Vector2(-130, 72), 120, 1.1],
	["plateau_b", Vector2(-90, 70), 100, 0.9], ["mountain_b", Vector2(-138, 152), 90, 1.2],
	["plateau_b", Vector2(-104, -118), 20, 1.0], ["plateau_c", Vector2(-46, -98), 0, 0.9],
	["plateau_c", Vector2(46, -100), 0, 0.9], ["mountain_b", Vector2(78, -134), 0, 1.2],
	["mountain_b", Vector2(-78, -142), 0, 1.2], ["mountain_a", Vector2(118, -132), 0, 1.1],
]

## 길 [시작, 끝, 반폭, 포장 여부]. 마을 안 길은 곡선 흙길, 자갈은 광장·저택 진입로뿐.
const ROADS := [
	# 서쪽: 광장 → 군사 구역 → 서쪽 관문 → 고개 → 출현 지점
	[Vector2(1.5, 1), Vector2(-20, -2), 1.8, false], [Vector2(-20, -2), Vector2(-46, 3), 1.8, false],
	[Vector2(-46, 3), Vector2(-76, 0), 2.0, false], [Vector2(-76, 0), Vector2(-120, 2), 2.0, false],
	[Vector2(-120, 2), Vector2(-190, 10), 1.8, false],
	# 북쪽: 광장 → 북쪽 관문 → 균열
	[Vector2(1.5, 1), Vector2(3, -20), 1.6, false], [Vector2(3, -20), Vector2(-3, -46), 1.6, false],
	[Vector2(-3, -46), Vector2(0, -94), 1.8, false], [Vector2(0, -94), Vector2(-6, -135), 1.8, false],
	[Vector2(-6, -135), Vector2(-10, -185), 1.6, false],
	# 남쪽: 광장 → 농장
	[Vector2(1.5, 1), Vector2(2, 20), 1.6, false], [Vector2(2, 20), Vector2(-4, 44), 1.6, false],
	[Vector2(-4, 44), Vector2(3, 78), 1.6, false], [Vector2(3, 78), Vector2(0, 125), 1.4, false],
	# 동쪽 왕도: 광장 → 저택 앞 → 돌다리 → 동쪽
	[Vector2(1.5, 1), Vector2(13, 15), 1.8, false], [Vector2(13, 15), Vector2(38, 16), 1.8, false],
	[Vector2(38, 16), Vector2(62, 11), 1.8, false], [Vector2(62, 11), Vector2(82, 10), 2.0, false],
	[Vector2(82, 10), Vector2(200, 1), 1.8, false],
	# 저택 진입로(자갈): 현관 계단 → 철문 → 왕도
	[Vector2(25, 1.5), Vector2(25, 9), 1.3, true], [Vector2(25, 9), Vector2(25, 16), 1.5, true],
	# 채석장 길, 마을 골목(둥근 고리)
	[Vector2(84, 10), Vector2(132, 62), 1.3, false],
	[Vector2(-20, -2), Vector2(-17, -24), 1.1, false], [Vector2(-17, -24), Vector2(3, -20), 1.1, false],
	[Vector2(-20, -2), Vector2(-16, 22), 1.1, false], [Vector2(-16, 22), Vector2(2, 20), 1.1, false],
	[Vector2(3, -20), Vector2(14, -22), 1.0, false],
	# 군사 구역 골목(막사·묘지 / 훈련장)
	[Vector2(-46, 3), Vector2(-50, -40), 1.2, false], [Vector2(-46, 3), Vector2(-50, 36), 1.2, false],
]
## 광장(중심 xz, 반지름): 분수대(반지름 3.3)를 두르는 둥근 자갈 광장.
const PLAZA := Vector3(1.5, 1.0, 7.0)
## 마을 공터(중심 xz, 반지름): 이 안의 풀은 밟혀 메마른 톤.
const VILLAGE := Vector3(0.0, 2.0, 46.0)
## 군사 구역(방벽 안쪽): 흙이 드러난 땅.
const MILITARY := Rect2(-74, -46, 30, 90)
## 오염: 서쪽 고개 바깥(x < 이 값)과 북쪽 고개 바깥(z < 이 값)에서 점점 짙어진다.
const CORRUPT_WEST_X := -96.0
const CORRUPT_NORTH_Z := -112.0
## 동쪽 개울: x = STREAM.x + STREAM.y * sin(z * STREAM.z), 반폭 STREAM_HALF
const STREAM := Vector3(70.0, 7.0, 0.035)
const STREAM_HALF := 3.2
## 밭: [중심 xz, 반폭 xz, 작물(0 밀 / 1 채소 / 2 밀·이랑 남북 / 3 채소·이랑 남북)]
const FIELDS := [
	[Vector2(25, 66), Vector2(17, 11), 0], [Vector2(-14, 98), Vector2(11, 12), 3],
	[Vector2(24, 100), Vector2(13, 10), 2], [Vector2(-26, 64), Vector2(9, 8), 1],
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


static func inside_estate(p: Vector2) -> bool:
	return Geometry2D.is_point_in_polygon(p, PackedVector2Array(ESTATE))
